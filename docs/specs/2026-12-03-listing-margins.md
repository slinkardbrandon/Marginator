<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Shared sell price and listing margins

> Spec session: 2026-12-03
> Builds on `docs/specs/2026-11-30-build-queue.md` and `docs/specs/2026-12-03-queue-parts-and-timers.md`. Follow-ups: #7 (real purchase cost), #8 (Auctionator, TSM, or both).

## Summary

- One sell-price rule in `Core/` replaces the two that exist today. "All recipes" prices at the cheapest listing, while "Craft today" caps it at realm `DBMarket`, so one recipe shows two profits.
- The rule caps the cheapest listing at the item's usual price. A listing under half of usual counts as likely bait, so the price uses usual instead and the result is flagged.
- "Ready to list" rows show the margin at today's price next to the planned margin, and tooltips show the full numbers. A double-check nudge fires on a loss, a thin margin, or bait. Marginator never says post or hold.

## Key Decisions

| Decision | Why |
| --- | --- |
| One rule, `Price.Sell`, used by Profit, Picks and the queue | Both tabs and the queue must agree on profit. |
| Usual price is `DBMarket`, else the median daily low over Auctionator's last 5 scan days before today, else none | Works for Auctionator-only users. `Market.Usual` is the seam #8 swaps providers behind. |
| Bait means a listing under 50% of usual (`Price.BAIT_RATIO`, a constant) | One scam listing must not hide a good recipe or lowball a batch plan. |
| A bait listing prices at usual and sets `bait` | The flag still warns; the number stays honest. |
| No usual price: plain listing, no cap, no bait check | Nothing to compare against. |
| Nothing listed: unknown, even with a usual price | Same as today. A missing price is never zero (AGENTS.md). |
| A ready row's state cell shows the current margin with the plan in brackets, for example `+12% (18%)` | Fits the existing column; the detail goes in the tooltip. |
| The nudge fires on margin < 0, margin < `thinMargin`, or bait | A margin below plan but still healthy is information, not a warning. |
| Spent is the frozen `costPerCraft` x made | We don't know what the player paid; that's #7. |
| No new saved fields, no `Queue.VERSION` bump | The planned margin is `profitPerCraft / costPerCraft`, which the queue already stores. |
| Depth checks (gap to the next listing, quantity, time left) are out of scope | Auctionator is one auction deep. These need a live auction house search; later, with posting. |

## Terms Clarified

- **Listing price**: the cheapest auction from Auctionator's last scan. `GetAuctionPriceByItemID`.
  _Avoid_: "market price" (ambiguous with `DBMarket`).
- **Usual price**: `DBMarket`, else the history median. What a listing is judged against.
  _Avoid_: "market value" for the history fallback.
- **Sell price**: what profit is computed from. The output of `Price.Sell`.
- **Bait**: a listing under `BAIT_RATIO` of the usual price.
- **Planned margin**: `profitPerCraft / costPerCraft`, frozen at batch start.
- **Current margin**: profit at today's sell price over the frozen spend, for crafts made.

## Test Cases

In TDD order. Each group only needs the code from the groups above it.

`spec/price_spec.lua` (new):

- Sell returns nil when nothing is listed, even with a usual price
- Sell prices at the listing when there is no usual price, with capped and bait both false
- Sell keeps the listing when it is between half of usual and usual
- Sell treats a listing at exactly half of usual as not bait
- Sell caps at usual and sets capped when the listing is higher
- Sell prices at usual and sets bait when the listing is under half of usual
- Sell carries the usual source through
- Sell ignores a usual price of 0 or less, pricing at the listing with a nil usualSource even when a source is given
- Sell returns nil for a listing of 0 or less
- HistoryUsual returns nil for empty history, and for history with only today
- HistoryUsual leaves out today's entry
- HistoryUsual takes the middle value of an odd count
- HistoryUsual floors the mean of the two middle values of an even count
- HistoryUsual uses only the 5 most recent days before today
- HistoryUsual skips entries with no minSeen
- HistoryUsual skips entries whose rawDay is not a number

`spec/profit_spec.lua` (needs the `spec/helper.lua` change under Wiring first; make it before these tests):

All fixtures: one recipe, output item 100 from one of item 2, reagent at 100 copper, `afterCut` 0.95.

