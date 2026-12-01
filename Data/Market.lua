local _, ns = ...

-- Market detail for one item. TSM supplies realm prices and sale statistics;
-- Auctionator supplies its own scan history. Every field is nil when its
-- source has nothing.
local Market = {}
ns.Market = Market

local MAX_HISTORY_DAYS = 5

-- TSM rounds custom price values to whole numbers. Prices are in copper, so
-- that is fine, but rates and counts are asked for x1000 and divided back.
local function tsmValue(priceString, itemID, scale)
  if not ns.SaleRate.IsAvailable() then
    return nil
  end
  local expression = scale and (priceString .. " * " .. scale) or priceString
  local ok, value = pcall(TSM_API.GetCustomPriceValue, expression, "i:" .. itemID)
  if not ok or type(value) ~= "number" then
    return nil
  end
  return scale and (value / scale) or value
end

-- Auctionator has no public API for history, so this reaches into its
-- database object and guards every step. Newest scan day first.
local function scanHistory(itemID, maxDays)
  local database = Auctionator.Database
  if not database or not database.GetPriceHistory then
    return {}
  end
  local ok, entries = pcall(database.GetPriceHistory, database, tostring(itemID))
  if not ok or type(entries) ~= "table" then
    return {}
  end

  local history = {}
  for index = 1, math.min(#entries, maxDays) do
    local entry = entries[index]
    history[index] = {
      date = entry.date,
      minSeen = entry.minSeen,
      available = entry.available,
    }
  end
  return history
end

-- The three numbers pick scoring needs. Called for every recipe on refresh.
--   marketValue = copper|nil  TSM's market value on this realm
--   soldPerDay  = number|nil  TSM's region average of items sold per day
--   available   = number|nil  items listed at the last Auctionator scan
function Market.GetForPicks(itemID)
  if type(itemID) ~= "number" then
    return {}
  end
  local latest = scanHistory(itemID, 1)[1]
  return {
    marketValue = tsmValue("DBMarket", itemID),
    soldPerDay = tsmValue("DBRegionSoldPerDay", itemID, 1000),
    available = latest and latest.available,
  }
end

-- Everything the detailed tooltip shows. Called on hover only.
-- Adds to GetForPicks:
--   historical = copper|nil  TSM's longer-term price on this realm
--   myAvgSell  = copper|nil  the player's own average sale price
--   mySaleRate = number|nil  the player's own sell-through, 0..1
--   history    = { { date, minSeen, available }, ... } newest first
function Market.Get(itemID)
  if type(itemID) ~= "number" then
    return { history = {} }
  end
  local history = scanHistory(itemID, MAX_HISTORY_DAYS)
  return {
    marketValue = tsmValue("DBMarket", itemID),
    soldPerDay = tsmValue("DBRegionSoldPerDay", itemID, 1000),
    available = history[1] and history[1].available,
    historical = tsmValue("DBHistorical", itemID),
    myAvgSell = tsmValue("AvgSell", itemID),
    mySaleRate = tsmValue("SaleRate", itemID, 1000),
    history = history,
  }
end
