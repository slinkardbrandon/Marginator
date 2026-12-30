local _, ns = ...

local Market = ns.Market

-- The one sale price path. Core/Profit gets it as ctx.getSale, so the panel,
-- the queue, the tooltips and MarginatorAPI all price an item the same way.
-- A Price.Sell result, or nil with no listing and no recent scans.
function Market.Sale(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local usual, usualSource = Market.Usual(itemID)
  local limit = MarginatorDB and MarginatorDB.spikeLimit
  return ns.Price.Sell(ns.Prices.GetAuctionPrice(itemID), usual, usualSource, limit, Market.Recent(itemID))
end
