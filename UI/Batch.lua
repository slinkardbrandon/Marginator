local _, ns = ...

-- The build queue's state and actions, shared by every place that shows it:
-- the overlay's Queue tab and the tracker. Each of those is a QueueView
-- registered here; this file owns no frames of its own.
local Batch = {}
ns.Batch = Batch

local Style = ns.Style
local COLORS = Style.COLORS
local CraftTime = ns.CraftTime

local REFRESH_SECONDS = 5

-- QueueView instances, in registration order.
local views = {}

-- Read once at Init. Changing it needs a /reload.
local fontSize

-- The stack started by the last Craft click or key press, and its ticker.
local countdown
local countdownName
local countdownTicker
local idleTicks = 0

local function nowMs()
  return GetTime() * 1000
end

---------------------------------------------------------------------------
-- Item state
---------------------------------------------------------------------------

-- One item's errands, judged alone: its ToBuy entries and its parts.
function Batch.EntriesFor(item)
  local requirements, parts = ns.Queue.ItemRequirements(item, ns.Cart.Owned)
  return ns.Shopping.ToBuy(requirements, ns.Cart.Owned, ns.Cart.InBags), parts
end

-- The whole queue's errands, with owned parts shared out in queue order.
function Batch.QueueEntries(queue)
  return ns.Shopping.ToBuy(ns.Queue.Requirements(queue, ns.Cart.Owned), ns.Cart.Owned, ns.Cart.InBags)
end

-- A ready item at today's sell price, against its frozen spend.
-- Returns the Queue.ListingCheck result and the Price.Sell sale.
function Batch.ListingCheck(item)
  local sale = ns.Price.Sell(ns.Prices.GetAuctionPrice(item.outputItemID), ns.Market.Usual(item.outputItemID))
  return ns.Queue.ListingCheck(item, sale, ns.Prices.AfterCut(), MarginatorDB.thinMargin), sale
end

-- "+12% (18%)": the margin now, with the planned margin in brackets.
local function marginText(check)
  if check.margin == nil then
    return "?"
  end
  local text = Style.SignedPercent(check.margin)
  if check.plannedMargin ~= nil then
    text = text .. " (" .. Style.SignedPercent(check.plannedMargin) .. ")"
  end
  return text
end

-- The state cell of a ready item: its margin, green, or orange with a
-- warning icon when it needs a double-check. Returns text, color.
local function readyState(item)
  local check = Batch.ListingCheck(item)
  if #check.reasons > 0 then
    return Style.InlineIcon(Style.WARNING_ICON, fontSize) .. marginText(check), COLORS.WARNING
  end
  if check.margin == nil then
    return Style.InlineIcon(Style.DONE_ICON, fontSize) .. "?", COLORS.GREY
  end
  return Style.InlineIcon(Style.DONE_ICON, fontSize) .. marginText(check), COLORS.GOOD
end

-- Where an item stands. Returns kind, text, craftCount, detail, color.
-- `craftCount` is only set for kind "craft"; `detail` is what a "blocked"
-- item needs nearby; `color` is only set for kind "ready".
function Batch.StateOf(item)
  if ns.Queue.IsReady(item) then
    local text, color = readyState(item)
    return "ready", text, nil, nil, color
  end

  local craftable = ns.Queue.CraftableNow(item, ns.Cart.InBags)
  if craftable < 1 then
    local entries = Batch.EntriesFor(item)
    local state = ns.Shopping.State(entries)
    if state == "shop" then
      return "shop", "shop"
    end
    if state == "bank" then
      return "bank", "in bank"
    end
    return "parts", "make parts"
  end

  if not ns.Recipes.IsProfessionOpen(item.professionID) then
    return "closed", "open " .. (item.professionName or "profession")
  end
  -- These two need the profession window open, which it now is.
  if ns.Recipes.IsOnCooldown(item.recipeID) then
    return "cooldown", "cooldown"
  end
  local missing = ns.Recipes.UnmetRequirement(item.recipeID)
  if missing then
    return "blocked", "not here", nil, missing
  end
  return "craft", "Craft " .. craftable, craftable
end

