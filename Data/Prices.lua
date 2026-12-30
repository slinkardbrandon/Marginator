local _, ns = ...

-- The one price store: auction and vendor prices, through the Auctionator
-- adapter, and the signal that they changed.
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

function Prices.GetAuctionPrice(itemID)
  return auctionator.AuctionPrice(itemID)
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
    auctionator.OnScan(runCallbacks)
  end
end

function Prices.AfterCut()
  return auctionator.AfterCut() or DEFAULT_AFTER_CUT
end
