local _, ns = ...

-- Actions: shopping, banking, clearing and Craft next.
local Batch = ns.Batch
local state = Batch.state
local internal = Batch.internal
local Style = ns.Style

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
  if state.countdown or ns.Recipes.IsCasting() then
    return
  end
  -- Recomputed on every press: views skip work while hidden, so their parts
  -- can be stale.
  local byItem = ns.Queue.PartsByItem(queue, ns.Cart.Owned)
  local item, node = ns.Queue.NextCraft(queue, byItem, internal.kindOf)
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
