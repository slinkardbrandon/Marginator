local _, ns = ...

-- The docked panel beside the profession window. Two tabs:
--   "Craft today": a short list of what to make and how many.
--   "All recipes": every learned recipe with the full numbers.
local Panel = {}
ns.Panel = Panel

-- Widths below are tuned for a 10px font and scale with the font size.
local BASE_FONT_SIZE = 10
local DEFAULT_FONT_SIZE = 14
local BASE_WIDTH_WITH_SALE_RATE = 440
local BASE_WIDTH_PLAIN = 400
local BASE_QUANTITY_WIDTH = 40
local BASE_SPEND_WIDTH = 85
local BASE_TOTAL_WIDTH = 85
local BASE_ACTION_WIDTH = 70
local BASE_CART_BUTTON_WIDTH = 80
local DEFAULT_SORT_KEY = "profit"
local DEFAULT_TAB = "picks"

local TABS = {
  { key = "picks", label = "Craft today" },
  { key = "all", label = "All recipes" },
}

local STATUS_COLORS = {
  profit = { 1, 1, 1 },
  thin = { 1, 0.6, 0.1 },
  loss = { 1, 0.25, 0.25 },
  unknown = { 0.5, 0.5, 0.5 },
}
local WHITE = { 1, 1, 1 }
local GOLD = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }
local GOOD = { 0.4, 1, 0.4 }
local BAD = { 1, 0.25, 0.25 }
local WARNING = { 1, 0.45, 0.2 }

-- Slow sellers keep their status colour, dimmed.
local SLOW_DIM = 0.6
-- A listing this many times the market value gets called out.
local OVERPRICED_RATIO = 1.5

local DONE_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"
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

local function signedMoney(value)
  if value == nil then
    return "?"
  end
  if value >= 0 then
    return GetMoneyString(math.floor(value))
  end
  return "-" .. GetMoneyString(math.floor(-value))
end

local function percent(rate)
  return string.format("%d%%", math.floor(rate * 100 + 0.5))
end

local function scaled(value)
  return math.floor(value * Panel.fontSize / BASE_FONT_SIZE + 0.5)
end

local function inlineIcon(texture, size)
  return "|T" .. texture .. ":" .. size .. "|t "
end

local function setColor(fontString, color, dim)
  dim = dim or 1
  fontString:SetTextColor(color[1] * dim, color[2] * dim, color[3] * dim)
end

