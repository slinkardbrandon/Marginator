# One price store, then live auction prices

> Spec session: 2026-12-29
> Two PRs, in order. Start after the hub recipe search (`2026-12-29-hub-recipe-search.md`) is committed.

## Summary

- The craft log's "Now" column goes stale at the auction house. Blizzard's Sell tab never feeds Auctionator. Auctionator's own Selling tab saves the price without telling anyone.
- PR 1 gives prices one store, one sale-price path and one refresh path. No price changes.
- PR 2 feeds the store from the game's own auction search results, so every screen sees the listing the player is looking at.

## Out of scope

- Queue targets and spend stay frozen at batch start.
- The spike limit, bait and vendor rules stay as they are.
- The footer still shows the age of the last Auctionator scan.
- Live prices are not saved, and nothing is written to Auctionator's data.

## Key decisions

| Decision | Why |
| --- | --- |
| "Now" stays the full listing price. | Break-even already includes the 5% cut. |
| Newest price wins, judged per item. | An Auctionator shopping search only updates the items it searched. Dropping every live price on it would bring old prices back. |
| Live prices are keyed by plain item ID. | That is how recipes and `GetAuctionPriceByItemID` look items up. |
| A search with no usable listing changes nothing. | Matches Auctionator, which keeps its last price. |
| Live prices reach every caller of the store: hub, craft log, queue, tooltips and `MarginatorAPI`. | One answer everywhere. Craft today can re-rank while browsing, as it does after a scan. |

## PR 1: one path, same prices

### Price store (`Data/Prices.lua`)

- `Prices.GetAuctionPrice(itemID)` stays the only way to read a listing.
- `Prices.OnUpdate(callback)` adds to the store's own list of callbacks. The first call registers one store callback through `auctionator.OnScan`; later calls do not register again.
- When Auctionator reports an update, the store runs every callback in the order added, with no arguments.

### Sale price (`Data/Market/Sale.lua`, `Core/Profit.lua`)

- `ctx.getSale(itemID)` returns a `Price.Sell` result or nil. `Main/Refresh.lua` passes `ns.Market.Sale`.
- `Profit.Evaluate` sets `result.sale = ctx.getSale(recipe.outputItemID)` and no longer calls `Price.Sell`. `ctx.getSale` is required, like `getAuctionPrice`; Core does not guard it.
- `ctx.getUsualPrice` and `ctx.spikeLimit` go away. `ctx.getAuctionPrice` and `ctx.getRecentPrice` stay, because reagent costs use them.
- `UI/Debug.lua` prints `MarginatorDB.spikeLimit` instead of `ctx.spikeLimit`.
- `spec/helper.lua`: `helper.ctx` builds `getSale` from its existing `auction`, `usual`, `usualSource`, `spikeLimit` and `recent` overrides, using the real `Price.Sell`. Existing profit and picks tests keep their inputs and expected values.
- `spec/pane_spec.lua` builds two ctx tables by hand that reach `Profit.Evaluate`. Give each a `getSale` that runs `Price.Sell` on that ctx's own `getAuctionPrice`, and drop `spikeLimit` from the second. Expected values stay.
- Update the comment in `Data/Market/Sale.lua` that says Core/Profit prices on its own.
- Delete the profit test "prices at the listing when the ctx has no getUsualPrice". `spec/price_spec.lua` covers a nil usual price.

### Refresh (`Main/Refresh.lua`)

- New `ns.RequestPriceRefresh()`. It waits `REFRESH_DELAY` (0.2 s); calls during the wait are absorbed. It has its own pending flag: sharing `refreshPending` would let a waiting `RequestRefresh` swallow it. Then it runs, in order:
  1. the same hub refresh `ns.RequestRefresh` does, with its "is anything shown" check. Move that body into a local function both use, and update the "only caller of ns.Refresh" comment.
  2. `ns.CraftLogList.Refresh()`
  3. `ns.Batch.Refresh()`, which also refreshes the tracker
- `Main/Handlers.lua` passes it to `ns.Prices.OnUpdate`. It is the only subscriber.
- `UI/CraftLogList.lua` drops its own `ns.Prices.OnUpdate` call.
- One visible change: the queue and tracker now redraw after a scan. Today they wait for a bag, bank or craft event.

## PR 2: live prices

### Adapter (`Integrations/Blizzard/Forever/AuctionHouse.lua`, new)

