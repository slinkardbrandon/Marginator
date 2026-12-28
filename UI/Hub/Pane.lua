local _, ns = ...

-- The recipe pane on the hub's right: one recipe's reagents, its numbers per
-- item, a quantity, Craft and Search AH. Core/Pane.lua holds the rules.
--
-- state.pane, nil while closed = { recipeID, professionID, professionName,
--   name, icon, quantityText, result }. quantityText is only what the player
--   chose: a refresh never changes it. result is nil when the recipe has
--   none (see lookUp).
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local Pane = ns.Pane
local Style = ns.Style
local COLORS = Style.COLORS
local THEME = Style.THEME
local blizzard = ns.Integrations.Blizzard

local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local INSET = 8
local GAP = 4
-- Beside the reagent list, for its scroll bar.
local SCROLL_BAR_SPACE = 14
local REFRESH_SECONDS = 1
-- Where an item's icon is in C_Item.GetItemInfo's values.
local ITEM_INFO_ICON = 10

-- Tuned for a 10px font and scaled with the font size.
local BASE_STEP_WIDTH = 18
local BASE_BOX_WIDTH = 32
local BASE_MAX_WIDTH = 56
local BASE_SEARCH_WIDTH = 64

local SUMMARY_LABELS = { "Cost", "Sells at", "Profit", "Margin" }
-- A price is never both a spike or a scan median, and likely bait.
local NOTE_LINES = 2

local ui = {}
local ticker
-- The reagents the list was built for, and what its rows show now.
local listKey
local reagentRows = {}
-- The spell the secure button was last placed for, nil when none was.
local placedSpell

local function scaled(value)
  return Style.Scaled(value, internal.fontSize)
end

local function setEnabled(button, enabled)
  button:SetEnabled(enabled)
  button:SetAlpha(enabled and 1 or 0.4)
end

-- The recipe at today's prices. A Queue row's profession may not be the one
-- ranked, so its recipe then comes from the snapshots. Nil for a recipe in
-- neither, or before the first ranking.
local function lookUp(recipeID)
  local result = ns.Panel.ResultFor(recipeID)
  if result or not ns.Panel.ctx then
    return result
  end
  local recipes, recipesByOutputFor = ns.Snapshot.Merge(ns.Snapshot.All())
  for _, recipe in ipairs(recipes) do
    if recipe.id == recipeID then
      local ctx = {}
      for key, value in pairs(ns.Panel.ctx) do
        ctx[key] = value
      end
      ctx.recipesByOutputFor = recipesByOutputFor
      return ns.Profit.Evaluate(recipe, ctx)
    end
  end
  return nil
end

local function maxCrafts()
  local result = state.pane.result
  return result and Pane.Max(result.recipe, ns.Cart.InBags) or 0
end

local function openingSpell()
  return internal.openingSpell(state.pane.professionID, state.pane.professionName)
end

local function currentAction()
  local pane = state.pane
  local professionOpen = pane.professionID ~= nil and Hub.OpenProfession() == pane.professionID
  return Pane.Action({
    professionOpen = professionOpen,
    professionName = pane.professionName,
    canOpen = openingSpell() ~= nil,
    inCombat = internal.locked(),
    busy = ns.Batch.IsCrafting(),
    max = maxCrafts(),
    typed = Pane.Quantity(pane.quantityText),
    -- The client only answers these for the open profession.
    onCooldown = professionOpen and ns.Recipes.IsOnCooldown(pane.recipeID),
    missing = professionOpen and ns.Recipes.UnmetRequirement(pane.recipeID) or nil,
  })
end

