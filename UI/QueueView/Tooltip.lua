local _, ns = ...

-- A queue row's tooltip, for an item or one of its parts.
local QueueView = ns.QueueView
local internal = QueueView.internal
local Style = ns.Style
local COLORS = Style.COLORS
local Batch = ns.Batch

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

internal.showTooltip = showTooltip
