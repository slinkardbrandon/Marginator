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

  it("OnUpdate registers the callback under Marginator", function()
    local callback = function() end
    ns.Prices.OnUpdate(callback)
    assert.equal(1, #w.registered)
    assert.equal("Marginator", w.registered[1].callerID)
    assert.equal(callback, w.registered[1].callback)
  end)
end)
