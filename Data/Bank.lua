local _, ns = ...

-- Pulls reagents out of the character bank. Needs the bank window open and
-- a hardware event, so it only ever runs from a button click.
local Bank = {}
ns.Bank = Bank

-- Container IDs of the character bank. On the modern client the bank is a
-- run of tabs straight after the bags and the reagent bag.
local function bankContainers()
  local inventory = Constants and Constants.InventoryConstants
  if not inventory or not inventory.NumCharacterBankSlots or not NUM_BAG_SLOTS then
    return {}
  end
  local first = NUM_BAG_SLOTS + (inventory.NumReagentBagSlots or 0) + 1
  local containers = {}
  for bag = first, first + inventory.NumCharacterBankSlots - 1 do
    containers[#containers + 1] = bag
  end
  return containers
end

function Bank.IsOpen()
  return BankFrame ~= nil and BankFrame:IsShown()
end

-- Moves stacks from the bank to the bags until each wanted count is met.
-- `wanted` is { [itemID] = count }. Whole stacks only: the last stack of an
-- item is taken in full, so this can pull a little more than asked.
-- Returns how many stacks it moved.
function Bank.Withdraw(wanted)
  if not Bank.IsOpen() or not C_Container or not C_Container.UseContainerItem then
    return 0
  end

  local remaining = {}
  for itemID, count in pairs(wanted) do
    remaining[itemID] = count
  end

  local moved = 0
  for _, bag in ipairs(bankContainers()) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local need = info and remaining[info.itemID]
      if need and need > 0 and not info.isLocked then
        C_Container.UseContainerItem(bag, slot)
        remaining[info.itemID] = need - (info.stackCount or 1)
        moved = moved + 1
      end
    end
  end
  return moved
end
