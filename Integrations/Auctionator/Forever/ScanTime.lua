local _, ns = ...

-- Outside the public API: Auctionator.SavedState holds the scan times.
local Adapter = ns.Integrations.Auctionator

local SCAN_KEYS = { "TimeOfLastReplicateScan", "TimeOfLastBrowseScan", "TimeOfLastGetAllScan" }

-- The most recent Auctionator scan of any kind, as a unix time, or nil.
function Adapter.ScanTime()
  local addon = Auctionator
  if type(addon) ~= "table" or type(addon.SavedState) ~= "table" then
    return nil
  end
  local state = addon.SavedState
  local latest
  for _, key in ipairs(SCAN_KEYS) do
    local value = state[key]
    if type(value) == "number" and (latest == nil or value > latest) then
      latest = value
    end
  end
  return latest
end
