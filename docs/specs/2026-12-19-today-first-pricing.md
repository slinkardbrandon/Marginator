# Today-first pricing

Status: built, not tested in-game.

## Why

The Dec 17 Forever hotfix cut alchemy reagents and doubled herb yields. Potion prices crashed within a day. Marginator kept pricing crafts at the old market value in three places, and recommended crafts that lost money:

- A listing under half of `DBMarket` counted as bait and priced at `DBMarket`.
- An item with no listing had no price at all.
- The queue summary showed only the profit planned at batch start.

## Decisions

| Decision | Why |
| --- | --- |
| Every sale price goes through `Price.Sell` | One rule for Craft today, All recipes, Learn, the queue, the craft log and `MarginatorAPI`. |
| Bait is flagged but prices at the listing | A patch can drop a whole market for real. Pricing low only ever undersells a pick. |
| With no listing, price at the 5-day scan median | The median daily low of Auctionator's last 5 scan days (`Price.HistoryUsual`). It is this realm and what the player saw, unlike `DBMarket`, which lags. |
| The spike cap stays | Decided Dec 7, see `2026-12-07-spike-limit.md`. Reconfirmed with the owner. |
| The queue summary shows live profit, with planned in brackets | Matches the row margins: "profit 40g (81g)". |

## Contracts

`Price.Sell(listed, usual, usualSource, spikeLimit, recent)`

- `recent` is the 5-day scan median, copper or nil.
- With a positive `listed`, behaves as before, except bait keeps `price = listed`.
- With no positive `listed` and a positive `recent`: `{ price = recent, recent = recent, fallback = true, capped = false, spike = false, bait = false, usual, usualSource, spikeLimit }`. `listed` is nil.
- With neither: nil.

`Market.Recent(itemID)` returns the 5-day scan median or nil. `Market.Usual` uses it as its own fallback, as before.

`Profit.Evaluate` ctx gains `getRecentPrice = function(itemID) -> copper|nil`, optional. A reagent with no listing uses it too, before the vendor-versus-auction choice.

`Queue.LiveProfit(queue, saleFor, afterCut)` returns today's revenue for every target craft minus the frozen spend, or nil when any item has no sale. `saleFor(itemID)` returns a `Price.Sell` result or nil.

## UI

- Bait tooltips show "Usual price" beside the warning.
- A fallback sale shows "No listing today: priced at the 5-day scan median."
- Queue summary: `profit <live> (<planned>)`, or `profit ? (<planned>)` when an item has no price.
- Craft log "Now" uses `Market.Sale` instead of the raw listing.

## Known gap

"Today's listing" is Auctionator's current price for the item: the lowest listing the last time a scan saw it. An item missing from today's scan can keep an older price. No public Auctionator API says how old one item's price is.

## Manual checks

- Craft today: crashed potions drop or show a loss. Bait-flagged rows show the usual price in the tooltip.
- An output with nothing listed shows a price and the fallback note, not unknown.
- Queue summary shows two profit figures, and the live one moves after a rescan.
- Craft log "Now" matches the auction house.