local function createText(parent, template, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  local path, _, flags = text:GetFont()
  text:SetFont(path, Panel.fontSize, flags)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

local function itemName(itemID)
  return C_Item.GetItemNameByID(itemID) or ("item:" .. itemID)
end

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
    prefix = prefix .. inlineIcon(COOLDOWN_ICON, Panel.fontSize)
  end
  if hasCraftedReagent(result) then
    prefix = prefix .. inlineIcon(CHAIN_ICON, Panel.fontSize)
  end
  if recipe.icon then
    prefix = prefix .. inlineIcon(recipe.icon, Panel.fontSize + 2)
  end
  return prefix .. recipe.name
end

local function statLine(label, value, color)
  color = color or WHITE
  GameTooltip:AddDoubleLine(label, value, 0.8, 0.8, 0.8, color[1], color[2], color[3])
end

local function noteLine(text, color)
  GameTooltip:AddLine(text, color[1], color[2], color[3], true)
end

local function openRecipe(result)
  if result and C_TradeSkillUI.OpenRecipe then
    C_TradeSkillUI.OpenRecipe(result.recipe.id)
  end
end

local function styleRow(row)
  -- A faint white wash. The stock gold highlight tints the coin icons.
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    tip = "Gold made per craft: the sale price after the auction house cut, minus reagent cost.",
    format = function(result) return signedMoney(result.profit) end,
  },
  {
    key = "margin", label = "Margin", width = 45,
    tip = "Profit as a percentage of what the reagents cost.",
    format = function(result)
      if result.margin == nil then
        return "?"
      end
      return percent(result.margin)
    end,
  },
  {
    key = "saleRate", label = "Sells", width = 40, needsSaleRate = true,
    tip = "TSM's region sale rate: the share of posted auctions that actually sell.",
    format = function(result)
      if result.saleRate == nil then
        return "?"
      end
      return percent(result.saleRate)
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
    noteLine("Market", GOLD)
    if listed then
      statLine("Lowest listing now", GetMoneyString(listed))
    end
    if market.marketValue then
      statLine("Market value, your realm", GetMoneyString(market.marketValue))
      if result.cost then
        local atMarket = ns.Profit.Revenue(market.marketValue, recipe.yield, ns.Prices.AfterCut()) - result.cost
        statLine("Profit at market value", signedMoney(atMarket), atMarket < 0 and BAD or GOOD)
      end
      if listed and listed >= market.marketValue * OVERPRICED_RATIO then
        noteLine("Listed well above its market value", WARNING)
      end
    end
    if market.historical then
      statLine("Historical price", GetMoneyString(market.historical))
    end
    if market.soldPerDay then
      statLine("Sold per day", string.format("%.1f", market.soldPerDay))
    end
    if market.available then
      statLine("Listed at last scan", tostring(market.available))
    end
    if result.saleRate then
      statLine("Auctions that sell", percent(result.saleRate))
    end
    if market.myAvgSell then
      statLine("Your average sale", GetMoneyString(market.myAvgSell))
    end
    if market.mySaleRate then
      statLine("Your auctions that sell", percent(market.mySaleRate))
    end
  end

  if #market.history > 0 then
    GameTooltip:AddLine(" ")
    noteLine("Recent scans", GOLD)
    for _, entry in ipairs(market.history) do
      local value = entry.minSeen and GetMoneyString(entry.minSeen) or "?"
      if entry.available then
        value = value .. "  (" .. entry.available .. " listed)"
      end
      statLine(entry.date or "?", value)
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
    statLine("Revenue after cut", GetMoneyString(result.revenue))
  end
  for _, reagent in ipairs(result.reagents) do
    if reagent.source == "craft" then
      noteLine(
        "Craft " .. itemName(reagent.itemID) .. ": " .. GetMoneyString(math.ceil(reagent.unitCost)),
        GOOD
      )
    elseif reagent.unitCost == nil then
      noteLine("No price: " .. itemName(reagent.itemID), GREY)
    end
  end
  if result.revenue == nil then
    noteLine("No price for the crafted item", GREY)
  end
  if result.slow then
    noteLine("Slow seller: only " .. percent(result.saleRate) .. " of auctions sell", WARNING)
  end
  if result.recipe.onCooldown then
    noteLine("On cooldown", STATUS_COLORS.thin)
  elseif result.recipe.hasCooldown then
    noteLine("Has a cooldown", STATUS_COLORS.thin)
  end
  addMarketLines(result)
  GameTooltip:Show()
end

local function buildRecipeRow(row)
  styleRow(row)

  row.cells = {}
  local offset = 0
  for index = #Panel.columns, 1, -1 do
    local column = Panel.columns[index]
    local cell = createText(row, "GameFontHighlight", "RIGHT")
    cell:SetWidth(column.width)
    cell:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    row.cells[index] = cell
    offset = offset + column.width
  end

  row.Name = createText(row, "GameFontHighlight", "LEFT")
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row.Divider = row:CreateTexture(nil, "ARTWORK")
  row.Divider:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.5)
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
  setColor(row.Name, GOLD)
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
  setColor(row.Name, color, dim)
  for index, column in ipairs(Panel.columns) do
    local cell = row.cells[index]
    cell:SetText(column.format(result))
    if result.slow and column.key == "saleRate" then
      setColor(cell, WARNING)
    else
      setColor(cell, color, dim)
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
  local text = createText(button, "GameFontNormal", justify)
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
    setColor(button.Text, buttonKey == key and WHITE or GOLD)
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

local function chat(message)
  print("|cffffd100Marginator:|r " .. message)
end

-- The part of a pick still to craft (nil when done) and its progress,
-- counting output already in the bags, bank, mailbox or on the auction house.
local function pendingFor(pick)
  return ns.Shopping.Pending(pick, ns.Cart.OutputOwned(pick.result.recipe.outputItemID))
end

