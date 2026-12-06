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

    it("gives a row that is not biting 0 and its share to the rest", function()
      local rows = { { itemID = 1, pct = 40 }, { itemID = 2, pct = 20 }, { itemID = 3 } }
      local resolved = Fish.Resolve(rows, function(row) return row.itemID ~= 2 end)
      assert.near(40, resolved[1].share, EPSILON)
      assert.are.equal(0, resolved[2].share)
      assert.near(60, resolved[3].share, EPSILON)
    end)
  end)

  describe("Period", function()
    it("splits the day into four 6 hour periods", function()
      assert.are.equal(1, Fish.Period(0))
      assert.are.equal(1, Fish.Period(5))
      assert.are.equal(2, Fish.Period(6))
      assert.are.equal(3, Fish.Period(12))
      assert.are.equal(3, Fish.Period(17))
      assert.are.equal(4, Fish.Period(23))
    end)
  end)

  describe("IsWinter", function()
    it("runs from Sep 23 to Mar 19", function()
      assert.is_false(Fish.IsWinter(9, 22))
      assert.is_true(Fish.IsWinter(9, 23))
      assert.is_true(Fish.IsWinter(12, 6))
      assert.is_true(Fish.IsWinter(3, 19))
      assert.is_false(Fish.IsWinter(3, 20))
      assert.is_false(Fish.IsWinter(7, 1))
    end)
  end)

  describe("Bites", function()
    local NIGHT = { periods = { 1, 2, 4 } }
    local DAY = { periods = { 2, 3, 4 } }
    local WINTER = { periods = { 2, 3, 4 }, season = "winter" }
    local SUMMER = { periods = { 2, 3, 4 }, season = "summer" }
    local function at(hour, month, day)
      return { hour = hour, month = month or 7, day = day or 1 }
    end

    it("lets a fish with no rule, or any fish without a clock, bite", function()
      assert.is_true(Fish.Bites(nil, at(14)))
      assert.is_true(Fish.Bites(NIGHT, nil))
      assert.is_true(Fish.Bites(WINTER, nil))
    end)

    it("bites only in the rule's periods", function()
      assert.is_false(Fish.Bites(NIGHT, at(14)))
      assert.is_true(Fish.Bites(NIGHT, at(2)))
      assert.is_true(Fish.Bites(NIGHT, at(8)))
      assert.is_false(Fish.Bites(DAY, at(2)))
      assert.is_true(Fish.Bites(DAY, at(14)))
      assert.is_true(Fish.Bites(DAY, at(20)))
    end)

    it("bites only in the rule's season", function()
      assert.is_true(Fish.Bites(WINTER, at(14, 12, 6)))
      assert.is_false(Fish.Bites(SUMMER, at(14, 12, 6)))
      assert.is_true(Fish.Bites(SUMMER, at(14, 7, 1)))
      assert.is_false(Fish.Bites(WINTER, at(14, 7, 1)))
      assert.is_false(Fish.Bites(WINTER, at(2, 12, 6)))
    end)

    it("treats a season with no periods as all day", function()
      assert.is_true(Fish.Bites({ season = "winter" }, at(2, 12, 6)))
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
