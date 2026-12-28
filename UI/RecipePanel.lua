local _, ns = ...

-- The recipe panel: docked right of the tab strip beside the profession
-- window, it shows the recipe selected in Blizzard's list at today's prices,
-- per item: cost, AH cut, profit and break-even. Built the first time it is
-- refreshed with the profession UI loaded.
local RecipePanel = {}
ns.RecipePanel = RecipePanel

local Style = ns.Style
local COLORS = Style.COLORS

local BASE_WIDTH = 260
local BASE_LINE_STEP = 18
local INSET = 10
local GAP = 4
local BREAK_EVEN_NOTE = "Lowest price that covers reagents after the AH cut. Relisting deposits aren't included."

local frame
local fontSize
local lineStep
local lines = {}

local blizzard = ns.Integrations.Blizzard

local function page()
  return blizzard.CraftingPage()
end

-- The recipe selected in Blizzard's list, read the way ForeverLedger reads
-- it on Forever. Returns its recipe info table, or nil.
local function selectedInfo()
  local form = blizzard.SchematicForm()
  if not form then
    return nil
  end
  local info
  if form.GetRecipeInfo then
    local ok, value = pcall(form.GetRecipeInfo, form)
    if ok then
      info = value
    end
  end
  if type(info) ~= "table" or not info.recipeID then
    info = form.currentRecipeInfo
  end
  if type(info) == "table" and info.recipeID then
    return info
  end
  return nil
end

-- Row `index` of label and value, created on first use.
local function line(index)
  local row = lines[index]
  if row then
    return row
  end
  local top = -(frame.headerHeight + (index - 1) * lineStep)
  row = {}
  row.value = Style.CreateText(frame, "GameFontHighlight", "RIGHT", fontSize)
  row.value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET, top)
  row.label = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  row.label:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, top)
  row.label:SetPoint("RIGHT", row.value, "LEFT", -GAP, 0)
  lines[index] = row
  return row
end

local function setLine(index, label, value, labelColor, valueColor)
  local row = line(index)
  row.label:SetText(label)
  row.value:SetText(value or "")
  Style.SetColor(row.label, labelColor or COLORS.WHITE)
  Style.SetColor(row.value, valueColor or COLORS.WHITE)
  row.label:Show()
  row.value:Show()
  return index + 1
end

local function hideLinesFrom(index)
  for i = index, #lines do
    lines[i].label:Hide()
    lines[i].value:Hide()
  end
end

local function money(value)
  return Style.SignedMoney(value)
end

local function reagentValue(reagent)
  if not reagent.unitCost then
    return "?"
  end
  local text = GetMoneyString(math.ceil(reagent.unitCost))
  if reagent.source then
    text = text .. " " .. reagent.source
  end
  return text
end

-- Fills the lines for one result. Returns the next free line index.
local function fillResult(result)
  local per = ns.Profit.PerItem(result, ns.Prices.AfterCut())
  local index = 1

  index = setLine(index, "Cost per item", money(per.costPerItem))
  index = setLine(index, "Reagents per craft", nil, COLORS.GREY)
  for _, reagent in ipairs(result.reagents) do
    index = setLine(index, "  " .. reagent.quantity .. " x " .. Style.ItemName(reagent.itemID),
      reagentValue(reagent), COLORS.GREY)
  end

  index = setLine(index, "Listing now", money(per.listed))
  if per.salePrice ~= per.listed then
    index = setLine(index, "Priced at", money(per.salePrice))
    local sale = result.sale
    if sale and sale.capped then
      index = setLine(index, "Spike: priced at the usual price.", nil, COLORS.GREY)
    elseif sale and sale.fallback then
      index = setLine(index, "No listing: " .. ns.Price.HISTORY_DAYS .. "-day scan median.", nil, COLORS.GREY)
    end
  end
  if result.sale and result.sale.bait then
    index = setLine(index, "Usual price", money(result.sale.usual))
    index = setLine(index, "Far under usual: may be bait.", nil, COLORS.WARNING)
  end
  index = setLine(index, "AH cut per item", money(per.cutPerItem))

  local profitColor = COLORS.WHITE
  if per.profitPerItem then
    profitColor = per.profitPerItem >= 0 and COLORS.GOOD or COLORS.BAD
  end
  index = setLine(index, "Profit per item", money(per.profitPerItem), nil, profitColor)

  frame.breakEvenValue:SetText(money(per.breakEven))
  return index
end

-- Places the break-even line under the last used line, or hides it.
local function placeBreakEven(nextIndex, shown)
  frame.breakEvenLabel:SetShown(shown)
  frame.breakEvenValue:SetShown(shown)
  frame.note:SetShown(shown)
  if not shown then
    return
  end
  local top = -(frame.headerHeight + (nextIndex - 1) * lineStep + GAP)
  frame.breakEvenLabel:ClearAllPoints()
  frame.breakEvenLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, top)
end

local function setHeader(name, icon, yield)
  frame.icon:SetTexture(icon)
  frame.name:SetText(name or "?")
  if yield and yield > 1 then
    frame.yield:SetText("Each craft makes " .. yield)
  else
    frame.yield:SetText("")
  end
end

-- Forever's own profession tabs, by the key in their frame's name.
local GAME_TAB_KEYS = { "Overview", 1, 2, 3, 4, 5, 6, 7 }
local TAB_SIZE = 36

