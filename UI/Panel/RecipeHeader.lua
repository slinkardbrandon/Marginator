local _, ns = ...

-- "All recipes" tab: the sortable header and the active sort key.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local DEFAULT_SORT_KEY = "profit"

local NAME_TIP = "Recipes with a cooldown come first. Within a section, slow sellers drop below "
  .. "the ones that sell, and losses sit under their own divider."

local function isValidKey(key, columns)
  if key == "name" then
    return true
  end
  for _, column in ipairs(columns) do
    if column.key == key then
      return true
    end
  end
  return false
end

local function activeKey(columns)
  local key = MarginatorDB.sortKey
  if key and isValidKey(key, columns) then
    return key
  end
  return DEFAULT_SORT_KEY
end

local function onHeaderClick(key, columns)
  if key == activeKey(columns) then
    MarginatorDB.sortDescending = not MarginatorDB.sortDescending
  else
    MarginatorDB.sortKey = key
    MarginatorDB.sortDescending = true
  end
  Panel.Render()
end

local function makeHeaderButton(header, columns, buttons, key, label, justify, tip)
  local button = CreateFrame("Button", nil, header)
  button:SetHeight(Panel.headerHeight)
  local text = Style.CreateText(button, "GameFontNormal", justify, Panel.fontSize)
  text:SetAllPoints(button)
  text:SetText(label)
  button.Text = text
  button:SetScript("OnClick", function() onHeaderClick(key, columns) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(label)
    GameTooltip:AddLine(tip, 1, 1, 1, true)
    GameTooltip:AddLine("Click to sort. Click again to reverse.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buttons[key] = button
  return button
end

-- Returns the header's buttons by sort key.
local function buildRecipeHeader(header, columns)
  local buttons = {}
  local offset = 0
  for index = #columns, 1, -1 do
    local column = columns[index]
    local button = makeHeaderButton(header, columns, buttons, column.key, column.label,
      column.justify or "RIGHT", column.tip)
    button:SetWidth(column.width)
    button:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
    offset = offset + column.width
  end

  local nameButton = makeHeaderButton(header, columns, buttons, "name", "Recipe", "LEFT", NAME_TIP)
  nameButton:SetPoint("LEFT", header, "LEFT", 2, 0)
  nameButton:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  return buttons
end

local function updateRecipeHeader(view)
  local key = activeKey(view.columns)
  for buttonKey, button in pairs(view.headerButtons) do
    Style.SetColor(button.Text, buttonKey == key and COLORS.WHITE or COLORS.GOLD)
  end
end

internal.activeKey = activeKey
internal.buildRecipeHeader = buildRecipeHeader
internal.updateRecipeHeader = updateRecipeHeader
