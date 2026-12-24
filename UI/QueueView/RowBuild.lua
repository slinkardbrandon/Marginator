local _, ns = ...

-- A row's cells and buttons, built once per recycled row.
local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Style = ns.Style
local COLORS = Style.COLORS
local Batch = ns.Batch

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_REMOVE_WIDTH = 18
local BASE_STATE_WIDTH = 80
local BASE_STEP_WIDTH = 16
local BASE_COUNT_WIDTH = 50
local BASE_TIME_WIDTH = 40
local BASE_MONEY_WIDTH = 50

-- The money cells, left to right. Each holds Queue.ItemMoney's field of the
-- same name.
local MONEY_FIELDS = { "Cost", "Sale", "Profit" }
internal.MONEY_FIELDS = MONEY_FIELDS

-- Where the money cells sit in a row: the right edge of the rightmost one,
-- measured in from the row's right edge, and one cell's width. The header
-- in Contents.lua lines up with these.
function internal.moneyLayout(fontSize, compact)
  local offset = Style.Scaled(BASE_STATE_WIDTH, fontSize)
  if not compact then
    offset = offset + Style.Scaled(BASE_REMOVE_WIDTH, fontSize)
  end
  return offset, Style.Scaled(BASE_MONEY_WIDTH, fontSize)
end

local SHIFT_STEP = 5

local function changeQuantity(row, direction)
  local item = row.item
  local queue = ns.GetQueue()
  if not item or not queue then
    return
  end
  local step = IsShiftKeyDown() and SHIFT_STEP or 1
  ns.Queue.SetQuantity(queue, item.recipeID, item.quantity + step * direction)
  Batch.Changed()
end

local function removeItem(row)
  local item = row.item
  local queue = ns.GetQueue()
  if not item or not queue then
    return
  end
  ns.Queue.Remove(queue, item.recipeID)
  -- Removing the last item deletes the queue.
  ns.SetQueue(queue)
  Batch.Changed()
end

function View:BuildRow(row)
  local fontSize = self.fontSize
  local compact = self.compact
  Style.StyleRow(row)

  -- Right to left. Full: Remove, State, Profit, Sale, Cost, Time, Plus,
  -- Count, Minus. Compact: State, Profit, Sale, Cost, Count. Name fills the
  -- rest.
  local offset = 0
  if not compact then
    row.Remove = Style.TextButton(row, "x", Style.Scaled(BASE_REMOVE_WIDTH, fontSize), fontSize, function()
      removeItem(row)
    end)
    row.Remove:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Remove:GetWidth()
  end

  row.State = CreateFrame("Button", nil, row)
  row.State:SetSize(Style.Scaled(BASE_STATE_WIDTH, fontSize), fontSize + 8)
  row.State:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  row.State.Text = Style.CreateText(row.State, "GameFontHighlight", "RIGHT", fontSize)
  row.State.Text:SetAllPoints(row.State)
  row.State:SetScript("OnClick", function(state)
    if row.item and state.kind == "craft" then
      Batch.Craft(row.item, row.part)
    end
  end)
  row.State:SetScript("OnEnter", function() internal.showTooltip(row) end)
  row.State:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- moneyLayout counts Remove and State, so the header can share it.
  local moneyWidth
  offset, moneyWidth = internal.moneyLayout(fontSize, compact)
  for index = #MONEY_FIELDS, 1, -1 do
    local cell = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
    cell:SetWidth(moneyWidth)
    cell:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    row[MONEY_FIELDS[index]] = cell
    offset = offset + moneyWidth
  end

  if not compact then
    row.Time = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
    row.Time:SetWidth(Style.Scaled(BASE_TIME_WIDTH, fontSize))
    row.Time:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Time:GetWidth()

    row.Plus = Style.TextButton(row, "+", Style.Scaled(BASE_STEP_WIDTH, fontSize), fontSize, function()
      changeQuantity(row, 1)
    end)
    row.Plus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Plus:GetWidth()
  end

  row.Count = Style.CreateText(row, "GameFontHighlight", "CENTER", fontSize)
  row.Count:SetWidth(Style.Scaled(BASE_COUNT_WIDTH, fontSize))
  row.Count:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Count:GetWidth()

  if not compact then
    row.Minus = Style.TextButton(row, "-", Style.Scaled(BASE_STEP_WIDTH, fontSize), fontSize, function()
      changeQuantity(row, -1)
    end)
    row.Minus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Minus:GetWidth()
  end

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row.Divider = row:CreateTexture(nil, "ARTWORK")
  row.Divider:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.5)
  row.Divider:SetHeight(1)
  row.Divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
  row.Divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)

  local onRowClick = self.onRowClick
  row:SetScript("OnEnter", internal.showTooltip)
  row:SetScript("OnClick", function(clicked)
    if clicked.item and onRowClick then
      onRowClick(clicked.item, clicked.part)
    end
  end)
end
