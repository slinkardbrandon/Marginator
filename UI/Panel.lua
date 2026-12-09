local _, ns = ...

-- The overlay: laid over the profession window's crafting page, opened from
-- a tab on the shared strip beside the window. Three tabs:
--   "Craft today": a short list of what to make and how many.
--   "All recipes": every learned recipe with the full numbers.
--   "Queue": the build queue, with shopping, banking and crafting.
local Panel = {}
ns.Panel = Panel

local Style = ns.Style
local COLORS = Style.COLORS

-- Widths below are tuned for a 10px font and scale with the font size.
local BASE_QUANTITY_WIDTH = 40
local BASE_SPEND_WIDTH = 85
local BASE_TOTAL_WIDTH = 85
local BASE_REMOVE_WIDTH = 18
local BASE_START_BUTTON_WIDTH = 80
local DEFAULT_SORT_KEY = "profit"
-- Above every child of the crafting page. Auctionator's cost text sits at a
-- fixed level of 520 (AuctionatorCraftingInfoProfessionsFrameTemplate), so
-- the overlay never goes below MIN_FRAME_LEVEL.
local FRAME_LEVEL_ABOVE_PAGE = 100
local MIN_FRAME_LEVEL = 530
-- The page reaches up under the window's title and portrait, and the rank
-- bar draws on top of anything there. The overlay starts below the rank bar,
-- or this far down when there is none.
local RANK_BAR_GAP = 12
local FALLBACK_TOP_INSET = 100
local MAX_TOP_INSET = 200

local TAB_LABELS = {
  picks = "Craft today",
  all = "All recipes",
  queue = "Queue",
}

local STATUS_COLORS = {
  profit = { 1, 1, 1 },
  thin = { 1, 0.6, 0.1 },
  loss = { 1, 0.25, 0.25 },
  unknown = { 0.5, 0.5, 0.5 },
}

-- Slow sellers keep their status colour, dimmed.
local SLOW_DIM = 0.6
-- A listing this many times the market value gets called out.
local OVERPRICED_RATIO = 1.5

local CHAIN_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
local COOLDOWN_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

-- Section breaks in the full list. Each labels the rows below it.
local REPEATABLE_DIVIDER = { divider = true, label = "Repeatable" }
local NOT_WORTH_DIVIDER = { divider = true, label = "Losses and unpriced" }

local NAME_TIP = "Recipes with a cooldown come first. Within a section, slow sellers drop below "
  .. "the ones that sell, and losses sit under their own divider."

---------------------------------------------------------------------------
-- Formatting helpers
---------------------------------------------------------------------------

local function hasCraftedReagent(result)
  for _, reagent in ipairs(result.reagents) do
    if reagent.source == "craft" then
      return true
    end
  end
  return false
end

-- Cooldown, chain and recipe icons, then the name.
local function recipeLabel(result)
  local recipe = result.recipe
  local prefix = ""
  if recipe.hasCooldown then
    prefix = prefix .. Style.InlineIcon(COOLDOWN_ICON, Panel.fontSize)
  end
  if hasCraftedReagent(result) then
    prefix = prefix .. Style.InlineIcon(CHAIN_ICON, Panel.fontSize)
  end
  if recipe.icon then
    prefix = prefix .. Style.InlineIcon(recipe.icon, Panel.fontSize + 2)
  end
  return prefix .. recipe.name
end

-- Selects a recipe in Blizzard's own list, which shows its schematic.
-- C_TradeSkillUI.OpenRecipe is protected, so the list does it instead.
local function selectRecipe(recipeID, name)
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  local list = page and page.RecipeList
  local ok, info = false, nil
  if list and type(list.SelectRecipe) == "function" then
    ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, recipeID)
  end
  if not ok or type(info) ~= "table" or not pcall(list.SelectRecipe, list, info, true) then
    Style.Chat("pick " .. (name or "it") .. " in the list.")
  end
end

-- A recipe row click: back to Blizzard's view, with that recipe selected.
local function openRecipe(result)
  if not result then
    return
  end
  Panel.Close(true)
  selectRecipe(result.recipe.id, result.recipe.name)
end

---------------------------------------------------------------------------
-- "All recipes" tab
---------------------------------------------------------------------------

