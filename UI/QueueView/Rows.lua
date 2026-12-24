local _, ns = ...

-- Filling a row from its item, part or divider.
local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Style = ns.Style
local COLORS = Style.COLORS
local CraftTime = ns.CraftTime
local Batch = ns.Batch

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_PART_INDENT = 12

local STATE_COLORS = {
  ready = COLORS.GOOD,
  craft = COLORS.GOOD,
  blocked = COLORS.WARNING,
}

-- Blank money cells, for part and divider rows.
local function clearMoney(row)
  for _, field in ipairs(internal.MONEY_FIELDS) do
    row[field]:SetText("")
  end
end

-- Cost is frozen at batch start, sale is today's price after the cut, so the
-- rows add up to the summary's live profit. "?" when the sale is unknown.
local function setMoney(row, item)
  local money = ns.Queue.ItemMoney(item, ns.Market.Sale(item.outputItemID), ns.Prices.AfterCut())
  row.Cost:SetText(Style.ShortMoney(money.cost))
  row.Sale:SetText(Style.ShortMoney(money.sale))
  row.Profit:SetText(Style.ShortMoney(money.profit))
  Style.SetColor(row.Cost, COLORS.WHITE)
  Style.SetColor(row.Sale, COLORS.WHITE)
  if money.profit == nil then
    Style.SetColor(row.Profit, COLORS.GREY)
  elseif money.profit < 0 then
    Style.SetColor(row.Profit, COLORS.BAD)
  else
    Style.SetColor(row.Profit, COLORS.GOOD)
  end
end

-- An optional `color` overrides the colour for `kind`.
local function setState(row, kind, text, color)
  row.State.Text:SetText(text)
  Style.SetColor(row.State.Text, color or STATE_COLORS[kind] or COLORS.GREY)
  row.State.kind = kind
end

-- Refreshes one part row from its node, in place.
function View:UpdatePartRow(row)
  local item, node = row.item, row.part
  row.Name:SetPoint("LEFT", row, "LEFT", 2 + node.depth * Style.Scaled(BASE_PART_INDENT, self.fontSize), 0)
  row.Name:SetText(Batch.PartName(node))
  Style.SetColor(row.Name, COLORS.WHITE)
  row.Count:SetText(node.crafts)
  clearMoney(row)
  if row.Time then
    row.Time:SetText(CraftTime.Format(CraftTime.NodeTime(node, ns.Recipes.CastTime)))
  end
  if row.Plus then
    row.Plus:Hide()
    row.Minus:Hide()
  end
  local kind, text = Batch.PartStateOf(item, node)
  setState(row, kind, text)
end

-- Refreshes one row from its item or part, in place.
function View:UpdateRow(row)
  local item = row.item
  if not item then
    return
  end
  if row.part then
    self:UpdatePartRow(row)
    return
  end
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  local isReady = ns.Queue.IsReady(item)
  local label = item.name
  if item.icon then
    label = Style.InlineIcon(item.icon, self.fontSize + 2) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, isReady and COLORS.GREY or COLORS.WHITE)
  row.Count:SetText(item.made .. "/" .. item.quantity)
  setMoney(row, item)
  if row.Time then
    if isReady then
      row.Time:SetText("")
    else
      row.Time:SetText(
        CraftTime.Format(CraftTime.ItemTime(item, self.currentByItem[item.recipeID], ns.Recipes.CastTime))
      )
    end
  end

  if row.Plus then
    local canStep = not isReady and not item.hasCooldown
    row.Plus:SetShown(canStep)
    row.Minus:SetShown(canStep)
  end

  local kind, text, _, _, color = Batch.StateOf(item)
  setState(row, kind, text, color)
end

local function initDividerRow(row, divider)
  row.item = nil
  row.part = nil
  row:EnableMouse(false)
  row.Divider:Show()
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetText(divider.label)
  Style.SetColor(row.Name, COLORS.GOLD)
  row.Count:SetText("")
  clearMoney(row)
  row.State.Text:SetText("")
  row.State.kind = nil
  row.State:Hide()
  if row.Time then
    row.Time:SetText("")
  end
  if row.Remove then
    row.Remove:Hide()
    row.Plus:Hide()
    row.Minus:Hide()
  end
end

function View:InitRow(row, element)
  if not row.Name then
    self:BuildRow(row)
  end
  if element.divider then
    initDividerRow(row, element)
    return
  end
  -- A part row keeps its parent as row.item.
  if element.part then
    row.item = element.item
    row.part = element.part
  else
    row.item = element
    row.part = nil
  end
  row:EnableMouse(true)
  row.Divider:Hide()
  if row.Remove then
    row.Remove:SetShown(row.part == nil)
  end
  row.State:Show()
  self:UpdateRow(row)
end