-- What these picks still need, against what the player already owns.
-- Crafts already made are left out, so finished recipes ask for nothing.
local function toBuyFor(picks)
  if not Panel.ctx then
    return {}
  end
  local pending = {}
  for _, pick in ipairs(picks) do
    local remaining = pendingFor(pick)
    if remaining then
      pending[#pending + 1] = remaining
    end
  end
  return ns.Shopping.ToBuy(ns.Shopping.Requirements(pending, Panel.ctx), ns.Cart.Owned, ns.Cart.InBags)
end

-- How many of the remaining crafts the bags cover right now.
local function craftableNow(pick)
  local pending = pendingFor(pick)
  if not pending then
    return 0
  end
  return ns.Shopping.CraftableNow(pending, ns.Cart.InBags)
end

-- Sends the missing auction reagents for `picks` to an Auctionator
-- shopping list and says what happened.
local function createCart(picks, label)
  if #picks == 0 then
    chat("nothing to shop for.")
    return
  end
  local created, skipped = ns.Cart.Create(toBuyFor(picks))
  if created == 0 and skipped == 0 then
    chat("you already have every auction reagent for " .. label .. ".")
    return
  end
  if created > 0 then
    chat(
      "shopping list \"" .. ns.Cart.LIST_NAME .. "\" now holds " .. created
        .. " reagents for " .. label .. ". It is on Auctionator's Shopping tab."
    )
  end
  if skipped > 0 then
    chat(skipped .. " reagents were left off because their names have not loaded yet. Try again in a moment.")
  end
end
-- Starts crafting a pick, as many as the bags cover. Returns true if it did.
-- Must run from a click: the game only crafts on a hardware event.
local function craftPick(pick)
  if not pick or pick.result.recipe.onCooldown then
    return false
  end
  if ns.Recipes.UnmetRequirement(pick.result.recipe.id) then
    return false
  end
  local craftable = craftableNow(pick)
  if craftable < 1 then
    return false
  end
  C_TradeSkillUI.CraftRecipe(pick.result.recipe.id, craftable)
  return true
end

-- Walks the list in order. Returns the first pick that can be crafted right
-- now, and the first pick that has its reagents but is missing something
-- nearby (with what it is missing). Either may be nil.
local function nextCraftablePick()
  local blockedPick, blockedBy
  for _, pick in ipairs(Panel.picks or {}) do
    local recipe = pick.result.recipe
    if not recipe.onCooldown and craftableNow(pick) >= 1 then
      local missing = ns.Recipes.UnmetRequirement(recipe.id)
      if not missing then
        return pick, blockedPick, blockedBy
      end
      if not blockedPick then
        blockedPick, blockedBy = pick, missing
      end
    end
  end
  return nil, blockedPick, blockedBy
end

-- The right-hand cell of a pick row: "Craft 20" when the bags cover it,
-- otherwise the step that is still missing.
local function updatePickAction(row)
  local pick = row.pick
  if not pick then
    return
  end
  local action = row.Action

  -- Make column: "x20" to start, "7/20" part way, a tick when finished.
  local _, progress = pendingFor(pick)
  if pick.quantity == nil then
    row.Quantity:SetText(progress.done and (inlineIcon(DONE_ICON, Panel.fontSize) .. "x1") or "?")
  elseif progress.done then
    row.Quantity:SetText(inlineIcon(DONE_ICON, Panel.fontSize) .. "x" .. progress.target)
  elseif progress.made > 0 then
    row.Quantity:SetText(progress.made .. "/" .. progress.target)
  else
    row.Quantity:SetText("x" .. progress.target)
  end
  setColor(row.Name, progress.done and GREY or WHITE)

  if progress.done then
    action.Text:SetText("done")
    setColor(action.Text, GOOD, 0.7)
    action:EnableMouse(false)
    return
  end

  local craftable = craftableNow(pick)
  if craftable >= 1 and not pick.result.recipe.onCooldown then
    -- Reagents are in hand. The only thing left is a Fermenter, Anvil or
    -- the like, if the recipe needs one nearby.
    if ns.Recipes.UnmetRequirement(pick.result.recipe.id) then
      action.Text:SetText("not here")
      setColor(action.Text, WARNING)
      action:EnableMouse(false)
    else
      action.Text:SetText("Craft " .. craftable)
      setColor(action.Text, GOOD)
      action:EnableMouse(true)
    end
    return
  end

  local state = ns.Shopping.State(toBuyFor({ pick }))
  local label = "make parts"
  if state == "shop" then
    label = "shop"
  elseif state == "bank" then
    label = "in bank"
  end
  action.Text:SetText(label)
  setColor(action.Text, GREY)
  action:EnableMouse(false)
end

local function addReagentLines(pick)
  local entries = toBuyFor({ pick })
  if #entries == 0 then
    return
  end
  local _, progress = pendingFor(pick)
  GameTooltip:AddLine(" ")
  noteLine("Reagents for the " .. progress.remaining .. " left to craft", GOLD)
  for _, entry in ipairs(entries) do
    -- "8 in bank, buy 3 (vendor)": only the parts that need doing.
    local parts = {}
    if entry.fromBank > 0 then
      parts[#parts + 1] = entry.fromBank .. " in bank"
    end
    if entry.toBuy > 0 then
      parts[#parts + 1] = "buy " .. entry.toBuy .. (entry.source == "vendor" and " (vendor)" or "")
    end
    local detail = #parts > 0 and table.concat(parts, ", ") or "in bags"
    statLine(entry.needed .. " " .. itemName(entry.itemID), detail, #parts == 0 and GREY or WHITE)
  end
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
    statLine("Makes", crafts .. " crafts x " .. yield .. " = " .. (crafts * yield))
  end
  local _, progress = pendingFor(pick)
  if progress.done then
    noteLine("Done: you already hold enough of these.", GOOD)
  elseif progress.made > 0 then
    statLine("Made so far", progress.made .. " of " .. progress.target)
  end
  statLine("Spend on reagents", GetMoneyString(pick.spend))
  statLine("Profit after selling", GetMoneyString(pick.total), GOOD)
  statLine("Profit per craft", GetMoneyString(pick.profit))
  statLine("Priced at", GetMoneyString(pick.sellPrice))
  if pick.soldPerDay then
    statLine("Sold per day", string.format("%.1f", pick.soldPerDay))
  end
  if pick.cappedByMarket then
    noteLine("The cheapest listing is higher. This uses your realm's market value.", GREY)
  end
  if pick.flooded then
    noteLine("Crowded: " .. pick.available .. " already listed, so the quantity is cut back.", WARNING)
  end
  local missing = ns.Recipes.UnmetRequirement(pick.result.recipe.id)
  if missing then
    noteLine("Needs " .. missing .. " nearby to craft.", WARNING)
  end
  if pick.result.recipe.hasCooldown then
    noteLine("Cooldown recipe: one craft.", GREY)
  elseif pick.quantity == nil then
    noteLine("No sales data for a quantity. TradeSkillMaster supplies it.", GREY)
  end
  addReagentLines(pick)
  GameTooltip:AddLine(" ")
  noteLine("Click: open the recipe. Right-click: shopping list for it.", GREY)
  GameTooltip:Show()
end

local function buildPickRow(row)
  styleRow(row)

  -- Rightmost: the craft action, a button of its own inside the row.
  row.Action = CreateFrame("Button", nil, row)
  row.Action:SetSize(Panel.actionWidth, Panel.rowHeight)
  row.Action:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.Action.Text = createText(row.Action, "GameFontHighlight", "RIGHT")
  row.Action.Text:SetAllPoints(row.Action)
  row.Action:SetScript("OnClick", function() craftPick(row.pick) end)
  row.Action:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Craft")
    GameTooltip:AddLine("Crafts as many as the reagents in your bags cover.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  row.Action:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local offset = Panel.actionWidth
  row.Total = createText(row, "GameFontHighlight", "RIGHT")
  row.Total:SetWidth(Panel.totalWidth)
  row.Total:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + Panel.totalWidth

  row.Spend = createText(row, "GameFontHighlight", "RIGHT")
  row.Spend:SetWidth(Panel.spendWidth)
  row.Spend:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + Panel.spendWidth

  row.Quantity = createText(row, "GameFontHighlight", "RIGHT")
  row.Quantity:SetWidth(Panel.quantityWidth)
  row.Quantity:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + Panel.quantityWidth

  row.Name = createText(row, "GameFontHighlight", "LEFT")
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnEnter", showPickTooltip)
  row:SetScript("OnClick", function(self, button)
    local pick = self.pick
    if not pick then
      return
    end
    if button == "RightButton" then
      createCart({ pick }, pick.result.recipe.name)
    else
      openRecipe(pick.result)
    end
  end)
end

local function initPickRow(row, pick)
  if not row.Total then
    buildPickRow(row)
  end
  row.pick = pick
  row.Name:SetText(recipeLabel(pick.result))
  row.Quantity:SetText(quantityText(pick))
  row.Spend:SetText(GetMoneyString(pick.spend))
  row.Total:SetText(GetMoneyString(pick.total))
  setColor(row.Quantity, GOLD)
  setColor(row.Spend, GREY)
  setColor(row.Total, GOOD)
  updatePickAction(row)
end

local function buildPickHeader(header)
  local offset = Panel.actionWidth
  local total = createText(header, "GameFontNormal", "RIGHT")
  total:SetWidth(Panel.totalWidth)
  total:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  total:SetText("Profit")
  offset = offset + Panel.totalWidth

  local spend = createText(header, "GameFontNormal", "RIGHT")
  spend:SetWidth(Panel.spendWidth)
  spend:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  spend:SetText("Spend")
  offset = offset + Panel.spendWidth

  local quantity = createText(header, "GameFontNormal", "RIGHT")
  quantity:SetWidth(Panel.quantityWidth)
  quantity:SetPoint("RIGHT", header, "RIGHT", -offset, 0)
  quantity:SetText("Make")

  local name = createText(header, "GameFontNormal", "LEFT")
  name:SetPoint("LEFT", header, "LEFT", 2, 0)
  name:SetText("Recipe")
end

---------------------------------------------------------------------------
-- Shared frame plumbing
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Data freshness footer ("Craft today" tab)
---------------------------------------------------------------------------

local FOOTER_LINES = 2
local VENDOR_LINES = 1
local BANK_LINES = 2
local FOOTER_REFRESH_SECONDS = 5

-- Two errand lists for the picks, each like "120 Crystal Vial, 40 Leaded
-- Vial" or nil when empty: what to buy from a vendor, and what to fetch
-- from the bank.
local function errandSummaries(picks)
  local vendor, bank = {}, {}
  for _, entry in ipairs(toBuyFor(picks)) do
    if entry.source == "vendor" and entry.toBuy > 0 then
      vendor[#vendor + 1] = entry.toBuy .. " " .. itemName(entry.itemID)
    end
    if entry.fromBank > 0 then
      bank[#bank + 1] = entry.fromBank .. " " .. itemName(entry.itemID)
    end
  end
  return #vendor > 0 and table.concat(vendor, ", ") or nil,
    #bank > 0 and table.concat(bank, ", ") or nil
end

-- Text and colour for the Auctionator line.
local function scanLine(now)
  local status = ns.Freshness.Status(now, ns.DataAge.ScanTime(), ns.Freshness.SCAN_LIMIT)
  if not status.known then
    return "No Auctionator scan on record. Scan at the auction house.", WARNING
  end
  if status.stale then
    return "Auctionator scan: " .. status.text .. ". Rescan at the auction house.", WARNING
  end
  return "Auctionator scan: " .. status.text, GREY
end

-- Text and colour for the TSM line, or nil when TSM is not loaded.
local function tsmLine(now)
  if not ns.SaleRate.IsAvailable() then
    return nil
  end
  local status = ns.Freshness.Status(now, ns.DataAge.TsmTime(), ns.Freshness.TSM_LIMIT)
  if not status.known then
    return "TSM prices: age unknown", GREY
  end
  if status.stale then
    return "TSM prices: " .. status.text .. ". Type /reload with the TSM app running.", WARNING
  end
  return "TSM prices: " .. status.text, GREY
end

local function updateFooter()
  local footer = Panel.footer
  if not footer then
    return
  end
  local now = time()
  local scanText, scanColor = scanLine(now)
  footer.Scan:SetText(scanText)
  setColor(footer.Scan, scanColor)

  local tsmText, tsmColor = tsmLine(now)
  footer.Tsm:SetText(tsmText or "")
  if tsmColor then
    setColor(footer.Tsm, tsmColor)
  end

  local picks = Panel.picks or {}
  local vendor, bank = errandSummaries(picks)
  if #picks == 0 then
    footer.Vendor:SetText("")
    footer.Bank:SetText("")
  else
    footer.Vendor:SetText("From a vendor: " .. (vendor or "nothing"))
    setColor(footer.Vendor, vendor and WHITE or GREY)
    footer.Bank:SetText("From your bank: " .. (bank or "nothing"))
    setColor(footer.Bank, bank and WHITE or GREY)
  end

  if #picks == 0 then
    footer.Totals:SetText("")
  else
    local spend, profit = ns.Shopping.Totals(picks)
    footer.Totals:SetText(
      "All " .. #picks .. ": spend " .. GetMoneyString(spend) .. ", profit " .. GetMoneyString(profit)
    )
  end
  footer.CartButton:SetEnabled(#picks > 0)
  -- Stays clickable when the only ready recipes are blocked, so the click
  -- can say what they are waiting for.
  local craftable, blockedPick = nextCraftablePick()
  footer.CraftButton:SetEnabled(craftable ~= nil or blockedPick ~= nil)
  footer.WithdrawButton:SetShown(ns.Bank.IsOpen() and bank ~= nil)
end

-- Owned counts change as the player buys, banks and crafts, so Main calls
-- this when the bags change or the bank opens or closes. Updates the errand
-- lines and each row's craft state without re-ranking anything.
function Panel.RefreshInventory()
  if not Panel.frame or not Panel.frame:IsVisible() then
    return
  end
  updateFooter()
  Panel.pickView.scrollBox:ForEachFrame(function(row)
    if row.pick and row.Action then
      updatePickAction(row)
    end
  end)
end

local function buildFooter(panel)
  local lineHeight = Panel.fontSize + 4
  local actionHeight = Panel.fontSize + 12
  local footer = CreateFrame("Frame", nil, panel)
  footer:SetHeight(actionHeight + lineHeight * (FOOTER_LINES + VENDOR_LINES + BANK_LINES) + 18)
  footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 8)
  footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)

  local rule = footer:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
  rule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)

  -- Action line: the whole list's spend and profit, and the cart button.
  local buttonWidth = scaled(BASE_CART_BUTTON_WIDTH)
  footer.CartButton = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
  footer.CartButton:SetSize(buttonWidth, actionHeight)
  footer.CartButton:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -5)
  footer.CartButton:SetText("Shop all")
  footer.CartButton:SetScript("OnClick", function()
    createCart(Panel.picks or {}, "the whole list")
  end)
  footer.CartButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Shop all")
    GameTooltip:AddLine(
      "Puts every reagent you are missing for this list on an Auctionator shopping list, "
        .. "with quantities. At the auction house it starts searching straight away.",
      1, 1, 1, true
    )
    GameTooltip:AddLine("Vendor reagents and what you already own are left off.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  footer.CartButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- One click, one recipe: the game will not queue several crafts by itself.
  footer.CraftButton = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
  footer.CraftButton:SetSize(buttonWidth, actionHeight)
  footer.CraftButton:SetPoint("RIGHT", footer.CartButton, "LEFT", -4, 0)
  footer.CraftButton:SetText("Craft next")
  footer.CraftButton:SetScript("OnClick", function()
    local pick, blockedPick, blockedBy = nextCraftablePick()
    if pick and craftPick(pick) then
      chat("crafting " .. pick.result.recipe.name .. ".")
    elseif blockedPick then
      chat(blockedPick.result.recipe.name .. " is ready but needs " .. blockedBy .. " nearby.")
    else
      chat("nothing on the list is ready to craft.")
    end
  end)
  footer.CraftButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Craft next")
    GameTooltip:AddLine(
      "Crafts the first recipe on the list that your bags cover. "
        .. "Click again when it finishes to move on to the next one.",
      1, 1, 1, true
    )
    GameTooltip:Show()
  end)
  footer.CraftButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Only shown at the bank, beside the bank line.
  footer.WithdrawButton = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
  footer.WithdrawButton:SetSize(buttonWidth, lineHeight + 6)
  footer.WithdrawButton:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -11 - actionHeight - lineHeight * VENDOR_LINES)
  footer.WithdrawButton:SetText("Withdraw")
  footer.WithdrawButton:SetScript("OnClick", function()
    local moved = ns.Bank.Withdraw(ns.Shopping.BankWithdrawals(toBuyFor(Panel.picks or {})))
    if moved == 0 then
      chat("nothing was withdrawn. Is the bank window open?")
    else
      chat("withdrew " .. moved .. " stacks from the bank.")
    end
  end)
  footer.WithdrawButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Withdraw")
    GameTooltip:AddLine(
      "Moves the reagents this list needs from your bank to your bags. "
        .. "It takes whole stacks, so you may get a few extra.",
      1, 1, 1, true
    )
    GameTooltip:Show()
  end)
  footer.WithdrawButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
  footer.WithdrawButton:Hide()

  footer.Totals = createText(footer, "GameFontHighlight", "LEFT")
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - actionHeight / 2)
  footer.Totals:SetPoint("RIGHT", footer.CraftButton, "LEFT", -6, 0)

  -- Vendor errand: what the whole list needs that the auction house won't supply.
  footer.Vendor = createText(footer, "GameFontHighlight", "LEFT")
  footer.Vendor:SetWordWrap(true)
  footer.Vendor:SetJustifyV("TOP")
  footer.Vendor:SetMaxLines(VENDOR_LINES)
  footer.Vendor:SetHeight(lineHeight * VENDOR_LINES)
  footer.Vendor:SetPoint("TOPLEFT", footer, "TOPLEFT", 2, -11 - actionHeight)
  footer.Vendor:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -(buttonWidth + 8), -11 - actionHeight)

  -- Bank errand: reagents you own that are not in your bags.
  footer.Bank = createText(footer, "GameFontHighlight", "LEFT")
  footer.Bank:SetWordWrap(true)
  footer.Bank:SetJustifyV("TOP")
  footer.Bank:SetMaxLines(BANK_LINES)
  footer.Bank:SetHeight(lineHeight * BANK_LINES)
  footer.Bank:SetPoint("TOPLEFT", footer.Vendor, "BOTTOMLEFT", 0, -2)
  footer.Bank:SetPoint("TOPRIGHT", footer.Vendor, "BOTTOMRIGHT", 0, -2)

  footer.Scan = createText(footer, "GameFontHighlight", "LEFT")
  footer.Scan:SetPoint("TOPLEFT", footer.Bank, "BOTTOMLEFT", 0, -4)
  footer.Scan:SetPoint("TOPRIGHT", footer.Bank, "BOTTOMRIGHT", 0, -4)

  footer.Tsm = createText(footer, "GameFontHighlight", "LEFT")
  footer.Tsm:SetPoint("TOPLEFT", footer.Scan, "BOTTOMLEFT", 0, -4)
  footer.Tsm:SetPoint("TOPRIGHT", footer.Scan, "BOTTOMRIGHT", 0, -4)

  -- Ages tick over while the window sits open, and a row's craft state
  -- changes when you walk up to a Fermenter or Anvil.
  C_Timer.NewTicker(FOOTER_REFRESH_SECONDS, function()
    Panel.RefreshInventory()
  end)
  return footer
