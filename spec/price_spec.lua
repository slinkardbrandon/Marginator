local helper = require("spec.helper")

describe("Price", function()
  local Price

  before_each(function()
    Price = helper.load().Price
  end)

  describe("Sell", function()
    it("returns nil when nothing is listed, even with a usual price", function()
      assert.is_nil(Price.Sell(nil, 200, "market"))
    end)

    it("prices at the listing when there is no usual price", function()
      local sale = Price.Sell(300)
      assert.are.equal(300, sale.price)
      assert.are.equal(300, sale.listed)
      assert.is_nil(sale.usual)
      assert.is_nil(sale.spikeLimit)
      assert.is_false(sale.capped)
      assert.is_false(sale.spike)
      assert.is_false(sale.bait)
    end)

    it("keeps the listing when it is between half of usual and usual", function()
      local sale = Price.Sell(300, 500, "market")
      assert.are.equal(300, sale.price)
      assert.are.equal(500, sale.usual)
      assert.is_false(sale.capped)
      assert.is_false(sale.bait)
    end)

    it("treats a listing at exactly half of usual as not bait", function()
      local sale = Price.Sell(200, 400, "market")
      assert.are.equal(200, sale.price)
      assert.is_false(sale.bait)
      assert.is_false(sale.capped)
    end)

    it("caps at usual and sets capped when the listing is past the spike limit", function()
      local sale = Price.Sell(301, 200, "market")
      assert.are.equal(200, sale.price)
      assert.are.equal(301, sale.listed)
      assert.is_true(sale.capped)
      assert.is_false(sale.spike)
      assert.is_false(sale.bait)
    end)

    it("prices at the listing and sets spike when it is above usual but within the limit", function()
      local sale = Price.Sell(250, 200, "market")
      assert.are.equal(250, sale.price)
      assert.is_true(sale.spike)
      assert.is_false(sale.capped)
      assert.are.equal(Price.DEFAULT_SPIKE_LIMIT, sale.spikeLimit)
    end)

    it("treats a listing exactly at the limit as a spike", function()
      local sale = Price.Sell(300, 200, "market", 0.5)
      assert.are.equal(300, sale.price)
      assert.is_true(sale.spike)
      assert.is_false(sale.capped)
    end)

    it("uses the given spike limit", function()
      local sale = Price.Sell(250, 200, "market", 0.2)
      assert.are.equal(200, sale.price)
      assert.is_true(sale.capped)
      assert.are.equal(0.2, sale.spikeLimit)
    end)

    it("caps any listing above usual when the spike limit is 0 or negative", function()
      for _, limit in ipairs({ 0, -1 }) do
        local sale = Price.Sell(201, 200, "market", limit)
        assert.are.equal(200, sale.price)
        assert.is_true(sale.capped)
        assert.is_false(sale.spike)
      end
    end)

    it("does not flag spike when the listing equals usual", function()
      local sale = Price.Sell(200, 200, "market")
      assert.are.equal(200, sale.price)
      assert.is_false(sale.spike)
      assert.is_false(sale.capped)
    end)

    it("prices at the listing and sets bait when the listing is under half of usual", function()
      local sale = Price.Sell(100, 400, "market")
      assert.are.equal(100, sale.price)
      assert.are.equal(400, sale.usual)
      assert.are.equal(100, sale.listed)
      assert.is_true(sale.bait)
      assert.is_false(sale.capped)
    end)

    it("carries the usual source through", function()
      assert.are.equal("history", Price.Sell(300, 200, "history").usualSource)
      assert.are.equal("market", Price.Sell(300, 200, "market").usualSource)
    end)

    it("ignores a usual price of 0 or less, with a nil usualSource", function()
      for _, usual in ipairs({ 0, -50 }) do
        local sale = Price.Sell(300, usual, "market")
        assert.are.equal(300, sale.price)
        assert.is_nil(sale.usual)
        assert.is_nil(sale.usualSource)
        assert.is_false(sale.capped)
        assert.is_false(sale.bait)
      end
    end)

    it("returns nil for a listing of 0 or less with no recent price", function()
      assert.is_nil(Price.Sell(0, 200, "market"))
      assert.is_nil(Price.Sell(-10))
      assert.is_nil(Price.Sell(nil, 200, "market", nil, 0))
    end)

    it("falls back to the recent price when nothing is listed", function()
      local sale = Price.Sell(nil, 400, "market", nil, 150)
      assert.are.equal(150, sale.price)
      assert.are.equal(150, sale.recent)
      assert.is_nil(sale.listed)
      assert.is_true(sale.fallback)
      assert.is_false(sale.bait)
      assert.is_false(sale.capped)
      assert.is_false(sale.spike)
      assert.are.equal(400, sale.usual)
      assert.are.equal("market", sale.usualSource)
    end)

    it("prefers today's listing over the recent price", function()
      local sale = Price.Sell(220, 200, "market", nil, 150)
      assert.are.equal(220, sale.price)
      assert.is_false(sale.fallback)
    end)
  end)

  describe("HistoryUsual", function()
    local function day(rawDay, minSeen)
      return { rawDay = rawDay, minSeen = minSeen }
    end

    it("returns nil for empty history, and for history with only today", function()
      assert.is_nil(Price.HistoryUsual({}, 100))
      assert.is_nil(Price.HistoryUsual({ day(100, 50) }, 100))
    end)

    it("leaves out today's entry", function()
      assert.are.equal(30, Price.HistoryUsual({ day(100, 9999), day(99, 30) }, 100))
    end)

    it("takes the middle value of an odd count", function()
      assert.are.equal(20, Price.HistoryUsual({ day(97, 30), day(98, 10), day(99, 20) }, 100))
    end)

    it("floors the mean of the two middle values of an even count", function()
      -- sorted 10, 20, 31, 40: middle 20 and 31, mean 25.5
      local history = { day(96, 40), day(97, 31), day(98, 10), day(99, 20) }
      assert.are.equal(25, Price.HistoryUsual(history, 100))
    end)

    it("uses only the 5 most recent days before today", function()
      -- The two oldest days are huge; with them the median would move.
      local history = {
        day(99, 10), day(98, 20), day(97, 30), day(96, 40), day(95, 50),
        day(94, 1000), day(93, 2000),
      }
      assert.are.equal(30, Price.HistoryUsual(history, 100))
    end)

    it("skips entries with no minSeen", function()
      assert.are.equal(15, Price.HistoryUsual({ day(99, 10), day(98, nil), day(97, 20) }, 100))
    end)

    it("skips entries whose rawDay is not a number", function()
      local history = { day(99, 10), day(nil, 5000), day("98", 7000), day(97, 20) }
      assert.are.equal(15, Price.HistoryUsual(history, 100))
    end)
  end)
end)
