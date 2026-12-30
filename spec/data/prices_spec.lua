local helper = require("spec.helper")
local world = require("spec.data.world")

describe("Prices (golden)", function()
  local ns, w

  before_each(function()
    w = world.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    world.clear()
  end)

  it("GetAuctionPrice is the current low", function()
    assert.equal(189930, ns.Prices.GetAuctionPrice(13510))
  end)

  it("GetVendorPrice keeps fractional copper", function()
    assert.equal(1.8, ns.Prices.GetVendorPrice(2678))
  end)

  it("AfterCut is Auctionator's factor", function()
    assert.equal(0.95, ns.Prices.AfterCut())
  end)

  it("AfterCut defaults to 0.95 without Auctionator's constants", function()
    _G.Auctionator.Constants = nil
    assert.equal(0.95, ns.Prices.AfterCut())
  end)

  it("OnUpdate runs every callback in order from one registration", function()
    local ran = {}
    ns.Prices.OnUpdate(function(...) ran[#ran + 1] = { "first", select("#", ...) } end)
    ns.Prices.OnUpdate(function(...) ran[#ran + 1] = { "second", select("#", ...) } end)
    assert.equal(1, #w.registered)
    assert.equal("Marginator", w.registered[1].callerID)
    w.registered[1].callback("ignored")
    assert.same({ { "first", 0 }, { "second", 0 } }, ran)
  end)

  describe("live prices", function()
    local FLASK, LOTUS = 13510, 13468
    local now, signals

    -- Auctionator saving a price: with an update signal after a scan or a
    -- shopping search, without one from its Selling tab or a post.
    local function save(itemID, price)
      local key = tostring(itemID)
      w.records[key] = w.records[key] or { h = {}, l = {}, a = {} }
      w.records[key].m = price
    end

    local function signalUpdate()
      w.registered[1].callback()
    end

    before_each(function()
      now, signals = world.NOW, 0
      _G.time = function() return now end
      for key in pairs(_G.Auctionator.SavedState) do
        _G.Auctionator.SavedState[key] = world.NOW - 3600
      end
      -- The store only hears Auctionator once something subscribes.
      ns.Prices.OnUpdate(function() signals = signals + 1 end)
    end)

    it("wins over Auctionator's older price", function()
      ns.Prices.RecordLive(FLASK, 154976)
      assert.equal(154976, ns.Prices.GetAuctionPrice(FLASK))
      assert.equal(1, signals)
    end)

    it("works for an item Auctionator has never seen", function()
      ns.Prices.RecordLive(LOTUS, 500000)
      assert.equal(500000, ns.Prices.GetAuctionPrice(LOTUS))
    end)

    it("ignores a price or item it can't use", function()
      ns.Prices.RecordLive(FLASK, nil)
      ns.Prices.RecordLive(FLASK, 0)
      ns.Prices.RecordLive(FLASK, -5)
      ns.Prices.RecordLive(FLASK, "154976")
      ns.Prices.RecordLive(nil, 154976)
      ns.Prices.RecordLive("13510", 154976)
      assert.equal(189930, ns.Prices.GetAuctionPrice(FLASK))
      assert.equal(0, signals)
    end)

    it("loses to a price Auctionator saves later without a signal", function()
      ns.Prices.RecordLive(FLASK, 154976)
      save(FLASK, 150000)
      assert.equal(150000, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("survives a shopping search for another item", function()
      ns.Prices.RecordLive(FLASK, 154976)
      save(LOTUS, 400000)
      signalUpdate()
      assert.equal(154976, ns.Prices.GetAuctionPrice(FLASK))
      assert.equal(2, signals)
    end)

    it("is dropped by a full scan started later, even at an unchanged price", function()
      ns.Prices.RecordLive(FLASK, 154976)
      _G.Auctionator.SavedState.TimeOfLastBrowseScan = now + 60
      signalUpdate()
      assert.equal(189930, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("is kept by a full scan started earlier", function()
      ns.Prices.RecordLive(FLASK, 154976)
      _G.Auctionator.SavedState.TimeOfLastBrowseScan = now - 60
      signalUpdate()
      assert.equal(154976, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("does not come back when Auctionator's price does", function()
      ns.Prices.RecordLive(FLASK, 154976)
      save(FLASK, 150000)
      ns.Prices.GetAuctionPrice(FLASK)
      save(FLASK, 189930)
      assert.equal(189930, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("is dropped by an update, without a read, once Auctionator has a newer price", function()
      ns.Prices.RecordLive(FLASK, 154976)
      save(FLASK, 150000)
      signalUpdate()
      save(FLASK, 189930)
      assert.equal(189930, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("signals once for the same price twice, and counts as seen again", function()
      ns.Prices.RecordLive(FLASK, 154976)
      now = now + 120
      ns.Prices.RecordLive(FLASK, 154976)
      assert.equal(1, signals)
      _G.Auctionator.SavedState.TimeOfLastBrowseScan = now - 60
      signalUpdate()
      assert.equal(154976, ns.Prices.GetAuctionPrice(FLASK))
    end)

    it("signals a first price equal to Auctionator's", function()
      ns.Prices.RecordLive(FLASK, 189930)
      assert.equal(1, signals)
    end)
  end)
end)
