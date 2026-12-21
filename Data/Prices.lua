local _, ns = ...

-- Auction and vendor prices, through the Auctionator adapter.
local Prices = {}
ns.Prices = Prices

local auctionator = ns.Integrations.Auctionator

local DEFAULT_AFTER_CUT = 0.95

function Prices.GetAuctionPrice(itemID)
  return auctionator.AuctionPrice(itemID)
end

function Prices.GetVendorPrice(itemID)
  return auctionator.VendorPrice(itemID)
end

-- `callback` takes no arguments. Auctionator offers no way to unregister.
function Prices.OnUpdate(callback)
  auctionator.OnScan(callback)
end

function Prices.AfterCut()
  return auctionator.AfterCut() or DEFAULT_AFTER_CUT
end
