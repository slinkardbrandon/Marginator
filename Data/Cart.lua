local _, ns = ...

-- Hands a list of reagents to Auctionator as a shopping list.
local Cart = {}
ns.Cart = Cart

local CALLER_ID = "Marginator"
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

local function tsmQuantity(method, itemID)
  if not TSM_API or not TSM_API[method] then
    return 0
  end
  local ok, quantity = pcall(TSM_API[method], "i:" .. itemID)
  if not ok or type(quantity) ~= "number" then
    return 0
  end
  return quantity
end

-- How many of a crafted item the player is already holding or selling:
-- bags and bank, plus this character's auctions and mailbox when TSM is
-- there to track them. Posting a batch should not make it look uncrafted.
function Cart.OutputOwned(itemID)
  return count(itemID, true)
    + tsmQuantity("GetAuctionQuantity", itemID)
    + tsmQuantity("GetMailQuantity", itemID)
end

-- Replaces the "Marginator" shopping list with every auction reagent that
-- still needs buying. `entries` comes from Shopping.ToBuy.
-- Returns created, skipped: how many items went on the list, and how many
-- were left off because the game has not loaded their names yet.
-- When the auction house is open, Auctionator starts searching at once.
function Cart.Create(entries)
  local api = Auctionator.API.v1
  if not api.CreateShoppingList or not api.ConvertToSearchString then
    return 0, 0
  end

  local searchStrings, skipped = {}, 0
  for _, entry in ipairs(entries) do
    if entry.source ~= "vendor" and entry.toBuy > 0 then
      local name = C_Item.GetItemNameByID(entry.itemID)
      if name then
        local ok, searchString = pcall(api.ConvertToSearchString, CALLER_ID, {
          searchString = name,
          isExact = true,
          quantity = entry.toBuy,
        })
        if ok and searchString then
          searchStrings[#searchStrings + 1] = searchString
        else
          skipped = skipped + 1
        end
      else
        skipped = skipped + 1
      end
    end
  end

  if #searchStrings == 0 then
    return 0, skipped
  end
  local ok = pcall(api.CreateShoppingList, CALLER_ID, Cart.LIST_NAME, searchStrings)
  if not ok then
    return 0, skipped
  end
  return #searchStrings, skipped
end
