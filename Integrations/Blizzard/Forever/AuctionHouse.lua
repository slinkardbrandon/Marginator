local _, ns = ...

-- Listings from the auction house search the player last ran, whichever
-- addon or tab ran it. Only what the game has loaded so far.
local Adapter = ns.Integrations.Blizzard

local function call(name, ...)
  local api = C_AuctionHouse
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  local ok, value = pcall(fn, ...)
  if ok then
    return value
  end
end

-- The lowest positive `field` over every row. Not the first row: the player
-- can sort item results by something else.
local function lowest(countName, rowName, key, field)
  local count = call(countName, key)
  if type(count) ~= "number" then
    return nil
  end
  local low
  for index = 1, count do
    local row = call(rowName, key, index)
    local price = type(row) == "table" and row[field]
    if type(price) == "number" and price > 0 and (low == nil or price < low) then
      low = price
    end
  end
  return low
end

-- Items that stack. Copper each, or nil.
function Adapter.CommodityLow(itemID)
  if type(itemID) ~= "number" then
    return nil
  end
  return lowest("GetNumCommoditySearchResults", "GetCommoditySearchResultInfo", itemID, "unitPrice")
end

-- Items that don't stack, by the game's item key. A bid-only auction has no
-- buyoutAmount, so it never counts. Copper, or nil.
function Adapter.ItemLow(itemKey)
  if type(itemKey) ~= "table" then
    return nil
  end
  return lowest("GetNumItemSearchResults", "GetItemSearchResultInfo", itemKey, "buyoutAmount")
end
