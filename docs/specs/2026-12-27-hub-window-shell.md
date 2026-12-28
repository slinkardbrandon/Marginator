# Hub window: shell, style and column model

> Spec session: 2026-12-27
> Issue: #38, spec 1 of 3. Branch: `feat/hub-window`.

## Summary

- One resizable Marginator window (the **hub**) replaces the overlay. Blizzard's `ProfessionsFrame` stays open, parked off screen.
- This spec builds the window, the icon rail, the tab header, the takeover and the column model.
- All recipes uses the new column model. Craft today, Learn and Queue move in with their current rows.
- It replaces `2026-12-06-view-inside-profession-window.md`.

## Out of scope

| Left out | Where it goes |
| --- | --- |
| Recipe detail and tracker in the right pane, Queue's Shopping tab, craft log inside the hub, Craft today and Learn on the column model | Spec 2 |
| Column picker | Its own story, after #39 |
| Settings and Trends rail entries | #39, #43. Not shown until they exist. |
| Restyling the tracker, recipe panel and craft log windows | Spec 2 |
| Restyling the scroll bar | Spec 2. `MinimalScrollBar` stays. |

## Checked in-game on Dec 27

All from `/run`, so taint from addon code is untested.

- `C_TradeSkillUI.CraftRecipe(id, 3)` crafted 3.
- One off-screen `SetPoint` did not stick. Hooking `SetPoint` and moving the frame again did.
- `RecipeList:SelectRecipe` worked with the frame off screen.
- `CraftRecipe` with the frame off screen reached "missing reagent" with no blocked error. No craft has been seen to finish that way yet.

## Key decisions

| Decision | Why |
| --- | --- |
| The hub is the default. A switch goes both ways and lasts until `/reload`. | Owner, Dec 27. Nothing is saved for it. |
| ESC and the corner close button close the hub and the profession. No key bindings. | An unseen open profession is confusing. |
| With no profession open, the hub lands on Queue if a batch is running, else All professions, Craft today. This covers `/marginator` and the profession book. | Owner, Dec 27. The book has no rule of its own, so it does not always force All professions. |
| Opening a profession lands on that profession, on the tab last used. | Owner, Dec 27. |
| Exception: closed on Queue or All professions, the hub reopens there, unless a different profession opens. This session only. | Owner, Dec 28, after testing. Pressing K mid-batch kept leaving the Queue. |
| Once the player closes the hub, only opening it, a profession or the book brings it back. | Late game events and the end of combat must not reopen it. |
| If the profession closes while the AH or bank is open, the hub stays and lands by the rule above. Otherwise the hub closes. | Opening the AH can close the profession. |
| Until spec 2, a recipe click switches to Blizzard's frame with that recipe selected. | The hub has no recipe pane yet. |
| A queue row whose profession is not open leaves the hub up and prints "Open Tailoring first." | Switching would leave no window on screen. |
| Another player's, a guild's or an NPC's window stays in Blizzard's frame. | The hub only covers your own professions. |
| The floating tracker hides only while the hub shows the queue. | Otherwise the same list shows twice. |
| Secure profession buttons are children of `UIParent`, placed by screen position. | OneForAll hit "Cannot anchor protected frames to regions" on this client (`OneForAll/UI/CraftList.lua:946-954`). It also keeps the hub unprotected, so it can close in combat. |
| Our own drawing code and `WHITE8x8` lines. No OneForAll code or art. | OneForAll is GPL-3.0-or-later. Marginator is MIT. |
| Hub state lives under one new key, `MarginatorDB.hub`. | `main` reads the same saved variables and ignores unknown keys. |

## Terms

- **Hub**: the Marginator window. _Avoid_: overlay, panel.
- **Rail**: the icon column on the hub's left. _Avoid_: sidebar, strip.
- **Entry**: what the rail has selected: `all`, `profession` or `queue`.
- **Parked**: `ProfessionsFrame` is open but held off screen. _Avoid_: hidden.

