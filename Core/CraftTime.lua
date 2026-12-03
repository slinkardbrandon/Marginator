local _, ns = ...

-- Craft times for the build queue: row and queue totals, and the countdown
-- for one started stack. Pure. Times are in milliseconds; `getCastTime(id)`
-- returns a recipe's cast time or nil when unknown. An unknown time stays
-- nil and shows as "?"; an instant cast is a real 0.
--
-- Countdown = { recipeID, left (crafts), castMs, endsAt }, held by the UI only.
local CraftTime = {}
ns.CraftTime = CraftTime

-- How long past its expected end a countdown may run before it is dropped,
-- in case a craft event was missed.
CraftTime.STALE_MS = 3000

function CraftTime.NodeTime(node, getCastTime)
  local cast = getCastTime(node.recipeID)
  if cast == nil then
    return nil
  end
  return cast * node.crafts
end

-- An item's remaining crafts plus its part nodes (which may be nil).
function CraftTime.ItemTime(item, nodes, getCastTime)
  local cast = getCastTime(item.recipeID)
  if cast == nil then
    return nil
  end
  local total = cast * ns.Queue.Remaining(item)
  for _, node in ipairs(nodes or {}) do
    local time = CraftTime.NodeTime(node, getCastTime)
    if time == nil then
      return nil
    end
    total = total + time
  end
  return total
end

-- Every item not yet ready, with its parts from `byItem`.
function CraftTime.TotalTime(queue, byItem, getCastTime)
  local total = 0
  for _, item in ipairs(queue.items) do
    if not ns.Queue.IsReady(item) then
      local time = CraftTime.ItemTime(item, byItem[item.recipeID], getCastTime)
      if time == nil then
        return nil
      end
      total = total + time
    end
  end
  return total
end

function CraftTime.Start(recipeID, count, castMs, now)
  if castMs == nil or count < 1 then
    return nil
  end
  return { recipeID = recipeID, left = count, castMs = castMs, endsAt = now + count * castMs }
end

-- One craft of the stack landed. Returns the countdown, or nil once done.
function CraftTime.Step(cd, recipeID, now)
  if cd == nil then
    return nil
  end
  if recipeID ~= cd.recipeID then
    return cd
  end
  cd.left = cd.left - 1
  if cd.left <= 0 then
    return nil
  end
  cd.endsAt = now + cd.left * cd.castMs
  return cd
end

function CraftTime.Left(cd, now)
  return math.max(0, cd.endsAt - now)
end

function CraftTime.IsStale(cd, now)
  return now > cd.endsAt + CraftTime.STALE_MS
end

-- "m:ss" under an hour, "h:mm:ss" from an hour, rounding up to the second.
function CraftTime.Format(ms)
  if ms == nil then
    return "?"
  end
  local seconds = math.ceil(ms / 1000)
  local hours = math.floor(seconds / 3600)
  local minutes = math.floor((seconds % 3600) / 60)
  if hours > 0 then
    return string.format("%d:%02d:%02d", hours, minutes, seconds % 60)
  end
  return string.format("%d:%02d", minutes, seconds % 60)
end
