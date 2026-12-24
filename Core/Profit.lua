local _, ns = ...

-- Pure profit math. No WoW globals: everything comes in through `ctx`.
--
-- ctx = {
--   getAuctionPrice = function(itemID) -> copper|nil,
--   getVendorPrice  = function(itemID) -> copper|nil (may be fractional),
--   getSaleRate     = function(itemID) -> number 0..1|nil,
--   recipesByOutput = { [itemID] = Recipe },
--   recipesByOutputFor = function(professionID) -> { [itemID] = Recipe }
--                     (optional; wins over recipesByOutput, so make-vs-buy
--                     only crafts parts in the recipe's own profession),
--   afterCut = number, thinMargin = number, maxDepth = number,
--   slowSaleRate = number|nil (sale rate below this marks a slow seller),
--   spikeLimit = number|nil (Price.Sell; nil means its default),
--   getUsualPrice   = function(itemID) -> copper|nil, "market"|"history"|nil
--                     (optional; the price a listing is judged against),
--   getRecentPrice  = function(itemID) -> copper|nil (optional; the recent
--                     scan median, used when nothing is listed),
-- }
local Profit = {}
ns.Profit = Profit

-- Guards rounding against float error: 4.6 * 5 is 23.000000000000004.
local EPSILON = 1e-9

local function buyCost(itemID, ctx)
  local vendor = ctx.getVendorPrice(itemID)
  local auction = ctx.getAuctionPrice(itemID)
  if auction == nil and ctx.getRecentPrice then
    auction = ctx.getRecentPrice(itemID)
  end
  if vendor and auction then
    if auction < vendor then
      return auction, "auction"
    end
    return vendor, "vendor"
  elseif vendor then
    return vendor, "vendor"
  elseif auction then
    return auction, "auction"
  end
  return nil, nil
end

-- The make-vs-buy index for one recipe: its own profession's when ctx has
-- recipesByOutputFor, else ctx.recipesByOutput, else none.
function Profit.IndexFor(recipe, ctx)
  if ctx.recipesByOutputFor then
    return ctx.recipesByOutputFor(recipe and recipe.professionID) or {}
  end
  return ctx.recipesByOutput or {}
end

-- Cost of one unit of `itemID`, and where it comes from.
-- `visited` is the set of item IDs on the current path. `depth` is the craft
-- level of `itemID` below the top recipe; direct reagents are depth 1.
-- `index` is the make-vs-buy index (Profit.IndexFor); nil means
-- ctx.recipesByOutput.
function Profit.UnitCost(itemID, ctx, visited, depth, index)
  index = index or ctx.recipesByOutput or {}
  local buy, buySource = buyCost(itemID, ctx)

  local craft
  local recipe = index[itemID]
  if recipe and not visited[itemID] and depth <= ctx.maxDepth then
    local path = {}
    for id in pairs(visited) do
      path[id] = true
    end
    path[itemID] = true

    local total = 0
    for _, reagent in ipairs(recipe.reagents) do
      local unitCost = Profit.UnitCost(reagent.itemID, ctx, path, depth + 1, index)
      if not unitCost then
        total = nil
        break
      end
      total = total + unitCost * reagent.quantity
    end

    if total then
      craft = total / recipe.yield
    end
  end

  if craft and (not buy or craft < buy) then
    return craft, "craft"
  end
  if buy then
    return buy, buySource
  end
  return nil, nil
end

-- What one craft brings in at `price` per item, after the auction house cut.
function Profit.Revenue(price, yield, afterCut)
  return math.floor(price * yield * afterCut + EPSILON)
end

-- Auctionator's cancelling totals (gross copper on sale and pending) after the
-- auction house cut. Nil, nil when the cut or either total is unknown.
function Profit.AfterCutTotals(onSale, pending, afterCut)
  if type(onSale) ~= "number" or type(pending) ~= "number" or type(afterCut) ~= "number" then
    return nil, nil
  end
  return Profit.Revenue(onSale, 1, afterCut), Profit.Revenue(pending, 1, afterCut)
end

-- The lowest per-item listing that still covers `cost` (one craft's reagents)
-- after the auction house cut. Deposits are not included.
function Profit.BreakEven(cost, yield, afterCut)
  if type(cost) ~= "number" or type(yield) ~= "number" or type(afterCut) ~= "number" then
    return nil
  end
  if yield <= 0 or afterCut <= 0 then
    return nil
  end
  return math.ceil(cost / (yield * afterCut) - EPSILON) + 0
end

-- One Evaluate result broken down per item, in whole copper. Cut and profit
-- use the sale price, so cut + profit + cost adds up to it. Any field is nil
-- when its inputs are unknown.
function Profit.PerItem(result, afterCut)
  local yield = result.recipe.yield
  local per = {}
  if result.cost then
    per.costPerItem = math.ceil(result.cost / yield - EPSILON) + 0
  end
  if result.sale then
    per.listed = result.sale.listed
    per.salePrice = result.sale.price
  end
  if per.salePrice then
    per.cutPerItem = math.floor(per.salePrice * (1 - afterCut) + EPSILON)
  end
  if per.salePrice and per.costPerItem then
    per.profitPerItem = per.salePrice - per.cutPerItem - per.costPerItem
  end
  per.breakEven = Profit.BreakEven(result.cost, yield, afterCut)
  return per
end

local function statusOf(result, ctx)
  if result.cost == nil or result.revenue == nil then
    return "unknown"
  end
  if result.profit < 0 then
    return "loss"
  end
  if result.margin ~= nil and result.margin < ctx.thinMargin then
    return "thin"
  end
  return "profit"
end

function Profit.Evaluate(recipe, ctx)
  local result = { recipe = recipe, reagents = {} }
  local visited = { [recipe.outputItemID] = true }
  local byOutput = Profit.IndexFor(recipe, ctx)

  local total = 0
  for index, reagent in ipairs(recipe.reagents) do
    local unitCost, source = Profit.UnitCost(reagent.itemID, ctx, visited, 1, byOutput)
    result.reagents[index] = {
      itemID = reagent.itemID,
      quantity = reagent.quantity,
      unitCost = unitCost,
      source = source,
    }
    if total and unitCost then
      total = total + unitCost * reagent.quantity
    else
      total = nil
    end
  end

  if total then
    -- `+ 0` turns the -0 that math.ceil gives for a zero total into 0.
    result.cost = math.ceil(total - EPSILON) + 0
  end

  local usual, usualSource
  if ctx.getUsualPrice then
    usual, usualSource = ctx.getUsualPrice(recipe.outputItemID)
  end
  local recent = ctx.getRecentPrice and ctx.getRecentPrice(recipe.outputItemID)
  result.sale = ns.Price.Sell(ctx.getAuctionPrice(recipe.outputItemID), usual, usualSource, ctx.spikeLimit, recent)
  if result.sale then
    result.revenue = Profit.Revenue(result.sale.price, recipe.yield, ctx.afterCut)
  end

  if result.cost and result.revenue then
    result.profit = result.revenue - result.cost
    if result.cost ~= 0 then
      result.margin = result.profit / result.cost
    end
  end

  result.saleRate = ctx.getSaleRate(recipe.outputItemID)
  -- A slow seller has a known sale rate under the threshold. No sale rate
  -- (TSM absent, or no data for the item) is never slow.
  result.slow = result.saleRate ~= nil
    and ctx.slowSaleRate ~= nil
    and result.saleRate < ctx.slowSaleRate

  result.status = statusOf(result, ctx)
  return result
end

function Profit.EvaluateAll(recipes, ctx)
  local results = {}
  for index, recipe in ipairs(recipes) do
    results[index] = Profit.Evaluate(recipe, ctx)
  end
  return results
end
