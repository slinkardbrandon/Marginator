<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Marginator overlay inside the profession window

> Spec session: 2026-12-06
> Replaces the docked panel and the separate queue window. Reopens "Window: its own frame, not a tab" from `docs/specs/2026-11-30-build-queue.md:26`, approved by the owner.
> Follow-up: cross-profession ranking and queue, https://github.com/slinkardbrandon/Marginator/issues/14

## Summary

- Marginator stops docking beside the profession window. A tab on the shared side strip lays the Marginator overlay over the crafting page, which adds no width.
- The overlay has three tabs: Craft today, All recipes, Queue. The Queue tab absorbs the build queue window.
- Away from the overlay, a compact tracker shows errands and progress while a batch is running.

## Key Decisions

| Decision | Why |
| --- | --- |
| Overlay a frame on `ProfessionsFrame.CraftingPage`; never `Hide()` or `SetScript` on Blizzard's frames | Touching Blizzard frames from addon code risks taint on Create. Hooks use `HookScript` only. |
| Join the shared strip `ProfessionsFrameTabSideBar` | ForeverLedger shares it with All the Things and Profession Shopping List. One addon panel open at a time. |
| No `ProfessionsFrame.TabSystem` | Forever has none. TSM's tab code asserts retail (`TradeSkillMaster/LibTSMWoW/Source/API/TradeSkill.lua:973`). |
| Recipe selection uses `RecipeList:SelectRecipe` only, never `C_TradeSkillUI.OpenRecipe` | `OpenRecipe` is protected. OneForAll hit `ADDON_ACTION_BLOCKED` with it on Forever (`OneForAll/UI/CraftList.lua:818`). |
| Clicking a recipe row closes the overlay and selects the recipe in Blizzard's list | Blizzard's schematic is where the detail lives. |
| Tracker: summary, countdown, errand lines, one progress line per recipe | Shop and Withdraw must work at the AH and bank. Editing stays in the Queue tab. |
| Tracker shows when a batch is running and the overlay is not visible | That includes with the profession window open on Blizzard's recipes. |
| The profession window remembers the last overlay state and tab | Saves a click on crafting days. |
| Opening another addon's strip tab counts as the player closing ours | The player picked that panel last, so a reopen shouldn't override it. |
| Remove `/marginator dock`, `/marginator offset` and the docking saved keys | Nothing docks anymore. |
| Rejected: docked tabbed panel | Still adds width; the laptop stays cramped. |
| Rejected: replacing or sorting Blizzard's recipe list | The column is ~270px, sorting taints Create, and it breaks category groups. |

## Terms Clarified

