local _, ns = ...

-- The overlay: laid over the profession window's crafting page, or its book
-- page, opened from a tab on the shared strip beside the window. On the book
-- page it ranks every profession from snapshots. Three tabs:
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
  learn = "Learn",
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

local EMPTY_PICKS = "Nothing worth crafting right now"

-- Defined with the Learn tab, below Render.
local renderLearn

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
-- The book page has no recipe list to select in.
local function openRecipe(result)
  if not result then
    return
  end
  if Panel.scope == "all" then
    Style.Chat("open " .. (result.recipe.professionName or "its profession") .. " to see " .. result.recipe.name .. ".")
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

-- Book page only: which profession makes the recipe.
local PROFESSION_COLUMN = {
  key = "profession", label = "Profession", width = 90, justify = "LEFT",
  tip = "The profession that makes it. Open that profession to craft it.",
  format = function(result) return result.recipe.professionName or "?" end,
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
      Style.StatLine("Sold per day, region", string.format("%.1f", market.soldPerDay))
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

-- The profit math behind one recipe's numbers, then its market lines.
local function addProfitLines(result)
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
end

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
  addProfitLines(result)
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

  local color = STATUS_COLORS[result.status] or STATUS_COLORS.profit
  local dim = result.slow and SLOW_DIM or 1
  row.Name:SetText(recipeLabel(result))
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
local function buildRecipeList(results, columns)
  local key = activeKey(columns)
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
  if Panel.scope == "all" and pick.result.recipe.professionName then
    Style.StatLine("Profession", pick.result.recipe.professionName)
  end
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

-- Book page only: when each profession's snapshot was saved.
local function syncLines(now)
  local lines = {}
  if Panel.scope ~= "all" then
    return lines
  end
  for _, line in ipairs(Panel.status or {}) do
    if line.syncedAt then
      lines[#lines + 1] = line.name .. " synced " .. ns.Freshness.FormatAge(math.max(0, now - line.syncedAt))
    else
      lines[#lines + 1] = line.name .. ": open it once to include it"
    end
  end
  return lines
end

-- How many recipes in the current results the player hid with x. Hidden
-- recipes from another profession's list do not count here.
local function dismissedCount()
  local count = 0
  for _, result in ipairs(Panel.results or {}) do
    if ns.pickEdits.dismissed[result.recipe.id] then
      count = count + 1
    end
  end
  return count
end

-- Shows "Unhide N" left of Start batch when anything is hidden, and lets
-- the totals use that space otherwise.
local function updateUnhide(footer)
  local count = dismissedCount()
  footer.Totals:ClearAllPoints()
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - footer.actionHeight / 2)
  if count > 0 then
    footer.Unhide.Text:SetText("Unhide " .. count)
    footer.Unhide:SetWidth(footer.Unhide.Text:GetStringWidth() + 8)
    footer.Unhide:Show()
    footer.Totals:SetPoint("RIGHT", footer.Unhide, "LEFT", -6, 0)
  else
    footer.Unhide:Hide()
    footer.Totals:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)
  end
end

local function updateFooter()
  local footer = Panel.footer
  if not footer then
    return
  end
  local now = time()
  local sync = syncLines(now)
  footer.Sync:SetText(table.concat(sync, "\n"))
  Style.SetColor(footer.Sync, COLORS.GREY)
  footer:SetHeight(footer.baseHeight + footer.lineHeight * #sync)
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
  updateUnhide(footer)
end

local function buildFooter(panel)
  local lineHeight = Panel.fontSize + 4
  local actionHeight = Panel.fontSize + 12
  local footer = CreateFrame("Frame", nil, panel)
  footer.lineHeight = lineHeight
  footer.actionHeight = actionHeight
  footer.baseHeight = actionHeight + lineHeight * FOOTER_LINES + 12
  footer:SetHeight(footer.baseHeight)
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

  -- Brings back every recipe hidden with x. updateFooter sizes and shows it.
  footer.Unhide = Style.TextButton(footer, "", 1, Panel.fontSize, function()
    -- Only this list's recipes, to match the count; another profession's
    -- hidden recipes stay hidden. Cleared in place: Panel.ctx holds this
    -- same table.
    for _, result in ipairs(Panel.results or {}) do
      ns.pickEdits.dismissed[result.recipe.id] = nil
    end
    Panel.Reselect()
  end)
  footer.Unhide:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)
  footer.Unhide:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Unhide")
    GameTooltip:AddLine("Puts back every recipe you hid with x.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  footer.Unhide:HookScript("OnLeave", function() GameTooltip:Hide() end)
  footer.Unhide:Hide()

  footer.Totals = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - actionHeight / 2)
  footer.Totals:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)

  footer.Scan = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Scan:SetPoint("TOPLEFT", footer, "TOPLEFT", 2, -11 - actionHeight)
  footer.Scan:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -11 - actionHeight)

  footer.Tsm = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Tsm:SetPoint("TOPLEFT", footer.Scan, "BOTTOMLEFT", 0, -4)
  footer.Tsm:SetPoint("TOPRIGHT", footer.Scan, "BOTTOMRIGHT", 0, -4)

  -- One line per profession on the book page, empty elsewhere.
  footer.Sync = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Sync:SetPoint("TOPLEFT", footer.Tsm, "BOTTOMLEFT", 0, -4)
  footer.Sync:SetPoint("TOPRIGHT", footer.Tsm, "BOTTOMRIGHT", 0, -4)
  footer.Sync:SetJustifyV("TOP")
  footer.Sync:SetSpacing(4)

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

  function view:SetEmptyText(text)
    self.emptyLabel:SetText(text)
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

  -- Which page the overlay ranks, so the book page and a single profession
  -- can be told apart at a glance. On the book page it also stands in for
  -- the skill bars the overlay covers; hover for names.
  local scope = CreateFrame("Frame", nil, tabs)
  scope:SetPoint("TOPRIGHT", tabs, "TOPRIGHT", -2, 0)
  scope:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", offset + 8, 0)
  Panel.scopeLabel = Style.CreateText(scope, "GameFontNormal", "RIGHT", Panel.fontSize)
  Panel.scopeLabel:SetAllPoints(scope)
  scope:EnableMouse(true)
  scope:SetScript("OnEnter", function(self)
    if Panel.scope ~= "all" or not Panel.levels or #Panel.levels == 0 then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText("All professions")
    for _, level in ipairs(Panel.levels) do
      local value = tostring(level.rank or "?")
      if level.modifier and level.modifier > 0 then
        value = value .. " (+" .. level.modifier .. ")"
      end
      local label = (level.icon and Style.InlineIcon(level.icon, Panel.fontSize) or "") .. level.name
      Style.StatLine(label, value .. " / " .. tostring(level.maxRank or "?"))
    end
    GameTooltip:Show()
  end)
  scope:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return tabs
