local _, ns = ...

local Market = ns.Market

-- Scan days, newest first, for the Learn tab's trend bars. Auctionator's
-- history counts entries, not days, so 30 entries always cover a 14 day
-- window.
local TREND_ENTRIES = 30

function Market.History(itemID)
  return ns.Integrations.Auctionator.PriceHistory(itemID, TREND_ENTRIES)
end