-- Numeric columns, left to right. `needsSaleRate` columns only show with TSM.
local ALL_COLUMNS = {
  {
    key = "cost", label = "Cost", width = 80,
    tip = "What the reagents for one craft cost, each at its cheapest source: vendor, auction or crafting it.",
    format = function(result)
      if result.cost == nil then
        return "?"
      end
      return GetMoneyString(result.cost)
    end,
  },
  {
    key = "profit", label = "Profit", width = 80,
    tip = "Gold made per craft: the sale price after the auction house cut, minus reagent cost. "
      .. "The sale price is the cheapest listing. A listing far above its usual price "
      .. "(over 50% by default, /marginator spike) uses the usual price instead.",
    format = function(result) return Style.SignedMoney(result.profit) end,
  },
  {
    key = "margin", label = "Margin", width = 45,
    tip = "Profit as a percentage of what the reagents cost.",
    format = function(result)
      if result.margin == nil then
        return "?"
      end
      return Style.Percent(result.margin)
    end,
  },
  {
    key = "saleRate", label = "Sells", width = 40, needsSaleRate = true,
    tip = "TSM's region sale rate: the share of posted auctions that actually sell.",
    format = function(result)
      if result.saleRate == nil then
        return "?"
      end
      return Style.Percent(result.saleRate)
    end,
  },
}

-- How the crafted item actually trades on this realm (TSM) and what recent
-- scans saw (Auctionator). Read on hover, not on every refresh.
local function addMarketLines(result)
  local recipe = result.recipe
  local market = ns.Market.Get(recipe.outputItemID)
  local listed = ns.Prices.GetAuctionPrice(recipe.outputItemID)

  if market.marketValue or market.soldPerDay or market.myAvgSell then
    GameTooltip:AddLine(" ")
    Style.NoteLine("Market", COLORS.GOLD)
    if listed then
      Style.StatLine("Lowest listing now", GetMoneyString(listed))
    end
    if market.marketValue then
      Style.StatLine("Market value, your realm", GetMoneyString(market.marketValue))
      if listed and listed >= market.marketValue * OVERPRICED_RATIO then
        Style.NoteLine("Listed well above its market value", COLORS.WARNING)
      end
    end
    if market.historical then
      Style.StatLine("Historical price", GetMoneyString(market.historical))
    end
    if market.soldPerDay then
      Style.StatLine("Sold per day", string.format("%.1f", market.soldPerDay))
    end
    if market.available then
      Style.StatLine("Listed at last scan", tostring(market.available))
    end
    if result.saleRate then
      Style.StatLine("Auctions that sell", Style.Percent(result.saleRate))
    end
    if market.myAvgSell then
      Style.StatLine("Your average sale", GetMoneyString(market.myAvgSell))
    end
    if market.mySaleRate then
      Style.StatLine("Your auctions that sell", Style.Percent(market.mySaleRate))
    end
  end

  if #market.history > 0 then
    GameTooltip:AddLine(" ")
    Style.NoteLine("Recent scans", COLORS.GOLD)
    for _, entry in ipairs(market.history) do
      local value = entry.minSeen and GetMoneyString(entry.minSeen) or "?"
      if entry.available then
        value = value .. "  (" .. entry.available .. " listed)"
      end
      Style.StatLine(entry.date or "?", value)
    end
  end
end

local function showRecipeTooltip(row)
  local result = row.result
  if not result then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(result.recipe.name)
  if result.revenue then
    Style.StatLine("Revenue after cut", GetMoneyString(result.revenue))
  end
  if result.sale then
    Style.StatLine("Priced at", GetMoneyString(result.sale.price))
    Style.SaleNotes(result.sale)
  end
  for _, reagent in ipairs(result.reagents) do
    if reagent.source == "craft" then
      Style.NoteLine(
        "Craft " .. Style.ItemName(reagent.itemID) .. ": " .. GetMoneyString(math.ceil(reagent.unitCost)),
        COLORS.GOOD
      )
    elseif reagent.unitCost == nil then
      Style.NoteLine("No price: " .. Style.ItemName(reagent.itemID), COLORS.GREY)
    end
  end
  if result.revenue == nil then
    Style.NoteLine("No price for the crafted item", COLORS.GREY)
  end
  if result.slow then
    Style.NoteLine("Slow seller: only " .. Style.Percent(result.saleRate) .. " of auctions sell", COLORS.WARNING)
  end
  if result.recipe.onCooldown then
    Style.NoteLine("On cooldown", STATUS_COLORS.thin)
  elseif result.recipe.hasCooldown then
    Style.NoteLine("Has a cooldown", STATUS_COLORS.thin)
  end
  addMarketLines(result)
  GameTooltip:Show()
