# Auctionator

Auctionator is a popular auction house addon and Marginator's one hard dependency. It scans the auction house and stores prices. Read this before changing `Integrations/Auctionator/`, `Data/Prices.lua`, `Data/Market/`, `Data/Cart/`, `Data/DataAge.lua` or `Data/API.lua`.

Source paths below are relative to `<WoW>/_forever_/Interface/AddOns/Auctionator/`.

## API

Its public API lives in `Auctionator.API.v1`. Every call takes a caller ID string first; Marginator passes `"Marginator"`.

| Call | Returns | Notes |
| --- | --- | --- |
| `GetAuctionPriceByItemID(callerID, itemID)` | copper or nil | **Throws** if `itemID` is not a number. |
| `GetVendorPriceByItemID(callerID, itemID)` | copper or nil | Only knows items from vendors the player has opened. Can be fractional (`4.6`). |
| `RegisterForDBUpdate(callerID, callback)` | | Fires after scans and shopping searches. There is no unregister. Only `Data/Prices.lua` registers; everything else uses `ns.Prices.OnUpdate`. |
| `CreateShoppingList(callerID, name, searchStrings)` | | Replaces a named list. Build quantities with `ConvertToSearchString`. At the auction house it starts searching at once. |
| `MultiSearchAdvanced(callerID, terms)` | | Switches to the Shopping tab and searches a temporary list named `Marginator (temporary)`, so the `Marginator` list survives. Terms are `{ searchString, isExact, quantity }`. **Throws** if any value contains `;` or `^`. Unlike `MultiSearch`, it does not check that the auction house is open (`Source/API/v1/MultiSearch.lua:99-108`). |

- The auction price is the **lowest listing seen at the last scan**. It is one auction deep and moves with every undercut.
- Auctionator has no data on what actually sells. TSM and ForeverLedger log the player's own sales; see `tsm.md` and `foreverledger.md`.

## Outside the public API

- Price history: `Auctionator.Database:GetPriceHistory(dbKey)`, always inside `pcall`. For a plain item, `dbKey` is `tostring(itemID)` (`Integrations/Auctionator/Forever/PriceHistory.lua`).
- Scan times: `Auctionator.SavedState.TimeOfLastReplicateScan` and `TimeOfLastBrowseScan`, unix seconds. `TimeOfLastGetAllScan` is read by `Data/DataAge.lua` but is absent on this client.

## Saved variables

File: `WTF/Account/<account>/SavedVariables/Auctionator.lua`.

- `AUCTIONATOR_PRICE_DATABASE`: one entry per realm. The current realm is `{serialized = true, [1..n] = <CBOR string parts>}`; other realms can be a bare CBOR string. Each part is its own CBOR map of about 10,000 items. Auctionator decodes each part separately and merges the maps (`Source/Variables/Main.lua:112-123`, `:205-223`); decoding the joined bytes gives only the first part. The result maps item key to a record:
  - `m`: current price in copper.
  - `h`, `l`, `a`: per day, the highest and lowest of each scan's cheapest price, and the highest quantity seen (`Source/Database/Mixin.lua:16-40`). Keyed by day number.
  - `l` is only stored when it differs from `h` for that day. `GetPriceHistory` falls back to `h` (`Source/Database/Mixin.lua:154-183`).
- Day numbers count days since `SCAN_DAY_0`, local midnight on Jan 1 2020 (`Source/Constants/Main.lua:14`).
- History is pruned past 21 days by default (`Source/Database/Mixin.lua:30-78`, `Source/Config/Main.lua:111`).
- `AUCTIONATOR_VENDOR_PRICE_CACHE`: item ID to vendor copper.
- `AUCTIONATOR_POSTING_HISTORY`: the player's own posts (price, quantity, time), last 10 per item by default, merging same-day posts at the same price (`Source/PostingHistory/Mixin.lua:33-55`, `Source/Config/Main.lua:112`). It records posts, never whether they sold.

## Traps

- Prices are per machine. They are empty until the owner scans on that machine.
- A shopping search updates the price database and fires the `RegisterForDBUpdate` callbacks, like a scan does (`Source_ModernAH/IncrementalScan/Mixins/Frame.lua:159-164`).
- Its Selling tab and the player's own posts save prices through `Database:SetPrice` without firing `RegisterForDBUpdate` (`Source_ModernAH/Tabs/Selling/Mixins/SaleItem.lua:503`, `:562`, `:762`). `Data/Prices.lua` copes by comparing prices, not by waiting for the signal.
- A missing price is nil. Show it as unknown, never as zero.
- The auction house cut is 5 percent; read the factor from `Auctionator.Constants.AfterAHCut`.

## Sample

Real data, trimmed and anonymized: `auctionator.sample.lua`, next to this file. It holds `WTF/Account/<account>/SavedVariables/Auctionator.lua`, cut to the sample item set listed in its header. The price database keeps only the realm with the most data, so there's no example of the bare CBOR string form below. `AUCTIONATOR_RECENT_SEARCHES` and `AUCTIONATOR_SELLING_GROUPS` are left out.

`AUCTIONATOR_PRICE_DATABASE` is CBOR on disk: the current realm is `{serialized = true, [1..n] = <binary part>}`, and other realms can be a bare CBOR string. Each part is its own CBOR map, decoded separately and merged, the way Auctionator does it (`Source/Variables/Main.lua:205-223`). The sample stores it decoded as `AUCTIONATOR_PRICE_DATABASE_DECODED`. Per item key (`"2842"` for a plain item, `"gr:<id>:<suffix>"` for gear with a random suffix):

- `m`: lowest buyout at the last scan, in copper. This is what `GetAuctionPriceByItemID` returns.
- `h` / `l`: per day, the highest and lowest of each scan's cheapest price.
- `a`: how many were up per day.
- Day keys are strings counting days since 2020-01-01 (`Auctionator.Constants.SCAN_DAY_0`), at local midnight, not UTC.
- `l` is only stored when it differs from `h` for that day.
- `AUCTIONATOR_VENDOR_PRICE_CACHE` can hold fractional copper (`4.6`).
