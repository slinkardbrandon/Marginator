local _, ns = ...

-- The tracker: a small floating frame for the running batch, so errands and
-- progress stay in view at the auction house, the bank, or with the hub
-- closed. Editing the queue stays in the hub.
local Tracker = {}
ns.Tracker = Tracker

local Style = ns.Style

local BASE_WIDTH = 410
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

local function onRowClick()
  ns.Hub.Request({ kind = "queue" })
end

-- Sets visibility only. The view's OnShow and Batch.Refresh handle content.
function Tracker.Refresh()
  if not frame then
    return
  end
  frame:SetShown(ns.Hub.TrackerShown({
    batchRunning = ns.Hub.BatchRunning(ns.GetQueue()),
    queueVisible = ns.Hub.QueueShown(),
    trackerOff = not MarginatorDB.queueShown,
  }))
end

function Tracker.Init()
  if frame then
    return
  end
  local fontSize = ns.Batch.FontSize()
  frame = CreateFrame("Frame", "MarginatorTracker", UIParent)
  Style.Window(frame)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:Hide()

  local bar = Style.TitleBar(frame, "Build queue", fontSize, function()
    MarginatorDB.queueShown = false
    Tracker.Refresh()
  end)
  bar:SetScript("OnDragStart", function() frame:StartMoving() end)
  bar:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    MarginatorDB.queuePosition = { x = frame:GetLeft(), y = frame:GetTop() }
    anchor()
  end)

  local view = ns.QueueView.Create(frame, { compact = true, onRowClick = onRowClick })
  view.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -INSET - bar:GetHeight())
  view.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET + Style.GRIP_SIZE)

  local fixedHeight = INSET * 2 + Style.GRIP_SIZE + bar:GetHeight() + ns.QueueView.ChromeHeight(fontSize, true)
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
