<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Hub recipe search and "Can make now"

> Spec session: 2026-12-29
> Issue: #49. Builds on `2026-12-28-hub-recipe-pane.md`.

## Summary

- A search box and a "Can make now" toggle in the hub's title bar. Using either swaps the tab for a result list.
- The list is the All recipes table, pulled out into one shared component first.

## Out of scope

| Left out | Why |
| --- | --- |
| Column picker and saved column settings | Its own story. `Columns.Visible` is the one place it will plug into. |
| Moving Craft today or Learn onto the recipe table | They have their own rows. Separate job. |
| Unlearned recipes in results | Learn rows do not open the pane (#40). |
| Craft or Open buttons on a result row | The pane has them. |

## Key decisions

| Decision | Why |
| --- | --- |
| One recipe table component, two instances: All recipes and search | Owner, Dec 29. A column or display change must reach both. Two instances keep the tab's scroll position. |
| One column list. Each column says when it shows. | Owner, Dec 29. He wants to turn columns such as Margin off in settings later. |
| Text results have two sections: name matches, then ingredient matches. A recipe is listed once; a name match wins. | Owner, Dec 29. "leather" would mix both. |
| First ESC ends the search, whether or not the search box has focus. The next closes the hub. In the pane's quantity box, ESC first leaves that box, as today. | Owner, Dec 29. |
| A search survives a move only on the same errand (table under "Moving around"). Text and toggle clear together. | Owner, Dec 29. |
| "Can make now" counts bags, not the bank, and direct reagents only | Issue #49. Same count as the pane, `Pane.Max`. |
| A recipe on cooldown is left out by "Can make now" | It cannot be made now. It still shows in a text search. |
| Nothing about a search is saved. Hiding the hub ends it. | It is a quick lookup. |

## Terms

- **Recipe table**: the shared list component with sortable columns, behind All recipes and search. _Avoid_: recipe view.
- **Search**: active while the box has text other than spaces or the toggle is on.

## Step 1: the recipe table

No visible change. Today `UI/Panel/Build.lua` builds `Panel.recipeView` and `Panel.recipeViewAll`, which differ only by the Profession column. One table replaces both.

### Core

| Function | Returns |
| --- | --- |
| `Columns.Visible(columns, facts)` | The columns, in order, whose `shown(facts)` is true. No `shown` means always. |
| `Rank.Rows(results, key, descending)` | What `buildRecipeList` in `UI/Panel/RecipeList.lua` returns today, moved unchanged. Dividers are `{ divider = true, label }`. |

`facts` = `{ scope = "profession"|"all", searching = boolean, hasSaleRate = boolean, canSkillUp = boolean }`.

### UI/Panel/RecipeColumns.lua

`internal.COLUMNS` is the only list, in display order. It replaces `ALL_COLUMNS` and `PROFESSION_COLUMN`. Labels, tips, widths, formats and priorities do not change.

| key | shown when |
| --- | --- |
| `profession` | `facts.scope == "all"` |
| `canMake` | `facts.searching`. Added in step 3. |
| `skillUp` | `facts.canSkillUp`. See `2026-12-29-skill-up-column.md`. |
| `cost`, `profit`, `margin` | always |
| `saleRate` | `facts.hasSaleRate`. Replaces `needsSaleRate`. |

### UI/Panel/RecipeTable.lua

New, listed right before `Build.lua` in `UI/Panel/Manifest.xml`, so after the row, header, column and view files it uses. `internal.createRecipeTable(panel, tabs, emptyText)` wraps `internal.createView` and returns the view with these added:

| Method | Does |
| --- | --- |
| `SetColumns(facts)` | Sets `table.columns` from `Columns.Visible`. When the keys changed, fits again at the current width and updates header and rows. |
| `SortKey()` | `sortKey, descending`: today's `activeKey` over the visible columns, and `MarginatorDB.sortDescending ~= false`. |
| `SetItems(rows, resetScroll)` | As `createView`'s, and repaints the header's active sort color. `resetScroll` true goes back to the top. |

- The table owns the header, sorting, rows, dividers, tooltip and layout. Callers only pass facts and rows.
- Every row and header has one cell per entry in `COLUMNS`, held by key. Cells that are not visible or that `Columns.Fit` dropped are hidden. So a column can appear without rebuilding rows.
- Widths are scaled once, when the table is built.
- `createView`'s `SetItems` gains the `resetScroll` argument. Without it nothing changes for the other views.
- `createView`'s `SetItems` also updates the empty label itself when the view is shown: `emptyLabel:SetShown(self.shown == true and self.isEmpty)`, with `self.shown` set by `SetShown`. Today only `SetShown` does, so a refill without it would leave a stale or missing label.
- The Recipe header's tip follows `facts.searching`. While searching it reads: "Losses and slow sellers drop to the bottom. When you search for text, name matches come first, then recipes that use a matching ingredient, each in that order."
- `RecipeRows.lua`, `RecipeHeader.lua` and the layout half of `RecipeColumns.lua` keep their code and work by key. `RecipeList.lua` is deleted.
- `Panel.recipeTable` replaces both old views in `Build.lua` and `Render.lua`. `Render` calls `SetColumns` before `SortKey`.

## Core/Search.lua

Pure, on `ns.Search`, after `Pane.lua` in `Core/Manifest.xml`.

| Function | Returns |
| --- | --- |
| `Search.Query(text)` | Lower case, trimmed. `""` for nil or only spaces. |
| `Search.IsActive(text, canMakeOnly)` | true when the query is not empty or `canMakeOnly` is true. Always a boolean. |
| `Search.Find(results, text, canMakeOnly, ctx)` | `{ names, ingredients }`, two lists. Below. |
| `Search.Rows(found, hasText, key, descending)` | One list for the table. Below. |
| `Search.MissingNames(results, getItemName)` | Item IDs of reagents with no name yet, each once. |
| `Search.KeepOnMove(from, to, recipeProfessionID, clicked)` | boolean. See "Moving around". |

`Search.Find`:

- `ctx` = `{ getItemName(itemID), getInBags(itemID) }`. Live, these are `ns.Integrations.Blizzard.ItemName` and `ns.Cart.InBags`. Not `Style.ItemName`: it never returns nil, so missing names would never load.
- Matching is plain text (`string.find(..., 1, true)`), on `recipe.name`, then on the name of each of `recipe.reagents`. A reagent with no name yet does not match.
- With no query every result goes in `names`.
- Each entry is a shallow copy of the result plus `canMake = Pane.Max(recipe, getInBags)`. `Panel.results` is never written to.
- `canMakeOnly` keeps entries with `canMake >= 1` whose recipe is not `onCooldown`.
- Unpriced recipes are kept.

`Search.Rows`:

- Each section is `Rank.Arrange`: `worth`, then `notWorth`, with no divider between them.
- With text, each section that has rows gets a divider above it: "Name matches", "Uses a matching ingredient".
- Without text there are no dividers.

### Moving around

`Search.KeepOnMove` rules, first match wins:

1. `to` is the same entry as `from` (kind and professionID): `not clicked`.
2. `to.kind` is `queue` or `history`: false.
3. `to.kind` is `all`: true.
4. `to.kind` is `profession`: true only when `recipeProfessionID` is not nil and equals `to.professionID`.

| Searching, then | Search |
| --- | --- |
| "Open Alchemy" in the pane | Stays, now only Alchemy |
| Rail: Alchemy, with an Alchemy recipe open | Stays, now only Alchemy |
| Rail: Cooking, with an Alchemy recipe or none open | Clears |
| Rail: All professions, from a profession or Queue | Stays, now everything |
| Rail: the entry already selected | Clears |
| Any tab, or rail Queue or History | Clears |

Opening a profession from the rail goes through a secure button and lands in `Hub.Show`, exactly like "Open Alchemy". Rule 4 needs no knowledge of which was clicked. A tab click never asks `KeepOnMove`: `onTabClick` always clears.

## Adapter

`Blizzard.LoadItem(itemID, onLoaded)` in `Integrations/Blizzard/Forever/Items.lua`:

- Calls `Item:CreateFromItemID(itemID):ContinueOnItemLoad(onLoaded)` in a `pcall`, as Auctionator does in `Source/Groups/BagCache.lua`.
- Returns true when the call did not throw, else false. False for a non-number ID or a missing `Item`.
- `onLoaded` may run at once when the item is already loaded.
- Fallback `LoadItem = returnFalse`. Contract `{ returns = "boolean", itemArg = true, args = { function() end } }`; follow how `PriceHistory` declares extra args.
- The contract scenarios in `spec/integrations/blizzard_spec.lua` need an `Item` stub, or they pass without testing anything: add `"Item"` to `EXTRA` and `NAMESPACES`, `"CreateFromItemID"` to the throwing names, and `_G.Item = { CreateFromItemID = counted }` to the non-number test.
- `Item` joins `read_globals` and the fence in `.luacheckrc`, and `FENCES` in `spec/lint_fence_spec.lua`.

## UI/Hub/Search.lua

Loaded after `Pane.lua`, built by `Hub.Init` after `internal.buildPane()`. `Hub.state.search` = `{ text = "", canMakeOnly = false }`, session only, set in the `Hub.state` table in `UI/Hub/Init.lua`. `Hub.Init` draws the tabs before the search box exists, and they already ask `Hub.Searching()`.

| Function | Does |
| --- | --- |
| `Hub.Searching()` | `Search.IsActive` on the state. |
| `Hub.ClearSearch()` | Empties box and toggle. Does nothing when both are already empty. |
| `internal.keepSearchOnMove(from, to, clicked)` | Calls `Hub.ClearSearch` when `Search.KeepOnMove` says false. |

When a change turns searching on or off: update ESC, then `Panel.Render()` and `Tracker.Refresh()`. When it was on and stays on: `Panel.RenderSearch(true)` only.

### Title bar

```
Marginator  [o Search recipes      x] [Can make now]        [Blizzard view] X
```

- `buildTitleBar` stores the bar as `internal.titleBar`. The box sits right after the title with a magnifying glass inside it, the toggle 6 to its right (owner, Dec 29).
- Base widths at font 10: box 140, toggle 90, both scaled. The rest of the bar still drags the hub.
- The box is a plain `EditBox` styled like the pane's quantity box: `SetAutoFocus(false)`, `SetMaxLetters(40)`, left aligned.
- Placeholder "Search recipes" in `THEME.MUTED_TEXT` while empty and unfocused. A small "x" shows while there is text; it clears the text only.
- The toggle is built like a tab and painted with the tab's active and inactive colors. `Tabs.lua` exposes `paint` as `internal.paintButton`.

### ESC

- In the search box: ESC calls `Hub.ClearSearch` and clears focus. Enter only clears focus.
- In the pane's quantity box: unchanged. ESC leaves the box, and the next one ends the search.
- With no box focused, out of combat: `MarginatorSearchEscape` takes the key itself with `SetPropagateKeyboardInput`, as Auctionator's `EscapeToClose.lua` does, and calls `Hub.ClearSearch`. The client's own ESC would likely also close Blizzard's parked window, and the hub closes with that.
- In combat addons cannot block a key, so the list below is all there is: the client's ESC closes every shown frame named in `UISpecialFrames`. While searching, `"MarginatorHub"` is taken out of that list and `"MarginatorSearchEscape"` is in it. TSM takes its own window out the same way (`LibTSMUI/Source/Frames/ApplicationFrame.lua:269`).
- `MarginatorSearchEscape` is an empty child frame of the hub, shown only while searching. Its `OnHide` calls `Hub.ClearSearch`, unless `self:IsShown()` is still true, which means only a parent was hidden.
- `Hub.ClearSearch` empties the state before it hides that frame, so `OnHide` does not run it twice.
- Putting `"MarginatorHub"` back waits for `C_Timer.After(0)`, then checks `Hub.Searching()` again. Done at once, the same ESC press could go on to close the hub.

### Item names

- When the box gains focus, and on each render with text, ask `Blizzard.LoadItem` for every `Search.MissingNames` ID, once each per session.
- Loads that arrive are gathered for 0.2 seconds, then `Panel.RenderSearch()` runs if still searching.

## Wiring

| Place | Change |
| --- | --- |
| `Panel.Init` | `Panel.searchTable`, a second `createRecipeTable` |
| `Panel.RenderSearch(resetScroll)` | New, in `Render.lua`. Does nothing unless searching. Finds, builds rows, fills `Panel.searchTable`. |
| `Panel.Render` | While searching: every tab view and the footer hide, `searchTable` shows, `RenderSearch()` runs |
| Empty text | "No recipes match", or "Nothing your bags cover" when only the toggle is on |
| `Hub.RefreshTabs` | No tab is lit while searching |
| `onTabClick` | Calls `Hub.ClearSearch()` first, before the single-tab early return |
| `select` in `Rail.lua` | `keepSearchOnMove(old, entry, true)` before `state.entry` changes and before `keepRecipeOnLand` |
| `Hub.Show` | The same with `clicked` false |
| `Hub.Request` | Calls `Hub.ClearSearch()`: the player asked for a page |
| Hub `onHide` | Calls `Hub.ClearSearch()` after the `IsShown` check |
| `Hub.QueueShown`, `Hub.HistoryShown` | False while searching, so the tracker comes back |
| `refreshQueue` in `Main/Handlers.lua` | Also `Panel.RenderSearch()`, so counts follow the bags |

- Results come from `Panel.results`, so `Hub.Scope` decides what is searched: the open profession, or everything on All professions.
- A recipe that drops off the list keeps its pane open.
- The `canMake` column: label "Can make", `minWidth` 60, `maxWidth` 80, `priority` 0, value `tostring(result.canMake)`, tip "How many crafts your bags cover right now. The bank does not count."
- Both tables share `MarginatorDB.sortKey`. Sorting search by "Can make" puts All recipes back on Profit, since that column is not visible there.

## Tests

`spec/columns_spec.lua` and `spec/rank_spec.lua`, step 1:

1. `Visible` keeps display order and drops a column whose rule says no.
2. A column with no rule always shows.
3. `Rows` puts cooldown recipes first, then "Repeatable", then "Losses and unpriced".
4. `Rows` adds no divider above an empty section.

`spec/search_spec.lua`, step 2:

5. "GOLDTHORN" and " goldthorn " both find a recipe named after it.
6. "goldthorn" finds a recipe that only uses it, under ingredients.
7. A recipe that matches both ways is listed once, under names.
8. "-" and "(" match only names that contain them, and never error.
9. A reagent with no name yet does not match, and does once it has one.
10. `MissingNames` lists each unnamed reagent once.
11. Spaces alone are not a search. The toggle alone is.
12. The toggle alone lists everything the bags cover, with the right count.
13. The toggle with text applies both.
14. The toggle hides a recipe with one reagent missing, and one on cooldown. Text alone still finds both.
15. An unpriced recipe the bags cover is listed.
16. `Find` leaves the results it was given unchanged.
17. Rows with text have a labelled divider per section that has rows, and none for an empty one.
18. Rows without text have no dividers, and losses still come last.
19. Every row of the "Moving around" table except the tab click: whether the search is kept.
20. Landing again on the same entry without a click keeps the search, on History too.

`spec/integrations/blizzard_spec.lua`, step 3, besides the contract:

21. `LoadItem` passes the item ID and callback on and returns true.
22. `LoadItem` returns false when `ContinueOnItemLoad` throws.

Tests 2, 4, 11 and 15 may pass as soon as they are written. Keep them as regression checks.

## Implementation order

The owner's game loads this folder live, so every step must leave the addon working.

1. Recipe table, tests 1 to 4. **Stop for the owner to check All recipes looks and sorts the same.**
2. `Core/Search.lua`, tests 5 to 20.
3. Adapter with tests 21 and 22, `UI/Hub/Search.lua`, the `canMake` column and all wiring, as one step.
4. `README.md` and "Recipe table" in `CONTEXT.md`.

After each step run lint and all the tests. The parts do not depend on each other, so run them together:

```
luacheck Core Data Integrations UI Main spec &
find spec -name '*_spec.lua' | xargs -P 8 -n 4 busted
wait
```

Do not commit unless the owner asks.

## What the owner checks in-game

Run `/console scriptErrors 1` first.

After step 1:

- [ ] All recipes looks the same on a profession and on All professions, with the Profession column only on the second.
- [ ] Sorting, tooltips, dividers and hiding columns in a narrow window still work.

After step 3:

- [ ] Typing on each tab, Queue and History swaps in results. Clearing the box brings the page back, at the same scroll position.
- [ ] An ingredient name finds its recipes, also right after logging in.
- [ ] Clicking a result opens the pane and the results stay.
- [ ] After clicking a result, ESC ends the search and the hub stays. ESC again closes the hub. Same in combat.
- [ ] ESC in the pane's quantity box leaves the box first, then ends the search, then closes the hub.
- [ ] Typing nonsense shows "No recipes match". Deleting back to a real match removes it.
- [ ] "Open Alchemy" from an All professions search keeps the search, now only Alchemy.
- [ ] Cooking on the rail clears it. All professions from Alchemy keeps it.
- [ ] "Can make now" matches your bags, and changes after a craft.
- [ ] Searching from Queue with a batch running brings the tracker back.
- [ ] The title bar fits at the smallest window size and still drags the hub.