end

local function buildRecipeRow(row)
  Style.StyleRow(row)

  row.cells = {}
  local offset = 0
  for index = #Panel.columns, 1, -1 do
    local column = Panel.columns[index]
    local cell = Style.CreateText(row, "GameFontHighlight", "RIGHT", Panel.fontSize)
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
  row:SetScript("OnClick", function(self) openRecipe(self.result) end)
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

local function initRecipeRow(row, result)
  if not row.cells then
    buildRecipeRow(row)
  end
  if result.divider then
    initDividerRow(row, result)
    return
  end

  row.result = result
  row:EnableMouse(true)
  row.Divider:Hide()

  local color = STATUS_COLORS[result.status] or STATUS_COLORS.profit
  local dim = result.slow and SLOW_DIM or 1
  row.Name:SetText(recipeLabel(result))
  Style.SetColor(row.Name, color, dim)
  for index, column in ipairs(Panel.columns) do
    local cell = row.cells[index]
    cell:SetText(column.format(result))
    if result.slow and column.key == "saleRate" then
      Style.SetColor(cell, COLORS.WARNING)
    else
      Style.SetColor(cell, color, dim)
    end
  end
end

local function isValidKey(key)
  if key == "name" then
    return true
  end
  for _, column in ipairs(Panel.columns) do
    if column.key == key then
      return true
    end
  end
  return false
end

local function activeKey()
  local key = MarginatorDB.sortKey
  if key and isValidKey(key) then
    return key
  end
  return DEFAULT_SORT_KEY
end

local function onHeaderClick(key)
  if key == activeKey() then
    MarginatorDB.sortDescending = not MarginatorDB.sortDescending
  else
    MarginatorDB.sortKey = key
    MarginatorDB.sortDescending = true
  end
  Panel.Render()
end