## Data shapes

```lua
-- Session only, in ns.Hub.state
{
  entry = { kind = "all"|"profession"|"queue", professionID = number|nil },
  tab = "picks",           -- the tab on screen for the all and profession entries
  preferBlizzard = false,  -- set by the switch
  atAuctionHouse = false,  -- set by AUCTION_HOUSE_SHOW / AUCTION_HOUSE_CLOSED
  lastProfessionID = nil,  -- the open profession the hub last landed on
  dismissed = false,       -- the player closed the hub
}

-- Saved
MarginatorDB.hub = {
  width, height, x, y,     -- nil until moved or resized; x, y as in Tracker's queuePosition
  railExpanded = false,
  tab = "picks",           -- the tab the player last clicked: "picks"|"all"|"learn"
  tsmHintShown = false,
}

-- A column definition: today's fields, with `width` replaced by:
{ minWidth = 80, maxWidth = 110, priority = 2 }  -- at a 10px font, scaled with Style.Scaled
```

- `MarginatorDB.tab`, `overlayShown` and `layoutVersion` stay as they are. The hub never writes them, so `main` keeps its own state.
- The build queue's shape does not change.

## Core contracts (pure, tested)

### `Core/Columns.lua`

`Columns.Fit(columns, width, name)` returns `visible, nameWidth`.

- `columns` is in display order. `name` is `{ minWidth, maxWidth }`. All widths are already scaled whole pixels.
- `visible` is a list of `{ index, key, width }` in display order. `index` points into `columns`.

1. Priority `0` columns never drop. Others drop one at a time, highest number first, until every column's `minWidth` plus `name.minWidth` fits.
2. A dropped column never lets a less important one stay, even if the smaller one would fit.
3. Leftover width goes to the name first, up to `name.maxWidth`.
4. What is left is split evenly between the visible columns, rounded down, each capped at `maxWidth`. This is one pass.
5. Anything still left goes to the name. The widths always add up to `width`.
6. If even the priority `0` columns do not fit, they keep `minWidth` and the name gets what remains, never below 0. This is the one case where the widths may add up to more than `width`.

All recipes columns, at a 10px font:

| Column | Priority | minWidth | maxWidth |
| --- | --- | --- | --- |
| Recipe (name) | never drops | 120 | 260 |
| Profit | 0 | 80 | 110 |
| Profession (All entry only) | 1 | 90 | 120 |
| Cost | 2 | 80 | 110 |
| Margin | 3 | 45 | 70 |
| Sells | 4 | 40 | 60 |

Display order stays Profession, Cost, Profit, Margin, Sells. If the sort column is dropped, the sort stays.

### `Core/Hub.lua` (replaces `Core/Overlay.lua`)

| Function | Returns |
| --- | --- |
| `Hub.Tab(saved)` | `saved` if it is `picks`, `all` or `learn`, else `picks` |
| `Hub.Tabs(kind)` | `{ "picks", "all", "learn" }` for `all` and `profession`; `{ "queue" }` for `queue` |
| `Hub.BatchRunning(queue)` | moved from `Overlay` unchanged |
| `Hub.Land(professionID, batchRunning, closed)` | Back to `closed.kind` if that is Queue or All and `professionID` is nil or `closed.professionID`. Otherwise `entry, tab`. The profession entry and nil if `professionID` is set, else `queue` and nil if a batch is running, else `all` and `"picks"`. A nil tab means the tab last clicked. |
| `Hub.Scope(hubShown, entry, professionID)` | see below |
| `Hub.OnSync(facts)` | `"none"`, `"blizzard"`, `"wait"`, `"land"` or `"stay"`, see below |
| `Hub.OnProfessionClosed(facts)` | `"none"`, `"land"` or `"close"`, see below |
| `Hub.TrackerShown({ batchRunning, queueVisible, trackerOff })` | true only if a batch is running and neither other flag is set |
| `Hub.Split(width, railWidth, paneWidth, paneWanted, contentMin)` | `contentWidth, paneShown`. The pane shows only if the content keeps `contentMin`. Takes off the same 10 of padding as `MinWidth`. |
| `Hub.MinWidth(railWidth, contentMin)` | `railWidth + contentMin + 10`, the 10 being both edges' padding |
| `Hub.Snap(value, scale)` | `value` moved to the nearest whole screen pixel: `floor(value * scale + 0.5) / scale` |

