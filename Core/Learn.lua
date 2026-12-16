local _, ns = ...

-- The Learn tab: recipes this character has not learned, ranked by how many
-- crafts pay off the recipe. Pure; prices and the recipe map come in
-- through ctx, which is the Profit context plus:
--   recipeMap    = { [recipeID] = { item, skill, profID, kind, vendor } }
--   cooldowns    = { [recipeID] = { group, seconds } } (Core/Cooldown.lua)
--   knownResults = evaluated learned recipes in the same scope, for rivals
--
-- LearnRow = { result, recipe, recipeCost, payoff, skill, tooHigh, group,
--              cooldown, rival, marginal, payoffDays }
-- cooldown   = the recipe's cooldown entry, or nil
-- rival      = the most profitable known result in its cooldown group, or nil
-- marginal   = copper per craft above the rival, or nil without one
-- payoffDays = days to pay off at one craft per cooldown, or nil
-- recipeCost = { gold, via = "auction"|"vendor"|nil, item, kind }
local Learn = {}
ns.Learn = Learn

-- What the recipe item costs in gold, and how that was found. A recipe a
-- vendor sells is still bought where it is cheapest: it is a one-off buy.
function Learn.RecipeCost(recipeID, ctx)
  local entry = ctx.recipeMap and ctx.recipeMap[recipeID]
  if not entry then
    return {}
  end
  local cost = { item = entry.item, kind = entry.kind }
  local auction = entry.item and ctx.getAuctionPrice(entry.item)
  local vendor = entry.item and ctx.getVendorPrice(entry.item)
  if vendor == nil then
    vendor = entry.vendor
  end
  if auction ~= nil and (vendor == nil or auction < vendor) then
    cost.gold, cost.via = auction, "auction"
  elseif vendor ~= nil then
    cost.gold, cost.via = vendor, "vendor"
  end
  return cost
end

-- Crafts to pay off the recipe, rounded up. Nil without a gold cost or a
-- profit.
function Learn.Payoff(gold, profit)
  if gold == nil or profit == nil or profit <= 0 then
    return nil
  end
  if gold == 0 then
    return 0
  end
  return math.ceil(gold / profit)
end

-- An unknown price is never shown as a loss.
function Learn.Group(result)
  if result.profit == nil then
    return "missingPrice"
  end
  if result.profit <= 0 then
    return "notProfitable"
  end
  if result.slow then
    return "slow"
  end
  return "ranked"
end

local SORT_FIELDS = {
  payoff = function(row) return row.payoff end,
  recipeCost = function(row) return row.recipeCost.gold end,
  sale = function(row) return row.result.sale and row.result.sale.price end,
  reagentCost = function(row) return row.result.cost end,
  profit = function(row) return row.result.profit end,
  saleRate = function(row) return row.result.saleRate end,
  skill = function(row) return row.skill end,
  name = function(row) return row.recipe.name end,
}

Learn.DEFAULT_SORT = "payoff"

function Learn.IsSortKey(key)
  return SORT_FIELDS[key] ~= nil
end

-- Ties, and rows with no value, go by profit descending, then name.
local function tieBreak(a, b)
  local pa, pb = a.result.profit, b.result.profit
  if pa ~= pb then
    if pa == nil or pb == nil then
      return pb == nil
    end
    return pa > pb
  end
  return tostring(a.recipe.name) < tostring(b.recipe.name)
end

-- A new list. Nil values sort last whichever way.
function Learn.Sort(rows, key, ascending)
  local field = SORT_FIELDS[key] or SORT_FIELDS[Learn.DEFAULT_SORT]
  local sorted = {}
  for index, row in ipairs(rows) do
    sorted[index] = row
  end
  table.sort(sorted, function(a, b)
    local va, vb = field(a), field(b)
    if va == nil or vb == nil then
      if va == nil and vb == nil then
        return tieBreak(a, b)
      end
      return vb == nil
    end
    if va ~= vb then
      if ascending then
        return va < vb
      end
      return va > vb
    end
    return tieBreak(a, b)
  end)
  return sorted
end

-- { ranked = {LearnRow}, hidden = { missingPrice, notProfitable, outclassed,
-- slow } }. Ranked comes back in the default sort; each hidden bucket by name.
-- A cooldown recipe only earns what it makes over the best known recipe in
-- its group, since both cannot be crafted on the same cooldown.
function Learn.Build(unlearned, ctx)
  local learn = { ranked = {}, hidden = { missingPrice = {}, notProfitable = {}, outclassed = {}, slow = {} } }
  local Cooldown = ns.Cooldown
  local bestKnown = Cooldown.BestKnown(ctx.knownResults, ctx.cooldowns)
  for _, recipe in ipairs(unlearned or {}) do
    local result = ns.Profit.Evaluate(recipe, ctx)
    local recipeCost = Learn.RecipeCost(recipe.id, ctx)
    local entry = ctx.recipeMap and ctx.recipeMap[recipe.id]
    local skill = entry and entry.skill
    local cooldown = Cooldown.Of(recipe.id, ctx.cooldowns)
    local cooldownGroup = Cooldown.GroupOf(recipe, ctx.cooldowns)
    local rival = cooldownGroup and bestKnown[cooldownGroup] or nil
    local marginal = rival and result.profit and result.profit - rival.profit or nil
    local group = Learn.Group(result)
    if (group == "slow" or group == "ranked") and marginal ~= nil and marginal <= 0 then
      group = "outclassed"
    end
    local payoff = Learn.Payoff(recipeCost.gold, marginal or result.profit)
    local row = {
      result = result,
      recipe = recipe,
      recipeCost = recipeCost,
      payoff = payoff,
      skill = skill,
      tooHigh = skill ~= nil and recipe.professionRank ~= nil and skill > recipe.professionRank,
      group = group,
      cooldown = cooldown,
      rival = rival,
      marginal = marginal,
      payoffDays = cooldown and Cooldown.Days(payoff, cooldown.seconds) or nil,
    }
    local list = row.group == "ranked" and learn.ranked or learn.hidden[row.group]
    list[#list + 1] = row
  end
  learn.ranked = Learn.Sort(learn.ranked, Learn.DEFAULT_SORT, true)
  for group, rows in pairs(learn.hidden) do
    learn.hidden[group] = Learn.Sort(rows, "name", true)
  end
  return learn
end

-- The profession the recipe map files a recipe under, or nil.
function Learn.OwnerOf(recipeID, recipeMap)
  local entry = recipeMap and recipeMap[recipeID]
  return entry and entry.profID or nil
end
