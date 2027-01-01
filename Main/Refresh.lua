local _, ns = ...

local MAX_DEPTH = 5
local REFRESH_DELAY = 0.2

local refreshPending = false
local priceRefreshPending = false

-- Ranks the open profession's live recipes, or every profession's snapshot
-- (Core/Hub.lua, Hub.Scope).
function ns.Refresh()
  local scope = ns.Panel.Scope()
  local snapshots = ns.Snapshot.All()
  local recipes, recipesByOutput, recipesByOutputFor
  if scope == "profession" then
    recipes = ns.Recipes.Read()
    recipesByOutput = ns.Recipes.IndexByOutput(recipes)
  else
    recipes, recipesByOutputFor = ns.Snapshot.Merge(snapshots)
    -- Live state never goes in a snapshot. Reads false if the client can't
    -- say without the window; hasCooldown still caps the quantity.
    for _, recipe in ipairs(recipes) do
      recipe.onCooldown = ns.Recipes.IsOnCooldown(recipe.id)
    end
  end
  local ctx = {
    getAuctionPrice = ns.Prices.GetAuctionPrice,
    getVendorPrice = ns.Prices.GetVendorPrice,
    getSale = ns.Market.Sale,
    getSaleRate = ns.SaleRate.Get,
    recipesByOutput = recipesByOutput,
    recipesByOutputFor = recipesByOutputFor,
    afterCut = ns.Prices.AfterCut(),
    thinMargin = MarginatorDB.thinMargin,
    slowSaleRate = MarginatorDB.slowSaleRate,
    maxDepth = MAX_DEPTH,
    getMarket = ns.Market.GetForPicks,
    getRecentPrice = ns.Market.Recent,
    dismissed = ns.pickEdits.dismissed,
    overrides = ns.pickEdits.overrides,
    money = ns.Integrations.Blizzard.Money(),
    cooldowns = ns.cooldowns,
    -- The Craft today strategy (Core/Strategy/), from the saved preset and dials.
    strategy = ns.Strategy.Resolve(MarginatorDB.strategy),
    getCastTime = ns.Recipes.CastTime,
  }
  local results = ns.Profit.EvaluateAll(recipes, ctx)
  local view = { scope = scope }
  if scope == "all" then
    view.status = ns.Snapshot.Status(snapshots, ns.Snapshot.KnownProfessions(), time())
    view.emptyReason = ns.Snapshot.EmptyReason(results, view.status)
  end
  ns.Panel.SetResults(results, ns.Picks.Select(results, ctx), ctx, view)
  -- The tint marks Blizzard's own list, which is the open profession's.
  if ns.RowTint and scope == "profession" then
    ns.RowTint.SetResults(results)
  end

  -- Learn tab: always from snapshots, the open profession's or every one.
  -- Make-vs-buy uses this character's learned recipes of the same
  -- profession, in both scopes.
  local professionID = scope == "profession" and ns.Recipes.OpenProfession() or nil
  local _, learnedFor = ns.Snapshot.Merge(snapshots)
  local learnCtx = {}
  for key, value in pairs(ctx) do
    learnCtx[key] = value
  end
  learnCtx.recipesByOutputFor = learnedFor
  learnCtx.recipeMap = ns.RECIPE_MAP
  -- Rivals for cooldown recipes. Groups never span professions, so the
  -- scope's learned results hold any rival.
  learnCtx.knownResults = results
  local hasSnapshot
  if scope == "profession" then
    hasSnapshot = professionID ~= nil and snapshots[professionID] ~= nil
  else
    hasSnapshot = next(snapshots) ~= nil
  end
  local unlearned = ns.Snapshot.Unlearned(snapshots, professionID)
  ns.Panel.SetLearn(ns.Learn.Build(unlearned, learnCtx), { scope = scope, hasSnapshot = hasSnapshot })
end

-- The only caller of ns.Refresh. Ranking is wasted work with nothing on
-- screen to show it.
local function refreshIfShown()
  if ns.Hub.IsShown() or ns.Integrations.Blizzard.IsShown() then
    ns.Refresh()
  end
end

-- Requests inside the delay are absorbed.
function ns.RequestRefresh()
  if refreshPending then
    return
  end
  refreshPending = true
  C_Timer.After(REFRESH_DELAY, function()
    refreshPending = false
    refreshIfShown()
  end)
end

-- After the Craft today strategy changes, from the Settings page or a slash
-- command.
function ns.StrategyChanged()
  ns.SettingsPage.Refresh()
  ns.RequestRefresh()
end

-- After prices change: every screen that shows one. It keeps its own flag, or
-- a waiting RequestRefresh would swallow it and leave the others stale.
function ns.RequestPriceRefresh()
  if priceRefreshPending then
    return
  end
  priceRefreshPending = true
  C_Timer.After(REFRESH_DELAY, function()
    priceRefreshPending = false
    refreshIfShown()
    ns.CraftLogList.Refresh()
    -- Also refreshes the tracker.
    ns.Batch.Refresh()
  end)
end
