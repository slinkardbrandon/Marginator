local _, ns = ...

-- Recipe labels and opening a recipe in Blizzard's own list.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

local CHAIN_ICON = "Interface\\Icons\\INV_Misc_Gear_01"

local function hasCraftedReagent(result)
  for _, reagent in ipairs(result.reagents) do
    if reagent.source == "craft" then
      return true
    end
  end
  return false
end

-- Cooldown, chain and recipe icons, then the name.
local function recipeLabel(result)
  local recipe = result.recipe
  local prefix = ""
  if recipe.hasCooldown then
    prefix = prefix .. Style.InlineIcon(internal.COOLDOWN_ICON, Panel.fontSize)
  end
  if hasCraftedReagent(result) then
    prefix = prefix .. Style.InlineIcon(CHAIN_ICON, Panel.fontSize)
  end
  if recipe.icon then
    prefix = prefix .. Style.InlineIcon(recipe.icon, Panel.fontSize + 2)
  end
  return prefix .. recipe.name
end

-- Selects a recipe in Blizzard's own list, which shows its schematic.
-- C_TradeSkillUI.OpenRecipe is protected, so the list does it instead.
local function selectRecipe(recipeID, name)
  local list = ns.Integrations.Blizzard.RecipeList()
  local info
  if list and type(list.SelectRecipe) == "function" then
    info = ns.Integrations.Blizzard.RecipeInfo(recipeID)
  end
  if type(info) ~= "table" or not pcall(list.SelectRecipe, list, info, true) then
    Style.Chat("pick " .. (name or "it") .. " in the list.")
  end
end

-- A recipe row click: over to Blizzard's view, with that recipe selected.
-- Ranked across every profession, the recipe's own may not be open.
local function openRecipe(result)
  if not result then
    return
  end
  if Panel.scope == "all" then
    Style.Chat("open " .. (result.recipe.professionName or "its profession") .. " to see " .. result.recipe.name .. ".")
    return
  end
  if ns.Hub.SwitchToBlizzard() then
    selectRecipe(result.recipe.id, result.recipe.name)
  end
end

internal.recipeLabel = recipeLabel
internal.selectRecipe = selectRecipe
internal.openRecipe = openRecipe
