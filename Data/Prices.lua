local _, ns = ...

-- The one price store: auction and vendor prices, through the Auctionator
-- adapter, live prices from auction house searches, and the signal that any
-- of them changed.
local Prices = {}
ns.Prices = Prices

local auctionator = ns.Integrations.Auctionator

local DEFAULT_AFTER_CUT = 0.95

-- Run in order when prices change.
local callbacks = {}
local registered = false

local function runCallbacks()
  for _, callback in ipairs(callbacks) do
    callback()
  end
end

-- Live prices by item ID, for this session: { price, base, at }. `base` is
-- Auctionator's price when the entry was recorded, possibly nil. Once the two
-- differ, Auctionator has saved something newer and the entry is dead. That
-- covers its Selling tab and posts, which save prices without a signal.
local live = {}

local function validEntry(itemID, saved)
  local entry = live[itemID]
  if entry and entry.base == saved then
    return entry
  end
end

-- A full scan replaces the live prices recorded before it started. A
-- shopping search leaves the scan time alone, so it only drops the items it
-- found new prices for.
local function dropReplaced()
  local scanned = auctionator.ScanTime()
  for itemID, entry in pairs(live) do
    if entry.base ~= auctionator.AuctionPrice(itemID) or (scanned and entry.at < scanned) then
      live[itemID] = nil
    end
  end
end

local function auctionatorUpdated()
  dropReplaced()
  runCallbacks()
end

-- The newest cheapest listing: a live one, else Auctionator's.
function Prices.GetAuctionPrice(itemID)
  local saved = auctionator.AuctionPrice(itemID)
  local entry = validEntry(itemID, saved)
  if entry then
    return entry.price
  end
  if itemID ~= nil then
    live[itemID] = nil
  end
  return saved
end

-- The cheapest listing in search results the player has open.
function Prices.RecordLive(itemID, price)
  if type(itemID) ~= "number" or type(price) ~= "number" or price <= 0 then
    return
  end
  local saved = auctionator.AuctionPrice(itemID)
  local entry = validEntry(itemID, saved)
  if entry and entry.price == price then
    entry.at = time()
    return
  end
  live[itemID] = { price = price, base = saved, at = time() }
  -- Even when it equals `saved`: Auctionator may have just saved that price
  -- without a signal, leaving the screens stale.
  runCallbacks()
end

function Prices.GetVendorPrice(itemID)
  return auctionator.VendorPrice(itemID)
end

-- `callback` takes no arguments. Auctionator offers no way to unregister, so
-- the store registers with it once and keeps its own list.
function Prices.OnUpdate(callback)
  callbacks[#callbacks + 1] = callback
  if not registered then
    registered = true
    auctionator.OnScan(auctionatorUpdated)
  end
end

function Prices.AfterCut()
  return auctionator.AfterCut() or DEFAULT_AFTER_CUT
end
