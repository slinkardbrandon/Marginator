# TradeSkillMaster (TSM)

TSM is a large auction and crafting addon. Marginator treats it as optional: with it, the panel knows how well things sell. Read this before changing `Data/SaleRate.lua`, `Data/Market.lua` or `Data/DataAge.lua`.

Source paths below are relative to `<WoW>/_forever_/Interface/AddOns/TradeSkillMaster/`. It is also the best reference for how to call Blizzard APIs on Forever; look under `LibTSMWoW/Source/API`.

## Where the data comes from

- Market data comes from a **desktop app** that downloads it and writes it into the `TradeSkillMaster_AppHelper` addon folder (`AppData.lua`). The game reads it only at login or `/reload`.
- The app refreshes that file whether or not the game is running. Realm prices refresh roughly hourly; region statistics about once a day.
- The player's own sales come from TSM's accounting, which lives in TSM's saved variables. See "Accounting" below.

## API

The public API is the global `TSM_API`. Marginator uses `TSM_API.GetCustomPriceValue(priceString, "i:<itemID>")`, always inside `pcall`.

- Values come back rounded to whole numbers. For a rate or a count, ask for `"<source> * 1000"` and divide by 1000. TSM's own code does the same.
- `TSM_API` has no recipe lookup and no way to ask how old the data is. `Data/DataAge.lua` reads the download time by hooking the loader.

| Source | Meaning | Scope |
| --- | --- | --- |
| `DBMarket` | smoothed market value | this realm |
| `DBHistorical` | longer-term price | this realm |
| `DBRegionSaleRate` | share of posted auctions that sell, 0..1 | region |
| `DBRegionSoldPerDay` | items sold per day | region |
| `AvgSell` | the player's average sale price | this account |
| `SaleRate` | the player's sales / (sales + expired + cancelled) (`Accounting.lua:317-324`) | this account |

- Region figures cover every realm. On the owner's realm, prices run several times higher than the region average, so `DBRegionSaleAvg` is misleading and is not used. Price from realm sources.
- `DBRegionSoldPerDay` is large for common items (thousands a day), so suggested quantities often hit the cap.

## AppData file

File: `<WoW>/_forever_/Interface/AddOns/TradeSkillMaster_AppHelper/AppData.lua`.

- One block per data set (realm, region, and so on), such as `AUCTIONDB_NON_COMMODITY_DATA`, each with a `downloadTime` (`Data/DataAge.lua:19` reads it).
- Each block's rows are base 32 strings, decoded per `AuctionDB.lua:245-253`. Fields like `regionSalePercent` and `regionSoldPerDay` are stored times 1000, and TSM divides on read (`LibTSMApp/.../AuctionDBConfig.lua:33`).
- The file holds only the latest values. There is no history.

## Accounting (the player's own sales)

File: `WTF/Account/<account>/SavedVariables/TradeSkillMaster.lua`, keys `r@<realm>@internalData@csv*`. Each key is one CSV string with a header row. `time` is unix seconds; `price` is copper per item.

| Key | Columns |
| --- | --- |
| `csvSales`, `csvBuys` | `itemString,stackSize,quantity,price,otherPlayer,player,time,source` (`source` is Auction, Vendor or Trade) |
| `csvExpired`, `csvCancelled` | `itemString,stackSize,quantity,player,time` |
| `csvIncome`, `csvExpense` | money moves not tied to an item sale (postage, transfers) |

- It is per realm, with the character in the `player` column.
- TSM records a sale when the player loots the auction mail, by wrapping `TakeInboxMoney`, `TakeInboxItem` and `AutoLootMailItem` (`LibTSMWoW/Source/API/Inbox.lua:269-275`). Nothing is recorded until the mail is taken.
- Unit price is `(bid - ahcut) / quantity`. Sale time is backdated from the mail's days left: `now + (daysLeft - 30) * 86400` (`LibTSMService/Source/Ledger/Mail.lua:170-185`).
- The invoice names the item, not its ID. TSM maps the name back (`Mail.lua:178-181`).
- Retention: sales and buys are capped at 55,000 rows and trimmed to 50,000 (`LibTSMService/Source/Ledger/Transactions.lua:64-65`). There is no age limit. Expired and cancelled rows are only cleared by hand from the settings screen.
- This is the only source on disk with expired and cancelled counts, so it is the only one that can give a real sale rate.

## Traps

- TSM's market data is downloaded per machine. Without the desktop app running, `TSM_API` returns nil.
- Some TSM code asserts the client is not Vanilla or TBC Classic (`LibTSMWoW/Source/API/AuctionHouse.lua:483`). Don't assume a TSM code path runs on Forever just because it exists.
