local helper = require("spec.helper")
local contracts = require("spec.integrations.contracts")

-- Contract: every TSM adapter exists, never throws, and returns its failure
-- value when TSM is missing, half there, or throwing.
local CONTRACT = contracts.TSM

local function boom()
  error("upstream failed")
end

local SCENARIOS = {
  missing = function() _G.TSM_API = nil end,
  empty = function() _G.TSM_API = {} end,
  wrongType = function() _G.TSM_API = 42 end,
}

-- A TSM_API stub: evaluates "<source>" and "<source> * <scale>" against
-- per-item values and rounds to a whole number, like TSM does.
local function stubTsm(values)
  _G.TSM_API = {
    GetCustomPriceValue = function(expression, itemString)
      local itemID = tonumber(itemString:match("^i:(%d+)$"))
      local source, scale = expression:match("^(%w+)%s*%*%s*(%d+)$")
      source = source or expression
      local value = values[itemID] and values[itemID][source]
      if type(value) ~= "number" then
        return nil
      end
      return math.floor(value * (tonumber(scale) or 1) + 0.5)
    end,
  }
end

describe("TSM adapter contract", function()
  after_each(function()
    _G.TSM_API = nil
    _G.TSM_APPHELPER_LOAD_DATA = nil
    _G.hooksecurefunc = nil
  end)

  -- rawget: the fallbacks in Integrations/Init.lua must not count as defined.
  it("defines every contract function", function()
    local adapter = helper.loadAddon().Integrations.TSM
    for name in pairs(CONTRACT) do
      assert.is_function(rawget(adapter, name), name)
    end
  end)

  it("is absent on another game type", function()
    local ns = helper.loadAddon({ gameType = "mainline" })
    assert.is_nil(rawget(ns.Integrations.TSM, "MarketValue"))
  end)

  it("falls back to failure values when no variant loads", function()
    local adapter = helper.loadAddon({ gameType = "mainline" }).Integrations.TSM
    for name, spec in pairs(CONTRACT) do
      local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
      contracts.assertFailure(spec, results, "fallback " .. name)
    end
  end)

  for scenario, install in pairs(SCENARIOS) do
    it("returns failure values without throwing when TSM is " .. scenario, function()
      install()
      local adapter = helper.loadAddon().Integrations.TSM
      for name, spec in pairs(CONTRACT) do
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
        contracts.assertFailure(spec, results, scenario .. " " .. name)
      end
    end)
  end

  it("returns failure values without throwing when GetCustomPriceValue throws", function()
    _G.TSM_API = { GetCustomPriceValue = boom, RegisterUICallback = boom }
    local adapter = helper.loadAddon().Integrations.TSM
    for name, spec in pairs(CONTRACT) do
      local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
      if spec.existence then
        assert.is_true(results[1], "throwing " .. name)
      else
        contracts.assertFailure(spec, results, "throwing " .. name)
      end
    end
  end)

  it("fails a non-number item ID without calling TSM", function()
    local calls = 0
    local function priced()
      calls = calls + 1
      return 1000
    end
    _G.TSM_API = { GetCustomPriceValue = priced }
    local adapter = helper.loadAddon().Integrations.TSM
    for name, spec in pairs(CONTRACT) do
      if spec.itemArg then
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, "13510"))))
        contracts.assertFailure(spec, results, "non-number " .. name)
      end
    end
    assert.are.equal(0, calls)
  end)

  it("ignores a hook that cannot install", function()
    _G.TSM_APPHELPER_LOAD_DATA = function() end
    _G.hooksecurefunc = boom
    assert.has_no.errors(function()
      helper.loadAddon({ skip = { "Data", "UI", "Main" } })
    end)
  end)

  describe("scaling", function()
    local adapter

    before_each(function()
      stubTsm({
        [7] = {
          DBMarket = 12345, DBHistorical = 23456, AvgSell = 34567,
          DBRegionSaleRate = 0.42, DBRegionSoldPerDay = 3.5, SaleRate = 0.42,
        },
      })
      adapter = helper.loadAddon().Integrations.TSM
    end)

    it("is available", function()
      assert.is_true(adapter.IsAvailable())
    end)

    it("passes copper through", function()
      assert.equal(12345, adapter.MarketValue(7))
      assert.equal(23456, adapter.Historical(7))
      assert.equal(34567, adapter.AvgSell(7))
    end)

    it("asks for rates and counts x1000 and divides back", function()
      assert.equal(0.42, adapter.RegionSaleRate(7))
      assert.equal(3.5, adapter.RegionSoldPerDay(7))
      assert.equal(0.42, adapter.SaleRate(7))
    end)

    it("returns nil for an item TSM has no data on", function()
      assert.is_nil(adapter.MarketValue(8))
      assert.is_nil(adapter.RegionSaleRate(8))
    end)
  end)

  describe("OnCraftingUI", function()
    it("registers once with TSM and passes its calls on", function()
      local registered = {}
      _G.TSM_API = {
        RegisterUICallback = function(uiName, addonTag, func)
          assert(uiName == "CRAFTING")
          -- TSM throws on a second callback for the same tag.
          assert(not registered[addonTag])
          registered[addonTag] = func
        end,
      }
      local adapter = helper.loadAddon().Integrations.TSM
      local seen = {}
      local function callback(shown)
        seen[#seen + 1] = shown
      end
      assert.is_true(adapter.OnCraftingUI(callback))
      registered.Marginator(true, {})
      registered.Marginator(false)
      assert.same({ true, false }, seen)
      assert.is_false(adapter.OnCraftingUI(callback))
    end)
  end)

  describe("DownloadTime", function()
    it("is the newest realm _DATA download time seen by the AppHelper hook", function()
      _G.TSM_APPHELPER_LOAD_DATA = function() end
      _G.hooksecurefunc = function(name, hook)
        local original = _G[name]
        _G[name] = function(...)
          original(...)
          hook(...)
        end
      end
      local adapter = helper.loadAddon().Integrations.TSM
      _G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_NON_COMMODITY_DATA", "Realm", "return {downloadTime=100}")
      _G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_COMMODITY_DATA", "Realm", "return {downloadTime=200}")
      _G.TSM_APPHELPER_LOAD_DATA("AUCTIONDB_REGION_SALE", "Region", "return {downloadTime=300}")
      _G.TSM_APPHELPER_LOAD_DATA(42, "Realm", "return {downloadTime=400}")
      assert.equal(200, adapter.DownloadTime())
    end)
  end)
end)
