local _, ns = ...

-- Hands a list of reagents to Auctionator as a shopping list.
local Cart = {}
ns.Cart = Cart

Cart.LIST_NAME = "Marginator"

local function count(itemID, includeBank)
  local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not getCount then
    return 0
  end
  return getCount(itemID, includeBank) or 0
end

-- How many of an item the player has, bank included.
function Cart.Owned(itemID)
  return count(itemID, true)
end

-- How many of an item are in the bags right now.
function Cart.InBags(itemID)
  return count(itemID, false)
end

-- Replaces the "Marginator" shopping list with every auction reagent that
-- still needs buying. `entries` comes from Shopping.ToBuy.
-- Returns created, skipped: how many items went on the list, and how many
-- were left off because the game has not loaded their names yet or
-- Auctionator could not convert them.
-- When the auction house is open, Auctionator starts searching at once.
function Cart.Create(entries)
  local auctionator = ns.Integrations.Auctionator
  if not auctionator.HasShoppingLists() then
    return 0, 0
  end

  local items, nameSkipped = {}, 0
  for _, entry in ipairs(entries) do
    if entry.source ~= "vendor" and entry.toBuy > 0 then
      local name = C_Item.GetItemNameByID(entry.itemID)
      if name then
        items[#items + 1] = { name = name, quantity = entry.toBuy }
      else
        nameSkipped = nameSkipped + 1
      end
    end
  end

  local created, convertSkipped = auctionator.ReplaceShoppingList(Cart.LIST_NAME, items)
  return created, nameSkipped + convertSkipped
end
