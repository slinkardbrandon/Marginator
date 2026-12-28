local _, ns = ...

-- Craft and auction house events.
local Main = ns.Main
local handlers = Main.handlers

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
  ns.Hub.state.atAuctionHouse = true
  ns.CraftLogWindow.OnAuctionHouseShow()
  -- Auctionator builds its Cancelling tab with the auction house, so this
  -- retries on every visit until the hook is in.
  ns.Integrations.Auctionator.HookCancellingTotals()
  ns.Hub.RefreshRecipe()
end

function handlers.AUCTION_HOUSE_CLOSED()
  ns.Hub.state.atAuctionHouse = false
  ns.CraftLogWindow.OnAuctionHouseClosed()
  ns.Hub.RefreshRecipe()
end

local function craftStopped(unit, _, spellID)
  if unit ~= "player" then
    return
  end
  ns.Batch.OnCraftStopped(spellID)
end
handlers.UNIT_SPELLCAST_INTERRUPTED = craftStopped
handlers.UNIT_SPELLCAST_FAILED = craftStopped
