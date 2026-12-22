local _, ns = ...

local Main = ns.Main

local MAX_DEPTH = 5
local REFRESH_DELAY = 0.2

local refreshPending = false

-- Ranks what the overlay's page shows: the crafting page's live recipes, or
-- on the book page every profession's snapshot.
function ns.Refresh()
  local scope = ns.Panel.Scope()
  if not scope then
    return
  end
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
    getSaleRate = ns.SaleRate.Get,
    recipesByOutput = recipesByOutput,
    recipesByOutputFor = recipesByOutputFor,
    afterCut = ns.Prices.AfterCut(),
    thinMargin = MarginatorDB.thinMargin,
    slowSaleRate = MarginatorDB.slowSaleRate,
    spikeLimit = MarginatorDB.spikeLimit,
    maxDepth = MAX_DEPTH,
    getMarket = ns.Market.GetForPicks,
    getUsualPrice = ns.Market.Usual,
    getRecentPrice = ns.Market.Recent,
    dismissed = ns.pickEdits.dismissed,
    overrides = ns.pickEdits.overrides,
    money = ns.Integrations.Blizzard.Money(),
    cooldowns = ns.cooldowns,
  }
  local results = ns.Profit.EvaluateAll(recipes, ctx)
  local view = { scope = scope }
  if scope == "all" then
    view.status = ns.Snapshot.Status(snapshots, ns.Snapshot.KnownProfessions(), time())
    view.emptyReason = ns.Snapshot.EmptyReason(results, view.status)
  end
  ns.Panel.SetResults(results, ns.Picks.Select(results, ctx), ctx, view)
  -- The tint marks Blizzard's own list, which is the crafting page's.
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

-- The only caller of ns.Refresh. Requests inside the delay are absorbed.
function ns.RequestRefresh()
  if refreshPending then
    return
  end
  refreshPending = true
  C_Timer.After(REFRESH_DELAY, function()
    refreshPending = false
    if not Main.uiReady or not ns.Integrations.Blizzard.IsShown() then
      return
    end
    ns.Refresh()
  end)
end
