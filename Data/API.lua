local _, ns = ...

-- The one global Marginator exposes, so other addons (Farminator) price an
-- item exactly the way Marginator does. Never throws.
local API = {}
MarginatorAPI = API

local function sale(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local ok, result = pcall(function()
    return ns.Market.Sale(itemID)
  end)
  if ok then
    return result
  end
  return nil
end

-- Copper: today's listing, else the recent scan median. Nil with neither.
function API.SellPrice(itemID)
  local result = sale(itemID)
  return result and result.price
end

-- The full Price.Sell table (price, listed, usual, usualSource, spikeLimit,
-- recent, capped, spike, bait, fallback), or nil.
function API.Sale(itemID)
  return sale(itemID)
end

-- Epoch seconds of the last Auctionator scan, or nil.
function API.ScanTime()
  local ok, value = pcall(ns.DataAge.ScanTime)
  if ok then
    return value
  end
  return nil
end
