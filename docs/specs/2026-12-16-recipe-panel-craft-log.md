<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Recipe side panel and craft log

> Spec session: 2026-12-16
> Replaces ForeverLedger's craft panel, which the owner turned off. Related: #7 (real purchase cost).

## Summary

- A panel docked beside the profession window shows the selected recipe at today's prices: cost, AH cut, profit and break-even per item.
- A craft log window records every craft for 7 days, with cost and break-even at craft time. It opens at the auction house, so the owner knows how far to undercut while relisting.
- Both use Marginator's own math (`Core/Profit.lua`, `Core/Price.lua`). Break-even is the one new number.

## Key Decisions

| Decision | Why |
| --- | --- |
| Break-even per item is `ceil(cost / (yield * afterCut))` | The lowest listing that still covers reagents after the 5% cut. |
| Deposits are left out; a grey note says so | Forever's deposit formula is unknown and likely needs the AH open with the item. Revisit after a `/dump` probe. |
| The panel uses today's prices, never the frozen queue cost | Crafts also happen outside our UI, so the queue's cost doesn't cover them. The log covers craft-time cost. |
| The log records cost at craft time from the latest evaluated results | It's what reagents were worth when crafting. Not what was paid; that's #7. |
| Only spells found in the current results are logged | `UNIT_SPELLCAST_SUCCEEDED` fires for every spell the player casts. |
| Back-to-back crafts of one recipe within 10 minutes merge into one row | Create All 40 should be one row, not 40. |
| A merged row's cost is the sum; any unknown cost makes the row's cost unknown | A missing price is never zero (AGENTS.md). |
| Log rows drop off after 7 days; Clear empties the whole log after a confirm | Owner's call: a growing log with a one-week cap and a manual reset. |
| One log per character, like `MarginatorDB.queues` | Crafts are per character. |
| The log window opens itself on `AUCTION_HOUSE_SHOW`, and closes on `AUCTION_HOUSE_CLOSED` only if it opened itself | It's needed at the AH, when the profession window is closed. |
| The panel anchors beside the strip, at `ProfessionsFrame` `TOPRIGHT` offset by the tab width | Simplest; `UI/SideTab.lua` only exposes its width. |
| Selection follows `ProfessionsFrame.CraftingPage.SchematicForm` | ForeverLedger does this on Forever (`ForeverLedger/CraftPanel.lua:604`, hooks `Init` at :738). |

## Terms Clarified

- **Break-even price**: the lowest per-item listing that doesn't lose money after the AH cut. Excludes deposits.
  _Avoid_: "floor", "min price".
- **Craft log**: the per-character list of crafts from the last 7 days.
  _Avoid_: "snapshot". That means the saved recipe list per profession (`Core/Snapshot.lua`).
- **Frozen cost**: the queue's `costPerCraft`, set at batch start. Not used by this feature.

## Test Cases

In TDD order. Fixtures use `afterCut = 0.95`.

`spec/profit_spec.lua`, new `describe("BreakEven")`:

- BreakEven returns `ceil(cost / (yield * afterCut))`: cost 100, yield 1 gives 106
- BreakEven halves for yield 2: cost 100, yield 2 gives 53
- BreakEven returns nil for a nil cost, and 0 for a cost of 0
- BreakEven returns nil when yield or afterCut is not positive

`spec/profit_spec.lua`, new `describe("PerItem")`. It takes a `Profit.Evaluate` result. Recipe: output 100 from one of item 2, reagent 100 copper:

- PerItem gives costPerItem 100, listed 300, salePrice 300, cutPerItem 15, profitPerItem 185, breakEven 106 for a listing of 300, yield 1
- PerItem divides by yield: yield 2, listing 300 gives costPerItem 50, cutPerItem 15, profitPerItem 235, breakEven 53
- PerItem rounds costPerItem up: reagent 101, yield 2 gives costPerItem 51
- PerItem lines add up to the sale price: listing 301, yield 1 gives cutPerItem 15, profitPerItem 186 (301 - 15 - 100)
- PerItem prices cut and profit at the sale price, not the listing, when capped: listing 300, usual 150 (spike limit default 0.5, so the listing is over 225 and capped), gives listed 300, salePrice 150, cutPerItem 7, profitPerItem 43
- PerItem leaves salePrice, listed, cutPerItem and profitPerItem nil with no listing, and still gives costPerItem and breakEven
- PerItem leaves costPerItem, profitPerItem and breakEven nil when a reagent has no price

