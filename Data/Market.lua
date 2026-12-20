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
      rawDay = tonumber(entry.rawDay),
      minSeen = entry.minSeen,
      available = entry.available,
    }
  end
  return history
end

-- Scan days, newest first, for the Learn tab's trend bars. scanHistory
-- counts entries, not days, so 30 entries always cover a 14 day window.
local TREND_ENTRIES = 30

function Market.History(itemID)
  if type(itemID) ~= "number" then
    return {}
  end
  return scanHistory(itemID, TREND_ENTRIES)
end

-- The median daily low of Auctionator's last few scan days before today, or
-- nil. Prices an item that has nothing listed (Core/Price.lua).
function Market.Recent(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local constants = Auctionator.Constants
  if not constants or not constants.SCAN_DAY_0 then
    return nil
  end
  -- The same scan day formula Auctionator's database uses.
  local today = math.floor((time() - constants.SCAN_DAY_0) / 86400)
  return ns.Price.HistoryUsual(scanHistory(itemID, ns.Price.HISTORY_DAYS + 1), today)
end

-- The price a listing is judged against (Core/Price.lua): TSM's realm market
-- value, else the recent scan median. Returns usual, usualSource, or nil.
function Market.Usual(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local market = tsmValue("DBMarket", itemID)
  if market then
    return market, "market"
  end
  local recent = Market.Recent(itemID)
  if recent then
    return recent, "history"
  end
  return nil
end

-- The sale price every caller outside Core/Profit uses, so the queue, the
-- tooltips and MarginatorAPI price an item exactly like the panel.
-- A Price.Sell result, or nil with no listing and no recent scans.
function Market.Sale(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local usual, usualSource = Market.Usual(itemID)
  local limit = MarginatorDB and MarginatorDB.spikeLimit
  return ns.Price.Sell(ns.Prices.GetAuctionPrice(itemID), usual, usualSource, limit, Market.Recent(itemID))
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
