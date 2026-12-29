local _, ns = ...

-- Rules for the hub's recipe search: what matches, how results are listed
-- and when a search survives a move. Pure; UI/Hub/Search.lua holds the text
-- and the toggle, UI/Panel/Render.lua shows the rows.
local Search = {}
ns.Search = Search

local NAMES_DIVIDER = { divider = true, label = "Name matches" }
local INGREDIENTS_DIVIDER = { divider = true, label = "Uses a matching ingredient" }

-- What is searched for: lower case, trimmed, "" when there is nothing.
function Search.Query(text)
  return (text or ""):lower():match("^%s*(.-)%s*$")
end

function Search.IsActive(text, canMakeOnly)
  return canMakeOnly == true or Search.Query(text) ~= ""
end

-- Plain text, so "-" and "(" are not patterns. A missing name never matches.
local function contains(name, query)
  return name ~= nil and name:lower():find(query, 1, true) ~= nil
end

local function usesMatch(recipe, query, getItemName)
  for _, reagent in ipairs(recipe.reagents or {}) do
    if contains(getItemName(reagent.itemID), query) then
      return true
    end
  end
  return false
end

local function withCanMake(result, canMake)
  local entry = {}
  for key, value in pairs(result) do
    entry[key] = value
  end
  entry.canMake = canMake
  return entry
end

-- Returns { names, ingredients }: copies of the matching results, each with
-- `canMake`, the crafts the bags cover. Every result is a name match without
-- a query. ctx = { getItemName(itemID), getInBags(itemID) }.
function Search.Find(results, text, canMakeOnly, ctx)
  local query = Search.Query(text)
  local found = { names = {}, ingredients = {} }
  for _, result in ipairs(results) do
    local recipe = result.recipe
    local section
    if query == "" or contains(recipe.name, query) then
      section = found.names
    elseif usesMatch(recipe, query, ctx.getItemName) then
      section = found.ingredients
    end
    if section then
      local canMake = ns.Pane.Max(recipe, ctx.getInBags)
      if not canMakeOnly or (canMake >= 1 and not recipe.onCooldown) then
        section[#section + 1] = withCanMake(result, canMake)
      end
    end
  end
  return found
end

local function addSection(rows, results, divider, key, descending)
  if divider and #results > 0 then
    rows[#rows + 1] = divider
  end
  local worth, notWorth = ns.Rank.Arrange(results, key, descending)
  for _, group in ipairs({ worth, notWorth }) do
    for _, result in ipairs(group) do
      rows[#rows + 1] = result
    end
  end
end

-- One list for the recipe table. Sections are labelled only with text.
function Search.Rows(found, hasText, key, descending)
  local rows = {}
  addSection(rows, found.names, hasText and NAMES_DIVIDER, key, descending)
  addSection(rows, found.ingredients, hasText and INGREDIENTS_DIVIDER, key, descending)
  return rows
end

-- Item IDs of the reagents the client has no name for yet, each once.
function Search.MissingNames(results, getItemName)
  local missing, seen = {}, {}
  for _, result in ipairs(results) do
    for _, reagent in ipairs(result.recipe.reagents or {}) do
      local itemID = reagent.itemID
      if not seen[itemID] then
        seen[itemID] = true
        if getItemName(itemID) == nil then
          missing[#missing + 1] = itemID
        end
      end
    end
  end
  return missing
end

-- Whether a search stays when the hub moves between entries (see Core/Hub).
-- Only on the same errand: to everything, or to the open recipe's own
-- profession. `clicked` is false when the hub landed there by itself.
function Search.KeepOnMove(from, to, recipeProfessionID, clicked)
  if from and from.kind == to.kind and from.professionID == to.professionID then
    return not clicked
  end
  if to.kind == "all" then
    return true
  end
  return to.kind == "profession" and recipeProfessionID ~= nil and recipeProfessionID == to.professionID
end
