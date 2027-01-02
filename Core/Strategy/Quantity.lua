local _, ns = ...

local Strategy = ns.Strategy

-- Classic's rule: a share of TSM's daily sales, cut back when the market
-- already holds more than floodDays of supply.
local function tsmDaily(recipe, market, ctx)
  if not market.soldPerDay then
    return nil, false
  end

  local items = market.soldPerDay * Strategy.Dial(ctx, "marketShare")
  local flooded = false
  if market.available and market.soldPerDay > 0 then
    local floodDays = Strategy.Dial(ctx, "floodDays")
    local daysOfSupply = market.available / market.soldPerDay
    if daysOfSupply > floodDays then
      items = items * floodDays / daysOfSupply
      flooded = true
    end
  end

  local quantity = math.floor(items / recipe.yield + 0.5)
  return math.min(quantity, Strategy.Dial(ctx, "maxQuantity")), flooded
end

-- What one selling session sells, held under positionLimit. No flood cut:
-- the player's own sales already reflect the competition.
local function ownHourly(recipe, demand, ctx)
  if not demand.perHour then
    return nil
  end
  local crafts = math.floor(demand.perHour * Strategy.Dial(ctx, "sellingHours") / recipe.yield + 0.5)
  local held = math.floor(Strategy.Dial(ctx, "positionLimit") / recipe.yield)
  return math.min(crafts, held, Strategy.Dial(ctx, "maxQuantity"))
end

-- How many crafts to suggest. Returns quantity, flooded, demand (Demand's
-- estimate). A nil quantity means there is no demand data to base one on.
function Strategy.Quantity(recipe, market, ctx)
  market = market or {}
  local dials = Strategy.Dials(ctx)
  local demand = Strategy.Demand.Estimate(market, dials)
  if ns.Cooldown.Has(recipe, ctx.cooldowns) then
    return 1, false, demand
  end
  if dials.demandModel == "ownHourly" then
    return ownHourly(recipe, demand, ctx), false, demand
  end
  local quantity, flooded = tsmDaily(recipe, market, ctx)
  return quantity, flooded, demand
end
