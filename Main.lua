local ADDON, ns = ...

local DEFAULTS = {
  thinMargin = 0.05,
  -- A known sale rate under this marks a recipe as a slow seller.
  slowSaleRate = 0.4,
  -- A listing up to this share above its usual price sells at the listing.
  spikeLimit = 0.5,
  -- Share above the vendor price worth paying at the auction house to skip
  -- the vendor run. 0 buys at auction only when it undercuts the vendor.
  vendorPremium = 0,
  sortDescending = true,
  -- The player last left the overlay open. Only used to restore it.
  overlayShown = false,
  -- The player has not turned the tracker off.
  queueShown = true,
  fontSize = 14,
}
-- Bumped when saved layout keys change meaning.
local LAYOUT_VERSION = 2
local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 24
local MAX_DEPTH = 5
local REFRESH_DELAY = 0.2
-- The profession window may show or hide a moment after its event.
local QUEUE_REFRESH_DELAY = 0.1
local USAGE = "Marginator: usage: /marginator, /marginator queue, /marginator thin <0-100>, "
  .. "/marginator slow <0-100>, /marginator spike <0-1000>, /marginator skiprun <0-100>, "
  .. "/marginator font <8-24>, "
  .. "/marginator log, /marginator panel, /marginator debug, or /marginator diag"

local uiReady = false
local refreshPending = false

local chat = ns.Style.Chat

-- Cooldown groups and lengths: the generated table with hand corrections.
-- The Static files load before this one.
ns.cooldowns = ns.Cooldown.Merge(ns.COOLDOWNS, ns.COOLDOWN_OVERRIDES)

-- "Craft today" edits for this session only. Never saved, so /reload or
-- logout clears them. ns.Refresh hands these same tables to Picks.Select.
ns.pickEdits = {
  dismissed = {}, -- [recipeID] = true
  overrides = {}, -- [recipeID] = integer 1..999
}

-- Queues and snapshots are saved per character: bags, bank, mailbox and
-- recipes are per character. Computed on each call, not cached at load.
function ns.CharKey()
  return UnitName("player") .. "-" .. GetRealmName()
end
local queueKey = ns.CharKey

-- This character's queue, or nil. A stored queue from another version, or
-- one with no items, is deleted.
function ns.GetQueue()
  local key = queueKey()
  local queue = MarginatorDB.queues[key]
  if not queue then
    return nil
  end
  if queue.version ~= ns.Queue.VERSION or not queue.items or #queue.items == 0 then
    MarginatorDB.queues[key] = nil
    return nil
  end
  return queue
end

-- Stores this character's queue. Nil, or a queue with no items, deletes it.
function ns.SetQueue(queue)
  if queue and #queue.items == 0 then
    queue = nil
  end
  MarginatorDB.queues[queueKey()] = queue
end

-- This character's craft log, newest first (Core/CraftLog.lua).
function ns.GetCraftLog()
  local key = ns.CharKey()
  local log = MarginatorDB.craftLogs[key]
  if not log then
    log = {}
    MarginatorDB.craftLogs[key] = log
  end
  return log
end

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
    isAlwaysStocked = ns.Prices.IsAlwaysStocked,
    getSaleRate = ns.SaleRate.Get,
    recipesByOutput = recipesByOutput,
    recipesByOutputFor = recipesByOutputFor,
    afterCut = ns.Prices.AfterCut(),
    thinMargin = MarginatorDB.thinMargin,
    slowSaleRate = MarginatorDB.slowSaleRate,
    spikeLimit = MarginatorDB.spikeLimit,
    vendorPremium = MarginatorDB.vendorPremium,
    maxDepth = MAX_DEPTH,
    getMarket = ns.Market.GetForPicks,
    getUsualPrice = ns.Market.Usual,
    getRecentPrice = ns.Market.Recent,
    dismissed = ns.pickEdits.dismissed,
    overrides = ns.pickEdits.overrides,
    money = GetMoney and GetMoney() or nil,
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
    if not uiReady or not ProfessionsFrame or not ProfessionsFrame:IsShown() then
      return
    end
    ns.Refresh()
  end)
end

-- The profession UI loads on demand, so this runs once it exists.
local function initUI()
  if uiReady or not ProfessionsFrame or not ProfessionsFrame.CraftingPage then
    return
  end
  uiReady = true
  ns.Debug.Log("ui init, CraftingPage", tostring(ProfessionsFrame.CraftingPage))
  ns.Panel.Init()
  ns.SideTab.Init()
  if ns.RowTint then
    ns.RowTint.Init()
  end