- Evaluate prices revenue at usual when the listing is higher: listing 300, usual 200, revenue 190, profit 90, `sale.capped` true
- Evaluate prices revenue at usual and sets `sale.bait` when the listing is bait: listing 100, usual 400, revenue 380, profit 280
- Guard, not a red-green step (green today): Evaluate leaves revenue nil when nothing is listed, even with a usual price: no listing, usual 200, revenue and `sale` nil, status `unknown`
- Guard, not a red-green step (green before any Profit change): Evaluate prices at the listing when the ctx has no `getUsualPrice` at all: build the ctx with `helper.ctx`, set `ctx.getUsualPrice = nil`, listing 300, revenue 285
- Guard, not a red-green step: existing tests stay green with no `usual` override

`spec/picks_spec.lua`:

The file's `setup` helper takes `options.market` today. Add `options.usual`, passed as `usual = { [100] = options.usual }` to `helper.ctx`. Reagent cost stays 100.

Replace the three "pricing" tests with these, asserting the copper values given:

| Test | listed | usual | sellPrice | capped | bait | profit |
| --- | --- | --- | --- | --- | --- | --- |
| prices at the cheapest listing when there is no usual price | 300 | none | 300 | false | false | 185 |
| caps at the usual price when the listing is higher | 300 | 200 | 200 | true | false | 90 |
| keeps the listing when the usual price is higher | 300 | 500 | 300 | false | false | 185 |
| prices at the usual price and flags bait when the listing is under half of it | 100 | 400 | 400 | false | true | 280 |

- In the "filters" group, change "drops a recipe that only profits at an inflated listing" from `market = { marketValue = 100 }` to `usual = 100`. Listing 300 caps to 100, giving revenue 95 and profit -5, so the recipe is dropped.
- No other test in the file reads `marketValue`. The quantity tests keep using `market` for `soldPerDay` and `available`.
- In the "pricing" describe block, add a test that `Profit.Evaluate` gives profit 90 for the capped fixture and 280 for the bait fixture, matching the pick table. Both tabs then read the same concrete number, not just each other's.

`spec/queue_spec.lua`, `ListingCheck`:

Fixture: an item with `costPerCraft = 100`, `profitPerCraft = 80` (planned margin 0.8), `yield = 1`, `made = 4`. Call with `afterCut = 0.95` and `thinMargin = 0.05`. A sale is `{ price = <n>, bait = false }` unless stated.

| Test | Change from fixture | spent | returns | profit | margin | reasons |
| --- | --- | --- | --- | --- | --- | --- |
| gives spent, returns, current and planned margin | price 200 | 400 | 760 | 360 | 0.9 | none |
| uses the yield in returns | price 200, `yield = 2` | 400 | 1520 | 1120 | 2.8 | none |
| does not nudge when the margin is below plan but healthy | price 150 | 400 | 568 | 168 | 0.42 | none |
| nudges with "loss" when profit is negative | price 100 | 400 | 380 | -20 | -0.05 | `loss` |
| nudges with "thin" when the margin is under thinMargin | price 108 | 400 | 408 | 8 | 0.02 | `thin` |
| nudges with "bait" when the sale is bait, even with a healthy margin | price 200, `bait = true` | 400 | 760 | 360 | 0.9 | `bait`, and `check.bait` true |
| leaves returns, profit and margin nil with no sale | `sale = nil` | 400 | nil | nil | nil | none, `check.bait` false |
| leaves the planned margin nil when costPerCraft is 0 | `costPerCraft = 0`, price 200 | 0 | 760 | 760 | nil | none |

- Every row also asserts `plannedMargin`: 0.8, except the last row, where it is nil.
- Compare margins with `assert.is_near(expected, actual, 1e-9)`.

## Implementation Plan

### Approach

1. New `Core/Price.lua`, tests first. Add it to `Marginator.toc` and `CORE_FILES`, before `Core/Profit.lua`.
2. The `spec/helper.lua` ctx change from Wiring, then `Core/Profit.lua` and `Core/Picks.lua` through `Price.Sell`, tests first.
3. `Queue.ListingCheck` in `Core/Queue.lua`, tests first.
4. `Data/Market.lua`: `Market.Usual`. `Main.lua`: `getUsualPrice` in the ctx.
5. UI: shared formatters into `UI/Style.lua`, then `UI/Panel.lua` and `UI/QueueWindow.lua`. Then docs.

