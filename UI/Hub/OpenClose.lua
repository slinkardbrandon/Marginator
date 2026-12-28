local _, ns = ...

-- Showing, closing and switching: every caller goes through these. Nothing
-- else shows or hides the hub.
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local Style = ns.Style
local blizzard = ns.Integrations.Blizzard

local hidingForBlizzard = false

function Hub.IsShown()
  return internal.frame ~= nil and internal.frame:IsShown() == true
end

-- True while the hub shows the queue, which the tracker would repeat.
function Hub.QueueShown()
  return Hub.IsShown() and state.entry.kind == "queue"
end

-- `tab` nil means the tab the player last clicked.
function Hub.Show(entry, tab)
  if not internal.frame then
    return
  end
  state.dismissed = false
  state.entry = entry
  state.tab = tab or Hub.Tab(MarginatorDB.hub.tab)
  internal.railProfessionID = Hub.OpenProfession()
  ns.Debug.Log("hub show:", entry.kind, entry.professionID, "tab", state.tab)
  internal.frame:Show()
  internal.refreshRail()
  ns.Panel.Render()
  ns.Tracker.Refresh()
  ns.RecipePanel.Refresh()
  ns.RequestRefresh()
end

local function inCombat()
  return internal.inCombat or (InCombatLockdown and InCombatLockdown())
end

-- The player asked for the hub, on `entry` or wherever it lands.
function Hub.Request(entry)
  if internal.isForeign() then
    Style.Chat("Close the other player's profession first.")
    return
  end
  if state.preferBlizzard and inCombat() then
    Style.Chat("Can't switch views in combat.")
    return
  end
  state.preferBlizzard = false
  blizzard.ParkFrame()
  local professionID = Hub.OpenProfession()
  state.lastProfessionID = professionID
  if entry then
    Hub.Show(entry)
  else
    Hub.Show(Hub.Land(professionID, internal.batchRunning()))
  end
end

-- Closes the hub and the profession with it.
function Hub.Close()
  if internal.frame then
    internal.frame:Hide()
  end
end

function Hub.Toggle()
  if Hub.IsShown() then
    Hub.Close()
  else
    Hub.Request()
  end
end

-- Hides the hub and leaves the profession open in Blizzard's window.
function internal.hideForBlizzard()
  if not Hub.IsShown() then
    return
  end
  hidingForBlizzard = true
  internal.frame:Hide()
  hidingForBlizzard = false
  ns.RecipePanel.Refresh()
  ns.RequestRefresh()
end

-- Returns true if Blizzard's window took over. Lasts until the player
-- switches back or reloads.
function Hub.SwitchToBlizzard()
  if inCombat() then
    Style.Chat("Can't switch views in combat.")
    return false
  end
  if not blizzard.IsShown() then
    return false
  end
  state.preferBlizzard = true
  blizzard.UnparkFrame()
  internal.hideForBlizzard()
  return true
end

local function onHide(self)
  -- Still shown means only UIParent was hidden: Alt-Z or a cinematic.
  if self:IsShown() then
    return
  end
  internal.hideSecure()
  ns.Tracker.Refresh()
  if hidingForBlizzard then
    return
  end
  state.dismissed = true
  blizzard.CloseProfession()
end

-- Builds the hub and the views in it. Needs saved variables.
function Hub.Init()
  if internal.frame then
    return
  end
  internal.buildFrame()
  internal.buildTabs()
  internal.buildRail()
  ns.Panel.Init()
  internal.frame:SetScript("OnHide", onHide)
  internal.frame:SetScript("OnShow", internal.placeSecure)
  -- ESC closes every frame named here.
  if type(UISpecialFrames) == "table" then
    table.insert(UISpecialFrames, "MarginatorHub")
  end
  ns.Integrations.TSM.OnCraftingUI(function(shown)
    if shown and not MarginatorDB.hub.tsmHintShown then
      MarginatorDB.hub.tsmHintShown = true
      Style.Chat("TSM's crafting window is open too. Click its switch button to use the default UI, "
        .. "and Marginator takes over from there.")
    end
  end)
end
