# ForeverLedger

ForeverLedger is a Forever-specific addon that tracks gold, sales and recipes. Marginator does not call it or depend on it.

It matters for two reasons:

- Its source is proof that a Blizzard API or UI pattern works on Forever. Several specs copy its approach; cite its file and line when you do.
- Its saved variables hold a second copy of the player's sales, useful for checking TSM's numbers.

Source paths below are relative to `<WoW>/_forever_/Interface/AddOns/ForeverLedger/`. It updates often, so line numbers drift; function names are the stable reference.

## Patterns proven on Forever

| Pattern | Where |
| --- | --- |
| The shared profession side strip `ProfessionsFrameTabSideBar` and its tabs | `CraftPanel.lua`: the protocol comment at `:1490`, `sideBar()` at `:1500`, `dockBar` at `:1540`, `buildTab()` at `:1963` |
| Following the selected recipe via `ProfessionsFrame.CraftingPage.SchematicForm` | `CraftPanel.lua:734`, hooks `Init` at `:738` |
| Capturing the recipe list per profession | `Professions.lua`: `ns:ScanSkillLines`, `ns:ReadRecipe`; `RecipeBook.lua` |
| Recording sales when auction mail is looted (`hooksecurefunc` on `TakeInboxMoney`, `AutoLootMailItem`) | `History.lua`: `hook()` at `:867-869`, the mail handler at `:887-925`, the hooks at `:934-935` |
| Seeing sales early at the auction house via `OWNED_AUCTIONS_UPDATED` and `C_AuctionHouse.GetOwnedAuctionInfo` | `Auctions.lua:56`, `:115-140` |

- The owned-auctions list is only trusted while the auction house is open. Away from it, the list can come back empty (`Auctions.lua:360-363`).
- `AUCTION_CANCELED` only makes it ask for the owned-auctions list again (`Auctions.lua:377`). It does not log the cancel.
- `CHAT_MSG_SYSTEM` sale messages carry the item name only, no price or quantity (`History.lua:875-882`).

## Saved variables

File: `WTF/Account/<account>/SavedVariables/ForeverLedger.lua`, global `ForeverLedgerDB`.

- `sales`: one row per auction sale, `{t, c, n, q, a, dep, cut, b}`.
  - `t` is unix seconds and `c` is `Name-Realm`.
  - `n` is the item **name**, not its ID.
  - `q` is quantity, and `a` is copper after the cut, minus the deposit. `dep` and `cut` are the deposit and the cut.
  - `b` is the buyer.
  - `dep` and `b` can be missing. On Dec 21, `dep` was on 2,126 of 2,147 rows and `b` on only 388.
- Rows are kept 30 days, then folded into monthly totals in `ledgerMonths` (`History.lua:13`, `:189-202`). Monthly totals are kept a year (`:53`, `:214`). The row log is also capped at 10,000 (`:12`, `:365-380`).
- `myAuctions`: the last list of the player's auctions seen per character, with `sold` and `soldAt`.
- `historySold2`: sold counts it **infers** from listings vanishing between scans. That is market data, not the player's sales.
- It has no expired or cancelled log.
- `otherLog` holds money moves not tied to an item, by source: `loot`, `otherIn`, `ahFee`, `ahDepositBack`, `quest`, `flight`, `mailOut`, `repair`, `training`, trades and more (`History.lua:766`).
- `recipeBook` is keyed by profession name, then recipe spell ID. It uses "recipe book" for something different from Marginator's term; see `CONTEXT.md`.

## Traps

- It keys sales by item name, so joining it to TSM or Auctionator needs a name to ID lookup.
- It can share data with a sync partner (`Sync.lua:52`). Rows may come from another account.
- Not checked: whether a sale is recorded when mail is auto-collected rather than clicked.

## Sample

Real data, trimmed and anonymized: `foreverledger.sample.lua`, next to this file. It holds `SavedVariables/ForeverLedger.lua`. Marginator reads none of it, but it's the only sample with recipes, reagents and items per craft, which Marginator gets live from `C_TradeSkillUI`.

Table shape is kept, but long lists of records are cut to 5 entries, in their original order, and item-keyed tables to the sample item set. `recipeBook` is the exception: it keeps recipes outside the set (53 across 12 professions as of Dec 21, plus an empty `''` key with none, which the real data has too). Some formats, as observed:

- `history`: `"day:low:high|..."`, with days since 1970-01-01.
- `historyHourly`: the same, but hours since 1970-01-01, with a quantity on the end.
- `prices[realm][item].l`: `"price:cumulativeQty,..."`, the listings ladder from the last scan.
- `recipeBook` and `chars[*].profs[*].recipes` map the recipe spell ID to `{n = name, out = itemID, oq = items per craft, r = {{itemID, qty}, ...}}`. `oq` is usually 1; bandages, ammo and the like run higher.
