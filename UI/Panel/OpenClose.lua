local _, ns = ...

-- Open and close: every caller goes through these. Nothing else shows or
-- hides the overlay frame.
local Panel = ns.Panel
local internal = Panel.internal

-- Shows the overlay over the visible page, crafting or book. Returns false
-- when neither is on screen. `remember` saves it as the player's choice.
function Panel.Open(remember)
  local page, scope = internal.visiblePage()
  if not Panel.frame or not page then
    ns.Debug.Log("open refused: frame", Panel.frame ~= nil, "scope", scope)
    return false
  end
  ns.SideTab.Claim()
  internal.placeOverlay(Panel.frame, page)
  Panel.frame:Show()
  internal.raiseAbove(Panel.frame, page)
  -- The page may still be laying out its children.
  C_Timer.After(0.2, function()
    if Panel.frame:IsVisible() then
      internal.raiseAbove(Panel.frame, page)
    end
  end)
  ns.Debug.Log("open: scope", scope, "shown", Panel.frame:IsShown(), "visible", Panel.frame:IsVisible(),
    "size", Panel.frame:GetSize())
  Panel.Render()
  -- Results ranked for the other page are replaced shortly.
  if scope ~= Panel.scope then
    ns.RequestRefresh()
  end
  if remember then
    MarginatorDB.overlayShown = true
  end
  ns.Tracker.Refresh()
  return true
end

function Panel.Close(remember)
  ns.Debug.Log("close, remember", remember, "from", ns.Debug.Caller())
  if Panel.frame then
    Panel.frame:Hide()
  end
  ns.SideTab.Release()
  if remember then
    MarginatorDB.overlayShown = false
  end
  ns.Tracker.Refresh()
end

-- IsVisible, not IsShown: a hidden profession window hides the overlay
-- while leaving it shown.
function Panel.Toggle(remember)
  local frame = Panel.frame
  ns.Debug.Log("toggle: shown", frame and frame:IsShown(), "visible", frame and frame:IsVisible())
  if Panel.frame and Panel.frame:IsVisible() then
    Panel.Close(remember)
    return true
  end
  return Panel.Open(remember)
end