| Function | Returns |
| --- | --- |
| `CommodityLow(itemID)` | Lowest `unitPrice` over the loaded results, or nil. |
| `ItemLow(itemKey)` | Lowest `buyoutAmount` over the loaded results, or nil. Bid-only auctions are skipped. |

- Reads `C_AuctionHouse.GetNumCommoditySearchResults`, `GetCommoditySearchResultInfo`, `GetNumItemSearchResults` and `GetItemSearchResultInfo`. Auctionator calls all four on this client (`Source_ModernAH/Tabs/Selling/Mixins/SaleItem.lua`).
- Take the minimum, not the first row: the player can re-sort item results.
- Only positive numbers count. A missing API, a throw, a nil row or a wrong argument type returns nil.
- Add both to the fallbacks in `Integrations/Init.lua` and to `spec/integrations/contracts.lua`. Fence `C_AuctionHouse` in `.luacheckrc` and `spec/lint_fence_spec.lua`.

### Events (`Main/Events.lua`, `Main/CraftEvents.lua`)

| Event | Argument | Handler |
| --- | --- | --- |
| `COMMODITY_SEARCH_RESULTS_UPDATED` | `itemID` | `ns.Prices.RecordLive(itemID, CommodityLow(itemID))` |
| `ITEM_SEARCH_RESULTS_UPDATED` | `itemKey` | `ns.Prices.RecordLive(itemKey.itemID, ItemLow(itemKey))` |

- The item handler ignores an `itemKey` that is not a table, or whose `itemSuffix` is a number other than 0. A random-suffix item is not the plain item.
- These events also fire for Auctionator's and TSM's searches. That is wanted.

### Store rules (`Data/Prices.lua`)

Each entry is `live[itemID] = { price, base, at }`. `base` is Auctionator's price when the entry was recorded, possibly nil. `at` is `time()`.

- **Valid:** an entry is valid while `auctionator.AuctionPrice(itemID) == base`. Once they differ, Auctionator has saved something newer. This also covers its Selling tab and the player's own posts, which save prices without an update signal.
- **Read:** `GetAuctionPrice` returns a valid entry's `price`. An invalid entry is deleted and Auctionator's price returned.
- **Record:** `RecordLive(itemID, price)` ignores a non-number item ID, or a price that is not a positive number. If a valid entry already has that price, it only updates `at`. Otherwise it stores the entry and runs the callbacks.
- **Always signal a new entry**, even when it equals Auctionator's price. Auctionator may have saved that price moments earlier without a signal, leaving the screens stale.
- **Auctionator update:** before running the callbacks, delete every invalid entry, and every entry with `at` earlier than `auctionator.ScanTime()`. `ScanTime` is when a full scan started, so a finished full scan replaces older live prices, and a shopping search leaves other items alone.

Known limits:

- If a shopping search finds exactly the price Auctionator already had, the live price stays until the next full scan or until that item's listings are opened.
- If Auctionator's price changes and changes back with no read or update in between, the live price stays too.

## Tests

Write each before its code. Each step builds only on the ones above it.

- `helper.loadAddon` skips `UI` and `Main`. Tests 4, 5 and 9 load only the Main files they need with `loadfile(path)("Marginator", ns)`, after setting `ns.Main = { handlers = {} }` and stub modules on `ns`.
- `helper.ctx` is called without a namespace, so its `getSale` loads `Price.Sell` through `helper.load()` once and keeps it.

PR 1:

1. `spec/data/prices_spec.lua`: two `OnUpdate` callbacks both run, in order, on one Auctionator update, and Auctionator holds one registration. This replaces the golden test that checks for the raw callback.
2. `spec/profit_spec.lua`: a recipe's revenue uses the price `ctx.getSale` returns, even when `ctx.getAuctionPrice` says otherwise. No sale means no revenue.
3. Regression check, not a red test: every other profit, picks, pane and market test passes with its expected values unchanged.
4. `spec/data/refresh_spec.lua` (new), with `C_Timer.After` stubbed to hold its callback, and the hub, craft log and batch refreshes replaced by counters:
   - a `RequestRefresh` already waiting does not stop a price request from refreshing the craft log and queue
   - three requests inside the delay refresh each screen once
   - a request after that refreshes again
   - with the hub and Blizzard's window hidden, the craft log and queue still refresh and `ns.Refresh` does not run
