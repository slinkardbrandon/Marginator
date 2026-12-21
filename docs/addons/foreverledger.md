# ForeverLedger

ForeverLedger is a Forever-specific addon that tracks gold, sales and recipes. Marginator does not call it or depend on it.

It matters for two reasons:

- Its source is proof that a Blizzard API or UI pattern works on Forever. Several specs copy its approach; cite its file and line when you do.
- Its saved variables hold a second copy of the player's sales, useful for checking TSM's numbers.

Source paths below are relative to `<WoW>/_forever_/Interface/AddOns/ForeverLedger/`.

## Patterns proven on Forever

| Pattern | Where |
| --- | --- |
| The shared profession side strip `ProfessionsFrameTabSideBar` and its tabs | `CraftPanel.lua:1361-1376`, `:1745-1770` |
| Following the selected recipe via `ProfessionsFrame.CraftingPage.SchematicForm` | `CraftPanel.lua:604`, hooks `Init` at `:738` |
| Capturing the recipe list per profession | `Professions.lua:189-290`, `RecipeBook.lua` |
| Recording sales when auction mail is looted (`hooksecurefunc` on `TakeInboxMoney`, `AutoLootMailItem`) | `History.lua:887-925` |
| Seeing sales early at the auction house via `OWNED_AUCTIONS_UPDATED` and `C_AuctionHouse.GetOwnedAuctionInfo` | `Auctions.lua:56`, `:115-140` |
| Own cancels via `AUCTION_CANCELED` | `Auctions.lua:377` |

- The owned-auctions list is only trusted while the auction house is open. Away from it, the list can come back empty (`Auctions.lua:360-363`).
- `CHAT_MSG_SYSTEM` sale messages carry the item name only, no price or quantity (`History.lua:875-882`).

## Saved variables

File: `WTF/Account/<account>/SavedVariables/ForeverLedger.lua`, global `ForeverLedgerDB`.

- `sales`: one row per auction sale, `{t, c, n, q, a, dep, cut, b}`.
  - `t` is unix seconds and `c` is `Name-Realm`.
  - `n` is the item **name**, not its ID.
  - `q` is quantity, and `a` is copper after the cut, minus the deposit. `dep` and `cut` are the deposit and the cut.
  - `b` is the buyer.
- Rows are kept 30 days, then folded into monthly totals in `ledgerMonths` (`History.lua:13`, `:189-202`). Monthly totals are kept a year (`:53`, `:214`). The row log is also capped at 10,000 (`:12`, `:365-380`).
- `myAuctions`: the last list of the player's auctions seen per character, with `sold` and `soldAt`.
- `historySold2`: sold counts it **infers** from listings vanishing between scans. That is market data, not the player's sales.
- It has no expired or cancelled log. `otherLog` only has `ahDepositBack` money rows with no item attached.
- `recipeBook` uses "recipe book" for something different from Marginator's term; see `CONTEXT.md`.

## Traps

- It keys sales by item name, so joining it to TSM or Auctionator needs a name to ID lookup.
- It can share data with a sync partner (`Sync.lua:52`). Rows may come from another account.
- Not checked: whether a sale is recorded when mail is auto-collected rather than clicked.
