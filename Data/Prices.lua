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

-- Auctionator's cache only knows vendors opened on this machine, so a vendor
-- reagent never seen there falls back to the shipped table (Static/VendorPrices.lua).
function Prices.GetVendorPrice(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local price = Auctionator.API.v1.GetVendorPriceByItemID(CALLER_ID, itemID)
  if price == nil and ns.VENDOR_PRICES then
    price = ns.VENDOR_PRICES[itemID]
  end
  return price
end

-- True for a reagent some vendor always stocks, per the shipped table. Limited
-- stock is left out on purpose, whatever Auctionator's cache has seen.
function Prices.IsAlwaysStocked(itemID)
  return ns.VENDOR_PRICES ~= nil and ns.VENDOR_PRICES[itemID] ~= nil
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
