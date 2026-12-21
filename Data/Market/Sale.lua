local _, ns = ...

local Market = ns.Market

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
