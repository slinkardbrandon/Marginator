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

  describe("CycleSeconds", function()
    it("is the average bite wait plus 3.5 once there are 5 samples", function()
      local seconds, measured = Fish.CycleSeconds({ 6, 7, 8, 9, 10 })
      assert.near(11.5, seconds, EPSILON)
      assert.is_true(measured)
    end)

    it("assumes a 10 second wait with fewer than 5 samples or none", function()
      local seconds, measured = Fish.CycleSeconds({ 6, 7, 8, 9 })
      assert.near(13.5, seconds, EPSILON)
      assert.is_false(measured)
      assert.near(13.5, (Fish.CycleSeconds(nil)), EPSILON)
    end)

    it("ignores samples that are not positive numbers", function()
      local seconds, measured = Fish.CycleSeconds({ 8, 8, 8, 8, "x", -1 })
      assert.near(13.5, seconds, EPSILON)
      assert.is_false(measured)
    end)
  end)

  describe("PerHour", function()
    it("scales copper per cast by casts per hour", function()
      assert.near(3000, Fish.PerHour(10, 12), EPSILON)
    end)
  end)
end)
