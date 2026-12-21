-- Stub upstreams for the golden tests in spec/data/. Values are seeded from
-- docs/addons/auctionator.sample.lua and docs/addons/tsm-appdata.sample.lua
-- (Flask of the Titans, item 13510, scan days 2539 to 2545). Stubs are set
-- on _G before helper.loadAddon() and removed by world.clear().
local world = {}

world.SCAN_DAY_0 = 1577836800
world.TODAY = 2545
world.NOW = world.SCAN_DAY_0 + world.TODAY * 86400 + 3600
world.CALLER_ID = "Marginator"

local GLOBALS = {
  "Auctionator", "TSM_API", "TSM_APPHELPER_LOAD_DATA", "hooksecurefunc", "MarginatorDB", "C_Item", "time",
  "MarginatorAPI",
}

-- Auctionator's price database shape: m = current low, h/l/a per scan day.
local function flaskRecord()
  return {
    m = 189930,
    h = {
      ["2539"] = 318205, ["2540"] = 350095, ["2541"] = 310054, ["2542"] = 309932,
      ["2543"] = 187498, ["2544"] = 189998, ["2545"] = 190195,
    },
    l = {
      ["2539"] = 308662, ["2540"] = 318068, ["2541"] = 300000, ["2542"] = 200000,
      ["2543"] = 167519, ["2544"] = 160000, ["2545"] = 163985,
    },
    a = {
      ["2539"] = 268, ["2540"] = 345, ["2541"] = 233, ["2542"] = 289,
      ["2543"] = 470, ["2544"] = 408, ["2545"] = 320,
    },
  }
end

-- What TSM_API returns for a plain source, after TSM's own scaling.
-- AvgSell and SaleRate are hand values: they come from accounting, not AppData.
local function flaskTsm()
  return {
    DBMarket = 238962,
    DBHistorical = 310055,
    DBRegionSaleRate = 0.433,
    DBRegionSoldPerDay = 62.352,
    AvgSell = 251000,
    SaleRate = 0.25,
  }
end

-- Mirrors Auctionator.DatabaseMixin:GetPriceHistory: newest day first,
-- minSeen falls back to h when l is missing.
local function priceHistory(record)
  local days = {}
  for day in pairs(record.h) do
    days[#days + 1] = tonumber(day)
  end
  table.sort(days, function(a, b) return b < a end)
  local results = {}
  for _, day in ipairs(days) do
    local key = tostring(day)
    results[#results + 1] = {
      date = "day " .. key,
      rawDay = day,
      minSeen = record.l[key] or record.h[key],
      maxSeen = record.h[key],
      available = record.a[key],
    }
  end
  return results
end

-- TSM rounds custom price values to whole numbers.
local function round(value)
  return math.floor(value + 0.5)
end

-- Installs every stub and returns the world: tables the tests may edit.
function world.install()
  local w = {
    records = { ["13510"] = flaskRecord() },
    vendor = { [2678] = 1.8 },
    tsm = { [13510] = flaskTsm() },
    names = {
      [13468] = "Black Lotus", [13465] = "Mountain Silversage", [13463] = "Dreamfoil", [8925] = "Crystal Vial",
    },
    failConvert = { Dreamfoil = true },
    registered = {},
    lists = {},
    converted = {},
  }

  local v1 = {}
  function v1.GetAuctionPriceByItemID(_, itemID)
    assert(type(itemID) == "number", "Usage Auctionator.API.v1.GetAuctionPriceByItemID(string, number)")
    local record = w.records[tostring(itemID)]
    return record and record.m
  end
  function v1.GetVendorPriceByItemID(_, itemID)
    assert(type(itemID) == "number", "Usage Auctionator.API.v1.GetVendorPriceByItemID(string, number)")
    return w.vendor[itemID]
  end
  function v1.RegisterForDBUpdate(callerID, callback)
    w.registered[#w.registered + 1] = { callerID = callerID, callback = callback }
  end
  function v1.ConvertToSearchString(callerID, term)
    w.converted[#w.converted + 1] = callerID
    if w.failConvert[term.searchString] then
      error("convert failed")
    end
    return term.searchString .. "|" .. tostring(term.isExact) .. "|" .. tostring(term.quantity)
  end
  function v1.CreateShoppingList(callerID, name, searchStrings)
    w.lists[#w.lists + 1] = { callerID = callerID, name = name, searchStrings = searchStrings }
  end
  w.v1 = v1

  _G.Auctionator = {
    API = { v1 = v1 },
    Constants = { AfterAHCut = 0.95, SCAN_DAY_0 = world.SCAN_DAY_0 },
    SavedState = {
      TimeOfLastReplicateScan = 1796242215,
      TimeOfLastBrowseScan = 1797829649,
      TimeOfLastGetAllScan = 1797000000,
    },
    Database = {
      GetPriceHistory = function(_, dbKey)
        local record = w.records[dbKey]
        if not record then
          return {}
        end
        return priceHistory(record)
      end,
    },
  }

  _G.TSM_API = {
    GetCustomPriceValue = function(expression, itemString)
      local itemID = tonumber(itemString:match("^i:(%d+)$"))
      local source, scale = expression:match("^(%w+)%s*%*%s*(%d+)$")
      source = source or expression
      local values = w.tsm[itemID]
      local value = values and values[source]
      if type(value) ~= "number" then
        return nil
      end
      return round(value * (tonumber(scale) or 1))
    end,
  }

  _G.TSM_APPHELPER_LOAD_DATA = function() end
  _G.hooksecurefunc = function(name, hook)
    local original = _G[name]
    _G[name] = function(...)
      local results = { original(...) }
      hook(...)
      return unpack(results)
    end
  end
  _G.MarginatorDB = { spikeLimit = 0.5 }
  _G.C_Item = {
    GetItemNameByID = function(itemID)
      return w.names[itemID]
    end,
  }
  _G.time = function()
    return world.NOW
  end

  return w
end

function world.clear()
  for _, name in ipairs(GLOBALS) do
    _G[name] = nil
  end
end

return world
