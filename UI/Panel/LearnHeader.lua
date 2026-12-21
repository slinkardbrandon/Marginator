local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- A new sort key starts in its natural direction: least first for costs
-- and pay off, most first for money made.
local LEARN_ASCENDING_FIRST = { payoff = true, recipeCost = true, reagentCost = true, skill = true, name = true }

local function learnSort()
  local saved = MarginatorDB.learnSort or {}
  if ns.Learn.IsSortKey(saved.key) then
    return saved.key, saved.ascending ~= false
  end
  return ns.Learn.DEFAULT_SORT, true
end

local function onLearnHeaderClick(key)
  local current, ascending = learnSort()
  if key == current then
    MarginatorDB.learnSort = { key = key, ascending = not ascending }
  else
    MarginatorDB.learnSort = { key = key, ascending = LEARN_ASCENDING_FIRST[key] == true }
  end
  Panel.Render()
end

local function buildLearnHeader(header, columns)
  local buttons = {}
  local function button(key, sortKey, label, justify, tip)
    local frame = CreateFrame("Button", nil, header)
    frame:SetHeight(Panel.headerHeight)
    local text = Style.CreateText(frame, "GameFontNormal", justify, Panel.fontSize)
    text:SetAllPoints(frame)
    text:SetText(label)
    frame.Text = text
    if sortKey then
      frame:SetScript("OnClick", function() onLearnHeaderClick(sortKey) end)
      buttons[sortKey] = frame
    end
    frame:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(label)
      GameTooltip:AddLine(tip, 1, 1, 1, true)
      if sortKey then
        GameTooltip:AddLine("Click to sort. Click again to reverse.", 0.6, 0.6, 0.6, true)
      end
      GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return frame
  end

  local offset = 0
  for index = #columns, 1, -1 do
    local column = columns[index]
    local frame = button(column.key, column.sortKey, column.label, column.justify or "RIGHT", column.tip)
    frame:SetWidth(column.width)
    frame:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
    offset = offset + column.width
  end
  local name = button("name", "name", "Recipe", "LEFT",
    "Recipes you have not learned. Rows that are unpriced, losing money or slow to sell sit under Hidden.")
  name:SetPoint("LEFT", header, "LEFT", 2, 0)
  name:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  return buttons
end

internal.learnSort = learnSort
internal.buildLearnHeader = buildLearnHeader
