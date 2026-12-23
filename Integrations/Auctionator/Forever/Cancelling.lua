local _, ns = ...

-- Auctionator's Cancelling tab shows gross totals, so the mail always pays
-- less. This post-hooks the tab's ReceiveEvent and rewrites the total to what
-- lands in the mail, after the auction house cut, with Marginator's coin icon.
-- Source_LegacyAH/Tabs/Cancelling/Mixins/Main.lua sets the text first.
local Adapter = ns.Integrations.Auctionator

local ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local ICON_SIZE = 14
local ICON_GAP = 4
local TOOLTIP = "After the auction house cut (Marginator)"

-- The frame already hooked. hooksecurefunc cannot be undone, so a frame is
-- hooked once, ever.
local hookedFrame
-- The icon built for a frame, kept so a retry after a failed hook does not
-- build a second one.
local iconFrame, builtIcon

local function totalUpdatedEvent()
  local addon = Auctionator
  if type(addon) ~= "table" or type(addon.Cancelling) ~= "table" or type(addon.Cancelling.Events) ~= "table" then
    return nil
  end
  return addon.Cancelling.Events.TotalUpdated
end

local function createIcon(frame)
  local holder = CreateFrame("Frame", nil, frame)
  holder:SetSize(ICON_SIZE, ICON_SIZE)
  holder:SetPoint("RIGHT", frame.Total, "LEFT", -ICON_GAP, 0)
  local texture = holder:CreateTexture(nil, "ARTWORK")
  texture:SetAllPoints()
  texture:SetTexture(ICON)
  holder:EnableMouse(true)
  holder:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(TOOLTIP)
    GameTooltip:Show()
  end)
  holder:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  holder:Hide()
  return holder
end

local function rewrite(frame, icon, eventName, onSale, pending)
  local event = totalUpdatedEvent()
  if event == nil or eventName ~= event then
    return
  end
  local onSaleAfter, pendingAfter = ns.Profit.AfterCutTotals(onSale, pending, Adapter.AfterCut())
  if not onSaleAfter then
    icon:Hide()
    return
  end
  local text = "Total on sale after cut: " .. GetMoneyString(onSaleAfter, true)
  if pendingAfter > 0 then
    text = text .. " (" .. GetMoneyString(pendingAfter, true) .. " pending)"
  end
  frame.Total:SetText(text)
  icon:Show()
end

-- Call on every AUCTION_HOUSE_SHOW: the tab's frame only exists once
-- Auctionator has built it, so a call before then does nothing and the next
-- one retries.
function Adapter.HookCancellingTotals()
  if type(hooksecurefunc) ~= "function" or type(CreateFrame) ~= "function" then
    return
  end
  local frame = AuctionatorCancellingFrame
  if type(frame) ~= "table" or type(frame.Total) ~= "table" or type(frame.Total.SetText) ~= "function" then
    return
  end
  if frame == hookedFrame then
    return
  end

  if iconFrame ~= frame then
    local ok, created = pcall(createIcon, frame)
    if not ok then
      return
    end
    iconFrame, builtIcon = frame, created
  end
  local frameIcon = builtIcon
  local hooked = pcall(hooksecurefunc, frame, "ReceiveEvent", function(self, eventName, onSale, pending)
    pcall(rewrite, self, frameIcon, eventName, onSale, pending)
  end)
  if hooked then
    hookedFrame = frame
  end
end
