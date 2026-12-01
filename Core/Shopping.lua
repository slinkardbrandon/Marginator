local _, ns = ...

-- Turns reagent requirements into what to buy and what to fetch from the
-- bank. Pure: ownership comes in through callbacks. Core/Queue.lua builds
-- the requirements.
local Shopping = {}
ns.Shopping = Shopping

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

-- Where a set of ToBuy entries stands:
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