`spec/craftlog_spec.lua` (new). A craft is `{ recipeID = 1, itemID = 100, name = "X", icon = 1, yield = 1, cost = 100 }` unless stated. `now` starts at 1000000:

- Record adds the first craft as one entry with count 1, cost 100 and at = now
- Record merges a second craft of the same recipe within 600 seconds: count 2, cost 200, at moves to the newer time
- Record merges at exactly 600 seconds
- Record starts a new entry, first in the list, when the gap is 601 seconds
- Record starts a new entry for a different recipe, even within 600 seconds
- Record keeps a merged cost nil when either craft's cost is nil
- Record only merges with the newest entry, never an older one
- Prune removes entries whose at is more than 7 days (604800 seconds) before now, and keeps one exactly 7 days old
- Record prunes, so an old entry is gone after a new craft
- Clear empties the log in place, so callers holding the table see it empty
- Row gives costPerItem and breakEven from the entry's cost, count and yield: cost 200, count 2, yield 1 gives costPerItem 100, breakEven 106
- Row rounds costPerItem up: cost 101, count 1, yield 2 gives costPerItem 51
- Row sets under = true when the listing is below breakEven, false when at or above
- Row leaves under nil when there is no listing or no breakEven

## Implementation Plan

### Approach

1. `Profit.BreakEven` and `Profit.PerItem` in `Core/Profit.lua`, tests first.
2. New `Core/CraftLog.lua`, tests first. Add it to `Marginator.toc` and `CORE_FILES`.
3. `Main.lua`: saved log, craft events, AH events, slash commands.
4. `UI/RecipePanel.lua`, then `UI/CraftLogWindow.lua`.
5. `README.md`, `CHANGELOG.md`.

### Data shapes

```lua
-- LogEntry: saved in MarginatorDB.craftLogs[ns.CharKey()], newest first.
{ at = number,          -- time() of the latest craft in the entry
  recipeID = number, itemID = number, name = string, icon = number|string|nil,
  yield = number,       -- items per craft
  count = number,       -- crafts in this entry
  cost = number|nil }   -- summed cost per craft at craft time; nil if any was unknown

-- Craft: what Main.lua passes to Record. Never saved.
{ recipeID, itemID, name, icon, yield, cost = number|nil }

-- PerItem: output of Profit.PerItem. Never saved.
{ costPerItem, listed, salePrice, cutPerItem, profitPerItem, breakEven }  -- each whole copper or nil

-- LogRow: output of CraftLog.Row. Never saved.
{ costPerItem = number|nil, breakEven = number|nil, under = boolean|nil }
```

### Contracts: `Core/Profit.lua`

- `Profit.BreakEven(cost, yield, afterCut) -> copper|nil`
  - nil unless all three are numbers and `yield > 0` and `afterCut > 0`.
  - `math.ceil(cost / (yield * afterCut) - EPSILON) + 0`, using the file's existing `EPSILON`.
- `Profit.PerItem(result, afterCut) -> PerItem`
  - `yield = result.recipe.yield`.
  - `costPerItem = math.ceil(result.cost / yield - EPSILON) + 0` when `result.cost` is set. Rounded up, like `cost`.
  - `listed = result.sale.listed` and `salePrice = result.sale.price` when `result.sale` is set.
  - `cutPerItem = math.floor(salePrice * (1 - afterCut) + EPSILON)` when salePrice is set.
  - `profitPerItem = salePrice - cutPerItem - costPerItem` when both are set, so the panel's lines add up. It can differ from `result.profit / yield` by a copper; that's fine.
  - `breakEven = Profit.BreakEven(result.cost, yield, afterCut)`.

