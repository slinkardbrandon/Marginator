local _, ns = ...

-- The build queue window: a frozen batch of recipes for this character,
-- each tracked through buying, banking and crafting until it is ready to
-- list. Its own frame, so it works with the profession window closed.
local QueueWindow = {}
ns.QueueWindow = QueueWindow

local Style = ns.Style
local COLORS = Style.COLORS
local CraftTime = ns.CraftTime

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_WIDTH = 500
local BASE_HEIGHT = 346
local BASE_BUTTON_WIDTH = 80
local BASE_REMOVE_WIDTH = 18
local BASE_STATE_WIDTH = 80
local BASE_STEP_WIDTH = 16
local BASE_COUNT_WIDTH = 50
local BASE_TIME_WIDTH = 40
local BASE_PART_INDENT = 12
local INSET = 8
local SHIFT_STEP = 5
local REFRESH_SECONDS = 5
local FRAME_NAME = "MarginatorQueue"

local READY_DIVIDER = { divider = true, label = "Ready to list" }
local EMPTY_TEXT = "Press Start batch on Craft today."

local STATE_COLORS = {
  ready = COLORS.GOOD,
  craft = COLORS.GOOD,
  blocked = COLORS.WARNING,
}

local frame
local fontSize

-- Part nodes per queue item, recomputed by Rebuild and Refresh, and the
-- signature of the list the rows were built from.
local currentByItem = {}
local partSignature = ""

-- The stack started by the last Craft click or key press, and its ticker.
local countdown
local countdownName
local countdownTicker
local idleTicks = 0

local function nowMs()
  return GetTime() * 1000
end

---------------------------------------------------------------------------
-- Item state
---------------------------------------------------------------------------

-- One item's errands, judged alone: its ToBuy entries and its parts.
local function entriesFor(item)
  local requirements, parts = ns.Queue.ItemRequirements(item, ns.Cart.Owned)
  return ns.Shopping.ToBuy(requirements, ns.Cart.Owned, ns.Cart.InBags), parts
end

-- The whole queue's errands, with owned parts shared out in queue order.
local function queueEntries(queue)
  return ns.Shopping.ToBuy(ns.Queue.Requirements(queue, ns.Cart.Owned), ns.Cart.Owned, ns.Cart.InBags)
end

-- A ready item at today's sell price, against its frozen spend.
-- Returns the Queue.ListingCheck result and the Price.Sell sale.
local function listingCheck(item)
  local sale = ns.Price.Sell(ns.Prices.GetAuctionPrice(item.outputItemID), ns.Market.Usual(item.outputItemID))
  return ns.Queue.ListingCheck(item, sale, ns.Prices.AfterCut(), MarginatorDB.thinMargin), sale
end

-- "+12% (18%)": the margin now, with the planned margin in brackets.
local function marginText(check)
  if check.margin == nil then
    return "?"
  end
  local text = Style.SignedPercent(check.margin)
  if check.plannedMargin ~= nil then
    text = text .. " (" .. Style.SignedPercent(check.plannedMargin) .. ")"
  end
  return text
end

-- The state cell of a ready item: its margin, green, or orange with a
-- warning icon when it needs a double-check. Returns text, color.
local function readyState(item)
  local check = listingCheck(item)
  if #check.reasons > 0 then
    return Style.InlineIcon(Style.WARNING_ICON, fontSize) .. marginText(check), COLORS.WARNING
  end
  if check.margin == nil then
    return Style.InlineIcon(Style.DONE_ICON, fontSize) .. "?", COLORS.GREY
  end
  return Style.InlineIcon(Style.DONE_ICON, fontSize) .. marginText(check), COLORS.GOOD
end