`Hub.Scope`:

- Hub shown on `all`: `"all"`.
- Every other case: `"profession"` if `professionID` is set, else `"all"`.

It is never nil, so results exist on the Queue entry and while Blizzard's frame is up. Craft logging and the row tint need them there.

`Hub.OnSync({ professionID, frameShown, bookShown, entryKind, foreign, preferBlizzard, inCombat, hubShown, dismissed, lastProfessionID })`, first match wins:

1. `"none"` if `dismissed`, or if there is no `professionID` and `frameShown` is false.
2. `"blizzard"` if `foreign` or `preferBlizzard`.
3. `"wait"` if `inCombat`.
4. `"land"` if any of these holds:
   - The hub is not shown.
   - `professionID` is set and differs from `lastProfessionID`.
   - `professionID` is nil, `bookShown` is true and `entryKind` is `"profession"`: the book replaced that profession.
5. `"stay"`.

`Hub.OnProfessionClosed({ hubShown, professionID, frameShown, atService })`, first match wins:

1. `"none"` if the hub is not shown, a profession is open, or Blizzard's frame is shown.
2. `"land"` if `atService`.
3. `"close"`.

"Shown" always means `IsShown()`, for the hub and for `ProfessionsFrame`. `IsVisible()` goes false on Alt-Z.

## Integrations

Each new function gets a fallback in `Integrations/Init.lua` and a contract in `spec/integrations/contracts.lua`.

| Adapter | Contract |
| --- | --- |
| `Blizzard.ParkFrame()` | Holds `ProfessionsFrame` off screen. Returns true if it is parked now, false with no frame or in combat. |
| `Blizzard.UnparkFrame()` | Puts it back where Blizzard last placed it. Returns true if it is unparked now, false with no frame or in combat. |
| `Blizzard.CloseProfession()` | Calls `C_TradeSkillUI.CloseTradeSkill()`. If the frame is still shown and we are out of combat, calls `HideUIPanel(ProfessionsFrame)`. Returns true if the frame ends up hidden, else false, including with no frame. |
| `Blizzard.UsesKeyDown()` | `GetCVarBool("ActionButtonUseKeyDown")` as a boolean, false on failure. |
| `TSM.OnCraftingUI(callback)` | Registers through `TSM_API.RegisterUICallback("CRAFTING", "Marginator", callback)`. Returns true if registered, else false. |

`ParkFrame`:

- Off screen is `SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100000, 100000)` after `ClearAllPoints()`.
- The first call installs one `hooksecurefunc(ProfessionsFrame, "SetPoint", ...)`. A flag ignores our own calls.
- While parked, the hook saves the point Blizzard just set, then moves the frame off screen again.
- In combat the hook saves the point and does nothing else. `UI/Hub/Takeover.lua` parks again after combat.
- Before parking the first time, it saves the current point. With no point to restore, `UnparkFrame` uses `TOPLEFT, UIParent, TOPLEFT, 15, -116`, which is TSM's default (`LibTSMWoW/Source/Service/Move.lua`).

New Blizzard globals go under `Integrations/Blizzard` in `.luacheckrc` and in `FENCES` in `spec/lint_fence_spec.lua`: `HideUIPanel`, `GetCVarBool`. `UISpecialFrames` goes in the top-level `read_globals`.

## UI

### Layout

