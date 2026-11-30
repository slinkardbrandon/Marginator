local _, ns = ...

-- Pure ranking. No WoW globals.
local Rank = {}
ns.Rank = Rank

local function sortValue(result, key)
  if key == "name" then
    return result.recipe.name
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

-- `score` when any result has one (sale rate is available), else `profit`.
function Rank.DefaultKey(results)
  for _, result in ipairs(results) do
    if result.score ~= nil then
      return "score"
    end
  end
  return "profit"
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
