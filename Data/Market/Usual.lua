local _, ns = ...

local Market = ns.Market

-- The price a listing is judged against (Core/Price.lua): TSM's realm market
-- value, else the recent scan median. Returns usual, usualSource, or nil.
function Market.Usual(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  local market = ns.Integrations.TSM.MarketValue(itemID)
  if market then
    return market, "market"
  end
  local recent = Market.Recent(itemID)
  if recent then
    return recent, "history"
  end
  return nil
end
