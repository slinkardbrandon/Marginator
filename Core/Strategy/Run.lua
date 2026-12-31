local _, ns = ...

local Strategy = ns.Strategy

-- Trims a suggested quantity to what the budget buys. A typed quantity is
-- kept as is. Returns false when not even one craft fits.
local function fitBudget(pick, budget)
  if pick.overridden then
    return true
  end
  local cost = pick.result.cost
  local affordable = cost > 0 and math.floor(budget / cost) or math.huge
  if affordable < 1 then
    return false
  end
  if affordable < (pick.quantity or 1) then
    pick.quantity = affordable
    pick.spend = cost * affordable
    pick.total = pick.profit * affordable
    pick.budgetCapped = true
  end
  return true
end

-- The best picks, best first by the strategy's goal. Dismissed recipes are
-- skipped before the cut, so the next-best pick fills their slot. Also
-- returns how many recipes were skipped, by reason: Evaluate's reasons plus
-- "dismissed", "limit" (past maxPicks), "budget" and "shared cooldown" (a
-- better pick in its cooldown group was already selected). Each pick gets
-- net, hours and goldPerHour (Rank.Net).
function Strategy.Run(results, ctx)
  local dials = Strategy.Dials(ctx)
  local picks, skipped = {}, {}
  local function skip(reason)
    skipped[reason] = (skipped[reason] or 0) + 1
  end
  for _, result in ipairs(results) do
    if ctx.dismissed and ctx.dismissed[result.recipe.id] then
      skip("dismissed")
    else
      local pick, reason = ns.Picks.Evaluate(result, ctx)
      if pick then
        pick.net, pick.hours, pick.goldPerHour = Strategy.Rank.Net(pick, ctx, dials)
        picks[#picks + 1] = pick
      else
        skip(reason)
      end
    end
  end

  table.sort(picks, Strategy.Rank.Comparator(dials.goal))

  local limit = dials.maxPicks
  local budget = ctx.money and math.floor(ctx.money * (1 - dials.reserve))
  local selected, takenGroups = {}, {}
  for _, pick in ipairs(picks) do
    -- A group is taken only once a pick in it is selected, so a pick cut for
    -- budget leaves its group open for the next one.
    if pick.cooldownGroup and takenGroups[pick.cooldownGroup] then
      skip("shared cooldown")
    elseif #selected >= limit then
      skip("limit")
    elseif not budget or fitBudget(pick, budget) then
      selected[#selected + 1] = pick
      budget = budget and budget - pick.spend
      if pick.cooldownGroup then
        takenGroups[pick.cooldownGroup] = true
      end
    else
      skip("budget")
    end
  end
  return selected, skipped
end
