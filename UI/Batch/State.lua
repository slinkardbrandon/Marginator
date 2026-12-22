local _, ns = ...

-- Item state: where each item and part of the queue stands.
local Batch = ns.Batch
local internal = Batch.internal
local Style = ns.Style
local COLORS = Style.COLORS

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
  local sale = ns.Market.Sale(item.outputItemID)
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
    return Style.InlineIcon(Style.WARNING_ICON, Batch.state.fontSize) .. marginText(check), COLORS.WARNING
  end
  if check.margin == nil then
    return Style.InlineIcon(Style.DONE_ICON, Batch.state.fontSize) .. "?", COLORS.GREY
  end
  return Style.InlineIcon(Style.DONE_ICON, Batch.state.fontSize) .. marginText(check), COLORS.GOOD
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

internal.kindOf = kindOf
