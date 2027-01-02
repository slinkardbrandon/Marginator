local _, ns = ...

-- "Craft today" tab: its rows and header.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- Width of the "TSM" tag beside a pick's name, at the base font size.
local BASE_BADGE_WIDTH = 30

local function quantityText(pick)
  if pick.quantity == nil then
    return "?"
  end
  return "x" .. pick.quantity
end

-- A child button swallows the row's hover, so it lights the row and shows
-- the pick tooltip itself.
local function forwardHover(button, row)
  button:SetScript("OnEnter", function(self)
    if self.Text then
      Style.SetColor(self.Text, COLORS.WHITE)
    end
    row:LockHighlight()
    internal.showPickTooltip(row)
  end)
  button:SetScript("OnLeave", function(self)
    if self.Text then
      Style.SetColor(self.Text, COLORS.GOLD)
    end
    row:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

local function onMakeClick(row, mouseButton)
  local pick = row.pick
  if not pick then
    return
  end
  local recipe = pick.result.recipe
  if recipe.hasCooldown then
    -- One craft, no edits: a left click opens the recipe like the row.
    if mouseButton == "LeftButton" then
      internal.openRecipe(pick.result)
    end
    return
  end
  if mouseButton == "RightButton" then
    ns.pickEdits.overrides[recipe.id] = nil
    Panel.Reselect()
  else
    internal.openQuantityBox(row)
  end
end

local function buildPickRow(row)
  Style.StyleRow(row)

  -- Right to left: x, Total, Spend, Make. Name fills the rest.
  local offset = 0
  row.Remove = Style.TextButton(row, "x", Panel.removeWidth, Panel.fontSize, function()
    local pick = row.pick
    if pick then
      ns.pickEdits.dismissed[pick.result.recipe.id] = true
      Panel.Reselect()
    end
  end)
  row.Remove:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  forwardHover(row.Remove, row)
  offset = offset + Panel.removeWidth

  row.Total = Style.CreateText(row, "GameFontHighlight", "RIGHT", Panel.fontSize)
  row.Total:SetWidth(Panel.totalWidth)
  row.Total:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + Panel.totalWidth

  row.Spend = Style.CreateText(row, "GameFontHighlight", "RIGHT", Panel.fontSize)
  row.Spend:SetWidth(Panel.spendWidth)
  row.Spend:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + Panel.spendWidth

  row.Make = CreateFrame("Button", nil, row)
  row.Make:SetSize(Panel.quantityWidth, Panel.rowHeight)
  row.Make:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  row.Make:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.Make:SetScript("OnClick", function(_, mouseButton) onMakeClick(row, mouseButton) end)
  forwardHover(row.Make, row)
  row.Quantity = Style.CreateText(row.Make, "GameFontHighlight", "RIGHT", Panel.fontSize)
  row.Quantity:SetAllPoints(row.Make)
  offset = offset + Panel.quantityWidth

  -- "TSM": this pick's demand leans on TSM's region data, not the player's
  -- own sales. Shown only when the pick says so.
  row.Badge = Style.CreateText(row, "GameFontHighlight", "RIGHT", Panel.fontSize - 2)
  row.Badge:SetWidth(Style.Scaled(BASE_BADGE_WIDTH, Panel.fontSize))
  row.Badge:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  row.Badge:SetText("TSM")
  Style.SetColor(row.Badge, COLORS.GREY)
  row.Badge:Hide()
  row.nameRight = offset

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", Panel.fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row:SetScript("OnEnter", internal.showPickTooltip)
  row:SetScript("OnClick", function(self)
    if self.pick then
      internal.openRecipe(self.pick.result)
    end
  end)
end

local function initPickRow(row, pick)
  if not row.Total then
    buildPickRow(row)
  end
  -- A re-render closes an open quantity box without saving.
  internal.closeQuantityBox(row)
  row.pick = pick
  row.Name:SetText(internal.recipeLabel(pick.result))
  -- The name gives up room to the badge only while it shows.
  local badgeRoom = pick.fromTSM and row.Badge:GetWidth() or 0
  row.Badge:SetShown(pick.fromTSM == true)
  row.Name:ClearAllPoints()
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -(row.nameRight + badgeRoom), 0)
  row.Quantity:SetText(quantityText(pick))
  row.Spend:SetText(GetMoneyString(pick.spend))
  row.Total:SetText(GetMoneyString(pick.total))
  Style.SetColor(row.Quantity, pick.overridden and COLORS.WHITE or COLORS.GOLD)
  Style.SetColor(row.Spend, COLORS.GREY)
  -- Gold, not green: the total depends on a price above usual.
  Style.SetColor(row.Total, pick.spike and COLORS.GOLD or COLORS.GOOD)
end

local function buildPickHeader(header)
  -- An empty cell over the x column.
  local offset = Panel.removeWidth
  local total = Style.CreateText(header, "GameFontNormal", "RIGHT", Panel.fontSize)
  total:SetWidth(Panel.totalWidth)
  total:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  total:SetText("Profit")
  offset = offset + Panel.totalWidth

  local spend = Style.CreateText(header, "GameFontNormal", "RIGHT", Panel.fontSize)
  spend:SetWidth(Panel.spendWidth)
  spend:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  spend:SetText("Spend")
  offset = offset + Panel.spendWidth

  local quantity = Style.CreateText(header, "GameFontNormal", "RIGHT", Panel.fontSize)
  quantity:SetWidth(Panel.quantityWidth)
  quantity:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  quantity:SetText("Make")

  local name = Style.CreateText(header, "GameFontNormal", "LEFT", Panel.fontSize)
  name:SetPoint("LEFT", header, "LEFT", 2, 0)
  name:SetText("Recipe")
end

internal.initPickRow = initPickRow
internal.buildPickHeader = buildPickHeader
