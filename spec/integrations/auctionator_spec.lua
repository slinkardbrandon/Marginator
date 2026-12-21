local helper = require("spec.helper")
local contracts = require("spec.integrations.contracts")

-- Contract: every Auctionator adapter exists, never throws, and returns its
-- failure value when Auctionator is missing, half there, or throwing.
local CONTRACT = contracts.Auctionator

local function boom()
  error("upstream failed")
end

-- Each scenario sets _G.Auctionator; `skipped` is what ReplaceShoppingList
-- must report in it.
local SCENARIOS = {
  missing = { skipped = 0, install = function() _G.Auctionator = nil end },
  empty = { skipped = 0, install = function() _G.Auctionator = {} end },
  wrongTypes = {
    skipped = 0,
    install = function()
      _G.Auctionator = { API = 42, Constants = 42, SavedState = 42, Database = 42 }
    end,
  },
  throwing = {
    skipped = 2,
    functionsExist = true,
    install = function()
      _G.Auctionator = {
        API = {
          v1 = {
            GetAuctionPriceByItemID = boom,
            GetVendorPriceByItemID = boom,
            RegisterForDBUpdate = boom,
            ConvertToSearchString = boom,
            CreateShoppingList = boom,
          },
        },
        Constants = {},
        SavedState = {},
        Database = { GetPriceHistory = boom },
      }
    end,
  },
}

describe("Auctionator adapter contract", function()
  after_each(function()
    _G.Auctionator = nil
  end)

  -- rawget: the fallbacks in Integrations/Init.lua must not count as defined.
  it("defines every contract function", function()
    local adapter = helper.loadAddon().Integrations.Auctionator
    for name in pairs(CONTRACT) do
      assert.is_function(rawget(adapter, name), name)
    end
  end)

  it("is absent on another game type", function()
    local ns = helper.loadAddon({ gameType = "mainline" })
    assert.is_nil(rawget(ns.Integrations.Auctionator, "AuctionPrice"))
  end)

  it("falls back to failure values when no variant loads", function()
    local adapter = helper.loadAddon({ gameType = "mainline" }).Integrations.Auctionator
    for name, spec in pairs(CONTRACT) do
      local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
      contracts.assertFailure(spec, results, "fallback " .. name)
    end
  end)

  for scenario, setup in pairs(SCENARIOS) do
    it("returns failure values without throwing when Auctionator is " .. scenario, function()
      setup.install()
      local adapter = helper.loadAddon().Integrations.Auctionator
      for name, spec in pairs(CONTRACT) do
        local label = scenario .. " " .. name
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
        if spec.existence and setup.functionsExist then
          assert.is_true(results[1], label)
        else
          contracts.assertFailure(spec, results, label, setup.skipped)
        end
      end
    end)
  end

  it("fails a non-number item ID without calling Auctionator", function()
    local calls = 0
    local function priced()
      calls = calls + 1
      return 1000
    end
    _G.Auctionator = {
      API = { v1 = { GetAuctionPriceByItemID = priced, GetVendorPriceByItemID = priced } },
      Database = { GetPriceHistory = function()
        calls = calls + 1
        return { { rawDay = 1, minSeen = 1000, available = 1 } }
      end },
    }
    local adapter = helper.loadAddon().Integrations.Auctionator
    for name, spec in pairs(CONTRACT) do
      if spec.itemArg then
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, "13510"))))
        contracts.assertFailure(spec, results, "non-number " .. name)
      end
    end
    assert.are.equal(0, calls)
  end)

  describe("with Auctionator present", function()
    local adapter, calls

    before_each(function()
      calls = {}
      _G.Auctionator = {
        API = {
          v1 = {
            GetAuctionPriceByItemID = function(_, itemID) return itemID * 2 end,
            ConvertToSearchString = function(callerID, term)
              if term.searchString == "Dreamfoil" then
                return nil
              end
              calls[#calls + 1] = { callerID = callerID, term = term }
              return term.searchString .. ";" .. term.quantity
            end,
            CreateShoppingList = function(callerID, name, searchStrings)
              calls[#calls + 1] = { callerID = callerID, name = name, searchStrings = searchStrings }
            end,
          },
        },
        Constants = { AfterAHCut = 0.95, SCAN_DAY_0 = 1577836800 },
        SavedState = { TimeOfLastReplicateScan = 10, TimeOfLastBrowseScan = 30, TimeOfLastGetAllScan = "x" },
        Database = {
          GetPriceHistory = function(_, dbKey)
            assert(dbKey == "13510")
            return {
              { date = "c", rawDay = "3", minSeen = 30, maxSeen = 31, available = 3 },
              { date = "b", rawDay = 2, minSeen = 20, maxSeen = 21, available = 2 },
              { date = "a", rawDay = 1, minSeen = 10, maxSeen = 11, available = 1 },
            }
          end,
        },
      }
      adapter = helper.loadAddon().Integrations.Auctionator
    end)

    it("passes values through", function()
      assert.equal(27020, adapter.AuctionPrice(13510))
      assert.equal(0.95, adapter.AfterCut())
      assert.equal(1577836800, adapter.ScanDay0())
      assert.equal(30, adapter.ScanTime())
      assert.is_true(adapter.HasShoppingLists())
    end)

    it("PriceHistory keeps at most maxEntries, newest first, with numeric days", function()
      assert.same({
        { date = "c", rawDay = 3, minSeen = 30, available = 3 },
        { date = "b", rawDay = 2, minSeen = 20, available = 2 },
      }, adapter.PriceHistory(13510, 2))
    end)

    it("ReplaceShoppingList converts exact terms and counts failed converts", function()
      local created, skipped = adapter.ReplaceShoppingList("Marginator", {
        { name = "Black Lotus", quantity = 1 },
        { name = "Dreamfoil", quantity = 5 },
      })
      assert.equal(1, created)
      assert.equal(1, skipped)
      assert.same({
        { callerID = "Marginator", term = { searchString = "Black Lotus", isExact = true, quantity = 1 } },
        { callerID = "Marginator", name = "Marginator", searchStrings = { "Black Lotus;1" } },
      }, calls)
    end)

    it("ReplaceShoppingList returns 0, 0 for no items without creating a list", function()
      local created, skipped = adapter.ReplaceShoppingList("Marginator", {})
      assert.equal(0, created)
      assert.equal(0, skipped)
      assert.same({}, calls)
    end)
  end)
end)
