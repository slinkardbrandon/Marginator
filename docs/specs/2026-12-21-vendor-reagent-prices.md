# Vendor reagents: vendor or auction house

> Spec session: 2026-12-21
> Replaces the decision "A vendor-sold reagent is always a vendor errand, even when an auction is cheaper".
> Touches a new `Core/Sourcing.lua`, `Core/Profit.lua`, `Core/Queue.lua`, `Data/Prices.lua`, a new `Static/VendorPrices.lua` and its generator, `Main.lua`.

## Summary

- Before: a vendor reagent was always a vendor errand, but profit costed it at an auction listing when one undercut the vendor. Cost and errand disagreed.
- Before: a reagent counted as vendor-sold only if Auctionator's vendor cache had it, which needs that vendor opened on this machine. Unseen vendor reagents (vials, thread, flux, dyes) were costed and shopped at auction prices.
- Now: one module, `Core/Sourcing.lua`, decides vendor or auction house. Profit and the queue both call it, so the cost shown is the errand taken.
- A listing under the vendor price, or within a premium the owner sets, is bought at auction to save the run across the city.
- A shipped table of vendor prices fills the gap when Auctionator's cache has none.

## Key decisions

| Decision | Why |
| --- | --- |
| Sourcing is its own pure `Core/` module | Owner wants the rule isolated, reused across Marginator and easy to change. |
| Premium is a share above the vendor price, default 0 | 0 buys at auction only when it undercuts the vendor. Raising it values the vendor run. |
| Set by `/marginator skiprun <0-100>`, saved as `MarginatorDB.vendorPremium` | Same pattern as `thin`, `slow` and `spike`. |
| Only a live listing can pull a vendor item to auction | With nothing listed there is nothing to buy; the recent median is ignored for vendor items. |
| Tie at the limit goes to the vendor | The vendor never runs out of stock; one listing can. |
| Auctionator's vendor cache wins over the shipped table | It holds what this character was charged, reputation discount included. The table is the base price. |
| Table is generated, never edited by hand | Same as `Static/RecipeMap.lua`: one pinned source, rerunnable. |
| Table prices come from the Forever client's `ItemSparse` `BuyPrice` divided by `VendorStackCount` | Forever sells some reagents in fives (Empty Vial is 20 copper for 5). The Classic dataset's own prices run a few percent low. |
| Only items a vendor always stocks count as vendor-sold; the shipped table is that list | Owner's rule: limited stock is disregarded entirely. A limited-stock vendor (Copper Ore, Linen Cloth) runs out, and Auctionator's cache may hold its price anyway. |
| Table holds items used by a profession recipe on Forever | Nothing else is ever a reagent. |
| `Learn` is unchanged | A recipe item is a one-off buy, priced at its cheapest source. |

## Contract

`Core/Sourcing.lua`:

- `Sourcing.DEFAULT_PREMIUM = 0`.
- `ctx.isAlwaysStocked(itemID) -> boolean`, optional. `false` drops the vendor price, so the item prices and shops as auction only. Nil trusts every vendor price.
- `Sourcing.VendorPrice(itemID, ctx)`: the vendor price, or nil for a limited-stock item.
- `Sourcing.Premium(ctx)`: `ctx.vendorPremium`, nil means the default, negative counts as 0.
- `Sourcing.AuctionLimit(vendor, ctx)`: `vendor * (1 + premium)`.
- `Sourcing.Buy(itemID, ctx) -> price, "vendor"|"auction"` or `nil, nil`:
  - vendor known and a live listing strictly under the limit: the listing, `"auction"`.
  - vendor known otherwise: the vendor price, `"vendor"`.
  - no vendor: the live listing, else `ctx.getRecentPrice`, as `"auction"`.
  - neither: `nil, nil`.

Callers:

- `Profit` buys through `Sourcing.Buy`; craft still wins when cheaper.
- `Queue` freezes the source `Profit.UnitCost` returned: `"craft"`, `"vendor"`, else `"auction"`.
- `Prices.GetVendorPrice(itemID)`: Auctionator's cache, else `ns.VENDOR_PRICES[itemID]`, else nil.
- `Prices.IsAlwaysStocked(itemID)`: true only for items in `ns.VENDOR_PRICES`. `Main.lua` passes it as `ctx.isAlwaysStocked`.

## Limitations

- Auctionator's price is the lowest listing, one auction deep. A batch needing 40 vials may find only 5 at that price; the shopping list then shows the rest dearer, and the owner tops up at the vendor.
- An always-stocked item missing from the Classic dataset (a Forever-only reagent) is treated as auction only until it is added to the generator.
- Reputation discounts only count once Auctionator has cached that vendor for this character.

## Tests

- `spec/sourcing_spec.lua`: premium defaults and clamping; limited-stock items go to auction; vendor only; auction above, below and tied with vendor; within and at the premium limit; recent median ignored for vendor items and used otherwise; nothing priced.
- `spec/profit_spec.lua`: a vendor reagent ignores the recent median; the existing buy-price cases still hold.
- `spec/queue_spec.lua`: an undercut vendor reagent freezes as an auction errand; within and past the premium.

## Manual checks (in-game)

- On a machine whose Auctionator has never opened a trade supplies vendor, an alchemy recipe using Empty Vial shows the vial under vendor, not auction, in the recipe panel.
- Starting a batch with that recipe puts the vial on the vendor errand line, not the Auctionator shopping list.
- With a vendor reagent listed under its vendor price, a new batch puts it on the Auctionator shopping list instead.
- `/marginator skiprun 20` moves a reagent listed 10% over vendor to the shopping list on the next batch; `/marginator skiprun 0` moves it back.
- After opening a trade supplies vendor, the panel's vial price matches what the vendor charges.