### Contracts: `Core/CraftLog.lua` (new, `ns.CraftLog`)

- `CraftLog.MAX_AGE = 604800`, `CraftLog.MERGE_GAP = 600`.
- `CraftLog.Record(log, craft, now)`
  - `local top = log[1]`. Merge when `top`, `top.recipeID == craft.recipeID` and `now - top.at <= MERGE_GAP`:
    `top.count = top.count + 1`, `top.at = now`, `top.cost = (top.cost and craft.cost) and top.cost + craft.cost or nil`.
  - Otherwise `table.insert(log, 1, { at = now, recipeID, itemID, name, icon, yield, count = 1, cost = craft.cost })`.
  - Then `CraftLog.Prune(log, now)`.
- `CraftLog.Prune(log, now)`: removes, in place, every entry with `now - at > MAX_AGE`.
- `CraftLog.Clear(log)`: removes every entry in place (`for i = #log, 1, -1 do log[i] = nil end`).
- `CraftLog.Row(entry, listed, afterCut) -> LogRow`
  - `costPerItem = math.ceil(entry.cost / (entry.count * entry.yield) - EPSILON) + 0` when cost is set. `EPSILON = 1e-9`, a local.
  - `breakEven = Profit.BreakEven(entry.cost and entry.cost / entry.count, entry.yield, afterCut)`.
  - `under = listed < breakEven` when both are numbers, else nil.

### Wiring: `Main.lua`, `.toc`, `spec/helper.lua`

- Saved variables init: `MarginatorDB.craftLogs = MarginatorDB.craftLogs or {}`, next to `queues`.
- `function ns.GetCraftLog()`: returns `MarginatorDB.craftLogs[ns.CharKey()]`, creating `{}` when missing. On `ADDON_LOADED`, call `CraftLog.Prune(ns.GetCraftLog(), time())`.
- `handlers.UNIT_SPELLCAST_SUCCEEDED`: call `logCraft(spellID)` right after the `unit ~= "player"` return and before `ns.Batch.OnCraftSucceeded(spellID)`. `logCraft` is a local defined above the handler:
  - `local result = ns.Panel.ResultFor(spellID)`; return when nil.
  - `CraftLog.Record(ns.GetCraftLog(), { recipeID = spellID, itemID = result.recipe.outputItemID, name = result.recipe.name, icon = result.recipe.icon, yield = result.recipe.yield, cost = result.cost }, time())`.
  - Then `if ns.CraftLogWindow then ns.CraftLogWindow.Refresh() end`.
- Register `AUCTION_HOUSE_SHOW` and `AUCTION_HOUSE_CLOSED` in the existing `pcall` list. Handlers call `ns.CraftLogWindow.OnAuctionHouseShow()` and `OnAuctionHouseClosed()`.
- Slash: `/marginator log` toggles the log window. `/marginator panel` toggles `MarginatorDB.recipePanelShown` and calls `ns.RecipePanel.Refresh()`. Add both to the help text.
- `MarginatorDB.recipePanelShown`: set to true in saved variables init when nil, the same way `learnHiddenOpen` is (`Main.lua:190`).
- `Marginator.toc`: `Core\CraftLog.lua` after `Core\Queue.lua`. Then `UI\RecipePanel.lua` and `UI\CraftLogWindow.lua` after `UI\Panel.lua`.
- `spec/helper.lua`: `"Core/CraftLog.lua"` after `"Core/Queue.lua"` in `CORE_FILES`.

### UI: `UI/Panel.lua`

- `Panel.ResultFor(recipeID)`: returns the entry in `Panel.results` whose `recipe.id == recipeID`, else nil. Any scope: "All recipes" results carry `recipe.id` too, so crafts are logged whichever tab the overlay shows. A linear scan is fine; it runs once per craft.
- At the end of `Panel.SetResults`, call `if ns.RecipePanel then ns.RecipePanel.Refresh() end`.

### UI: `UI/SideTab.lua`

