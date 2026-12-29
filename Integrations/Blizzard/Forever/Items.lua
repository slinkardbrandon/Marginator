local _, ns = ...

-- Item names and info. Both can be nil until the client has loaded the item.
local Adapter = ns.Integrations.Blizzard

local function pass(ok, ...)
  if ok then
    return ...
  end
end

local function item(name, itemID)
  local api = C_Item
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" or type(itemID) ~= "number" then
    return
  end
  return pass(pcall(fn, itemID))
end

function Adapter.ItemName(itemID)
  return item("GetItemNameByID", itemID)
end

-- C_Item.GetItemInfo's values: name, link, quality, ...
function Adapter.ItemInfo(itemID)
  return item("GetItemInfo", itemID)
end

-- Asks the client to load an item, then calls `onLoaded` with no arguments,
-- at once if it already has it. True when the request went through.
function Adapter.LoadItem(itemID, onLoaded)
  local api = Item
  if type(api) ~= "table" or type(api.CreateFromItemID) ~= "function"
    or type(itemID) ~= "number" or type(onLoaded) ~= "function" then
    return false
  end
  return (pcall(function()
    api:CreateFromItemID(itemID):ContinueOnItemLoad(function() onLoaded() end)
  end))
end
