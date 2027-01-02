-- Test helper: loads the addon the way WoW does. It walks Marginator.toc
-- and the folder manifests in order, honors load conditions, and passes the
-- addon name and a shared namespace table to each file as varargs.
local helper = {}

local ADDON = "Marginator"

local function dirname(path)
  return path:match("^(.*)/[^/]*$") or "."
end

local function join(folder, relative)
  relative = relative:gsub("\\", "/")
  if folder == "." then
    return relative
  end
  return folder .. "/" .. relative
end

local function readAll(path)
  local file = assert(io.open(path, "r"))
  local text = file:read("*a")
  file:close()
  return text
end

local function splitList(text)
  local list = {}
  for item in text:gmatch("[^,%s]+") do
    list[#list + 1] = item
  end
  return list
end

-- Load lines of a .toc, in order: { path, allow = list|nil, exclude = list|nil }.
-- Paths are relative to the repo root, with forward slashes.
function helper.readToc(tocPath)
  local folder = dirname(tocPath)
  local lines = {}
  for line in readAll(tocPath):gmatch("[^\r\n]+") do
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local path = line:match("^([^%[]-)%s*%[") or line
      local entry = { path = join(folder, path) }
      for tag, list in line:gmatch("%[(%a+LoadGameType)%s+([^%]]*)%]") do
        if tag == "AllowLoadGameType" then
          entry.allow = splitList(list)
        elseif tag == "ExcludeLoadGameType" then
          entry.exclude = splitList(list)
        end
      end
      entry.firstSegment = path:gsub("\\", "/"):match("^[^/]+")
      lines[#lines + 1] = entry
    end
  end
  return lines
end

-- A manifest's lines, in order: { kind = "Script"|"Include", path }.
function helper.readManifest(manifestPath)
  local folder = dirname(manifestPath)
  local entries = {}
  for kind, file in readAll(manifestPath):gmatch("<(%a+)%s+file%s*=%s*\"([^\"]+)\"") do
    if kind == "Script" or kind == "Include" then
      entries[#entries + 1] = { kind = kind, path = join(folder, file) }
    end
  end
  return entries
end

local function contains(list, value)
  for _, item in ipairs(list or {}) do
    if item == value then
      return true
    end
  end
  return false
end

local function loadPath(path, ns)
  if path:match("%.xml$") then
    for _, entry in ipairs(helper.readManifest(path)) do
      loadPath(entry.path, ns)
    end
  else
    assert(loadfile(path))(ADDON, ns)
  end
end

-- opts: toc (default "Marginator.toc"), gameType (default "camelot"),
-- skip (default { "UI", "Main" }): toc lines whose first path segment
-- is listed are not loaded. Returns a fresh namespace.
function helper.loadAddon(opts)
  opts = opts or {}
  local gameType = opts.gameType or "camelot"
  local skip = opts.skip or { "UI", "Main" }
  local ns = {}
  for _, line in ipairs(helper.readToc(opts.toc or "Marginator.toc")) do
    local allowed = (line.allow == nil or contains(line.allow, gameType))
      and not contains(line.exclude, gameType)
    if allowed and not contains(skip, line.firstSegment) then
      loadPath(line.path, ns)
    end
  end
  return ns
end

-- Static and Core only: the pure files the unit specs exercise.
function helper.load()
  return helper.loadAddon({ skip = { "Integrations", "Data", "UI", "Main" } })
end

-- The real sale price rule, loaded once: helper.ctx gets no namespace.
local sell
local function priceSell(...)
  sell = sell or helper.load().Price.Sell
  return sell(...)
end

-- overrides: { auction = {[itemID]=copper}, vendor = {...}, saleRate = {...},
--              usual = {[itemID]=copper}, usualSource, spikeLimit,
--              recent = {[itemID]=copper},
--              recipes = { Recipe, ... }, afterCut, thinMargin, maxDepth,
--              dismissed = {[recipeID]=true}, overrides = {[recipeID]=quantity},
--              cooldowns = {[recipeID]={group, seconds}},
--              market = {[itemID]={ soldPerDay, available, own }},
--              strategy = Strategy.Resolve(...), castMs = {[recipeID]=ms} }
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
    getSale = function(itemID)
      local usual = (overrides.usual or {})[itemID]
      return priceSell(auction[itemID], usual, usual and (overrides.usualSource or "market"),
        overrides.spikeLimit, (overrides.recent or {})[itemID])
    end,
    marketShare = overrides.marketShare,
    floodDays = overrides.floodDays,
    maxQuantity = overrides.maxQuantity,
    maxPicks = overrides.maxPicks,
    dismissed = overrides.dismissed,
    overrides = overrides.overrides,
    money = overrides.money,
    cooldowns = overrides.cooldowns,
    strategy = overrides.strategy,
    getCastTime = overrides.castMs and function(recipeID) return overrides.castMs[recipeID] end,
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
