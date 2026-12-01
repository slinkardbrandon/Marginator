local helper = require("spec.helper")

describe("Shopping", function()
  local Profit, Picks, Shopping

  before_each(function()
    local ns = helper.load()
    Profit, Picks, Shopping = ns.Profit, ns.Picks, ns.Shopping
  end)

  local function pickFor(recipe, ctx)
    return Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx)
  end

  describe("Requirements", function()
    it("multiplies each reagent by the suggested quantity", function()
      local recipe = helper.recipe(100, { { 2, 2 }, { 3, 1 } })
      local ctx = helper.ctx({
        auction = { [100] = 1000, [2] = 10, [3] = 10 },
        market = { [100] = { soldPerDay = 40 } },
      })
      local requirements = Shopping.Requirements({ pickFor(recipe, ctx) }, ctx)
      assert.are.equal(20, requirements[2].quantity)
      assert.are.equal(10, requirements[3].quantity)
      assert.are.equal("auction", requirements[2].source)
    end)

    it("counts a pick with no quantity as one craft", function()
      local recipe = helper.recipe(100, { { 2, 3 } })
      local ctx = helper.ctx({ auction = { [100] = 1000, [2] = 10 } })
      local requirements = Shopping.Requirements({ pickFor(recipe, ctx) }, ctx)
      assert.are.equal(3, requirements[2].quantity)
    end)

    it("marks vendor reagents", function()
      local recipe = helper.recipe(100, { { 2, 1 }, { 3, 1 } })
      local ctx = helper.ctx({
        auction = { [100] = 1000, [2] = 10 },
        vendor = { [3] = 5 },
      })
      local requirements = Shopping.Requirements({ pickFor(recipe, ctx) }, ctx)
      assert.are.equal("auction", requirements[2].source)
      assert.are.equal("vendor", requirements[3].source)
    end)

    it("sends a vendor-sold reagent to the vendor even when an auction is cheaper", function()
      local recipe = helper.recipe(100, { { 3, 1 } })
      local ctx = helper.ctx({
        auction = { [100] = 1000, [3] = 480 },
        vendor = { [3] = 500 },
      })
      local pick = pickFor(recipe, ctx)
      -- Cost still uses the cheaper auction price.
      assert.are.equal(480, pick.result.cost)
      local requirements = Shopping.Requirements({ pick }, ctx)
      assert.are.equal("vendor", requirements[3].source)
    end)

    it("replaces a reagent that is cheaper to craft with its own reagents", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local ctx = helper.ctx({
        auction = { [100] = 1000, [2] = 100, [3] = 10 },
        recipes = { top, sub },
        market = { [100] = { soldPerDay = 40 } },
      })
      local requirements = Shopping.Requirements({ pickFor(top, ctx) }, ctx)
      assert.is_nil(requirements[2])
      -- 10 crafts need 10 of item 2, each made from 2 of item 3
      assert.are.equal(20, requirements[3].quantity)
    end)

    it("rounds sub-crafts up to whole crafts of their yield", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } }, 4)
      local ctx = helper.ctx({
        auction = { [100] = 1000, [2] = 100, [3] = 10 },
        recipes = { top, sub },
        market = { [100] = { soldPerDay = 40 } },
      })
      local requirements = Shopping.Requirements({ pickFor(top, ctx) }, ctx)
      -- 10 of item 2 at 4 per craft is 3 crafts
      assert.are.equal(3, requirements[3].quantity)
    end)

    it("keeps a craftable reagent when buying it is cheaper", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local ctx = helper.ctx({
        auction = { [100] = 1000, [2] = 15, [3] = 10 },
        recipes = { top, sub },
      })
      local requirements = Shopping.Requirements({ pickFor(top, ctx) }, ctx)
      assert.are.equal(1, requirements[2].quantity)
      assert.is_nil(requirements[3])
    end)

    it("adds up a reagent shared by several picks", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 3 } })
      local ctx = helper.ctx({ auction = { [100] = 1000, [101] = 1000, [2] = 10 } })
      local requirements = Shopping.Requirements({ pickFor(first, ctx), pickFor(second, ctx) }, ctx)
      assert.are.equal(4, requirements[2].quantity)
    end)

    it("returns an empty table for no picks", function()
      assert.are.same({}, Shopping.Requirements({}, helper.ctx()))
    end)
  end)

  describe("ToBuy", function()
    local requirements = {
      [5] = { itemID = 5, quantity = 20, source = "auction" },
      [2] = { itemID = 2, quantity = 10, source = "vendor" },
      [9] = { itemID = 9, quantity = 4, source = "auction" },
    }
    local owned = { [5] = 8, [9] = 30 }
    local function getOwned(itemID) return owned[itemID] end

    it("subtracts what the player owns and orders by item ID", function()
      local list = Shopping.ToBuy(requirements, getOwned)
      assert.are.equal(3, #list)
      assert.are.same(
        { itemID = 2, source = "vendor", needed = 10, owned = 0, inBags = 0, fromBank = 0, toBuy = 10 },
        list[1]
      )
      assert.are.same(
        { itemID = 5, source = "auction", needed = 20, owned = 8, inBags = 8, fromBank = 0, toBuy = 12 },
        list[2]
      )
    end)

    it("reports what has to come out of the bank", function()
      -- Item 5: need 20, own 8, 3 of them in bags. Item 9: need 4, own 30, none in bags.
      local inBags = { [5] = 3 }
      local list = Shopping.ToBuy(requirements, getOwned, function(itemID) return inBags[itemID] end)
      assert.are.equal(3, list[2].inBags)
      assert.are.equal(5, list[2].fromBank)
      assert.are.equal(12, list[2].toBuy)
      assert.are.equal(0, list[3].inBags)
      assert.are.equal(4, list[3].fromBank)
      assert.are.equal(0, list[3].toBuy)
    end)

    it("needs nothing from the bank when the bags already cover it", function()
      local list = Shopping.ToBuy(requirements, getOwned, function() return 999 end)
      assert.are.equal(0, list[3].fromBank)
      assert.are.equal(30, list[3].inBags)
    end)

    it("never asks to buy a negative amount", function()
      local list = Shopping.ToBuy(requirements, getOwned)
      assert.are.equal(0, list[3].toBuy)
      assert.are.equal(30, list[3].owned)
    end)
  end)

  describe("Progress", function()
    local function pick(quantity, yield)
      return { quantity = quantity, result = { recipe = helper.recipe(100, { { 2, 1 } }, yield) } }
    end

    it("starts with everything remaining", function()
      assert.are.same({ target = 20, made = 0, remaining = 20, done = false }, Shopping.Progress(pick(20), 0))
    end)

    it("counts output already held as crafts made", function()
      assert.are.same({ target = 20, made = 7, remaining = 13, done = false }, Shopping.Progress(pick(20), 7))
    end)

    it("divides held output by the recipe yield", function()
      -- 30 oils at 2 per craft is 15 crafts
      assert.are.same({ target = 20, made = 15, remaining = 5, done = false }, Shopping.Progress(pick(20, 2), 30))
    end)

    it("is done once the target is covered, and never counts past it", function()
      assert.are.same({ target = 20, made = 20, remaining = 0, done = true }, Shopping.Progress(pick(20), 55))
    end)

    it("uses a target of one craft when the pick has no quantity", function()
      assert.are.same({ target = 1, made = 0, remaining = 1, done = false }, Shopping.Progress(pick(nil), 0))
      assert.is_true(Shopping.Progress(pick(nil), 3).done)
    end)

    it("treats a missing owned count as zero", function()
      assert.are.equal(20, Shopping.Progress(pick(20), nil).remaining)
    end)
  end)

  describe("Pending", function()
    local recipe = helper.recipe(100, { { 2, 1 } })
    local pick = { quantity = 20, result = { recipe = recipe } }

    it("returns a pick for the crafts that remain", function()
      local pending, progress = Shopping.Pending(pick, 7)
      assert.are.equal(13, pending.quantity)
      assert.are.equal(pick.result, pending.result)
      assert.are.equal(7, progress.made)
    end)

    it("does not change the original pick", function()
      Shopping.Pending(pick, 7)
      assert.are.equal(20, pick.quantity)
    end)

    it("returns nil when the pick is done", function()
      local pending, progress = Shopping.Pending(pick, 20)
      assert.is_nil(pending)
      assert.is_true(progress.done)
    end)
  end)

  describe("State", function()
    local function entry(toBuy, fromBank)
      return { toBuy = toBuy, fromBank = fromBank }
    end

    it("is ready when everything is in the bags", function()
      assert.are.equal("ready", Shopping.State({ entry(0, 0), entry(0, 0) }))
    end)

    it("is bank when everything is owned but some sits in the bank", function()
      assert.are.equal("bank", Shopping.State({ entry(0, 0), entry(0, 5) }))
    end)

    it("is shop when anything still has to be bought", function()
      assert.are.equal("shop", Shopping.State({ entry(0, 5), entry(3, 0) }))
    end)

    it("is ready for a recipe with no reagents", function()
      assert.are.equal("ready", Shopping.State({}))
    end)
  end)

  describe("CraftableNow", function()
    local function pick(quantity)
      return { quantity = quantity, result = { recipe = helper.recipe(100, { { 2, 2 }, { 3, 1 } }) } }
    end
    local function bags(counts)
      return function(itemID) return counts[itemID] end
    end

    it("covers the full quantity when the bags hold enough", function()
      assert.are.equal(10, Shopping.CraftableNow(pick(10), bags({ [2] = 20, [3] = 10 })))
    end)

    it("is limited by the scarcest reagent", function()
      assert.are.equal(3, Shopping.CraftableNow(pick(10), bags({ [2] = 7, [3] = 10 })))
    end)

    it("is zero when a reagent is missing", function()
      assert.are.equal(0, Shopping.CraftableNow(pick(10), bags({ [2] = 20 })))
    end)

    it("never exceeds the suggested quantity", function()
      assert.are.equal(10, Shopping.CraftableNow(pick(10), bags({ [2] = 999, [3] = 999 })))
    end)

    it("treats a missing quantity as one craft", function()
      assert.are.equal(1, Shopping.CraftableNow(pick(nil), bags({ [2] = 999, [3] = 999 })))
    end)
  end)

  describe("BankWithdrawals", function()
    it("lists only what has to come out of the bank", function()
      local wanted = Shopping.BankWithdrawals({
        { itemID = 2, fromBank = 0 },
        { itemID = 5, fromBank = 12 },
        { itemID = 9, fromBank = 4 },
      })
      assert.are.same({ [5] = 12, [9] = 4 }, wanted)
    end)
  end)

  describe("Totals", function()
    it("sums spend and profit across picks", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 2 } })
      local ctx = helper.ctx({
        auction = { [100] = 300, [101] = 1000, [2] = 100 },
        market = { [100] = { soldPerDay = 40 }, [101] = { soldPerDay = 8 } },
      })
      local picks = { pickFor(first, ctx), pickFor(second, ctx) }
      -- first: cost 100 x 10, profit 185 x 10. second: cost 200 x 2, profit 750 x 2.
      local spend, profit = Shopping.Totals(picks)
      assert.are.equal(1400, spend)
      assert.are.equal(3350, profit)
    end)

    it("returns zeros for no picks", function()
      local spend, profit = Shopping.Totals({})
      assert.are.equal(0, spend)
      assert.are.equal(0, profit)
    end)
  end)
end)
