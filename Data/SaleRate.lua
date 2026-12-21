local _, ns = ...

-- Optional TradeSkillMaster sale rate. Everything degrades to nil without TSM.
local SaleRate = {}
ns.SaleRate = SaleRate

local tsm = ns.Integrations.TSM

function SaleRate.IsAvailable()
  return tsm.IsAvailable()
end

-- TSM's region sale rate: a number in 0..1, or nil.
function SaleRate.Get(itemID)
  return tsm.RegionSaleRate(itemID)
end