-- What Search AH looks for. Skips an item whose name has not loaded.
local function searchTerms()
  local terms = {}
  local pane = state.pane
  if pane.result then
    local quantity = Pane.Quantity(pane.quantityText)
    for _, item in ipairs(Pane.SearchItems(pane.result, quantity, ns.Prices.GetVendorPrice)) do
      local name = blizzard.ItemName(item.itemID)
      if name then
        terms[#terms + 1] = { name = name, quantity = item.quantity }
      end
    end
  end
  return terms
end

local function setQuantity(quantity)
  state.pane.quantityText = tostring(quantity)
  ui.box:SetText(state.pane.quantityText)
  Hub.RefreshRecipe()
end

-- Runs inside the click: the game only crafts on a hardware event. Asks
-- again first, so a stale button never crafts more than the bags cover.
local function onCraftClick()
  if not state.pane then
    return
  end
  local action = currentAction()
  if action.kind == "craft" then
    ns.Batch.CraftRecipe(state.pane.recipeID, action.count, state.pane.name)
  end
  Hub.RefreshRecipe()
end

local function onSearchClick()
  if state.pane and not ns.Integrations.Auctionator.Search(searchTerms()) then
    Style.Chat("Auctionator could not search. Is the auction house open?")
  end
end

local function showReagentTooltip(row)
  local reagent = reagentRows[row.index]
  if not reagent then
    return
  end
  local value = "?"
  if reagent.unitCost then
    value = GetMoneyString(math.ceil(reagent.unitCost))
    if reagent.source then
      value = value .. " " .. reagent.source
    end
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(Style.ItemName(reagent.itemID))
  Style.StatLine("Each", value)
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

local function refreshReagents(result, quantity)
  reagentRows = Pane.Reagents(result, quantity, ns.Cart.Owned, ns.Cart.InBags)
  local ids = { state.pane.recipeID }
  for _, reagent in ipairs(reagentRows) do
    ids[#ids + 1] = reagent.itemID
  end
  local key = table.concat(ids, ":")
  if key == listKey then
    ui.scrollBox:ForEachFrame(fillReagentRow)
    return
  end
  listKey = key
  local elements = {}
  for index = 1, #reagentRows do
    elements[index] = { index = index }
  end
  ui.scrollBox:SetDataProvider(CreateDataProvider(elements))
end

-- Why the sale price is not simply today's listing, under the same
-- conditions as UI/RecipePanel.lua. Returns a list of { text, color }.
local function saleNotes(sale)
  local notes = {}
  if not sale then
    return notes
  end
  if sale.price ~= sale.listed then
    if sale.capped then
      notes[#notes + 1] = { "Spike: priced at the usual price.", COLORS.GREY }
    elseif sale.fallback then
      notes[#notes + 1] = { "No listing: " .. ns.Price.HISTORY_DAYS .. "-day scan median.", COLORS.GREY }
    end
  end
  if sale.bait then
    notes[#notes + 1] = { "Far under usual: may be bait.", COLORS.WARNING }
  end
  return notes
end

local function refreshSummary(result)
  local summary = Pane.Summary(result, ns.Prices.AfterCut())
  local values = ui.values
  values[1]:SetText(Style.SignedMoney(summary.costPerItem))
  values[2]:SetText(Style.SignedMoney(summary.salePrice))
  values[3]:SetText(Style.SignedMoney(summary.profitPerItem))
  values[4]:SetText(summary.margin and Style.SignedPercent(summary.margin) or "?")
  local color = COLORS.WHITE
  if summary.profitPerItem then
    color = summary.profitPerItem >= 0 and COLORS.GOOD or COLORS.BAD
  end
  Style.SetColor(values[3], color)
  Style.SetColor(values[4], color)

  local notes = saleNotes(result.sale)
  for index, line in ipairs(ui.notes) do
    local note = notes[index]
    line:SetShown(note ~= nil)
    if note then
      line:SetText(note[1])
      Style.SetColor(line, note[2])
    end
  end
  -- The reagent list takes the room the notes leave.
  ui.summary:SetHeight((#SUMMARY_LABELS + #notes) * ui.lineHeight + GAP * 2)
end

local function refreshHeader()
  local pane = state.pane
  local recipe = pane.result and pane.result.recipe
  ui.icon:SetTexture(recipe and recipe.icon or pane.icon or UNKNOWN_ICON)
  ui.name:SetText(recipe and recipe.name or pane.name or "?")
  if not recipe then
    ui.yield:SetText("No details yet for this recipe.")
  elseif (recipe.yield or 1) > 1 then
    ui.yield:SetText("Each craft makes " .. recipe.yield)
  else
    ui.yield:SetText("")
  end
end

-- Craft, or the button that opens the recipe's profession in its place.
local function refreshAction(hasResult)
  local action = currentAction()
  local opens = action.kind == "open"
  ui.craft:SetShown(hasResult and not opens)
  ui.craft.Text:SetText(action.text)
  setEnabled(ui.craft, action.enabled)
  ui.open:SetShown(opens)
  ui.open.Text:SetText(action.text)
  setEnabled(ui.open, action.enabled)

  -- Placing a secure button hides and shows the ones under the mouse, so
  -- only when this one changes.
  local spell = opens and action.enabled and openingSpell() or nil
  ui.open.data = { spell = spell }
  if spell ~= placedSpell then
    placedSpell = spell
    internal.placeSecure()
  end
end

-- Redraws from the stored result and live bags, cooldown and profession.
function Hub.RefreshRecipe()
  local pane = state.pane
  if not pane or not Hub.IsShown() then
    return
  end
  local result = pane.result
  local hasResult = result ~= nil
  refreshHeader()
  ui.body:SetShown(hasResult)
  if hasResult then
    refreshReagents(result, Pane.Quantity(pane.quantityText))
    refreshSummary(result)
    local max = maxCrafts()
    ui.max.Text:SetText("Max " .. max)
    setEnabled(ui.max, max > 0)
  end
  refreshAction(hasResult)
  local atAuctionHouse = hasResult and state.atAuctionHouse
  ui.search:SetShown(atAuctionHouse)
  if atAuctionHouse then
    setEnabled(ui.search, #searchTerms() > 0)
  end
end

-- Looks the numbers up again, after a scan or a new ranking.
function Hub.RepriceRecipe()
  if not state.pane or not Hub.IsShown() then
    return
  end
  state.pane.result = lookUp(state.pane.recipeID)
  Hub.RefreshRecipe()
end

-- recipe = { id, professionID, professionName, name, icon }; icon may be nil.
function Hub.OpenRecipe(recipe)
  if not internal.frame then
    return
  end
  local previous = state.pane
  local isSame = previous ~= nil and previous.recipeID == recipe.id
  state.pane = {
    recipeID = recipe.id,
    professionID = recipe.professionID,
    professionName = recipe.professionName,
    name = recipe.name,
    icon = recipe.icon,
    quantityText = isSame and previous.quantityText or "1",
  }
  if not isSame then
    ui.box:ClearFocus()
    ui.box:SetText(state.pane.quantityText)
  end
  Hub.SetPane(true)
  -- No event fires when the player walks up to an anvil or a cast ends.
  if not ticker then
    ticker = C_Timer.NewTicker(REFRESH_SECONDS, function() Hub.RefreshRecipe() end)
  end
  Hub.RepriceRecipe()
end

function Hub.CloseRecipe()
  if not state.pane then
    return
  end
  state.pane = nil
  if ticker then
    ticker:Cancel()
    ticker = nil
  end
  ui.box:ClearFocus()
  ui.open.data = nil
  placedSpell = nil
  Hub.SetPane(false)
end

-- Closes the pane when the rail moves to another profession than its own.
function internal.keepRecipeOnLand(entry)
  if state.pane and not Pane.KeepOnLand(entry, state.pane.professionID) then
    Hub.CloseRecipe()
  end
end

-- The open button while a click on it has to cast, for RailSecure.lua.
function internal.paneCastingEntry()
  local button = ui.open
  if state.pane and button.data and button.data.spell and button:IsVisible() and button:IsEnabled() then
    return button
  end
  return nil
end

local function dividerAbove(frame)
  local line = frame:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(THEME.DIVIDER[1], THEME.DIVIDER[2], THEME.DIVIDER[3], THEME.DIVIDER[4])
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  line:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
end

local function buildHeader(parent)
  local fontSize = internal.fontSize
  local iconSize = fontSize * 2 + GAP
  ui.icon = parent:CreateTexture(nil, "ARTWORK")
  ui.icon:SetSize(iconSize, iconSize)
  ui.icon:SetPoint("TOPLEFT", parent, "TOPLEFT", INSET, -INSET)

  local close = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
  close:SetSize(fontSize + 10, fontSize + 10)
  close:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() Hub.CloseRecipe() end)

  ui.name = Style.CreateText(parent, "GameFontNormal", "LEFT", fontSize)
  ui.name:SetPoint("TOPLEFT", ui.icon, "TOPRIGHT", GAP + 2, 0)
  ui.name:SetPoint("RIGHT", close, "LEFT", -GAP, 0)
  Style.SetColor(ui.name, THEME.HEADER_TEXT)
  ui.yield = Style.CreateText(parent, "GameFontHighlight", "LEFT", fontSize)
  ui.yield:SetPoint("TOPLEFT", ui.name, "BOTTOMLEFT", 0, -GAP)
  -- Runs on under the close button.
  ui.yield:SetPoint("TOPRIGHT", ui.name, "BOTTOMRIGHT", fontSize + 8, -GAP)
  Style.SetColor(ui.yield, COLORS.GREY)
end

local function buildQuantityRow(parent, height)
  local fontSize = internal.fontSize
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(height)
  row:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", INSET, INSET + height + GAP)
  row:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -INSET, INSET + height + GAP)

  local function step(by)
    return function()
      local quantity = Pane.Quantity(state.pane.quantityText) + by
      setQuantity(math.max(1, math.min(quantity, ns.Picks.MAX_OVERRIDE)))
    end
  end
  local minus = internal.flatButton(row, "-", scaled(BASE_STEP_WIDTH), height, step(-1))
  minus:SetPoint("LEFT", row, "LEFT", 0, 0)

  local box = CreateFrame("EditBox", nil, row)
  ui.box = box
  box:SetSize(scaled(BASE_BOX_WIDTH), height)
  box:SetPoint("LEFT", minus, "RIGHT", GAP, 0)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(3)
  box:SetFontObject("GameFontHighlight")
  local path, _, flags = box:GetFont()
  box:SetFont(path, fontSize, flags)
  box:SetJustifyH("CENTER")
  Style.Fill(box, THEME.WINDOW)
  Style.Outline(box, THEME.TAB_EDGE)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput and state.pane then
      state.pane.quantityText = self:GetText()
      Hub.RefreshRecipe()
    end
  end)
  -- Taking ESC here keeps it from closing the hub.
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  local plus = internal.flatButton(row, "+", scaled(BASE_STEP_WIDTH), height, step(1))
  plus:SetPoint("LEFT", box, "RIGHT", GAP, 0)
  ui.max = internal.flatButton(row, "Max", scaled(BASE_MAX_WIDTH), height, function()
    setQuantity(math.max(maxCrafts(), 1))
  end)
  ui.max:SetPoint("LEFT", plus, "RIGHT", GAP, 0)
  return row
end

local function buildSummary(parent, above)
  local fontSize = internal.fontSize
  ui.lineHeight = fontSize + 4
  local summary = CreateFrame("Frame", nil, parent)
  ui.summary = summary
  summary:SetPoint("BOTTOMLEFT", above, "TOPLEFT", 0, GAP)
  summary:SetPoint("BOTTOMRIGHT", above, "TOPRIGHT", 0, GAP)
  summary:SetHeight(#SUMMARY_LABELS * ui.lineHeight + GAP * 2)
  dividerAbove(summary)

  ui.values = {}
  for index, label in ipairs(SUMMARY_LABELS) do
    local top = -(GAP + (index - 1) * ui.lineHeight)
    local text = Style.CreateText(summary, "GameFontHighlight", "LEFT", fontSize)
    text:SetPoint("TOPLEFT", summary, "TOPLEFT", 0, top)
    text:SetText(label)
    Style.SetColor(text, THEME.MUTED_TEXT)
    ui.values[index] = Style.CreateText(summary, "GameFontHighlight", "RIGHT", fontSize)
    ui.values[index]:SetPoint("TOPRIGHT", summary, "TOPRIGHT", 0, top)
  end
  ui.notes = {}
  for index = 1, NOTE_LINES do
    local top = -(GAP + (#SUMMARY_LABELS + index - 1) * ui.lineHeight)
    local note = Style.CreateText(summary, "GameFontHighlight", "LEFT", fontSize)
    note:SetPoint("TOPLEFT", summary, "TOPLEFT", 0, top)
    note:SetPoint("TOPRIGHT", summary, "TOPRIGHT", 0, top)
    ui.notes[index] = note
  end
end

local function buildReagentList(parent)
  local fontSize = internal.fontSize
  local label = Style.CreateText(parent, "GameFontNormal", "LEFT", fontSize)
  label:SetPoint("TOPLEFT", ui.icon, "BOTTOMLEFT", 0, -INSET)
  label:SetText("Reagents")
  Style.SetColor(label, THEME.HEADER_TEXT)

  ui.scrollBox = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  ui.scrollBox:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -GAP)
  ui.scrollBox:SetPoint("BOTTOMRIGHT", ui.summary, "TOPRIGHT", -SCROLL_BAR_SPACE, GAP)
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", ui.scrollBox, "TOPRIGHT", 6, 0)
  scrollBar:SetPoint("BOTTOMLEFT", ui.scrollBox, "BOTTOMRIGHT", 6, 0)
  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(fontSize + 8)
  listView:SetElementInitializer("Button", initReagentRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(ui.scrollBox, scrollBar, listView)
end

local function buildActions(parent, height)
  local searchWidth = scaled(BASE_SEARCH_WIDTH)
  ui.search = internal.flatButton(parent, "Search AH", searchWidth, height, onSearchClick)
  ui.search:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -INSET, INSET)

  local function place(button)
    button:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", INSET, INSET)
    button:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -INSET - searchWidth - GAP, INSET)
  end
  ui.craft = internal.flatButton(parent, "Craft", 1, height, onCraftClick)
  place(ui.craft)
  -- The secure button over it normally takes this click.
  ui.open = internal.flatButton(parent, "Open", 1, height, function()
    internal.couldNotOpen(state.pane.professionName or "the profession")
  end)
  place(ui.open)
end

-- Fills the pane once. Everything but the header and the buttons is in
-- `body`, which hides while there is no result.
function internal.buildPane()
  local parent = internal.pane
  local height = internal.fontSize + 8
  buildHeader(parent)
  ui.body = CreateFrame("Frame", nil, parent)
  ui.body:SetAllPoints(parent)
  buildSummary(ui.body, buildQuantityRow(ui.body, height))
  buildReagentList(ui.body)
  buildActions(parent, height)
end
