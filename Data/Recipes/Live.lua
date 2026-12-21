local _, ns = ...

-- Recipe state read live, never cached: it changes as the player moves,
-- crafts and casts.
local Recipes = ns.Recipes
local blizzard = ns.Integrations.Blizzard

-- The name of the first thing a recipe needs nearby that is missing right
-- now, such as "Fermenter" or "Anvil", or nil when nothing blocks it.
function Recipes.UnmetRequirement(recipeID)
  for _, requirement in ipairs(blizzard.Requirements(recipeID)) do
    if requirement.met == false then
      return requirement.name or "something nearby"
    end
  end
  return nil
end

-- A recipe with charges is only on cooldown once they run out. The book
-- page asks for other professions' recipes, which the client may refuse
-- outside their window; the adapter returns nothing then.
function Recipes.IsOnCooldown(recipeID)
  local remaining, _, charges, maxCharges = blizzard.RecipeCooldown(recipeID)
  if remaining == nil then
    return false
  end
  if (maxCharges or 0) > 0 and (charges or 0) > 0 then
    return false
  end
  return true
end

-- A recipe's cast time in ms, or nil when unknown. An instant cast is 0.
function Recipes.CastTime(recipeID)
  local info = blizzard.SpellInfo(recipeID)
  return info and info.castTime or nil
end

function Recipes.IsCasting()
  return blizzard.IsCasting()
end