```
+------------------------------------------------------------+
| Marginator                          [Blizzard view]    [x] |  title bar, drag to move
+----+-------------------------------------------+-----------+
|All |  Craft today | All recipes | Learn  scope |           |
|Tail+-------------------------------------------+ right pane|
|... |                                           | (closed in|
|--- |                  content                  |  this     |
|Que |                                           |  spec)    |
|Hist|                                           |           |
| >> |                                           |          /|
+----+-------------------------------------------+-----------+
```

| Size at a 10px font | Value |
| --- | --- |
| Default | 640 x 400 |
| Minimum width | `Hub.MinWidth`: 460 with the rail collapsed, 550 expanded |
| Minimum height | 260 |
| Maximum | the size of `UIParent` |
| Rail, collapsed / expanded | 40 / 130 |
| Content minimum | 410, the width the queue rows are built for |
| Right pane | 200 |

- The frame is `MarginatorHub`, a child of `UIParent`, strata `MEDIUM`, `SetToplevel(true)`, clamped to the screen.
- Moving or resizing saves size and position, snapped with `Hub.Snap`. Reuse `Style.ApplySavedSize` and `Style.AddResizeGrip`.
- The default and minimum are capped at `UIParent`'s size, so a large font still fits.
- Expanding the rail raises the minimum width, and widens the hub if it is now too narrow. Collapsing it lowers the minimum and leaves the width alone.
- `Hub.SetPane(shown)` opens the right pane through `Hub.Split`. Nothing calls it with `true` in this spec.

### Style

Add `Style.THEME` to `UI/Style.lua`. New UI code takes every colour from `Style.THEME` or `Style.COLORS`.

| Key | RGBA |
| --- | --- |
| `WINDOW` | 0.065, 0.058, 0.048, 0.97 |
| `TITLE_BAR` | 0.055, 0.047, 0.038, 1 |
| `PANEL` | 0.045, 0.045, 0.055, 0.96 |
| `OUTLINE` | 0.50, 0.38, 0.19, 1 |
| `DIVIDER` | 0.40, 0.32, 0.20, 0.35 |
| `HOVER` | 0.90, 0.66, 0.22, 0.06 |
| `HEADER_TEXT` | 0.90, 0.74, 0.42, 1 |
| `MUTED_TEXT` | 0.72, 0.70, 0.66, 1 |
| `TAB`, `TAB_ACTIVE` | 0.085, 0.078, 0.066, 1 and 0.21, 0.15, 0.08, 1 |
| `TAB_EDGE`, `TAB_EDGE_ACTIVE` | 0.36, 0.28, 0.16, 1 and 1, 0.80, 0.40, 1 |
| `TAB_TEXT`, `TAB_TEXT_ACTIVE` | 0.84, 0.80, 0.72, 1 and 1, 0.90, 0.62, 1 |

- `Style.Fill(frame, color)` adds a background texture.
- `Style.Outline(frame, color, openBottom)` adds four 1px edges, or three with `openBottom`. Corners are square.
- `Style.StyleRow` switches to the `HOVER` wash and a 1px `DIVIDER` line under the row. Tracker and craft log rows pick this up too.
- Tabs are plain buttons, `fontSize + 14` high with a 4px gap, standing on a 1px `OUTLINE` line. They use `openBottom`.

### Rail

| Entry | Icon | Click |
| --- | --- | --- |
| All professions | `Trade_Engineering` | Selects `all`. An open profession stays open. |
| Each of `Snapshot.KnownProfessions()`, by name | `Snapshot.ProfessionIcons()` | Selects it if it is already open, else casts its spell. |
| Queue, below a divider | `INV_Scroll_03` | Selects `queue` |
| History | `INV_Misc_PocketWatch_01` | Calls `CraftLogWindow.Toggle()`. The selected entry does not change. |
| Expand arrow, at the bottom | text `>>` / `<<` | Toggles `railExpanded` |

