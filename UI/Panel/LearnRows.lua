local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local function onLearnToggle()
  MarginatorDB.learnHiddenOpen = not MarginatorDB.learnHiddenOpen
  Panel.Render()
end

local function buildLearnRow(row, columns)
  Style.StyleRow(row)
  row.cells = {}
  local offset = 0
  for index = #columns, 1, -1 do
    local column = columns[index]
    local cell
    if column.trend then
      cell = internal.buildTrendCell(row, column.width)
    else
      cell = Style.CreateText(row, "GameFontHighlight", column.justify or "RIGHT", Panel.fontSize)
      cell:SetWidth(column.width)
    end
    cell:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    row.cells[index] = cell
    offset = offset + column.width
  end

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", Panel.fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row.Divider = row:CreateTexture(nil, "ARTWORK")
  row.Divider:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.5)
  row.Divider:SetHeight(1)
  row.Divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
  row.Divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)

  row:SetScript("OnEnter", internal.showLearnTooltip)
  row:SetScript("OnClick", function(self)
    if self.toggle then
      onLearnToggle()
    end
  end)
end

local function clearCells(row, columns)
  for index, column in ipairs(columns) do
    if column.trend then
      internal.setTrend(row.cells[index], nil)
    else
      row.cells[index]:SetText("")
    end
  end
end

-- item = { learnRow } | { toggle = true, label } | { divider = true, label }
local function initLearnRow(row, item, columns)
  if not row.cells then
    buildLearnRow(row, columns)
  end
  row.learnRow = item.learnRow
  row.toggle = item.toggle
  if not item.learnRow then
    row:EnableMouse(item.toggle == true)
    row.Divider:Show()
    row.Name:SetText(item.label)
    Style.SetColor(row.Name, item.toggle and COLORS.GOLD or COLORS.GREY)
    clearCells(row, columns)
    return
  end

  local learnRow = item.learnRow
  row:EnableMouse(true)
  row.Divider:Hide()
  local color = learnRow.group == "ranked" and COLORS.WHITE or COLORS.GREY
  local label = learnRow.recipe.name
  if learnRow.recipe.icon then
    label = Style.InlineIcon(learnRow.recipe.icon, Panel.fontSize + 2) .. label
  end
  if learnRow.cooldown then
    label = Style.InlineIcon(internal.COOLDOWN_ICON, Panel.fontSize) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, color)
  for index, column in ipairs(columns) do
    local cell = row.cells[index]
    if column.trend then
      internal.setTrend(cell, learnRow.recipe.outputItemID)
    else
      cell:SetText(column.format(learnRow))
      if column.key == "skill" and learnRow.tooHigh then
        Style.SetColor(cell, COLORS.BAD)
      else
        Style.SetColor(cell, color)
      end
    end
  end
end

internal.initLearnRow = initLearnRow