### Data shapes

```lua
-- Sale: the output of Price.Sell. Plain values, never saved.
{ price = number,             -- copper; what profit uses
  listed = number,            -- the cheapest listing
  usual = number|nil,
  usualSource = "market"|"history"|nil,
  capped = boolean,           -- listing above usual, priced at usual
  bait = boolean }            -- listing under BAIT_RATIO of usual, priced at usual

-- History entry, as Data/Market.lua passes it to HistoryUsual.
{ rawDay = number, minSeen = number|nil }  -- rawDay: Auctionator scan day

-- Check: the output of Queue.ListingCheck. Never saved.
{ spent = number, returns = number|nil, profit = number|nil,
  margin = number|nil, plannedMargin = number|nil,
  bait = boolean,
  reasons = string[] }        -- any of "loss", "thin", "bait", in that order
```

### Contracts: `Core/Price.lua` (new, `ns.Price`)

- `Price.BAIT_RATIO = 0.5`, `Price.HISTORY_DAYS = 5`.
- `Price.Sell(listed, usual, usualSource) -> Sale|nil`
  - nil when `listed` is not a number, or is `<= 0`.
  - A `usual` that is not a number, or is `<= 0`, counts as nil.
  - No usual: `price = listed`.
  - `listed < usual * BAIT_RATIO`: `price = usual`, `bait = true`.
  - `listed > usual`: `price = usual`, `capped = true`.
  - Otherwise `price = listed`.
  - `capped` and `bait` are always booleans. `usualSource` is copied only when usual counts; otherwise it is nil, even when one was passed.
- `Price.HistoryUsual(history, today) -> copper|nil`
  - Keep entries whose `rawDay` is a number below `today` and whose `minSeen` is a number. Skip the rest; a nil `rawDay` must not raise. Sort by `rawDay` descending. Keep the first `HISTORY_DAYS`.
  - Odd count: the middle `minSeen`. Even: `math.floor((a + b) / 2)` of the two middle values.
  - nil when nothing is kept.

### Contracts: `Core/Profit.lua`

- New optional ctx field: `getUsualPrice(itemID) -> usual, usualSource`. Missing means no usual price.
- In `Evaluate`, replace the revenue block with:
  - `result.sale = ns.Price.Sell(ctx.getAuctionPrice(outputItemID), <usual, source from ctx.getUsualPrice or nil>)`
  - When `result.sale` is set: `result.revenue = Profit.Revenue(result.sale.price, recipe.yield, ctx.afterCut)`.
- Everything downstream (profit, margin, status, slow) is unchanged. The header comment lists the new ctx field.

### Contracts: `Core/Picks.lua`

- `Evaluate` returns nil when `result.cost`, `result.sale` or `result.profit` is nil, or the result is slow or on cooldown.
- Drop the local listing read and the `marketValue` cap. Use `result.profit` and `result.margin` for the `<= 0` and thin checks.
- Pick fields: `sellPrice = result.sale.price`, `capped = result.sale.capped`, `bait = result.sale.bait`, `usualSource = result.sale.usualSource`, `profit = result.profit`. `cappedByMarket` is removed. `quantity`, `spend`, `total`, `flooded`, `soldPerDay` and `available` are computed as today, from `profit`. `Queue.FromPicks` reads `pick.profit`, so it stays a field.
- `getMarket` is still read for `soldPerDay` and `available`. Its `marketValue` is no longer used here.
- The header comment drops `marketValue` from the `getMarket` shape.

### Contracts: `Core/Queue.lua`

- `Queue.ListingCheck(item, sale, afterCut, thinMargin) -> Check`
  - `spent = item.costPerCraft * item.made`.
  - `plannedMargin = item.profitPerCraft / item.costPerCraft`, or nil when `costPerCraft` is 0.
  - With `sale`: `returns = ns.Profit.Revenue(sale.price, item.yield, afterCut) * item.made`, `profit = returns - spent`, and `margin = profit / spent` when `spent > 0`.
  - Reasons, in this order: `"loss"` when `profit < 0`; `"thin"` when `profit >= 0`, margin is set and `margin < thinMargin`; `"bait"` when `sale.bait`.
  - `bait = sale ~= nil and sale.bait`.
  - Without `sale`: `returns`, `profit` and `margin` are nil, `reasons = {}`, `bait = false`.

