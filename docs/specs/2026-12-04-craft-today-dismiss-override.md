<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Craft today: dismiss a pick and override its quantity

> Spec session: 2026-12-04
> Builds on `docs/specs/2026-11-30-build-queue.md` and `docs/specs/2026-12-03-listing-margins.md`.

## Summary

- Each "Craft today" row gets an `x` that hides the pick for this session. The next-best pick fills the slot.
- Clicking the Make number opens an inline box. A typed quantity replaces the suggestion, and spend, profit, footer totals and Start batch all use it.
- Both edits live in memory only. A `/reload` or logout clears them.

## Key Decisions

| Decision | Why |
| --- | --- |
| Craft today only, not the queue | The queue already has `x` and `+`/`-`, and its shopping recalcs live. |
| Session only, nothing in `MarginatorDB` | Edits are for the batch at hand. A permanent account-wide blacklist is a separate, later feature. |
| Rescans and Start batch keep the edits | Simplest rule. Restarting a batch in the same session keeps your choices. |
| A dismissed slot is backfilled by the next-best pick | The list stays 8 long. |
| Rank uses the suggested total, never the overridden one | Rows must not jump or push others out while you edit. |
| An override accepts whole numbers 1-999 and ignores `maxQuantity` (20) | The 20 cap limits suggestions, not the player. |
| A cooldown recipe ignores overrides and stays at 1 | Matches the queue. |
| A `?` pick (no TSM data) can be overridden | It then gets a real quantity and totals. |
| Right-clicking the Make number clears the override | It's a cheap reset with no extra column. |

## Data shapes

`Main.lua` owns one session table. It is created at file load, so it is never saved:

```lua
ns.pickEdits = {
  dismissed = {},  -- [recipeID] = true
  overrides = {},  -- [recipeID] = integer 1..999
}
```

`ns.Refresh` adds `dismissed = ns.pickEdits.dismissed` and `overrides = ns.pickEdits.overrides` to its `ctx`. These are the same table references, so a UI edit is seen on the next `Picks.Select` with no rescan.

Pick fields, added or changed in `Core/Picks.lua`:

| Field | Meaning |
| --- | --- |
| `suggested` | The quantity `suggestQuantity` returned (number or nil). |
| `quantity` | The effective quantity: the override if one applies, else `suggested`. |
| `overridden` | True when an override was applied. |
| `spend`, `total` | `cost`/`profit` x (`quantity` or 1), using the effective quantity. |
| `rankTotal` | `profit` x (`suggested` or 1). Used only for sorting. |

## Function contracts (`Core/Picks.lua`)

- `Picks.MAX_OVERRIDE = 999`.
- `Picks.ClampOverride(value) -> integer|nil`
  - It runs `tonumber(value)`. A non-number returns nil, and so does a non-finite value (NaN, `math.huge`, or `-math.huge`). Check NaN with `n ~= n`.
  - It floors the value. Below 1 returns nil, and above 999 returns 999.
- `Picks.Evaluate(result, ctx)`
  - The existing filters run unchanged and on the suggested quantity, including "suggested < 1 returns nil".
  - After that, it reads `ctx.overrides and ctx.overrides[recipe.id]`. If the value is set and `recipe.hasCooldown` is false, that becomes `quantity` and `overridden = true`.
  - With `ctx.overrides` nil, the output matches today's except for the new fields.
- `Picks.Select(results, ctx)`
  - It skips any result where `ctx.dismissed and ctx.dismissed[result.recipe.id]` is set, before the `maxPicks` cut.
  - It sorts by `rankTotal` descending, then by name.
- `Queue.FromPicks` stays unchanged. It already reads `pick.quantity`, so overrides carry into the batch.
- `Shopping.Totals` stays unchanged. It sums `spend` and `total`, which already include the override.

## UI (`UI/Panel.lua`)

- `Panel.Reselect()` returns early when `Panel.results` or `Panel.ctx` is nil. Otherwise it sets `Panel.picks = ns.Picks.Select(Panel.results, Panel.ctx)` and then calls `Panel.Render()`. It never calls `ns.Refresh` (no re-read of recipes or prices).
- Row layout, right to left: `x`, Total, Spend, Make, Name.
  - Add `BASE_REMOVE_WIDTH = 18` (same as `UI/QueueWindow.lua`) and `Panel.removeWidth = Style.Scaled(BASE_REMOVE_WIDTH, Panel.fontSize)` beside the other widths. The panel width doesn't change; the Name column shrinks by that much. The header gets an empty cell over the `x` column.
  - The `x` is a child Button that copies the `textButton` look from `UI/QueueWindow.lua:413`: gold text that turns white on hover. Clicking it sets `dismissed[id] = true` and calls `Reselect`. The child button gets the click, so the row's open-recipe handler doesn't fire. The handler reads `row.pick.result.recipe.id` at click time, because rows are recycled.
