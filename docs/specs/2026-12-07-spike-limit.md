# Spike limit: sell at today's price when it is only somewhat above usual

> Spec session: 2026-12-07
> Changes the sell-price rule in `Core/Price.lua`. Replaces the decision "Picks price an item at the lower of its cheapest listing and realm `DBMarket`".

## Summary

- Before: a listing above the usual price (TSM `DBMarket`, else Auctionator's recent median) was always priced at usual.
- Now: a listing up to `spikeLimit` above usual prices at the listing. Only a listing past that limit falls back to usual.
- Default limit is 50%. `/marginator spike <0-1000>` changes it; `0` restores the old rule.
- Why: TSM's market value is a smoothed average and lags real demand. Before raid reset, Elixir of the Mongoose listed at about 1g 24s against a 1g 5s market value. The old rule called it a loss and hid it.

## Key decisions

| Decision | Why |
| --- | --- |
| Limit is a share above usual, default 0.5 | Catches a real pre-raid spike (Mongoose was 18% above) and still ignores a silly listing. |
| Saved in `MarginatorDB.spikeLimit`, set by slash command | The owner did not want buried math. Same pattern as `thin` and `slow`. |
| A sale priced above usual is flagged `spike` and shown | A spike pick may not hold if crafted now and listed after the spike. |
| Bait rule unchanged | Low-side protection is a separate problem. |

## Contract (`Core/Price.lua`)

- `Price.DEFAULT_SPIKE_LIMIT = 0.5`.
- `Price.Sell(listed, usual, usualSource, spikeLimit)`; `spikeLimit` nil means the default, a negative number counts as 0.
- Sale gains `spike` (boolean) and `spikeLimit` (number, only when `usual` is known).
- `listed > usual` and `listed <= usual * (1 + spikeLimit)`: `price = listed`, `spike = true`.
- `listed > usual * (1 + spikeLimit)`: `price = usual`, `capped = true`.
- Every other case is unchanged.

## Wiring

- `Core/Profit.lua` passes `ctx.spikeLimit`. `Core/Picks.lua` copies `spike` onto the pick.
- `Data/Market.lua` gains `Market.Sale(itemID)`, which reads `MarginatorDB.spikeLimit`. `Data/API.lua` and `UI/Batch.lua` use it, so every caller prices the same way.
- `Main.lua`: default `spikeLimit = 0.5`, `ctx.spikeLimit`, the `spike` slash command.

## UI

- Tooltips (`Style.SaleNotes`): a spike sale says "Priced at today's listing, N% above usual (limit M%)". A capped sale says the listing is more than M% above usual.
- Craft today: a spike pick's total is gold instead of green, and its tooltip warns that the profit relies on today's raised price.
- The All recipes Profit column tip describes the new rule.

## Tests

- `spec/price_spec.lua`: spike under, at and over the limit; limit 0 is the old rule; nil means the default.
- `spec/picks_spec.lua` and `spec/profit_spec.lua`: existing capped cases use a listing past the limit; a new case covers a spike pick.

## Manual checks (in-game)

- Elixir of the Mongoose appears in Craft today while its listing stays within 50% of market value, with a gold total.
- Its tooltip shows the spike line with the right percentage.
- `/marginator spike 0` hides it again; `/marginator spike 50` brings it back.
- A capped item's tooltip names the limit.
