local _, ns = ...

-- The recipe pane's reagent list: what the bags hold against what the
-- quantity needs, with bank stock beside it.
local internal = ns.Hub.internal
local Pane = ns.Pane
local Style = ns.Style
local COLORS = Style.COLORS
local blizzard = ns.Integrations.Blizzard

local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
-- Where an item's icon is in C_Item.GetItemInfo's values.
local ITEM_INFO_ICON = 10

local INSET = 8
local GAP = 4
-- Beside the list, for its scroll bar.
local SCROLL_BAR_SPACE = 14

local scrollBox
-- The reagents the list was built for, and what its rows show now.
local listKey
local reagentRows = {}

local function showReagentTooltip(row)
  local reagent = reagentRows[row.index]
  if not reagent then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(Style.ItemName(reagent.itemID))
  Style.StatLine("Each", Style.ReagentValue(reagent))
  GameTooltip:Show()
end

local function buildReagentRow(row)
  local fontSize = internal.fontSize
  Style.StyleRow(row)
  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(fontSize + 2, fontSize + 2)
  row.Icon:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Bank = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Bank:SetPoint("RIGHT", row, "RIGHT", -2, 0)
  Style.SetColor(row.Bank, COLORS.GREY)
  row.Have = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row.Icon, "RIGHT", GAP, 0)
  row.Name:SetPoint("RIGHT", row.Have, "LEFT", -GAP, 0)
  row:SetScript("OnEnter", showReagentTooltip)
end

local function fillReagentRow(row)
  local reagent = reagentRows[row.index]
  if not reagent then
    return
  end
  row.Icon:SetTexture((select(ITEM_INFO_ICON, blizzard.ItemInfo(reagent.itemID))) or UNKNOWN_ICON)
  row.Name:SetText(Style.ItemName(reagent.itemID))
  row.Have:SetText(reagent.inBags .. "/" .. reagent.need)
  Style.SetColor(row.Have, reagent.enough and COLORS.WHITE or COLORS.BAD)
  row.Have:ClearAllPoints()
  if reagent.inBank > 0 then
    row.Bank:SetText("+" .. reagent.inBank .. " bank")
    row.Bank:Show()
    row.Have:SetPoint("RIGHT", row.Bank, "LEFT", -GAP, 0)
  else
    row.Bank:Hide()
    row.Have:SetPoint("RIGHT", row, "RIGHT", -2, 0)
  end
end

-- Each element is only an index into reagentRows, so a refresh can refill
-- the rows on screen without touching the scroll position.
local function initReagentRow(row, element)
  if not row.Icon then
    buildReagentRow(row)
  end
  row.index = element.index
  fillReagentRow(row)
end

-- Fills the list for `quantity` crafts of a recipe.
function internal.refreshReagents(recipeID, result, quantity)
  reagentRows = Pane.Reagents(result, quantity, ns.Cart.Owned, ns.Cart.InBags)
  local ids = { recipeID }
  for _, reagent in ipairs(reagentRows) do
    ids[#ids + 1] = reagent.itemID
  end
  local key = table.concat(ids, ":")
  if key == listKey then
    scrollBox:ForEachFrame(fillReagentRow)
    return
  end
  listKey = key
  local elements = {}
  for index = 1, #reagentRows do
    elements[index] = { index = index }
  end
  scrollBox:SetDataProvider(CreateDataProvider(elements))
end

-- Builds the heading and the list between `above` and `below`.
function internal.buildReagents(parent, above, below)
  local fontSize = internal.fontSize
  local label = Style.CreateText(parent, "GameFontNormal", "LEFT", fontSize)
  label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -INSET)
  label:SetText("Reagents")
  Style.SetColor(label, Style.THEME.HEADER_TEXT)

  scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  scrollBox:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -GAP)
  scrollBox:SetPoint("BOTTOMRIGHT", below, "TOPRIGHT", -SCROLL_BAR_SPACE, GAP)
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 6, 0)
  scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 6, 0)
  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(fontSize + 8)
  listView:SetElementInitializer("Button", initReagentRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, listView)
end
