local _, ns = ...

-- The window: title bar, body, size and position.
local Hub = ns.Hub
local internal = Hub.internal
local Style = ns.Style
local THEME = Style.THEME

-- Tuned for a 10px font and scaled with the font size.
local BASE_WIDTH, BASE_HEIGHT = 640, 400
local BASE_MIN_HEIGHT = 260
local BASE_RAIL, BASE_RAIL_EXPANDED = 40, 130
-- The width the queue rows are built for.
local BASE_CONTENT_MIN = 410
local BASE_PANE = 200
local BASE_BUTTON_WIDTH = 90

-- One side of the 10 that Hub.MinWidth and Hub.Split set aside.
local EDGE = 5
-- Keeps the content's bottom buttons clear of the resize grip.
local BOTTOM_EDGE = 10
-- Above the content, which is several frames deep.
local GRIP_LEVEL = 50

local frame
local paneWanted = false
-- Set while the pane's room is temporary (Core/Pane.lua).
internal.widened = nil

local function scaled(value)
  return Style.Scaled(value, internal.fontSize)
end

local function railWidth()
  return scaled(MarginatorDB.hub.railExpanded and BASE_RAIL_EXPANDED or BASE_RAIL)
end

-- The least width that keeps the content's minimum, beside an open pane.
local function minWidth()
  return Hub.MinWidth(railWidth(), scaled(BASE_CONTENT_MIN)) + (paneWanted and scaled(BASE_PANE) or 0)
end

-- Never larger than the screen, so a large font still fits.
local function bounds()
  local maxWidth, maxHeight = UIParent:GetWidth(), UIParent:GetHeight()
  return {
    minWidth = math.min(minWidth(), maxWidth),
    minHeight = math.min(scaled(BASE_MIN_HEIGHT), maxHeight),
    maxWidth = maxWidth,
    maxHeight = maxHeight,
  }
end

local function anchor()
  local saved = MarginatorDB.hub
  frame:ClearAllPoints()
  if saved.x and saved.y then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- Screen pixels per unit of the hub's own size.
local function pixelScale()
  local scale = frame:GetEffectiveScale()
  if type(GetPhysicalScreenSize) == "function" then
    local _, height = GetPhysicalScreenSize()
    if type(height) == "number" and height > 0 then
      return scale * height / 768
    end
  end
  return scale
end

-- Saves the size and position on whole pixels, so 1px lines stay even. The
-- width saved is the player's own, not one the pane widened to.
local function savePlacement()
  local left, top = frame:GetLeft(), frame:GetTop()
  if not left or not top then
    return
  end
  local saved, scale = MarginatorDB.hub, pixelScale()
  local width = frame:GetWidth()
  saved.width = Hub.Snap(ns.Pane.SavedWidth(width, internal.widened), scale)
  saved.height = Hub.Snap(frame:GetHeight(), scale)
  saved.x = Hub.Snap(left, scale)
  saved.y = Hub.Snap(top, scale)
  -- Moving or sizing a named frame makes the client save its layout too, and
  -- that copy would keep the pane's temporary width.
  if frame.SetUserPlaced then
    frame:SetUserPlaced(false)
  end
  frame:SetSize(Hub.Snap(width, scale), saved.height)
  anchor()
end

local function layoutBody()
  local rail = railWidth()
  internal.rail:SetWidth(rail)
  -- Forced: on a screen too narrow for both, the list gives way.
  local contentWidth, paneShown = Hub.Split(frame:GetWidth(), rail, scaled(BASE_PANE), paneWanted,
    scaled(BASE_CONTENT_MIN), true)
  Hub.content:SetWidth(math.max(contentWidth, 1))
  internal.pane:SetShown(paneShown)
end

local function applyBounds()
  local limits = bounds()
  if frame.SetResizeBounds then
    frame:SetResizeBounds(limits.minWidth, limits.minHeight, limits.maxWidth, limits.maxHeight)
  end
  return limits
end

-- Makes room for the open pane, to the right. Saves nothing.
local function widenForPane()
  local width = frame:GetWidth()
  local newWidth
  newWidth, internal.widened = ns.Pane.Widen(width, minWidth(), UIParent:GetWidth(), internal.widened)
  if newWidth == width then
    return
  end
  -- A hub that was never moved is centred, and would grow both ways.
  local left, top = frame:GetLeft(), frame:GetTop()
  if left and top then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
  frame:SetWidth(newWidth)
end

-- Opens or closes the right pane. The window widens when the pane does not
-- fit, and goes back when it closes unless the player resized it meanwhile.
function Hub.SetPane(shown)
  shown = shown == true
  if shown == paneWanted then
    return
  end
  paneWanted = shown
  if shown then
    widenForPane()
    applyBounds()
  else
    local limits = applyBounds()
    frame:SetWidth(ns.Pane.CloseWidth(frame:GetWidth(), internal.widened, limits.minWidth))
    internal.widened = nil
    anchor()
  end
  layoutBody()
  internal.placeSecure()
