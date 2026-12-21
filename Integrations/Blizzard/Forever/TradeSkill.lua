local _, ns = ...

-- C_TradeSkillUI: the recipes of the profession window that is open. Calls
-- pass their values through unchanged; every one runs inside pcall and
-- returns nothing when the client lacks the function or it throws.
local Adapter = ns.Integrations.Blizzard

local function pass(ok, ...)
  if ok then
    return ...
  end
end

local function call(name, ...)
  local api = C_TradeSkillUI
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return
  end
  return pass(pcall(fn, ...))
end

local function list(name, ...)
  local result = call(name, ...)
  if type(result) ~= "table" then
    return {}
  end
  return result
end

-- The open window's recipe IDs, learned or not. A recipe ID is a spell ID.
function Adapter.AllRecipeIDs()
  return list("GetAllRecipeIDs")
end

function Adapter.RecipeInfo(recipeID)
  return call("GetRecipeInfo", recipeID)
end

-- The schematic for a first craft, not a recraft.
function Adapter.RecipeSchematic(recipeID)
  return call("GetRecipeSchematic", recipeID, false)
end

-- The item a recipe makes, with no reagents chosen.
function Adapter.OutputItemData(recipeID)
  return call("GetRecipeOutputItemData", recipeID, {})
end

-- remaining, isDayCooldown, charges, maxCharges. Nil unless a cooldown runs.
function Adapter.RecipeCooldown(recipeID)
  return call("GetRecipeCooldown", recipeID)
end

-- Things a recipe needs nearby: { { name, met }, ... }.
function Adapter.Requirements(recipeID)
  return list("GetRecipeRequirements", recipeID)
end

function Adapter.BaseProfession()
  return call("GetBaseProfessionInfo")
end

-- skillLineID, skillLineName, parentSkillLineID.
function Adapter.LineForRecipe(recipeID)
  return call("GetTradeSkillLineForRecipe", recipeID)
end

-- True for another player's, a guild's or an NPC's window.
function Adapter.IsForeignWindow()
  if call("IsTradeSkillLinked") or call("IsTradeSkillGuild") or call("IsNPCCrafting") then
    return true
  end
  return false
end

-- Needs a hardware event: only call it from a click or key press.
function Adapter.Craft(recipeID, count)
  call("CraftRecipe", recipeID, count)
end
