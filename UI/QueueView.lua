local _, ns = ...

-- The build queue's rows and errand lines. One instance per host: the
-- overlay's Queue tab (full) and the tracker (compact). Each instance owns
-- its frame, list and part signature; Batch owns the queue's state.
local QueueView = {}
ns.QueueView = QueueView

local Style = ns.Style
local COLORS = Style.COLORS
local CraftTime = ns.CraftTime
local Batch = ns.Batch

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_BUTTON_WIDTH = 80
local BASE_REMOVE_WIDTH = 18
local BASE_STATE_WIDTH = 80
local BASE_STEP_WIDTH = 16
local BASE_COUNT_WIDTH = 50
local BASE_TIME_WIDTH = 40
local BASE_PART_INDENT = 12
local SHIFT_STEP = 5

local READY_DIVIDER = { divider = true, label = "Ready to list" }
local EMPTY_TEXT = "Press Start batch on Craft today."

local STATE_COLORS = {
  ready = COLORS.GOOD,
  craft = COLORS.GOOD,
  blocked = COLORS.WARNING,
}

local View = {}
View.__index = View

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------

local function showPartTooltip(row)
  local item, node = row.item, row.part
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(Batch.PartName(node))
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
  local check, sale = Batch.ListingCheck(item)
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
  if check.usualProfit ~= nil then
    Style.StatLine("Profit at usual price", Style.SignedMoney(check.usualProfit),
      check.usualProfit >= 0 and COLORS.GOOD or COLORS.BAD)
    if check.usualMargin ~= nil then
      Style.StatLine("Margin at usual price", Style.SignedPercent(check.usualMargin))
    end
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

  local entries, parts = Batch.EntriesFor(item)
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

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

-- An optional `color` overrides the colour for `kind`.
local function setState(row, kind, text, color)
  row.State.Text:SetText(text)
  Style.SetColor(row.State.Text, color or STATE_COLORS[kind] or COLORS.GREY)
  row.State.kind = kind
end

-- Refreshes one part row from its node, in place.
function View:UpdatePartRow(row)
  local item, node = row.item, row.part
  row.Name:SetPoint("LEFT", row, "LEFT", 2 + node.depth * Style.Scaled(BASE_PART_INDENT, self.fontSize), 0)
  row.Name:SetText(Batch.PartName(node))
  Style.SetColor(row.Name, COLORS.WHITE)
  row.Count:SetText(node.crafts)
  if row.Time then
    row.Time:SetText(CraftTime.Format(CraftTime.NodeTime(node, ns.Recipes.CastTime)))
  end
  if row.Plus then
    row.Plus:Hide()
    row.Minus:Hide()
  end
  local kind, text = Batch.PartStateOf(item, node)
  setState(row, kind, text)
end

-- Refreshes one row from its item or part, in place.
function View:UpdateRow(row)
  local item = row.item
  if not item then
    return
  end
  if row.part then
    self:UpdatePartRow(row)
    return
  end
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  local isReady = ns.Queue.IsReady(item)
  local label = item.name
  if item.icon then
    label = Style.InlineIcon(item.icon, self.fontSize + 2) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, isReady and COLORS.GREY or COLORS.WHITE)
  row.Count:SetText(item.made .. "/" .. item.quantity)
  if row.Time then
    if isReady then
      row.Time:SetText("")
    else
      row.Time:SetText(
        CraftTime.Format(CraftTime.ItemTime(item, self.currentByItem[item.recipeID], ns.Recipes.CastTime))
      )
    end
  end

  if row.Plus then
    local canStep = not isReady and not item.hasCooldown
    row.Plus:SetShown(canStep)
    row.Minus:SetShown(canStep)
  end

  local kind, text, _, _, color = Batch.StateOf(item)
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
  Batch.Changed()
end

