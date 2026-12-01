local _, ns = ...

-- Works out which reagents a set of picks needs, and how many to buy.
-- Pure: ownership comes in through a callback.
local Shopping = {}
ns.Shopping = Shopping

local function add(requirements, itemID, quantity, source)
  local entry = requirements[itemID]
  if not entry then
    entry = { itemID = itemID, quantity = 0, source = source }
    requirements[itemID] = entry
  end
  entry.quantity = entry.quantity + quantity
end

-- Adds `quantity` of `itemID` to the requirements. A reagent that is cheaper
-- to craft is replaced by the reagents of its own recipe, so the list only
-- ever holds things to buy. Uses the same choice Profit.UnitCost makes.
local function expand(requirements, itemID, quantity, ctx, visited, depth)
  local _, source = ns.Profit.UnitCost(itemID, ctx, visited, depth)
  if source ~= "craft" then
    -- Anything a vendor sells is a vendor errand, even when one auction
    -- undercuts the vendor: the vendor never runs out.
    if ctx.getVendorPrice(itemID) ~= nil then
      source = "vendor"
    end
    add(requirements, itemID, quantity, source or "auction")
    return
  end

  local recipe = ctx.recipesByOutput[itemID]
  local crafts = math.ceil(quantity / recipe.yield)
  local path = {}
  for id in pairs(visited) do
    path[id] = true
  end
  path[itemID] = true
  for _, reagent in ipairs(recipe.reagents) do
    expand(requirements, reagent.itemID, reagent.quantity * crafts, ctx, path, depth + 1)
  end
end

-- Total reagents for the suggested quantity of every pick, keyed by item.
-- Each entry: { itemID, quantity, source = "vendor"|"auction" }.
-- A pick with no suggested quantity counts as one craft.
function Shopping.Requirements(picks, ctx)
  local requirements = {}
  for _, pick in ipairs(picks) do
    local recipe = pick.result.recipe
    local crafts = pick.quantity or 1
    local visited = { [recipe.outputItemID] = true }
    for _, reagent in ipairs(recipe.reagents) do
      expand(requirements, reagent.itemID, reagent.quantity * crafts, ctx, visited, 1)
    end
  end
  return requirements
end

-- Turns requirements into a list ordered by item ID.
-- Each entry: { itemID, source, needed, owned, inBags, fromBank, toBuy }.
-- `getOwned(itemID)` returns how many the player has, bank included.
-- `getInBags(itemID)` returns how many of those are in the bags. Without it,
-- everything owned is treated as being in the bags.
-- `fromBank` is how many must come out of the bank to cover the need.
function Shopping.ToBuy(requirements, getOwned, getInBags)
  local list = {}
  for itemID, entry in pairs(requirements) do
    local owned = getOwned(itemID) or 0
    local inBags = owned
    if getInBags then
      inBags = math.min(owned, getInBags(itemID) or 0)
    end
    local usable = math.min(entry.quantity, owned)
    list[#list + 1] = {
      itemID = itemID,
      source = entry.source,
      needed = entry.quantity,
      owned = owned,
      inBags = inBags,
      fromBank = math.max(0, usable - inBags),
      toBuy = math.max(0, entry.quantity - owned),
    }
  end
  table.sort(list, function(a, b) return a.itemID < b.itemID end)
  return list
end

-- How far along a pick is, given how many of its output the player already
-- holds. Returns { target, made, remaining, done }, all in crafts.
-- A pick with no suggested quantity has a target of one craft.
function Shopping.Progress(pick, ownedOutput)
  local target = pick.quantity or 1
  local made = math.floor((ownedOutput or 0) / pick.result.recipe.yield)
  made = math.min(target, made)
  return {
    target = target,
    made = made,
    remaining = target - made,
    done = made >= target,
  }
end

-- The part of a pick still to craft: a pick with the quantity reduced to
-- what remains, or nil when it is done. Also returns the progress.
function Shopping.Pending(pick, ownedOutput)
  local progress = Shopping.Progress(pick, ownedOutput)
  if progress.done then
    return nil, progress
  end
  return { result = pick.result, quantity = progress.remaining }, progress
end

-- Where a pick stands, from its ToBuy entries:
--   "shop"  something still has to be bought
--   "bank"  everything is owned, but some of it is in the bank
--   "ready" everything is in the bags
function Shopping.State(entries)
  local state = "ready"
  for _, entry in ipairs(entries) do
    if entry.toBuy > 0 then
      return "shop"
    end
    if entry.fromBank > 0 then
      state = "bank"
    end
  end
  return state
end

-- How many crafts of a pick the bags cover right now, up to its suggested
-- quantity. Looks at the recipe's direct reagents only: a reagent that was
-- costed as "craft it" has to be crafted first.
function Shopping.CraftableNow(pick, getInBags)
  local possible = pick.quantity or 1
  for _, reagent in ipairs(pick.result.recipe.reagents) do
    local covered = math.floor((getInBags(reagent.itemID) or 0) / reagent.quantity)
    possible = math.min(possible, covered)
  end
  return possible
end

-- What to take out of the bank for these entries: { [itemID] = count }.
function Shopping.BankWithdrawals(entries)
  local wanted = {}
  for _, entry in ipairs(entries) do
    if entry.fromBank > 0 then
      wanted[entry.itemID] = entry.fromBank
    end
  end
  return wanted
end

-- Reagent cost of making every pick at its suggested quantity, and the
-- profit that returns.
function Shopping.Totals(picks)
  local spend, profit = 0, 0
  for _, pick in ipairs(picks) do
    spend = spend + pick.spend
    profit = profit + pick.total
  end
  return spend, profit
end