- Icons are `Interface\\Icons\\<name>`. A collapsed entry shows its name in a tooltip.
- The selected entry gets the `TAB_ACTIVE` fill.
- The art, label and tooltip area are ordinary frames in the hub. A secure button lies on top of each profession that is not open.

Secure buttons (`UI/Hub/RailSecure.lua`):

- Made with `SecureActionButtonTemplate`, parent `UIParent`, no art of their own. They forward hover to the entry below.
- `type` is `"spell"`. `spell` is the profession's name, except skill line 186 (Mining), which uses `SpellInfo(2656).name` (Smelting).
- They register `LeftButtonDown` if `UsesKeyDown()`, else `LeftButtonUp`.
- `Place()` copies each entry's screen rectangle to its button, scaled to `UIParent`, one strata above the hub (`HIGH`).
- `Place()` runs when the hub shows, a move or resize ends, the rail is toggled or rebuilt, the open profession changes, and combat ends.
- They hide when the hub hides, when a move or resize starts, and on `PLAYER_REGEN_DISABLED`, which fires just before lockdown.
- No secure button is created, moved, shown or hidden in combat. If the hub opens in combat they wait for `PLAYER_REGEN_ENABLED`.
- During combat, profession entries that are not open hide their art as well.

### Takeover (`UI/Hub/Takeover.lua`)

| Trigger | Action |
| --- | --- |
| `Blizzard_Professions` has loaded (`initUI`) | Park, unless `preferBlizzard`. Hook `ProfessionsFrame` `OnShow` and `OnHide`. Add the switch-back button. |
| `TRADE_SKILL_SHOW`, `ProfessionsFrame` `OnShow` | Clear `dismissed`, then `Sync()` |
| `TRADE_SKILL_LIST_UPDATE` | `Sync()` |
| `TRADE_SKILL_CLOSE`, `ProfessionsFrame` `OnHide` | 0.1s later: if no profession is open, clear `lastProfessionID`. Then act on `Hub.OnProfessionClosed`. |
| `PLAYER_REGEN_ENABLED` | If `dismissed` and the frame is still shown, call `CloseProfession()` to finish a close that combat cut short. Then park, unless `preferBlizzard` or the window is foreign. Then `Sync()`. |

`Sync()` gathers the facts and acts on `Hub.OnSync`:

| Answer | Action |
| --- | --- |
| `"none"` | Nothing |
| `"blizzard"` | Unpark. Hide the hub without closing the profession. |
| `"wait"` | Nothing. Blizzard's frame shows until combat ends. |
| `"land"` | Park, set `lastProfessionID`, open the hub on `Hub.Land` |
| `"stay"` | Park. The entry and tab do not change. |

- `professionID` is `ns.Recipes.OpenProfession()`. It can be nil at `TRADE_SKILL_SHOW`. The first `TRADE_SKILL_LIST_UPDATE` with an ID then lands, because it differs from `lastProfessionID`.
- `bookShown` is `BookPage():IsShown()`. A nil `professionID` alone is not the book page, because it is briefly nil while a profession opens.
- When another player's window closes, the hub does not come back by itself.
- Known limit: if Blizzard's frame was already open and parked when combat began, a window opened in that fight may stay off screen until combat ends.
- `"close"` calls `Hub.Close()`. `"land"` after a close opens `Hub.Land(nil, batchRunning)`.
- `atService` is `state.atAuctionHouse or Blizzard.IsBankOpen()`.

### Opening, closing and switching (`UI/Hub/OpenClose.lua`)

- `Hub.Show(entry, tab)` is the only code that shows the frame. It clears `dismissed`. It sets `state.tab` to `tab`, or to `Hub.Tab(MarginatorDB.hub.tab)` when `tab` is nil.
- Only a click on a tab writes `MarginatorDB.hub.tab`. Landing on Craft today never does, so the last tab survives it.
- `Hub.Request(entry)` is for player actions: `/marginator`, a tracker row, Start batch. With no `entry` it uses `Hub.Land(professionID, batchRunning)`.
  - Over a foreign window it prints "Close the other player's profession first." and stops.
  - With `preferBlizzard` set and in combat, it prints "Can't switch views in combat." and stops.
  - Otherwise it clears `preferBlizzard`, parks, sets `lastProfessionID` to the open profession and calls `Hub.Show`.
