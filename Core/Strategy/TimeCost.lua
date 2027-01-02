local _, ns = ...

local Strategy = ns.Strategy

local TimeCost = {}
Strategy.TimeCost = TimeCost

-- Churn above this still leaves a finite post count.
local MAX_CHURN = 0.9
local MS_PER_HOUR = 3.6e6
local SECONDS_PER_HOUR = 3600

-- Hours to cast and post `crafts` crafts, and the churn it assumed.
-- log is a SumOwn table (pick.own); nil means no log data. Churn is units
-- cancelled or expired out of units posted, and each churned unit is posted
-- again.
function TimeCost.Hours(crafts, yield, castMs, log, dials)
  local posted = log and log.posted or 0
  local churn = 0
  if posted > 0 then
    churn = math.min((log.churned or 0) / posted, MAX_CHURN)
  end
  local unitsPerPost = dials.defaultUnitsPerPost
  if posted > 0 and (log.posts or 0) > 0 then
    unitsPerPost = posted / log.posts
  end
  local posts = crafts * yield / unitsPerPost / (1 - churn)
  local hours = (castMs or 0) * crafts / MS_PER_HOUR + posts * dials.secondsPerPost / SECONDS_PER_HOUR
  return hours, churn
end