-- Where an item stands. Returns kind, text, craftCount, detail, color.
-- `craftCount` is only set for kind "craft"; `detail` is what a "blocked"
-- item needs nearby; `color` is only set for kind "ready".
local function stateOf(item)
  if ns.Queue.IsReady(item) then
    local text, color = readyState(item)
    return "ready", text, nil, nil, color
  end

  local craftable = ns.Queue.CraftableNow(item, ns.Cart.InBags)
  if craftable < 1 then
    local entries = entriesFor(item)
    local state = ns.Shopping.State(entries)
    if state == "shop" then
      return "shop", "shop"
    end
    if state == "bank" then
      return "bank", "in bank"
    end
    return "parts", "make parts"
  end

  if not ns.Recipes.IsProfessionOpen(item.professionID) then
    return "closed", "open " .. (item.professionName or "profession")
  end
  -- These two need the profession window open, which it now is.
  if ns.Recipes.IsOnCooldown(item.recipeID) then
    return "cooldown", "cooldown"
  end
  local missing = ns.Recipes.UnmetRequirement(item.recipeID)
  if missing then
    return "blocked", "not here", nil, missing
  end
  return "craft", "Craft " .. craftable, craftable
end

-- Where one part of an item stands. Same shape as stateOf. Parts always
-- come from the parent's profession.
local function partStateOf(item, node)
  local craftable = ns.Queue.PartCraftableNow(node, ns.Cart.InBags)
  if craftable < 1 then
    return "waiting", "need reagents"
  end
  if not ns.Recipes.IsProfessionOpen(item.professionID) then
    return "closed", "open " .. (item.professionName or "profession")
  end
  if ns.Recipes.IsOnCooldown(node.recipeID) then
    return "cooldown", "cooldown"
  end
  local missing = ns.Recipes.UnmetRequirement(node.recipeID)
  if missing then
    return "blocked", "not here", nil, missing
  end
  return "craft", "Craft " .. craftable, craftable
end

-- The state of a part when `node` is set, else of the item.
local function kindOf(item, node)
  if node then
    return partStateOf(item, node)
  end
  return stateOf(item)
end

local function partName(node)
  return Style.ItemName(node.itemID)
end

---------------------------------------------------------------------------
-- Countdown
---------------------------------------------------------------------------

local function updateCountdown()
  if not frame then
    return
  end
  if countdown then
    frame.Countdown:SetText(
      "Crafting " .. countdownName .. ": " .. CraftTime.Format(CraftTime.Left(countdown, nowMs())) .. " left"
    )
  else
    frame.Countdown:SetText("")
  end
end

local function clearCountdown()
  countdown = nil
  if countdownTicker then
    countdownTicker:Cancel()
    countdownTicker = nil
  end
  updateCountdown()
end

-- Drops the countdown if a craft event was missed, or once the player has
-- not been casting for two ticks: a stack has no gap that long.
local function tickCountdown()
  if not countdown then
    clearCountdown()
    return
  end
  if CraftTime.IsStale(countdown, nowMs()) then
    clearCountdown()
    return
  end
  if ns.Recipes.IsCasting() then
    idleTicks = 0
  else
    idleTicks = idleTicks + 1
    if idleTicks >= 2 then
      clearCountdown()
      return
    end
  end
  updateCountdown()
end

-- Starts a stack of `n` crafts. Returns true if it did. Never starts one
-- while a stack is running, so spamming the key cannot restart it. Must run
-- from a click or key press: the game only crafts on a hardware event.
local function startCraft(recipeID, n, name)
  if countdown or ns.Recipes.IsCasting() then
    return false
  end
  C_TradeSkillUI.CraftRecipe(recipeID, n)
  countdown = CraftTime.Start(recipeID, n, ns.Recipes.CastTime(recipeID), nowMs())
  countdownName = name
  idleTicks = 0
  if countdownTicker then
    countdownTicker:Cancel()
    countdownTicker = nil
  end
  if countdown then
    countdownTicker = C_Timer.NewTicker(1, tickCountdown)
  end
  updateCountdown()
  return true
end

