local _, ns = ...

-- Cooldown groups: recipes that lock each other when one is crafted, and how
-- long each one locks the group. Pure; the table comes in as an argument.
--
-- cooldowns = { [recipeID] = { group = "c<Category>"|"s<SpellID>", seconds } }
-- Absent data means no cooldown is known, and everything behaves as before.
local Cooldown = {}
ns.Cooldown = Cooldown

local SECONDS_PER_DAY = 86400

-- A new table: generated entries, with each override replacing its entry and
-- `false` removing it. Neither input changes; either may be nil.
function Cooldown.Merge(generated, overrides)
  local merged = {}
  for id, entry in pairs(generated or {}) do
    merged[id] = { group = entry.group, seconds = entry.seconds }
  end
  for id, entry in pairs(overrides or {}) do
    if entry == false then
      merged[id] = nil
    else
      merged[id] = { group = entry.group, seconds = entry.seconds }
    end
  end
  return merged
end

function Cooldown.Of(recipeID, cooldowns)
  return cooldowns and cooldowns[recipeID] or nil
end

function Cooldown.Has(recipe, cooldowns)
  return recipe.hasCooldown == true or Cooldown.Of(recipe.id, cooldowns) ~= nil
end

-- A recipe flagged hasCooldown with no entry has no group, so it never
-- blocks another recipe.
function Cooldown.GroupOf(recipe, cooldowns)
  local entry = Cooldown.Of(recipe.id, cooldowns)
  return entry and entry.group or nil
end

local function better(a, b)
  if a.profit ~= b.profit then
    return a.profit > b.profit
  end
  local na, nb = tostring(a.recipe.name), tostring(b.recipe.name)
  if na ~= nb then
    return na < nb
  end
  return a.recipe.id < b.recipe.id
end

-- { [group] = result }: the most profitable result in each group. Results
-- with no group or no profit are skipped.
function Cooldown.BestKnown(results, cooldowns)
  local best = {}
  for _, result in ipairs(results or {}) do
    local group = result.profit ~= nil and Cooldown.GroupOf(result.recipe, cooldowns)
    if group then
      local current = best[group]
      if current == nil or better(result, current) then
        best[group] = result
      end
    end
  end
  return best
end

-- Whole days to make `crafts` at one craft per cooldown, rounded up.
function Cooldown.Days(crafts, seconds)
  if crafts == nil or seconds == nil then
    return nil
  end
  return math.ceil(crafts * seconds / SECONDS_PER_DAY)
end
