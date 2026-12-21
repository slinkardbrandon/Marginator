local _, ns = ...

local Bank = ns.Bank
local blizzard = ns.Integrations.Blizzard

-- Moves stacks from the bank to the bags until each wanted count is met.
-- `wanted` is { [itemID] = count }. Whole stacks only: the last stack of an
-- item is taken in full, so this can pull a little more than asked.
-- Returns how many stacks it moved.
function Bank.Withdraw(wanted)
  if not Bank.IsOpen() then
    return 0
  end

  local remaining = {}
  for itemID, count in pairs(wanted) do
    remaining[itemID] = count
  end

  local moved = 0
  for _, bag in ipairs(blizzard.BankContainers()) do
    for slot = 1, blizzard.ContainerSlots(bag) or 0 do
      local info = blizzard.ContainerItem(bag, slot)
      local need = info and remaining[info.itemID]
      if need and need > 0 and not info.isLocked then
        if blizzard.UseContainerItem(bag, slot) then
          remaining[info.itemID] = need - (info.stackCount or 1)
          moved = moved + 1
        end
      end
    end
  end
  return moved
end
