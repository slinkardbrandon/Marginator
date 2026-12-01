local _, ns = ...

-- Auctionator adapter. Auctionator throws on a non-number item ID, so every
-- lookup checks the type first.
local Prices = {}
ns.Prices = Prices

local CALLER_ID = "Marginator"
local DEFAULT_AFTER_CUT = 0.95

function Prices.GetAuctionPrice(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  return Auctionator.API.v1.GetAuctionPriceByItemID(CALLER_ID, itemID)
end

function Prices.GetVendorPrice(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  return Auctionator.API.v1.GetVendorPriceByItemID(CALLER_ID, itemID)
end

-- `callback` takes no arguments. Auctionator offers no way to unregister.
function Prices.OnUpdate(callback)
  if Auctionator.API.v1.RegisterForDBUpdate then
    Auctionator.API.v1.RegisterForDBUpdate(CALLER_ID, callback)
  end
end

function Prices.AfterCut()
  local constants = Auctionator.Constants
  return (constants and constants.AfterAHCut) or DEFAULT_AFTER_CUT
end
