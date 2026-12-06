local helper = require("spec.helper")

local EPSILON = 1e-9

describe("Farminator Fish", function()
  local Fish

  before_each(function()
    Fish = helper.loadFarminator().Fish
  end)

  describe("CatchChance", function()
    it("is 5 percent at the zone base and 50 percent 45 points over it", function()
      assert.near(0.5, Fish.CatchChance(250, 205), EPSILON)
      assert.near(0.05, Fish.CatchChance(205, 205), EPSILON)
    end)

    it("clamps to 1 above and 0 below", function()
      assert.are.equal(1, Fish.CatchChance(300, 205))
      assert.are.equal(1, Fish.CatchChance(400, 205))
      assert.are.equal(0, Fish.CatchChance(150, 205))
    end)
  end)

  describe("Resolve", function()
    it("gives the nil row the rest and leaves the input alone", function()
      local rows = { { itemID = 1, pct = 40 }, { itemID = 2, pct = nil } }
      local resolved = Fish.Resolve(rows)
      assert.near(40, resolved[1].share, EPSILON)
      assert.near(60, resolved[2].share, EPSILON)
      assert.are.equal(1, resolved[1].itemID)
      assert.is_nil(rows[1].share)
      assert.is_nil(rows[2].share)
      assert.is_nil(rows[2].pct)
    end)

    it("floors the rest at 0 when the named rows pass 100", function()
      local resolved = Fish.Resolve({ { itemID = 1, pct = 70 }, { itemID = 2, pct = 50 }, { itemID = 3 } })
      assert.are.equal(0, resolved[3].share)
    end)
  end)

  describe("WaterValue", function()
    local rows = { { itemID = 1, share = 40 }, { itemID = 2, share = 60 } }
    local prices = { [1] = 100 }
    local function price(itemID) return prices[itemID] end

    it("sums share times price over priced rows", function()
      local value, pricedShare = Fish.WaterValue(rows, price, 1)
      assert.near(40, value, EPSILON)
      assert.near(40, pricedShare, EPSILON)
    end)

    it("scales value by catch chance but not pricedShare", function()
      local value, pricedShare = Fish.WaterValue(rows, price, 0.5)
      assert.near(20, value, EPSILON)
      assert.near(40, pricedShare, EPSILON)
    end)
  end)
end)
