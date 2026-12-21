local helper = require("spec.helper")
local world = require("spec.data.world")

describe("DataAge (golden)", function()
  local ns

  before_each(function()
    world.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    world.clear()
  end)

  it("ScanTime picks the newest of the three scan times", function()
    assert.equal(1797829649, ns.DataAge.ScanTime())
  end)

  it("TsmTime reads _DATA sets only", function()
    _G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_NON_COMMODITY_DATA", "Realm",
      "return {downloadTime=1797867140,fields={},data={}}")
    _G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_REGION_SALE", "Region",
      "return {downloadTime=1797900000,fields={},data={}}")
    assert.equal(1797867140, ns.DataAge.TsmTime())
  end)
end)
