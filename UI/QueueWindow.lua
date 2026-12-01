local _, ns = ...

-- The build queue window: a frozen batch of recipes for this character,
-- each tracked through buying, banking and crafting until it is ready to
-- list. Its own frame, so it works with the profession window closed.
local QueueWindow = {}
ns.QueueWindow = QueueWindow

local Style = ns.Style
local COLORS = Style.COLORS

-- Sizes are tuned for a 10px font and scale with the font size.
local BASE_WIDTH = 460
local BASE_HEIGHT = 330
local BASE_BUTTON_WIDTH = 80
local BASE_REMOVE_WIDTH = 18
local BASE_STATE_WIDTH = 80
local BASE_STEP_WIDTH = 16
local BASE_COUNT_WIDTH = 50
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

-- Where an item stands. Returns kind, text, craftCount, detail.
-- `craftCount` is only set for kind "craft"; `detail` is what a "blocked"
-- item needs nearby.
local function stateOf(item)
  if ns.Queue.IsReady(item) then
    return "ready", Style.InlineIcon(Style.DONE_ICON, fontSize) .. "ready"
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

-- Starts crafting an item, as many as the bags cover. Returns true if it
-- did. Must run from a click: the game only crafts on a hardware event.
local function craft(item)
  local kind, _, craftCount = stateOf(item)
  if kind ~= "craft" then
    return false
  end
  C_TradeSkillUI.CraftRecipe(item.recipeID, craftCount)
  return true
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function showTooltip(row)
  local item = row.item
  if not item then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(item.name)
  Style.NoteLine("Made " .. item.made .. " of " .. item.quantity, COLORS.WHITE)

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

-- Refreshes one row from its item, in place.
local function updateRow(row)
  local item = row.item
  if not item then
    return
  end
  local isReady = ns.Queue.IsReady(item)
  local label = item.name
  if item.icon then
    label = Style.InlineIcon(item.icon, fontSize + 2) .. label
  end
  row.Name:SetText(label)
  Style.SetColor(row.Name, isReady and COLORS.GREY or COLORS.WHITE)
  row.Count:SetText(item.made .. "/" .. item.quantity)

  local canStep = not isReady and not item.hasCooldown
  row.Plus:SetShown(canStep)
  row.Minus:SetShown(canStep)

  local kind, text = stateOf(item)
  row.State.Text:SetText(text)
  Style.SetColor(row.State.Text, STATE_COLORS[kind] or COLORS.GREY)
  row.State.kind = kind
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

  -- Right to left: Remove, State, Plus, Count, Minus. Name fills the rest.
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
      craft(row.item)
    end
  end)
  row.State:SetScript("OnEnter", function() showTooltip(row) end)
  row.State:SetScript("OnLeave", function() GameTooltip:Hide() end)
  offset = offset + row.State:GetWidth()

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
    if ns.Recipes.IsProfessionOpen(item.professionID) and C_TradeSkillUI.OpenRecipe then
      pcall(C_TradeSkillUI.OpenRecipe, item.recipeID)
    end
  end)
end

local function initDividerRow(row, divider)
  row.item = nil
  row:EnableMouse(false)
  row.Divider:Show()
  row.Name:SetText(divider.label)
  Style.SetColor(row.Name, COLORS.GOLD)
  row.Count:SetText("")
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
  row.item = element
  row:EnableMouse(true)
  row.Divider:Hide()
  row.Remove:Show()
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
  frame.Summary:SetText(
    totals.readyItems .. " of " .. totals.totalItems .. " ready, "
      .. totals.made .. " of " .. totals.target .. " crafts. Spend " .. GetMoneyString(totals.spend)
      .. ", profit " .. GetMoneyString(totals.profit)
  )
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

-- Crafts the first active item the bags cover. One click, one recipe: the
-- game will not queue several crafts by itself. With nothing to craft, says
-- what the nearest candidate is waiting for.
local function craftNext()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  local waiting = {}
  for _, item in ipairs((ns.Queue.Sections(queue))) do
    local kind, _, _, detail = stateOf(item)
    if kind == "craft" then
      if craft(item) then
        Style.Chat("crafting " .. item.name .. ".")
        return
      end
    elseif not waiting[kind] then
      waiting[kind] = { item = item, detail = detail }
    end
  end

  if waiting.blocked then
    Style.Chat(waiting.blocked.item.name .. " can be crafted but needs " .. waiting.blocked.detail .. " nearby.")
  elseif waiting.cooldown then
    Style.Chat(waiting.cooldown.item.name .. " is on cooldown.")
  elseif waiting.closed then
    local item = waiting.closed.item
    if item.professionName then
      Style.Chat(item.name .. " can be crafted. Open " .. item.professionName .. " first.")
    else
      Style.Chat(item.name .. " can be crafted. Open its profession first.")
    end
  else
    Style.Chat("nothing can be crafted yet.")
  end
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

-- Refills the list. Runs when the set or order of rows changes.
function QueueWindow.Rebuild()
  if not frame then
    return
  end
  local elements = {}
  local queue = ns.GetQueue()
  if queue then
    local active, ready = ns.Queue.Sections(queue)
    for _, item in ipairs(active) do
      elements[#elements + 1] = item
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

  -- Bottom up: buttons, bank, vendor, auction.
  local buttonRow = createLine(fontSize + 12)
  frame.CraftButton = createButton(buttonRow, "Craft next", "LEFT", craftNext)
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
  frame.ScrollBox:SetPoint("TOPLEFT", frame.Summary, "BOTTOMLEFT", -2, -2)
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