-- How far the tabs beside the profession window reach past its right edge:
-- Forever's own and other addons'. TAB_SIZE before they are laid out.
local function stripWidth()
  local width = TAB_SIZE
  pcall(function()
    local window = blizzard.Frame()
    local frameRight = window:GetRight()
    if not frameRight then
      return
    end
    local function consider(tab)
      if type(tab) ~= "table" or not tab.IsShown or not tab:IsShown() then
        return
      end
      local right = tab:GetRight()
      if right and right - frameRight > width then
        width = right - frameRight
      end
    end
    for _, key in ipairs(GAME_TAB_KEYS) do
      consider(window["Professions" .. key .. "Tab"])
    end
    local bar = blizzard.TabSideBar()
    for _, tab in pairs(bar and bar.Tabs or {}) do
      consider(tab)
    end
  end)
  return width
end

-- Right of the strip's widest tab. Tabs move as addons place them, so this
-- runs on every refresh.
local function dock()
  local x = stripWidth() + GAP
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", blizzard.Frame(), "TOPRIGHT", x, 0)
  frame:SetPoint("BOTTOMLEFT", blizzard.Frame(), "BOTTOMRIGHT", x, 0)
end

local function build()
  fontSize = Style.FontSize()
  lineStep = Style.Scaled(BASE_LINE_STEP, fontSize)
  local iconSize = fontSize * 2 + GAP

  frame = CreateFrame("Frame", "MarginatorRecipePanel", blizzard.Frame(), "BackdropTemplate")
  Style.ApplyBackdrop(frame)
  frame:SetWidth(Style.Scaled(BASE_WIDTH, fontSize))
  frame:EnableMouse(true)
  frame:Hide()

  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetSize(iconSize, iconSize)
  frame.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -INSET)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(fontSize + 10, fontSize + 10)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function()
    MarginatorDB.recipePanelShown = false
    frame:Hide()
  end)

  frame.name = Style.CreateText(frame, "GameFontNormal", "LEFT", fontSize)
  frame.name:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", GAP + 2, 0)
  frame.name:SetPoint("RIGHT", close, "LEFT", -GAP, 0)
  Style.SetColor(frame.name, COLORS.GOLD)

  frame.yield = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.yield:SetPoint("TOPLEFT", frame.name, "BOTTOMLEFT", 0, -GAP)
  Style.SetColor(frame.yield, COLORS.GREY)

  frame.headerHeight = INSET + iconSize + GAP * 3

  local bigFont = fontSize + 4
  frame.breakEvenValue = Style.CreateText(frame, "GameFontHighlightLarge", "RIGHT", bigFont)
  frame.breakEvenLabel = Style.CreateText(frame, "GameFontHighlightLarge", "LEFT", bigFont)
  frame.breakEvenValue:SetPoint("TOP", frame.breakEvenLabel, "TOP", 0, 0)
  frame.breakEvenValue:SetPoint("RIGHT", frame, "RIGHT", -INSET, 0)
  frame.breakEvenLabel:SetText("Break-even per item")
  Style.SetColor(frame.breakEvenLabel, COLORS.GOLD)
  Style.SetColor(frame.breakEvenValue, COLORS.GOLD)

  frame.note = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.note:SetWordWrap(true)
  frame.note:SetPoint("TOPLEFT", frame.breakEvenLabel, "BOTTOMLEFT", 0, -GAP * 2)
  frame.note:SetPoint("RIGHT", frame, "RIGHT", -INSET, 0)
  frame.note:SetText(BREAK_EVEN_NOTE)
  Style.SetColor(frame.note, COLORS.GREY)

  local logButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  logButton:SetSize(Style.Scaled(90, fontSize), fontSize + 10)
  logButton:SetPoint("BOTTOM", frame, "BOTTOM", 0, INSET)
  logButton:SetText("Craft log")
  logButton:SetScript("OnClick", function()
    ns.CraftLogWindow.Toggle()
  end)

  -- Follows Blizzard's selection, a frame after its form redraws.
  local crafting = page()
  local form = blizzard.SchematicForm()
  if form and form.Init then
    hooksecurefunc(form, "Init", function()
      C_Timer.After(0, RecipePanel.Refresh)
    end)
  end
  -- The book page and other tabs hide the crafting page, and the panel too.
  if crafting.HookScript then
    crafting:HookScript("OnShow", function() RecipePanel.Refresh() end)
    crafting:HookScript("OnHide", function() RecipePanel.Refresh() end)
  end
end

function RecipePanel.Refresh()
  if not frame then
    if not page() then
      return
    end
    build()
  end

  local crafting = page()
  -- It sits beside Blizzard's window, which is off screen while the hub shows.
  local info = MarginatorDB.recipePanelShown and not ns.Hub.IsShown() and crafting:IsVisible() and selectedInfo()
  if not info then
    frame:Hide()
    return
  end

  local result = ns.Panel.ResultFor(info.recipeID)
  local nextIndex = 1
  if result then
    setHeader(result.recipe.name, result.recipe.icon, result.recipe.yield)
    nextIndex = fillResult(result)
  else
    setHeader(info.name, info.icon)
    nextIndex = setLine(nextIndex, "No prices yet for this recipe.", nil, COLORS.GREY)
  end
  hideLinesFrom(nextIndex)
  placeBreakEven(nextIndex, result ~= nil)
  dock()
  frame:Show()
end
