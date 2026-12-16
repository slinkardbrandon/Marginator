local _, ns = ...

-- Pure ranking. No WoW globals.
local Rank = {}
ns.Rank = Rank

local function sortValue(result, key)
  if key == "name" then
    return result.recipe.name
  end
  if key == "profession" then
    return result.recipe.professionName
  end
  return result[key]
end

local function byName(a, b)
  return a.recipe.name < b.recipe.name
end

local function byProfitDescending(a, b)
  if a.profit ~= b.profit then
    return a.profit > b.profit
  end
  return byName(a, b)
end

-- Splits results into recipes gated by a cooldown and recipes that can be
-- crafted back to back. Each list keeps the input order.
function Rank.Partition(results)
  local limited, repeatable = {}, {}
  for _, result in ipairs(results) do
    if result.recipe.hasCooldown then
      limited[#limited + 1] = result
    else
      repeatable[#repeatable + 1] = result
    end
  end
  return limited, repeatable
end

-- 1 sells and pays, 2 pays but sells slowly, 3 loses money, 4 loses money
-- and sells slowly, 5 unknown.
local function tierOf(result)
  if result.status == "unknown" then
    return 5
  end
  if result.status == "loss" then
    return result.slow and 4 or 3
  end
  return result.slow and 2 or 1
end

-- Orders results by tier first and by the sort key inside each tier.
-- Returns two lists: `worth` (tiers 1 and 2) and `notWorth` (tiers 3 to 5).
function Rank.Arrange(results, key, descending)
  local tiers = { {}, {}, {}, {}, {} }
  for _, result in ipairs(results) do
    local tier = tiers[tierOf(result)]
    tier[#tier + 1] = result
  end

  local worth, notWorth = {}, {}
  for index, tier in ipairs(tiers) do
    local target = index <= 2 and worth or notWorth
    for _, result in ipairs(Rank.Sort(tier, key, descending)) do
      target[#target + 1] = result
    end
  end
  return worth, notWorth
end

-- Returns a new table. Order:
--   1. status not unknown, sort value present: by value, in the given direction
--   2. status not unknown, sort value nil: by profit descending
--   3. status unknown: by name ascending
-- Ties in 1 and 2 break on name ascending, whatever the direction.
function Rank.Sort(results, key, descending)
  local valued, unvalued, unknown = {}, {}, {}
  for _, result in ipairs(results) do
    if result.status == "unknown" then
      unknown[#unknown + 1] = result
    elseif sortValue(result, key) ~= nil then
      valued[#valued + 1] = result
    else
      unvalued[#unvalued + 1] = result
    end
  end

  table.sort(valued, function(a, b)
    local va, vb = sortValue(a, key), sortValue(b, key)
    if va ~= vb then
      if descending then
        return va > vb
      end
      return va < vb
    end
    return byName(a, b)
  end)
  table.sort(unvalued, byProfitDescending)
  table.sort(unknown, byName)

  local sorted = {}
  for _, group in ipairs({ valued, unvalued, unknown }) do
    for _, result in ipairs(group) do
      sorted[#sorted + 1] = result
    end
  end
  return sorted
end