local function makeHeaderButton(header, key, label, justify, tip)
  local button = CreateFrame("Button", nil, header)
  button:SetHeight(Panel.headerHeight)
  local text = Style.CreateText(button, "GameFontNormal", justify, Panel.fontSize)
  text:SetAllPoints(button)
  text:SetText(label)
  button.Text = text
  button:SetScript("OnClick", function() onHeaderClick(key) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(label)
    GameTooltip:AddLine(tip, 1, 1, 1, true)
    GameTooltip:AddLine("Click to sort. Click again to reverse.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  Panel.headerButtons[key] = button
  return button
end

local function buildRecipeHeader(header)
  Panel.headerButtons = {}
  local offset = 0
  for index = #Panel.columns, 1, -1 do
    local column = Panel.columns[index]
    local button = makeHeaderButton(header, column.key, column.label, "RIGHT", column.tip)
    button:SetWidth(column.width)
    button:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
    offset = offset + column.width
  end

  local nameButton = makeHeaderButton(header, "name", "Recipe", "LEFT", NAME_TIP)
  nameButton:SetPoint("LEFT", header, "LEFT", 2, 0)
  nameButton:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
end

local function updateRecipeHeader()
  local key = activeKey()
  for buttonKey, button in pairs(Panel.headerButtons) do
    Style.SetColor(button.Text, buttonKey == key and COLORS.WHITE or COLORS.GOLD)
  end
end

local function append(list, items)
  for _, item in ipairs(items) do
    list[#list + 1] = item
  end
end

-- Top to bottom:
--   cooldown recipes (sellers, slow sellers, losses, unpriced)
--   "Repeatable" divider
--   repeatable recipes that sell, then slow but profitable ones
--   "Losses and unpriced" divider
--   repeatable losses, slow losses, unpriced
-- Every group uses the same sort key and direction.
local function buildRecipeList(results)
  local key = activeKey()
  local descending = MarginatorDB.sortDescending ~= false
  local limited, repeatable = ns.Rank.Partition(results)

  local list = {}
  local limitedWorth, limitedNotWorth = ns.Rank.Arrange(limited, key, descending)
  append(list, limitedWorth)
  append(list, limitedNotWorth)

  local worth, notWorth = ns.Rank.Arrange(repeatable, key, descending)
  if #list > 0 and #repeatable > 0 then
    list[#list + 1] = REPEATABLE_DIVIDER
  end
  append(list, worth)
  if #worth > 0 and #notWorth > 0 then
    list[#list + 1] = NOT_WORTH_DIVIDER
  end
  append(list, notWorth)
  return list
end

---------------------------------------------------------------------------
-- "Craft today" tab
---------------------------------------------------------------------------

local function quantityText(pick)
  if pick.quantity == nil then
    return "?"
  end
  return "x" .. pick.quantity
end

-- Short on purpose: why this recipe is on the list, and nothing else.
local function showPickTooltip(row)
  local pick = row.pick
  if not pick then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(pick.result.recipe.name)
  local yield = pick.result.recipe.yield
  if yield > 1 then
    local crafts = pick.quantity or 1
    Style.StatLine("Makes", crafts .. " crafts x " .. yield .. " = " .. (crafts * yield))
  end
  Style.StatLine("Spend on reagents", GetMoneyString(pick.spend))
  Style.StatLine("Profit after selling", GetMoneyString(pick.total), COLORS.GOOD)
  Style.StatLine("Profit per craft", GetMoneyString(pick.profit))
  Style.StatLine("Priced at", GetMoneyString(pick.sellPrice))
  if pick.soldPerDay then
    Style.StatLine("Sold per day", string.format("%.1f", pick.soldPerDay))
  end
  if pick.overridden then
    Style.StatLine("Suggested", pick.suggested and ("x" .. pick.suggested) or "?")
  end
  Style.SaleNotes(pick.result.sale)
  if pick.spike then
    Style.NoteLine("This profit relies on today's raised price. Sell soon, before it drops back.",
      COLORS.WARNING)
  end
  if pick.flooded then
    Style.NoteLine("Crowded: " .. pick.available .. " already listed, so the quantity is cut back.", COLORS.WARNING)
  end
  if pick.result.recipe.hasCooldown then
    Style.NoteLine("Cooldown recipe: one craft.", COLORS.GREY)
  elseif pick.quantity == nil then
    Style.NoteLine("No sales data for a quantity. TradeSkillMaster supplies it.", COLORS.GREY)
  end
  if pick.budgetCapped then
    Style.NoteLine("Cut back to fit your gold, keeping 15% in reserve.", COLORS.WARNING)
  end
  if pick.overridden then
    Style.NoteLine("Your quantity. Right-click Make to reset.", COLORS.GREY)
  end
  GameTooltip:AddLine(" ")
  Style.NoteLine("Click: open the recipe.", COLORS.GREY)
  if not pick.result.recipe.hasCooldown then
    Style.NoteLine("Click Make: change the quantity.", COLORS.GREY)
  end
  Style.NoteLine("x: hide for this session.", COLORS.GREY)
  GameTooltip:Show()
end

-- A child button swallows the row's hover, so it lights the row and shows
-- the pick tooltip itself.
local function forwardHover(button, row)
  button:SetScript("OnEnter", function(self)
    if self.Text then
      Style.SetColor(self.Text, COLORS.WHITE)
    end
    row:LockHighlight()
    showPickTooltip(row)
  end)
  button:SetScript("OnLeave", function(self)
    if self.Text then
      Style.SetColor(self.Text, COLORS.GOLD)
    end
    row:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

local function closeQuantityBox(row)
  local box = row.QuantityBox
  if box then
    box:ClearFocus()
    box:Hide()
  end
end

-- An inline box over the Make cell. Enter stores the typed quantity as an
-- override; Escape or clicking away closes it with no change.
local function openQuantityBox(row)
  local box = row.QuantityBox
  if not box then
    box = CreateFrame("EditBox", nil, row)
    box:SetAllPoints(row.Make)
    box:SetFrameLevel(row.Make:GetFrameLevel() + 2)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetFontObject("GameFontHighlight")
    local path, _, flags = box:GetFont()
    box:SetFont(path, Panel.fontSize, flags)
    box:SetJustifyH("RIGHT")
    box:SetTextInsets(2, 2, 0, 0)
    local background = box:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(box)
    background:SetColorTexture(0, 0, 0, 0.85)
    box:SetScript("OnEnterPressed", function(self)
      -- Rows are recycled: key by the pick the row shows now.
      local pick = row.pick
      local value = ns.Picks.ClampOverride(self:GetText())
      if pick and value then
        ns.pickEdits.overrides[pick.result.recipe.id] = value
      end
      closeQuantityBox(row)
      Panel.Reselect()
    end)
    box:SetScript("OnEscapePressed", function() closeQuantityBox(row) end)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    row.QuantityBox = box
  end
  box:SetText(row.pick.quantity and tostring(row.pick.quantity) or "")
  box:Show()
  box:SetFocus()
  box:HighlightText()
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
      openRecipe(pick.result)
    end
    return
  end
  if mouseButton == "RightButton" then
    ns.pickEdits.overrides[recipe.id] = nil
    Panel.Reselect()
  else
    openQuantityBox(row)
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

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", Panel.fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row:SetScript("OnEnter", showPickTooltip)
  row:SetScript("OnClick", function(self)
    if self.pick then
      openRecipe(self.pick.result)
    end
  end)
end

local function initPickRow(row, pick)
  if not row.Total then
    buildPickRow(row)
  end
  -- A re-render closes an open quantity box without saving.
  closeQuantityBox(row)
  row.pick = pick
  row.Name:SetText(recipeLabel(pick.result))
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

-- Freezes the picks into this character's build queue and switches to the
-- Queue tab. Replaces any queue already there: the caller asks first.
function Panel.StartBatch()
  local picks = Panel.picks or {}
  if #picks == 0 or not Panel.ctx then
    return
  end
  ns.SetQueue(ns.Queue.FromPicks(picks, Panel.ctx, time()))
  for key, value in pairs(ns.Overlay.OnStartBatch()) do
    MarginatorDB[key] = value
  end
  -- Views hidden now catch up when they show.
  ns.Batch.Changed()
  Panel.Open(false)
end

-- A batch with work left is only replaced after a prompt.
local function onStartBatchClick()
  local queue = ns.GetQueue()
  if queue and #(ns.Queue.Sections(queue)) > 0 then
    StaticPopup_Show("MARGINATOR_REPLACE_QUEUE")
    return
  end
  Panel.StartBatch()
end

---------------------------------------------------------------------------
-- Footer ("Craft today" tab): totals, Start batch and data freshness
---------------------------------------------------------------------------

local FOOTER_LINES = 2
local FOOTER_REFRESH_SECONDS = 60

-- Text and colour for the Auctionator line.
local function scanLine(now)
  local status = ns.Freshness.Status(now, ns.DataAge.ScanTime(), ns.Freshness.SCAN_LIMIT)
  if not status.known then
    return "No Auctionator scan on record. Scan at the auction house.", COLORS.WARNING
  end
  if status.stale then
    return "Auctionator scan: " .. status.text .. ". Rescan at the auction house.", COLORS.WARNING
  end
  return "Auctionator scan: " .. status.text, COLORS.GREY
end

-- Text and colour for the TSM line, or nil when TSM is not loaded.
local function tsmLine(now)
  if not ns.SaleRate.IsAvailable() then
    return nil
  end
  local status = ns.Freshness.Status(now, ns.DataAge.TsmTime(), ns.Freshness.TSM_LIMIT)
  if not status.known then
    return "TSM prices: age unknown", COLORS.GREY
  end
  if status.stale then
    return "TSM prices: " .. status.text .. ". Type /reload with the TSM app running.", COLORS.WARNING
  end
  return "TSM prices: " .. status.text, COLORS.GREY
end

local function updateFooter()
  local footer = Panel.footer
  if not footer then
    return
  end
  local now = time()
  local scanText, scanColor = scanLine(now)
  footer.Scan:SetText(scanText)
  Style.SetColor(footer.Scan, scanColor)

  local tsmText, tsmColor = tsmLine(now)
  footer.Tsm:SetText(tsmText or "")
  if tsmColor then
    Style.SetColor(footer.Tsm, tsmColor)
  end

  local picks = Panel.picks or {}
  if #picks == 0 then
    footer.Totals:SetText("")
  else
    local spend, profit = ns.Shopping.Totals(picks)
    footer.Totals:SetText(
      "All " .. #picks .. ": spend " .. GetMoneyString(spend) .. ", profit " .. GetMoneyString(profit)
    )
  end
  footer.StartButton:SetEnabled(#picks > 0)
end

local function buildFooter(panel)
  local lineHeight = Panel.fontSize + 4
  local actionHeight = Panel.fontSize + 12
  local footer = CreateFrame("Frame", nil, panel)
  footer:SetHeight(actionHeight + lineHeight * FOOTER_LINES + 12)
  footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 8)
  footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)

  local rule = footer:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
  rule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)

  -- Action line: the whole list's spend and profit, and the Start batch button.
  footer.StartButton = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
  footer.StartButton:SetSize(Style.Scaled(BASE_START_BUTTON_WIDTH, Panel.fontSize), actionHeight)
  footer.StartButton:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -5)
  footer.StartButton:SetText("Start batch")
  footer.StartButton:SetScript("OnClick", onStartBatchClick)
  footer.StartButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Start batch")
    GameTooltip:AddLine(
      "Freezes this list as your build queue and switches to the Queue tab, "
        .. "which tracks the shopping, banking and crafting.",
      1, 1, 1, true
    )
    GameTooltip:AddLine("A rescan will not change a batch once it has started.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  footer.StartButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  footer.Totals = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - actionHeight / 2)
  footer.Totals:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)

  footer.Scan = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Scan:SetPoint("TOPLEFT", footer, "TOPLEFT", 2, -11 - actionHeight)
  footer.Scan:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -11 - actionHeight)

  footer.Tsm = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Tsm:SetPoint("TOPLEFT", footer.Scan, "BOTTOMLEFT", 0, -4)
  footer.Tsm:SetPoint("TOPRIGHT", footer.Scan, "BOTTOMRIGHT", 0, -4)

  -- Ages tick over while the window sits open.
  C_Timer.NewTicker(FOOTER_REFRESH_SECONDS, function()
    if footer:IsVisible() then
      updateFooter()
    end
  end)
  return footer
end

---------------------------------------------------------------------------
-- Shared frame plumbing
---------------------------------------------------------------------------

-- One tab's content: a header strip, a scrolling list and an empty label.
-- `bottomAnchor` is the frame the list stops above, or nil for the panel edge.
local function createView(panel, tabs, initializer, emptyText, bottomAnchor)
  local view = {}

  view.header = CreateFrame("Frame", nil, panel)
  view.header:SetHeight(Panel.headerHeight)
  view.header:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  view.header:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", -18, -4)

  view.scrollBox = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  view.scrollBox:SetPoint("TOPLEFT", view.header, "BOTTOMLEFT", 0, -2)
  if bottomAnchor then
    view.scrollBox:SetPoint("BOTTOMRIGHT", bottomAnchor, "TOPRIGHT", -18, 4)
  else
    view.scrollBox:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -26, 8)
  end

  view.scrollBar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
  view.scrollBar:SetPoint("TOPLEFT", view.scrollBox, "TOPRIGHT", 6, 0)
  view.scrollBar:SetPoint("BOTTOMLEFT", view.scrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(Panel.rowHeight)
  listView:SetElementInitializer("Button", initializer)
  ScrollUtil.InitScrollBoxListWithScrollBar(view.scrollBox, view.scrollBar, listView)

  view.emptyLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  view.emptyLabel:SetPoint("CENTER", view.scrollBox, "CENTER", 0, 0)
  view.emptyLabel:SetText(emptyText)

  function view:SetShown(shown)
    self.header:SetShown(shown)
    self.scrollBox:SetShown(shown)
    self.scrollBar:SetShown(shown)
    self.emptyLabel:SetShown(shown and self.isEmpty == true)
  end

  function view:SetItems(items)
    self.isEmpty = #items == 0
    self.scrollBox:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
  end

  return view
end

local function activeTab()
  return ns.Overlay.Tab(MarginatorDB.tab)
end

local function buildTabs(panel)
  local tabs = CreateFrame("Frame", nil, panel)
  tabs:SetHeight(Panel.headerHeight)
  tabs:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
  tabs:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)

  local underline = tabs:CreateTexture(nil, "ARTWORK")
  underline:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  underline:SetHeight(1)
  underline:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", 0, 0)
  underline:SetPoint("BOTTOMRIGHT", tabs, "BOTTOMRIGHT", 0, 0)

  Panel.tabButtons = {}
  local offset = 0
  for _, key in ipairs(ns.Overlay.TABS) do
    local button = CreateFrame("Button", nil, tabs)
    local text = Style.CreateText(button, "GameFontNormal", "LEFT", Panel.fontSize)
    text:SetPoint("LEFT", button, "LEFT", 2, 0)
    text:SetText(TAB_LABELS[key])
    button.Text = text
    button:SetSize(text:GetStringWidth() + 20, Panel.headerHeight)
    button:SetPoint("LEFT", tabs, "LEFT", offset, 0)
    button:SetScript("OnClick", function()
      MarginatorDB.tab = key
      Panel.Render()
    end)
    Panel.tabButtons[key] = button
    offset = offset + button:GetWidth()
  end
  return tabs
end

-- Shows the active tab and refills it from the last results.
function Panel.Render()
  if not Panel.frame then
    return
  end
  local tab = activeTab()
  for key, button in pairs(Panel.tabButtons) do
    Style.SetColor(button.Text, key == tab and COLORS.WHITE or COLORS.GREY)
  end

  Panel.recipeView:SetItems(buildRecipeList(Panel.results or {}))
  Panel.pickView:SetItems(Panel.picks or {})
  updateRecipeHeader()

  Panel.recipeView:SetShown(tab == "all")
  Panel.pickView:SetShown(tab == "picks")
  Panel.footer:SetShown(tab == "picks")
  -- Showing the Queue tab fires its OnShow, which rebuilds it.
  Panel.queueView.frame:SetShown(tab == "queue")
  updateFooter()
end

function Panel.SetResults(results, picks, ctx)
  Panel.results = results
  Panel.picks = picks
  Panel.ctx = ctx
  Panel.Render()
end

-- Re-picks from the current results after a dismiss or an override, without
-- re-reading recipes or prices.
function Panel.Reselect()
  if not Panel.results or not Panel.ctx then
    return
  end
  Panel.picks = ns.Picks.Select(Panel.results, Panel.ctx)
  Panel.Render()
end


---------------------------------------------------------------------------
-- Open and close: every caller goes through these. Nothing else shows or
-- hides the overlay frame.
---------------------------------------------------------------------------

local function craftingPage()
  return ProfessionsFrame and ProfessionsFrame.CraftingPage
end

-- Covers the page from just below its rank bar down. Measured on open,
-- when the page has a layout.
local function placeOverlay(panel, page)
  local inset = FALLBACK_TOP_INSET
  local rankBar = page.RankBar
  local pageTop = page:GetTop()
  local barBottom = rankBar and rankBar.GetBottom and rankBar:GetBottom()
  if pageTop and barBottom then
    local measured = pageTop - barBottom + RANK_BAR_GAP
    if measured > 0 and measured < MAX_TOP_INSET then
      inset = measured
    end
  end
  ns.Debug.Log("overlay top inset", inset, "rank bar", rankBar ~= nil)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -inset)
  panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
