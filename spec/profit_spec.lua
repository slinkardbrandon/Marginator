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

  describe("sale rate and score", function()
    it("returns nil score when sale rate is nil", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
      }))
      assert.is_nil(result.saleRate)
      assert.is_nil(result.score)
    end)

    it("computes score as profit x sale rate", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200, [2] = 100 },
        saleRate = { [100] = 0.5 },
      }))
      assert.are.equal(0.5, result.saleRate)
      assert.are.equal(45, result.score)
    end)

    it("returns nil score for an unknown recipe even with a sale rate", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local result = Profit.Evaluate(recipe, helper.ctx({
        auction = { [100] = 200 },
        saleRate = { [100] = 0.5 },
      }))
      assert.are.equal(0.5, result.saleRate)
      assert.is_nil(result.score)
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
end)
