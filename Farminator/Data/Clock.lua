local _, ns = ...

-- Server clock for time-limited fish, read the way FishMate does
-- (Advice.lua ServerTime). GetGameTime is used by FishMate, FarmHud and
-- OneForAll on Forever; that it returns server time is unverified.
local Clock = {}
ns.Clock = Clock

-- { hour, minute, month, day }, or nil when the game time can't be read.
function Clock.Read()
  if not GetGameTime then
    return nil
  end
  local ok, hour, minute = pcall(GetGameTime)
  if not ok or type(hour) ~= "number" then
    return nil
  end
  local month, day
  if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
    local calendarOk, now = pcall(C_DateAndTime.GetCurrentCalendarTime)
    if calendarOk and type(now) == "table" then
      month, day = now.month, now.monthDay
    end
  end
  if type(month) ~= "number" or type(day) ~= "number" then
    local now = date("*t")
    month, day = now.month, now.day
  end
  return { hour = hour, minute = type(minute) == "number" and minute or 0, month = month, day = day }
end