-- Where one part of an item stands. Same shape as StateOf. Parts always
-- come from the parent's profession.
function Batch.PartStateOf(item, node)
  local craftable = ns.Queue.PartCraftableNow(node, ns.Cart.InBags)
  if craftable < 1 then
    return "waiting", "need reagents"
  end
  if not ns.Recipes.IsProfessionOpen(item.professionID) then
    return "closed", "open " .. (item.professionName or "profession")
  end
  if ns.Recipes.IsOnCooldown(node.recipeID) then
    return "cooldown", "cooldown"
  end
  local missing = ns.Recipes.UnmetRequirement(node.recipeID)
  if missing then
    return "blocked", "not here", nil, missing
  end
  return "craft", "Craft " .. craftable, craftable
end

-- The state of a part when `node` is set, else of the item.
local function kindOf(item, node)
  if node then
    return Batch.PartStateOf(item, node)
  end
  return Batch.StateOf(item)
end

function Batch.PartName(node)
  return Style.ItemName(node.itemID)
end

-- Part nodes for the queue, and their signature. Empty with no queue.
function Batch.ComputeParts(queue)
  if not queue then
    return {}, ""
  end
  local byItem = ns.Queue.PartsByItem(queue, ns.Cart.Owned)
  return byItem, ns.Queue.PartsSignature(queue, byItem)
end

---------------------------------------------------------------------------
-- Countdown
---------------------------------------------------------------------------

-- The running stack, or "" when nothing is crafting.
function Batch.CountdownText()
  if not countdown then
    return ""
  end
  return "Crafting " .. countdownName .. ": " .. CraftTime.Format(CraftTime.Left(countdown, nowMs())) .. " left"
end

local function updateCountdown()
  for _, view in ipairs(views) do
    view:UpdateCountdown()
  end
end

local function clearCountdown()
  countdown = nil
  if countdownTicker then
    countdownTicker:Cancel()
    countdownTicker = nil
  end
  updateCountdown()
end

-- Drops the countdown if a craft event was missed, or once the player has
-- not been casting for two ticks: a stack has no gap that long.
local function tickCountdown()
  if not countdown then
    clearCountdown()
    return
  end
  if CraftTime.IsStale(countdown, nowMs()) then
    clearCountdown()
    return
  end
  if ns.Recipes.IsCasting() then
    idleTicks = 0
  else
    idleTicks = idleTicks + 1
    if idleTicks >= 2 then
      clearCountdown()
      return
    end
  end
  updateCountdown()
end

-- Starts a stack of `n` crafts. Returns true if it did. Never starts one
-- while a stack is running, so spamming the key cannot restart it. Must run
-- from a click or key press: the game only crafts on a hardware event.
local function startCraft(recipeID, n, name)
  if countdown or ns.Recipes.IsCasting() then
    return false
  end
  C_TradeSkillUI.CraftRecipe(recipeID, n)
  countdown = CraftTime.Start(recipeID, n, ns.Recipes.CastTime(recipeID), nowMs())
  countdownName = name
  idleTicks = 0
  if countdownTicker then
    countdownTicker:Cancel()
    countdownTicker = nil
  end
  if countdown then
    countdownTicker = C_Timer.NewTicker(1, tickCountdown)
  end
  updateCountdown()
  return true
end

-- Crafts a part when `node` is set, else the item, as many as the bags
-- cover. Returns true and the name when it started.
function Batch.Craft(item, node)
  local kind, _, craftCount = kindOf(item, node)
  if kind ~= "craft" then
    return false
  end
  if node then
    local name = Batch.PartName(node)
    return startCraft(node.recipeID, craftCount, name), name
  end
  return startCraft(item.recipeID, craftCount, item.name), item.name
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function Batch.Shop()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  local created, skipped = ns.Cart.Create(Batch.QueueEntries(queue))
  if created > 0 then
    Style.Chat(
      "shopping list \"" .. ns.Cart.LIST_NAME .. "\" now holds " .. created
        .. " reagents. It is on Auctionator's Shopping tab."
    )
  elseif skipped == 0 then
    -- The button is only enabled with something to buy, so the call failed.
    Style.Chat("could not create the shopping list in Auctionator.")
  end
  if skipped > 0 then
    Style.Chat(skipped .. " reagents were left off because their names have not loaded yet. Try again in a moment.")
  end
end

function Batch.Withdraw()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  local moved = ns.Bank.Withdraw(ns.Shopping.BankWithdrawals(Batch.QueueEntries(queue)))
  if moved > 0 then
    Style.Chat("withdrew " .. moved .. " stacks from the bank.")
  else
    Style.Chat("nothing was withdrawn. Is the bank window open?")
  end
end

