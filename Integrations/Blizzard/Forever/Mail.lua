local _, ns = ...

-- The mailbox: auction sale invoices and expired auctions, read when the
-- player loots a mail. Patterns from TSM (LibTSMWoW/Source/API/Inbox.lua)
-- and ForeverLedger (History.lua). Unverified in-game.
local Adapter = ns.Integrations.Blizzard

local function pass(ok, ...)
  if ok then
    return ...
  end
end

local function call(fn, ...)
  if type(fn) ~= "function" then
    return
  end
  return pass(pcall(fn, ...))
end

local function hookGlobal(name, fn, handler)
  if type(fn) ~= "function" then
    return
  end
  pcall(hooksecurefunc, name, function(index)
    pcall(handler, index)
  end)
end

-- fn(index) after each TakeInboxMoney, TakeInboxItem or AutoLootMailItem
-- call. A secure hook runs after the call, never replacing the global.
function Adapter.HookMailLoot(fn)
  if type(fn) ~= "function" or type(hooksecurefunc) ~= "function" then
    return
  end
  hookGlobal("TakeInboxMoney", TakeInboxMoney, fn)
  hookGlobal("TakeInboxItem", TakeInboxItem, fn)
  hookGlobal("AutoLootMailItem", AutoLootMailItem, fn)
end

-- { type, itemName, gross, cut, units } from the mail's invoice, or nil.
-- type "seller" is a sale; gross is before the cut.
function Adapter.Invoice(index)
  local kind, itemName, _, bid, _, _, consignment, _, _, _, count = call(GetInboxInvoiceInfo, index)
  if type(kind) ~= "string" then
    return nil
  end
  return {
    type = kind,
    itemName = itemName,
    gross = type(bid) == "number" and bid or nil,
    cut = type(consignment) == "number" and consignment or nil,
    units = type(count) == "number" and count or nil,
  }
end

-- { subject, money, daysLeft } from the mail's header, or nil.
function Adapter.Header(index)
  local _, _, _, subject, money, _, daysLeft = call(GetInboxHeaderInfo, index)
  if type(subject) ~= "string" and type(money) ~= "number" then
    return nil
  end
  return {
    subject = type(subject) == "string" and subject or nil,
    money = type(money) == "number" and money or nil,
    daysLeft = type(daysLeft) == "number" and daysLeft or nil,
  }
end

-- Mails shown and mails in all, or nil. Both drop once a looted mail is gone.
function Adapter.MailCount()
  local shown, total = call(GetInboxNumItems)
  if type(shown) ~= "number" then
    return nil
  end
  return shown, type(total) == "number" and total or shown
end

-- { itemID, units } of the mail's first attachment, or nil.
function Adapter.Attachment(index)
  local _, itemID, _, count = call(GetInboxItem, index, 1)
  if type(itemID) ~= "number" then
    return nil
  end
  return { itemID = itemID, units = type(count) == "number" and count or 1 }
end

-- The expired-auction mail subject with its "%s" stripped, or nil.
function Adapter.ExpiredSubject()
  local subject = AUCTION_EXPIRED_MAIL_SUBJECT
  if type(subject) ~= "string" then
    return nil
  end
  local stripped = subject:gsub("%%s", "")
  if stripped == "" then
    return nil
  end
  return stripped
end