end

-- One profession's icon and rank, with the cap only when it isn't reached:
-- "300", "56/75".
local function levelText(level)
  local text = (level.icon and Style.InlineIcon(level.icon, Panel.fontSize + 2) or (level.name .. " "))
    .. tostring(level.rank or "?")
  if level.rank and level.maxRank and level.rank < level.maxRank then
    text = text .. "/" .. level.maxRank
  end
  return text
end

-- "[icon] Alchemy" on a crafting page; on the book page every profession's
-- icon and skill, "[icon] 300  [icon] 56/75". Read once per refresh.
local function scopeText(scope)
  if scope == "all" then
    Panel.levels = ns.Snapshot.ProfessionLevels()
    if #Panel.levels == 0 then
      return "All professions"
    end
    local parts = {}
    for index, level in ipairs(Panel.levels) do
      parts[index] = levelText(level)
    end
    return table.concat(parts, "  ")
  end
  local names = ns.Snapshot.KnownProfessions()
  local icons = ns.Snapshot.ProfessionIcons()
  local id = ns.Recipes.OpenProfession()
  local name = id and names[id]
  if not name then
    return ""
  end
  return (icons[id] and Style.InlineIcon(icons[id], Panel.fontSize + 2) or "") .. name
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

  local recipeView = Panel.scope == "all" and Panel.recipeViewAll or Panel.recipeView
  local otherRecipeView = recipeView == Panel.recipeView and Panel.recipeViewAll or Panel.recipeView
  recipeView:SetItems(buildRecipeList(Panel.results or {}, recipeView.columns))
  Panel.pickView:SetItems(Panel.picks or {})
  Panel.pickView:SetEmptyText(Panel.emptyText or EMPTY_PICKS)
  updateRecipeHeader(recipeView)

  otherRecipeView:SetShown(false)
  recipeView:SetShown(tab == "all")
  renderLearn(tab)
  Panel.pickView:SetShown(tab == "picks")
  Panel.footer:SetShown(tab == "picks")
  -- Showing the Queue tab fires its OnShow, which rebuilds it.
  Panel.queueView.frame:SetShown(tab == "queue")
  updateFooter()
