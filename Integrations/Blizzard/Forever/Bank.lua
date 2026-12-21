local _, ns = ...

-- The bank window, bag containers and item counts. Every call is guarded and
-- returns nothing, false or {} when the client cannot answer.
local Adapter = ns.Integrations.Blizzard

local function pass(ok, ...)
  if ok then
    return ...
  end
end

local function container(name, ...)
  local api = C_Container
  local fn = type(api) == "table" and api[name]
  if type(fn) ~= "function" then
    return
  end
  return pass(pcall(fn, ...))
end

function Adapter.IsBankOpen()
  local frame = BankFrame
  if type(frame) ~= "table" or type(frame.IsShown) ~= "function" then
    return false
  end
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and shown and true or false
end

-- Container IDs of the character bank. On the modern client the bank is a
-- run of tabs straight after the bags and the reagent bag.
function Adapter.BankContainers()
  local constants = Constants
  local inventory = type(constants) == "table" and constants.InventoryConstants
  if type(inventory) ~= "table" or type(inventory.NumCharacterBankSlots) ~= "number"
    or type(NUM_BAG_SLOTS) ~= "number" then
    return {}
  end
  local first = NUM_BAG_SLOTS + (tonumber(inventory.NumReagentBagSlots) or 0) + 1
  local containers = {}
  for bag = first, first + inventory.NumCharacterBankSlots - 1 do
    containers[#containers + 1] = bag
  end
  return containers
end

function Adapter.ContainerSlots(bag)
  return container("GetContainerNumSlots", bag)
end

-- { itemID, stackCount, isLocked, ... }, or nil for an empty slot.
function Adapter.ContainerItem(bag, slot)
  return container("GetContainerItemInfo", bag, slot)
end

-- With the bank open, moves the stack to the bags. Needs a hardware event.
-- True when the call ran; false when the API is missing or it errored.
function Adapter.UseContainerItem(bag, slot)
  local api = C_Container
  local fn = type(api) == "table" and api.UseContainerItem
  if type(fn) ~= "function" then
    return false
  end
  return (pcall(fn, bag, slot))
end

-- How many of an item the player has; `includeBank` counts the bank too.
function Adapter.ItemCount(itemID, includeBank)
  if type(itemID) ~= "number" then
    return
  end
  local api = C_Item
  local fn = type(api) == "table" and api.GetItemCount
  if type(fn) ~= "function" then
    fn = GetItemCount
  end
  if type(fn) ~= "function" then
    return
  end
  return pass(pcall(fn, itemID, includeBank))
end
