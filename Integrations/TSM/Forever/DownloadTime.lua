local _, ns = ...

-- TSM has no public API for the age of its data. The desktop app writes the
-- data into the AppHelper addon, which hands each data set to TSM through
-- TSM_APPHELPER_LOAD_DATA as it loads. Marginator loads after TSM and before
-- AppHelper, so a post-hook here sees every data set and can read its
-- download time. If the load order ever differs, nothing is captured and
-- the age is unknown.
local Adapter = ns.Integrations.TSM

local downloadTimes = {}

local function record(tag, _, data)
  if type(tag) ~= "string" or type(data) ~= "string" then
    return
  end
  local downloadTime = tonumber(data:match("downloadTime=(%d+)"))
  if downloadTime then
    downloadTimes[tag] = downloadTime
  end
end

if type(TSM_APPHELPER_LOAD_DATA) == "function" and type(hooksecurefunc) == "function" then
  pcall(hooksecurefunc, "TSM_APPHELPER_LOAD_DATA", record)
end

-- When TSM's realm price data was downloaded, as a unix time, or nil.
-- Realm data sets are the ones tagged "..._DATA"; region statistics change
-- slowly and are left out.
function Adapter.DownloadTime()
  local latest
  for tag, downloadTime in pairs(downloadTimes) do
    if tag:find("_DATA$") and (latest == nil or downloadTime > latest) then
      latest = downloadTime
    end
  end
  return latest
end