5. `spec/data/refresh_spec.lua`: load `Main/Handlers.lua`, run its `ADDON_LOADED` handler with stub modules, and fire Auctionator's one registered callback. The craft log counter goes up after the delay.

PR 2:

6. `spec/integrations/blizzard_spec.lua`: both functions meet the contract when the API is missing, empty or throwing. `CommodityLow` finds the lowest of unsorted rows. `ItemLow` skips bid-only rows and returns nil when every row is bid-only. Add `C_AuctionHouse` to that file's `NAMESPACES` and `EXTRA` (which clears it between cases) and the four function names to `throwingNamespace`, or the empty and throwing cases only test a missing API.
7. `spec/data/prices_spec.lua`, with the stub's record edited to act as Auctionator saving a price. Register an `OnUpdate` callback first, or the store never hears Auctionator. Set every `SavedState` scan time before `world.NOW` first: the stub's newest is later than its clock, which would drop every live price.
   - a live price is returned over Auctionator's older one
   - a live price works for an item Auctionator has never seen
   - nil, zero and negative prices change nothing and signal nothing
   - a price Auctionator saves later wins, with no update signal
   - an update after another item's shopping search keeps this item's live price
   - an update from a full scan started after the live price drops it, even when Auctionator's price is unchanged
   - an update from a full scan started before the live price keeps it
   - an entry that lost to Auctionator does not return when Auctionator's price goes back to `base`, with one read while the prices differ
   - recording the same valid price twice signals once
   - a first live price equal to Auctionator's still signals
8. Regression check, green once 7 is: `spec/data/market_spec.lua`, `Market.Sale` uses the live price, and the spike limit still caps it.
9. `spec/data/auction_events_spec.lua` (new). Load `Main/CraftEvents.lua` and `Main/Events.lua` with a stub `CreateFrame` that records registered events and the `OnEvent` script, then fire the events through that script. Stub `C_AuctionHouse` with rows and clear it afterwards. Both events are registered. A commodity event and an item event each change `Prices.GetAuctionPrice`. A suffixed item key and a non-table key change nothing.

## Files

| PR | Files |
| --- | --- |
| 1 | `Data/Prices.lua`, `Data/Market/Sale.lua` (comment), `Core/Profit.lua`, `Main/Refresh.lua`, `Main/Handlers.lua`, `UI/CraftLogList.lua`, `UI/Debug.lua`, `spec/helper.lua`, `spec/pane_spec.lua`, the specs above |
| 2 | `Integrations/Blizzard/Forever/AuctionHouse.lua` and its `Manifest.xml`, `Integrations/Init.lua`, `Data/Prices.lua`, `Main/Events.lua`, `Main/CraftEvents.lua`, `.luacheckrc`, `README.md`, `docs/addons/auctionator.md`, the specs above |

- Leave `CHANGELOG.md` alone; release-please writes it from commit subjects. PR 1 is `refactor:`, plus a `fix:` commit for the queue and tracker redraw. PR 2 is `feat:`.
- PR 2 updates the README lines that say prices only come from the last scan.
- PR 2 adds to `docs/addons/auctionator.md` that its Selling tab and posts call `SetPrice` without firing `RegisterForDBUpdate`.

## Verify

- `luacheck Core Data Integrations UI Main spec` and `busted` pass after each PR.

Manual checks (in-game), PR 1:

- Prices in Craft today, All recipes and the craft log match what they were before.
- With the queue or tracker open, an Auctionator scan updates its Sale and Profit.

Manual checks (in-game), PR 2:

- With the craft log open, select a logged flask in Blizzard's Sell tab. "Now" changes to the lowest listing within a second, cut to one decimal (15g 49s 76c shows `15.4g`).
- Do the same in Auctionator's Selling tab.
- Search something unrelated in Auctionator's Shopping tab. The flask's "Now" stays put.
- Run a full Auctionator scan. "Now" follows the scan.
- Select a crafted item that does not stack, such as armor. Its price updates too.
- Start a batch, then select a queued item. Its target and Cost stay the same; Sale and Profit move.
- Open several listings quickly with the hub open. There is no stutter and no Lua error (`/console scriptErrors 1`).

## Assumptions

- The two events fire on Forever with these arguments when the player uses Blizzard's Sell tab. Auctionator relies on both events for its own searches; the Sell tab case needs the first PR 2 check.
- Results the game has loaded include the cheapest listing. Auctionator assumes the same.
