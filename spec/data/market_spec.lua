local helper = require("spec.helper")
local world = require("spec.data.world")

-- Golden: pins what Data/Market returns from the stub world. Expected values
-- are worked out by hand from spec/data/world.lua.
describe("Market (golden)", function()
  local ns, w

  before_each(function()
    w = world.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    world.clear()
  end)

  describe("Usual", function()
    it("is TSM's market value when TSM has one", function()
      local usual, source = ns.Market.Usual(13510)
      assert.equal(238962, usual)
      assert.equal("market", source)
    end)

    it("is the recent scan median when TSM has nothing", function()
      w.tsm[13510] = nil
      -- Scan days 2544..2540 lows: 160000, 167519, 200000, 300000, 318068.
      local usual, source = ns.Market.Usual(13510)
      assert.equal(200000, usual)
      assert.equal("history", source)
    end)

    it("is nil when both are empty", function()
      w.tsm[13510] = nil
      w.records["13510"] = nil
      assert.is_nil(ns.Market.Usual(13510))
    end)
  end)

  describe("Sale", function()
    it("prices a listing under the spike limit at the listing", function()
      w.records["13510"].m = 300000
      assert.same({
        price = 300000, listed = 300000, usual = 238962, usualSource = "market", spikeLimit = 0.5,
        capped = false, spike = true, bait = false, fallback = false,
      }, ns.Market.Sale(13510))
    end)

    it("prices a listing past the spike limit at usual", function()
      w.records["13510"].m = 400000
      assert.same({
        price = 238962, listed = 400000, usual = 238962, usualSource = "market", spikeLimit = 0.5,
        capped = true, spike = false, bait = false, fallback = false,
      }, ns.Market.Sale(13510))
    end)

    it("falls back to the recent median with no listing", function()
      w.records["13510"].m = nil
      assert.same({
        price = 200000, recent = 200000, usual = 238962, usualSource = "market", spikeLimit = 0.5,
        capped = false, spike = false, bait = false, fallback = true,
      }, ns.Market.Sale(13510))
    end)

    it("uses a live listing under the spike limit", function()
      ns.Prices.RecordLive(13510, 300000)
      local sale = ns.Market.Sale(13510)
      assert.equal(300000, sale.price)
      assert.equal(300000, sale.listed)
    end)

    it("still caps a live listing past the spike limit", function()
      ns.Prices.RecordLive(13510, 400000)
      local sale = ns.Market.Sale(13510)
      assert.equal(238962, sale.price)
      assert.equal(400000, sale.listed)
      assert.is_true(sale.capped)
    end)
  end)

  it("Recent is the median low of the five scan days before today", function()
    assert.equal(200000, ns.Market.Recent(13510))
  end)

  it("History lists every scan day, newest first", function()
    assert.same({
      { date = "day 2545", rawDay = 2545, minSeen = 163985, available = 320 },
      { date = "day 2544", rawDay = 2544, minSeen = 160000, available = 408 },
      { date = "day 2543", rawDay = 2543, minSeen = 167519, available = 470 },
      { date = "day 2542", rawDay = 2542, minSeen = 200000, available = 289 },
      { date = "day 2541", rawDay = 2541, minSeen = 300000, available = 233 },
      { date = "day 2540", rawDay = 2540, minSeen = 318068, available = 345 },
      { date = "day 2539", rawDay = 2539, minSeen = 308662, available = 268 },
    }, ns.Market.History(13510))
  end)

  it("GetForPicks has market value, sold per day and available", function()
    assert.same({ marketValue = 238962, soldPerDay = 62.352, available = 320 }, ns.Market.GetForPicks(13510))
  end)

  it("GetForPicks reads no auction log for Classic", function()
    ns.GetAuctionLog = function() error("Classic must not read the auction log") end
    local market = ns.Market.GetForPicks(13510, ns.Strategy.Resolve(nil))
    assert.is_nil(market.own)
  end)

  it("GetForPicks adds the player's own daily buckets for ownHourly", function()
    local now = world.NOW
    local log = { events = {
      { at = now - 3600, kind = "post", itemID = 13510, units = 4, duration = 7200, source = "live" },
      { at = now - 1800, kind = "sale", itemID = 13510, units = 3, source = "live" },
    } }
    ns.GetAuctionLog = function() return log end
    local dials = ns.Strategy.Resolve({ preset = "peddler", dials = { lookbackDays = 3 } })
    local market = ns.Market.GetForPicks(13510, dials)
    assert.equal(3, #market.own)
    assert.equal(3, market.own[1].sold)
    assert.equal(4, market.own[1].posted)
    -- Listed from an hour ago until now.
    assert.equal(1, market.own[1].hours)
    assert.equal(62.352, market.soldPerDay)

    -- A new event shows up on the next call, though the split is cached.
    log.events[#log.events + 1] = { at = now - 60, kind = "sale", itemID = 13510, units = 1, source = "live" }
    assert.equal(4, ns.Market.GetForPicks(13510, dials).own[1].sold)
    assert.equal(0, ns.Market.GetForPicks(9088, dials).own[1].posted)
  end)

  it("Get has every tooltip field and five scan days", function()
    assert.same({
      marketValue = 238962,
      soldPerDay = 62.352,
      available = 320,
      historical = 310055,
      myAvgSell = 251000,
      mySaleRate = 0.25,
      history = {
        { date = "day 2545", rawDay = 2545, minSeen = 163985, available = 320 },
        { date = "day 2544", rawDay = 2544, minSeen = 160000, available = 408 },
        { date = "day 2543", rawDay = 2543, minSeen = 167519, available = 470 },
        { date = "day 2542", rawDay = 2542, minSeen = 200000, available = 289 },
        { date = "day 2541", rawDay = 2541, minSeen = 300000, available = 233 },
      },
    }, ns.Market.Get(13510))
  end)
end)
