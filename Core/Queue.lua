local _, ns = ...

-- The build queue: a frozen batch of recipes for one character, each with a
-- target and a count of crafts made. Pure, and made of plain tables only, so
-- a queue saves as is.
--
-- ReagentPlan = { itemID, quantity (per craft of the parent),
--                 source = "vendor"|"auction"|"craft",
--                 recipe = { id, yield, reagents = ReagentPlan[] } }  craft only
-- Item  = { recipeID, name, icon, outputItemID, yield, professionID,
--           professionName, hasCooldown, quantity (target crafts), made,
--           costPerCraft, profitPerCraft, reagents = ReagentPlan[] }
-- Queue = { version, startedAt, items = Item[] }
local Queue = {}
ns.Queue = Queue

Queue.VERSION = 1
Queue.MAX_QUANTITY = 200

-- Copies a recipe's reagents, deciding once where each one comes from. The
-- choice is the one Profit.UnitCost makes, which never picks "craft" through
-- a cycle or past ctx.maxDepth.
local function freeze(reagents, ctx, visited, depth)
  local plans = {}
  for index, reagent in ipairs(reagents) do
    local plan = { itemID = reagent.itemID, quantity = reagent.quantity }
    local _, source = ns.Profit.UnitCost(reagent.itemID, ctx, visited, depth)
    if source == "craft" then
      local sub = ctx.recipesByOutput[reagent.itemID]
      local path = {}
      for id in pairs(visited) do
        path[id] = true
      end
      path[reagent.itemID] = true
      plan.source = "craft"
      plan.recipe = { id = sub.id, yield = sub.yield, reagents = freeze(sub.reagents, ctx, path, depth + 1) }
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
      hasCooldown = recipe.hasCooldown == true,
      quantity = pick.quantity or 1,
      made = 0,
      costPerCraft = pick.result.cost,
      profitPerCraft = pick.profit,
      reagents = freeze(recipe.reagents, ctx, { [recipe.outputItemID] = true }, 1),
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
-- the part's own reagents.
local function expand(reagent, count, requirements, parts, stock, getOwned)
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
  for _, sub in ipairs(reagent.recipe.reagents) do
    expand(sub, sub.quantity * crafts, requirements, parts, stock, getOwned)
  end
end

local function expandItem(item, requirements, parts, stock, getOwned)
  local remaining = Queue.Remaining(item)
  if remaining <= 0 then
    return
  end
  for _, reagent in ipairs(item.reagents) do
    expand(reagent, reagent.quantity * remaining, requirements, parts, stock, getOwned)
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

-- How many of an item's remaining crafts the bags cover right now. Looks at
-- direct reagents only: a part has to be crafted first.
function Queue.CraftableNow(item, getInBags)
  local possible = Queue.Remaining(item)
  for _, reagent in ipairs(item.reagents) do
    local covered = math.floor((getInBags(reagent.itemID) or 0) / reagent.quantity)
    possible = math.min(possible, covered)
  end
  return possible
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
