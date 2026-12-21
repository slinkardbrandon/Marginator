local _, ns = ...

-- Auctionator has no public API for price history, so this reaches into its
-- database object and guards every step.
local Adapter = ns.Integrations.Auctionator

-- Scan days for an item, newest first, at most `maxEntries` (all when nil):
-- { { date, rawDay = number, minSeen = copper, available = number }, ... }.
-- Returns {} when there is nothing.
function Adapter.PriceHistory(itemID, maxEntries)
  local addon = Auctionator
  if type(itemID) ~= "number" or type(addon) ~= "table" or type(addon.Database) ~= "table" then
    return {}
  end
  local database = addon.Database
  if type(database.GetPriceHistory) ~= "function" then
    return {}
  end
  local ok, entries = pcall(database.GetPriceHistory, database, tostring(itemID))
  if not ok or type(entries) ~= "table" then
    return {}
  end

  local history = {}
  for index = 1, math.min(#entries, maxEntries or #entries) do
    local entry = entries[index]
    if type(entry) ~= "table" then
      break
    end
    history[index] = {
      date = entry.date,
      rawDay = tonumber(entry.rawDay),
      minSeen = entry.minSeen,
      available = entry.available,
    }
  end
  return history
end
