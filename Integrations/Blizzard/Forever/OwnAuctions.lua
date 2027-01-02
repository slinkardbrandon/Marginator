local _, ns = ...

-- The player's own auctions: posts and cancels as they happen, and the
-- owned-auctions list. Patterns from ForeverLedger (Auctions.lua) and TSM
-- (LibTSMWoW/Source/API/AuctionHouse.lua). Unverified in-game.
local Adapter = ns.Integrations.Blizzard

-- Forever's duration index: 1, 2, 3 mean 2, 8, 24 hours (ForeverLedger
-- Deposits.lua).
local DURATION_SECONDS = { 7200, 28800, 86400 }

local function api(name)
  local namespace = C_AuctionHouse
  local fn = type(namespace) == "table" and namespace[name]
  if type(fn) == "function" then
    return fn
  end
end

local function itemIDOf(itemLocation)
  local items = C_Item
  local fn = type(items) == "table" and items.GetItemID
  if type(fn) ~= "function" then
    return nil
  end
  local ok, itemID = pcall(fn, itemLocation)
  if ok and type(itemID) == "number" then
    return itemID
  end
end

-- A secure hook never replaces the function, so it adds no taint. Nothing
-- when the client lacks it.
local function hook(name, handler)
  if type(hooksecurefunc) ~= "function" or not api(name) then
    return
  end
  pcall(hooksecurefunc, C_AuctionHouse, name, function(...)
    pcall(handler, ...)
  end)
end

local function wholeNumber(value)
  return type(value) == "number" and value >= 1 and value == math.floor(value)
end

-- fn(itemID, units, durationSeconds, unitPrice, isItem, isConfirm) after
-- each PostItem or PostCommodity call, and after ConfirmPostItem or
-- ConfirmPostCommodity, which the game asks for when a price looks off
-- (ForeverLedger Post.lua). isItem is true for the item calls, whose
-- multi-unit posts finish on AUCTION_MULTISELL_UPDATE instead of
-- AUCTION_HOUSE_AUCTION_CREATED. unitPrice may be nil.
function Adapter.HookPosts(fn)
  if type(fn) ~= "function" then
    return
  end
  local function report(isItem, isConfirm, itemLocation, duration, quantity, unitPrice)
    local itemID = itemIDOf(itemLocation)
    if not itemID or not wholeNumber(quantity) then
      return
    end
    if type(unitPrice) ~= "number" then
      unitPrice = nil
    end
    fn(itemID, quantity, DURATION_SECONDS[duration], unitPrice, isItem, isConfirm)
  end
  local function item(isConfirm)
    return function(itemLocation, duration, quantity, _, buyout)
      -- The buyout is each auction's, one unit each (ForeverLedger Post.lua:541).
      report(true, isConfirm, itemLocation, duration, quantity, buyout)
    end
  end
  local function commodity(isConfirm)
    return function(itemLocation, duration, quantity, unitPrice)
      report(false, isConfirm, itemLocation, duration, quantity, unitPrice)
    end
  end
  hook("PostItem", item(false))
  hook("PostCommodity", commodity(false))
  hook("ConfirmPostItem", item(true))
  hook("ConfirmPostCommodity", commodity(true))
end

-- fn(auctionID) after each CancelAuction call.
function Adapter.HookCancel(fn)
  if type(fn) ~= "function" then
    return
  end
  hook("CancelAuction", function(auctionID)
    fn(auctionID)
  end)
end

-- Asks for the owned-auctions list; the answer is OWNED_AUCTIONS_UPDATED.
-- Only works with the auction house open.
function Adapter.QueryOwned()
  local fn = api("QueryOwnedAuctions")
  if not fn then
    return
  end
  local sorts = {}
  local order = type(Enum) == "table" and Enum.AuctionHouseSortOrder
  if type(order) == "table" and order.Price ~= nil then
    sorts = { { sortOrder = order.Price, reverseSort = false } }
  end
  pcall(fn, sorts)
end

-- { { auctionID, itemID, units, status, left|nil }, ... } from the last
-- answer. status is 0 while up and 1 once sold; left is seconds. An auction
-- bought in parts has one sold row per buyer, all with its one auctionID.
-- Rows that fail to read are left out.
function Adapter.OwnedAuctions()
  local list = {}
  local countFn, infoFn = api("GetNumOwnedAuctions"), api("GetOwnedAuctionInfo")
  if not countFn or not infoFn then
    return list
  end
  local ok, total = pcall(countFn)
  if not ok or type(total) ~= "number" then
    return list
  end
  local statuses = type(Enum) == "table" and Enum.AuctionStatus
  local sold = type(statuses) == "table" and statuses.Sold or 1
  for index = 1, total do
    local read, info = pcall(infoFn, index)
    local key = read and type(info) == "table" and info.itemKey
    if type(key) == "table" and type(key.itemID) == "number" and info.auctionID ~= nil then
      local units = info.quantity
      list[#list + 1] = {
        auctionID = info.auctionID,
        itemID = key.itemID,
        units = type(units) == "number" and units or 1,
        status = info.status == sold and 1 or 0,
        left = type(info.timeLeftSeconds) == "number" and info.timeLeftSeconds or nil,
      }
    end
  end
  return list
end
