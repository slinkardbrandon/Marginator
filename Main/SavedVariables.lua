local _, ns = ...

local Main = ns.Main

local DEFAULTS = {
  thinMargin = 0.05,
  -- A known sale rate under this marks a recipe as a slow seller.
  slowSaleRate = 0.4,
  -- A listing up to this share above its usual price sells at the listing.
  spikeLimit = 0.5,
  sortDescending = true,
  -- Read by versions before the hub. Kept so going back to one still works.
  overlayShown = false,
  -- The player has not turned the tracker off.
  queueShown = true,
  fontSize = 14,
}
-- Bumped when saved layout keys change meaning.
local LAYOUT_VERSION = 2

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
  -- Auction logs, keyed by character.
  MarginatorDB.auctionLogs = MarginatorDB.auctionLogs or {}
  -- Craft today's strategy: a preset key and the dials changed from it
  -- (Core/Strategy/Presets.lua).
  if type(MarginatorDB.strategy) ~= "table" then
    MarginatorDB.strategy = { preset = "classic", dials = {} }
  end
  MarginatorDB.strategy.preset = MarginatorDB.strategy.preset or "classic"
  if type(MarginatorDB.strategy.dials) ~= "table" then
    MarginatorDB.strategy.dials = {}
  end
  -- The recipe panel beside the profession window, until its x is clicked.
  if MarginatorDB.recipePanelShown == nil then
    MarginatorDB.recipePanelShown = true
  end
  -- Recipe snapshots, keyed by character, then profession.
  MarginatorDB.snapshots = MarginatorDB.snapshots or {}
  ns.Snapshot.DropNoProfession(MarginatorDB.snapshots)
  -- The hub's size, position and choices. Its x, y, width and height stay
  -- nil until the player moves or resizes it.
  local hub = MarginatorDB.hub or {}
  MarginatorDB.hub = hub
  hub.railExpanded = hub.railExpanded == true
  hub.tab = ns.Hub.Tab(hub.tab)
  hub.tsmHintShown = hub.tsmHintShown == true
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

Main.initSavedVariables = initSavedVariables
Main.migrateLayout = migrateLayout
