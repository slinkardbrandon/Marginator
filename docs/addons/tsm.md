# TradeSkillMaster (TSM)

TSM is a large auction and crafting addon. Marginator treats it as optional: with it, the panel knows how well things sell. Read this before changing `Integrations/TSM/`, `Data/SaleRate.lua`, `Data/Market/` or `Data/DataAge.lua`. `Integrations/Blizzard/Forever/Spells.lua` copies one of TSM's Blizzard calls but doesn't call TSM.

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
| `SaleRate` | the player's sales / (sales + expired + cancelled), see below | this account |

- Region figures cover every realm (`Forever-US`; the realm key is `PvP-Alliance`). In the owner's saved variables on Dec 31, region and realm prices sat within about 10% of each other. `DBRegionSaleAvg` is still not used: price from realm sources. TSM has no realm-level sale data on Forever, so sale rate and sold per day are region only.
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
- Unit price is `(bid - ahcut) / quantity`. Sale time is backdated from the mail's days left: `now + (daysLeft - 30) * 86400` (`LibTSMService/Source/Ledger/Mail.lua:187-188`).
- The invoice names the item, not its ID. TSM maps the name back (`Mail.lua:182-185`).
- Retention: sales and buys are capped at 55,000 rows and trimmed to 50,000 (`LibTSMService/Source/Ledger/Transactions.lua:64-65`). There is no age limit.
- Expired and cancelled rows older than 180 days are dropped every time TSM loads them (`LibTSMService/Source/Ledger/Auctions.lua:31`, `:229-239`).
- `SaleRate` counts sales from the last 180 days against every expired and cancelled row kept, so both sides cover about 180 days. It rounds to 0.01 (`LibTSMApp/Source/Accounting/Accounting.lua:317-325`).
- This is the only source on disk with expired and cancelled counts, so it is the only one that can give a real sale rate. ForeverLedger also logs sales, but not failures.

## Traps

- TSM's market data is downloaded per machine. Without the desktop app running, `TSM_API` returns nil.
- Some TSM code asserts the client is not Vanilla or TBC Classic (`LibTSMWoW/Source/API/AuctionHouse.lua:484`). Don't assume a TSM code path runs on Forever just because it exists.

## Sample

Real data, trimmed and anonymized, in two files next to this one because they come from two files on disk.

`tsm-appdata.sample.lua` holds the desktop app's market data, `Interface/AddOns/TradeSkillMaster_AppHelper/AppData.lua`. Marginator reads it through `TSM_API.GetCustomPriceValue`. Each block on disk is one call: `LoadData(kind, realm, [[return {downloadTime=..., fields={...}, data={{item, v1, v2}, ...}}]])`. `TSM_APPDATA_BLOCKS` keeps the values as stored, base 32 (`"QS"`). `TSM_APPDATA_DECODED` has them as integers, decoded the way `LibTSMService/Source/AuctionDB/AuctionDB.lua` does it. Money fields are copper. `regionSalePercent` and `regionSoldPerDay` are stored times 1000: `833` means a 0.833 sale rate. TSM divides by 1000 before `TSM_API` returns them.

Which field each price source reads (from `LibTSMApp/Source/Config/AuctionDBConfig.lua`):

| Source | Field | Block |
| --- | --- | --- |
| `DBMarket` | `marketValue` | `AUCTIONDB_NON_COMMODITY_SCAN_STAT` |
| `DBMinBuyout`, `DBRecent`, `DBNumAuctions` | `minBuyout`, `marketValueRecent`, `numAuctions` | `AUCTIONDB_NON_COMMODITY_DATA` |
| `DBHistorical` | `historical` | `AUCTIONDB_NON_COMMODITY_HISTORICAL` |
| `DBRegionMarketAvg` | `regionMarketValue` | `AUCTIONDB_REGION_STAT` |
| `DBRegionHistorical` | `regionHistorical` | `AUCTIONDB_REGION_HISTORICAL` |
| `DBRegionSaleAvg`, `DBRegionSaleRate`, `DBRegionSoldPerDay` | `regionSale`, `regionSalePercent`, `regionSoldPerDay` | `AUCTIONDB_REGION_SALE` |

`tsm-savedvars.sample.lua` holds the accounting part of `SavedVariables/TradeSkillMaster.lua`. Keys look like `scope@name@section@field`: `g` global, `r` realm, `f` faction, `s`/`c` character, `p` profile. `TSM_DB_KEYS` lists every key and its type. `TSMItemInfoDB`, an encoded item cache, is left out.

- `TSM_ACCOUNTING_CSV` keeps every row of `csvSales`, `csvBuys`, `csvExpired` and `csvCancelled` for the sample item set. Every sample recipe's crafted item has at least one sale and at least one expired or cancelled row, so `SaleRate` and `AvgSell` can be worked out by hand.
- `csvExpense` and `csvIncome` have no item column, so they keep their first 5 rows as a shape example.
- `Merchant` in `otherPlayer` is TSM's placeholder for vendor rows (`LibTSMService/Source/Ledger/Transactions.lua:250`), not a player. It's left as is.
