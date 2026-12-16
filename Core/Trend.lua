local _, ns = ...

-- Tiny price bars for the Learn tab, from Auctionator's daily lows. Pure.
local Trend = {}
ns.Trend = Trend

Trend.DAYS = 14

-- `history` is { { rawDay, minSeen }, ... } newest first, as Market.History
-- returns. The window is the `days` calendar days ending at the newest scan
-- day. Returns `days` entries, oldest first: the day's low scaled 0..1
-- between the window's min and max, or false for a day with no scan. Every
-- bar is 0.5 when all lows are equal. Nil for empty history.
function Trend.Bars(history, days)
  local newest = history and history[1] and history[1].rawDay
  if not newest then
    return nil
  end
  local first = newest - days + 1

  local lows = {}
  local min, max
  for _, entry in ipairs(history) do
    local day, low = entry.rawDay, entry.minSeen
    if day and low and day >= first and day <= newest and lows[day] == nil then
      lows[day] = low
      min = (min == nil or low < min) and low or min
      max = (max == nil or low > max) and low or max
    end
  end

  local bars = {}
  for offset = 0, days - 1 do
    local low = lows[first + offset]
    if low == nil then
      bars[offset + 1] = false
    elseif max == min then
      bars[offset + 1] = 0.5
    else
      bars[offset + 1] = (low - min) / (max - min)
    end
  end
  return bars
end