-- Crafts a part when `node` is set, else the item, as many as the bags
-- cover. Returns true and the name when it started.
local function craft(item, node)
  local kind, _, craftCount = kindOf(item, node)
  if kind ~= "craft" then
    return false
  end
  if node then
    local name = partName(node)
    return startCraft(node.recipeID, craftCount, name), name
  end
  return startCraft(item.recipeID, craftCount, item.name), item.name
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function showPartTooltip(row)
  local item, node = row.item, row.part
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(partName(node))
  Style.NoteLine("For " .. item.name, COLORS.WHITE)
  Style.NoteLine(node.crafts .. " crafts needed", COLORS.WHITE)
  for _, reagent in ipairs(node.reagents) do
    local needed = reagent.quantity * node.crafts
    local inBags = ns.Cart.InBags(reagent.itemID) or 0
    Style.StatLine(
      needed .. " " .. Style.ItemName(reagent.itemID),
      inBags .. " in bags",
      inBags < needed and COLORS.WHITE or COLORS.GREY
    )
  end
  GameTooltip:Show()
end

local NUDGE_TEXT = {
  loss = "At today's price this sells at a loss. Double-check before listing.",
  thin = "The margin is under your thin threshold. Double-check before listing.",
}

-- Tooltip lines for a ready item: what it cost, what it returns today, and
-- any reason to double-check before listing.
local function addListingLines(item)
  local check, sale = listingCheck(item)
  GameTooltip:AddLine(" ")
  Style.NoteLine("Listing", COLORS.GOLD)
  Style.StatLine("Spent", GetMoneyString(check.spent))
  Style.StatLine("Returns at today's price", check.returns and GetMoneyString(check.returns) or "?")
  local profitColor = COLORS.GREY
  if check.profit ~= nil then
    profitColor = check.profit >= 0 and COLORS.GOOD or COLORS.BAD
  end
  Style.StatLine("Profit", Style.SignedMoney(check.profit), profitColor)
  Style.StatLine("Margin now", check.margin and Style.SignedPercent(check.margin) or "?")
  if check.plannedMargin then
    Style.StatLine("Planned margin", Style.SignedPercent(check.plannedMargin))
  end
  if sale then
    Style.StatLine("Priced at", GetMoneyString(sale.price))
    Style.SaleNotes(sale)
  end
  for _, reason in ipairs(check.reasons) do
    if NUDGE_TEXT[reason] then
      Style.NoteLine(NUDGE_TEXT[reason], COLORS.WARNING)
    end
  end
  Style.NoteLine("Spent is the estimate from when the batch started.", COLORS.GREY)
end

local function showTooltip(row)
  local item = row.item
  if not item then
    return
  end
  if row.part then
    showPartTooltip(row)
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(item.name)
  Style.NoteLine("Made " .. item.made .. " of " .. item.quantity, COLORS.WHITE)
  if ns.Queue.IsReady(item) then
    addListingLines(item)
  end

  local entries, parts = entriesFor(item)
  local partIDs = {}
  for itemID in pairs(parts) do
    partIDs[#partIDs + 1] = itemID
  end
  table.sort(partIDs)
  for _, itemID in ipairs(partIDs) do
    Style.NoteLine("Craft first: " .. parts[itemID].crafts .. " x " .. Style.ItemName(itemID), COLORS.GOOD)
  end
  for _, entry in ipairs(entries) do
    local detail, isSettled = Style.EntryDetail(entry)
    Style.StatLine(
      entry.needed .. " " .. Style.ItemName(entry.itemID),
      detail,
      isSettled and COLORS.GREY or COLORS.WHITE
    )
  end
  GameTooltip:Show()
end

-- An optional `color` overrides the colour for `kind`.
local function setState(row, kind, text, color)
  row.State.Text:SetText(text)
  Style.SetColor(row.State.Text, color or STATE_COLORS[kind] or COLORS.GREY)
  row.State.kind = kind
end

-- Refreshes one part row from its node, in place.
local function updatePartRow(row)
  local item, node = row.item, row.part
  row.Name:SetPoint("LEFT", row, "LEFT", 2 + node.depth * Style.Scaled(BASE_PART_INDENT, fontSize), 0)
  row.Name:SetText(partName(node))
  Style.SetColor(row.Name, COLORS.WHITE)
  row.Count:SetText(node.crafts)
  row.Time:SetText(CraftTime.Format(CraftTime.NodeTime(node, ns.Recipes.CastTime)))
  row.Plus:Hide()
  row.Minus:Hide()
  local kind, text = partStateOf(item, node)
  setState(row, kind, text)
end

-- Refreshes one row from its item or part, in place.
local function updateRow(row)
  local item = row.item
  if not item then
    return
  end
  if row.part then
    updatePartRow(row)
    return
  end
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  local isReady = ns.Queue.IsReady(item)
  local label = item.name
  if item.icon then
    label = Style.InlineIcon(item.icon, fontSize + 2) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, isReady and COLORS.GREY or COLORS.WHITE)
  row.Count:SetText(item.made .. "/" .. item.quantity)
  if isReady then
    row.Time:SetText("")
  else
    row.Time:SetText(CraftTime.Format(CraftTime.ItemTime(item, currentByItem[item.recipeID], ns.Recipes.CastTime)))
  end

  local canStep = not isReady and not item.hasCooldown
  row.Plus:SetShown(canStep)
  row.Minus:SetShown(canStep)

  local kind, text, _, _, color = stateOf(item)
  setState(row, kind, text, color)
