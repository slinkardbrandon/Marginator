local helper = require("spec.helper")

describe("AuctionLog", function()
  local AuctionLog
  local NOW = 1797900000
  local DAY = 86400
  local ITEM = 13510
  local OTHER = 13511
  local crafted = { [ITEM] = true, [OTHER] = true }

  local function post(at, units, extra)
    local event = {
      at = at, kind = "post", itemID = ITEM, units = units, duration = 7200, price = 100, source = "live",
    }
    for key, value in pairs(extra or {}) do
      event[key] = value
    end
    return event
  end

  local function close(kind, at, units, extra)
    local event = { at = at, kind = kind, itemID = ITEM, units = units, source = "live" }
    for key, value in pairs(extra or {}) do
      event[key] = value
    end
    return event
  end

  local function record(log, event, now)
    return AuctionLog.Record(log, event, now or NOW, crafted)
  end

  local function newLog()
    return { events = {} }
  end

  before_each(function()
    AuctionLog = helper.load().AuctionLog
  end)

  it("records a post, a live sale, a cancel and an expiry for a crafted item", function()
    local log = newLog()
    assert.is_true(record(log, post(NOW, 5, { deposit = 40 })))
    assert.is_true(record(log, close("sale", NOW + 60, 1, { price = 100 })))
    assert.is_true(record(log, close("cancel", NOW + 120, 2)))
    assert.is_true(record(log, close("expire", NOW + 7200, 2, { source = "mail" })))
    assert.equal(4, #log.events)
    assert.same({ "post", "sale", "cancel", "expire" }, {
      log.events[1].kind, log.events[2].kind, log.events[3].kind, log.events[4].kind,
    })
    assert.equal(40, log.events[1].deposit)
    assert.equal(7200, log.events[1].duration)
    assert.equal("mail", log.events[4].source)
  end)

  it("does not record an event for an item outside the crafted set", function()
    local log = newLog()
    assert.is_false(AuctionLog.Record(log, post(NOW, 5, { itemID = 2589 }), NOW, crafted))
    assert.is_false(AuctionLog.Record(log, post(NOW, 5), NOW, {}))
    assert.equal(0, #log.events)
  end)

  it("ignores an event with 0 units or an unknown kind", function()
    local log = newLog()
    assert.is_false(record(log, post(NOW, 0)))
    assert.is_false(record(log, post(NOW, 0.5)))
    assert.is_false(record(log, post(NOW, "5")))
    assert.is_false(record(log, close("bid", NOW, 1)))
    assert.is_false(record(log, close(nil, NOW, 1)))
    assert.equal(0, #log.events)
  end)

  it("drops events older than 28 days on the next record", function()
    local log = newLog()
    record(log, post(NOW - 29 * DAY, 5), NOW - 29 * DAY)
    record(log, post(NOW - 27 * DAY, 5), NOW - 27 * DAY)
    assert.equal(2, #log.events)
    record(log, post(NOW, 1))
    assert.equal(2, #log.events)
    assert.equal(NOW - 27 * DAY, log.events[1].at)
    assert.equal(NOW, log.events[2].at)
  end)

  it("20 posted, 3 sold, 17 cancelled 40 minutes later", function()
    local log = newLog()
    record(log, post(NOW, 20))
    record(log, close("sale", NOW + 600, 3))
    record(log, close("cancel", NOW + 2400, 17))
    local summary = AuctionLog.Summary(log, ITEM, NOW, NOW + DAY)
    assert.equal(20, summary.posted)
    assert.equal(1, summary.posts)
    assert.equal(3, summary.sold)
    assert.equal(17, summary.cancelled)
    assert.equal(0, summary.expired)
    assert.equal(17, summary.churned)
    assert.is_true(math.abs(summary.hoursListed - 2400 / 3600) < 1e-9)
  end)

  it("overlapping 2h posts of 5, 5, 7 and 5 with 2 cancelled at 30 minutes", function()
    local log = newLog()
    record(log, post(NOW, 5))
    record(log, post(NOW + 60, 5))
    record(log, post(NOW + 120, 7))
    record(log, post(NOW + 180, 5))
    record(log, close("cancel", NOW + 1800, 2))
    local summary = AuctionLog.Summary(log, ITEM, NOW, NOW + DAY)
    assert.equal(22, summary.posted)
    assert.equal(4, summary.posts)
    assert.equal(2, summary.churned)
    assert.is_true(math.abs(summary.hoursListed - 7380 / 3600) < 1e-9)
    assert.is_true(math.abs(summary.hoursListed - 2.05) < 1e-9)
  end)

  it("lists a lot with no close until at + duration, never longer", function()
    local log = newLog()
    record(log, post(NOW, 5))
    local lots = AuctionLog.Lots(log, ITEM)
    assert.equal(1, #lots)
    assert.equal(NOW + 7200, lots[1].endAt)
    assert.equal(5, lots[1].remaining)
    assert.equal(2, AuctionLog.HoursListed(log, ITEM, NOW - DAY, NOW + DAY))
    -- Clipped to the window asked for.
    assert.equal(1, AuctionLog.HoursListed(log, ITEM, NOW + 3600, NOW + DAY))
  end)

  it("closes a post's lot with a sale mail timed before the post", function()
    local log = newLog()
    record(log, post(NOW, 4))
    -- Mail times are day resolution, so the sale can land before its post.
    record(log, close("sale", NOW - 3000, 4, { source = "mail" }))
    local lots = AuctionLog.Lots(log, ITEM)
    assert.equal(0, lots[1].remaining)
    assert.equal(NOW, lots[1].endAt)
    assert.equal(0, AuctionLog.HoursListed(log, ITEM, NOW - DAY, NOW + DAY))
  end)

  it("counts a repost of cancelled units as a new post with no sold units", function()
    local log = newLog()
    record(log, post(NOW, 5))
    record(log, close("cancel", NOW + 600, 5))
    record(log, post(NOW + 700, 5))
    local summary = AuctionLog.Summary(log, ITEM, NOW, NOW + DAY)
    assert.equal(10, summary.posted)
    assert.equal(2, summary.posts)
    assert.equal(0, summary.sold)
    assert.equal(5, summary.churned)
    local lots = AuctionLog.Lots(log, ITEM)
    assert.equal(2, #lots)
    assert.equal(0, lots[1].remaining)
    assert.equal(5, lots[2].remaining)
  end)

  describe("RecordMailSale", function()
    it("fills money on live sales of 3 and 4 from a mail for 5, and records nothing new", function()
      local log = newLog()
      record(log, post(NOW - 3600, 10))
      record(log, close("sale", NOW - 3000, 3))
      record(log, close("sale", NOW - 2000, 4))
      local added = AuctionLog.RecordMailSale(log, { itemID = ITEM, units = 5, gross = 500, cut = 25, at = NOW - 100 },
        NOW, crafted)
      assert.equal(0, added)
      assert.equal(3, #log.events)
      local first, second = log.events[2], log.events[3]
      assert.equal(3, first.mailed)
      assert.equal(300, first.gross)
      assert.equal(15, first.cut)
      assert.equal(2, second.mailed)
      assert.equal(200, second.gross)
      assert.equal(10, second.cut)
    end)

    it("adds a second mail's share to a live sale it finishes filling", function()
      local log = newLog()
      record(log, post(NOW - 3600, 10))
      record(log, close("sale", NOW - 3000, 4))
      AuctionLog.RecordMailSale(log, { itemID = ITEM, units = 1, gross = 100, cut = 5, at = NOW }, NOW, crafted)
      AuctionLog.RecordMailSale(log, { itemID = ITEM, units = 3, gross = 300, cut = 15, at = NOW }, NOW, crafted)
      local sale = log.events[2]
      assert.equal(4, sale.mailed)
      assert.equal(400, sale.gross)
      assert.equal(20, sale.cut)
      assert.equal(2, #log.events)
    end)

    it("records the units past the unmatched live sales as a mail sale", function()
      local log = newLog()
      record(log, post(NOW - 3600, 10))
      record(log, close("sale", NOW - 3000, 2))
      local added = AuctionLog.RecordMailSale(log, { itemID = ITEM, units = 5, gross = 501, cut = 26, at = NOW - DAY },
        NOW, crafted)
      assert.equal(3, added)
      assert.equal(3, #log.events)
      assert.equal(2, log.events[2].mailed)
      assert.equal(200, log.events[2].gross)
      assert.equal(10, log.events[2].cut)
      local extra = log.events[3]
      assert.equal("sale", extra.kind)
      assert.equal("mail", extra.source)
      assert.equal(3, extra.units)
      assert.equal(NOW - DAY, extra.at)
      assert.equal(301, extra.gross)
      assert.equal(16, extra.cut)
      assert.equal(100, extra.price)
    end)

    it("skips live sales older than MATCH_AGE and items outside the crafted set", function()
      local log = newLog()
      -- Not pruned yet: the log was last written over 30 days ago.
      log.events[1] = close("sale", NOW - 31 * DAY, 2)
      local added = AuctionLog.RecordMailSale(log, { itemID = ITEM, units = 2, gross = 200, cut = 10, at = NOW },
        NOW, crafted)
      assert.equal(2, added)
      assert.equal(1, #log.events)
      assert.equal("mail", log.events[1].source)
      assert.equal(0, AuctionLog.RecordMailSale(log, { itemID = 2589, units = 2, gross = 1, cut = 0, at = NOW },
        NOW, crafted))
    end)
  end)

  describe("DiffOwned", function()
    local function owned(auctionID, units, status, itemID)
      return { auctionID = auctionID, itemID = itemID or ITEM, units = units, status = status or 0 }
    end

    it("gives a sale of 3 for a partial fill of 20 to 17", function()
      local sales = AuctionLog.DiffOwned({ owned(1, 20) }, { owned(1, 17) }, {})
      assert.same({ { itemID = ITEM, units = 3 } }, sales)
    end)

    it("gives a sale of the auction's units when its status goes from 0 to 1", function()
      local sales = AuctionLog.DiffOwned({ owned(1, 5), owned(2, 4, 0, OTHER) },
        { owned(1, 5, 1), owned(2, 4, 1, OTHER) }, {})
      assert.same({ { itemID = ITEM, units = 5 }, { itemID = OTHER, units = 4 } }, sales)
    end)

    it("gives no sale for a vanished auction, a pending cancel or a first snapshot", function()
      assert.same({}, AuctionLog.DiffOwned({ owned(1, 5) }, {}, {}))
      assert.same({}, AuctionLog.DiffOwned({ owned(1, 5) }, { owned(1, 2) }, { [1] = true }))
      assert.same({}, AuctionLog.DiffOwned(nil, { owned(1, 5, 1) }, {}))
      assert.same({}, AuctionLog.DiffOwned({}, { owned(9, 5) }, nil))
      assert.same({}, AuctionLog.DiffOwned({ owned(1, 5, 1) }, { owned(1, 5, 1) }, {}))
    end)
  end)

  it("buckets hours and sales by rolling 24h age in Daily", function()
    local log = newLog()
    -- Age 0: a 2h post with 3 sold. Age 2: a 2h post, 1 cancelled, with a deposit.
    record(log, post(NOW - 2 * DAY - 7200, 4, { deposit = 80 }))
    record(log, close("cancel", NOW - 2 * DAY - 3600, 4))
    record(log, post(NOW - 3 * 3600, 3))
    record(log, close("sale", NOW - 2 * 3600, 3))
    local days = AuctionLog.Daily(log, ITEM, NOW, 3)
    assert.equal(3, #days)
    assert.equal(0, days[1].age)
    assert.equal(3, days[1].sold)
    assert.equal(1, days[1].hours)
    assert.equal(3, days[1].posted)
    assert.equal(1, days[1].posts)
    assert.equal(0, days[1].deposits)
    assert.same({ age = 1, sold = 0, hours = 0, posted = 0, posts = 0, churned = 0, deposits = 0, depositUnits = 0 },
      days[2])
    assert.equal(0, days[3].sold)
    assert.equal(1, days[3].hours)
    assert.equal(4, days[3].churned)
    assert.equal(80, days[3].deposits)
    assert.equal(4, days[3].depositUnits)
  end)

  it("Crafted is the set of output item IDs", function()
    assert.same({ [ITEM] = true, [OTHER] = true }, AuctionLog.Crafted({
      { outputItemID = ITEM }, { outputItemID = OTHER }, { outputItemID = ITEM }, { name = "Enchant" },
    }))
  end)

  it("Summary sums deposits only for posts with a measured one", function()
    local log = newLog()
    record(log, post(NOW, 5, { deposit = 50 }))
    record(log, post(NOW + 10, 7))
    record(log, close("sale", NOW + 20, 2, { gross = 200, cut = 10 }))
    local summary = AuctionLog.Summary(log, ITEM, NOW, NOW + DAY)
    assert.equal(50, summary.deposits)
    assert.equal(5, summary.depositUnits)
    assert.equal(200, summary.gross)
    assert.equal(10, summary.cut)
    -- Another item's events never count.
    assert.equal(0, AuctionLog.Summary(log, OTHER, NOW, NOW + DAY).posted)
  end)
end)