end

-- Why the book page's Craft today is empty, or nil for the usual text.
local function bookEmptyText(reason)
  if not reason then
    return nil
  end
  if reason.total == 0 then
    return "No snapshots yet: open each profession once"
  end
  if reason.unpricedProducts > 0 then
    return reason.unpricedProducts .. " of " .. reason.total .. " products have no price: run an Auctionator scan"
  end
  if #reason.neverOpened > 0 then
    return EMPTY_PICKS .. ". Open " .. table.concat(reason.neverOpened, ", ") .. " once to include them"
  end
  return nil
end

-- view = { scope = "profession"|"all", status = Snapshot.Status list (book
-- page), emptyReason = Snapshot.EmptyReason (book page) }.
function Panel.SetResults(results, picks, ctx, view)
  view = view or {}
  Panel.results = results
  Panel.picks = picks
  Panel.ctx = ctx
  Panel.scope = view.scope
  if Panel.scopeLabel then
    Panel.scopeLabel:SetText(scopeText(view.scope))
  end
  Panel.status = view.status
  Panel.emptyText = view.scope == "all" and bookEmptyText(view.emptyReason) or nil
  Panel.Render()
  if ns.RecipePanel then
    ns.RecipePanel.Refresh()
  end
end

-- The current result for one recipe, in either scope, or nil.
function Panel.ResultFor(recipeID)
  for _, result in ipairs(Panel.results or {}) do
    if result.recipe.id == recipeID then
      return result
    end
  end
  return nil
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
-- "Learn" tab: recipes not yet learned, by crafts to pay off the recipe.
-- Main builds the rows (Core/Learn.lua); this only draws them.
---------------------------------------------------------------------------

local TREND_BAR_WIDTH = 3
local TREND_GAP = 1
local HIDDEN_GROUPS = {
  { key = "missingPrice", label = "Missing a price" },
  { key = "notProfitable", label = "Not profitable today" },
  { key = "outclassed", label = "Shares a cooldown with a better recipe you know" },
  { key = "slow", label = "Slow sellers" },
}
-- A new sort key starts in its natural direction: least first for costs
-- and pay off, most first for money made.
local LEARN_ASCENDING_FIRST = { payoff = true, recipeCost = true, reagentCost = true, skill = true, name = true }

local function money(value)
  if value == nil then
    return "?"
  end
  return GetMoneyString(value)
end

