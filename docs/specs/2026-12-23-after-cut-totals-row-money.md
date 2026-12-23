<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# After-cut cancelling totals and queue row money

> Spec session: 2026-12-23
> Base: `main` at `5c3c644` (after PR #36)

## Summary

- Auctionator's Cancelling tab shows "on sale" and "pending" gross, so the mail always pays less. Marginator rewrites that line to after-cut numbers only, marked with its coin icon.
- Queue rows gain Cost, Sale and Profit for the row's whole target quantity, in the full Queue tab and the tracker.
- The summary's batch "Profit <live> (was <planned>)" line already exists and stays as is (`UI/QueueView/Summary.lua:38-46`).

## Key Decisions

- Cancelling tab shows after-cut only, no gross: the owner wants the number that lands in the mail.
- After-cut math is pure and lives in Core: `Profit.AfterCutTotals(onSale, pending, afterCut)` returns `floor(onSale * afterCut), floor(pending * afterCut)` through `Profit.Revenue(x, 1, afterCut)` (`Core/Profit.lua:98`).
- Hook the frame instance with `hooksecurefunc(AuctionatorCancellingFrame, "ReceiveEvent", fn)`: the post-hook runs after Auctionator sets `self.Total`, so we overwrite it.
- If the frame does not exist yet, the installer returns without marking anything, so the next `AUCTION_HOUSE_SHOW` retries.
- Once hooked, a frame is never hooked again: the adapter remembers the hooked frame in a file-local.
- The icon and its tooltip holder are created once, at install, never inside the event hook.
- Coin icon `Interface\Icons\INV_Misc_Coin_01`, just left of the Total text: it is already Marginator's side tab icon (`UI/SideTab.lua:19`), confirmed on Forever.
- Tooltip reads "After the auction house cut (Marginator)", with no hardcoded percent: the factor comes from `AfterAHCut`.
- Row Cost is frozen at batch start, row Sale is today's price after the cut: rows then sum to the summary's live Profit.
- A missing sale price shows `?` for Sale and Profit, never `0`: repo rule, missing price is unknown.
- Part rows (sub-crafts) and divider rows leave the three money cells blank: sub-crafts are not sold, and dividers carry no item.
- Money cells use `Style.ShortMoney` (`UI/Style.lua:172`) for all three, which already gives the sign and `?`.
- Columns and their header row show in both the full Queue tab and the tracker.
- Tracker `BASE_WIDTH` goes from `260` to `410` (`UI/Tracker.lua:12`), still capped at `BASE_MAX_WIDTH = 700`. A smaller saved `MarginatorDB.queueSize` is already clamped up by `Style.ApplySavedSize` (`UI/Style.lua:85-92`), so it needs no reset.
- Pending still counts buyout for auctions sold on a bid: Auctionator's provider only fires totals, and refetching owner auctions is out of scope.

## Upstream facts (checked against installed Auctionator source)

Forever (`## Interface: 16001`) loads `Source_LegacyAH`.

- Totals are gross: `Source_LegacyAH/Tabs/DataProviders/Cancelling.lua:252` (`stackPrice * numStacks` per unsold auction) and `:296` (same, for sold auctions, as pending).
- They are fired as `Auctionator.EventBus:Fire(self, Auctionator.Cancelling.Events.TotalUpdated, totalOnSale, totalPending)` (`:301-302`).
- `Source/Utilities/EventBusMixin.lua:76-77` calls `listener:ReceiveEvent(eventName, ...)`, with no source. So the hook receives `(frame, eventName, totalOnSale, totalPending)`.
- `Source_LegacyAH/Tabs/Cancelling/Mixins/Main.lua:79-92` handles it with `self.Total:SetText(text)`, using `GetMoneyString(x, true)`.
- The frame is the global `AuctionatorCancellingFrame`: `Source_LegacyAH/Tabs/Main.lua:34-41` sets `tabFrameName = "AuctionatorCancellingFrame"`, and `Source_LegacyAH/Tabs/Mixins/TabButton.lua:12-17` creates it, parented under `AuctionFrame`.
- `AuctionFrame` comes from Blizzard's load-on-demand `Blizzard_AuctionUI`, so the frame may not exist before the first `AUCTION_HOUSE_SHOW`.
- Compare the event against `Auctionator.Cancelling.Events.TotalUpdated`, never a string literal.

## Terms Clarified

- **after-cut**: copper the seller receives after the auction house cut, `floor(gross * AfterAHCut)`. _Avoid_: net, take-home.
- **row money**: a Queue row's Cost, Sale and Profit, each for `quantity` crafts. _Avoid_: per-item profit (it is per row).

## Contracts

### `Profit.AfterCutTotals(onSale, pending, afterCut)` (Core)

- Returns `onSaleAfter, pendingAfter`, each `Profit.Revenue(x, 1, afterCut)`.
- Returns `nil, nil` when `afterCut` is nil or either total is not a number.

### `Queue.ItemMoney(item, sale, afterCut)` (Core)

- `item` is a frozen queue item (`Core/Queue.lua:10-14`): uses `costPerCraft`, `yield`, `quantity`.
- `sale` is a `Price.Sell` result or nil, the same values `LiveProfit`'s `saleFor` returns.
- Returns `{ cost = costPerCraft * quantity, sale = Profit.Revenue(sale.price, yield, afterCut) * quantity, profit = sale - cost }`.
- With a nil `sale`, `sale` and `profit` are nil and `cost` is still set.
- `Queue.LiveProfit` keeps its signature and result, and is rewritten to sum `ItemMoney(...).profit`, returning nil on the first nil.

### `Adapter.HookCancellingTotals()` (Integrations, `ns.Integrations.Auctionator`)

- No arguments, returns nothing. Contract kind `none`. Never throws.
- Steps:
  1. If `hooksecurefunc` is not a function, or `_G.AuctionatorCancellingFrame` is not a table with a `Total` that has `SetText`, return. Nothing is remembered, so a later call retries.
  2. If that frame is the remembered hooked frame, return.
  3. Create the icon once: a 14px holder frame (`CreateFrame("Frame", nil, frame)`) anchored `RIGHT` to `frame.Total`'s `LEFT` with a 4px gap, a texture filling it, `EnableMouse(true)`, and `OnEnter`/`OnLeave` showing `GameTooltip` with the tooltip text. The holder starts hidden.
  4. `hooksecurefunc(frame, "ReceiveEvent", onEvent)`, then remember the frame.
- `onEvent(self, eventName, onSale, pending)` runs inside `pcall`:
  - Ignore any event that is not `Auctionator.Cancelling.Events.TotalUpdated`. Auctionator's text stays.
  - `onSaleAfter, pendingAfter = ns.Profit.AfterCutTotals(onSale, pending, Adapter.AfterCut())`. If nil, hide the icon and leave Auctionator's text.
  - Otherwise set the text to `"Total on sale after cut: " .. GetMoneyString(onSaleAfter, true)`, plus `" (" .. GetMoneyString(pendingAfter, true) .. " pending)"` only when `pendingAfter > 0`, and show the icon.
- A missing `AfterAHCut` is checked at event time, not install time: the hook installs either way and leaves the text when it is missing.

## Test Cases

Write these first (busted, `spec/`). Each can fail on its own.

1. `Profit.AfterCutTotals(100000, 25003, 0.95)` returns `95000, 23752`.
2. `Profit.AfterCutTotals` returns `nil, nil` for a nil `afterCut` and for a non-number total.
3. `Queue.ItemMoney` with `costPerCraft = 1000, yield = 3, quantity = 4` and `sale.price = 500`, `afterCut = 0.95` returns `cost = 4000`, `sale = floor(500 * 3 * 0.95) * 4 = 5700`, `profit = 1700`.
4. `Queue.ItemMoney` with a nil sale returns `cost = 4000`, `sale = nil`, `profit = nil`.
5. For a two-item fixture with different yields, the sum of `ItemMoney(...).profit` equals `LiveProfit` and equals the hand-computed number. Existing `LiveProfit` tests at `spec/queue_spec.lua:697` keep passing.
6. Cancelling hook rewrite: with a frame stub whose `ReceiveEvent` sets `Total` to Auctionator's gross text, firing `TotalUpdated` with `100000, 25003` leaves `Total:GetText()` as `"Total on sale after cut: <95000> (<23752> pending)"`. This is the core behavior test.
7. With pending `0`, the text has no pending part.
8. A non-`TotalUpdated` event leaves Auctionator's text unchanged.
9. With `Auctionator.Constants.AfterAHCut` missing, firing `TotalUpdated` leaves Auctionator's gross text and does not throw.
10. With no `AuctionatorCancellingFrame`, the installer does not throw. A second call after the frame appears installs the hook (test 6's assertion then holds).
11. Calling the installer twice on the same frame hooks once: firing `TotalUpdated` calls the post-hook once (count calls), and the icon holder is created once (count `CreateFrame`).
12. Contract: `HookCancellingTotals` meets kind `none` in every scenario of `spec/integrations/auctionator_spec.lua` (missing, empty, broken). This only guards the shape; tests 6-11 carry the behavior.

Test stubs for 6-11, set in the test and restored after:

- `_G.GetMoneyString = function(c) return "<" .. c .. ">" end`. It ignores the second argument on purpose; say so in a comment in the test.
- `_G.hooksecurefunc = function(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end`, plus a call counter.
- `_G.CreateFrame` returning a stub with `SetSize`, `SetPoint`, `Show`, `Hide`, `EnableMouse`, `SetScript`, `CreateTexture` (whose texture has `SetAllPoints`, `SetTexture`), plus a call counter.
- `_G.Auctionator` with `Cancelling.Events.TotalUpdated = "TotalUpdated"` and `Constants.AfterAHCut = 0.95`.
- `_G.AuctionatorCancellingFrame` with `Total` (`SetText`/`GetText`) and a `ReceiveEvent` that writes a gross string.

## Implementation Plan

### Approach (TDD order)

1. Core: `Profit.AfterCutTotals` (tests 1-2), then `Queue.ItemMoney` and the `LiveProfit` rewrite (tests 3-5).
2. Integrations: `HookCancellingTotals` with its contract and fallback (tests 6-12).
3. Main: call the installer from the existing `AUCTION_HOUSE_SHOW` handler.
4. UI: three money cells and a header row in QueueView, then widen the tracker.
5. Docs and lint config: `README.md`, `CHANGELOG.md`, `.luacheckrc`.

### Files to touch

- `Core/Profit.lua`: add `Profit.AfterCutTotals`.
- `spec/profit_spec.lua`: tests 1-2.
- `Core/Queue.lua`: add `Queue.ItemMoney`; rewrite `LiveProfit` to sum it.
- `spec/queue_spec.lua`: tests 3-5.
- `Integrations/Auctionator/Forever/Cancelling.lua` (new): `Adapter.HookCancellingTotals`, per the contract above.
- `Integrations/Auctionator/Forever/Manifest.xml`: list the new file.
- `Integrations/Init.lua`: add `HookCancellingTotals = returnNothing` to `FALLBACKS.Auctionator` (`:24-36`).
- `spec/integrations/contracts.lua`: add `HookCancellingTotals = { returns = "none" }` to `contracts.Auctionator` (`:16-28`).
- `spec/integrations/auctionator_spec.lua`: tests 6-12.
- `Main/CraftEvents.lua`: in `handlers.AUCTION_HOUSE_SHOW` (`:52`), also call `ns.Integrations.Auctionator.HookCancellingTotals()`. The event is already registered (`Main/Events.lua:11`).
- `UI/QueueView/RowBuild.lua`: add `row.Cost`, `row.Sale`, `row.Profit` font strings, right-aligned, base width `50` each scaled with `Style.Scaled`. Place them left of the State cell in the right-to-left layout (`:47-90`), in order Cost, Sale, Profit reading left to right. Build them in both full and compact rows.
- `UI/QueueView/Rows.lua`: item rows fill them from `ns.Queue.ItemMoney(item, ns.Market.Sale(item.outputItemID), ns.Prices.AfterCut())` with `Style.ShortMoney`. `UpdatePartRow` and `initDividerRow` set all three to `""`.
- `UI/QueueView/Create.lua`: a header row with "Cost", "Sale", "Profit" labels aligned over the three cells, shown in both modes. Compute the header's right offset with the same math `RowBuild.lua` uses for the cells, including the `Remove` cell that only the full row has (`:52-58`). Share one helper for that offset rather than duplicating it. Add `fontSize + 6` to `QueueView.ChromeHeight` (`:13-19`) outside the `compact` branch, so both modes get it.
- `UI/Tracker.lua`: `BASE_WIDTH = 410`.
- `README.md`, `CHANGELOG.md`: both features, as the player sees them.
- `.luacheckrc`: add `AuctionatorCancellingFrame`, and `hooksecurefunc` and `GameTooltip` if missing, to `read_globals`. Fence `AuctionatorCancellingFrame` to `Integrations/Auctionator/` the same way `Auctionator` is.
- `spec/lint_fence_spec.lua`: add `AuctionatorCancellingFrame = "Integrations/Auctionator/"` to `FENCES` (`:5-25`).

### How to verify

- `luacheck Core Data Integrations UI Main spec` and `busted` pass in WSL.
- In game (untested here; owner checks):
  - Cancelling tab: the total matches what arrives in the mail, the coin icon shows left of it, and its tooltip reads correctly.
  - Other Auctionator tabs look unchanged, with no Lua errors (`/console scriptErrors 1`).
  - Queue tab and tracker rows show Cost, Sale and Profit under their header without clipping the recipe name.
  - Row profits add up to the summary's live Profit.
  - A row whose item has no scan price shows `?`; part rows show nothing in those cells.

### Assumptions

- `ShortMoney` (`36.5g`) is precise enough for rows. The summary keeps full `GetMoneyString`.
