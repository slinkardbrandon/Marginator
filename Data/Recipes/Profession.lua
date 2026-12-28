local _, ns = ...

-- Which profession the window shows, and whether it shows one.
local Recipes = ns.Recipes
local blizzard = ns.Integrations.Blizzard

-- Returns professionID, name, rank, maxRank of the open window, or nil when
-- the client cannot say. The parent is preferred, which keeps the ID stable
-- when the client reports a child skill line. The client reports ID 0 with
-- an empty name while it has no profession; that counts as none.
function Recipes.OpenProfession()
  local info = blizzard.BaseProfession()
  if not info then
    return nil
  end
  local id, name = info.parentProfessionID, info.parentProfessionName
  if not id or id == 0 then
    id, name = info.professionID, info.professionName
  end
  if not id or id == 0 then
    return nil
  end
  return id, name or info.professionName, info.skillLevel, info.maxSkillLevel
end

-- True when the profession window is showing this profession's recipes. A
-- nil ID on either side cannot be compared, so any open crafting page counts.
-- ID 0 is the client saying none is open. The book page shows no recipes to
-- craft from.
function Recipes.IsProfessionOpen(professionID)
  if not blizzard.IsShown() then
    return false
  end
  local page = blizzard.CraftingPage()
  if page and not page:IsVisible() then
    return false
  end
  if professionID == nil then
    return true
  end
  local openID = Recipes.OpenProfession()
  if openID == nil then
    local info = blizzard.BaseProfession()
    return not (info and (info.professionID == 0 or info.parentProfessionID == 0))
  end
  return openID == professionID
end
