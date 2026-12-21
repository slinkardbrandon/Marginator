local _, ns = ...

local Market = ns.Market

local MAX_HISTORY_DAYS = 5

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
  local tsm = ns.Integrations.TSM
  local history = ns.Integrations.Auctionator.PriceHistory(itemID, MAX_HISTORY_DAYS)
  return {
    marketValue = tsm.MarketValue(itemID),
    soldPerDay = tsm.RegionSoldPerDay(itemID),
    available = history[1] and history[1].available,
    historical = tsm.Historical(itemID),
    myAvgSell = tsm.AvgSell(itemID),
    mySaleRate = tsm.SaleRate(itemID),
    history = history,
  }
end