end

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
  local tab = MarginatorDB.tab
  if tab == "picks" or tab == "all" then
    return tab
  end
  return DEFAULT_TAB
end

local function buildTabs(panel)
  local tabs = CreateFrame("Frame", nil, panel)
  tabs:SetHeight(Panel.headerHeight)
  tabs:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
  tabs:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)

  local underline = tabs:CreateTexture(nil, "ARTWORK")
  underline:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
  underline:SetHeight(1)
  underline:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", 0, 0)
  underline:SetPoint("BOTTOMRIGHT", tabs, "BOTTOMRIGHT", 0, 0)

  Panel.tabButtons = {}
  local offset = 0
  for _, tab in ipairs(TABS) do
    local button = CreateFrame("Button", nil, tabs)
    local text = createText(button, "GameFontNormal", "LEFT")
    text:SetPoint("LEFT", button, "LEFT", 2, 0)
    text:SetText(tab.label)
    button.Text = text
    button:SetSize(text:GetStringWidth() + 20, Panel.headerHeight)
    button:SetPoint("LEFT", tabs, "LEFT", offset, 0)
    button:SetScript("OnClick", function()
      MarginatorDB.tab = tab.key
      Panel.Render()
    end)
    Panel.tabButtons[tab.key] = button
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
    setColor(button.Text, key == tab and WHITE or GREY)
  end

  Panel.recipeView:SetItems(buildRecipeList(Panel.results or {}))
  Panel.pickView:SetItems(Panel.picks or {})
  updateRecipeHeader()

  Panel.recipeView:SetShown(tab == "all")
  Panel.pickView:SetShown(tab == "picks")
  Panel.footer:SetShown(tab == "picks")
  updateFooter()
