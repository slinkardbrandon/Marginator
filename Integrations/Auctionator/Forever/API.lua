local _, ns = ...

-- Auctionator's public API, Auctionator.API.v1. Every call takes a caller
-- ID first. Never throws: Auctionator throws on a non-number item ID, so
-- each lookup checks the type, and every call runs inside pcall.
local Adapter = ns.Integrations.Auctionator

local CALLER_ID = "Marginator"

local function v1()
  local addon = Auctionator
  if type(addon) ~= "table" or type(addon.API) ~= "table" or type(addon.API.v1) ~= "table" then
    return nil
  end
  return addon.API.v1
end

local function v1Function(name)
  local api = v1()
  local fn = api and api[name]
  if type(fn) ~= "function" then
    return nil
  end
  return fn
end

local function itemLookup(name, itemID)
  local fn = v1Function(name)
  if not fn or type(itemID) ~= "number" then
    return nil
  end
  local ok, value = pcall(fn, CALLER_ID, itemID)
  if not ok then
    return nil
  end
  return value
end

-- Copper: the lowest listing at the last scan, or nil.
function Adapter.AuctionPrice(itemID)
  return itemLookup("GetAuctionPriceByItemID", itemID)
end

-- Copper, possibly fractional, or nil. Only items from vendors seen.
function Adapter.VendorPrice(itemID)
  return itemLookup("GetVendorPriceByItemID", itemID)
end

-- `callback` takes no arguments and runs after each scan. There is no way
-- to unregister.
function Adapter.OnScan(callback)
  local fn = v1Function("RegisterForDBUpdate")
  if fn then
    pcall(fn, CALLER_ID, callback)
  end
end

function Adapter.HasShoppingLists()
  return v1Function("CreateShoppingList") ~= nil and v1Function("ConvertToSearchString") ~= nil
end

-- Replaces the shopping list `listName` with `items`, a list of
-- { name = string, quantity = number }, searched by exact name. At the
-- auction house Auctionator starts searching at once.
-- Returns created, skipped: items on the list, and items whose convert
-- failed. 0, skipped when nothing converted or the list was not created.
function Adapter.ReplaceShoppingList(listName, items)
  local convert = v1Function("ConvertToSearchString")
  local create = v1Function("CreateShoppingList")
  if not convert or not create or type(items) ~= "table" then
    return 0, 0
  end

  local searchStrings, skipped = {}, 0
  for _, item in ipairs(items) do
    local ok, searchString = pcall(convert, CALLER_ID, {
      searchString = item.name,
      isExact = true,
      quantity = item.quantity,
    })
    if ok and searchString then
      searchStrings[#searchStrings + 1] = searchString
    else
      skipped = skipped + 1
    end
  end

  if #searchStrings == 0 then
    return 0, skipped
  end
  if not pcall(create, CALLER_ID, listName, searchStrings) then
    return 0, skipped
  end
  return #searchStrings, skipped
end

-- Searches the auction house for `items`, a list of
-- { name = string, quantity = number|nil }, by exact name. Auctionator
-- switches to its Shopping tab and uses a temporary list of its own.
-- Returns true when the call did not throw. That does not prove the auction
-- house is open: Auctionator does not check.
function Adapter.Search(items)
  local search = v1Function("MultiSearchAdvanced")
  if not search or type(items) ~= "table" or #items == 0 then
    return false
  end
  local terms = {}
  for index, item in ipairs(items) do
    terms[index] = { searchString = item.name, isExact = true, quantity = item.quantity }
  end
  return (pcall(search, CALLER_ID, terms))
end
