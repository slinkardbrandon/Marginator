local ADDON, ns = ...

-- Profession window, bag, bank and money events.
local Main = ns.Main
local handlers = Main.handlers
local chat = ns.Style.Chat

-- The profession window may show or hide a moment after its event.
local QUEUE_REFRESH_DELAY = 0.1

-- Blizzard's profession UI loads on demand, so this runs once it exists.
local function initUI()
  if Main.uiReady or not ns.Integrations.Blizzard.CraftingPage() then
    return
  end
  Main.uiReady = true
  ns.Debug.Log("ui init, CraftingPage", tostring(ns.Integrations.Blizzard.CraftingPage()))
  ns.Hub.InitTakeover()
  if ns.RowTint then
    ns.RowTint.Init()
  end
end

local function refreshQueue()
  ns.Batch.Refresh()
  ns.Hub.RefreshRecipe()
  -- "Can make" counts the bags.
  ns.Panel.RenderSearch()
end

local function refreshQueueTwice()
  ns.Batch.Refresh()
  C_Timer.After(QUEUE_REFRESH_DELAY, ns.Batch.Refresh)
end

function handlers.ADDON_LOADED(name)
  if name == ADDON then
    -- The .toc loads adapters by game type. If none matched this client,
    -- say so once. The fallbacks in Integrations/Init.lua then show prices as unknown.
    if not rawget(ns.Integrations.Auctionator, "AuctionPrice") then
      chat("no integration loaded for this game client.")
    end
    Main.initSavedVariables()
    Main.migrateLayout()
    ns.CraftLog.Prune(ns.GetCraftLog(), time())
    ns.Prices.OnUpdate(ns.RequestPriceRefresh)
    ns.Batch.Init()
    ns.Hub.Init()
    ns.Tracker.Init()
    ns.AuctionEvents.OnAddonLoaded()
  end
  if MarginatorDB then
    initUI()
  end
end

function handlers.TRADE_SKILL_SHOW()
  initUI()
  ns.Hub.ProfessionShown()
  ns.Snapshot.CaptureSoon()
  ns.RequestRefresh()
  refreshQueueTwice()
end

function handlers.TRADE_SKILL_LIST_UPDATE()
  initUI()
  ns.Hub.Sync()
  ns.Snapshot.CaptureSoon()
  ns.RequestRefresh()
end

function handlers.TRADE_SKILL_DATA_SOURCE_CHANGED()
  ns.Snapshot.CaptureSoon()
end

-- Learned with the window closed too, from a recipe item. The first
-- argument is the recipe ID on retail; anything else is ignored.
function handlers.NEW_RECIPE_LEARNED(recipeID)
  if type(recipeID) == "number" then
    ns.Snapshot.MarkLearned(ns.Snapshot.All(), recipeID)
  end
  ns.Snapshot.CaptureSoon()
  ns.RequestRefresh()
end

function handlers.TRADE_SKILL_CLOSE()
  ns.Hub.ProfessionClosed()
  refreshQueueTwice()
end

function handlers.PLAYER_REGEN_DISABLED()
  ns.Hub.CombatStarted()
end

function handlers.PLAYER_REGEN_ENABLED()
  ns.Hub.CombatEnded()
end

-- Only the queue's "have / buy / craft" state and the recipe pane depend on
-- these.
handlers.BAG_UPDATE_DELAYED = refreshQueue
handlers.BANKFRAME_OPENED = refreshQueue
handlers.BANKFRAME_CLOSED = refreshQueue
-- Picks are capped by gold on hand.
function handlers.PLAYER_MONEY()
  ns.AuctionEvents.OnMoney()
  ns.RequestRefresh()
end
