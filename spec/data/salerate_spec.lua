local helper = require("spec.helper")
local world = require("spec.data.world")

describe("SaleRate (golden)", function()
  local ns

  before_each(function()
    world.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    world.clear()
  end)

  it("IsAvailable is true with TSM_API", function()
    assert.is_true(ns.SaleRate.IsAvailable())
  end)

  it("IsAvailable is false without TSM_API", function()
    _G.TSM_API = nil
    assert.is_false(ns.SaleRate.IsAvailable())
  end)

  it("Get is TSM's region sale rate, unscaled", function()
    assert.equal(0.433, ns.SaleRate.Get(13510))
  end)
end)