- Expose `SideTab.TAB_SIZE = TAB_SIZE`. No other change.

### UI: `UI/RecipePanel.lua` (new, `ns.RecipePanel`)

- Built lazily the first time `Refresh` runs with `ProfessionsFrame` present (it loads on demand).
- Frame parented to `ProfessionsFrame`, width `Style.Scaled(260)`, `Style.ApplyBackdrop`. Points: `TOPLEFT` to `ProfessionsFrame` `TOPRIGHT` at x `SideTab.TAB_SIZE + 4`, and `BOTTOMLEFT` to `BOTTOMRIGHT` at the same x.
- Selected recipe ID, the way ForeverLedger reads it: `form = ProfessionsFrame.CraftingPage.SchematicForm`; `form:GetRecipeInfo()` in `pcall`, else `form.currentRecipeInfo`; use `info.recipeID`. Guard every step.
- On build, `hooksecurefunc(form, "Init", ...)` when `form.Init` exists, calling `Refresh` on the next frame (`C_Timer.After(0, ...)`).
- On build, also `ProfessionsFrame.CraftingPage:HookScript("OnShow", Refresh)` and `HookScript("OnHide", Refresh)`, so switching to the book page or another tab hides the panel. Guard each with a nil check.
- `Refresh()`:
  - Hidden when `MarginatorDB.recipePanelShown` is false, `ProfessionsFrame.CraftingPage:IsVisible()` is false, or no recipe is selected.
  - `result = Panel.ResultFor(recipeID)`. When nil: header only (name and icon from the SchematicForm `info`), plus `No prices yet for this recipe.` in `GREY`.
  - `per = Profit.PerItem(result, ns.Prices.AfterCut())`.
- Content, top to bottom, unknown values shown as `?`:
  - Icon, name, and `Each craft makes <yield>` when yield > 1.
  - `Cost per item` = `GetMoneyString(costPerItem)`. Then a `Reagents per craft` sub-label in `GREY`, and the reagent lines below it, one per entry in `result.reagents`: `<quantity> x <Style.ItemName(itemID)>` and `GetMoneyString(math.ceil(unitCost))` followed by its source (`vendor`, `auction`, `craft`), or `?`.
  - `Listing now` = `listed`, the raw cheapest listing. The log's `Now` shows the same number.
  - When `salePrice ~= listed`: `Priced at` = salePrice, then one `GREY` note. Use `Spike: priced at the usual price.` when `result.sale.capped`, and `Looks like bait: priced at the usual price.` when `result.sale.bait`. `Style.SaleNotes` writes to `GameTooltip`, so it's not used here.
  - `AH cut per item` = cutPerItem.
  - `Profit per item` = `Style.SignedMoney(profitPerItem)`, `GOOD` when >= 0, `BAD` when negative, `WHITE` with `?` when nil.
  - `Break-even per item` = breakEven, larger font, `GOLD`.
  - `GREY` note: `Lowest price that covers reagents after the AH cut. Relisting deposits aren't included.`
  - Bottom button `Craft log`, which calls `ns.CraftLogWindow.Toggle()`.
  - Close `x` sets `MarginatorDB.recipePanelShown = false` and hides it.
- `Style.StatLine` writes to `GameTooltip`, so it doesn't fit. Add a local `line(index)` in `UI/RecipePanel.lua` that lazily creates a label (`Style.CreateText`, left) and a value (`Style.CreateText`, right) at row `index`, `Style.Scaled(18)` apart. Refresh sets text and colour on the lines it uses and hides the rest. One user only, so it stays local.
- Panel `AH cut per item`, `Profit per item` and `Priced at` read from the sale price; `Listing now` and break-even don't depend on it.

### UI: `UI/CraftLogWindow.lua` (new, `ns.CraftLogWindow`)