end

local function changeQuantity(row, direction)
  local item = row.item
  local queue = ns.GetQueue()
  if not item or not queue then
    return
  end
  local step = IsShiftKeyDown() and SHIFT_STEP or 1
  ns.Queue.SetQuantity(queue, item.recipeID, item.quantity + step * direction)
  QueueWindow.Rebuild()
end

-- A small text button inside a row: gold, white under the mouse.
local function textButton(row, label, width, onClick)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(width, fontSize + 8)
  button.Text = Style.CreateText(button, "GameFontHighlight", "CENTER", fontSize)
  button.Text:SetAllPoints(button)
  button.Text:SetText(label)
  Style.SetColor(button.Text, COLORS.GOLD)
  button:SetScript("OnEnter", function(self) Style.SetColor(self.Text, COLORS.WHITE) end)
  button:SetScript("OnLeave", function(self) Style.SetColor(self.Text, COLORS.GOLD) end)
  button:SetScript("OnClick", onClick)
  return button
end

local function buildRow(row)
  Style.StyleRow(row)

  -- Right to left: Remove, State, Time, Plus, Count, Minus. Name fills the rest.
  local offset = 0
  row.Remove = textButton(row, "x", Style.Scaled(BASE_REMOVE_WIDTH, fontSize), function()
    local item = row.item
    local queue = ns.GetQueue()
    if not item or not queue then
      return
    end
    ns.Queue.Remove(queue, item.recipeID)
    -- Removing the last item deletes the queue.
    ns.SetQueue(queue)
    QueueWindow.Rebuild()
  end)
  row.Remove:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Remove:GetWidth()

  row.State = CreateFrame("Button", nil, row)
  row.State:SetSize(Style.Scaled(BASE_STATE_WIDTH, fontSize), fontSize + 8)
  row.State:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  row.State.Text = Style.CreateText(row.State, "GameFontHighlight", "RIGHT", fontSize)
  row.State.Text:SetAllPoints(row.State)
  row.State:SetScript("OnClick", function(self)
    if row.item and self.kind == "craft" then
      craft(row.item, row.part)
    end
  end)
  row.State:SetScript("OnEnter", function() showTooltip(row) end)
  row.State:SetScript("OnLeave", function() GameTooltip:Hide() end)
  offset = offset + row.State:GetWidth()

  row.Time = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Time:SetWidth(Style.Scaled(BASE_TIME_WIDTH, fontSize))
  row.Time:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Time:GetWidth()

  row.Plus = textButton(row, "+", Style.Scaled(BASE_STEP_WIDTH, fontSize), function()
    changeQuantity(row, 1)
  end)
  row.Plus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Plus:GetWidth()

  row.Count = Style.CreateText(row, "GameFontHighlight", "CENTER", fontSize)
  row.Count:SetWidth(Style.Scaled(BASE_COUNT_WIDTH, fontSize))
  row.Count:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Count:GetWidth()

  row.Minus = textButton(row, "-", Style.Scaled(BASE_STEP_WIDTH, fontSize), function()
    changeQuantity(row, -1)
  end)
  row.Minus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Minus:GetWidth()

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row.Divider = row:CreateTexture(nil, "ARTWORK")
  row.Divider:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.5)
  row.Divider:SetHeight(1)
  row.Divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
  row.Divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)

  row:SetScript("OnEnter", showTooltip)
  row:SetScript("OnClick", function(self)
    local item = self.item
    if not item then
      return
    end
    local recipeID = self.part and self.part.recipeID or item.recipeID
    if ns.Recipes.IsProfessionOpen(item.professionID) and C_TradeSkillUI.OpenRecipe then
      pcall(C_TradeSkillUI.OpenRecipe, recipeID)
    end
  end)
