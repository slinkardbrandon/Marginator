local _, ns = ...

-- The build queue: a frozen batch of recipes for one character, each with a
-- target and a count of crafts made. Pure, and made of plain tables only, so
-- a queue saves as is.
--
-- ReagentPlan = { itemID, quantity (per craft of the parent),
--                 source = "vendor"|"auction"|"craft",
--                 recipe = { id, yield, reagents = ReagentPlan[] } }  craft only
-- Item  = { recipeID, name, icon, outputItemID, yield, professionID,
--           professionName, hasCooldown, cooldownGroup (string|nil),
--           quantity (target crafts), made,
--           costPerCraft, profitPerCraft, reagents = ReagentPlan[] }
-- Queue = { version, startedAt, items = Item[] }
local Queue = {}
ns.Queue = Queue

Queue.VERSION = 1
Queue.MAX_QUANTITY = 200

-- Copies a recipe's reagents, deciding once where each one comes from. The
-- choice is the one Profit.UnitCost makes, which never picks "craft" through
-- a cycle or past ctx.maxDepth.
-- `byOutput` is the top recipe's make-vs-buy index (Profit.IndexFor).
local function freeze(reagents, ctx, visited, depth, byOutput)
  local plans = {}
  for index, reagent in ipairs(reagents) do
    local plan = { itemID = reagent.itemID, quantity = reagent.quantity }
    local _, source = ns.Profit.UnitCost(reagent.itemID, ctx, visited, depth, byOutput)
    if source == "craft" then
      local sub = byOutput[reagent.itemID]
      local path = {}
      for id in pairs(visited) do
        path[id] = true
      end
      path[reagent.itemID] = true
      plan.source = "craft"
      plan.recipe = { id = sub.id, yield = sub.yield, reagents = freeze(sub.reagents, ctx, path, depth + 1, byOutput) }
    elseif ctx.getVendorPrice(reagent.itemID) ~= nil then
      -- Anything a vendor sells is a vendor errand, even when one auction
      -- undercuts the vendor: the vendor never runs out.
      plan.source = "vendor"
    else
      plan.source = "auction"
    end
    plans[index] = plan
  end
  return plans
end

-- A new queue from the Craft today picks, in pick order. `now` is the start
-- time. A pick with no suggested quantity gets a target of one craft.
function Queue.FromPicks(picks, ctx, now)
  local items = {}
  for index, pick in ipairs(picks) do
    local recipe = pick.result.recipe
    items[index] = {
      recipeID = recipe.id,
      name = recipe.name,
      icon = recipe.icon,
      outputItemID = recipe.outputItemID,
      yield = recipe.yield,
      professionID = recipe.professionID,
      professionName = recipe.professionName,
      hasCooldown = ns.Cooldown.Has(recipe, ctx.cooldowns),
      cooldownGroup = pick.cooldownGroup,
      quantity = pick.quantity or 1,
      made = 0,
      costPerCraft = pick.result.cost,
      profitPerCraft = pick.profit,
      reagents = freeze(recipe.reagents, ctx, { [recipe.outputItemID] = true }, 1, ns.Profit.IndexFor(recipe, ctx)),
    }
  end
  return { version = Queue.VERSION, startedAt = now, items = items }
end

function Queue.Remaining(item)
  return item.quantity - item.made
end

function Queue.IsReady(item)
  return item.made >= item.quantity
end

-- Returns item, index, or nil when the recipe is not queued.
function Queue.Find(queue, recipeID)
  for index, item in ipairs(queue.items) do
    if item.recipeID == recipeID then
      return item, index
    end
  end
  return nil
end

-- Counts one successful craft. Returns true when it counted.
function Queue.RecordCraft(queue, recipeID)
  local item = Queue.Find(queue, recipeID)
  if not item or Queue.IsReady(item) then
    return false
  end
  item.made = item.made + 1
  return true
end

-- Sets an item's target, kept between what is already made (at least 1) and
-- the limit: 1 for a cooldown recipe, MAX_QUANTITY otherwise.
function Queue.SetQuantity(queue, recipeID, quantity)
  local item = Queue.Find(queue, recipeID)
  if not item then
    return false
  end
  local floor = math.max(1, item.made)
  local limit = item.hasCooldown and 1 or Queue.MAX_QUANTITY
  item.quantity = math.max(floor, math.min(quantity, limit))
  return true
end

function Queue.Remove(queue, recipeID)
  local _, index = Queue.Find(queue, recipeID)
  if not index then
    return false
  end
  table.remove(queue.items, index)
  return true
end

