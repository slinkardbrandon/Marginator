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
