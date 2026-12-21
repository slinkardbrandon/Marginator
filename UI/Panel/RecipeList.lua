local _, ns = ...

-- "All recipes" tab: the rows in order, with section breaks.
local Panel = ns.Panel
local internal = Panel.internal

-- Section breaks in the full list. Each labels the rows below it.
local REPEATABLE_DIVIDER = { divider = true, label = "Repeatable" }
local NOT_WORTH_DIVIDER = { divider = true, label = "Losses and unpriced" }

local function append(list, items)
  for _, item in ipairs(items) do
    list[#list + 1] = item
  end
end

-- Top to bottom:
--   cooldown recipes (sellers, slow sellers, losses, unpriced)
--   "Repeatable" divider
--   repeatable recipes that sell, then slow but profitable ones
--   "Losses and unpriced" divider
--   repeatable losses, slow losses, unpriced
-- Every group uses the same sort key and direction.
local function buildRecipeList(results, columns)
  local key = internal.activeKey(columns)
  local descending = MarginatorDB.sortDescending ~= false
  local limited, repeatable = ns.Rank.Partition(results)

  local list = {}
  local limitedWorth, limitedNotWorth = ns.Rank.Arrange(limited, key, descending)
  append(list, limitedWorth)
  append(list, limitedNotWorth)

  local worth, notWorth = ns.Rank.Arrange(repeatable, key, descending)
  if #list > 0 and #repeatable > 0 then
    list[#list + 1] = REPEATABLE_DIVIDER
  end
  append(list, worth)
  if #worth > 0 and #notWorth > 0 then
    list[#list + 1] = NOT_WORTH_DIVIDER
  end
  append(list, notWorth)
  return list
end

internal.buildRecipeList = buildRecipeList
