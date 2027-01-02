local _, ns = ...

local Market = ns.Market

-- The auction log keeps 28 days (Core/AuctionLog.lua), so no more is read.
local MAX_LOOKBACK_DAYS = 28

-- The log's events split by item, so a refresh scans the whole log once and
-- not once per recipe per day. Rebuilt when the log, its length or its ends
-- change (a record appends, a prune drops from the front).
local cache = {}

local function itemLog(log, itemID)
  local events = log.events
  local count = #events
  if cache.log ~= log or cache.count ~= count or cache.first ~= events[1] or cache.last ~= events[count] then
    local byItem = {}
    for _, event in ipairs(events) do
      local list = byItem[event.itemID]
      if not list then
        list = {}
        byItem[event.itemID] = list
      end
      list[#list + 1] = event
    end
    cache = { log = log, count = count, first = events[1], last = events[count], byItem = byItem }
  end
  return { events = cache.byItem[itemID] or {} }
end

-- What pick scoring needs. Called for every recipe on refresh.
--   marketValue = copper|nil  TSM's market value on this realm
--   soldPerDay  = number|nil  TSM's region average of items sold per day
--   available   = number|nil  items listed at the last Auctionator scan
--   own         = AuctionLog.Daily buckets, age 0 first; only when
--                 dials.demandModel is "ownHourly", so Classic reads no log
function Market.GetForPicks(itemID, dials)
  if type(itemID) ~= "number" then
    return {}
  end
  local tsm = ns.Integrations.TSM
  local latest = ns.Integrations.Auctionator.PriceHistory(itemID, 1)[1]
  local market = {
    marketValue = tsm.MarketValue(itemID),
    soldPerDay = tsm.RegionSoldPerDay(itemID),
    available = latest and latest.available,
  }
  if dials and dials.demandModel == "ownHourly" then
    local days = math.max(1, math.min(math.floor(dials.lookbackDays or 14), MAX_LOOKBACK_DAYS))
    market.own = ns.AuctionLog.Daily(itemLog(ns.GetAuctionLog(), itemID), itemID, time(), days)
  end
  return market
end
