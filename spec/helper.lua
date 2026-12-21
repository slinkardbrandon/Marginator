-- Test helper: loads the pure-Lua Core files the way WoW does, by passing
-- the addon name and a shared namespace table as varargs.
local helper = {}

local CORE_FILES = {
  "Core/Price.lua", "Core/Sourcing.lua", "Core/Profit.lua", "Core/Rank.lua", "Core/Cooldown.lua", "Core/Picks.lua",
  "Core/Freshness.lua",
  "Core/Shopping.lua",
  "Core/Queue.lua", "Core/CraftLog.lua", "Core/Overlay.lua", "Core/CraftTime.lua", "Core/Snapshot.lua",
  "Core/Learn.lua", "Core/Trend.lua",
}

function helper.load()
  local ns = {}
  for _, path in ipairs(CORE_FILES) do
    assert(loadfile(path))("Marginator", ns)
  end
  return ns
end

-- overrides: { auction = {[itemID]=copper}, vendor = {...}, saleRate = {...},
--              usual = {[itemID]=copper}, usualSource,
--              recipes = { Recipe, ... }, afterCut, thinMargin, maxDepth,
--              dismissed = {[recipeID]=true}, overrides = {[recipeID]=quantity},
--              cooldowns = {[recipeID]={group, seconds}} }
function helper.ctx(overrides)
  overrides = overrides or {}
  local auction = overrides.auction or {}
  local vendor = overrides.vendor or {}
  local saleRate = overrides.saleRate or {}

  local recipesByOutput = {}
  for _, recipe in ipairs(overrides.recipes or {}) do
    recipesByOutput[recipe.outputItemID] = recipe
  end

  return {
    getAuctionPrice = function(itemID) return auction[itemID] end,
    getVendorPrice = function(itemID) return vendor[itemID] end,
    getSaleRate = function(itemID) return saleRate[itemID] end,
    recipesByOutput = recipesByOutput,
    afterCut = overrides.afterCut or 0.95,
    thinMargin = overrides.thinMargin or 0.05,
    maxDepth = overrides.maxDepth or 5,
    slowSaleRate = overrides.slowSaleRate or 0.4,
    getMarket = function(itemID) return (overrides.market or {})[itemID] end,
    getRecentPrice = function(itemID) return (overrides.recent or {})[itemID] end,
    getUsualPrice = function(itemID)
      local u = (overrides.usual or {})[itemID]
      return u, u and (overrides.usualSource or "market")
    end,
    marketShare = overrides.marketShare,
    floodDays = overrides.floodDays,
    maxQuantity = overrides.maxQuantity,
    maxPicks = overrides.maxPicks,
    dismissed = overrides.dismissed,
    overrides = overrides.overrides,
    money = overrides.money,
    spikeLimit = overrides.spikeLimit,
    vendorPremium = overrides.vendorPremium,
    cooldowns = overrides.cooldowns,
  }
end

-- reagents: list of { itemID, quantity } pairs, e.g. { { 2, 1 }, { 3, 4 } }
function helper.recipe(outputItemID, reagents, yield, name)
  local list = {}
  for i, pair in ipairs(reagents or {}) do
    list[i] = { itemID = pair[1], quantity = pair[2] }
  end
  return {
    id = outputItemID,
    name = name or ("Recipe " .. outputItemID),
    outputItemID = outputItemID,
    yield = yield or 1,
    reagents = list,
    onCooldown = false,
    hasCooldown = false,
  }
end

local FARMINATOR_CORE_FILES = {
  "Farminator/Core/Fish.lua", "Farminator/Core/Lure.lua", "Farminator/Core/Zones.lua",
}

function helper.loadFarminator()
  local ns = {}
  for _, path in ipairs(FARMINATOR_CORE_FILES) do
    assert(loadfile(path))("Farminator", ns)
  end
  return ns
end

local FARMINATOR_STATIC_FILES = {
  "Farminator/Static/Herbs.lua", "Farminator/Static/Ores.lua", "Farminator/Static/Lures.lua",
  "Farminator/Static/Fish.lua", "Farminator/Static/Zones.lua",
}

-- The shipped Farminator data tables (ns.HERBS, ns.FISH, ...), for data checks.
function helper.loadFarminatorStatic()
  local ns = {}
  for _, path in ipairs(FARMINATOR_STATIC_FILES) do
    assert(loadfile(path))("Farminator", ns)
  end
  return ns
end

local function pick(value, default)
  if value == nil then
    return default
  end
  return value
end

-- Farminator ctx. overrides: { level, faction, skills, skillModifier, lureActive,
--   bagCounts, nodes = {[uiMapID]={herb={[nodeID]=count}, ore={...}}}, nodeCounts,
--   prices = {[itemID]=copper}, herbs, ores, lures, fish, fishBase, fishTimes, fishRules, clock, zones }
function helper.farmCtx(overrides)
  overrides = overrides or {}
  local prices = overrides.prices or {}
  local nodes = overrides.nodes or {}
  return {
    player = {
      level = overrides.level or 41,
      faction = overrides.faction or "alliance",
      skills = overrides.skills or { herbalism = 250, fishing = 265 },
      lureActive = pick(overrides.lureActive, false),
      skillModifier = overrides.skillModifier or 0,
      bagCounts = overrides.bagCounts or {},
    },
    nodeCounts = overrides.nodeCounts or function(uiMapID, kind)
      local zone = nodes[uiMapID]
      return zone and zone[kind]
    end,
    price = function(itemID) return prices[itemID] end,
    herbs = overrides.herbs or {
      [418] = { itemID = 8831, skill = 210, name = "Purple Lotus" },
      [419] = { itemID = 8838, skill = 230, name = "Sungrass" },
      [431] = { itemID = 13468, skill = 300, name = "Black Lotus" },
    },
    ores = overrides.ores or {
      [210] = { itemID = 7911, skill = 230, name = "Truesilver Deposit" },
    },
    lures = overrides.lures or {
      [6533] = { bonus = 100, minSkill = 100 },
      [6532] = { bonus = 75, minSkill = 100 },
    },
    fish = overrides.fish or {},
    fishBase = overrides.fishBase or {},
    fishTimes = overrides.fishTimes,
    fishRules = overrides.fishRules,
    clock = overrides.clock,
    zones = overrides.zones or {
      [1448] = { name = "Felwood", min = 48, max = 55, faction = "contested" },
      [1444] = { name = "Feralas", min = 40, max = 50, faction = "contested" },
      [1429] = { name = "Elwynn Forest", min = 1, max = 10, faction = "alliance" },
      [1411] = { name = "Durotar", min = 1, max = 10, faction = "horde" },
    },
  }
end

return helper