- `Hub.Close()` hides the frame. `Hub.Toggle()` closes it if shown, else calls `Hub.Request()`.
- ESC works by adding `"MarginatorHub"` to `UISpecialFrames`.
- The frame's `OnHide` sets `dismissed` and calls `Blizzard.CloseProfession()`. It returns early in two cases:
  - The hub is being hidden for Blizzard's frame.
  - `self:IsShown()` is still true. Then only `UIParent` was hidden, by Alt-Z or a cinematic.
- `Hub.SwitchToBlizzard()` returns true if it switched. In combat it prints "Can't switch views in combat." and returns false. With Blizzard's frame not shown it returns false.
  - Otherwise it sets `preferBlizzard`, hides the hub without closing the profession, and unparks.
- The switch-back button calls `Hub.Request()`.
- `Hub.IsShown()` and `Hub.QueueShown()` report state for the tracker and `Panel.Scope`.
- The "Blizzard view" button is disabled unless Blizzard's frame is shown (parked counts as shown).
- The switch-back button is a plain "Marginator" button on `ProfessionsFrame` at `TOPRIGHT, -110, -4`. TSM's own button sits at `-30, -4`.
- `/marginator` calls `Hub.Toggle()`.

### TSM hint

- Register `TSM.OnCraftingUI` once, at `ADDON_LOADED`.
- When TSM's window shows and `tsmHintShown` is false, print this and set the flag: `TSM's crafting window is open too. Click its switch button to use the default UI, and Marginator takes over from there.`

### Moving today's views in

- `Panel.Init` builds into the hub's content frame at `ADDON_LOADED`, after saved variables exist. It no longer needs `CraftingPage`.
- `Panel.frame` becomes the content frame. `createView` anchors to the hub's tab header instead of `buildTabs`' frame.
- `Panel.Scope()` calls `Hub.Scope` with live state. `Panel.Render` picks the view from `state.entry` and `state.tab`.
- The scope label stays at the right end of the tab header.
- `Panel.StartBatch` calls `Hub.Request({ kind = "queue" })`. It sets `MarginatorDB.queueShown = true` and no other saved key.
- A recipe click, or a queue row click whose profession is open, calls `Hub.SwitchToBlizzard()` and then selects the recipe if that returned true.
- A queue row click whose profession is not open prints "Open <profession> first." and changes nothing.
- On the All entry, a recipe click keeps today's "open X to see Y" chat line.
- A tracker row click calls `Hub.Request({ kind = "queue" })`, with or without a profession open.
- `RequestRefresh` runs when the hub or Blizzard's frame is shown.
- `RecipePanel` hides while the hub is shown. It takes over `SideTab.StripWidth`, read through the existing `Blizzard.TabSideBar()`.
- `RowTint` still initializes from `initUI`.

### Column model in All recipes

- `view:Layout(width)` runs `Columns.Fit` and applies the result to the header and to every row the view has built.
- The view keeps its own list of built rows. `initRecipeRow` lays out a new row with the current fit.
- Layout runs on the view's `OnSizeChanged` and when it is first shown. It skips the work when the width has not changed.
- Dropped columns hide their header button and cell. Text is never scaled.

## Files

| File | Change |
| --- | --- |
| `Core/Columns.lua`, `Core/Hub.lua` | New. Listed in `Core/Manifest.xml`, `Hub.lua` after `Queue.lua`. |
| `Core/Overlay.lua`, `spec/overlay_spec.lua` | Deleted. The rules that remain move to `Hub`. |
| `Integrations/Blizzard/Forever/ProfessionsFrame.lua`, `Player.lua` | Park, unpark and close; `UsesKeyDown` |
| `Integrations/TSM/Forever/CraftingUI.lua` | New: `OnCraftingUI` |
| `UI/Style.lua` | `THEME`, `Fill`, `Outline`, `StyleRow` |
| `UI/Hub/` | New: `Manifest.xml`, `Init.lua`, `Frame.lua`, `Tabs.lua`, `Rail.lua`, `RailSecure.lua`, `Takeover.lua`, `OpenClose.lua`. Included after `Panel`. |
| `UI/Panel/Placement.lua`, `OpenClose.lua`, `Tabs.lua`; `UI/SideTab.lua` | Deleted |
| `UI/Panel/` `Init`, `Build`, `Render`, `View`, `Recipe`, `RecipeColumns`, `RecipeHeader`, `RecipeRows`, `StartBatch`, `LearnList` | Rehosted as above |
| `UI/Tracker.lua`, `UI/RecipePanel.lua`, `UI/Debug.lua` | Use `Hub` instead of `Overlay`, `Panel` open state and `SideTab` |
| `Main/SavedVariables.lua`, `Events.lua`, `Handlers.lua`, `CraftEvents.lua`, `Refresh.lua`, `Slash.lua` | New key, combat events, AH flag, startup, gate, commands |
| `.luacheckrc`, `spec/lint_fence_spec.lua` | New globals. `ProfessionsFrameTabSideBar` leaves the writable list and joins the `Integrations/Blizzard` one. |
| `README.md`, `CHANGELOG.md`, `CONTEXT.md`, `AGENTS.md` | Hub instead of overlay |

`Core/Hub.lua` creates `ns.Hub`. The files in `UI/Hub/` add to that table and share private helpers through `ns.Hub.internal`.

## Tests, in build order

Each group is red, green, refactor before the next.

`spec/columns_spec.lua`

1. Shows every column at its minimum width when they just fit.
2. Drops Sells, then Margin, then Cost, then Profession as the width shrinks one step at a time.
3. Never shows a less important column while a more important one is dropped, even if it would fit.
4. Gives extra width to the name first, then to the columns up to their maximums, then to the name again.
5. Widths add up to the available width whenever the minimums fit.
6. Keeps Profit when nothing fits, and the name width never goes negative.
7. Keeps display order after a middle column drops.

`spec/hub_spec.lua`

8. `BatchRunning`: false for no queue, an empty queue and a finished one, true with crafts left. Moved from `overlay_spec.lua`.
9. Lands on an open profession even with a batch running, and returns no tab.
10. With no profession, lands on Queue mid-batch, else on All with Craft today.
11. A profession opened from a closed hub, or a different one opened while the hub is up, lands on it.
12. A repeated recipe list update with the same profession leaves a player on Queue or All where they are.
13. Reopening the same profession after it closed lands on it again.
14. A recipe list update after the player closed the hub does not bring it back, in or out of combat.
15. The book page opens a closed hub, moves an open one off a profession entry, and leaves Queue and All where they are. With no profession and no book page, a profession entry stays.
16. Nothing happens on a sync with no profession open and Blizzard's frame hidden.
17. A foreign window, or a player who switched to Blizzard, keeps Blizzard's frame in or out of combat.
18. The player's own profession waits in combat, then lands once combat ends.
19. When the profession closes with the hub up, the hub lands at the AH or bank and closes anywhere else.
20. When the player closed the hub first, a profession close does nothing, at the AH or elsewhere. The same goes for a switch straight to another profession.
21. Ranks the open profession on Queue and while the hub is hidden, and every profession on the All entry.
22. Shows the tracker while the hub is on a recipe tab, and hides it on Queue.
23. Falls back to Craft today for a saved tab it does not know.
24. Closes the pane rather than shrink the content below its minimum.
25. The minimum width keeps the content minimum with the rail collapsed and expanded.
26. Snapping lands on a whole pixel, and snapping twice changes nothing.

`spec/integrations/`

27. The five new adapters return their failure values when the game or TSM is missing, half there or throwing (existing contract scenarios).
28. After `ParkFrame`, a `SetPoint` from Blizzard ends with the frame off screen. `UnparkFrame` restores that last Blizzard point, not the first one.
29. In combat `ParkFrame` and `UnparkFrame` return false and do not move the frame.
30. In combat a `SetPoint` from Blizzard is left alone, and `UnparkFrame` after combat restores it.
31. `CloseProfession` hides a book page that `CloseTradeSkill` left open. In combat it returns false and does not call `HideUIPanel`.

`spec/load_spec.lua` and `spec/manifest_spec.lua` cover the new files as they stand.

28 to 31 use a fake `ProfessionsFrame` that records its points, and a `hooksecurefunc` stub that calls the hook after the original.

## Implementation order

The addon loads and works after every step.

1. `Core/Columns.lua` with tests 1 to 7. Move All recipes onto it inside the current overlay.
2. `Core/Hub.lua` with tests 8 to 26, next to `Overlay.lua`.
3. Adapters with tests 27 to 31.
4. `Style.THEME` and the drawing helpers.
5. `UI/Hub/`, the rehosted views and the `Main/` wiring as one step. Delete `Overlay`, `SideTab` and the old placement files here.
6. Docs.

This machine has no `busted` or `luacheck`. Ask before installing them (`AGENTS.md`, Ubuntu row), or push the branch with the owner's go-ahead and read CI. CI only runs on pull requests and `main`, so that needs a draft pull request.

## What the owner checks in-game

Run `/console scriptErrors 1` first.

Takeover

- [ ] Opening a profession shows the hub, with no flash of Blizzard's window after the first time.
- [ ] A Queue craft with mats finishes while Blizzard's frame is parked, with no "blocked" error.
- [ ] The switch works both ways, and `/reload` brings the hub back as the default.
- [ ] Clicking a recipe shows it selected in Blizzard's frame. Create still works there.
- [ ] A linked profession from chat opens in Blizzard's window.
- [ ] The profession book opens the hub on Queue mid-batch and on All professions otherwise. Closing the hub closes the book.
- [ ] On Blizzard's frame, clicking a tracker row brings the hub back on Queue.

Closing

- [ ] ESC and the corner button both close the profession. Its key opens it again with one press.
- [ ] Alt-Z twice leaves the hub and the profession open.
- [ ] Opening the AH, then the bank, with the hub up mid-batch leaves it open on Queue.
- [ ] On Tailoring's Learn tab, open the AH, then open Tailoring again: the hub lands on Tailoring, still on Learn.
- [ ] ESC at the AH closes the hub, and it stays closed.
- [ ] ESC in combat closes the hub, and it stays closed when combat ends.

Rail and combat

- [ ] Each profession icon opens its profession, Mining included.
- [ ] After dragging, resizing and expanding the rail, the icons still click in the right place.
- [ ] In combat, ESC closes the hub with no error.
- [ ] Opening a profession in combat shows Blizzard's window, and the hub takes over after combat.

Window

- [ ] Narrowing All recipes drops Sells, then Margin, and widening brings them back. With one profession and the rail collapsed, every column still fits at the minimum.
- [ ] Size and position survive `/reload`.
- [ ] The minimum size is still readable on Craft today, Learn and Queue.
- [ ] With TSM's crafting window on, the hint prints once.
- [ ] Back on `main`, the overlay still works with the same saved variables.

## Assumptions

- `ProfessionsFrame` can be moved by addon code out of combat. TSM does this on Forever.
- Smelting is spell 2656, its ID in vanilla. If the lookup returns nil, the Mining entry shows only once Mining is open.
- At the minimum width Cost always fits. The column model can drop it, but no hub size reaches that today.
- Learn's fixed columns leave little room for the name near the minimum width. Spec 2 moves it to the column model.
