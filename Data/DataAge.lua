local _, ns = ...

-- When each price source was last updated, as unix times.
local DataAge = {}
ns.DataAge = DataAge

-- TSM has no public API for the age of its data. The desktop app writes the
-- data into the AppHelper addon, which hands each data set to TSM through
-- this global as it loads. Marginator loads after TSM and before AppHelper,
-- so a post-hook here sees every data set and can read its download time.
-- If the load order ever differs, nothing is captured and the age is unknown.
local tsmDownloadTimes = {}

if type(TSM_APPHELPER_LOAD_DATA) == "function" then
  hooksecurefunc("TSM_APPHELPER_LOAD_DATA", function(tag, _, data)
    if type(tag) ~= "string" or type(data) ~= "string" then
      return
    end
    local downloadTime = tonumber(data:match("downloadTime=(%d+)"))
    if downloadTime then
      tsmDownloadTimes[tag] = downloadTime
    end
  end)
end

-- The most recent Auctionator scan of any kind, or nil.
function DataAge.ScanTime()
  local state = Auctionator.SavedState
  if type(state) ~= "table" then
    return nil
  end
  local latest
  for _, key in ipairs({ "TimeOfLastReplicateScan", "TimeOfLastBrowseScan", "TimeOfLastGetAllScan" }) do
    local value = state[key]
    if type(value) == "number" and (latest == nil or value > latest) then
      latest = value
    end
  end
  return latest
end

-- When TSM's realm price data was downloaded, or nil when unknown.
-- Realm data sets are the ones tagged "..._DATA"; region statistics change
-- slowly and are left out.
function DataAge.TsmTime()
  local latest
  for tag, downloadTime in pairs(tsmDownloadTimes) do
    if tag:find("_DATA$") and (latest == nil or downloadTime > latest) then
      latest = downloadTime
    end
  end
  return latest
end
