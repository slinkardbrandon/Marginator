-- Test helper: loads the pure-Lua Core files the way WoW does, by passing
-- the addon name and a shared namespace table as varargs.
local helper = {}

local CORE_FILES = {
  "Core/Price.lua", "Core/Profit.lua", "Core/Rank.lua", "Core/Cooldown.lua", "Core/Picks.lua", "Core/Freshness.lua",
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

return helper