end

-- Shows the overlay over the crafting page. Returns false when the page is
-- not on screen. `remember` saves it as the player's choice.
function Panel.Open(remember)
  local page = craftingPage()
  if not Panel.frame or not page or not page:IsShown() then
    ns.Debug.Log("open refused: frame", Panel.frame ~= nil, "page", page ~= nil, "page shown", page and page:IsShown())
    return false
  end
  ns.SideTab.Claim()
  placeOverlay(Panel.frame, page)
  Panel.frame:Show()
  ns.Debug.Log("open: shown", Panel.frame:IsShown(), "visible", Panel.frame:IsVisible(),
    "size", Panel.frame:GetSize(), "parent is live page", Panel.frame:GetParent() == page)
  Panel.Render()
  if remember then
    MarginatorDB.overlayShown = true
  end
  ns.Tracker.Refresh()
  return true
end

function Panel.Close(remember)
  ns.Debug.Log("close, remember", remember, "from", ns.Debug.Caller())
  if Panel.frame then
    Panel.frame:Hide()
  end
  ns.SideTab.Release()
  if remember then
    MarginatorDB.overlayShown = false
  end
  ns.Tracker.Refresh()
end

-- IsVisible, not IsShown: a hidden crafting page hides the overlay while
-- leaving it shown.
function Panel.Toggle(remember)
  local frame = Panel.frame
  ns.Debug.Log("toggle: shown", frame and frame:IsShown(), "visible", frame and frame:IsVisible())
  if Panel.frame and Panel.frame:IsVisible() then
    Panel.Close(remember)
    return true
  end
  return Panel.Open(remember)
