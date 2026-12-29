local helper = require("spec.helper")

describe("Profit", function()
  local Profit

  before_each(function()
    Profit = helper.load().Profit
  end)

  describe("revenue and cost", function()
    it("computes revenue as output price x yield x afterCut, floored", function()
      local recipe = helper.recipe(100, {}, 1)
      local result = Profit.Evaluate(recipe, helper.ctx({ auction = { [100] = 333 } }))
      -- 333 * 0.95 = 316.35
      assert.are.equal(316, result.revenue)
    end)

    it("exposes the revenue calculation for other prices", function()
      assert.are.equal(316, Profit.Revenue(333, 1, 0.95))
      assert.are.equal(2850, Profit.Revenue(1000, 3, 0.95))
      assert.are.equal(95, Profit.Revenue(100, 1, 0.95))
    end)

    it("multiplies revenue by the recipe yield", function()
      local recipe = helper.recipe(100, {}, 3)
      local result = Profit.Evaluate(recipe, helper.ctx({ auction = { [100] = 1000 } }))
      assert.are.equal(2850, result.revenue)
    end)

    it("computes cost as the sum of reagent unit cost x quantity, rounded up", function()
      local recipe = helper.recipe(100, { { 2, 3 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 1000 },
        vendor = { [2] = 4.6 },
      }))
      -- 4.6 * 3 = 13.8
      assert.are.equal(14, result.cost)
    end)

    it("does not round a whole-copper cost up because of float error", function()
      local recipe = helper.recipe(100, { { 2, 5 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 1000 },
        vendor = { [2] = 4.6 },
      }))
      -- 4.6 * 5 is 23 on paper, 23.000000000000004 in floating point
      assert.are.equal(23, result.cost)
    end)

    it("computes profit as revenue minus cost", function()
      local recipe = helper.recipe(100, { { 2, 2 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 1000, [2] = 100 },
      }))
      assert.are.equal(950, result.revenue)
      assert.are.equal(200, result.cost)
      assert.are.equal(750, result.profit)
    end)
  end)

  describe("buy price", function()
    it("uses the vendor price when it is lower than the auction price", function()
      local cost, source = Profit.UnitCost(2, helper.ctx({
        auction = { [2] = 50 },
        vendor = { [2] = 10 },
      }), {}, 1)
      assert.are.equal(10, cost)
      assert.are.equal("vendor", source)
    end)

    it("uses the auction price when it is lower than the vendor price", function()
      local cost, source = Profit.UnitCost(2, helper.ctx({
        auction = { [2] = 5 },
        vendor = { [2] = 10 },
      }), {}, 1)
      assert.are.equal(5, cost)
      assert.are.equal("auction", source)
    end)

    it("uses the auction price when the reagent has no vendor price", function()
      local cost, source = Profit.UnitCost(2, helper.ctx({ auction = { [2] = 50 } }), {}, 1)
      assert.are.equal(50, cost)
      assert.are.equal("auction", source)
    end)

    it("prefers vendor over auction on a tie", function()
      local cost, source = Profit.UnitCost(2, helper.ctx({
        auction = { [2] = 10 },
        vendor = { [2] = 10 },
      }), {}, 1)
      assert.are.equal(10, cost)
      assert.are.equal("vendor", source)
    end)

    it("returns nil when the item has no price and no recipe", function()
      local cost, source = Profit.UnitCost(2, helper.ctx(), {}, 1)
      assert.is_nil(cost)
      assert.is_nil(source)
    end)
  end)

  describe("unknown recipes", function()
    it("marks a recipe unknown when the output has no auction price", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({ auction = { [2] = 10 } }))
      assert.are.equal("unknown", result.status)
      assert.is_nil(result.revenue)
      assert.is_nil(result.profit)
      assert.is_nil(result.margin)
      assert.are.equal(10, result.cost)
    end)

    it("marks a recipe unknown when any reagent has no vendor, auction or craft cost", function()
      local recipe = helper.recipe(100, { { 2, 1 }, { 3, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 1000, [2] = 10 },
      }))
      assert.are.equal("unknown", result.status)
      assert.is_nil(result.cost)
      assert.is_nil(result.profit)
      assert.is_nil(result.margin)
      assert.are.equal(950, result.revenue)
    end)

    it("still reports the reagents it could price", function()
      local recipe = helper.recipe(100, { { 2, 1 }, { 3, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 1000, [2] = 10 },
      }))
      assert.are.equal(10, result.reagents[1].unitCost)
      assert.are.equal("auction", result.reagents[1].source)
      assert.is_nil(result.reagents[2].unitCost)
      assert.is_nil(result.reagents[2].source)
    end)
  end)

  describe("chains", function()
    it("costs a same-profession reagent at the craft cost when crafting is cheaper", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [2] = 100, [3] = 10 },
        recipes = { top, sub },
      }))
      assert.are.equal(20, result.cost)
      assert.are.equal(20, result.reagents[1].unitCost)
      assert.are.equal("craft", result.reagents[1].source)
    end)

    it("keeps the buy price when buying a craftable reagent is cheaper", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [2] = 15, [3] = 10 },
        recipes = { top, sub },
      }))
      assert.are.equal(15, result.cost)
      assert.are.equal("auction", result.reagents[1].source)
    end)

    it("keeps the buy price when buying and crafting cost the same", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [2] = 20, [3] = 10 },
        recipes = { top, sub },
      }))
      assert.are.equal(20, result.cost)
      assert.are.equal("auction", result.reagents[1].source)
    end)

    it("uses the craft cost when the reagent cannot be bought", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [3] = 10 },
        recipes = { top, sub },
      }))
      assert.are.equal(20, result.cost)
      assert.are.equal("craft", result.reagents[1].source)
    end)

    it("divides a sub-recipe's cost by its yield when costing one unit", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } }, 5)
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [2] = 100, [3] = 10 },
        recipes = { top, sub },
      }))
      -- (10 * 2) / 5 = 4
      assert.are.equal(4, result.reagents[1].unitCost)
      assert.are.equal(4, result.cost)
    end)

    it("terminates on cyclic recipes and falls back to the buy price", function()
      local a = helper.recipe(1, { { 2, 1 } })
      local b = helper.recipe(2, { { 1, 1 } })
      local result = Profit.Evaluate(a, helper.ctx({
        auction = { [1] = 500, [2] = 50 },
        recipes = { a, b },
      }))
      assert.are.equal(50, result.cost)
      assert.are.equal("auction", result.reagents[1].source)
    end)

    it("does not cost a reagent through a recipe that needs the item being made", function()
      local a = helper.recipe(1, { { 2, 1 } })
      local b = helper.recipe(2, { { 1, 1 } })
      -- Item 2 cannot be bought. Its only recipe needs item 1, which is on
      -- the path, so item 1 is costed at its buy price and never re-crafted.
      local result = Profit.Evaluate(a, helper.ctx({
        auction = { [1] = 500 },
        recipes = { a, b },
      }))
      assert.are.equal(500, result.cost)
      assert.are.equal("craft", result.reagents[1].source)
    end)

    -- Chain: 100 needs 1, 1 is made from 2, 2 from 3 ... 5 from 6.
    local function chain()
      local recipes = { helper.recipe(100, { { 1, 1 } }) }
      for item = 1, 5 do
        recipes[#recipes + 1] = helper.recipe(item, { { item + 1, 1 } })
      end
      return recipes
    end

    it("uses a craft cost for a reagent five craft levels down", function()
      local recipes = chain()
      local result = Profit.Evaluate(recipes[1], helper.ctx({
        auction = { [100] = 1000, [6] = 10 },
        recipes = recipes,
      }))
      assert.are.equal(10, result.cost)
      assert.are.equal("craft", result.reagents[1].source)
    end)

    it("ignores a craft cost six craft levels down", function()
      local recipes = chain()
      recipes[#recipes + 1] = helper.recipe(6, { { 7, 1 } })
      local result = Profit.Evaluate(recipes[1], helper.ctx({
        auction = { [100] = 1000, [7] = 1 },
        recipes = recipes,
      }))
      assert.are.equal("unknown", result.status)
      assert.is_nil(result.cost)
    end)

    it("honours a smaller maxDepth", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } })
      local result = Profit.Evaluate(top, helper.ctx({
        auction = { [100] = 1000, [2] = 100, [3] = 10 },
        recipes = { top, sub },
        maxDepth = 0,
      }))
      assert.are.equal(100, result.cost)
      assert.are.equal("auction", result.reagents[1].source)
    end)
  end)

  describe("status and margin", function()
    local function evaluate(outputPrice, reagentPrice)
      local recipe = helper.recipe(100, { { 2, 1 } })
      return Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = outputPrice, [2] = reagentPrice },
      }))
    end

    it("classifies a healthy margin as profit", function()
      local result = evaluate(200, 100)
      assert.are.equal(90, result.profit)
      assert.are.equal("profit", result.status)
    end)

    it("classifies a margin below the threshold as thin", function()
      -- 110 * 0.95 = 104.5 -> 104, profit 4, margin 0.04
      local result = evaluate(110, 100)
      assert.are.equal(4, result.profit)
      assert.are.equal("thin", result.status)
    end)

    it("classifies negative profit as loss", function()
      local result = evaluate(100, 100)
      assert.are.equal(-5, result.profit)
      assert.are.equal("loss", result.status)
    end)

    it("classifies zero profit as thin", function()
      local result = evaluate(100, 95)
      assert.are.equal(0, result.profit)
      assert.are.equal(0, result.margin)
      assert.are.equal("thin", result.status)
    end)

    it("uses the thin threshold from the context", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
        thinMargin = 0.95,
      }))
      assert.are.equal("thin", result.status)
    end)

    it("computes margin as profit over cost", function()
      local result = evaluate(200, 100)
      assert.are.equal(0.9, result.margin)
    end)

    it("returns nil margin when cost is zero", function()
      local recipe = helper.recipe(100, {})
      local result = Profit.Evaluate(recipe, helper.ctx({ auction = { [100] = 100 } }))
      assert.are.equal(0, result.cost)
      assert.is_nil(result.margin)
      assert.are.equal("profit", result.status)
    end)
  end)

  describe("sale rate", function()
    it("returns nil sale rate when none is known", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
      }))
      assert.is_nil(result.saleRate)
    end)

    it("reports the sale rate of the crafted item", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
        saleRate = { [100] = 0.5, [2] = 0.9 },
      }))
      assert.are.equal(0.5, result.saleRate)
    end)

    local function withSaleRate(rate, threshold)
      local recipe = helper.recipe(100, { { 2, 1 } })
      return Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
        saleRate = { [100] = rate },
        slowSaleRate = threshold,
      }))
    end

    it("flags a recipe as slow when its sale rate is under the threshold", function()
      assert.is_true(withSaleRate(0.39).slow)
    end)

    it("does not flag a recipe at or above the threshold", function()
      assert.is_false(withSaleRate(0.4).slow)
      assert.is_false(withSaleRate(0.9).slow)
    end)

    it("does not flag a recipe with no sale rate", function()
      assert.is_false(withSaleRate(nil).slow)
    end)

    it("uses the slow threshold from the context", function()
      assert.is_true(withSaleRate(0.5, 0.6).slow)
    end)

    it("reports the sale rate for an unknown recipe", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200 },
        saleRate = { [100] = 0.5 },
      }))
      assert.are.equal("unknown", result.status)
      assert.are.equal(0.5, result.saleRate)
    end)
  end)

  describe("EvaluateAll", function()
    it("returns one result per recipe, in order", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 2 } })
      local results = Profit.EvaluateAll({ first, second }, helper.ctx({
        auction = { [100] = 200, [101] = 400, [2] = 100 },
      }))
      assert.are.equal(2, #results)
      assert.are.equal(first, results[1].recipe)
      assert.are.equal(second, results[2].recipe)
      assert.are.equal(90, results[1].profit)
      assert.are.equal(180, results[2].profit)
    end)
  end)

  describe("sell price", function()
    -- Item 100 from one of item 2; the reagent costs 100.
    local function evaluate(listed, usual)
      local recipe = helper.recipe(100, { { 2, 1 } })
      return Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = listed, [2] = 100 },
        usual = { [100] = usual },
      }))
    end

    it("prices revenue at the listing when it is within the spike limit", function()
      local result = evaluate(300, 200)
      assert.are.equal(285, result.revenue)
      assert.is_true(result.sale.spike)
      assert.is_false(result.sale.capped)
    end)

    it("prices revenue at usual when the listing is past the spike limit", function()
      local result = evaluate(400, 200)
      assert.are.equal(190, result.revenue)
      assert.are.equal(90, result.profit)
      assert.is_true(result.sale.capped)
    end)

    it("prices revenue at the listing and flags bait when the listing is bait", function()
      local result = evaluate(100, 400)
      assert.are.equal(95, result.revenue)
      assert.are.equal(-5, result.profit)
      assert.is_true(result.sale.bait)
    end)

    it("prices revenue at the recent price when nothing is listed", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [2] = 100 }, usual = { [100] = 400 }, recent = { [100] = 200 },
      }))
      assert.are.equal(190, result.revenue)
      assert.are.equal(90, result.profit)
      assert.is_true(result.sale.fallback)
    end)

    it("prices a reagent at its recent price when nothing is listed", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200 }, recent = { [2] = 100 },
      }))
      assert.are.equal(100, result.cost)
      assert.are.equal(90, result.profit)
    end)

    it("leaves revenue nil when nothing is listed, even with a usual price", function()
      local result = evaluate(nil, 200)
      assert.is_nil(result.revenue)
      assert.is_nil(result.sale)
      assert.are.equal("unknown", result.status)
    end)

    it("takes the sale price from getSale, not from the listing", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [100] = 300, [2] = 100 } })
      local sale = { price = 1000 }
      ctx.getSale = function(itemID) return itemID == 100 and sale or nil end
      local result = Profit.Evaluate(recipe, ctx)
      assert.are.equal(sale, result.sale)
      assert.are.equal(950, result.revenue)
      assert.are.equal(100, result.cost)
    end)

    it("has no revenue without a sale, even with a listing", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [100] = 300, [2] = 100 } })
      ctx.getSale = function() return nil end
      local result = Profit.Evaluate(recipe, ctx)
      assert.is_nil(result.revenue)
      assert.are.equal("unknown", result.status)
    end)
  end)

  describe("make-vs-buy per profession", function()
    -- Item 2 costs 1000 to buy. Alchemy (171) crafts it from 3 x item 3 (10
    -- each); Tailoring (197) crafts it from 1 x item 4 (5 each).
    local function setup()
      local top = helper.recipe(100, { { 2, 1 } })
      top.professionID = 197
      local alchemy = helper.recipe(2, { { 3, 3 } })
      local tailoring = helper.recipe(2, { { 4, 1 } })
      local indexes = { [171] = { [2] = alchemy }, [197] = { [2] = tailoring } }
      local ctx = helper.ctx({ auction = { [100] = 5000, [2] = 1000, [3] = 10, [4] = 5 } })
      ctx.recipesByOutputFor = function(professionID) return indexes[professionID] or {} end
      return top, ctx
    end

    it("ignores another profession's recipe for the same reagent when recipesByOutputFor is set", function()
      local top, ctx = setup()
      ctx.recipesByOutput = { [2] = helper.recipe(2, { { 3, 3 } }) }
      local result = Profit.Evaluate(top, ctx)
      assert.are.equal(5, result.reagents[1].unitCost)
      assert.are.equal("craft", result.reagents[1].source)
    end)

    it("prices make-vs-buy without throwing when ctx has only recipesByOutputFor", function()
      local top, ctx = setup()
      ctx.recipesByOutput = nil
      local result = Profit.Evaluate(top, ctx)
      assert.are.equal(5, result.cost)
    end)

    it("buys when the recipe's profession has no index", function()
      local top, ctx = setup()
      ctx.recipesByOutput = nil
      top.professionID = 333
      assert.are.equal(1000, Profit.Evaluate(top, ctx).cost)
    end)

    it("leaves callers that pass only recipesByOutput unchanged", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 3 } })
      local ctx = helper.ctx({ auction = { [100] = 5000, [2] = 1000, [3] = 10 }, recipes = { top, sub } })
      assert.are.equal(30, Profit.Evaluate(top, ctx).cost)
      assert.are.equal(30, Profit.UnitCost(2, ctx, {}, 1))
    end)
  end)

  describe("BreakEven", function()
    it("returns ceil(cost / (yield * afterCut))", function()
      assert.are.equal(106, Profit.BreakEven(100, 1, 0.95))
    end)

    it("halves for yield 2", function()
      assert.are.equal(53, Profit.BreakEven(100, 2, 0.95))
    end)

    it("returns nil for a nil cost, and 0 for a cost of 0", function()
      assert.is_nil(Profit.BreakEven(nil, 1, 0.95))
      assert.are.equal(0, Profit.BreakEven(0, 1, 0.95))
    end)

    it("returns nil when yield or afterCut is not positive", function()
      assert.is_nil(Profit.BreakEven(100, 0, 0.95))
      assert.is_nil(Profit.BreakEven(100, -1, 0.95))
      assert.is_nil(Profit.BreakEven(100, 1, 0))
      assert.is_nil(Profit.BreakEven(100, 1, nil))
      assert.is_nil(Profit.BreakEven(100, nil, 0.95))
    end)
  end)

  describe("PerItem", function()
    local function perItem(listing, yield, reagent, usual)
      local recipe = helper.recipe(100, { { 2, 1 } }, yield)
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = listing, [2] = reagent },
        usual = { [100] = usual },
      }))
      return Profit.PerItem(result, 0.95)
    end

    it("gives cost, listing, sale price, cut, profit and break-even per item", function()
      local per = perItem(300, 1, 100)
      assert.are.equal(100, per.costPerItem)
      assert.are.equal(300, per.listed)
      assert.are.equal(300, per.salePrice)
      assert.are.equal(15, per.cutPerItem)
      assert.are.equal(185, per.profitPerItem)
      assert.are.equal(106, per.breakEven)
    end)

    it("divides by yield", function()
      local per = perItem(300, 2, 100)
      assert.are.equal(50, per.costPerItem)
      assert.are.equal(15, per.cutPerItem)
      assert.are.equal(235, per.profitPerItem)
      assert.are.equal(53, per.breakEven)
    end)

    it("rounds costPerItem up", function()
      assert.are.equal(51, perItem(300, 2, 101).costPerItem)
    end)

    it("has lines that add up to the sale price", function()
      local per = perItem(301, 1, 100)
      assert.are.equal(15, per.cutPerItem)
      assert.are.equal(186, per.profitPerItem)
      assert.are.equal(301, per.cutPerItem + per.profitPerItem + per.costPerItem)
    end)

    it("prices cut and profit at the sale price, not the listing, when capped", function()
      local per = perItem(300, 1, 100, 150)
      assert.are.equal(300, per.listed)
      assert.are.equal(150, per.salePrice)
      assert.are.equal(7, per.cutPerItem)
      assert.are.equal(43, per.profitPerItem)
    end)

    it("leaves sale fields nil with no listing, and still gives cost and break-even", function()
      local per = perItem(nil, 1, 100)
      assert.is_nil(per.salePrice)
      assert.is_nil(per.listed)
      assert.is_nil(per.cutPerItem)
      assert.is_nil(per.profitPerItem)
      assert.are.equal(100, per.costPerItem)
      assert.are.equal(106, per.breakEven)
    end)

    it("leaves cost, profit and break-even nil when a reagent has no price", function()
      local per = perItem(300, 1, nil)
      assert.is_nil(per.costPerItem)
      assert.is_nil(per.profitPerItem)
      assert.is_nil(per.breakEven)
      assert.are.equal(300, per.salePrice)
      assert.are.equal(15, per.cutPerItem)
    end)
  end)
  describe("AfterCutTotals", function()
    it("takes the cut off both totals, rounding down", function()
      local onSale, pending = Profit.AfterCutTotals(100000, 25003, 0.95)
      assert.are.equal(95000, onSale)
      assert.are.equal(23752, pending)
    end)

    it("is nil, nil when the cut or a total is unknown", function()
      local a, b = Profit.AfterCutTotals(100000, 25003, nil)
      assert.is_nil(a)
      assert.is_nil(b)
      a, b = Profit.AfterCutTotals(100000, "lots", 0.95)
      assert.is_nil(a)
      assert.is_nil(b)
      a, b = Profit.AfterCutTotals(nil, 0, 0.95)
      assert.is_nil(a)
      assert.is_nil(b)
    end)
  end)
end)
