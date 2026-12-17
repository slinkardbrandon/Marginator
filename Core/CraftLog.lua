local _, ns = ...

-- The craft log: crafts from the last 7 days, newest first, with reagent cost
-- at craft time. Pure: the log table and the time come in as arguments.
--
-- LogEntry = { at, recipeID, itemID, name, icon, yield, count, cost|nil }
--   at is the time of the latest craft in the entry; cost is the summed cost
--   of its crafts, nil when any one was unknown.
local CraftLog = {}
ns.CraftLog = CraftLog

CraftLog.MAX_AGE = 604800
-- Back-to-back crafts of one recipe this close together share one entry.
CraftLog.MERGE_GAP = 600

-- Guards rounding against float error, as in Core/Profit.lua.
local EPSILON = 1e-9

-- craft = { recipeID, itemID, name, icon, yield, cost|nil }
function CraftLog.Record(log, craft, now)
  local top = log[1]
  if top and top.recipeID == craft.recipeID and now - top.at <= CraftLog.MERGE_GAP then
    top.count = top.count + 1
    top.at = now
    if top.cost and craft.cost then
      top.cost = top.cost + craft.cost
    else
      top.cost = nil
    end
  else
    table.insert(log, 1, {
      at = now,
      recipeID = craft.recipeID,
      itemID = craft.itemID,
      name = craft.name,
      icon = craft.icon,
      yield = craft.yield,
      count = 1,
      cost = craft.cost,
    })
  end
  CraftLog.Prune(log, now)
end

-- Drops entries older than MAX_AGE, in place.
function CraftLog.Prune(log, now)
  for index = #log, 1, -1 do
    if now - log[index].at > CraftLog.MAX_AGE then
      table.remove(log, index)
    end
  end
end

-- Empties the log in place, so callers holding the table see it empty.
function CraftLog.Clear(log)
  for index = #log, 1, -1 do
    log[index] = nil
  end
end

-- What the log window shows for one entry. `listed` is today's listing.
-- Returns { costPerItem|nil, breakEven|nil, under|nil }.
function CraftLog.Row(entry, listed, afterCut)
  local row = {}
  if entry.cost then
    row.costPerItem = math.ceil(entry.cost / (entry.count * entry.yield) - EPSILON) + 0
  end
  row.breakEven = ns.Profit.BreakEven(entry.cost and entry.cost / entry.count, entry.yield, afterCut)
  if type(listed) == "number" and type(row.breakEven) == "number" then
    row.under = listed < row.breakEven
  end
  return row
end
