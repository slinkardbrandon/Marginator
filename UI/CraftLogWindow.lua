local _, ns = ...

-- The craft log in a window of its own. It opens itself at the auction
-- house, for relisting, and closes with it unless the player opened or
-- closed it by hand. The hub's History page shows the same list.
local CraftLogWindow = {}
ns.CraftLogWindow = CraftLogWindow

local Style = ns.Style

local BASE_WIDTH = 420
local BASE_HEIGHT = 320
-- Resize limits. The minimum keeps the icon, ago and money columns readable.
local BASE_MIN_WIDTH = 320
local BASE_MIN_HEIGHT = 160
local BASE_MAX_WIDTH = 1000
local BASE_MAX_HEIGHT = 900
local GRIP_SIZE = Style.GRIP_SIZE
local INSET = 8
local DEFAULT_X = 300

local frame
local fontSize
local openedByAH = false

-- The saved size, or the default, kept inside the resize limits.
local function bounds()
  return {
    minWidth = Style.Scaled(BASE_MIN_WIDTH, fontSize), minHeight = Style.Scaled(BASE_MIN_HEIGHT, fontSize),
    maxWidth = Style.Scaled(BASE_MAX_WIDTH, fontSize), maxHeight = Style.Scaled(BASE_MAX_HEIGHT, fontSize),
  }
end

local function applySize()
  Style.ApplySavedSize(frame, MarginatorDB.craftLogSize,
    Style.Scaled(BASE_WIDTH, fontSize), Style.Scaled(BASE_HEIGHT, fontSize), bounds())
end

local function anchor()
  frame:ClearAllPoints()
  local position = MarginatorDB.craftLogPosition
  if position then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", DEFAULT_X, 0)
  end
end

local function savePosition()
  MarginatorDB.craftLogPosition = { x = frame:GetLeft(), y = frame:GetTop() }
  anchor()
end

local function build()
  fontSize = Style.FontSize()

  frame = CreateFrame("Frame", "MarginatorCraftLog", UIParent)
  Style.Window(frame)
  applySize()
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  -- The hub shares this strata and may be in front.
  frame:SetScript("OnShow", function(self) self:Raise() end)
  frame:Hide()
  anchor()

  local bar, close = Style.TitleBar(frame, "Craft log (last 7 days)", fontSize, function()
    openedByAH = false
    frame:Hide()
  end)
  bar:SetScript("OnDragStart", function() frame:StartMoving() end)
  bar:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    savePosition()
  end)

  local list = ns.CraftLogList.Create(frame)
  list.frame:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", INSET, -INSET / 2)
  list.frame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET + GRIP_SIZE)
  ns.CraftLogList.ClearButton(bar):SetPoint("RIGHT", close, "LEFT", -6, 0)

  Style.AddResizeGrip(frame, bounds(), list.scrollBar, function()
    MarginatorDB.craftLogSize = { width = frame:GetWidth(), height = frame:GetHeight() }
    savePosition()
  end)
end

-- The player's own open or close: the auction house leaves it alone after.
function CraftLogWindow.Toggle()
  if not frame then
    build()
  end
  openedByAH = false
  frame:SetShown(not frame:IsShown())
end

-- Stays away while the hub already shows the log.
function CraftLogWindow.OnAuctionHouseShow()
  if not frame then
    build()
  end
  if not frame:IsShown() and not ns.Hub.HistoryShown() then
    openedByAH = true
    frame:Show()
  end
end

function CraftLogWindow.OnAuctionHouseClosed()
  if frame and openedByAH then
    frame:Hide()
  end
  openedByAH = false
end