### Contracts: `Data/Market.lua`

- `scanHistory` adds `rawDay = tonumber(entry.rawDay)` to each entry. Auctionator's `GetPriceHistory` returns `rawDay` (checked in `Auctionator/Source/Database/Mixin.lua`).
- `Market.Usual(itemID) -> usual, usualSource` (or nil):
  - nil for a non-number `itemID`.
  - `tsmValue("DBMarket", itemID)` when set: return it, `"market"`.
  - Otherwise today's scan day is `math.floor((time() - Auctionator.Constants.SCAN_DAY_0) / 86400)`, the same formula Auctionator uses. When `Auctionator.Constants` or `SCAN_DAY_0` is missing, return nil.
  - `ns.Price.HistoryUsual(scanHistory(itemID, ns.Price.HISTORY_DAYS + 1), today)`. Return it with `"history"`, or nil.
- `Market.GetForPicks` and `Market.Get` are otherwise unchanged.

### Wiring: `Main.lua`, `.toc`, `spec/helper.lua`

- `ns.Refresh` ctx gains `getUsualPrice = ns.Market.Usual`.
- `Marginator.toc`: `Core\Price.lua` as the first Core line.
- `spec/helper.lua`: `"Core/Price.lua"` first in `CORE_FILES`. `helper.ctx` gains `getUsualPrice = function(itemID) local u = (overrides.usual or {})[itemID]; return u, u and (overrides.usualSource or "market") end`.

### UI: `UI/Style.lua`

- Move `signedMoney` and `percent` out of `UI/Panel.lua` as `Style.SignedMoney(value)` and `Style.Percent(rate)`. Panel calls them through `Style`.
- Add `Style.SignedPercent(rate)`: round first with `r = math.floor(rate * 100 + 0.5)`, the same as `Percent`. Then `r > 0` gives `+<r>%`, `r < 0` gives `-<|r|>%`, and `r == 0` gives `0%`. Never `+0%` or `-0%`.
- Add `Style.WARNING_ICON = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"`. Not verified on Forever; it's listed in the manual checks.
- Add `Style.SaleNotes(sale)`: adds tooltip lines for a Sale. Used by both windows:
  - bait: `Cheapest listing is far below its usual price. It may be bait; check before matching it.` in `WARNING`.
  - capped: `The cheapest listing is above the usual price, so this uses the usual price.` in `GREY`.
  - usual source, when bait or capped: `Usual price: TSM market value` or `Usual price: recent Auctionator scans`, in `GREY`.

### UI: `UI/Panel.lua`

- Pick tooltip: replace the `cappedByMarket` note with `Style.SaleNotes(pick.result.sale)`.
- Recipe tooltip: after "Revenue after cut", add `Priced at <sale.price>` when `result.sale` is set, then `Style.SaleNotes(result.sale)`.
- Market section: remove "Profit at market value" and its local. Keep "Lowest listing now", "Market value, your realm" and the `OVERPRICED_RATIO` note.
- Profit column tip: `Gold made per craft: the sale price after the auction house cut, minus reagent cost. The sale price is the cheapest listing, capped at its usual price.`

### UI: `UI/QueueWindow.lua`

- A local `listingCheck(item)`:
  - `sale = ns.Price.Sell(ns.Prices.GetAuctionPrice(item.outputItemID), ns.Market.Usual(item.outputItemID))`
  - returns `ns.Queue.ListingCheck(item, sale, ns.Prices.AfterCut(), MarginatorDB.thinMargin), sale`.
- `setState(row, kind, text, color)`: an optional `color` overrides `STATE_COLORS[kind]`.
- The ready branch of `stateOf` still returns kind `"ready"`, so `NextCraft` and the waiting messages are unaffected. It calls `listingCheck(item)` and returns `"ready", text, nil, nil, color`: colour is a new fifth return value, nil for every other branch. The existing third and fourth values (`craftCount`, `detail`) keep their positions. Text and colour come from the check:

