local _, ns = ...

-- The craft log window: this character's crafts from the last 7 days, with
-- break-even at craft time beside today's listing. It opens itself at the
-- auction house, for relisting, and closes with it unless the player opened
-- or closed it by hand.
local CraftLogWindow = {}
ns.CraftLogWindow = CraftLogWindow

local Style = ns.Style
local COLORS = Style.COLORS

local BASE_WIDTH = 420
local BASE_HEIGHT = 320
-- Resize limits. The minimum keeps the icon, ago and money columns readable.
local BASE_MIN_WIDTH = 320
local BASE_MIN_HEIGHT = 160
local BASE_MAX_WIDTH = 1000
local BASE_MAX_HEIGHT = 900
local GRIP_SIZE = 16
local GRIP_TEXTURE = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local BASE_ROW_HEIGHT = 22
local BASE_AGO_WIDTH = 60
local BASE_MONEY_WIDTH = 80
local INSET = 8
local GAP = 4
local DEFAULT_X = 300
local EMPTY_TEXT = "No crafts in the last 7 days."
local DEPOSITS_NOTE = "Relisting deposits aren't included."
local COST_NOTE = "Cost is reagent prices when you crafted, not what you paid."

local frame
local fontSize
local openedByAH = false

-- The saved size, or the default, kept inside the resize limits.
local function applySize()
  local width = Style.Scaled(BASE_WIDTH, fontSize)
  local height = Style.Scaled(BASE_HEIGHT, fontSize)
  local size = MarginatorDB.craftLogSize
  if size and type(size.width) == "number" and type(size.height) == "number" then
    width, height = size.width, size.height
  end
  width = math.max(Style.Scaled(BASE_MIN_WIDTH, fontSize), math.min(width, Style.Scaled(BASE_MAX_WIDTH, fontSize)))
  height = math.max(Style.Scaled(BASE_MIN_HEIGHT, fontSize), math.min(height, Style.Scaled(BASE_MAX_HEIGHT, fontSize)))
  frame:SetSize(width, height)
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

-- "5 Min", "2 Hr 10 Min", or whole minutes when the client lacks
-- SecondsToTime.
local function ago(at)
  local seconds = math.max(0, time() - at)
  if SecondsToTime then
    local ok, text = pcall(SecondsToTime, seconds, true)
    if ok and type(text) == "string" and text ~= "" then
      return text
    end
  end
  return math.floor(seconds / 60) .. "m"
end

local function showTooltip(row)
  local entry = row.entry
  if not entry then
    return
  end
  local data = row.data
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(entry.name or "?", COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3])
  Style.StatLine("Cost per item", Style.SignedMoney(data.costPerItem))
  Style.StatLine("Break-even per item", Style.SignedMoney(data.breakEven), COLORS.GOLD)
  Style.NoteLine(DEPOSITS_NOTE, COLORS.GREY)
  Style.NoteLine(COST_NOTE, COLORS.GREY)
  GameTooltip:Show()
end

local function buildRow(row)
  local height = Style.Scaled(BASE_ROW_HEIGHT, fontSize)
  Style.StyleRow(row)
  row:SetScript("OnEnter", showTooltip)

  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(height - 4, height - 4)
  row.Icon:SetPoint("LEFT", row, "LEFT", 2, 0)

  row.Now = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Now:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  row.Now:SetPoint("RIGHT", row, "RIGHT", -GAP, 0)

  row.BreakEven = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.BreakEven:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  row.BreakEven:SetPoint("RIGHT", row.Now, "LEFT", -GAP, 0)

  row.Ago = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Ago:SetWidth(Style.Scaled(BASE_AGO_WIDTH, fontSize))
  row.Ago:SetPoint("RIGHT", row.BreakEven, "LEFT", -GAP, 0)
  Style.SetColor(row.Ago, COLORS.GREY)

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row.Icon, "RIGHT", GAP, 0)
  row.Name:SetPoint("RIGHT", row.Ago, "LEFT", -GAP, 0)
end

local function initRow(row, entry)
  if not row.Name then
    buildRow(row)
  end
  local listed = ns.Prices.GetAuctionPrice(entry.itemID)
  local data = ns.CraftLog.Row(entry, listed, ns.Prices.AfterCut())
  row.entry = entry
  row.data = data

  row.Icon:SetTexture(entry.icon)
  row.Name:SetText((entry.name or "?") .. " x" .. (entry.count * entry.yield))
  row.Ago:SetText(ago(entry.at))
  row.BreakEven:SetText(Style.ShortMoney(data.breakEven))
  row.Now:SetText(Style.ShortMoney(listed))
  if data.under == true then
    Style.SetColor(row.Now, COLORS.BAD)
  elseif data.under == false then
    Style.SetColor(row.Now, COLORS.GOOD)
  else
    Style.SetColor(row.Now, COLORS.WHITE)
  end
