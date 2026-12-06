local _, ns = ...

-- FishMate adapter: the bite waits it records, seconds from cast to catch.
-- Optional addon. FishMate keeps the last 30 in FishMateDB.catchTimes
-- (FishMate Meter.lua), account-wide. Nil when it is missing.
local Bites = {}
ns.Bites = Bites

function Bites.Samples()
  if type(FishMateDB) ~= "table" or type(FishMateDB.catchTimes) ~= "table" then
    return nil
  end
  return FishMateDB.catchTimes
end