- Movable `UIParent` frame, `Style.ApplyBackdrop`, position saved in `MarginatorDB.craftLogPosition` like `UI/Tracker.lua` saves `queuePosition`. Default spot `CENTER` of `UIParent`, offset x 300.
- Size `Style.Scaled(420)` wide by `Style.Scaled(320)` tall; rows `Style.Scaled(22)` tall. Columns left to right: icon (row height), name and count (fills), ago (`Style.Scaled(60)`), break-even (`Style.Scaled(80)`, right), now (`Style.Scaled(80)`, right).
- Title `Craft log (last 7 days)`, a `Clear` text button, and a close `x`.
- A `WowScrollBoxList` of entries from `ns.GetCraftLog()`, newest first. Each row:
  - icon and name, `x<count * yield>`, and how long ago (format below).
  - `Break-even` money from `CraftLog.Row(entry, listed, ns.Prices.AfterCut())`, or `?`.
  - `Now` = today's listing, `ns.Prices.GetAuctionPrice(itemID)`, or `?`. Colour: `BAD` when `under == true`, `GOOD` when `under == false`, `WHITE` when `under == nil` (no listing or no break-even).
  - Ago: `SecondsToTime(time() - entry.at, true)` when the global exists, guarded; else whole minutes as `<n>m`.
- Tooltip on a row: cost per item, break-even, the deposits note, and `Cost is reagent prices when you crafted, not what you paid.` in `GREY`.
- `Clear` shows a `StaticPopup` confirm (`Clear the craft log?`), then `CraftLog.Clear` and `Refresh`.
- Empty log: `No crafts in the last 7 days.`
- `Toggle()`, `Refresh()`, `OnAuctionHouseShow()` (shows it and sets `openedByAH = true` only if hidden), `OnAuctionHouseClosed()` (hides only if `openedByAH`, then clears it). `Toggle()` and the close `x` both clear `openedByAH`, so a window the player touched stays under their control.
- Also refresh after scans: on first build, call `ns.Prices.OnUpdate(function() if frame:IsShown() then CraftLogWindow.Refresh() end end)` once (`Data/Prices.lua:26`; there is no unregister, so register only once).

### Files to touch

- `Core/Profit.lua`, `Core/CraftLog.lua` (new)
- `spec/profit_spec.lua`, `spec/craftlog_spec.lua` (new), `spec/helper.lua`
- `Main.lua`, `Marginator.toc`
- `UI/Panel.lua`, `UI/SideTab.lua`, `UI/RecipePanel.lua` (new), `UI/CraftLogWindow.lua` (new)
- `.luacheckrc`: add any new WoW globals used (`StaticPopupDialogs`, `StaticPopup_Show`, `hooksecurefunc`) to `read_globals` if missing.
- `README.md`: a section for the recipe panel and the craft log, including the break-even formula and the deposits note.
- `CHANGELOG.md`: Unreleased, Added: recipe panel and craft log.

### How to verify

- `luacheck Core Data UI Main.lua spec Farminator` and `busted` pass in WSL.
- Manual in-game checks (`/console scriptErrors 1`, then `/reload`):
  - The panel sits right of the tab strip without covering the tabs, and follows the recipe selected in Blizzard's list.
  - Break-even matches `ceil(cost / (yield * 0.95))` by hand for one recipe with yield 1 and one with yield 2.
  - `x` hides the panel across `/reload`; `/marginator panel` brings it back.
  - Create All with 5 makes one log row showing `x5` (or `x10` for a yield 2 recipe).
  - Casting a non-craft spell adds nothing to the log.
  - The log opens at the AH and closes with it; opened by hand first, it stays open after the AH closes.
  - A row turns red when its item's listing is under break-even.
  - Clear asks first, then empties the log.

### Assumptions

- `Panel.results` is current when a craft lands, because the profession window is open to craft. If it's stale by one rescan, the cost is off by that rescan.
- `SchematicForm`, `GetRecipeInfo` and `currentRecipeInfo` behave on Forever as ForeverLedger uses them; not checked by us in-game.
- `AUCTION_HOUSE_SHOW` and `AUCTION_HOUSE_CLOSED` exist on Forever; Auctionator's Forever source registers both.
- No `Queue.VERSION` bump; the queue is untouched.