-- Learn columns, left to right. `sortKey` is a Learn.Sort key; columns
-- without one do not sort.
local LEARN_COLUMNS = {
  {
    key = "skill", sortKey = "skill", label = "Skill", width = 30,
    tip = "Skill needed to learn it. Red when above your current skill.",
    format = function(row) return row.skill and tostring(row.skill) or "?" end,
  },
  {
    key = "recipeCost", sortKey = "recipeCost", label = "Recipe", width = 50,
    tip = "What the recipe item itself costs: the cheaper of its lowest auction and its vendor price. "
      .. "Without either, how it is found.",
    format = function(row)
      local cost = row.recipeCost
      if cost.gold then
        return Style.ShortMoney(cost.gold)
      end
      return cost.kind or "?"
    end,
  },
  {
    key = "sale", sortKey = "sale", label = "Sells for", width = 50,
    tip = "What one crafted item sells for, priced like All recipes.",
    format = function(row) return Style.ShortMoney(row.result.sale and row.result.sale.price) end,
  },
  {
    key = "reagentCost", sortKey = "reagentCost", label = "Reagents", width = 50,
    tip = "What the reagents for one craft cost.",
    format = function(row) return Style.ShortMoney(row.result.cost) end,
  },
  {
    key = "profit", sortKey = "profit", label = "Profit", width = 50,
    tip = "Gold made per craft after the auction house cut.",
    format = function(row) return Style.ShortMoney(row.result.profit) end,
  },
  {
    key = "payoff", sortKey = "payoff", label = "Pay off", width = 40,
    tip = "How many crafts it takes for the profit to cover the recipe's gold cost. "
      .. "On a shared cooldown, only the profit over the best recipe you know on it counts.",
    format = function(row) return row.payoff and tostring(row.payoff) or "" end,
  },
  {
    key = "saleRate", sortKey = "saleRate", label = "Sells", width = 38,
    tip = "TSM's region sale rate: the share of posted auctions that sell. ? without TSM.",
    format = function(row) return row.result.saleRate and Style.Percent(row.result.saleRate) or "?" end,
  },
  {
    key = "trend", label = "Trend", trend = true,
    width = ns.Trend.DAYS * (TREND_BAR_WIDTH + TREND_GAP) + 4,
    tip = "The crafted item's daily low over its last 14 scan days, from Auctionator. Gaps are days with no scan.",
  },
}

-- Professions' icons, read once per SetLearn.
local professionIcons = {}

-- An icon, not a name, so the recipe name keeps its room. Hover the row for
-- the name.
local LEARN_PROFESSION_COLUMN = {
  key = "profession", label = "", width = 22, justify = "CENTER", fixed = true,
  tip = "The profession the recipe belongs to. Hover a row for its name.",
  format = function(row)
    local icon = professionIcons[row.recipe.professionID]
    if icon then
      return Style.InlineIcon(icon, Panel.fontSize + 2)
    end
    return (row.recipe.professionName or "?"):sub(1, 2)
  end,
}

-- Bars per crafted item, read once per SetLearn.
local trendCache = {}

local function trendBars(itemID)
  local cached = trendCache[itemID]
  if cached == nil then
    cached = ns.Trend.Bars(ns.Market.History(itemID), ns.Trend.DAYS) or false
    trendCache[itemID] = cached
  end
  return cached or nil
end

local function showTrendTooltip(cell)
  local itemID = cell.itemID
  if not itemID then
    return
  end
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:SetText(Style.ItemName(itemID))
  local history = ns.Market.History(itemID)
  local newest = history[1] and history[1].rawDay
  if not newest then
    Style.NoteLine("No Auctionator scans of it yet.", COLORS.GREY)
  end
  for _, entry in ipairs(history) do
    if entry.rawDay and entry.rawDay > newest - ns.Trend.DAYS then
      Style.StatLine(entry.date or "?", money(entry.minSeen))
    end
  end
  local market = ns.Market.Get(itemID)
  if market.marketValue or market.historical then
    GameTooltip:AddLine(" ")
    if market.marketValue then
      Style.StatLine("TSM market value", GetMoneyString(market.marketValue))
    end
    if market.historical then
      Style.StatLine("TSM historical price", GetMoneyString(market.historical))
    end
  end
  GameTooltip:Show()
end

local function buildTrendCell(row, width)
  local cell = CreateFrame("Frame", nil, row)
  cell:SetSize(width, Panel.rowHeight)
  cell.bars = {}
  for index = 1, ns.Trend.DAYS do
    local bar = cell:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.8)
    bar:SetWidth(TREND_BAR_WIDTH)
    bar:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 4 + (index - 1) * (TREND_BAR_WIDTH + TREND_GAP), 3)
    cell.bars[index] = bar
  end
  cell:SetScript("OnEnter", function(self)
    row:LockHighlight()
    showTrendTooltip(self)
  end)
  cell:SetScript("OnLeave", function()
    row:UnlockHighlight()
    GameTooltip:Hide()
  end)
  return cell
