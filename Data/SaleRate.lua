local _, ns = ...

-- Optional TradeSkillMaster adapter. Everything degrades to nil without TSM.
local SaleRate = {}
ns.SaleRate = SaleRate

-- TSM rounds custom price values, so its own code asks for the rate x1000
-- and divides. Mirror that.
local PRICE_STRING = "DBRegionSaleRate * 1000"
local SCALE = 1000

function SaleRate.IsAvailable()
  return TSM_API ~= nil and TSM_API.GetCustomPriceValue ~= nil
end

-- Returns a number in 0..1, or nil.
function SaleRate.Get(itemID)
  if not SaleRate.IsAvailable() or type(itemID) ~= "number" then
    return nil
  end
  local ok, value = pcall(TSM_API.GetCustomPriceValue, PRICE_STRING, "i:" .. itemID)
  if not ok or type(value) ~= "number" then
    return nil
  end
  return value / SCALE
end
