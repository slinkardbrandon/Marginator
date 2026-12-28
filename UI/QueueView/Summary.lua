local _, ns = ...

-- The summary and errand lines above and below the rows.
local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Style = ns.Style
local COLORS = Style.COLORS
local CraftTime = ns.CraftTime
local Batch = ns.Batch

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
  frame.MoneyHeader:Hide()
  frame.Auction:SetText("")
  frame.Vendor:SetText("")
  frame.Bank:SetText("")
  frame.ShopButton:Hide()
  frame.WithdrawButton:Hide()
  if frame.CraftButton then
    Style.SetEnabled(frame.CraftButton, false)
    Style.SetEnabled(frame.ClearButton, false)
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
  frame.MoneyHeader:Show()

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
  Style.SetEnabled(frame.ShopButton, toBuy > 0)
  frame.WithdrawButton:SetShown(ns.Bank.IsOpen() and #bank > 0)
  if frame.CraftButton then
    Style.SetEnabled(frame.CraftButton, true)
    Style.SetEnabled(frame.ClearButton, true)
  end
end
