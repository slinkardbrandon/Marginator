local _, ns = ...

local Market = ns.Market

local SECONDS_PER_DAY = 86400

-- The median daily low of Auctionator's last few scan days before today, or
-- nil. Prices an item that has nothing listed (Core/Price.lua).
function Market.Recent(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local auctionator = ns.Integrations.Auctionator
  local scanDay0 = auctionator.ScanDay0()
  if not scanDay0 then
    return nil
  end
  -- The same scan day formula Auctionator's database uses.
  local today = math.floor((time() - scanDay0) / SECONDS_PER_DAY)
  return ns.Price.HistoryUsual(auctionator.PriceHistory(itemID, ns.Price.HISTORY_DAYS + 1), today)
end
