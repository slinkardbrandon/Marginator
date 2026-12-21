local _, ns = ...

-- "All recipes" tab: its rows.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- Slow sellers keep their status colour, dimmed.
local SLOW_DIM = 0.6

local function showRecipeTooltip(row)
  local result = row.result
  if not result then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(result.recipe.name)
  if Panel.scope == "all" and result.recipe.professionName then
    Style.StatLine("Profession", result.recipe.professionName)
  end
  internal.addProfitLines(result)
  GameTooltip:Show()
end

local function buildRecipeRow(row, columns)
  Style.StyleRow(row)

  row.cells = {}
  local offset = 0
  for index = #columns, 1, -1 do
    local column = columns[index]
    local cell = Style.CreateText(row, "GameFontHighlight", column.justify or "RIGHT", Panel.fontSize)
    cell:SetWidth(column.width)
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

  row:SetScript("OnEnter", showRecipeTooltip)
  row:SetScript("OnClick", function(self) internal.openRecipe(self.result) end)
end

local function initDividerRow(row, divider)
  row.result = nil
  row:EnableMouse(false)
  row.Divider:Show()
  row.Name:SetText(divider.label)
  Style.SetColor(row.Name, COLORS.GOLD)
  for _, cell in ipairs(row.cells) do
    cell:SetText("")
  end
end

local function initRecipeRow(row, result, columns)
  if not row.cells then
    buildRecipeRow(row, columns)
  end
  if result.divider then
    initDividerRow(row, result)
    return
  end

  row.result = result
  row:EnableMouse(true)
  row.Divider:Hide()

  local color = internal.STATUS_COLORS[result.status] or internal.STATUS_COLORS.profit
  local dim = result.slow and SLOW_DIM or 1
  row.Name:SetText(internal.recipeLabel(result))
  Style.SetColor(row.Name, color, dim)
  for index, column in ipairs(columns) do
    local cell = row.cells[index]
    cell:SetText(column.format(result))
    if result.slow and column.key == "saleRate" then
      Style.SetColor(cell, COLORS.WARNING)
    else
      Style.SetColor(cell, color, dim)
    end
  end
end

internal.initRecipeRow = initRecipeRow
