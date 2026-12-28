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

-- Parking: the window stays open but is held off screen, so its profession
-- keeps working while the hub shows. Blizzard places the window again each
-- time it opens, so one SetPoint does not stick; a hook moves it back. The
-- window cannot be moved in combat. TSM parks it the same way.
local OFF_SCREEN = 100000
-- Where TSM puts the window when Blizzard never placed it.
local DEFAULT_X, DEFAULT_Y = 15, -116

local parked = false
local moving = false
local hookedFrame
-- { point, relativeTo, relativePoint, x, y }: Blizzard's last placement.
local blizzardPoint

local function inCombat()
  return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
end

-- An off-screen point is another addon parking the window, not Blizzard.
local function savePoint(frame)
  local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
  if point and x ~= OFF_SCREEN then
    blizzardPoint = { point, relativeTo, relativePoint, x, y }
  end
end

-- True if it moved. `moving` keeps our own SetPoint out of the hook.
local function moveTo(frame, point, relativeTo, relativePoint, x, y)
  moving = true
  local ok = pcall(function()
    frame:ClearAllPoints()
    frame:SetPoint(point, relativeTo, relativePoint, x, y)
  end)
  moving = false
  return ok
end

local function moveOffScreen(frame)
  return moveTo(frame, "TOPLEFT", UIParent, "TOPLEFT", OFF_SCREEN, OFF_SCREEN)
end

local function onSetPoint(frame)
  if moving or not parked then
    return
  end
  savePoint(frame)
  if not inCombat() then
    moveOffScreen(frame)
  end
end

local function hook(frame)
  if hookedFrame == frame then
    return true
  end
  if type(hooksecurefunc) ~= "function" or not pcall(hooksecurefunc, frame, "SetPoint", onSetPoint) then
    return false
  end
  hookedFrame = frame
  return true
end

-- Holds the window off screen. True if it is parked now; false with no
-- window or in combat, where a later call has to finish the job.
function Adapter.ParkFrame()
  local frame = Adapter.Frame()
  if not frame or inCombat() or not hook(frame) then
    return false
  end
  if not parked and not pcall(savePoint, frame) then
    return false
  end
  parked = moveOffScreen(frame)
  return parked
end

-- Puts the window back where Blizzard last placed it. True if it is
-- unparked now; false with no window or in combat.
function Adapter.UnparkFrame()
  local frame = Adapter.Frame()
  if not frame or type(frame.SetPoint) ~= "function" or inCombat() then
    return false
  end
  if not parked then
    return true
  end
  local moved
  if blizzardPoint then
    moved = moveTo(frame, unpack(blizzardPoint, 1, 5))
  else
    moved = moveTo(frame, "TOPLEFT", UIParent, "TOPLEFT", DEFAULT_X, DEFAULT_Y)
  end
  parked = not moved
  return moved
end

-- Closes the open profession and its window. CloseTradeSkill leaves the book
-- page up, so that is hidden here, except in combat. True if the window ends
-- up hidden; false with no window.
function Adapter.CloseProfession()
  local api = C_TradeSkillUI
  if type(api) == "table" and type(api.CloseTradeSkill) == "function" then
    pcall(api.CloseTradeSkill)
  end
  local frame = Adapter.Frame()
  if not frame or type(frame.IsShown) ~= "function" then
    return false
  end
  if Adapter.IsShown() and not inCombat() and type(HideUIPanel) == "function" then
    pcall(HideUIPanel, frame)
  end
  -- Read directly: Adapter.IsShown() is also false when the read fails.
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and not shown
end
