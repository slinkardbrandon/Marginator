local _, ns = ...

-- The recipe table's sortable header and the active sort key.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local DEFAULT_SORT_KEY = "profit"

local NAME_TIP = "Recipes with a cooldown come first. Within a section, slow sellers drop below "
  .. "the ones that sell, and losses sit under their own divider."

-- Also right with only "Can make now" on, when nothing is split by match.
local SEARCH_NAME_TIP = "Losses and slow sellers drop to the bottom. When you search for text, "
  .. "name matches come first, then recipes that use a matching ingredient, each in that order."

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

-- `tip` is the tooltip's text, or a function that returns it.
local function makeHeaderButton(view, key, label, justify, tip)
  local button = CreateFrame("Button", nil, view.header)
  button:SetHeight(Panel.headerHeight)
  local text = Style.CreateText(button, "GameFontNormal", justify, Panel.fontSize)
  text:SetAllPoints(button)
  text:SetText(label)
  button.Text = text
  button:SetScript("OnClick", function() onHeaderClick(key, view.columns) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(label)
    GameTooltip:AddLine(type(tip) == "function" and tip() or tip, 1, 1, 1, true)
    GameTooltip:AddLine("Click to sort. Click again to reverse.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  view.headerButtons[key] = button
  return button
end

-- Fills view.headerButtons by sort key, view.headerCells by column key and
-- view.nameButton. Has a button for every column; addRecipeLayout places the
-- ones that show.
local function buildRecipeHeader(view)
  view.headerButtons = {}
  view.headerCells = {}
  for _, column in ipairs(view.allColumns) do
    view.headerCells[column.key] = makeHeaderButton(view, column.key, column.label,
      column.justify or "RIGHT", column.tip)
    if column.header then
      view.headerButtons[column.key].Text:SetText(column.header())
    end
  end

  view.nameButton = makeHeaderButton(view, "name", "Recipe", "LEFT",
    function() return view.searching and SEARCH_NAME_TIP or NAME_TIP end)
  view.nameButton:SetPoint("LEFT", view.header, "LEFT", internal.NAME_INSET, 0)
end

local function updateRecipeHeader(view)
  local key = view:SortKey()
  for buttonKey, button in pairs(view.headerButtons) do
    Style.SetColor(button.Text, buttonKey == key and COLORS.WHITE or COLORS.GOLD)
  end
end

internal.activeKey = activeKey
internal.buildRecipeHeader = buildRecipeHeader
internal.updateRecipeHeader = updateRecipeHeader