end

local function initDividerRow(row, divider)
  row.item = nil
  row.part = nil
  row:EnableMouse(false)
  row.Divider:Show()
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetText(divider.label)
  Style.SetColor(row.Name, COLORS.GOLD)
  row.Count:SetText("")
  row.Time:SetText("")
  row.State.Text:SetText("")
  row.State.kind = nil
  row.Remove:Hide()
  row.State:Hide()
  row.Plus:Hide()
  row.Minus:Hide()
end

local function initRow(row, element)
  if not row.Name then
    buildRow(row)
  end
  if element.divider then
    initDividerRow(row, element)
    return
  end
  -- A part row keeps its parent as row.item.
  if element.part then
    row.item = element.item
    row.part = element.part
  else
    row.item = element
    row.part = nil
  end
  row:EnableMouse(true)
  row.Divider:Hide()
  row.Remove:SetShown(row.part == nil)
  row.State:Show()
  updateRow(row)
end

---------------------------------------------------------------------------
-- Errand lines and buttons
---------------------------------------------------------------------------

-- "From a vendor: 120 Crystal Vial, 40 Leaded Vial", or "... nothing" in grey.
local function setErrandLine(text, prefix, parts)
  if #parts == 0 then
    text:SetText(prefix .. "nothing")
    Style.SetColor(text, COLORS.GREY)
  else
    text:SetText(prefix .. table.concat(parts, ", "))
    Style.SetColor(text, COLORS.WHITE)
  end
end

local function showNoQueue()
  frame.Summary:SetText("No batch.")
  frame.EmptyLabel:Show()
  frame.Auction:SetText("")
  frame.Vendor:SetText("")
  frame.Bank:SetText("")
  frame.ShopButton:Hide()
  frame.WithdrawButton:Hide()
  frame.CraftButton:SetEnabled(false)
  frame.ClearButton:SetEnabled(false)
end