- Make cell: it becomes a child Button holding the existing font string. Register `LeftButtonUp` and `RightButtonUp`.
  - Left click shows a per-row EditBox over the cell. The box is created lazily, uses `SetNumeric(true)` and `SetMaxLetters(3)`, is prefilled with `pick.quantity`, has its text highlighted, and takes focus. On a `?` row (`pick.quantity == nil`) it opens blank.
  - Enter runs `Picks.ClampOverride(text)` and keys the override by `row.pick.result.recipe.id`, read at Enter time. A number is stored in `overrides[id]`, and nil leaves the override alone. Then hide the box and call `Reselect`.
  - Escape or `OnEditFocusLost` hides the box with no change.
  - Right click clears `overrides[id]` and calls `Reselect`.
  - On a cooldown row, a left click on Make opens the recipe like the rest of the row, and right click does nothing. Their tooltip already says "Cooldown recipe: one craft."
- Hover forwarding: a child Button hides the row's own `OnEnter`. So the `x` and Make buttons set `OnEnter` to `row:LockHighlight()` plus `showPickTooltip(row)`, and `OnLeave` to `row:UnlockHighlight()` plus `GameTooltip:Hide()`. On hover, `x` also turns its text white, as `textButton` does.
- An overridden quantity shows in `COLORS.WHITE` instead of `COLORS.GOLD`.
- Tooltip additions:
  - Overridden: `Suggested` stat line (the suggestion, or `?`), plus the grey note "Your quantity. Right-click Make to reset."
  - Always: grey hint lines "Click Make: change the quantity." and "x: hide for this session."
- Re-rendering while an EditBox is open hides it without saving. `initPickRow` hides the row's box (if it exists) every time it runs.

## Test Cases (written first, in this order)

Step 0, plumbing (no behavior yet):
- `spec/helper.lua`: `helper.ctx(overrides)` already names its options table `overrides`. Add `dismissed = overrides.dismissed` and `overrides = overrides.overrides` to the returned ctx.
- `spec/picks_spec.lua`: `setup(options)` forwards `options.dismissed` and `options.overrides`. In the `Select` describe, change `build(maxPicks)` to `build(options)`, taking `{ maxPicks, dismissed, overrides }`, and update its existing callers.

`Core/Picks.lua` behaviors, in `spec/picks_spec.lua`:
1. "ClampOverride rejects 0, negatives, blank, non-numbers, NaN and inf".
2. "ClampOverride floors 12.7 to 12 and caps 1000 at 999".
3. "skips a dismissed recipe and backfills from the next-best pick". Use `build({ maxPicks = 2, dismissed = { [<top-ranked id>] = true } })` and assert that the list is the 2nd and 3rd from the undismissed order.
4. "applies an override above maxQuantity". Use `maxQuantity = 20`, a suggestion of 20 and an override of 40. Assert `quantity == 40`, `suggested == 20`, `overridden == true`, `spend == cost * 40`, `total == profit * 40`, and `rankTotal == profit * 20`.
5. "ranks by the suggested total, not the overridden total". This must come after test 4. Use `build()` picks, A ranked above B. Override B so B's `total` is greater than A's. Assert `B.total > A.total` and that A is still first.
6. "ignores an override on a cooldown recipe". This must come after test 4. Assert `quantity == 1` and `overridden` is falsy.
7. "gives a pick with no market data the overridden quantity and totals". Assert `suggested == nil`, `quantity == 40` and `total == profit * 40`.
8. (Guard, green on first run.) "rankTotal equals total and overridden is falsy when ctx has no overrides table".

`spec/queue_spec.lua`:
9. (Integration guard, green once test 4 passes.) "a batch from overridden picks targets the override". Take `ns.Profit` and `ns.Picks` from the same `helper.load()` as `Queue`. Give the fixture an output auction price and `market = { [id] = { soldPerDay = 80 } }`, so the suggestion is 20 at `maxQuantity = 20`. Select with `overrides = { [id] = 40 }`, then assert `pick.suggested == 20`. Pass the picks to `Queue.FromPicks` and assert the item's `quantity == 40`.

## Files to touch

- `Core/Picks.lua`: the contracts above.
- `spec/picks_spec.lua`, `spec/queue_spec.lua`, `spec/helper.lua`: the tests above.
- `Main.lua`: `ns.pickEdits`, and the two `ctx` fields in `ns.Refresh`.
- `UI/Panel.lua`: `Reselect`, the `x` column, the Make button and EditBox, and the tooltip lines.
- `README.md`: Craft today bullets for `x`, click-to-edit, right-click reset, and "clears on /reload".
- `CHANGELOG.md`: one line under Unreleased.

## How to verify

- Run `luacheck Core Data UI Main.lua spec` and `busted` from WSL. Both must be clean.
- In-game manual checks (untested until the owner runs them):
  - Clicking `x` hides the row, the 9th-best appears, the recipe doesn't open, and the footer totals drop.
  - Click Make, type 40 and press Enter: the row shows `x40` in white, spend and profit double, and the row stays in place.
  - Escape cancels. Typing 0 leaves the old value.
  - Right-clicking Make returns to the suggestion.
  - A cooldown row can't be edited.
  - Start batch builds the queue with target 40, and queue shopping covers 40.
  - A rescan keeps the edits, and `/reload` clears them.

## Assumptions

- If an overridden recipe stops qualifying after a rescan (loss, thin margin, suggested 0), it drops off. The override stays in memory and applies again if the recipe qualifies later.
- `recipe.id` is the recipe ID used as the key, same as `Queue.FromPicks`.
- Nothing in the UI brings a dismissed pick back. Only `/reload` or logout does that.