| Check | Text | Colour |
| --- | --- | --- |
| any reason | warning icon, then `SignedPercent(margin)` plus ` (<SignedPercent(plannedMargin)>)` when planned is set, or `?` when margin is nil | `WARNING` |
| margin nil, no reasons | tick icon, `?` | `GREY` |
| otherwise | tick icon, `SignedPercent(margin)`, then ` (<SignedPercent(plannedMargin)>)` when planned is set | `GOOD` |

- The tick icon is `Style.InlineIcon(Style.DONE_ICON, fontSize)` and the warning icon is `Style.InlineIcon(Style.WARNING_ICON, fontSize)`, as `stateOf` draws icons today.
- The word `ready` no longer appears in the cell; the margin text replaces it.

- Rows are checked top-down; the first match wins, so a reason always shows the warning.
- The planned margin uses `SignedPercent` in both the state cell and the tooltip.

- `updateRow` reads `local kind, text, _, _, color = stateOf(item)` and calls `setState(row, kind, text, color)`. Active and part rows get a nil colour, so they are unchanged.
- The ready-row tooltip calls `listingCheck(item)` itself; it does not reuse the row's value.
- Tooltip on a ready item row, after `Made x of y` and before the reagent lines:
  - blank line, then `Listing` in `GOLD`
  - `Spent` = `GetMoneyString(spent)`
  - `Returns at today's price` = money, or `?`
  - `Profit` = `Style.SignedMoney(profit)`: `GOOD` when profit >= 0, `BAD` when negative, `GREY` when nil (shows `?`)
  - `Margin now` = `SignedPercent`, or `?`
  - `Planned margin` = `SignedPercent`, when set
  - `Priced at` = `sale.price`, when set, then `Style.SaleNotes(sale)`
  - one `WARNING` line per reason: loss is `At today's price this sells at a loss. Double-check before listing.`, and thin is `The margin is under your thin threshold. Double-check before listing.` Bait is covered by `SaleNotes`.
  - `GREY`: `Spent is the estimate from when the batch started.`
- Prices update on the existing 5-second refresh ticker. No new events.

### Files to touch

- `Core/Price.lua` (new), `Core/Profit.lua`, `Core/Picks.lua`, `Core/Queue.lua`
- `spec/price_spec.lua` (new), `spec/profit_spec.lua`, `spec/picks_spec.lua`, `spec/queue_spec.lua`, `spec/helper.lua`
- `Data/Market.lua`, `Main.lua`, `Marginator.toc`
- `UI/Style.lua`, `UI/Panel.lua`, `UI/QueueWindow.lua`
- `README.md`: the "How profit is calculated" section gets the sell-price and bait rules. The Craft today pricing bullet moves there. The build queue section gets a Ready to list margin line.
- `CHANGELOG.md`: under Unreleased, add "Ready to list" margins and nudges and the bait flag, and note under Changed that both tabs share one sale price.

### How to verify

- `luacheck Core Data UI Main.lua spec` and `busted` pass in WSL.
- Manual in-game checks for the owner (`/console scriptErrors 1`, then `/reload`):
  - one recipe shows the same profit per craft on "All recipes" and "Craft today"
  - a recipe whose listing sits above `DBMarket` shows "Priced at" equal to the market value, with the capped note
  - a ready row's state cell reads like `+12% (18%)` and is green
  - its tooltip shows Spent, Returns, Profit, Margin now, Planned margin and Priced at
  - `/marginator thin 100` turns ready rows orange with the warning icon and the thin line; `/marginator thin 5` restores them
  - the warning icon texture renders, and is not a green square
  - with TSM disabled, a capped or bait tooltip says `Usual price: recent Auctionator scans`
  - a bait listing, if one turns up, shows the bait note on both tabs and the ready row

### Assumptions

- `BAIT_RATIO` stays a constant for now. A slash command can come later if 50% proves wrong.
- `Market.Usual` calls `DBMarket` again even though `GetForPicks` also reads it. Two pcalls per recipe per refresh is acceptable.
- History counts scan days, not calendar days, so 5 days with gaps may span more than a week. That's fine for a baseline.
- `Profit.Revenue` floors per craft, so `returns` is floored per craft and then multiplied. It's off by at most `made` copper.