local function removeItem(row)
  local item = row.item
  local queue = ns.GetQueue()
  if not item or not queue then
    return
  end
  ns.Queue.Remove(queue, item.recipeID)
  -- Removing the last item deletes the queue.
  ns.SetQueue(queue)
  Batch.Changed()
end

function View:BuildRow(row)
  local fontSize = self.fontSize
  local compact = self.compact
  Style.StyleRow(row)

  -- Right to left. Full: Remove, State, Time, Plus, Count, Minus.
  -- Compact: State, Count. Name fills the rest.
  local offset = 0
  if not compact then
    row.Remove = Style.TextButton(row, "x", Style.Scaled(BASE_REMOVE_WIDTH, fontSize), fontSize, function()
      removeItem(row)
    end)
    row.Remove:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Remove:GetWidth()
  end

  row.State = CreateFrame("Button", nil, row)
  row.State:SetSize(Style.Scaled(BASE_STATE_WIDTH, fontSize), fontSize + 8)
  row.State:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  row.State.Text = Style.CreateText(row.State, "GameFontHighlight", "RIGHT", fontSize)
  row.State.Text:SetAllPoints(row.State)
  row.State:SetScript("OnClick", function(state)
    if row.item and state.kind == "craft" then
      Batch.Craft(row.item, row.part)
    end
  end)
  row.State:SetScript("OnEnter", function() showTooltip(row) end)
  row.State:SetScript("OnLeave", function() GameTooltip:Hide() end)
  offset = offset + row.State:GetWidth()

  if not compact then
    row.Time = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
    row.Time:SetWidth(Style.Scaled(BASE_TIME_WIDTH, fontSize))
    row.Time:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Time:GetWidth()

    row.Plus = Style.TextButton(row, "+", Style.Scaled(BASE_STEP_WIDTH, fontSize), fontSize, function()
      changeQuantity(row, 1)
    end)
    row.Plus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Plus:GetWidth()
  end

  row.Count = Style.CreateText(row, "GameFontHighlight", "CENTER", fontSize)
  row.Count:SetWidth(Style.Scaled(BASE_COUNT_WIDTH, fontSize))
  row.Count:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
  offset = offset + row.Count:GetWidth()

  if not compact then
    row.Minus = Style.TextButton(row, "-", Style.Scaled(BASE_STEP_WIDTH, fontSize), fontSize, function()
      changeQuantity(row, -1)
    end)
    row.Minus:SetPoint("RIGHT", row, "RIGHT", -offset, 0)
    offset = offset + row.Minus:GetWidth()
  end

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 2, 0)
  row.Name:SetPoint("RIGHT", row, "RIGHT", -offset, 0)

  row.Divider = row:CreateTexture(nil, "ARTWORK")
  row.Divider:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.5)
  row.Divider:SetHeight(1)
  row.Divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
  row.Divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)

  local onRowClick = self.onRowClick
  row:SetScript("OnEnter", showTooltip)
  row:SetScript("OnClick", function(clicked)
    if clicked.item and onRowClick then
      onRowClick(clicked.item, clicked.part)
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
  row.State.Text:SetText("")
  row.State.kind = nil
  row.State:Hide()
  if row.Time then
    row.Time:SetText("")
  end
  if row.Remove then
    row.Remove:Hide()
    row.Plus:Hide()
    row.Minus:Hide()
  end
end

function View:InitRow(row, element)
  if not row.Name then
    self:BuildRow(row)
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
  if row.Remove then
    row.Remove:SetShown(row.part == nil)
  end
  row.State:Show()
  self:UpdateRow(row)
end

---------------------------------------------------------------------------
-- Errand lines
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

function View:ShowNoQueue()
  local frame = self.frame
  self:SetSummary({ "No batch." })
  frame.EmptyLabel:Show()
  frame.Auction:SetText("")
  frame.Vendor:SetText("")
  frame.Bank:SetText("")
  frame.ShopButton:Hide()
  frame.WithdrawButton:Hide()
  if frame.CraftButton then
    frame.CraftButton:SetEnabled(false)
    frame.ClearButton:SetEnabled(false)
  end
end

-- Live profit reprices the output at today's listing; planned is frozen at
-- batch start. Planned only shows when the two read differently.
local function profitText(queue, planned)
  local live = Style.SignedMoney(ns.Queue.LiveProfit(queue, ns.Market.Sale, ns.Prices.AfterCut()))
  local was = Style.SignedMoney(planned)
  if live == was then
    return "Profit " .. live
  end
  return "Profit " .. live .. " (was " .. was .. ")"
end

-- One line per entry, sized so the countdown and list below follow it.
function View:SetSummary(lines)
  local frame = self.frame
  frame.Summary:SetText(table.concat(lines, "\n"))
  frame.Summary:SetHeight(#lines * (self.fontSize + 2) + 4)
end

function View:ShowQueue(queue)
  local frame = self.frame
  local totals = ns.Queue.Totals(queue)
  local lines = {
    totals.readyItems .. " of " .. totals.totalItems .. " ready, "
      .. totals.made .. " of " .. totals.target .. " crafts",
  }
  if totals.readyItems < totals.totalItems then
    local total = CraftTime.TotalTime(queue, self.currentByItem, ns.Recipes.CastTime)
    lines[#lines + 1] = "~" .. CraftTime.Format(total) .. " of crafting"
  end
  lines[#lines + 1] = "Spend " .. GetMoneyString(totals.spend)
  lines[#lines + 1] = profitText(queue, totals.profit)
  self:SetSummary(lines)
  frame.EmptyLabel:Hide()

  local toBuy, vendor, bank = 0, {}, {}
  for _, entry in ipairs(Batch.QueueEntries(queue)) do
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
  if frame.CraftButton then
    frame.CraftButton:SetEnabled(true)
    frame.ClearButton:SetEnabled(true)
  end
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

function View:UpdateCountdown()
  self.frame.Countdown:SetText(Batch.CountdownText())
end

-- Refills the list. Runs when the set or order of rows changes, including
-- when the part rows change. Does nothing while hidden: OnShow catches up.
function View:Rebuild()
  local frame = self.frame
  if not frame:IsVisible() then
    return
  end
  local elements = {}
  local queue = ns.GetQueue()
  -- Stored before Refresh runs below, so its signature check matches.
  self.currentByItem, self.partSignature = Batch.ComputeParts(queue)
  if queue then
    local active, ready = ns.Queue.Sections(queue)
    for _, item in ipairs(active) do
      elements[#elements + 1] = item
      for _, node in ipairs(self.currentByItem[item.recipeID] or {}) do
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
  self:Refresh()
end

-- Updates the summary, the errand lines, the buttons and every visible row
-- in place. Never replaces the data provider, so it cannot drop a click or
-- a tooltip.
function View:Refresh()
  local frame = self.frame
  if not frame:IsVisible() then
    return
  end
  local queue = ns.GetQueue()
  local byItem, signature = Batch.ComputeParts(queue)
  if signature ~= self.partSignature then
    -- Parts were crafted or bought: the part rows change.
    self:Rebuild()
    return
  end
  self.currentByItem = byItem
  self:UpdateCountdown()
  if not queue then
    self:ShowNoQueue()
    return
  end
  self:ShowQueue(queue)
  frame.ScrollBox:ForEachFrame(function(row) self:UpdateRow(row) end)
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

-- A strip across the view, `height` tall, stacked on the one below it.
local function createLine(frame, height, below)
  local line = CreateFrame("Frame", nil, frame)
  line:SetHeight(height)
  if below then
    line:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", below, "TOPRIGHT", 0, 0)
  else
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
  end
  return line
end

local function createButton(line, label, side, fontSize, onClick)
  local button = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
  button:SetSize(Style.Scaled(BASE_BUTTON_WIDTH, fontSize), line:GetHeight())
  button:SetPoint(side, line, side, 0, 0)
  button:SetText(label)
  button:SetScript("OnClick", onClick)
  return button
end

-- One line of errand text, ending 6 pixels left of `button` when there is one.
local function createLineText(line, button, fontSize)
  local text = Style.CreateText(line, "GameFontHighlight", "LEFT", fontSize)
  text:SetPoint("LEFT", line, "LEFT", 2, 0)
  if button then
    text:SetPoint("RIGHT", button, "LEFT", -6, 0)
  else
    text:SetPoint("RIGHT", line, "RIGHT", 0, 0)
  end
  return text
end

function View:BuildContents()
  local frame = self.frame
  local fontSize = self.fontSize

  frame.Summary = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Summary:SetHeight(fontSize + 6)
  frame.Summary:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, 0)
  frame.Summary:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  -- Always reserved, so the list does not jump when a stack starts.
  frame.Countdown = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Countdown:SetHeight(fontSize + 6)
  frame.Countdown:SetPoint("TOPLEFT", frame.Summary, "BOTTOMLEFT", 0, 0)
  frame.Countdown:SetPoint("TOPRIGHT", frame.Summary, "BOTTOMRIGHT", 0, 0)
  Style.SetColor(frame.Countdown, COLORS.GOOD)

  -- Bottom up: buttons (full only), bank, vendor, auction.
  local below
  if not self.compact then
    below = createLine(frame, fontSize + 12)
    frame.CraftButton = createButton(below, "Craft next", "LEFT", fontSize, Batch.CraftNext)
    frame.ClearButton = createButton(below, "Clear", "RIGHT", fontSize, Batch.ConfirmClear)
  end

  local bankLine = createLine(frame, fontSize + 12, below)
  frame.WithdrawButton = createButton(bankLine, "Withdraw", "RIGHT", fontSize, Batch.Withdraw)
  frame.Bank = createLineText(bankLine, frame.WithdrawButton, fontSize)

  local vendorLine = createLine(frame, fontSize + 6, bankLine)
  frame.Vendor = createLineText(vendorLine, nil, fontSize)

  local auctionLine = createLine(frame, fontSize + 12, vendorLine)
  frame.ShopButton = createButton(auctionLine, "Shop", "RIGHT", fontSize, Batch.Shop)
  frame.Auction = createLineText(auctionLine, frame.ShopButton, fontSize)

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
  listView:SetElementExtent(QueueView.RowHeight(fontSize))
  listView:SetElementInitializer("Button", function(row, element) self:InitRow(row, element) end)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, listView)

  frame.EmptyLabel = Style.CreateText(frame, "GameFontDisable", "CENTER", fontSize)
  frame.EmptyLabel:SetPoint("CENTER", frame.ScrollBox, "CENTER", 0, 0)
  frame.EmptyLabel:SetText(EMPTY_TEXT)
end

function QueueView.RowHeight(fontSize)
  return fontSize + 8
end

-- Height of everything but the rows: summary, countdown and errand lines.
function QueueView.ChromeHeight(fontSize, compact)
  local height = (fontSize + 6) * 2 + 2 + (fontSize + 12) + (fontSize + 6) + (fontSize + 12) + 6
  if not compact then
    height = height + fontSize + 12
  end
  return height
end

-- opts = { compact = boolean, onRowClick = function(item, part) }. The
-- caller anchors `view.frame`.
function QueueView.Create(parent, opts)
  opts = opts or {}
  local view = setmetatable({
    compact = opts.compact == true,
    onRowClick = opts.onRowClick,
    fontSize = Batch.FontSize(),
    currentByItem = {},
    partSignature = "",
  }, View)
  view.frame = CreateFrame("Frame", nil, parent)
  view:BuildContents()
  -- Every hidden-to-shown change catches up here, the first show included.
  view.frame:SetScript("OnShow", function() view:Rebuild() end)
  return view
end
