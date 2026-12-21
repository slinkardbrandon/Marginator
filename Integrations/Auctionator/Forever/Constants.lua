local _, ns = ...

-- Values from Auctionator.Constants, or nil.
local Adapter = ns.Integrations.Auctionator

local function constant(name)
  local addon = Auctionator
  if type(addon) ~= "table" or type(addon.Constants) ~= "table" then
    return nil
  end
  local value = addon.Constants[name]
  if type(value) ~= "number" then
    return nil
  end
  return value
end

-- The share of a sale the seller keeps after the auction house cut.
function Adapter.AfterCut()
  return constant("AfterAHCut")
end

-- Epoch of scan day 0. Auctionator's scan day is days since this.
function Adapter.ScanDay0()
  return constant("SCAN_DAY_0")
end
