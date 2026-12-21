local _, ns = ...

local Market = ns.Market

-- The three numbers pick scoring needs. Called for every recipe on refresh.
--   marketValue = copper|nil  TSM's market value on this realm
--   soldPerDay  = number|nil  TSM's region average of items sold per day
--   available   = number|nil  items listed at the last Auctionator scan
function Market.GetForPicks(itemID)
  if type(itemID) ~= "number" then
    return {}
  end
  local tsm = ns.Integrations.TSM
  local latest = ns.Integrations.Auctionator.PriceHistory(itemID, 1)[1]
  return {
    marketValue = tsm.MarketValue(itemID),
    soldPerDay = tsm.RegionSoldPerDay(itemID),
    available = latest and latest.available,
  }
end