end

local function build()
  fontSize = Style.FontSize()
  local titleHeight = fontSize + 10
  local rowHeight = Style.Scaled(BASE_ROW_HEIGHT, fontSize)

  frame = CreateFrame("Frame", "MarginatorCraftLog", UIParent, "BackdropTemplate")
  Style.ApplyBackdrop(frame)
  applySize()
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    MarginatorDB.craftLogPosition = { x = self:GetLeft(), y = self:GetTop() }
    anchor()
  end)
  frame:SetScript("OnShow", function() CraftLogWindow.Refresh() end)
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(Style.Scaled(BASE_MIN_WIDTH, fontSize), Style.Scaled(BASE_MIN_HEIGHT, fontSize),
      Style.Scaled(BASE_MAX_WIDTH, fontSize), Style.Scaled(BASE_MAX_HEIGHT, fontSize))
  end
  frame:Hide()
  anchor()

  local title = Style.CreateText(frame, "GameFontNormal", "LEFT", fontSize)
  title:SetHeight(titleHeight)
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET + 2, -INSET)
  title:SetText("Craft log (last 7 days)")
  Style.SetColor(title, COLORS.GOLD)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(titleHeight, titleHeight)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET + 4, -INSET + 4)
  close:SetScript("OnClick", function()
    openedByAH = false
    frame:Hide()
  end)

  local clear = Style.TextButton(frame, "Clear", Style.Scaled(40, fontSize), fontSize, function()
    StaticPopup_Show("MARGINATOR_CLEAR_CRAFT_LOG")
  end)
  clear:SetPoint("RIGHT", close, "LEFT", -GAP, 0)

  -- Column headings over the two money columns.
  local nowHeading = Style.CreateText(frame, "GameFontHighlight", "RIGHT", fontSize)
  nowHeading:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  nowHeading:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET - 18 - GAP, -INSET - titleHeight)
  nowHeading:SetText("Now")
  Style.SetColor(nowHeading, COLORS.GREY)

  local breakEvenHeading = Style.CreateText(frame, "GameFontHighlight", "RIGHT", fontSize)
  breakEvenHeading:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  breakEvenHeading:SetPoint("RIGHT", nowHeading, "LEFT", -GAP, 0)
  breakEvenHeading:SetText("Break-even")
  Style.SetColor(breakEvenHeading, COLORS.GREY)

  frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  frame.ScrollBox:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -INSET - titleHeight - fontSize - GAP * 2)
  frame.ScrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET - 18, INSET + GRIP_SIZE)

  frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, 0)
  frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(rowHeight)
  listView:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, listView)

  -- Bottom-right grip. Sizing re-anchors the frame, so both size and
  -- position are saved when it stops.
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(GRIP_SIZE, GRIP_SIZE)
  grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(frame.ScrollBar:GetFrameLevel() + 2)
  grip:SetNormalTexture(GRIP_TEXTURE .. "Up")
  grip:SetHighlightTexture(GRIP_TEXTURE .. "Highlight")
  grip:SetPushedTexture(GRIP_TEXTURE .. "Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      frame:StartSizing("BOTTOMRIGHT")
    end
  end)
  grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    MarginatorDB.craftLogSize = { width = frame:GetWidth(), height = frame:GetHeight() }
    MarginatorDB.craftLogPosition = { x = frame:GetLeft(), y = frame:GetTop() }
    anchor()
  end)

  frame.EmptyLabel = Style.CreateText(frame, "GameFontDisable", "CENTER", fontSize)
  frame.EmptyLabel:SetPoint("CENTER", frame.ScrollBox, "CENTER", 0, 0)
  frame.EmptyLabel:SetText(EMPTY_TEXT)

  StaticPopupDialogs["MARGINATOR_CLEAR_CRAFT_LOG"] = {
    text = "Clear the craft log?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.CraftLog.Clear(ns.GetCraftLog())
      CraftLogWindow.Refresh()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }

  -- Today's listings change after a scan. Auctionator has no unregister,
  -- so this registers once, here.
  ns.Prices.OnUpdate(function()
    if frame:IsShown() then
      CraftLogWindow.Refresh()
    end
  end)
end

function CraftLogWindow.Refresh()
  if not frame or not frame:IsShown() then
    return
  end
  local log = ns.GetCraftLog()
  local elements = {}
  for index, entry in ipairs(log) do
    elements[index] = entry
  end
  frame.EmptyLabel:SetShown(#elements == 0)
  frame.ScrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
end

-- The player's own open or close: the auction house leaves it alone after.
function CraftLogWindow.Toggle()
  if not frame then
    build()
  end
  openedByAH = false
  frame:SetShown(not frame:IsShown())
end

function CraftLogWindow.OnAuctionHouseShow()
  if not frame then
    build()
  end
  if not frame:IsShown() then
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
