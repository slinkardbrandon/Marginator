local _, ns = ...

local Strategy = ns.Strategy

local Demand = {}
Strategy.Demand = Demand

local HOURS_PER_DAY = 24

-- How much an own bucket counts: half as much every patienceDays.
function Demand.Weight(age, patienceDays)
  if not patienceDays or patienceDays <= 0 then
    return age == 0 and 1 or 0
  end
  return 0.5 ^ (age / patienceDays)
end

-- market is GetForPicks's table; market.own is AuctionLog.Daily's buckets.
--   tsmDaily:  { perDay = market.soldPerDay }
--   ownHourly: { perHour, ownHours, fromTSM }. perHour is units sold per
--              hour listed, own history blended toward TSM's region figure
--              times marketShare. fromTSM is true while TSM outweighs it.
function Demand.Estimate(market, dials)
  market = market or {}
  if dials.demandModel ~= "ownHourly" then
    return { perDay = market.soldPerDay }
  end

  local hours, sold = 0, 0
  for _, bucket in ipairs(market.own or {}) do
    local weight = Demand.Weight(bucket.age, dials.patienceDays)
    hours = hours + weight * (bucket.hours or 0)
    sold = sold + weight * (bucket.sold or 0)
  end
  local own = hours > 0 and sold / hours or nil
  local prior = market.soldPerDay and market.soldPerDay * dials.marketShare / HOURS_PER_DAY or nil
  local confidence = dials.confidenceHours

  local perHour
  if own and prior then
    perHour = (own * hours + prior * confidence) / (hours + confidence)
  elseif own then
    perHour = own
  else
    perHour = prior
  end
  return {
    perHour = perHour,
    ownHours = hours,
    fromTSM = prior ~= nil and hours < confidence,
  }
end

local OWN_FIELDS = { "sold", "hours", "posted", "posts", "churned", "deposits", "depositUnits" }

-- The buckets summed into one Daily-shaped table, or nil with none.
function Strategy.SumOwn(buckets)
  if not buckets then
    return nil
  end
  local sum = {}
  for _, field in ipairs(OWN_FIELDS) do
    sum[field] = 0
  end
  for _, bucket in ipairs(buckets) do
    for _, field in ipairs(OWN_FIELDS) do
      sum[field] = sum[field] + (bucket[field] or 0)
    end
  end
  return sum
end