end

local function setTrend(cell, itemID)
  cell.itemID = itemID
  local bars = itemID and trendBars(itemID)
  local height = Panel.rowHeight - 6
  for index, bar in ipairs(cell.bars) do
    local value = bars and bars[index]
    if value then
      bar:SetHeight(math.max(1, value * height))
      bar:Show()
    else
      bar:Hide()
    end
  end
end

-- "Recipe: Flask of the Titans", as a coloured link once the item loads.
local function recipeItemText(itemID)
  if C_Item.GetItemInfo then
    local _, link = C_Item.GetItemInfo(itemID)
    if link then
      return link
    end
  end
  return C_Item.GetItemNameByID(itemID) or ("Recipe item " .. itemID)
end

local VIA_TEXT = { auction = "lowest auction listing", vendor = "vendor price" }

-- A cooldown length: "10min" under an hour, else whole hours, "47h".
local function cooldownText(seconds)
  if seconds < 3600 then
    return math.max(1, math.floor(seconds / 60 + 0.5)) .. "min"
  end
  return math.floor(seconds / 3600 + 0.5) .. "h"
end

local function addCooldownLines(row)
  if not row.cooldown then
    return
  end
  Style.StatLine("Cooldown", cooldownText(row.cooldown.seconds))
  if row.rival then
    if row.group == "outclassed" then
      Style.NoteLine(row.rival.recipe.name .. " makes more on the same cooldown", COLORS.GREY)
    elseif row.marginal then
      Style.NoteLine("Earns " .. Style.ShortMoney(row.marginal) .. " more than " .. row.rival.recipe.name
        .. ", which shares its cooldown", COLORS.WHITE)
    end
  end
  if row.payoffDays then
    Style.NoteLine("Pays off in about " .. row.payoffDays .. " days at one craft per cooldown", COLORS.GOOD)
  end
end

local function showLearnTooltip(frame)
  local row = frame.learnRow
  if not row then
    return
  end
  local result, cost = row.result, row.recipeCost
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  GameTooltip:SetText(row.recipe.name)
  if Panel.learnScope == "all" and row.recipe.professionName then
    Style.StatLine("Profession", row.recipe.professionName)
  end
  if cost.item then
    Style.StatLine("Recipe item", recipeItemText(cost.item))
  end
  if cost.gold then
    Style.StatLine("Recipe cost", GetMoneyString(cost.gold) .. " (" .. VIA_TEXT[cost.via] .. ")")
  elseif cost.kind then
    Style.StatLine("Found as", cost.kind)
    Style.NoteLine("Not seen on the auction house.", COLORS.GREY)
  else
    Style.NoteLine("No recipe item known for it.", COLORS.GREY)
  end
  if row.payoff then
    Style.StatLine("Pays off after", row.payoff .. " crafts", COLORS.GOOD)
  end
  addCooldownLines(row)
  if row.tooHigh then
    Style.NoteLine("Needs skill " .. row.skill .. "; you have " .. row.recipe.professionRank .. ".", COLORS.BAD)
  end
  GameTooltip:AddLine(" ")
  addProfitLines(result)
  GameTooltip:Show()
end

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
      cell = buildTrendCell(row, column.width)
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

  row:SetScript("OnEnter", showLearnTooltip)
  row:SetScript("OnClick", function(self)
    if self.toggle then
      onLearnToggle()
    end
  end)
end

local function clearCells(row, columns)
  for index, column in ipairs(columns) do
    if column.trend then
      setTrend(row.cells[index], nil)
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
    label = Style.InlineIcon(COOLDOWN_ICON, Panel.fontSize) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, color)
  for index, column in ipairs(columns) do
    local cell = row.cells[index]
    if column.trend then
      setTrend(cell, learnRow.recipe.outputItemID)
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

