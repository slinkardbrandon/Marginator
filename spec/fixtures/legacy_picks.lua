-- Frozen copy of Core/Picks.lua as it was before Core/Strategy/ (PR 2 of
-- docs/specs/2026-12-31-craft-today-strategies.md). The legacy oracle test
-- checks the Classic preset against it. Do not edit or "fix" this file.
return function(ns)

-- Turns evaluated recipes into a short "craft this" list with quantities.
-- Pure: market data comes in through ctx.getMarket.
--
-- ctx adds to the Profit context:
--   getMarket(itemID) -> { soldPerDay  = number|nil,   items sold per day
--                          available   = number|nil }  items listed now
--   marketShare = share of daily sales one seller can expect (default 0.25)
--   floodDays   = days of supply after which quantity is cut (default 3)
--   maxQuantity = most crafts ever suggested (default 20)
--   maxPicks    = length of the list (default 8)
--   dismissed   = {[recipeID] = true}, picks hidden for this session
--   overrides   = {[recipeID] = quantity}, quantities the player typed
--   money       = copper the player holds; nil means no budget. Select keeps
--                 the batch's reagent spend within money minus RESERVE of it.
--   cooldowns   = {[recipeID] = {group, seconds}} (Core/Cooldown.lua); Select
--                 keeps one pick per cooldown group.
local Picks = {}
-- (was: ns.Picks = Picks)

-- Largest quantity the player can type over a suggestion.
Picks.MAX_OVERRIDE = 999

local DEFAULT_MARKET_SHARE = 0.25
local DEFAULT_FLOOD_DAYS = 3
local DEFAULT_MAX_QUANTITY = 20
local DEFAULT_MAX_PICKS = 8

-- Share of the player's gold a suggested batch leaves untouched.
Picks.RESERVE = 0.15

-- How many crafts to suggest. Returns quantity, flooded.
-- A nil quantity means there is no demand data to base one on.
local function suggestQuantity(recipe, market, ctx)
  if ns.Cooldown.Has(recipe, ctx.cooldowns) then
    return 1, false
  end
  if not market.soldPerDay then
    return nil, false
  end

  local items = market.soldPerDay * (ctx.marketShare or DEFAULT_MARKET_SHARE)
  local flooded = false
  if market.available and market.soldPerDay > 0 then
    local floodDays = ctx.floodDays or DEFAULT_FLOOD_DAYS
    local daysOfSupply = market.available / market.soldPerDay
    if daysOfSupply > floodDays then
      items = items * floodDays / daysOfSupply
      flooded = true
    end
  end

  local quantity = math.floor(items / recipe.yield + 0.5)
  return math.min(quantity, ctx.maxQuantity or DEFAULT_MAX_QUANTITY), flooded
end

-- Turns typed input into an override quantity: a whole number from 1 to
-- MAX_OVERRIDE, or nil when it is not a usable number.
function Picks.ClampOverride(value)
  local n = tonumber(value)
  if n == nil or n ~= n or n == math.huge or n == -math.huge then
    return nil
  end
  n = math.floor(n)
  if n < 1 then
    return nil
  end
  return math.min(n, Picks.MAX_OVERRIDE)
end

-- Returns a pick, or nil and why the recipe is not worth suggesting:
-- "unpriced", "slow", "cooldown", "loss", "thin" or "no demand".
function Picks.Evaluate(result, ctx)
  local recipe = result.recipe
  if result.cost == nil or result.sale == nil or result.profit == nil then
    return nil, "unpriced"
  end
  if result.slow then
    return nil, "slow"
  end
  if recipe.onCooldown then
    return nil, "cooldown"
  end
  -- Profit already uses the shared sell price (Core/Price.lua), so both tabs
  -- agree on what a recipe makes.
  local profit = result.profit
  if profit <= 0 then
    return nil, "loss"
  end
  if result.margin ~= nil and result.margin < ctx.thinMargin then
    return nil, "thin"
  end

  local market = (ctx.getMarket and ctx.getMarket(recipe.outputItemID)) or {}
  local suggested, flooded = suggestQuantity(recipe, market, ctx)
  if suggested ~= nil and suggested < 1 then
    return nil, "no demand"
  end

  -- A typed quantity replaces the suggestion, except on a cooldown recipe.
  local quantity, overridden = suggested, false
  local override = ctx.overrides and ctx.overrides[recipe.id]
  if override ~= nil and not ns.Cooldown.Has(recipe, ctx.cooldowns) then
    quantity, overridden = override, true
  end

  return {
    result = result,
    sellPrice = result.sale.price,
    capped = result.sale.capped,
    spike = result.sale.spike,
    bait = result.sale.bait,
    usualSource = result.sale.usualSource,
    profit = profit,
    suggested = suggested,
    quantity = quantity,
    overridden = overridden,
    -- What the reagents for that many crafts cost, and what they return.
    spend = result.cost * (quantity or 1),
    total = profit * (quantity or 1),
    -- Ranking ignores overrides, so rows hold still while the player edits.
    rankTotal = profit * (suggested or 1),
    flooded = flooded,
    soldPerDay = market.soldPerDay,
    available = market.available,
    cooldownGroup = ns.Cooldown.GroupOf(recipe, ctx.cooldowns),
  }
end

-- Trims a suggested quantity to what the budget buys. A typed quantity is
-- kept as is. Returns false when not even one craft fits.
local function fitBudget(pick, budget)
  if pick.overridden then
    return true
  end
  local cost = pick.result.cost
  local affordable = cost > 0 and math.floor(budget / cost) or math.huge
  if affordable < 1 then
    return false
  end
  if affordable < (pick.quantity or 1) then
    pick.quantity = affordable
    pick.spend = cost * affordable
    pick.total = pick.profit * affordable
    pick.budgetCapped = true
  end
  return true
end

-- The best picks, highest suggested total profit first. Dismissed recipes
-- are skipped before the cut, so the next-best pick fills their slot.
-- Also returns how many recipes were skipped, by reason: Evaluate's reasons
-- plus "dismissed", "limit" (past maxPicks), "budget" and "shared cooldown"
-- (a better pick in its cooldown group was already selected).
function Picks.Select(results, ctx)
  local picks, skipped = {}, {}
  local function skip(reason)
    skipped[reason] = (skipped[reason] or 0) + 1
  end
  for _, result in ipairs(results) do
    if ctx.dismissed and ctx.dismissed[result.recipe.id] then
      skip("dismissed")
    else
      local pick, reason = Picks.Evaluate(result, ctx)
      if pick then
        picks[#picks + 1] = pick
      else
        skip(reason)
      end
    end
  end

  table.sort(picks, function(a, b)
    if a.rankTotal ~= b.rankTotal then
      return a.rankTotal > b.rankTotal
    end
    return a.result.recipe.name < b.result.recipe.name
  end)

  local limit = ctx.maxPicks or DEFAULT_MAX_PICKS
  local budget = ctx.money and math.floor(ctx.money * (1 - Picks.RESERVE))
  local selected, takenGroups = {}, {}
  for _, pick in ipairs(picks) do
    -- A group is taken only once a pick in it is selected, so a pick cut for
    -- budget leaves its group open for the next one.
    if pick.cooldownGroup and takenGroups[pick.cooldownGroup] then
      skip("shared cooldown")
    elseif #selected >= limit then
      skip("limit")
    elseif not budget or fitBudget(pick, budget) then
      selected[#selected + 1] = pick
      budget = budget and budget - pick.spend
      if pick.cooldownGroup then
        takenGroups[pick.cooldownGroup] = true
      end
    else
      skip("budget")
    end
  end
  return selected, skipped
end

return Picks
end
