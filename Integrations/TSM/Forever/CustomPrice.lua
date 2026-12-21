local _, ns = ...

-- TradeSkillMaster prices through TSM_API.GetCustomPriceValue. TSM is
-- optional, so everything returns nil without it. The price-source names
-- live here and nowhere else.
local Adapter = ns.Integrations.TSM

local function getCustomPriceValue()
  local api = TSM_API
  if type(api) ~= "table" or type(api.GetCustomPriceValue) ~= "function" then
    return nil
  end
  return api.GetCustomPriceValue
end

-- TSM rounds custom price values to whole numbers. Prices are in copper, so
-- that is fine, but rates and counts are asked for x1000 and divided back,
-- the way TSM's own code does it.
local function value(source, itemID, scale)
  local fn = getCustomPriceValue()
  if not fn or type(itemID) ~= "number" then
    return nil
  end
  local expression = scale and (source .. " * " .. scale) or source
  local ok, result = pcall(fn, expression, "i:" .. itemID)
  if not ok or type(result) ~= "number" then
    return nil
  end
  return scale and (result / scale) or result
end

function Adapter.IsAvailable()
  return getCustomPriceValue() ~= nil
end

-- Copper: the smoothed market value on this realm.
function Adapter.MarketValue(itemID)
  return value("DBMarket", itemID)
end

-- Copper: the longer-term price on this realm.
function Adapter.Historical(itemID)
  return value("DBHistorical", itemID)
end

-- Copper: the player's own average sale price.
function Adapter.AvgSell(itemID)
  return value("AvgSell", itemID)
end

-- 0..1: the share of posted auctions that sell, region wide.
function Adapter.RegionSaleRate(itemID)
  return value("DBRegionSaleRate", itemID, 1000)
end

-- Items sold per day, region wide.
function Adapter.RegionSoldPerDay(itemID)
  return value("DBRegionSoldPerDay", itemID, 1000)
end

-- 0..1: the player's own sell-through.
function Adapter.SaleRate(itemID)
  return value("SaleRate", itemID, 1000)
end
