local _, ns = ...

-- Blizzard's profession window and the parts of it Marginator hooks or
-- covers. It loads on demand, so every accessor is nil until the player
-- first opens a profession. Frames are tables; anything else is nil.
local Adapter = ns.Integrations.Blizzard

local function child(parent, key)
  local value = type(parent) == "table" and parent[key]
  if type(value) == "table" then
    return value
  end
end

function Adapter.Frame()
  local frame = ProfessionsFrame
  if type(frame) == "table" then
    return frame
  end
end

function Adapter.IsShown()
  local frame = Adapter.Frame()
  if not frame or type(frame.IsShown) ~= "function" then
    return false
  end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown == true
end

-- The recipe list and schematic page.
function Adapter.CraftingPage()
  return child(Adapter.Frame(), "CraftingPage")
end

-- Forever's profession overview.
function Adapter.BookPage()
  return child(Adapter.Frame(), "BookPage")
end

function Adapter.RecipeList()
  return child(Adapter.CraftingPage(), "RecipeList")
end

function Adapter.SchematicForm()
  return child(Adapter.CraftingPage(), "SchematicForm")
end

-- The side strip shared with other addons. UI/SideTab.lua creates it when
-- no addon has yet.
function Adapter.TabSideBar()
  local bar = ProfessionsFrameTabSideBar
  if type(bar) == "table" then
    return bar
  end
end