end

-- Widens the window when the expanded rail would squeeze the content.
-- Collapsing it again leaves the width alone.
function internal.setRailExpanded(expanded)
  MarginatorDB.hub.railExpanded = expanded
  if paneWanted then
    widenForPane()
    applyBounds()
  else
    local limits = applyBounds()
    if frame:GetWidth() < limits.minWidth then
      frame:SetWidth(limits.minWidth)
      savePlacement()
    end
  end
  layoutBody()
end

-- A flat button in the hub's look.
function internal.flatButton(parent, label, width, height, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  Style.Fill(button, THEME.TAB)
  Style.Outline(button, THEME.TAB_EDGE)
  button.Text = Style.CreateText(button, "GameFontHighlight", "CENTER", internal.fontSize)
  button.Text:SetAllPoints(button)
  button.Text:SetText(label)
  Style.SetColor(button.Text, THEME.TAB_TEXT)
  button:SetScript("OnEnter", function(self) Style.SetColor(self.Text, THEME.TAB_TEXT_ACTIVE) end)
  button:SetScript("OnLeave", function(self) Style.SetColor(self.Text, THEME.TAB_TEXT) end)
  button:SetScript("OnClick", onClick)
  return button
end

-- Greys a button out while it does nothing.
function internal.setEnabled(button, enabled)
  button:SetEnabled(enabled)
  button:SetAlpha(enabled and 1 or 0.4)
end

local function buildTitleBar()
  local fontSize = internal.fontSize
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetHeight(fontSize + 14)
  bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
  Style.Fill(bar, THEME.TITLE_BAR)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function()
    internal.hideSecure()
    frame:StartMoving()
  end)
  bar:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    savePlacement()
    internal.placeSecure()
  end)

  local title = Style.CreateText(bar, "GameFontNormal", "LEFT", fontSize)
  title:SetPoint("LEFT", bar, "LEFT", 8, 0)
  title:SetText("Marginator")
  Style.SetColor(title, THEME.HEADER_TEXT)

  local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
  close:SetSize(fontSize + 12, fontSize + 12)
  close:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
  close:SetScript("OnClick", function() Hub.Close() end)

  internal.blizzardButton = internal.flatButton(bar, "Blizzard view", scaled(BASE_BUTTON_WIDTH), fontSize + 8,
    function() Hub.SwitchToBlizzard() end)
  internal.blizzardButton:SetPoint("RIGHT", close, "LEFT", -6, 0)
  return bar
end

-- The switch only leads somewhere while Blizzard's window is open.
function internal.refreshBlizzardButton()
  internal.setEnabled(internal.blizzardButton, ns.Integrations.Blizzard.IsShown())
end

-- Builds the window, hidden. Needs saved variables.
function internal.buildFrame()
  -- Read once. Changing it needs a /reload.
  internal.fontSize = Style.FontSize()

  frame = CreateFrame("Frame", "MarginatorHub", UIParent)
  internal.frame = frame
  frame:Hide()
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  Style.Fill(frame, THEME.WINDOW)
  Style.Outline(frame, THEME.OUTLINE)

  local titleBar = buildTitleBar()

  local rail = CreateFrame("Frame", nil, frame)
  internal.rail = rail
  rail:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", EDGE - 1, -EDGE)
  rail:SetPoint("BOTTOM", frame, "BOTTOM", 0, BOTTOM_EDGE)
  Style.Fill(rail, THEME.PANEL)

  local content = CreateFrame("Frame", nil, frame)
  Hub.content = content
  content:SetPoint("TOPLEFT", rail, "TOPRIGHT", 0, 0)
  content:SetPoint("BOTTOMLEFT", rail, "BOTTOMRIGHT", 0, 0)

  local pane = CreateFrame("Frame", nil, frame)
  internal.pane = pane
  pane:SetWidth(scaled(BASE_PANE))
  pane:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT", 1 - EDGE, -EDGE)
  pane:SetPoint("BOTTOM", frame, "BOTTOM", 0, BOTTOM_EDGE)
  Style.Fill(pane, THEME.PANEL)

  local limits = bounds()
  Style.ApplySavedSize(frame, MarginatorDB.hub, scaled(BASE_WIDTH), scaled(BASE_HEIGHT), limits)
  local grip = Style.AddResizeGrip(frame, limits, nil, function()
    savePlacement()
    internal.placeSecure()
  end)
  grip:SetFrameLevel(frame:GetFrameLevel() + GRIP_LEVEL)
  grip:HookScript("OnMouseDown", function() internal.hideSecure() end)
  anchor()

  frame:SetScript("OnSizeChanged", layoutBody)
  layoutBody()
end
