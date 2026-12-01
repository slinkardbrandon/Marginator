local _, ns = ...

-- Turns evaluated recipes into a short "craft this" list with quantities.
-- Pure: market data comes in through ctx.getMarket.
--
-- ctx adds to the Profit context:
--   getMarket(itemID) -> { marketValue = copper|nil,   realm market value
--                          soldPerDay  = number|nil,   items sold per day
--                          available   = number|nil }  items listed now
--   marketShare = share of daily sales one seller can expect (default 0.25)
--   floodDays   = days of supply after which quantity is cut (default 3)
--   maxQuantity = most crafts ever suggested (default 20)
--   maxPicks    = length of the list (default 8)
local Picks = {}
ns.Picks = Picks

local DEFAULT_MARKET_SHARE = 0.25
local DEFAULT_FLOOD_DAYS = 3
local DEFAULT_MAX_QUANTITY = 20
local DEFAULT_MAX_PICKS = 8

-- How many crafts to suggest. Returns quantity, flooded.
-- A nil quantity means there is no demand data to base one on.
local function suggestQuantity(recipe, market, ctx)
  if recipe.hasCooldown then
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

-- Returns a pick, or nil when the recipe is not worth suggesting.
function Picks.Evaluate(result, ctx)
  local recipe = result.recipe
  if result.cost == nil or result.slow or recipe.onCooldown then
    return nil
  end
  local listed = ctx.getAuctionPrice(recipe.outputItemID)
  if not listed then
    return nil
  end

  -- Price at the lower of today's cheapest listing and the realm's market
  -- value, so one optimistic listing cannot inflate the profit.
  local market = (ctx.getMarket and ctx.getMarket(recipe.outputItemID)) or {}
  local sellPrice, cappedByMarket = listed, false
  if market.marketValue and market.marketValue < listed then
    sellPrice, cappedByMarket = market.marketValue, true
  end

  local profit = ns.Profit.Revenue(sellPrice, recipe.yield, ctx.afterCut) - result.cost
  if profit <= 0 then
    return nil
  end
  if result.cost > 0 and profit / result.cost < ctx.thinMargin then
    return nil
  end

  local quantity, flooded = suggestQuantity(recipe, market, ctx)
  if quantity ~= nil and quantity < 1 then
    return nil
  end

  return {
    result = result,
    sellPrice = sellPrice,
    cappedByMarket = cappedByMarket,
    profit = profit,
    quantity = quantity,
    -- What the reagents for that many crafts cost, and what they return.
    spend = result.cost * (quantity or 1),
    total = profit * (quantity or 1),
    flooded = flooded,
    soldPerDay = market.soldPerDay,
    available = market.available,
  }
end

-- The best picks, highest total profit first.
function Picks.Select(results, ctx)
  local picks = {}
  for _, result in ipairs(results) do
    local pick = Picks.Evaluate(result, ctx)
    if pick then
      picks[#picks + 1] = pick
    end
  end

  table.sort(picks, function(a, b)
    if a.total ~= b.total then
      return a.total > b.total
    end
    return a.result.recipe.name < b.result.recipe.name
  end)

  local limit = ctx.maxPicks or DEFAULT_MAX_PICKS
  local selected = {}
  for index = 1, math.min(#picks, limit) do
    selected[index] = picks[index]
  end
  return selected
end
