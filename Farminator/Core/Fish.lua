local _, ns = ...

-- Catch chance and per-cast value of a fishing table. Pure.
-- Formula from FishMate (MIT), Advice.lua.
local Fish = {}
ns.Fish = Fish

-- Cast cycle, as FishMate figures it (Advice.lua CastCycleSeconds, Meter.lua):
-- the average wait for a bite plus a fixed time to hook and loot.
Fish.MIN_SAMPLES = 5
Fish.DEFAULT_BITE_SECONDS = 10
Fish.HANDLING_SECONDS = 3.5

-- Chance per cast of a real catch, 0..1. 5 percent at the zone base,
-- plus 1 percent per point over it.
function Fish.CatchChance(effective, base)
  return math.max(0, math.min(1, (effective - base) * 0.01 + 0.05))
end

-- New rows with `share` (percent) set from `pct`. The row with no pct gets
-- what the others leave, floored at 0. The input is not changed.
function Fish.Resolve(rows)
  local named = 0
  for _, row in ipairs(rows) do
    if row.pct then
      named = named + row.pct
    end
  end
  local resolved = {}
  for index, row in ipairs(rows) do
    local copy = {}
    for key, value in pairs(row) do
      copy[key] = value
    end
    copy.share = row.pct or math.max(0, 100 - named)
    resolved[index] = copy
  end
  return resolved
end

-- Expected copper per cast, and the percent of catches that had a price.
-- price: itemID -> copper|nil. Rows with no itemID count as unpriced.
function Fish.WaterValue(resolvedRows, price, chance)
  local perCatch, pricedShare = 0, 0
  for _, row in ipairs(resolvedRows) do
    local copper = row.itemID and price(row.itemID)
    if copper then
      perCatch = perCatch + row.share / 100 * copper
      pricedShare = pricedShare + row.share
    end
  end
  return chance * perCatch, pricedShare
end

-- Seconds per cast, and whether it came from measured bite waits.
-- samples: list of seconds from cast to catch (FishMateDB.catchTimes), or nil.
-- Below MIN_SAMPLES usable samples it assumes DEFAULT_BITE_SECONDS.
function Fish.CycleSeconds(samples)
  local sum, count = 0, 0
  if type(samples) == "table" then
    for _, seconds in ipairs(samples) do
      if type(seconds) == "number" and seconds > 0 then
        sum, count = sum + seconds, count + 1
      end
    end
  end
  if count < Fish.MIN_SAMPLES then
    return Fish.DEFAULT_BITE_SECONDS + Fish.HANDLING_SECONDS, false
  end
  return sum / count + Fish.HANDLING_SECONDS, true
end

-- Copper per hour from copper per cast. Every zone shares one cycle time,
-- so this never changes the order fish value gives.
function Fish.PerHour(perCast, cycleSeconds)
  return perCast * 3600 / cycleSeconds
end