function Batch.ConfirmClear()
  StaticPopup_Show("MARGINATOR_CLEAR_QUEUE")
end

-- What a Craft next press with nothing to craft reports, by state kind:
-- the first part or item in queue order for each kind, parts before their
-- item. Parts in kind "waiting" have no message.
local function waitingReasons(queue, byItem)
  local waiting = {}
  local function note(kind, name, item, detail)
    if not waiting[kind] then
      waiting[kind] = { name = name, professionName = item.professionName, detail = detail }
    end
  end
  for _, item in ipairs((ns.Queue.Sections(queue))) do
    for _, node in ipairs(byItem[item.recipeID] or {}) do
      local kind, _, _, detail = Batch.PartStateOf(item, node)
      note(kind, Batch.PartName(node), item, detail)
    end
    local kind, _, _, detail = Batch.StateOf(item)
    note(kind, item.name, item, detail)
  end
  return waiting
end

-- Crafts the deepest craftable part of the first item with anything to
-- craft, else that item. One press, one stack: the game needs a click or key
-- press per craft call, so "craft all" is this on a key binding. Does
-- nothing while a stack is running. With nothing to craft, says what the
-- nearest candidate is waiting for. Works whether any view is visible.
function Batch.CraftNext()
  local queue = ns.GetQueue()
  if not queue then
    return
  end
  if countdown or ns.Recipes.IsCasting() then
    return
  end
  -- Recomputed on every press: views skip work while hidden, so their parts
  -- can be stale.
  local byItem = ns.Queue.PartsByItem(queue, ns.Cart.Owned)
  local item, node = ns.Queue.NextCraft(queue, byItem, kindOf)
  if item then
    local started, name = Batch.Craft(item, node)
    if started then
      Style.Chat("crafting " .. name .. ".")
    end
    return
  end

  local waiting = waitingReasons(queue, byItem)
  if waiting.blocked then
    Style.Chat(waiting.blocked.name .. " can be crafted but needs " .. waiting.blocked.detail .. " nearby.")
  elseif waiting.cooldown then
    Style.Chat(waiting.cooldown.name .. " is on cooldown.")
  elseif waiting.closed then
    local entry = waiting.closed
    if entry.professionName then
      Style.Chat(entry.name .. " can be crafted. Open " .. entry.professionName .. " first.")
    else
      Style.Chat(entry.name .. " can be crafted. Open its profession first.")
    end
  else
    Style.Chat("nothing can be crafted yet.")
  end
end

-- One step of the countdown: a craft landed.
function Batch.OnCraftSucceeded(recipeID)
  if not countdown then
    return
  end
  countdown = CraftTime.Step(countdown, recipeID, nowMs())
  if countdown then
    updateCountdown()
  else
    clearCountdown()
  end
end

-- The stack was interrupted or failed. A different spell failing, or the
-- same one failing while a cast still runs, leaves the countdown alone.
function Batch.OnCraftStopped(recipeID)
  if countdown and recipeID == countdown.recipeID and not ns.Recipes.IsCasting() then
    clearCountdown()
  end
end

---------------------------------------------------------------------------
-- Hosts
---------------------------------------------------------------------------

function Batch.FontSize()
  return fontSize or Style.FontSize()
end

function Batch.Register(view)
  views[#views + 1] = view
end

-- The queue changed: rows may have moved, so every view rebuilds.
function Batch.Changed()
  for _, view in ipairs(views) do
    view:Rebuild()
  end
  ns.Tracker.Refresh()
end

-- Bags, bank or the profession window changed: every view updates in place.
function Batch.Refresh()
  for _, view in ipairs(views) do
    view:Refresh()
  end
  ns.Tracker.Refresh()
end

local function definePopups()
  StaticPopupDialogs["MARGINATOR_CLEAR_QUEUE"] = {
    text = "Clear the build queue? Progress will be lost.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.SetQueue(nil)
      Batch.Changed()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
  StaticPopupDialogs["MARGINATOR_REPLACE_QUEUE"] = {
    text = "Replace the batch in progress with a new one?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.Panel.StartBatch()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

local initialized = false

function Batch.Init()
  if initialized then
    return
  end
  initialized = true
  fontSize = Style.FontSize()
  definePopups()
  -- "not here" changes as the player walks up to a Fermenter or Anvil.
  C_Timer.NewTicker(REFRESH_SECONDS, Batch.Refresh)
end