end

function Panel.SetResults(results, picks, ctx)
  Panel.results = results
  Panel.picks = picks
  Panel.ctx = ctx
  Panel.Render()
end

function Panel.UpdateVisibility()
  if not Panel.frame then
    return
  end
  local page = ProfessionsFrame.CraftingPage
  local pageShown = page ~= nil and page:IsShown()
  Panel.frame:SetShown(pageShown and MarginatorDB.shown ~= false)
end

-- Re-anchors the panel. The offset clears the profession tabs that sit on the
-- right edge of the profession window.
function Panel.UpdateAnchor()
  if not Panel.frame then
    return
  end
  Panel.frame:ClearAllPoints()

  -- Dragged somewhere: stay there, at the height it had.
  local position = MarginatorDB.position
  if position then
    Panel.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
    Panel.frame:SetHeight(position.height or ProfessionsFrame:GetHeight())
    return
  end

  -- Docked: follow the profession window's right edge and height.
  local offset = MarginatorDB.offsetX or 0
  Panel.frame:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", offset, 0)
  Panel.frame:SetPoint("BOTTOMLEFT", ProfessionsFrame, "BOTTOMRIGHT", offset, 0)
end

-- Drag anywhere on the panel's background to move it. "/marginator dock"
-- snaps it back beside the profession window.
local function makeMovable(panel)
  panel:SetMovable(true)
  panel:SetClampedToScreen(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", function(self)
    -- Swap the two docking anchors for one, or the frame cannot move.
    local left, top, height = self:GetLeft(), self:GetTop(), self:GetHeight()
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    self:SetHeight(height)
    self:StartMoving()
  end)
  panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    MarginatorDB.position = { x = self:GetLeft(), y = self:GetTop(), height = self:GetHeight() }
    Panel.UpdateAnchor()
  end)