end

local function initSavedVariables()
  MarginatorDB = MarginatorDB or {}
  for key, value in pairs(DEFAULTS) do
    if MarginatorDB[key] == nil then
      MarginatorDB[key] = value
    end
  end
  -- Recipe IDs seen on cooldown, so they stay flagged once the cooldown ends.
  MarginatorDB.cooldownRecipes = MarginatorDB.cooldownRecipes or {}
  -- Build queues, keyed by character.
  MarginatorDB.queues = MarginatorDB.queues or {}
  -- Craft logs, keyed by character.
  MarginatorDB.craftLogs = MarginatorDB.craftLogs or {}
  -- The recipe panel beside the profession window, until its x is clicked.
  if MarginatorDB.recipePanelShown == nil then
    MarginatorDB.recipePanelShown = true
  end
  -- Recipe snapshots, keyed by character, then profession.
  MarginatorDB.snapshots = MarginatorDB.snapshots or {}
  -- Learn tab: whether "Hidden (N)" is open, and the sort.
  if MarginatorDB.learnHiddenOpen == nil then
    MarginatorDB.learnHiddenOpen = false
  end
  MarginatorDB.learnSort = MarginatorDB.learnSort or { key = "payoff", ascending = true }
end

-- Layout 2: the overlay replaced the docked panel and the queue window.
local function migrateLayout()
  if MarginatorDB.layoutVersion == LAYOUT_VERSION then
    return
  end
  MarginatorDB.shown = nil
  MarginatorDB.position = nil
  MarginatorDB.offsetX = nil
  MarginatorDB.queueShown = true
  MarginatorDB.layoutVersion = LAYOUT_VERSION
end

local function refreshQueue()
  ns.Batch.Refresh()
end

local function refreshQueueTwice()
  ns.Batch.Refresh()
  C_Timer.After(QUEUE_REFRESH_DELAY, ns.Batch.Refresh)
end

-- One handler per event, so no event falls through to another's work.
local handlers = {}

function handlers.ADDON_LOADED(name)
  if name == ADDON then
    initSavedVariables()
    migrateLayout()
    ns.CraftLog.Prune(ns.GetCraftLog(), time())
    ns.Prices.OnUpdate(ns.RequestRefresh)
    ns.Batch.Init()
    ns.Tracker.Init()
  end
  if MarginatorDB then
    initUI()
  end
end

function handlers.TRADE_SKILL_SHOW()
  initUI()
  ns.Snapshot.CaptureSoon()
  ns.RequestRefresh()
  refreshQueueTwice()
end

function handlers.TRADE_SKILL_LIST_UPDATE()
  initUI()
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

handlers.TRADE_SKILL_CLOSE = refreshQueueTwice

-- Only the queue's "have / buy / craft" state depends on these.
handlers.BAG_UPDATE_DELAYED = refreshQueue
handlers.BANKFRAME_OPENED = refreshQueue
handlers.BANKFRAME_CLOSED = refreshQueue
-- Picks are capped by gold on hand.
handlers.PLAYER_MONEY = ns.RequestRefresh

-- Logs a craft at today's reagent cost. The event fires for every spell the
-- player casts, so only a recipe in the current results counts.
local function logCraft(spellID)
  local result = ns.Panel.ResultFor(spellID)
  if not result then
    return
  end
  local recipe = result.recipe
  ns.CraftLog.Record(ns.GetCraftLog(), {
    recipeID = spellID,
    itemID = recipe.outputItemID,
    name = recipe.name,
    icon = recipe.icon,
    yield = recipe.yield,
    cost = result.cost,
  }, time())
  if ns.CraftLogWindow then
    ns.CraftLogWindow.Refresh()
  end
end

-- A recipe's ID is the spell ID of its cast, and the event fires once per
-- craft, so each one counts toward the queued recipe's target.
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
  if unit ~= "player" then
    return
  end
  logCraft(spellID)
  -- Parts are not queue items, so the countdown steps before the lookup.
  ns.Batch.OnCraftSucceeded(spellID)
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  if ns.Queue.RecordCraft(queue, spellID) then
    if ns.Queue.IsReady(ns.Queue.Find(queue, spellID)) then
      -- The row moves to "Ready to list".
      ns.Batch.Changed()
    else
      ns.Batch.Refresh()
    end
  end
end

