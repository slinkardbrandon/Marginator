local _, ns = ...

local Strategy = ns.Strategy

local Rank = {}
Strategy.Rank = Rank

local COPPER_PER_GOLD = 10000
-- goldPerHour never divides by less than a minute.
local MIN_HOURS = 1 / 60

-- A pick's net gold on its suggested quantity (overrides are ignored, so
-- rows hold still while the player edits). Returns net, hours, goldPerHour,
-- all copper and hours.
--   tsmDaily:  profit on every craft, less time and hassle.
--   ownHourly: profit on what one session is expected to sell, less the
--              deposits churn loses, time and hassle.
function Rank.Net(pick, ctx, dials)
  dials = dials or Strategy.Dials(ctx)
  local recipe = pick.result.recipe
  local yield = recipe.yield
  local q = pick.suggested or 1
  local hours, churn = Strategy.TimeCost.Hours(q, yield, pick.castMs, pick.own, dials)

  local earned
  local lost = 0
  if dials.demandModel == "ownHourly" then
    local expectedUnits = q * yield
    if pick.demandPerHour then
      expectedUnits = math.min(expectedUnits, pick.demandPerHour * dials.sellingHours)
    end
    earned = pick.profit * (expectedUnits / yield)
    local own = pick.own
    if own and (own.depositUnits or 0) > 0 then
      local churnedUnits = q * yield * churn / (1 - churn)
      lost = churnedUnits * own.deposits / own.depositUnits
    end
  else
    earned = pick.profit * q
  end

  local net = earned - lost
  if dials.worthOfHour ~= 0 then
    net = net - hours * dials.worthOfHour * COPPER_PER_GOLD
  end
  local hassle = dials.hassle and dials.hassle[recipe.id]
  if hassle and hassle ~= 0 then
    net = net - q * hassle * COPPER_PER_GOLD
  end
  return net, hours, net / math.max(hours, MIN_HOURS)
end

-- The sort order for `goal`: "net" by net, "perHour" by goldPerHour. Ties
-- go by recipe name.
function Rank.Comparator(goal)
  local key = goal == "perHour" and "goldPerHour" or "net"
  return function(a, b)
    if a[key] ~= b[key] then
      return a[key] > b[key]
    end
    return a.result.recipe.name < b.result.recipe.name
  end
end
