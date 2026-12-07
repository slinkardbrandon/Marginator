local _, ns = ...

-- Builds the farm zone list: what the player can gather and fish in each
-- zone, priced. Pure: everything arrives through ctx (see spec/helper.lua).
local Zones = {}
ns.Zones = Zones

-- Effective skill this far under the zone base still has a catch chance.
local NEED_BELOW_BASE = 4

function Zones.LevelColor(min, max, playerLevel)
  local gap = min - playerLevel
  if max <= playerLevel - 10 then
    return "grey"
  elseif gap >= 5 then
    return "red"
  elseif gap >= 3 then
    return "orange"
  elseif gap >= -2 then
    return "yellow"
  end
  return "green"
end

local function addGather(rows, ctx, uiMapID, kind, table_, skill)
  if not skill then
    return 0
  end
  local counts = ctx.nodeCounts(uiMapID, kind)
  if not counts then
    return 0
  end
  local total = 0
  for nodeID, count in pairs(counts) do
    local node = table_[nodeID]
    if node and node.skill <= skill and count > 0 then
      local price = ctx.price(node.itemID)
      local value = price and price * count or 0
      rows[#rows + 1] = {
        kind = kind, name = node.name, itemID = node.itemID, nodes = count, price = price, value = value,
      }
      total = total + value
    end
  end
  return total
end

local function buildFishing(ctx, uiMapID, cycleSeconds)
  local waters, base = ctx.fish[uiMapID], ctx.fishBase[uiMapID]
  if not ctx.player.skills.fishing or not waters or not base then
    return nil, 0
  end
  local effective = ns.Lure.Effective(ctx.player, ctx.lures)
  local chance = ns.Fish.CatchChance(effective, base)
  local fishing = {
    chance = chance, canFish = chance > 0, effective = effective, base = base,
    need = base - NEED_BELOW_BASE, cycleSeconds = cycleSeconds, waters = {},
  }
  local best = 0
  local bites
  if ctx.clock then
    local times, rules = ctx.fishTimes or {}, ctx.fishRules or {}
    bites = function(row)
      local name = row.itemID and times[row.itemID]
      return ns.Fish.Bites(name and rules[name], ctx.clock)
    end
  end
  for _, water in ipairs(waters) do
    local rows = ns.Fish.Resolve(water.rows, bites)
    for _, row in ipairs(rows) do
      row.price = row.itemID and ctx.price(row.itemID)
      row.pct = nil
    end
    local value, pricedShare = ns.Fish.WaterValue(rows, ctx.price, chance)
    fishing.waters[#fishing.waters + 1] = {
      name = water.name, value = value, perHour = ns.Fish.PerHour(value, cycleSeconds),
      pricedShare = pricedShare, rows = rows,
    }
    if value > best then
      best = value
    end
  end
  return fishing, best
end

function Zones.Build(ctx)
  local player = ctx.player
  -- ctx.cycleSeconds: seconds per cast; FishMate's default when missing.
  -- ctx.clock: { hour, month, day } server time, or nil to average over the day.
  -- ctx.fishTimes: itemID -> rule name, ctx.fishRules: name -> rule (Static FISH_TIMES, FISH_BITE_RULES).
  local cycleSeconds = ctx.cycleSeconds or ns.Fish.CycleSeconds(nil)
  local list = {}
  for uiMapID, zone in pairs(ctx.zones) do
    local gather = {}
    local gatherValue = addGather(gather, ctx, uiMapID, "herb", ctx.herbs, player.skills.herbalism)
      + addGather(gather, ctx, uiMapID, "ore", ctx.ores, player.skills.mining)
    table.sort(gather, function(a, b)
      if a.value ~= b.value then
        return a.value > b.value
      end
      return a.name < b.name
    end)
    local fishing, fishValue = buildFishing(ctx, uiMapID, cycleSeconds)
    if #gather > 0 or fishing then
      list[#list + 1] = {
        uiMapID = uiMapID, name = zone.name, min = zone.min, max = zone.max,
        color = Zones.LevelColor(zone.min, zone.max, player.level),
        pvp = zone.faction ~= "sanctuary" and (zone.faction == "contested" or zone.faction ~= player.faction),
        gatherValue = gatherValue, fishValue = fishValue, fishPerHour = ns.Fish.PerHour(fishValue, cycleSeconds),
        gather = gather, fishing = fishing,
      }
    end
  end
  return list
end

-- Sorts in place. mode "gather" or "fish"; highest value first, then name.
function Zones.Sort(list, mode)
  local key = mode == "fish" and "fishValue" or "gatherValue"
  table.sort(list, function(a, b)
    if a[key] ~= b[key] then
      return a[key] > b[key]
    end
    return a.name < b.name
  end)
  return list
end
