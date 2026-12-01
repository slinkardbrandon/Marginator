local _, ns = ...

-- How old the price data is, and whether that is old enough to warn about.
-- Pure: the caller passes in the clock and the timestamps.
local Freshness = {}
ns.Freshness = Freshness

local MINUTE = 60
local HOUR = 60 * MINUTE
local DAY = 24 * HOUR

-- Auction prices move within hours, so anything older gets a nudge.
Freshness.SCAN_LIMIT = 3 * HOUR
Freshness.TSM_LIMIT = 3 * HOUR

function Freshness.FormatAge(seconds)
  if seconds < MINUTE then
    return "just now"
  end
  if seconds < HOUR then
    return math.floor(seconds / MINUTE) .. " min ago"
  end
  if seconds < 2 * DAY then
    return math.floor(seconds / HOUR) .. " h ago"
  end
  return math.floor(seconds / DAY) .. " days ago"
end

-- Returns { known, age, stale, text }.
-- `timestamp` is a unix time or nil. A nil timestamp is unknown, never stale:
-- the caller decides what a missing timestamp means for its source.
function Freshness.Status(now, timestamp, limit)
  if type(timestamp) ~= "number" or timestamp <= 0 then
    return { known = false, stale = false }
  end
  local age = math.max(0, now - timestamp)
  return {
    known = true,
    age = age,
    stale = age > limit,
    text = Freshness.FormatAge(age),
  }
end
