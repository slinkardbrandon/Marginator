local _, ns = ...

-- Reads the recipes of the open profession into plain tables that Core can
-- consume.
local Recipes = {}
ns.Recipes = Recipes

local function outputItemID(recipeID)
  local output = C_TradeSkillUI.GetRecipeOutputItemData(recipeID, {})
  if not output then
    return nil
  end
  if output.itemID then
    return output.itemID
  end
  if output.hyperlink then
    return tonumber(output.hyperlink:match("item:(%d+)"))
  end
  return nil
end

local function readReagents(schematic)
  local reagents = {}
  for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
    local first = slot.reagents and slot.reagents[1]
    if slot.reagentType == Enum.CraftingReagentType.Basic and first and first.itemID then
      reagents[#reagents + 1] = {
        itemID = first.itemID,
        quantity = slot.quantityRequired or 1,
      }
    end
  end
  return reagents
end

-- Returns onCooldown, hasCooldown.
-- The game only reports a cooldown while it is running, so "has a cooldown"
-- is inferred: it is running now, the recipe uses charges, the spell has a
-- base cooldown, the cooldown table lists it, or we saw it on cooldown before
-- and saved that.
local function readCooldown(recipeID)
  local remaining, maxCharges
  if C_TradeSkillUI.GetRecipeCooldown then
    local _
    remaining, _, _, maxCharges = C_TradeSkillUI.GetRecipeCooldown(recipeID)
  end
  local onCooldown = remaining ~= nil

  local seen = MarginatorDB.cooldownRecipes
  if onCooldown then
    seen[recipeID] = true
  end

  local baseCooldown = GetSpellBaseCooldown and GetSpellBaseCooldown(recipeID) or 0
  local hasCooldown = onCooldown
    or seen[recipeID] == true
    or (maxCharges or 0) > 0
    or (baseCooldown or 0) > 0
    or ns.Cooldown.Of(recipeID, ns.cooldowns) ~= nil
  return onCooldown, hasCooldown
end

-- One recipe of the open window, learned or not, or nil when it can't be
-- read or makes no item. `learned` is the client's flag as is: nil means the
-- recipe is still loading.
function Recipes.ReadOne(recipeID)
  local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
  if not info then
    return nil
  end
  local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
  if not schematic then
    return nil
  end
  local itemID = outputItemID(recipeID)
  if not itemID then
    return nil
  end
  local onCooldown, hasCooldown = readCooldown(recipeID)
  return {
    id = recipeID,
    name = info.name or ("Recipe " .. recipeID),
    icon = info.icon,
    outputItemID = itemID,
    yield = schematic.quantityMin or 1,
    learned = info.learned,
    reagents = readReagents(schematic),
    onCooldown = onCooldown,
    hasCooldown = hasCooldown,
  }
end

-- The name of the first thing a recipe needs nearby that is missing right
-- now, such as "Fermenter" or "Anvil", or nil when nothing blocks it.
-- Read live, not cached: it changes as the player walks around.
function Recipes.UnmetRequirement(recipeID)
  if not C_TradeSkillUI.GetRecipeRequirements then
    return nil
  end
  local requirements = C_TradeSkillUI.GetRecipeRequirements(recipeID)
  if type(requirements) ~= "table" then
    return nil
  end
  for _, requirement in ipairs(requirements) do
    if requirement.met == false then
      return requirement.name or "something nearby"
    end
  end
  return nil
end

-- The ID, name, rank and max rank of the profession whose window is open,
-- or nil when the client cannot say. The parent is preferred, which keeps
-- the ID stable when the client reports a child skill line.
local function baseProfession()
  if not C_TradeSkillUI.GetBaseProfessionInfo then
    return nil
  end
  local info = C_TradeSkillUI.GetBaseProfessionInfo()
  if not info then
    return nil
  end
  return info.parentProfessionID or info.professionID, info.parentProfessionName or info.professionName,
    info.skillLevel, info.maxSkillLevel
end

-- Returns professionID, name, rank, maxRank of the open window, or nil.
function Recipes.OpenProfession()
  return baseProfession()
end

-- True when the profession window is showing this profession's recipes. A
-- nil ID on either side cannot be compared, so any open crafting page counts.
-- The book page shows no recipes to craft from.
function Recipes.IsProfessionOpen(professionID)
  if not ProfessionsFrame or not ProfessionsFrame:IsShown() then
    return false
  end
  local page = ProfessionsFrame.CraftingPage
  if page and not page:IsVisible() then
    return false
  end
  if professionID == nil then
    return true
  end
  local openID = baseProfession()
  if openID == nil then
    return true
  end
  return openID == professionID
end

-- Read live. A recipe with charges is only on cooldown once they run out.
-- The book page asks for other professions' recipes, which the client may
-- refuse outside their window, so the call is guarded.
function Recipes.IsOnCooldown(recipeID)
  if not C_TradeSkillUI.GetRecipeCooldown then
    return false
  end
  local ok, remaining, _, charges, maxCharges = pcall(C_TradeSkillUI.GetRecipeCooldown, recipeID)
  if not ok or remaining == nil then
    return false
  end
  if (maxCharges or 0) > 0 and (charges or 0) > 0 then
    return false
  end
  return true
end

-- A recipe's cast time in ms, or nil when unknown. An instant cast is 0.
-- Same call TSM uses on Forever (LibTSMWoW/Source/API/Spell.lua).
function Recipes.CastTime(recipeID)
  if not (C_Spell and C_Spell.GetSpellInfo) then
    return nil
  end
  local info = C_Spell.GetSpellInfo(recipeID)
  return info and info.castTime or nil
end

function Recipes.IsCasting()
  return UnitCastingInfo ~= nil and UnitCastingInfo("player") ~= nil
end

-- The open window's learned recipes, read live.
function Recipes.Read()
  local professionID, professionName = baseProfession()
  local recipes = {}
  for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
    local recipe = Recipes.ReadOne(recipeID)
    if recipe and recipe.learned == true then
      recipe.professionID = professionID
      recipe.professionName = professionName
      recipes[#recipes + 1] = recipe
    end
  end
  return recipes
end

-- The first recipe wins when two recipes make the same item.
function Recipes.IndexByOutput(recipes)
  local index = {}
  for _, recipe in ipairs(recipes) do
    if not index[recipe.outputItemID] then
      index[recipe.outputItemID] = recipe
    end
  end
  return index
end