end

-- A Queue tab row: back to Blizzard's view with that recipe selected, when
-- its profession is the one open.
local function onQueueRowClick(item, part)
  if not ns.Recipes.IsProfessionOpen(item.professionID) then
    return
  end
  Panel.Close(true)
  if part then
    selectRecipe(part.recipeID, Style.ItemName(part.itemID))
  else
    selectRecipe(item.recipeID, item.name)
  end
end

function Panel.Init()
  local page = craftingPage()
  if Panel.frame or not page then
    return
  end

  -- Font size is read once. Changing it needs a /reload.
  Panel.fontSize = Style.FontSize()
  Panel.headerHeight = Panel.fontSize + 10
  Panel.rowHeight = Panel.fontSize + 8
  Panel.quantityWidth = Style.Scaled(BASE_QUANTITY_WIDTH, Panel.fontSize)
  Panel.spendWidth = Style.Scaled(BASE_SPEND_WIDTH, Panel.fontSize)
  Panel.totalWidth = Style.Scaled(BASE_TOTAL_WIDTH, Panel.fontSize)
  Panel.removeWidth = Style.Scaled(BASE_REMOVE_WIDTH, Panel.fontSize)

  local withSaleRate = ns.SaleRate.IsAvailable()
  Panel.columns = {}
  for _, column in ipairs(ALL_COLUMNS) do
    if withSaleRate or not column.needsSaleRate then
      Panel.columns[#Panel.columns + 1] = {
        key = column.key,
        label = column.label,
        tip = column.tip,
        format = column.format,
        width = Style.Scaled(column.width, Panel.fontSize),
      }
    end
  end

  -- Our own frame on the page. Blizzard's frames are only ever hooked.
  local panel = CreateFrame("Frame", "MarginatorPanel", page, "BackdropTemplate")
  Panel.frame = panel
  ns.Debug.Log("overlay built on page", tostring(page), "level", page:GetFrameLevel())
  placeOverlay(panel, page)
  -- Set before any child is made, so the children start above it too.
  panel:SetFrameLevel(math.max(page:GetFrameLevel() + FRAME_LEVEL_ABOVE_PAGE, MIN_FRAME_LEVEL))
  -- Clicks stop here instead of reaching the page underneath.
  panel:EnableMouse(true)
  Style.ApplyBackdrop(panel)
  -- Opaque, so the page's text does not show through.
  panel:SetBackdropColor(0, 0, 0, 1)
  panel:Hide()

  local tabs = buildTabs(panel)

  Panel.recipeView = createView(panel, tabs, initRecipeRow, "No recipes")
  buildRecipeHeader(Panel.recipeView.header)

  Panel.footer = buildFooter(panel)
  Panel.pickView = createView(panel, tabs, initPickRow, "Nothing worth crafting right now", Panel.footer)
  buildPickHeader(Panel.pickView.header)

  Panel.queueView = ns.QueueView.Create(panel, { compact = false, onRowClick = onQueueRowClick })
  Panel.queueView.frame:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  Panel.queueView.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
  Panel.queueView.frame:Hide()
  ns.Batch.Register(Panel.queueView)

  page:HookScript("OnShow", function()
    ns.Debug.Log("page OnShow, overlayShown(saved)", MarginatorDB.overlayShown)
    -- Synchronous, so the strip slot is ours before other addons look.
    if MarginatorDB.overlayShown then
      Panel.Open(false)
    end
    updateFooter()
    ns.RequestRefresh()
  end)
  page:HookScript("OnHide", function()
    ns.Debug.Log("page OnHide")
    ns.SideTab.Release()
    ns.Tracker.Refresh()
  end)
  Panel.Render()
  if page:IsShown() and MarginatorDB.overlayShown then
    Panel.Open(false)
  end
end
