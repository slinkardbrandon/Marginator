local _, ns = ...

-- When each price source was last updated, as unix times.
local DataAge = {}
ns.DataAge = DataAge

-- The most recent Auctionator scan of any kind, or nil.
function DataAge.ScanTime()
  return ns.Integrations.Auctionator.ScanTime()
end

-- When TSM's realm price data was downloaded, or nil when unknown.
function DataAge.TsmTime()
  return ns.Integrations.TSM.DownloadTime()
end
