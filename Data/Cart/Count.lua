local _, ns = ...

local Cart = ns.Cart
local blizzard = ns.Integrations.Blizzard

-- How many of an item the player has, bank included.
function Cart.Owned(itemID)
  return blizzard.ItemCount(itemID, true) or 0
end

-- How many of an item are in the bags right now.
function Cart.InBags(itemID)
  return blizzard.ItemCount(itemID, false) or 0
end
