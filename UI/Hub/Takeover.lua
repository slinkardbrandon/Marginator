local _, ns = ...

-- Taking over from Blizzard's profession window: it opens, updates and
-- closes, and the hub follows. Core/Hub.lua decides; this gathers the facts
-- and acts on the answer.
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local blizzard = ns.Integrations.Blizzard

-- Switching professions closes one just before the next opens.
local CLOSE_DELAY = 0.1

-- Left of TSM's own switch button.
local SWITCH_X, SWITCH_Y = -110, -4
-- Above everything on Blizzard's title bar, which would take the clicks. The
-- offset TSM uses for its button there.
local SWITCH_LEVEL = 600

local function isShown(page)
  return page ~= nil and page:IsShown() == true
end

local function bookShown()
  return isShown(blizzard.BookPage()) and not isShown(blizzard.CraftingPage())
end

-- The profession Blizzard's window has open, or nil. The client can keep
-- naming the last one with the window closed or on the book page.
function Hub.OpenProfession()
  if not blizzard.IsShown() or bookShown() then
    return nil
  end
  return (ns.Recipes.OpenProfession())
end

function internal.batchRunning()
  return Hub.BatchRunning(ns.GetQueue())
end

-- Another player's, a guild's or an NPC's window.
function internal.isForeign()
  return blizzard.IsShown() and blizzard.IsForeignWindow()
end

function Hub.Sync()
  if not internal.frame then
    return
  end
  local professionID = Hub.OpenProfession()
  if professionID and not internal.isForeign() then
    state.recentProfessionID = professionID
  end
  local onBook = blizzard.IsShown() and bookShown()
  local answer = Hub.OnSync({
    professionID = professionID,
    frameShown = blizzard.IsShown(),
    bookShown = onBook,
    entryKind = state.entry.kind,
    foreign = internal.isForeign(),
    preferBlizzard = state.preferBlizzard,
    inCombat = internal.locked(),
    hubShown = Hub.IsShown(),
    dismissed = state.dismissed,
    lastProfessionID = state.lastProfessionID,
  })
  ns.Debug.Log("sync:", answer, "profession", professionID, "book", onBook, "dismissed", state.dismissed)
  if onBook then
    -- That profession is closed, so opening it again lands on it.
    state.lastProfessionID = nil
  end
  if answer == "blizzard" then
    blizzard.UnparkFrame()
    internal.hideForBlizzard()
  elseif answer == "land" then
    blizzard.ParkFrame()
    state.lastProfessionID = professionID
    internal.land(professionID)
  elseif answer == "stay" then
    blizzard.ParkFrame()
    -- The open profession may have changed under the Queue, All,
    -- History or Settings entry.
    if professionID ~= internal.railProfessionID then
      internal.railProfessionID = professionID
      internal.refreshRail()
    end
  end
end

-- The player opened a profession or the book.
function Hub.ProfessionShown()
  state.dismissed = false
  Hub.Sync()
end

local function onClosed()
  local professionID = Hub.OpenProfession()
  if not professionID then
    state.lastProfessionID = nil
  end
  local answer = Hub.OnProfessionClosed({
    hubShown = Hub.IsShown(),
    professionID = professionID,
    frameShown = blizzard.IsShown(),
    atService = state.atAuctionHouse or blizzard.IsBankOpen(),
    entryKind = state.entry.kind,
  })
  ns.Debug.Log("profession closed:", answer)
  if answer == "land" then
    internal.land(nil)
  elseif answer == "stay" then
    Hub.Show(state.entry, state.tab)
  elseif answer == "close" then
    Hub.Close()
  end
end

function Hub.ProfessionClosed()
  if internal.frame then
    C_Timer.After(CLOSE_DELAY, onClosed)
  end
end

-- PLAYER_REGEN_DISABLED fires just before lockdown, the last moment the
-- secure buttons can be hidden.
function Hub.CombatStarted()
  internal.hideSecure()
  internal.inCombat = true
  if Hub.IsShown() then
    internal.refreshRail()
  end
  Hub.RefreshRecipe()
end

function Hub.CombatEnded()
  internal.inCombat = false
  if not internal.frame then
    return
  end
  if state.dismissed and blizzard.IsShown() then
    -- Closing the hub in combat could not hide Blizzard's window.
    blizzard.CloseProfession()
  end
  if not state.preferBlizzard and not internal.isForeign() then
    blizzard.ParkFrame()
  end
  Hub.Sync()
  if Hub.IsShown() then
    internal.refreshRail()
  end
  Hub.RefreshRecipe()
end

local function buildSwitchBack(professionsFrame)
  local button = CreateFrame("Button", "MarginatorSwitchButton", professionsFrame, "UIPanelButtonTemplate")
  button:SetSize(80, 20)
  button:SetPoint("TOPRIGHT", professionsFrame, "TOPRIGHT", SWITCH_X, SWITCH_Y)
  button:SetFrameLevel(professionsFrame:GetFrameLevel() + SWITCH_LEVEL)
  button:SetText("Marginator")
  button:SetScript("OnClick", function() Hub.Request() end)
end

-- Runs once, when Blizzard's profession window first exists.
function Hub.InitTakeover()
  local professionsFrame = blizzard.Frame()
  if not state.preferBlizzard then
    blizzard.ParkFrame()
  end
  professionsFrame:HookScript("OnShow", function()
    Hub.ProfessionShown()
    ns.RequestRefresh()
  end)
  professionsFrame:HookScript("OnHide", Hub.ProfessionClosed)
  -- Moving between a profession and the book may fire no event of its own.
  -- One frame later, when the other page has hidden.
  for _, page in pairs({ blizzard.CraftingPage(), blizzard.BookPage() }) do
    page:HookScript("OnShow", function()
      C_Timer.After(0, Hub.Sync)
      ns.RequestRefresh()
    end)
  end
  buildSwitchBack(professionsFrame)
end