-- Returns active, ready: two new lists, each in queue order.
function Queue.Sections(queue)
  local active, ready = {}, {}
  for _, item in ipairs(queue.items) do
    local list = Queue.IsReady(item) and ready or active
    list[#list + 1] = item
  end
  return active, ready
end

local function add(requirements, itemID, quantity, source)
  local entry = requirements[itemID]
  if not entry then
    entry = { itemID = itemID, quantity = 0, source = source }
    requirements[itemID] = entry
  end
  entry.quantity = entry.quantity + quantity
end

-- Adds `count` of one plan reagent. A part is covered from owned stock
-- first; what is left becomes crafts of the part, and those crafts pull in
-- the part's own reagents. With a `nodes` list, each part path still to
-- craft is also appended there as a PartNode at `depth`, before its own parts.
local function expand(reagent, count, requirements, parts, stock, getOwned, nodes, depth)
  local itemID = reagent.itemID
  if reagent.source ~= "craft" then
    add(requirements, itemID, count, reagent.source)
    return
  end

  if stock[itemID] == nil then
    stock[itemID] = (getOwned and getOwned(itemID)) or 0
  end
  local used = math.min(count, stock[itemID])
  stock[itemID] = stock[itemID] - used
  if used > 0 then
    -- An owned part is a reagent the player already holds, so Shopping.ToBuy
    -- reports it as owned and, when it sits in the bank, as a withdrawal.
    add(requirements, itemID, used, "auction")
  end
  local need = count - used
  if need == 0 then
    return
  end

  local crafts = math.ceil(need / reagent.recipe.yield)
  local part = parts[itemID]
  if not part then
    part = { itemID = itemID, recipeID = reagent.recipe.id, crafts = 0 }
    parts[itemID] = part
  end
  part.crafts = part.crafts + crafts
  if nodes then
    nodes[#nodes + 1] = {
      itemID = itemID,
      recipeID = reagent.recipe.id,
      yield = reagent.recipe.yield,
      crafts = crafts,
      depth = depth,
      reagents = reagent.recipe.reagents,
    }
  end
  for _, sub in ipairs(reagent.recipe.reagents) do
    expand(sub, sub.quantity * crafts, requirements, parts, stock, getOwned, nodes, nodes and depth + 1)
  end
end

local function expandItem(item, requirements, parts, stock, getOwned, nodes)
  local remaining = Queue.Remaining(item)
  if remaining <= 0 then
    return
  end
  for _, reagent in ipairs(item.reagents) do
    expand(reagent, reagent.quantity * remaining, requirements, parts, stock, getOwned, nodes, 1)
  end
end

-- What the remaining crafts of the whole queue need. Returns:
--   requirements  { [itemID] = { itemID, quantity, source = "vendor"|"auction" } }
--   parts         { [itemID] = { itemID, recipeID, crafts } }, still to craft
-- `getOwned(itemID)` is how many the player has, bank included. It is only
-- asked about parts, and owned parts are shared out in queue order. Without
-- it, nothing is owned. Leaf reagents are not reduced here; Shopping.ToBuy
-- does that.
function Queue.Requirements(queue, getOwned)
  local requirements, parts, stock = {}, {}, {}
  for _, item in ipairs(queue.items) do
    expandItem(item, requirements, parts, stock, getOwned)
  end
  return requirements, parts
end

-- The same for one item, judged alone with its own stock.
function Queue.ItemRequirements(item, getOwned)
  local requirements, parts = {}, {}
  expandItem(item, requirements, parts, {}, getOwned)
  return requirements, parts
end

-- The parts still to craft for each queue item, from the frozen plan:
--   { [recipeID] = PartNode[] }, pre-order, so a node comes before its parts.
-- PartNode = { itemID, recipeID, yield, crafts, depth (1 = direct reagent),
--              reagents = ReagentPlan[] (the part recipe's) }
-- Owned parts are shared out in queue order, as in Requirements. Each path
-- to a part is its own node. Items with no parts to craft, and ready items,
-- get no key. Derived on demand, never saved.
function Queue.PartsByItem(queue, getOwned)
  local byItem, stock = {}, {}
  for _, item in ipairs(queue.items) do
    local nodes = {}
    expandItem(item, {}, {}, stock, getOwned, nodes)
    if #nodes > 0 then
      byItem[item.recipeID] = nodes
    end
  end
  return byItem
end

-- How many crafts, up to `limit`, the bags cover from `reagents`.
function Queue.CoverFrom(reagents, limit, getInBags)
  local possible = limit
  for _, reagent in ipairs(reagents) do
    local covered = math.floor((getInBags(reagent.itemID) or 0) / reagent.quantity)
    possible = math.min(possible, covered)
  end
  return possible
end

-- How many of an item's remaining crafts the bags cover right now. Looks at
-- direct reagents only: a part has to be crafted first.
function Queue.CraftableNow(item, getInBags)
  return Queue.CoverFrom(item.reagents, Queue.Remaining(item), getInBags)
end

-- The same for one part node, capped at its crafts.
function Queue.PartCraftableNow(node, getInBags)
  return Queue.CoverFrom(node.reagents, node.crafts, getInBags)
end

-- What to craft next: within the first active item that has anything with
-- kind "craft", its deepest such part (first in list on a tie), else the item
-- itself. `kindOf(item, node)` gives a state kind; node is nil for the item.
-- Returns item, node (nil for the item), or nil when nothing can be crafted.
function Queue.NextCraft(queue, byItem, kindOf)
  for _, item in ipairs(queue.items) do
    if not Queue.IsReady(item) then
      local best
      for _, node in ipairs(byItem[item.recipeID] or {}) do
        if (not best or node.depth > best.depth) and kindOf(item, node) == "craft" then
          best = node
        end
      end
      if best then
        return item, best
      end
      if kindOf(item, nil) == "craft" then
        return item, nil
      end
    end
  end
  return nil
end

-- A string that changes whenever the part nodes do: recipeID:itemID:crafts
-- for every node, in queue and list order. Depth is fixed by the plan.
function Queue.PartsSignature(queue, byItem)
  local parts = {}
  for _, item in ipairs(queue.items) do
    for _, node in ipairs(byItem[item.recipeID] or {}) do
      parts[#parts + 1] = node.recipeID .. ":" .. node.itemID .. ":" .. node.crafts
    end
  end
  return table.concat(parts, ",")
end

-- Planned spend and profit for every target, frozen at batch start, with
-- crafts made and targeted, and items ready and in total.
function Queue.Totals(queue)
  local totals = { spend = 0, profit = 0, made = 0, target = 0, readyItems = 0, totalItems = #queue.items }
  for _, item in ipairs(queue.items) do
    totals.spend = totals.spend + item.costPerCraft * item.quantity
    totals.profit = totals.profit + item.profitPerCraft * item.quantity
    totals.made = totals.made + item.made
    totals.target = totals.target + item.quantity
    if Queue.IsReady(item) then
      totals.readyItems = totals.readyItems + 1
    end
  end
  return totals
end

-- One item's money for its whole target: cost frozen at batch start, sale at
-- today's price after the cut. `sale` is a Price.Sell result or nil; with no
-- sale, sale and profit are nil and cost is still set.
function Queue.ItemMoney(item, sale, afterCut)
  local money = { cost = item.costPerCraft * item.quantity }
  if sale then
    money.sale = ns.Profit.Revenue(sale.price, item.yield, afterCut) * item.quantity
    money.profit = money.sale - money.cost
  end
  return money
end

-- Profit for the whole batch at today's sale prices, against the spend frozen
-- at batch start. saleFor(itemID) returns a Price.Sell result or nil. Nil
-- when any item has no sale: a missing price is unknown, never zero.
function Queue.LiveProfit(queue, saleFor, afterCut)
  local profit = 0
  for _, item in ipairs(queue.items) do
    local itemProfit = Queue.ItemMoney(item, saleFor(item.outputItemID), afterCut).profit
    if not itemProfit then
      return nil
    end
    profit = profit + itemProfit
  end
  return profit
end

-- How a ready item looks at today's sale price, against the spend frozen at
-- batch start. `sale` is a Price.Sell result or nil. Reasons are nudges to
-- double-check before listing: "loss", "thin", "bait", in that order.
function Queue.ListingCheck(item, sale, afterCut, thinMargin)
  local check = { spent = item.costPerCraft * item.made, reasons = {}, bait = false }
  if item.costPerCraft ~= 0 then
    check.plannedMargin = item.profitPerCraft / item.costPerCraft
  end
  if not sale then
    return check
  end

  check.returns = ns.Profit.Revenue(sale.price, item.yield, afterCut) * item.made
  check.profit = check.returns - check.spent
  if check.spent > 0 then
    check.margin = check.profit / check.spent
  end
  check.bait = sale.bait == true
  -- Bait prices at the listing. Keep the numbers at the usual price too, in
  -- case the listing really is bait.
  if check.bait and type(sale.usual) == "number" then
    check.usualProfit = ns.Profit.Revenue(sale.usual, item.yield, afterCut) * item.made - check.spent
    if check.spent > 0 then
      check.usualMargin = check.usualProfit / check.spent
    end
  end

  if check.profit < 0 then
    check.reasons[#check.reasons + 1] = "loss"
  elseif check.margin ~= nil and check.margin < thinMargin then
    check.reasons[#check.reasons + 1] = "thin"
  end
  if check.bait then
    check.reasons[#check.reasons + 1] = "bait"
  end
  return check
end