-- A stack that stops early clears the countdown.
function handlers.AUCTION_HOUSE_SHOW()
  ns.CraftLogWindow.OnAuctionHouseShow()
end

function handlers.AUCTION_HOUSE_CLOSED()
  ns.CraftLogWindow.OnAuctionHouseClosed()
end

local function craftStopped(unit, _, spellID)
  if unit ~= "player" then
    return
  end
  ns.Batch.OnCraftStopped(spellID)
end
handlers.UNIT_SPELLCAST_INTERRUPTED = craftStopped
handlers.UNIT_SPELLCAST_FAILED = craftStopped

local events = CreateFrame("Frame")
-- An unknown event name throws on register, so each one is tried on its own.
for _, event in ipairs({
  "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE",
  "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_MONEY",
  "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
}) do
  pcall(events.RegisterEvent, events, event)
end
-- Only the player's own casts matter. Fall back to every unit's if the
-- filtered form is missing; the handler checks the unit either way.
for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
  if not pcall(events.RegisterUnitEvent, events, event, "player") then
    pcall(events.RegisterEvent, events, event)
  end
end

events:SetScript("OnEvent", function(_, event, ...)
  -- Saved variables do not exist until our own ADDON_LOADED.
  if event ~= "ADDON_LOADED" and not MarginatorDB then
    return
  end
  local handler = handlers[event]
  if handler then
    handler(...)
  end
end)

-- Key Bindings > AddOns > Marginator. Bindings.xml calls Marginator_CraftNext.
BINDING_HEADER_MARGINATOR = "Marginator"
BINDING_NAME_MARGINATOR_CRAFT_NEXT = "Craft next (build queue)"
function Marginator_CraftNext()
  ns.Batch.CraftNext()
end

SLASH_MARGINATOR1 = "/marginator"
SlashCmdList["MARGINATOR"] = function(input)
  local message = (input or ""):lower():match("^%s*(.-)%s*$")

  if message == "" then
    if not uiReady or not ns.Panel.Toggle(true) then
      chat("open a profession's recipes first.")
    end
    return
  end

  if message == "debug" then
    ns.Debug.Toggle()
    return
  end

  if message == "diag" then
    ns.Debug.Report(uiReady)
    return
  end

  if message == "log" then
    ns.CraftLogWindow.Toggle()
    return
  end

  if message == "panel" then
    MarginatorDB.recipePanelShown = not MarginatorDB.recipePanelShown
    ns.RecipePanel.Refresh()
    chat(MarginatorDB.recipePanelShown and "recipe panel on." or "recipe panel off.")
    return
  end

  if message == "queue" then
    MarginatorDB.queueShown = not MarginatorDB.queueShown
    ns.Tracker.Refresh()
    local text = MarginatorDB.queueShown and "tracker on." or "tracker off."
    if not ns.Overlay.BatchRunning(ns.GetQueue()) then
      text = text .. " it shows while a batch is running."
    end
    chat(text)
    return
  end

  local command, argument = message:match("^(%a+)%s+(%S+)$")
  local number = tonumber(argument)

  if command == "thin" and number and number >= 0 and number <= 100 then
    MarginatorDB.thinMargin = number / 100
    ns.RequestRefresh()
    chat("thin margin set to " .. number .. "%")
  elseif command == "slow" and number and number >= 0 and number <= 100 then
    MarginatorDB.slowSaleRate = number / 100
    ns.RequestRefresh()
    chat("recipes that sell under " .. number .. "% of the time now count as slow")
  elseif command == "spike" and number and number >= 0 and number <= 1000 then
    MarginatorDB.spikeLimit = number / 100
    ns.RequestRefresh()
    if number == 0 then
      chat("listings above their usual price now sell at the usual price")
    else
      chat("listings up to " .. number .. "% above their usual price now sell at the listing")
    end
  elseif command == "skiprun" and number and number >= 0 and number <= 100 then
    MarginatorDB.vendorPremium = number / 100
    ns.RequestRefresh()
    if number == 0 then
      chat("vendor reagents are bought at the auction house only when it undercuts the vendor")
    else
      chat("vendor reagents are bought at the auction house when within " .. number .. "% of the vendor price")
    end
  elseif command == "font" and number and number >= MIN_FONT_SIZE and number <= MAX_FONT_SIZE then
    MarginatorDB.fontSize = number
    chat("font size set to " .. number .. ". Type /reload to apply it.")
  else
    print(USAGE)
  end
end
