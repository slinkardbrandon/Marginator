local helper = require("spec.helper")

describe("Sourcing", function()
  local Sourcing

  before_each(function()
    Sourcing = helper.load().Sourcing
  end)

  local function buy(overrides, recent)
    local ctx = helper.ctx(overrides)
    if recent then
      ctx.getRecentPrice = function(itemID) return recent[itemID] end
    end
    return Sourcing.Buy(2, ctx)
  end

  describe("Premium", function()
    it("defaults when unset", function()
      assert.are.equal(Sourcing.DEFAULT_PREMIUM, Sourcing.Premium({}))
    end)

    it("counts a negative premium as 0", function()
      assert.are.equal(0, Sourcing.Premium({ vendorPremium = -0.5 }))
    end)

    it("keeps a set premium", function()
      assert.are.equal(0.25, Sourcing.Premium({ vendorPremium = 0.25 }))
    end)
  end)

  describe("Buy", function()
    it("buys from the vendor when nothing is listed", function()
      local price, source = buy({ vendor = { [2] = 10 } })
      assert.are.equal(10, price)
      assert.are.equal("vendor", source)
    end)

    it("buys from the vendor when the auction costs more", function()
      local price, source = buy({ vendor = { [2] = 10 }, auction = { [2] = 12 } })
      assert.are.equal(10, price)
      assert.are.equal("vendor", source)
    end)

    it("buys at auction when it undercuts the vendor", function()
      local price, source = buy({ vendor = { [2] = 10 }, auction = { [2] = 8 } })
      assert.are.equal(8, price)
      assert.are.equal("auction", source)
    end)

    it("prefers the vendor on a tie with no premium", function()
      local _, source = buy({ vendor = { [2] = 10 }, auction = { [2] = 10 } })
      assert.are.equal("vendor", source)
    end)

    it("pays up to the premium over the vendor to skip the run", function()
      local price, source = buy({ vendor = { [2] = 10 }, auction = { [2] = 11 }, vendorPremium = 0.2 })
      assert.are.equal(11, price)
      assert.are.equal("auction", source)
    end)

    it("goes to the vendor at exactly the premium limit", function()
      local _, source = buy({ vendor = { [2] = 10 }, auction = { [2] = 12 }, vendorPremium = 0.2 })
      assert.are.equal("vendor", source)
    end)

    it("ignores the recent median for a vendor item", function()
      local price, source = buy({ vendor = { [2] = 10 } }, { [2] = 3 })
      assert.are.equal(10, price)
      assert.are.equal("vendor", source)
    end)

    it("uses the recent median for an item no vendor sells when nothing is listed", function()
      local price, source = buy({}, { [2] = 30 })
      assert.are.equal(30, price)
      assert.are.equal("auction", source)
    end)

    it("prefers the live listing over the recent median", function()
      local price = buy({ auction = { [2] = 40 } }, { [2] = 30 })
      assert.are.equal(40, price)
    end)

    it("treats a limited-stock vendor item as auction only", function()
      local ctx = helper.ctx({ vendor = { [2] = 10 }, auction = { [2] = 50 } })
      ctx.isAlwaysStocked = function() return false end
      local price, source = Sourcing.Buy(2, ctx)
      assert.are.equal(50, price)
      assert.are.equal("auction", source)
    end)

    it("keeps an always-stocked vendor item on the vendor", function()
      local ctx = helper.ctx({ vendor = { [2] = 10 }, auction = { [2] = 50 } })
      ctx.isAlwaysStocked = function(itemID) return itemID == 2 end
      local price, source = Sourcing.Buy(2, ctx)
      assert.are.equal(10, price)
      assert.are.equal("vendor", source)
    end)

    it("returns nil when nothing prices the item", function()
      local price, source = buy({})
      assert.is_nil(price)
      assert.is_nil(source)
    end)
  end)
end)
