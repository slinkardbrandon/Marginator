# Data samples

Real data from the owner's machine, trimmed and anonymized, so an agent that can't run the game can see what Marginator reads. The `.lua` files are generated. Don't edit them by hand.

## Refreshing

Run from the repo root on a machine with the game installed, after a `/reload` or logout so saved variables are on disk:

```
python3 tools/snapshot-samples.py
```

Python 3.8+, no packages. It finds the `_forever_` folder and the account with the most data; `--help` lists overrides. It checks every file before writing any. If one still contains a known character name, player name or account ID, it writes nothing. TSM files are optional; ForeverLedger is required because it picks the sample recipes.

## What's in each file

Every file is trimmed to one item set: 10 learned recipes, their crafted items and their reagents. Each file's header lists the recipes. `foreverledger.lua` is the exception: its `recipeBook` keeps 41 recipes across 12 professions, so it includes recipes outside the set. A recipe can be priced end to end from `auctionator.lua` and `tsm-appdata.lua`.

`tsm-savedvars.lua` is out of step: its sales rows don't match this machine's TSM file, and its expired and cancelled rows are for items outside the set. It can't reproduce `SaleRate` or `AvgSell` until it's regenerated.

Names are swapped out: the owner's characters are `Alt1`, `Alt2` and so on, other players are `Player1`, `Player2`, chat messages are removed and player GUIDs are zeroed. The script only knows the name fields listed in `OTHER_PLAYER_KEYS`; when a source adds a new one, add it there.

| File | Source on disk | Marginator reads it through |
| --- | --- | --- |
| `auctionator.lua` | `WTF/Account/<account>/SavedVariables/Auctionator.lua` | `Auctionator.API.v1`, `Auctionator.Database` (`Data/Market.lua`) |
| `tsm-appdata.lua` | `Interface/AddOns/TradeSkillMaster_AppHelper/AppData.lua` | `TSM_API.GetCustomPriceValue` (`DBMarket`, `DBRegionSaleRate`, ...) |
| `tsm-savedvars.lua` | `SavedVariables/TradeSkillMaster.lua` | `AvgSell`, `SaleRate` (the player's own sales) |
| `foreverledger.lua` | `SavedVariables/ForeverLedger.lua` | nothing; another addon's data. It's the only sample with recipes, reagents and items per craft, which Marginator gets live from `C_TradeSkillUI` |

## Decoding notes

**Auctionator.** `AUCTIONATOR_PRICE_DATABASE` is CBOR on disk: the current realm is `{serialized = true, [1..n] = <binary part>}`, and other realms can be a bare CBOR string. Each part is its own CBOR map, decoded separately and merged, the way Auctionator does it (`Source/Variables/Main.lua:205-223`). The sample stores it decoded as `AUCTIONATOR_PRICE_DATABASE_DECODED`. Per item key (`"2842"` for a plain item, `"gr:<id>:<suffix>"` for gear with a random suffix):

- `m`: lowest buyout at the last scan, in copper. This is what `GetAuctionPriceByItemID` returns.
- `h` / `l`: per day, the highest and lowest of each scan's cheapest price.
- `a`: how many were up per day.
- Day keys are strings counting days since 2020-01-01 (`Auctionator.Constants.SCAN_DAY_0`), at local midnight, not UTC.
- `l` is only stored when it differs from `h` for that day.
- `AUCTIONATOR_VENDOR_PRICE_CACHE` can hold fractional copper (`4.6`).

**TSM AppData.** Each block on disk is one call: `LoadData(kind, realm, [[return {downloadTime=..., fields={...}, data={{item, v1, v2}, ...}}]])`. `TSM_APPDATA_BLOCKS` keeps the values as stored, base 32 (`"QS"`). `TSM_APPDATA_DECODED` has them as integers, decoded the way `LibTSMService/Source/AuctionDB/AuctionDB.lua` does it. Money fields are copper. `regionSalePercent` and `regionSoldPerDay` are stored times 1000: `833` means a 0.833 sale rate. TSM divides by 1000 before `TSM_API` returns them.

Which field each TSM price source reads (from `LibTSMApp/Source/Config/AuctionDBConfig.lua`):

| Source | Field | Block |
| --- | --- | --- |
| `DBMarket` | `marketValue` | `AUCTIONDB_NON_COMMODITY_SCAN_STAT` |
| `DBMinBuyout`, `DBRecent`, `DBNumAuctions` | `minBuyout`, `marketValueRecent`, `numAuctions` | `AUCTIONDB_NON_COMMODITY_DATA` |
| `DBHistorical` | `historical` | `AUCTIONDB_NON_COMMODITY_HISTORICAL` |
| `DBRegionMarketAvg` | `regionMarketValue` | `AUCTIONDB_REGION_STAT` |
| `DBRegionHistorical` | `regionHistorical` | `AUCTIONDB_REGION_HISTORICAL` |
| `DBRegionSaleAvg`, `DBRegionSaleRate`, `DBRegionSoldPerDay` | `regionSale`, `regionSalePercent`, `regionSoldPerDay` | `AUCTIONDB_REGION_SALE` |

**TSM saved variables.** Keys look like `scope@name@section@field`: `g` global, `r` realm, `f` faction, `s`/`c` character, `p` profile. Only the accounting CSVs are kept (`TSM_ACCOUNTING_CSV`, filtered to the item set), plus `TSM_DB_KEYS` listing every key and its type. `TSMItemInfoDB`, an encoded item cache, is left out.

**ForeverLedger.** Table shape is kept, but long lists of records are cut to 5 entries, in their original order, and item-keyed tables to the item set. Some formats, as observed:

- `history`: `"day:low:high|..."`, with days since 1970-01-01.
- `historyHourly`: the same, but hours since 1970-01-01, with a quantity on the end.
- `prices[realm][item].l`: `"price:cumulativeQty,..."`, the listings ladder from the last scan.
- `recipeBook` is keyed by profession name, then recipe spell ID. It and `chars[*].profs[*].recipes` map the spell ID to `{n = name, out = itemID, oq = items per craft, r = {{itemID, qty}, ...}}`. `oq` is usually 1; bandages, ammo and the like run higher.
