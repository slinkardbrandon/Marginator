local _, ns = ...

-- Reads recipes of the open window into plain tables.
local Recipes = ns.Recipes
local blizzard = ns.Integrations.Blizzard

local function outputItemID(recipeID)
  local output = blizzard.OutputItemData(recipeID)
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
  local remaining, _, _, maxCharges = blizzard.RecipeCooldown(recipeID)
  local onCooldown = remaining ~= nil

  local seen = MarginatorDB.cooldownRecipes
  if onCooldown then
    seen[recipeID] = true
  end

  local baseCooldown = blizzard.BaseCooldown(recipeID) or 0
  local hasCooldown = onCooldown
    or seen[recipeID] == true
    or (maxCharges or 0) > 0
    or (baseCooldown or 0) > 0
    or ns.Cooldown.Of(recipeID, ns.cooldowns) ~= nil
  return onCooldown, hasCooldown
end

-- One recipe of the open window, learned or not, or nil when it can't be
-- read or makes no item. `learned` is the client's flag as is: nil means the
-- recipe is still loading. `difficulty` is the client's too: 0 orange,
-- 1 yellow, 2 green, 3 grey.
function Recipes.ReadOne(recipeID)
  local info = blizzard.RecipeInfo(recipeID)
  if not info then
    return nil
  end
  local schematic = blizzard.RecipeSchematic(recipeID)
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
    difficulty = info.relativeDifficulty,
  }
end

-- The open window's learned recipes, read live.
function Recipes.Read()
  local professionID, professionName, rank, maxRank = Recipes.OpenProfession()
  local recipes = {}
  for _, recipeID in ipairs(blizzard.AllRecipeIDs()) do
    local recipe = Recipes.ReadOne(recipeID)
    if recipe and recipe.learned == true then
      recipe.professionID = professionID
      recipe.professionName = professionName
      recipe.skillUp = ns.SkillUp.Level(recipe.difficulty, rank, maxRank)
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
