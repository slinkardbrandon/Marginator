local _, ns = ...

-- The tracker: a small floating frame for the running batch, so errands and
-- progress stay in view at the auction house, the bank, or with the overlay
-- closed. Editing the queue stays in the overlay's Queue tab.
local Tracker = {}
ns.Tracker = Tracker

local Style = ns.Style
local COLORS = Style.COLORS

local BASE_WIDTH = 260
local VISIBLE_ROWS = 8
-- Resize limits. Under the minimum the row columns crowd the name out.
local MIN_ROWS = 3
local BASE_MAX_WIDTH = 700
local BASE_MAX_HEIGHT = 900
local INSET = 8
local DEFAULT_X = -40

local frame

local function anchor()
  frame:ClearAllPoints()
  local position = MarginatorDB.queuePosition
  if position then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
  else
    frame:SetPoint("RIGHT", UIParent, "RIGHT", DEFAULT_X, 0)
  end
end

-- A tracker row opens the overlay on the Queue tab, when that profession's
-- recipes are on screen. Otherwise nothing.
local function onRowClick(item)
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  if not page or not page:IsShown() or not ns.Recipes.IsProfessionOpen(item.professionID) then
    return
  end
  MarginatorDB.tab = "queue"
  ns.Panel.Open(true)
end

-- Sets visibility only. The view's OnShow and Batch.Refresh handle content.
function Tracker.Refresh()
  if not frame then
    return
  end
  local panelFrame = ns.Panel.frame
  frame:SetShown(ns.Overlay.TrackerShown({
    batchRunning = ns.Overlay.BatchRunning(ns.GetQueue()),
    overlayVisible = panelFrame ~= nil and panelFrame:IsVisible(),
    trackerOff = not MarginatorDB.queueShown,
  }))
end

function Tracker.Init()
  if frame then
    return
  end
  local fontSize = ns.Batch.FontSize()
  local titleHeight = fontSize + 10

  frame = CreateFrame("Frame", "MarginatorTracker", UIParent, "BackdropTemplate")
  Style.ApplyBackdrop(frame)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    MarginatorDB.queuePosition = { x = self:GetLeft(), y = self:GetTop() }
    anchor()
  end)
  frame:Hide()

  local title = Style.CreateText(frame, "GameFontNormal", "LEFT", fontSize)
  title:SetHeight(titleHeight)
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET + 2, -INSET)
  title:SetText("Build queue")
  Style.SetColor(title, COLORS.GOLD)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(titleHeight, titleHeight)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET + 4, -INSET + 4)
  close:SetScript("OnClick", function()
    MarginatorDB.queueShown = false
    Tracker.Refresh()
  end)

  local view = ns.QueueView.Create(frame, { compact = true, onRowClick = onRowClick })
  view.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -INSET - titleHeight)
  view.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET + Style.GRIP_SIZE)

  local fixedHeight = INSET * 2 + Style.GRIP_SIZE + titleHeight + ns.QueueView.ChromeHeight(fontSize, true)
  local rowHeight = ns.QueueView.RowHeight(fontSize)
  local bounds = {
    minWidth = Style.Scaled(BASE_WIDTH, fontSize), minHeight = fixedHeight + MIN_ROWS * rowHeight,
    maxWidth = Style.Scaled(BASE_MAX_WIDTH, fontSize), maxHeight = Style.Scaled(BASE_MAX_HEIGHT, fontSize),
  }
  Style.ApplySavedSize(frame, MarginatorDB.queueSize, Style.Scaled(BASE_WIDTH, fontSize),
    fixedHeight + VISIBLE_ROWS * rowHeight, bounds)
  Style.AddResizeGrip(frame, bounds, view.frame.ScrollBar, function()
    MarginatorDB.queueSize = { width = frame:GetWidth(), height = frame:GetHeight() }
    MarginatorDB.queuePosition = { x = frame:GetLeft(), y = frame:GetTop() }
    anchor()
  end)
  anchor()

  ns.Batch.Register(view)
  Tracker.Refresh()
end
