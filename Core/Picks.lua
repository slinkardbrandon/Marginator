local _, ns = ...

-- Turns evaluated recipes into a short "craft this" list with quantities.
-- Pure: market data comes in through ctx.getMarket.
--
-- ctx adds to the Profit context:
--   getMarket(itemID, dials) -> { soldPerDay = number|nil,  items sold per day
--                                 available  = number|nil,  items listed now
--                                 own = AuctionLog.Daily buckets|nil }
--   strategy, getCastTime: see Core/Strategy/Init.lua. marketShare,
--   floodDays, maxQuantity and maxPicks set on ctx override the strategy's
--   dials (Core/Strategy/Presets.lua has Classic's defaults).
--   dismissed   = {[recipeID] = true}, picks hidden for this session
--   overrides   = {[recipeID] = quantity}, quantities the player typed
--   money       = copper the player holds; nil means no budget. Select keeps
--                 the batch's reagent spend within money minus the `reserve`
--                 dial's share of it.
--   cooldowns   = {[recipeID] = {group, seconds}} (Core/Cooldown.lua); Select
--                 keeps one pick per cooldown group.
local Picks = {}
ns.Picks = Picks

-- Largest quantity the player can type over a suggestion.
Picks.MAX_OVERRIDE = 999

-- Share of the player's gold a suggested batch leaves untouched. Classic's
-- `reserve` dial (Core/Strategy/Presets.lua) holds the same value.
Picks.RESERVE = 0.15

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

  local Strategy = ns.Strategy
  local dials = Strategy.Dials(ctx)
  local market = (ctx.getMarket and ctx.getMarket(recipe.outputItemID, dials)) or {}
  local suggested, flooded, demand = Strategy.Quantity(recipe, market, ctx)
  if suggested ~= nil and suggested < 1 then
    return nil, "no demand"
  end
  -- Classic still lists a recipe TSM has no figure for, with no quantity.
  -- Own-sales models need a rate.
  if suggested == nil and dials.demandModel == "ownHourly" then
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
    -- Units sold per hour listed (ownHourly only), and whether that leans on
    -- TSM's region figure for want of the player's own history.
    demandPerHour = demand.perHour,
    fromTSM = demand.fromTSM,
    ownHours = demand.ownHours,
    own = Strategy.SumOwn(market.own),
    castMs = ctx.getCastTime and ctx.getCastTime(recipe.id),
  }
end

-- The best picks and what was skipped, by reason. Core/Strategy/Run.lua
-- does the work; the strategy's dials (ctx.strategy) pick the order.
function Picks.Select(results, ctx)
  return ns.Strategy.Run(results, ctx)
end
