local _, ns = ...

-- Prices through Marginator, so both addons agree on what an item sells for.
local Price = {}
ns.Price = Price

function Price.Get(itemID)
  if type(MarginatorAPI) ~= "table" or not MarginatorAPI.SellPrice then
    return nil
  end
  local ok, copper = pcall(MarginatorAPI.SellPrice, itemID)
  if ok then
    return copper
  end
  return nil
end

function Price.ScanTime()
  if type(MarginatorAPI) ~= "table" or not MarginatorAPI.ScanTime then
    return nil
  end
  local ok, value = pcall(MarginatorAPI.ScanTime)
  if ok then
    return value
  end
  return nil
end
