local _, ns = ...

local Cart = ns.Cart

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
      local name = ns.Integrations.Blizzard.ItemName(entry.itemID)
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