local function showQueue(queue)
  local totals = ns.Queue.Totals(queue)
  local summary = totals.readyItems .. " of " .. totals.totalItems .. " ready, "
    .. totals.made .. " of " .. totals.target .. " crafts. Spend " .. GetMoneyString(totals.spend)
    .. ", profit " .. GetMoneyString(totals.profit)
  if totals.readyItems < totals.totalItems then
    local total = CraftTime.TotalTime(queue, currentByItem, ns.Recipes.CastTime)
    summary = summary .. ", ~" .. CraftTime.Format(total) .. " of crafting"
  end
  frame.Summary:SetText(summary)
  frame.EmptyLabel:Hide()

  local toBuy, vendor, bank = 0, {}, {}
  for _, entry in ipairs(queueEntries(queue)) do
    if entry.toBuy > 0 then
      if entry.source == "vendor" then
        vendor[#vendor + 1] = entry.toBuy .. " " .. Style.ItemName(entry.itemID)
      else
        toBuy = toBuy + 1
      end
    end
    if entry.fromBank > 0 then
      bank[#bank + 1] = entry.fromBank .. " " .. Style.ItemName(entry.itemID)
    end
  end

  if toBuy > 0 then
    frame.Auction:SetText("Auction house: " .. toBuy .. " reagents to buy")
    Style.SetColor(frame.Auction, COLORS.WHITE)
  else
    frame.Auction:SetText("Auction house: nothing")
    Style.SetColor(frame.Auction, COLORS.GREY)
  end
  setErrandLine(frame.Vendor, "From a vendor: ", vendor)
  setErrandLine(frame.Bank, "From your bank: ", bank)

  frame.ShopButton:Show()
  frame.ShopButton:SetEnabled(toBuy > 0)
  frame.WithdrawButton:SetShown(ns.Bank.IsOpen() and #bank > 0)
  frame.CraftButton:SetEnabled(true)
  frame.ClearButton:SetEnabled(true)
end

local function shop()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  local created, skipped = ns.Cart.Create(queueEntries(queue))
  if created > 0 then
    Style.Chat(
      "shopping list \"" .. ns.Cart.LIST_NAME .. "\" now holds " .. created
        .. " reagents. It is on Auctionator's Shopping tab."
    )
  elseif skipped == 0 then
    -- The button is only enabled with something to buy, so the call failed.
    Style.Chat("could not create the shopping list in Auctionator.")
  end
  if skipped > 0 then
    Style.Chat(skipped .. " reagents were left off because their names have not loaded yet. Try again in a moment.")
  end
end

local function withdraw()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  local moved = ns.Bank.Withdraw(ns.Shopping.BankWithdrawals(queueEntries(queue)))
  if moved > 0 then
    Style.Chat("withdrew " .. moved .. " stacks from the bank.")
  else
    Style.Chat("nothing was withdrawn. Is the bank window open?")
  end
end

-- What a Craft next press with nothing to craft reports, by state kind:
-- the first part or item in queue order for each kind, parts before their
-- item. Parts in kind "waiting" have no message.
local function waitingReasons(queue, byItem)
  local waiting = {}
  local function note(kind, name, item, detail)
    if not waiting[kind] then
      waiting[kind] = { name = name, professionName = item.professionName, detail = detail }
    end
  end
  for _, item in ipairs((ns.Queue.Sections(queue))) do
    for _, node in ipairs(byItem[item.recipeID] or {}) do
      local kind, _, _, detail = partStateOf(item, node)
      note(kind, partName(node), item, detail)
    end
    local kind, _, _, detail = stateOf(item)
    note(kind, item.name, item, detail)
  end
  return waiting
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

-- Part nodes for the queue, and their signature. Empty with no queue.
local function computeParts(queue)
  if not queue then
    return {}, ""
  end
  local byItem = ns.Queue.PartsByItem(queue, ns.Cart.Owned)
  return byItem, ns.Queue.PartsSignature(queue, byItem)
end

-- Crafts the deepest craftable part of the first item with anything to
-- craft, else that item. One press, one stack: the game needs a click or key
-- press per craft call, so "craft all" is this on a key binding. Does
-- nothing while a stack is running. With nothing to craft, says what the
-- nearest candidate is waiting for.
function QueueWindow.CraftNext()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  if countdown or ns.Recipes.IsCasting() then
    return
  end
  -- Recomputed on every press: Refresh skips work while the window is
  -- hidden, so currentByItem can be stale.
  local byItem = ns.Queue.PartsByItem(queue, ns.Cart.Owned)
  local item, node = ns.Queue.NextCraft(queue, byItem, kindOf)
  if item then
    local started, name = craft(item, node)
    if started then
      Style.Chat("crafting " .. name .. ".")
    end
    return
  end

  local waiting = waitingReasons(queue, byItem)
  if waiting.blocked then
    Style.Chat(waiting.blocked.name .. " can be crafted but needs " .. waiting.blocked.detail .. " nearby.")
  elseif waiting.cooldown then
    Style.Chat(waiting.cooldown.name .. " is on cooldown.")
  elseif waiting.closed then
    local entry = waiting.closed
    if entry.professionName then
      Style.Chat(entry.name .. " can be crafted. Open " .. entry.professionName .. " first.")
    else
      Style.Chat(entry.name .. " can be crafted. Open its profession first.")
    end
  else
    Style.Chat("nothing can be crafted yet.")
  end
end

-- One step of the countdown: a craft landed.
function QueueWindow.OnCraftSucceeded(recipeID)
  if not countdown then
    return
  end
  countdown = CraftTime.Step(countdown, recipeID, nowMs())
  if countdown then
    updateCountdown()
  else
    clearCountdown()
  end
end

-- The stack was interrupted or failed. A different spell failing, or the
-- same one failing while a cast still runs, leaves the countdown alone.
function QueueWindow.OnCraftStopped(recipeID)
  if countdown and recipeID == countdown.recipeID and not ns.Recipes.IsCasting() then
    clearCountdown()
  end
end

-- Refills the list. Runs when the set or order of rows changes, including
-- when the part rows change.
function QueueWindow.Rebuild()
  if not frame then
    return
  end
  local elements = {}
  local queue = ns.GetQueue()
  -- Stored before Refresh runs below, so its signature check matches.
  currentByItem, partSignature = computeParts(queue)
  if queue then
    local active, ready = ns.Queue.Sections(queue)
    for _, item in ipairs(active) do
      elements[#elements + 1] = item
      for _, node in ipairs(currentByItem[item.recipeID] or {}) do
        elements[#elements + 1] = { part = node, item = item }
      end
    end
    if #ready > 0 then
      elements[#elements + 1] = READY_DIVIDER
      for _, item in ipairs(ready) do
        elements[#elements + 1] = item
      end
    end
  end
  -- The provider holds the item tables themselves, so rows read live values.
  frame.ScrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
  QueueWindow.Refresh()
end

-- Updates the summary, the errand lines, the buttons and every visible row
-- in place. Never replaces the data provider, so it cannot drop a click or
-- a tooltip.
function QueueWindow.Refresh()
  if not frame or not frame:IsShown() then
    return
  end
  local queue = ns.GetQueue()
  local byItem, signature = computeParts(queue)
  if signature ~= partSignature then
    -- Parts were crafted or bought: the part rows change.
    QueueWindow.Rebuild()
    return
  end
  currentByItem = byItem
  if not queue then
    showNoQueue()
    return
  end
  showQueue(queue)
  frame.ScrollBox:ForEachFrame(updateRow)
end

function QueueWindow.Show()
  if frame then
    frame:Show()
  end
end

function QueueWindow.Hide()
  if frame then
    frame:Hide()
  end
end

function QueueWindow.Toggle()
  if frame then
    frame:SetShown(not frame:IsShown())
  end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function anchor()
  frame:ClearAllPoints()
  local position = MarginatorDB.queuePosition
  if position then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- A strip across the window, `height` tall, stacked on the one below it.
local function createLine(height, below)
  local line = CreateFrame("Frame", nil, frame)
  line:SetHeight(height)
  if below then
    line:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", below, "TOPRIGHT", 0, 0)
  else
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", INSET, INSET)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET)
  end
  return line
end

local function createButton(line, label, side, onClick)
  local button = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
  button:SetSize(Style.Scaled(BASE_BUTTON_WIDTH, fontSize), line:GetHeight())
  button:SetPoint(side, line, side, 0, 0)
  button:SetText(label)
  button:SetScript("OnClick", onClick)
  return button
end

-- One line of errand text, ending 6 pixels left of `button` when there is one.
local function createLineText(line, button)
  local text = Style.CreateText(line, "GameFontHighlight", "LEFT", fontSize)
  text:SetPoint("LEFT", line, "LEFT", 2, 0)
  if button then
    text:SetPoint("RIGHT", button, "LEFT", -6, 0)
  else
    text:SetPoint("RIGHT", line, "RIGHT", 0, 0)
  end
  return text
end

local function definePopups()
  StaticPopupDialogs["MARGINATOR_CLEAR_QUEUE"] = {
    text = "Clear the build queue? Progress will be lost.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.SetQueue(nil)
      QueueWindow.Rebuild()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
  StaticPopupDialogs["MARGINATOR_REPLACE_QUEUE"] = {
    text = "Replace the batch in progress with a new one?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.Panel.StartBatch()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

local function buildContents()
  local titleHeight = fontSize + 10

  local title = Style.CreateText(frame, "GameFontNormal", "LEFT", fontSize)
  title:SetHeight(titleHeight)
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET + 2, -INSET)
  title:SetText("Build queue")
  Style.SetColor(title, COLORS.GOLD)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetSize(titleHeight, titleHeight)
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET + 4, -INSET + 4)
  close:SetScript("OnClick", function() frame:Hide() end)

  frame.Summary = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Summary:SetHeight(fontSize + 6)
  frame.Summary:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET + 2, -INSET - titleHeight)
  frame.Summary:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET, -INSET - titleHeight)

  -- Always reserved, so the list does not jump when a stack starts.
  frame.Countdown = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Countdown:SetHeight(fontSize + 6)
  frame.Countdown:SetPoint("TOPLEFT", frame.Summary, "BOTTOMLEFT", 0, 0)
  frame.Countdown:SetPoint("TOPRIGHT", frame.Summary, "BOTTOMRIGHT", 0, 0)
  Style.SetColor(frame.Countdown, COLORS.GOOD)

  -- Bottom up: buttons, bank, vendor, auction.
  local buttonRow = createLine(fontSize + 12)
  frame.CraftButton = createButton(buttonRow, "Craft next", "LEFT", function()
    QueueWindow.CraftNext()
  end)
  frame.ClearButton = createButton(buttonRow, "Clear", "RIGHT", function()
    StaticPopup_Show("MARGINATOR_CLEAR_QUEUE")
  end)

  local bankLine = createLine(fontSize + 12, buttonRow)
  frame.WithdrawButton = createButton(bankLine, "Withdraw", "RIGHT", withdraw)
  frame.Bank = createLineText(bankLine, frame.WithdrawButton)

  local vendorLine = createLine(fontSize + 6, bankLine)
  frame.Vendor = createLineText(vendorLine)

  local auctionLine = createLine(fontSize + 12, vendorLine)
  frame.ShopButton = createButton(auctionLine, "Shop", "RIGHT", shop)
  frame.Auction = createLineText(auctionLine, frame.ShopButton)

  local rule = auctionLine:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", auctionLine, "TOPLEFT", 0, 2)
  rule:SetPoint("TOPRIGHT", auctionLine, "TOPRIGHT", 0, 2)

  frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  frame.ScrollBox:SetPoint("TOPLEFT", frame.Countdown, "BOTTOMLEFT", -2, -2)
  frame.ScrollBox:SetPoint("BOTTOMRIGHT", auctionLine, "TOPRIGHT", -18, 6)

  frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, 0)
  frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(fontSize + 8)
  listView:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, listView)

  frame.EmptyLabel = Style.CreateText(frame, "GameFontDisable", "CENTER", fontSize)
  frame.EmptyLabel:SetPoint("CENTER", frame.ScrollBox, "CENTER", 0, 0)
  frame.EmptyLabel:SetText(EMPTY_TEXT)
end

function QueueWindow.Init()
  if frame then
    return
  end
  -- Read before anything can fire OnHide and overwrite it.
  local wasShown = MarginatorDB.queueShown

  -- Font size is read once. Changing it needs a /reload.
  fontSize = Style.FontSize()

  frame = CreateFrame("Frame", FRAME_NAME, UIParent, "BackdropTemplate")
  Style.ApplyBackdrop(frame)
  frame:SetSize(Style.Scaled(BASE_WIDTH, fontSize), Style.Scaled(BASE_HEIGHT, fontSize))
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    MarginatorDB.queuePosition = { x = self:GetLeft(), y = self:GetTop() }
    anchor()
  end)
  anchor()
  -- Escape closes it.
  tinsert(UISpecialFrames, FRAME_NAME)

  frame:Hide()
  definePopups()
  buildContents()

  -- Every way of closing, Escape included, goes through these two.
  frame:SetScript("OnShow", function()
    MarginatorDB.queueShown = true
    QueueWindow.Rebuild()
  end)
  frame:SetScript("OnHide", function()
    -- Hiding the whole UI with Alt+Z also hides this frame, and must not
    -- count as closing the window.
    if UIParent:IsShown() then
      MarginatorDB.queueShown = false
    end
  end)

  -- "not here" changes as the player walks up to a Fermenter or Anvil.
  C_Timer.NewTicker(REFRESH_SECONDS, function()
    QueueWindow.Refresh()
  end)

  if wasShown and ns.GetQueue() ~= nil then
    frame:Show()
  end
end