-- Ranked rows in the chosen sort, then "Hidden (N)" and, when open, each
-- non-empty hidden group under its own subheader.
local function buildLearnList(learn)
  local items = {}
  if not learn then
    return items
  end
  local key, ascending = learnSort()
  for _, row in ipairs(ns.Learn.Sort(learn.ranked, key, ascending)) do
    items[#items + 1] = { learnRow = row }
  end
  local hiddenCount = 0
  for _, group in ipairs(HIDDEN_GROUPS) do
    hiddenCount = hiddenCount + #learn.hidden[group.key]
  end
  if hiddenCount == 0 then
    return items
  end
  local open = MarginatorDB.learnHiddenOpen == true
  items[#items + 1] = { toggle = true, label = (open and "- " or "+ ") .. "Hidden (" .. hiddenCount .. ")" }
  if open then
    for _, group in ipairs(HIDDEN_GROUPS) do
      local rows = learn.hidden[group.key]
      if #rows > 0 then
        items[#items + 1] = { divider = true, label = group.label .. " (" .. #rows .. ")" }
        for _, row in ipairs(rows) do
          items[#items + 1] = { learnRow = row }
        end
      end
    end
  end
  return items
end

-- Which Learn view fits: book page or not, and whether any row needs more
-- skill than the character has. With none, the Skill column says nothing.
local function learnViewKey()
  local key = Panel.learnScope == "all" and "all" or "profession"
  if Panel.learnShowSkill then
    key = key .. "+skill"
  end
  return key
end

renderLearn = function(tab)
  local view = Panel.learnViews[learnViewKey()]
  for _, other in pairs(Panel.learnViews) do
    if other ~= view then
      other:SetShown(false)
    end
  end
  local items = buildLearnList(Panel.learn)
  view:SetEmptyText(Panel.learnEmptyText or "")
  view:SetItems(items)
  local key = learnSort()
  for buttonKey, button in pairs(view.headerButtons) do
    Style.SetColor(button.Text, buttonKey == key and COLORS.WHITE or COLORS.GOLD)
  end
  view:SetShown(tab == "learn")
end

-- view = { scope, hasSnapshot }. Stores the rows; re-renders if Learn is up.
function Panel.SetLearn(learn, view)
  view = view or {}
  Panel.learn = learn
  Panel.learnScope = view.scope
  trendCache = {}
  Panel.learnShowSkill = false
  local count = #learn.ranked
  for _, row in ipairs(learn.ranked) do
    Panel.learnShowSkill = Panel.learnShowSkill or row.tooHigh
  end
  for _, group in ipairs(HIDDEN_GROUPS) do
    local rows = learn.hidden[group.key] or {}
    count = count + #rows
    for _, row in ipairs(rows) do
      Panel.learnShowSkill = Panel.learnShowSkill or row.tooHigh
    end
  end
  professionIcons = view.scope == "all" and ns.Snapshot.ProfessionIcons() or {}
  local empty = count == 0
  if not view.hasSnapshot then
    Panel.learnEmptyText = view.scope == "all" and "Open each profession once" or "Open this profession once"
  elseif empty then
    Panel.learnEmptyText = "You know every recipe here"
  else
    Panel.learnEmptyText = nil
  end
  if Panel.frame and activeTab() == "learn" then
    Panel.Render()
  end
end

-- Built in Init: one view per page, as for All recipes, each with and
-- without the Skill column.
local function createLearnViews(panel, tabs)
  local function scaled(column)
    local copy = {}
    for key, value in pairs(column) do
      copy[key] = value
    end
    if not column.trend and not column.fixed then
      copy.width = Style.Scaled(column.width, Panel.fontSize)
    end
    return copy
  end
  local function columnsFor(book, withSkill)
    local list = book and { scaled(LEARN_PROFESSION_COLUMN) } or {}
    for _, column in ipairs(LEARN_COLUMNS) do
      if withSkill or column.key ~= "skill" then
        list[#list + 1] = scaled(column)
      end
    end
    return list
  end
  local function learnView(viewColumns)
    local view = createView(panel, tabs, function(row, item) initLearnRow(row, item, viewColumns) end, "")
    view.columns = viewColumns
    view.headerButtons = buildLearnHeader(view.header, viewColumns)
    view:SetShown(false)
    return view
  end
  Panel.learnViews = {
    profession = learnView(columnsFor(false, false)),
    ["profession+skill"] = learnView(columnsFor(false, true)),
    all = learnView(columnsFor(true, false)),
    ["all+skill"] = learnView(columnsFor(true, true)),
  }
end

---------------------------------------------------------------------------
-- Open and close: every caller goes through these. Nothing else shows or
-- hides the overlay frame.
---------------------------------------------------------------------------

local function craftingPage()
  return ProfessionsFrame and ProfessionsFrame.CraftingPage
end

-- Forever's profession overview. TSM reads it unguarded; guarded anyway.
local function bookPage()
  return ProfessionsFrame and ProfessionsFrame.BookPage
end

local function visible(page)
  return page ~= nil and page:IsVisible()
end

-- What the overlay would rank right now: Overlay.Scope of the live pages.
function Panel.Scope()
  return ns.Overlay.Scope(visible(craftingPage()), visible(bookPage()))
end

-- The page the overlay covers, and its scope, or nil with neither shown.
local function visiblePage()
  local scope = Panel.Scope()
  if scope == "profession" then
    return craftingPage(), scope
  elseif scope == "all" then
    return bookPage(), scope
  end
  return nil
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

-- Strata from lowest to highest. A frame in a higher strata draws above any
-- frame level in a lower one.
local STRATA_RANK = {
  BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

local function higherStrata(a, b)
  return (STRATA_RANK[b] or 0) > (STRATA_RANK[a] or 0) and b or a
end

-- Highest frame level and strata among a frame's descendants, read in
-- pcall: a Blizzard frame is only ever read.
local MAX_SCAN_DEPTH = 6
local function highestLevel(frame, depth)
  local highest, strata = frame:GetFrameLevel(), frame:GetFrameStrata()
  if depth >= MAX_SCAN_DEPTH then
    return highest, strata
  end
  local ok, children = pcall(function() return { frame:GetChildren() } end)
  for _, child in ipairs(ok and children or {}) do
    if child.GetFrameLevel and child.IsShown and child:IsShown() then
      local level, childStrata = highestLevel(child, depth + 1)
      highest = math.max(highest, level)
      strata = higherStrata(strata, childStrata)
    end
  end
  return highest, strata
end

-- Moves our own frame and everything in it up by `delta` levels.
local function raiseTree(frame, delta)
  frame:SetFrameLevel(frame:GetFrameLevel() + delta)
  for _, child in ipairs({ frame:GetChildren() }) do
    raiseTree(child, delta)
  end
end

-- Some of a page's children, such as the book page's skill bars, sit far
-- above the page itself, some in a higher strata (HIGH for the book page's
-- bars). The overlay goes into the highest strata found, never below the
-- window's own, and above the highest level.
local function raiseAbove(panel, page)
  local ok, highest, strata = pcall(highestLevel, page, 0)
  if not ok then
    return
  end
  strata = higherStrata(ProfessionsFrame:GetFrameStrata(), strata)
  if panel:GetFrameStrata() ~= strata then
    ns.Debug.Log("overlay strata", panel:GetFrameStrata(), "to", strata)
    panel:SetFrameStrata(strata)
  end
  local needed = highest + FRAME_LEVEL_ABOVE_PAGE
  local current = panel:GetFrameLevel()
  ns.Debug.Log("overlay level", current, "page highest", highest)
  if needed > current then
    raiseTree(panel, needed - current)
  end
end

-- Shows the overlay over the visible page, crafting or book. Returns false
-- when neither is on screen. `remember` saves it as the player's choice.
function Panel.Open(remember)
  local page, scope = visiblePage()
  if not Panel.frame or not page then
    ns.Debug.Log("open refused: frame", Panel.frame ~= nil, "scope", scope)
    return false
  end
  ns.SideTab.Claim()
  placeOverlay(Panel.frame, page)
  Panel.frame:Show()
  raiseAbove(Panel.frame, page)
  -- The page may still be laying out its children.
  C_Timer.After(0.2, function()
    if Panel.frame:IsVisible() then
      raiseAbove(Panel.frame, page)
    end
  end)
  ns.Debug.Log("open: scope", scope, "shown", Panel.frame:IsShown(), "visible", Panel.frame:IsVisible(),
    "size", Panel.frame:GetSize())
  Panel.Render()
  -- Results ranked for the other page are replaced shortly.
  if scope ~= Panel.scope then
    ns.RequestRefresh()
  end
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

-- IsVisible, not IsShown: a hidden profession window hides the overlay
-- while leaving it shown.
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
  if Panel.Scope() ~= "profession" or not ns.Recipes.IsProfessionOpen(item.professionID) then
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
  local function scaled(column)
    return {
      key = column.key,
      label = column.label,
      tip = column.tip,
      format = column.format,
      justify = column.justify,
      width = Style.Scaled(column.width, Panel.fontSize),
    }
  end
  local columns, allColumns = {}, { scaled(PROFESSION_COLUMN) }
  for _, column in ipairs(ALL_COLUMNS) do
    if withSaleRate or not column.needsSaleRate then
      columns[#columns + 1] = scaled(column)
      allColumns[#allColumns + 1] = scaled(column)
    end
  end

  -- Our own frame, on the window so it can follow either page. Blizzard's
  -- frames are only ever hooked.
  local book = bookPage()
  local panel = CreateFrame("Frame", "MarginatorPanel", ProfessionsFrame, "BackdropTemplate")
  Panel.frame = panel
  local pageLevel = math.max(page:GetFrameLevel(), book and book:GetFrameLevel() or 0)
  ns.Debug.Log("overlay built, page level", pageLevel, "book page", book ~= nil)
  placeOverlay(panel, page)
  -- Set before any child is made, so the children start above it too.
  panel:SetFrameLevel(math.max(pageLevel + FRAME_LEVEL_ABOVE_PAGE, MIN_FRAME_LEVEL))
  -- Clicks stop here instead of reaching the page underneath.
  panel:EnableMouse(true)
  Style.ApplyBackdrop(panel)
  -- Opaque, so the page's text does not show through.
  panel:SetBackdropColor(0, 0, 0, 1)
  panel:Hide()

  local tabs = buildTabs(panel)

  -- One All recipes view per page: the book page's has a Profession column.
  local function recipeView(viewColumns)
    local view = createView(panel, tabs, function(row, result) initRecipeRow(row, result, viewColumns) end,
      "No recipes")
    view.columns = viewColumns
    view.headerButtons = buildRecipeHeader(view.header, viewColumns)
    view:SetShown(false)
    return view
  end
  Panel.recipeView = recipeView(columns)
  Panel.recipeViewAll = recipeView(allColumns)

  createLearnViews(panel, tabs)

  Panel.footer = buildFooter(panel)
  Panel.pickView = createView(panel, tabs, initPickRow, "Nothing worth crafting right now", Panel.footer)
  buildPickHeader(Panel.pickView.header)

  Panel.queueView = ns.QueueView.Create(panel, { compact = false, onRowClick = onQueueRowClick })
  Panel.queueView.frame:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  Panel.queueView.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
  Panel.queueView.frame:Hide()
  ns.Batch.Register(Panel.queueView)

  -- The overlay follows whichever page is on screen.
  local function onPageShow()
    ns.Debug.Log("page OnShow, overlayShown(saved)", MarginatorDB.overlayShown)
    -- Synchronous, so the strip slot is ours before other addons look.
    if MarginatorDB.overlayShown then
      Panel.Open(false)
    end
    updateFooter()
    ns.RequestRefresh()
  end
  local function onPageHide()
    ns.Debug.Log("page OnHide")
    local other = visiblePage()
    if other and panel:IsShown() then
      placeOverlay(panel, other)
      ns.RequestRefresh()
      return
    end
    -- Not remembered: the next page to show reopens it from overlayShown.
    panel:Hide()
    ns.SideTab.Release()
    ns.Tracker.Refresh()
  end
  for _, each in ipairs({ page, book }) do
    each:HookScript("OnShow", onPageShow)
    each:HookScript("OnHide", onPageHide)
  end
  Panel.Render()
  if visiblePage() and MarginatorDB.overlayShown then
    Panel.Open(false)
  end
end