- **Overlay**: the Marginator frame laid over the crafting page. _Avoid_: panel, view (the code already uses "view" for one tab's list, `UI/Panel.lua:771`).
- **Tracker**: the compact floating frame for the running batch. _Avoid_: queue window.
- **Strip**: the global `ProfessionsFrameTabSideBar`, shared by several addons. _Avoid_: sidebar. Forever's own profession icons are `ProfessionsFrame.Professions<key>Tab` and are not ours to move.
- **Batch running**: a queue exists and at least one item has `Queue.Remaining(item) > 0`.

## Data

`MarginatorDB` keys after this change:

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `tab` | `"picks"`, `"all"` or `"queue"` | `"picks"` | Active overlay tab. Read through `Overlay.Tab`. |
| `overlayShown` | boolean | `false` | The player last left the overlay open. Used only to restore on reopen. |
| `queueShown` | boolean | `true` | Now means: the player has not turned the tracker off. |
| `queuePosition` | `{ x, y }` | nil | Tracker position. nil means the default spot. |
| `layoutVersion` | number | nil | Migration marker. |

- `DEFAULTS` in `Main.lua` drops `shown` and `offsetX` and adds `overlayShown = false` and `queueShown = true`.
- Migration in `ADDON_LOADED`, after saved variables are initialized: when `layoutVersion ~= 2`, set `shown`, `position` and `offsetX` to nil, set `queueShown = true`, then set `layoutVersion = 2`.

## Core contract: `Core/Overlay.lua`

`ns.Overlay`, pure, no WoW globals. It loads after `Core/Queue.lua` in both `Marginator.toc` and `CORE_FILES` in `spec/helper.lua`.

- `Overlay.TABS`: `{ "picks", "all", "queue" }`, in display order.
- `Overlay.Tab(saved)`: returns `saved` if it is in `Overlay.TABS`, else `"picks"`.
- `Overlay.BatchRunning(queue)`: false for nil or an empty `queue.items`. True when any item has `ns.Queue.Remaining(item) > 0`.
- `Overlay.TrackerShown(state)`, with `state = { batchRunning, overlayVisible, trackerOff }`. True only when `batchRunning` and not `overlayVisible` and not `trackerOff`.
  - `overlayVisible` is the live frame state (`Panel.frame:IsVisible()`), never the saved `overlayShown`. It is `false` while `Panel.frame` is nil, before the profession UI loads.
  - `trackerOff` is `not MarginatorDB.queueShown`.
- `Overlay.OnStartBatch()`: returns `{ tab = "queue", overlayShown = true, queueShown = true }`.

## Module layout

`UI/QueueWindow.lua` is deleted. Its contents split three ways:

| Module | Owns | Moved from `UI/QueueWindow.lua` |
| --- | --- | --- |
| `UI/Batch.lua`, `ns.Batch` | Queue state and actions shared by every host | `nowMs`, `entriesFor`, `queueEntries`, `listingCheck`, `marginText`, `partName`, `readyState`, `stateOf`, `partStateOf`, `kindOf`, `waitingReasons`, `computeParts`, the countdown (`countdown*`, `updateCountdown`, `clearCountdown`, `tickCountdown`), `startCraft`, `craft`, `shop`, `withdraw`, `definePopups`, `CraftNext`, `OnCraftSucceeded`, `OnCraftStopped`, the 5s ticker |
| `UI/QueueView.lua`, `ns.QueueView` | The queue's rows and errand lines, one instance per host | `buildRow`, `initRow`, `initDividerRow`, `updateRow`, `updatePartRow`, `setState`, `changeQuantity`, `textButton`, tooltips, `setErrandLine`, `showNoQueue`, `showQueue`, `createLine`, `createButton`, `createLineText`, `buildContents` (minus title and close) |
| `UI/Tracker.lua`, `ns.Tracker` | The tracker frame and its visibility | `anchor`, the frame setup in `Init` |

`QueueWindow.Show`, `Hide` and `Toggle` (`UI/QueueWindow.lua:788-800`) are deleted with no replacement. Visibility now comes from `Tracker.Refresh` and `Panel.Open`/`Close`.

### `ns.Batch`

- `Batch.Init()`: defines the popups and starts the ticker. Called from `ADDON_LOADED`, where `QueueWindow.Init` is called today.
- `Batch.Register(view)`: adds a `QueueView` instance to the hosts list. Both instances register: the Queue tab's in `Panel.Init`, the tracker's in `Tracker.Init`.
- `Batch.Changed()`: calls `:Rebuild()` on every registered view, then `Tracker.Refresh()`. Called after the queue changes: a craft lands, start, clear, quantity or remove edits.
- `Batch.Refresh()`: calls `:Refresh()` on every registered view, then `Tracker.Refresh()`. Called by the ticker and on `BAG_UPDATE_DELAYED`, `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `TRADE_SKILL_SHOW` and `TRADE_SKILL_CLOSE`.
- `Batch.CraftNext()`, `Batch.OnCraftSucceeded(recipeID)`, `Batch.OnCraftStopped(recipeID)`: same behavior as today. The `Marginator_CraftNext` key binding calls `Batch.CraftNext` and works whether any host is visible or not.
- `Batch.Shop()`, `Batch.Withdraw()`, `Batch.ConfirmClear()`: what the buttons call.
- Countdown text is read through `Batch.CountdownText()`; hosts show it on refresh.

### `ns.QueueView`

- `QueueView.Create(parent, opts)` returns an instance. `opts.compact` is a boolean. Each instance keeps its own `currentByItem`, `partSignature`, ScrollBox and lines.
- `view:Rebuild()` and `view:Refresh()` match today's `QueueWindow.Rebuild` and `Refresh`.
  - `view:Refresh()` returns early when `view.frame` is not visible, as today (`UI/QueueWindow.lua:769`).
  - `view:Rebuild()` while `view.frame` is not visible does nothing. The frame's own `OnShow` always calls `view:Rebuild()`, which also covers bag, bank and ticker changes missed while hidden, and the first show after `/reload`.
  - So every hidden-to-shown change catches up: the tracker appearing, the overlay opening on the Queue tab, and switching to the Queue tab. `view.frame` is our own frame, so `SetScript` is safe here.
- Full (`compact = false`), used by the Queue tab: today's window contents minus the title and close button. That's the summary, countdown, rows with `-`/`+`/time/state/remove, the "Ready to list" divider, the auction, vendor and bank lines, and Craft next and Clear.
- Compact (`compact = true`), used by the tracker:
  - Summary line, countdown line, the rows, the divider, then the auction line with Shop, the vendor line, and the bank line with Withdraw.
  - Rows show name, `made/target` and state text only: no `-`, `+`, time or remove.
  - No Craft next or Clear.
  - A row click calls `opts.onRowClick(item)` when given.
- Empty state, both modes: `EMPTY_TEXT` ("Press Start batch on Craft today."), with the errand lines hidden, as `showNoQueue` does today.

### `ns.Tracker`

- `Tracker.Init()`: builds a `UIParent` frame, strata `MEDIUM`, width `Style.Scaled(260, fontSize)`, with height for 8 rows plus the lines. Longer queues scroll.
  - Title "Build queue" and a close `x`.
  - Draggable, saved to `queuePosition`. The default is `RIGHT` of `UIParent`, x `-40`.
  - Not in `UISpecialFrames`, so Escape does not close it. No `OnShow` or `OnHide` handler writes saved variables.
- `Tracker.Refresh()` only sets visibility; the view's `OnShow` and `Batch.Refresh` handle content. It runs `frame:SetShown(Overlay.TrackerShown(state))` with:
  - `batchRunning = Overlay.BatchRunning(ns.GetQueue())`
  - `overlayVisible = ns.Panel.frame ~= nil and ns.Panel.frame:IsVisible()`
  - `trackerOff = not MarginatorDB.queueShown`
- The close `x` sets `queueShown = false` and calls `Tracker.Refresh()`. It is the only UI that writes `queueShown`, apart from Start batch and `/marginator queue`.
- Row click: see the callers table.

## Overlay: `UI/Panel.lua`

- Parent is `ProfessionsFrame.CraftingPage`, with `SetAllPoints` on it and frame level `CraftingPage:GetFrameLevel() + 100`, so it clears every child of the page. `EnableMouse(true)` stops clicks reaching Blizzard's page underneath.
- Remove `makeMovable`, `UpdateAnchor`, `Dock`, `UpdateVisibility` and the `BASE_WIDTH_*` constants.
- Keep the column widths. The name column already stretches between `LEFT` and the first fixed column (`UI/Panel.lua:235`), so it absorbs the wider page.
- Tabs come from `Overlay.TABS`, labeled Craft today, All recipes and Queue. The Queue tab hosts `QueueView.Create(panel, { compact = false })`, registered with `Batch.Register`.

### Open and close: the only path

Every caller goes through these two. Nothing else shows or hides the overlay frame.

- `Panel.Open(remember)`:
  1. Return `false` if `CraftingPage` is not shown.
  2. `SideTab.Claim()`.
  3. Show the frame and render the current tab.
  4. If `remember`, set `overlayShown = true`.
  5. `Tracker.Refresh()`. Return `true`.
- `Panel.Close(remember)`:
  1. Hide the frame.
  2. `SideTab.Release()`.
  3. If `remember`, set `overlayShown = false`.
  4. `Tracker.Refresh()`.
- `Panel.Toggle(remember)`: `Close` when `Panel.frame:IsVisible()`, otherwise `Open`. It returns `Open`'s result, or `true` after a `Close`. Use `IsVisible`, not `IsShown`: a hidden `CraftingPage` hides the overlay while leaving it `IsShown()`.

Callers:

| Caller | Call |
| --- | --- |
| Strip tab, real click | `Panel.Toggle(true)` |
| Strip tab, called with no mouse argument (another addon closing us) | `Panel.Close(true)` |
| Strip poll: `bar.selTab` is no longer our slot while open | `Panel.Close(true)` |
| `CraftingPage` `HookScript("OnShow")`, when `overlayShown` | `Panel.Open(false)`, synchronously |
| `CraftingPage` `HookScript("OnHide")` | `SideTab.Release()`, then `Tracker.Refresh()`; `overlayShown` is unchanged |
| Recipe row click (Craft today, All recipes, Make) | `Panel.Close(true)`, then `selectRecipe` |
| Queue tab row click | only when `Recipes.IsProfessionOpen(item.professionID)`: `Panel.Close(true)`, then `selectRecipe` with `row.part.recipeID` for a part row, else `item.recipeID` (as `UI/QueueWindow.lua:486` does). Otherwise nothing. |
| Start batch | apply `Overlay.OnStartBatch()`, then `Batch.Changed()` (marks whichever views are hidden as stale) and `Panel.Open(false)` |
| Tracker row click | only when `Recipes.IsProfessionOpen(item.professionID)` and `CraftingPage` is shown: set `tab = "queue"`, then `Panel.Open(true)`. Otherwise nothing. |
| `/marginator` | `Panel.Toggle(true)`; if `Open` returns `false`, print `open a profession's recipes first.` |

- Restore beats ForeverLedger's default open: ForeverLedger opens one frame after the window shows (`ForeverLedger/CraftPanel.lua:1801`), and only when `selTab == 0` (`:1835`). Our synchronous `Open` sets `selTab` first, so ForeverLedger stays closed. With `overlayShown = false` we do nothing, and ForeverLedger opens as it does today.

### Selecting a recipe

- Replace `openRecipe` (`UI/Panel.lua:79`) with a `selectRecipe(recipeID, name)` that follows OneForAll (`OneForAll/UI/CraftList.lua:817-827`):
  - `local list = ProfessionsFrame.CraftingPage.RecipeList`
  - `local info = C_TradeSkillUI.GetRecipeInfo(recipeID)`
  - `pcall(list.SelectRecipe, list, info, true)`
- On a missing `list`, missing `info` or a failed `pcall`, print `pick <name> in the list.` The overlay stays closed.

## Strip tab: `UI/SideTab.lua` (new)

`ns.SideTab`, built in `initUI` after `Panel.Init`. Every touch of another addon's tab or of the strip's position runs in `pcall`.

- **Strip**: reuse `_G.ProfessionsFrameTabSideBar`. If it is missing, create it the way ForeverLedger does: a `Frame` on `ProfessionsFrame`, width 1, `TOPLEFT`/`BOTTOMLEFT` to `ProfessionsFrame`'s `TOPRIGHT`/`BOTTOMRIGHT`, with `Tabs = {}` and `selTab = 0` (`ForeverLedger/CraftPanel.lua`, `sideBar()`; lines drift as ForeverLedger updates).
- **Slot**: the first free index in `bar.Tabs` from 3 up. Store our tab there. Never adopt or reparent Forever's profession tabs.
- **Tab frame**: a plain `Frame` (not a `Button`), size 36, icon `Interface\Icons\INV_Misc_Coin_01` (confirmed on Forever by ForeverLedger), highlight `Interface\Buttons\ButtonHilight-Square` and a checked glow, like ForeverLedger's `buildTab()`.
- **`OnMouseUp(self, mouse)`**: if `mouse` is set and the cursor isn't over the tab, return (pressed here, let go elsewhere). With `mouse == nil`, `Panel.Close(true)`. Otherwise `Panel.Toggle(true)`.
- **Placement**: read the shown `ProfessionsFrame.Professions<key>Tab` frames for keys `"Overview"` and `1`-`7`. Anchor our tab to `TOPLEFT` of the strip, at the lowest game tab's x and one step below it. The step is the gap between two game tabs, or 48 if unknown. Ignore other addons' tabs, so our position never depends on theirs; ForeverLedger then places itself around ours. With no game tab shown (they hide briefly during a profession switch), keep the last position. Re-place on `ProfessionsFrame` `OnShow`, and 0.5s and 2s after it. Skip in combat.
- **`SideTab.Claim()`**:
  - If `bar.selTab` is another slot and not in combat: `pcall` that tab's `OnMouseUp` with no mouse argument, which closes it.
  - Always set `bar.selTab` to our slot and mark our tab checked.
  - Not in combat: re-dock the strip to `ProfessionsFrame` (`TOPLEFT`/`BOTTOMLEFT` to its right edge). Another addon may have docked it to its own panel.
  - In combat: register `PLAYER_REGEN_ENABLED` once. When it fires, redo the close and re-dock only if the overlay is still visible and `bar.selTab` is still our slot.
- **`SideTab.Release()`**: if `bar.selTab` is our slot, set it to 0. Uncheck our tab.
- **Poll**: an `OnUpdate` on the overlay every 0.25s while it's shown. If `bar.selTab` is no longer our slot, `Panel.Close(true)`. This catches addons that open without calling our `OnMouseUp`, as ForeverLedger does (`:1323-1328`).
- **Window hide**: no separate `ProfessionsFrame` hook. Hiding the window hides `CraftingPage`, and its `OnHide` (callers table) releases the slot.

## Main.lua

- `ADDON_LOADED`: migration, then `Batch.Init()` and `Tracker.Init()` in place of `QueueWindow.Init()`.
- `initUI`: `Panel.Init()`, `SideTab.Init()`, `RowTint.Init()`.
- Replace each `ns.QueueWindow.*` call (`:127`, `:131`, `:132`, `:176`, `:184`, `:186`, `:196`, `:232`) with the matching `ns.Batch.*` call. Craft events call `Batch.Changed()` where they called `Rebuild`. `refreshQueueTwice` keeps its delayed second call (`QUEUE_REFRESH_DELAY`).
- `:257` (`ns.QueueWindow.Toggle()`) is replaced by the `/marginator queue` bullet below.
- `/marginator`: see the callers table.
- `/marginator queue`: flip `queueShown`, call `Tracker.Refresh()`, print `tracker on.` or `tracker off.`. When no batch is running, add ` it shows while a batch is running.`.
- Remove `dock`, `offset`, the `Panel.UpdateVisibility` and `UpdateAnchor` calls, and their `USAGE` text.

## Test Cases

`spec/overlay_spec.lua`:

- `Overlay.Tab` returns `"picks"` for nil and `"bogus"`, and returns `"picks"`, `"all"` and `"queue"` unchanged.
- `Overlay.BatchRunning` is false for a nil queue and for an empty queue.
- `Overlay.BatchRunning` is false when every item has `made >= quantity`.
- `Overlay.BatchRunning` is true when one item is done and another has crafts remaining.
- `Overlay.TrackerShown` is true with a running batch, the overlay not visible and the tracker not off.
- `Overlay.TrackerShown` is false when only `overlayVisible` is true.
- `Overlay.TrackerShown` is false when only `batchRunning` is false.
- `Overlay.TrackerShown` is false when only `trackerOff` is true.
- `Overlay.OnStartBatch` returns the Queue tab, with `overlayShown` and `queueShown` both true.
- Existing `queue_spec`, `shopping_spec` and `crafttime_spec` still pass unchanged.

## Manual Checks (owner, in-game)

- The coin tab sits under Forever's profession tabs, with and without ForeverLedger enabled. Clicking it covers the crafting page; clicking again uncovers it.
- With ForeverLedger, opening either tab closes the other. The two never show together, including right after reopening the window.
- Nothing from the crafting page (including Auctionator's "To Craft" text) draws over the overlay.
- A Craft today row click returns to Blizzard's view with that recipe selected. Create then crafts with no `ADDON_ACTION_BLOCKED`.
- Closing and reopening the window restores the overlay and its tab when it was open, and leaves Blizzard's view when it wasn't.
- Start batch lands on the Queue tab. Closing the window shows the tracker.
- At the AH, Shop builds the Auctionator list. At the bank, Withdraw moves reagents.
- The tracker hides when the batch finishes, when the overlay opens, and when its `x` is clicked. It stays hidden after `/reload` until Start batch or `/marginator queue`.
- The Craft next key binding works with the overlay closed and the tracker showing.
- On the laptop, nothing extends past the profession window's right edge apart from the strip tabs.
- Every column fits, including the TSM sale-rate columns.

## Implementation Plan

1. Write `spec/overlay_spec.lua`, then `Core/Overlay.lua`. Wire both into `spec/helper.lua` and `Marginator.toc` after `Core/Queue.lua`.
2. Split `UI/QueueWindow.lua` into `UI/Batch.lua`, `UI/QueueView.lua` and `UI/Tracker.lua`, update `Main.lua` and the `.toc`, and delete `UI/QueueWindow.lua`. Lint and test.
3. Rebuild `UI/Panel.lua` as the overlay with the Queue tab, `Open`/`Close` and `selectRecipe`.
4. Add `UI/SideTab.lua` and wire it into `initUI`.
5. Finish `Main.lua`: migration, slash commands, `DEFAULTS`, `USAGE`.
6. Docs:
   - `README.md` `:3`, `:5`, `:9`, `:27`, `:39-40`, `:76`, `:81` and `:106-112`.
   - `CHANGELOG.md`.
   - The `## Notes` line in `Marginator.toc`.
   - Add the strip tab, `SelectRecipe` and the overlay to AGENTS.md's "Not confirmed in-game" list.
7. Run `luacheck Core Data UI Main.lua spec Farminator` and `busted`.

## Assumptions

- The strip protocol comes from ForeverLedger's source only. All the Things and Profession Shopping List aren't installed here, so their side is unread.
- The crafting page is wide enough for every column. If not, the name column truncates first.
