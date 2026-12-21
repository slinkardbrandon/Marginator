# Auctionator

Auctionator is a popular auction house addon and Marginator's one hard dependency. It scans the auction house and stores prices. Read this before changing `Data/Prices.lua`, `Data/Market.lua` or `Data/DataAge.lua`.

Source paths below are relative to `<WoW>/_forever_/Interface/AddOns/Auctionator/`.

## API

Its public API lives in `Auctionator.API.v1`. Every call takes a caller ID string first; Marginator passes `"Marginator"`.

| Call | Returns | Notes |
| --- | --- | --- |
| `GetAuctionPriceByItemID(callerID, itemID)` | copper or nil | **Throws** if `itemID` is not a number. |
| `GetVendorPriceByItemID(callerID, itemID)` | copper or nil | Only knows items from vendors the player has opened. Can be fractional (`4.6`). |
| `RegisterForDBUpdate(callerID, callback)` | | Fires after scans. There is no unregister. |
| `CreateShoppingList(callerID, name, searchStrings)` | | Replaces a named list. Build quantities with `ConvertToSearchString`. At the auction house it starts searching at once. |

- The auction price is the **lowest listing seen at the last scan**. It is one auction deep and moves with every undercut.
- Auctionator has no data on what actually sells. Only TSM does; see `tsm.md`.

## Outside the public API

- Price history: `Auctionator.Database:GetPriceHistory(dbKey)`, always inside `pcall`. For a plain item, `dbKey` is `tostring(itemID)` (`Data/Market.lua:32`).
- Scan times: `Auctionator.SavedState.TimeOfLastReplicateScan` and `TimeOfLastBrowseScan`, unix seconds. `TimeOfLastGetAllScan` is read by `Data/DataAge.lua` but is absent on this client.

## Saved variables

File: `WTF/Account/<account>/SavedVariables/Auctionator.lua`.

- `AUCTIONATOR_PRICE_DATABASE`: one entry per realm. The current realm is `{serialized = true, [1..n] = <CBOR string parts>}`; other realms can be a bare CBOR string. Joined and decoded, it maps item key to a record:
  - `m`: current price in copper.
  - `h`, `l`, `a`: per day, highest-seen low price, lowest-seen low price, and quantity available. Keyed by day number.
  - `l` is only stored when it differs from `h` for that day. `GetPriceHistory` falls back to `h` (`Source/Database/Mixin.lua:154-183`).
- Day numbers count days since `SCAN_DAY_0`, local midnight on Jan 1 2020 (`Source/Constants/Main.lua:14`).
- History is pruned past 21 days by default (`Source/Database/Mixin.lua:30-78`, `Source/Config/Main.lua:111`).
- `AUCTIONATOR_VENDOR_PRICE_CACHE`: item ID to vendor copper.
- `AUCTIONATOR_POSTING_HISTORY`: the player's own posts (price, quantity, time), last 10 per item by default, merging same-day posts at the same price (`Source/PostingHistory/Mixin.lua:33-55`, `Source/Config/Main.lua:112`). It records posts, never whether they sold.

## Traps

- Prices are per machine. They are empty until the owner scans on that machine.
- A missing price is nil. Show it as unknown, never as zero.
- The auction house cut is 5 percent; read the factor from `Auctionator.Constants.AfterAHCut`.
