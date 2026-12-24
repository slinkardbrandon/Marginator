local _, ns = ...

-- Construction: an instance's frames, built once.
local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Style = ns.Style
local COLORS = Style.COLORS
local Batch = ns.Batch

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_BUTTON_WIDTH = 80

local EMPTY_TEXT = "Press Start batch on Craft today."

-- A strip across the view, `height` tall, stacked on the one below it.
local function createLine(frame, height, below)
  local line = CreateFrame("Frame", nil, frame)
  line:SetHeight(height)
  if below then
    line:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", below, "TOPRIGHT", 0, 0)
  else
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  end
  return line
end

local function createButton(line, label, side, fontSize, onClick)
  local button = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
  button:SetSize(Style.Scaled(BASE_BUTTON_WIDTH, fontSize), line:GetHeight())
  button:SetPoint(side, line, side, 0, 0)
  button:SetText(label)
  button:SetScript("OnClick", onClick)
  return button
end

-- One line of errand text, ending 6 pixels left of `button` when there is one.
local function createLineText(line, button, fontSize)
  local text = Style.CreateText(line, "GameFontHighlight", "LEFT", fontSize)
  text:SetPoint("LEFT", line, "LEFT", 2, 0)
  if button then
    text:SetPoint("RIGHT", button, "LEFT", -6, 0)
  else
    text:SetPoint("RIGHT", line, "RIGHT", 0, 0)
  end
  return text
end

function View:BuildContents()
  local frame = self.frame
  local fontSize = self.fontSize

  frame.Summary = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Summary:SetHeight(fontSize + 6)
  -- CreateText turns wrapping off, which drops every line after the first.
  -- SetSummary joins several lines with "\n", so they need it back on.
  frame.Summary:SetWordWrap(true)
  frame.Summary:SetJustifyV("TOP")
  frame.Summary:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, 0)
  frame.Summary:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  -- Always reserved, so the list does not jump when a stack starts.
  frame.Countdown = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Countdown:SetHeight(fontSize + 6)
  frame.Countdown:SetPoint("TOPLEFT", frame.Summary, "BOTTOMLEFT", 0, 0)
  frame.Countdown:SetPoint("TOPRIGHT", frame.Summary, "BOTTOMRIGHT", 0, 0)
  Style.SetColor(frame.Countdown, COLORS.GOOD)

  -- Bottom up: buttons (full only), bank, vendor, auction.
  local below
  if not self.compact then
    below = createLine(frame, fontSize + 12)
    frame.CraftButton = createButton(below, "Craft next", "LEFT", fontSize, Batch.CraftNext)
    frame.ClearButton = createButton(below, "Clear", "RIGHT", fontSize, Batch.ConfirmClear)
  end

  local bankLine = createLine(frame, fontSize + 12, below)
  frame.WithdrawButton = createButton(bankLine, "Withdraw", "RIGHT", fontSize, Batch.Withdraw)
  frame.Bank = createLineText(bankLine, frame.WithdrawButton, fontSize)

  local vendorLine = createLine(frame, fontSize + 6, bankLine)
  frame.Vendor = createLineText(vendorLine, nil, fontSize)

  local auctionLine = createLine(frame, fontSize + 12, vendorLine)
  frame.ShopButton = createButton(auctionLine, "Shop", "RIGHT", fontSize, Batch.Shop)
  frame.Auction = createLineText(auctionLine, frame.ShopButton, fontSize)

  local rule = auctionLine:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", auctionLine, "TOPLEFT", 0, 2)
  rule:SetPoint("TOPRIGHT", auctionLine, "TOPRIGHT", 0, 2)

  -- Labels over the rows' money cells. The list sits 18px in from the right
  -- for its scroll bar, so the header does too.
  frame.MoneyHeader = CreateFrame("Frame", nil, frame)
  frame.MoneyHeader:SetHeight(fontSize + 6)
  frame.MoneyHeader:SetPoint("TOPLEFT", frame.Countdown, "BOTTOMLEFT", -2, 0)
  frame.MoneyHeader:SetPoint("TOPRIGHT", frame.Countdown, "BOTTOMRIGHT", -18, 0)
  local offset, width = internal.moneyLayout(fontSize, self.compact)
  for index = #internal.MONEY_FIELDS, 1, -1 do
    local label = Style.CreateText(frame.MoneyHeader, "GameFontNormal", "RIGHT", fontSize)
    label:SetWidth(width)
    label:SetPoint("RIGHT", frame.MoneyHeader, "RIGHT", -offset, 0)
    label:SetText(internal.MONEY_FIELDS[index])
    Style.SetColor(label, COLORS.GOLD)
    offset = offset + width
  end
  frame.MoneyHeader:Hide()

  frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  frame.ScrollBox:SetPoint("TOPLEFT", frame.MoneyHeader, "BOTTOMLEFT", 0, -2)
  frame.ScrollBox:SetPoint("BOTTOMRIGHT", auctionLine, "TOPRIGHT", -18, 6)

  frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, 0)
  frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(QueueView.RowHeight(fontSize))
  listView:SetElementInitializer("Button", function(row, element) self:InitRow(row, element) end)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, listView)

  frame.EmptyLabel = Style.CreateText(frame, "GameFontDisable", "CENTER", fontSize)
  frame.EmptyLabel:SetPoint("CENTER", frame.ScrollBox, "CENTER", 0, 0)
  frame.EmptyLabel:SetText(EMPTY_TEXT)
end