end

function Panel.Dock()
  MarginatorDB.position = nil
  Panel.UpdateAnchor()
end

function Panel.Init()
  if Panel.frame then
    return
  end

  -- Font size is read once. Changing it needs a /reload.
  Panel.fontSize = MarginatorDB.fontSize or DEFAULT_FONT_SIZE
  Panel.headerHeight = Panel.fontSize + 10
  Panel.rowHeight = Panel.fontSize + 8
  Panel.quantityWidth = scaled(BASE_QUANTITY_WIDTH)
  Panel.spendWidth = scaled(BASE_SPEND_WIDTH)
  Panel.totalWidth = scaled(BASE_TOTAL_WIDTH)
  Panel.actionWidth = scaled(BASE_ACTION_WIDTH)

  local withSaleRate = ns.SaleRate.IsAvailable()
  Panel.columns = {}
  for _, column in ipairs(ALL_COLUMNS) do
    if withSaleRate or not column.needsSaleRate then
      Panel.columns[#Panel.columns + 1] = {
        key = column.key,
        label = column.label,
        tip = column.tip,
        format = column.format,
        width = scaled(column.width),
      }
    end
  end

  local panel = CreateFrame("Frame", "MarginatorPanel", ProfessionsFrame, "BackdropTemplate")
  Panel.frame = panel
  panel:SetWidth(scaled(withSaleRate and BASE_WIDTH_WITH_SALE_RATE or BASE_WIDTH_PLAIN))
  panel:EnableMouse(true)
  panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  panel:SetBackdropColor(0, 0, 0, 0.85)
  makeMovable(panel)
  Panel.UpdateAnchor()

  local tabs = buildTabs(panel)

  Panel.recipeView = createView(panel, tabs, initRecipeRow, "No recipes")
  buildRecipeHeader(Panel.recipeView.header)

  Panel.footer = buildFooter(panel)
  Panel.pickView = createView(panel, tabs, initPickRow, "Nothing worth crafting right now", Panel.footer)
  buildPickHeader(Panel.pickView.header)

  local page = ProfessionsFrame.CraftingPage
  if page then
    page:HookScript("OnShow", function()
      Panel.UpdateVisibility()
      updateFooter()
      ns.RequestRefresh()
    end)
    page:HookScript("OnHide", Panel.UpdateVisibility)
  end
  Panel.Render()
  Panel.UpdateVisibility()
end
