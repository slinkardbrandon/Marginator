<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Hub recipe pane

> Spec session: 2026-12-28
> Issue: #38, first part of its spec 2. Branch: `feat/hub-window`.
> Builds on `2026-12-27-hub-window-shell.md`. Start only once that spec's step 5 is confirmed in-game and committed.

## Summary

- Clicking a recipe opens it in the hub's right pane instead of switching to Blizzard's window.
- The pane shows reagents, prices per item, a quantity box and Craft.
- At the auction house, one button searches the item and its reagents in Auctionator, which refreshes the numbers.

## Out of scope

| Left out | Where it goes |
| --- | --- |
| Title bar search and the "Can make now" toggle | Next spec. Results will open this pane. |
| Shopping tab, craft log in the hub, restyling the tracker | Rest of spec 2 |
| Learn rows opening the pane | #40 |
| Crafting parts from the pane | Queue does this |

## Key decisions

| Decision | Why |
| --- | --- |
| The hub widens when the pane does not fit, and goes back when it closes. | Owner, Dec 27. The list stays readable. |
| A manual resize while widened is kept. The temporary width is never saved. | Closing the pane must not undo the player's own change. |
| A recipe of a closed profession gets "Open Cooking" in place of Craft. | Owner, Dec 27. The game only crafts from the open profession. |
| Quantity starts at 1, with a Max button. | Owner, Dec 27. A stray click never burns a stack. |
| Craft today, All recipes and Queue rows open the pane. Learn rows do not. | Owner, Dec 27. |
| The typed quantity is never rewritten. Craft makes the smaller of it and what the bags cover, and says so: "Craft 2". | Bags change while the pane is open. |
| Any reagent a vendor sells is left out of the search. The crafted item is always searched. | Vendor reagents are always a vendor errand (`AGENTS.md`). The item's own price is the point. |
| The search uses `MultiSearchAdvanced`, not our shopping list. | It makes its own temporary list, so the `Marginator` list survives. |
| "Blizzard view" with the pane open selects that recipe there, if its profession is open. | Keeps `selectRecipe` useful once rows stop calling it. |
| `UI/RecipePanel.lua` stays as it is. | It serves Blizzard's view. |

## Terms

- **Recipe pane**: the hub's right pane, showing one recipe. _Avoid_: recipe panel (that is `UI/RecipePanel.lua`, beside Blizzard's window), detail view.

## Core/Pane.lua

Pure, on `ns.Pane`, listed after `Hub.lua` in `Core/Manifest.xml`.

`Queue.CoverFrom(reagents, limit, getInBags)` is the local `coverFrom` in `Core/Queue.lua`, made public with no change in behavior.

| Function | Returns |
| --- | --- |
| `Pane.Max(recipe, getInBags)` | Crafts the bags cover, direct reagents only: `Queue.CoverFrom` with limit 1 if `recipe.hasCooldown`, else `Picks.MAX_OVERRIDE`. 0 when the recipe has no reagents listed. |
| `Pane.Quantity(text)` | `Picks.ClampOverride(text)`, or 1 when that is nil. |
| `Pane.Action(facts)` | `{ kind, text, enabled, count }`, below. |
| `Pane.Reagents(result, quantity, getOwned, getInBags)` | One row per reagent, in recipe order: `{ itemID, need, inBags, inBank, unitCost, source, enough }`. `need` = reagent quantity x `quantity`. `inBank` = owned - inBags, never below 0. `enough` = `inBags >= need`. |
| `Pane.Summary(result, afterCut)` | `Profit.PerItem(result, afterCut)` plus `margin = result.margin`. Unknown fields stay nil. |
| `Pane.SearchItems(result, quantity, getVendorPrice)` | `{ { itemID }, { itemID, quantity }, ... }`: the output with no quantity, then each reagent with `need`. Skips a reagent with a vendor price. Never lists an item twice. |
| `Pane.KeepOnLand(entry, recipeProfessionID)` | false only when `entry.kind == "profession"` and its `professionID` differs. |
| `Pane.Widen(width, needed, maxWidth, widened)` | `newWidth, widened`. Below. |
| `Pane.SavedWidth(width, widened)` | `widened.before` while the player has not resized since, else `width`. |
| `Pane.CloseWidth(width, widened, minWidth)` | `math.max(Pane.SavedWidth(width, widened), minWidth)`. |

`widened` is nil, or `{ before, at }`: the player's own width, and the width we last set. The player has resized when `width` differs from `at` by 1 or more; less is pixel snapping.

`Pane.Widen`, in order:

1. If the player has resized since, forget `widened`.
2. `target = math.min(math.max(width, needed), maxWidth)`. If that is not above `width`, return `width` and `widened` as they stand.
3. Else return `target, { before = widened and widened.before or width, at = target }`.

`Pane.Action` facts: `{ professionOpen, professionName, canOpen, inCombat, busy, max, typed, onCooldown, missing }`. First match wins:

| When | kind | text | enabled |
| --- | --- | --- | --- |
| not `professionOpen` | `"open"` | `Open <professionName or "profession">` | `canOpen and not inCombat` |
| `busy` | `"busy"` | `Crafting` | false |
| `max < 1` | `"reagents"` | `Missing reagents` | false |
| `onCooldown` | `"cooldown"` | `On cooldown` | false |
| `missing` | `"blocked"` | `Needs <missing>` | false |
| else | `"craft"` | `Craft <count>` | true |

- `count = math.min(typed, max)`, set only for `"craft"`.
- `enabled` is always a real boolean, so callers can pass it to `SetEnabled`.
- `professionOpen` is `professionID ~= nil and ns.Hub.OpenProfession() == professionID`. Not `Recipes.IsProfessionOpen`: that reads true when either ID is unknown.

## Adapter

`Auctionator.Search(items)` in `Integrations/Auctionator/Forever/API.lua`:

- `items` = `{ { name, quantity? }, ... }`. Maps each to `{ searchString = name, isExact = true, quantity = quantity }` and calls `MultiSearchAdvanced("Marginator", terms)` inside `pcall`.
- Returns true when the call did not throw, else false. False for an empty or non-table `items` without calling.
- True does not prove the auction house is open: `MultiSearchAdvanced` does not check. The pane hides the button instead.
- Fallback `Search = returnFalse` in `Integrations/Init.lua`. Contract `{ returns = "boolean", args = { { { name = "Black Lotus", quantity = 1 } } } }`. Add `MultiSearchAdvanced = boom` to the `throwing` scenario.

Checked in Auctionator's source: a search updates its price database and fires the event behind `RegisterForDBUpdate` (`Source_ModernAH/IncrementalScan/Mixins/Frame.lua:159-164`). `Prices.OnUpdate` already listens to that.

## UI/Hub/Pane.lua

Loaded after `RailSecure.lua` in `UI/Hub/Manifest.xml`, built by `Hub.Init` after `internal.buildRail()`.

State, session only, in `Hub.state.pane`: nil when closed, else `{ recipeID, professionID, professionName, name, icon, quantityText, result }`.

| Function | Does |
| --- | --- |
| `Hub.OpenRecipe(recipe)` | `recipe` = `{ id, professionID, professionName, name, icon }`; `icon` may be nil. Fills the state. A different recipe resets the quantity to "1"; the same one keeps it. Opens the pane, then `Hub.RepriceRecipe()`. |
| `Hub.CloseRecipe()` | Clears the state, closes the pane, restores the width. |
| `Hub.RepriceRecipe()` | Looks the result up again, stores it in the state, then `Hub.RefreshRecipe()`. |
| `Hub.RefreshRecipe()` | Redraws from the stored result and live bags, cooldown and profession. |

- The last two do nothing when the pane is closed or the hub is hidden.
- A refresh for the same recipe updates the reagent rows in place, so the scroll position and an open tooltip survive.
- While the pane is open, a 1 second `C_Timer.NewTicker` calls `Hub.RefreshRecipe()`. No event fires when the player walks up to an anvil or a cast ends. `Hub.CloseRecipe` cancels it.

### Layout

Top to bottom, inset 8, inside `internal.pane`, using the theme colors and `internal.fontSize`:

```
[icon] Gift of Arthas              x
       Each craft makes 2            (only when yield > 1)
Reagents
[icon] Arthas' Tears      5/12  +8 bank
[icon] Crystal Vial      20/12
-------------------------------------
Cost           39s 22c
Sells at       55s 90c
Profit         13s 88c    (green or red)
Margin        +35%
<sale notes>
-------------------------------------
[ - ] [ 1 ] [ + ] [Max 5]
[ Craft 1 ]          [Search AH]
```

- Reagents scroll when they do not fit, in the same scroll box template the lists use. Everything else is fixed.
- Have/need is white when `enough`, else `COLORS.BAD`. The bank part shows only above 0.
- Hovering a reagent shows a tooltip: name, unit cost and source, as `reagentValue` in `UI/RecipePanel.lua` words it.
- Money uses `Style.SignedMoney`, which shows `?` for nil. Margin uses `Style.SignedPercent`, which throws on nil: the pane checks first and shows `?`.
- Sale notes, one short line each: capped "Spike: priced at the usual price.", fallback "No listing: N-day scan median.", bait "Far under usual: may be bait." Same conditions as `fillResult` in `UI/RecipePanel.lua`.
- A recipe with unknown prices still has a result. It shows its reagents and `?` where a number is unknown.
- With no result at all, the header shows the state's `name` and `icon` over the line "No details yet for this recipe." Reagents, summary, quantity, Craft and Search AH are hidden. "Open <profession>" still shows if the profession is closed.

### Where the result comes from

`Hub.RepriceRecipe` takes the first that exists:

1. `Panel.ResultFor(recipeID)`.
2. If nil, the learned recipe in `Snapshot.Merge(Snapshot.All())`, through `Profit.Evaluate` with a copy of `Panel.ctx` whose `recipesByOutputFor` is the one `Merge` returned.
3. If there is no such recipe or no `Panel.ctx` yet, nil: no result.

Case 2 covers a Queue row whose profession is not the open one.

### Quantity

- The box is numeric, 3 letters, built like the one in `UI/Panel/QuantityBox.lua`. Typing updates reagents and Craft at once.
- Enter and ESC only clear focus. ESC with the box focused must not close the hub.
- `-` and `+` step by 1 within 1 and `Picks.MAX_OVERRIDE`. Max sets `math.max(max, 1)`, and is disabled when max is 0.
- `quantityText` is written only by the box, the three buttons and `Hub.OpenRecipe`. A refresh never changes it.

### Craft

- `UI/Batch/Countdown.lua` exposes `startCraft` as `Batch.CraftRecipe(recipeID, count, name)`. It must run directly in the click handler.
- The click recomputes the action first, so a stale button never crafts more than the bags cover.
- `busy` = `Batch.state.countdown ~= nil or Recipes.IsCasting()`.
- `updateCountdown` also calls `Hub.RefreshRecipe()`, so the button follows a stack without waiting for the ticker.
- `onCooldown` and `missing` are read only while the profession is open.
- Counting toward a batch and the craft log need nothing new: both follow the cast event by recipe ID (`Main/CraftEvents.lua`).

### Open profession

- Kind `"open"` hides the Craft button and shows a themed button in its place.
- `Rail.lua` exposes `openingSpell` as `internal.openingSpell(professionID, name)`. `canOpen` = it returned a spell.
- The button carries `data = { spell = spell }` and joins the list `internal.castingEntries()` returns while the pane is open, visible and enabled. `RailSecure.lua` then lays a secure button over it.
- Call `internal.placeSecure()` when the button's spell or visibility changes and after any width change. Not on every refresh: it hides and shows the buttons under the mouse.
- In combat it is greyed out, since `Action` disables it and `RailSecure` hides its buttons.
- An insecure click, if one lands, prints the same line as the rail's.

### Search AH

- Shown only while `Hub.state.atAuctionHouse`. Disabled when `Pane.SearchItems` has nothing with a loaded name.
- Names come from `Blizzard.ItemName`; an item with no name yet is skipped. Then `Auctionator.Search`.
- On false it prints "Auctionator could not search. Is the auction house open?".
- Auctionator switches to its Shopping tab. That is expected.

## Width

`UI/Hub/Frame.lua`. `needed` = rail width + content minimum + pane width + the 10 of padding `Hub.MinWidth` adds.

- `internal.widened` holds the `widened` value from `Core/Pane.lua`.
- `Hub.SetPane(true)`: `newWidth, internal.widened = Pane.Widen(frame width, needed, screen width, internal.widened)`. If the width changes, pin the hub first, then set it. This one helper does every widening while the pane is open.
- To pin: read `GetLeft()` and `GetTop()`, clear the points, and anchor `TOPLEFT` to `UIParent` `BOTTOMLEFT` there. `anchor()` will not do: a hub that was never moved is centered, and would grow both ways. Pinning saves nothing.
- While the pane is open, the resize minimum width is `needed`, capped at the screen, so the pane never vanishes mid-resize.
- `Hub.SetPane(false)`: set `Pane.CloseWidth(...)`, clear `internal.widened`, put the normal minimum back, then `anchor()`. A hub that was never moved is centered again.
- Opening another recipe with the pane open changes no width.
- `savePlacement` saves `Pane.SavedWidth(width, internal.widened)`, snapped. The hub on screen keeps its live width, snapped: today's `frame:SetSize(saved.width, ...)` would shrink it on the first drag.
- A manual resize needs no extra handling: `Core/Pane.lua` ignores a `widened` whose `at` no longer matches.
- Toggling the rail with the pane open calls `Pane.Widen` again with the new `needed`. That covers both cases: already widened, or widened only now because of the rail.
- `setRailExpanded` must skip its own widening (`SetWidth(limits.minWidth)` and `savePlacement`) while the pane is open. Running it first would look like a manual resize and lose the player's width.
- If the screen is narrower than `needed`, show the pane anyway and let the list go below its minimum. `Hub.Split` gains an optional sixth argument `force` for this. Without it nothing changes.

## Opening, keeping and closing

| Event | Pane |
| --- | --- |
| Row click in Craft today, All recipes or Queue | Opens on that recipe. A part row in Queue opens the part's recipe. |
| Its close button | Closes. The hub stays. |
| Hub hides for any reason but Alt-Z | Closes, so the width is restored before the next show. |
| `Hub.Show` or a rail click selects an entry | Closes if `Pane.KeepOnLand` is false. |
| Tab change | Stays. |
| "Blizzard view" | `Hub.SwitchToBlizzard` reads the pane's recipe first, since hiding the hub clears it. After switching it calls `Panel.SelectRecipe(recipeID, name)` if that profession is `Hub.OpenProfession()`. |

`Panel.SetResults` calls `Hub.RepriceRecipe()`. `Hub.RefreshRecipe()` is called from the ticker, `BAG_UPDATE_DELAYED`, `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `AUCTION_HOUSE_SHOW`, `AUCTION_HOUSE_CLOSED`, `Hub.CombatStarted`, `Hub.CombatEnded` and `updateCountdown`.

Row clicks:

- `internal.openRecipe(result)` in `UI/Panel/Recipe.lua` becomes `Hub.OpenRecipe(result.recipe)`. `selectRecipe` moves from `Panel.internal` to `Panel.SelectRecipe`, for the hub. The "open X to see" chat line goes.
- `onQueueRowClick(item, part)` in `UI/Panel/Build.lua` opens the item's `recipeID`, `name` and `icon`, or the part's `recipeID` with `Style.ItemName(part.itemID)` and no icon. Both use the item's profession. The "Open X first." chat line goes.
- Tracker rows still open the hub on Queue.

## Files

| File | Change |
| --- | --- |
| `Core/Pane.lua`, `spec/pane_spec.lua` | New |
| `Core/Queue.lua`, `Core/Hub.lua`, `Core/Manifest.xml` | `Queue.CoverFrom`; `force` on `Hub.Split`; manifest line |
| `Integrations/Auctionator/Forever/API.lua`, `Integrations/Init.lua`, `spec/integrations/contracts.lua`, `spec/integrations/auctionator_spec.lua` | `Search` |
| `UI/Hub/Pane.lua`, `UI/Hub/Manifest.xml` | New; manifest line |
| `UI/Hub/Frame.lua`, `Rail.lua`, `RailSecure.lua`, `Takeover.lua`, `OpenClose.lua` | Width, open button, keep or close |
| `UI/Panel/Recipe.lua`, `Build.lua`, `Render.lua` | Row clicks, redraw |
| `UI/Batch/Countdown.lua` | `Batch.CraftRecipe`, redraw |
| `Main/Handlers.lua`, `Main/CraftEvents.lua` | Redraw calls |
| `README.md`, `CHANGELOG.md`, `CONTEXT.md`, `docs/addons/auctionator.md` | Docs |

## Tests

`spec/pane_spec.lua`:

1. Max is the lowest number of crafts any one reagent covers, and 0 when one is missing.
2. Max is 0 for a recipe with no reagents listed.
3. Max is 1 for a cooldown recipe with bags for more.
4. Quantity reads "12" as 12, and "", "0" and "abc" as 1.
5. Craft makes the typed number when the bags cover it, and only what they cover when they do not.
6. A closed profession offers to open it, even with reagents missing.
7. Opening is disabled in combat, and when no spell is known. `enabled` is exactly `false`, not nil.
8. A running craft disables the button.
9. Missing reagents, a cooldown and a missing Anvil each disable the button and say why, in that order when several apply.
10. Need scales with the quantity; the have number does not.
11. Bank stock is shown apart from the bags and does not count as enough.
12. An unknown reagent price leaves cost, profit and margin nil, not 0.
13. An unknown sale price leaves profit and margin nil and still gives the cost.
14. The search holds the output first, then the reagents with their needed quantity.
15. A reagent a vendor sells is left out, even when the auction house is cheaper. The fixture's reagent has `source = "auction"` and a vendor price. An output with a vendor price is still searched.
16. An item that is both output and reagent is searched once.
17. Landing on another profession drops the recipe. Its own profession, All professions and Queue keep it.
18. Opening widens a narrow hub to exactly what is needed, leaves a wide one alone, and never passes the screen width.
19. The width to save is the player's own while widened, and the real one after a manual resize.
20. Closing restores the earlier width, also when snapping moved the hub by under 1, but keeps a width the player set meanwhile.
21. Widening twice, as when the rail expands with the pane open, still restores the first width. Widening only on the second call restores the width from just before it.
22. Closing never goes below the current minimum width.

`spec/hub_spec.lua`:

23. `Split` with `force` shows the pane when the content falls under its minimum. Without it the pane stays closed.

`spec/integrations/auctionator_spec.lua`, besides the contract:

24. `Search` sends exact terms with their quantities and returns true.
25. `Search` returns false for an empty list and does not call Auctionator.

The contract's `throwing` scenario covers Auctionator failing.

## Implementation order

The addon loads and works after every step. The owner's game reads this folder live.

1. `Core/Pane.lua`, `Queue.CoverFrom` and `Hub.Split`, driven by tests 1 to 23.
2. `Auctionator.Search` with its contract and tests 24 and 25.
3. `UI/Hub/Pane.lua`, the width code, `Batch.CraftRecipe`, the row clicks and the redraw calls, as one step.
4. Docs.

Run `luacheck Core Data Integrations UI Main spec` and `busted` after each step. Do not commit unless the owner asks.

## What the owner checks in-game

Run `/console scriptErrors 1` first.

- [ ] Clicking a recipe on Craft today and All recipes opens the pane. Blizzard's window stays away.
- [ ] At the default size the hub widens, and closing the pane puts it back. A manual resize in between is kept.
- [ ] With the pane open, drag the hub: it keeps its size. `/reload`: it is back at the old width.
- [ ] Expand the rail with the pane open, then close the pane: the width is right again.
- [ ] A recipe that needs an anvil reads "Needs Anvil", and changes within a second of walking up to one.
- [ ] Craft from the pane makes the right number with no "blocked" error, and have/need updates.
- [ ] Typing 3 with reagents for 2 reads "Craft 2".
- [ ] At the AH, Search AH fills Auctionator's Shopping tab, and cost and profit update a moment later. The `Marginator` list is untouched.
- [ ] With the AH closed, Search AH is hidden.
- [ ] On All professions, "Open Cooking" opens Cooking with one click, the recipe stays, and Craft appears.
- [ ] "Open Cooking" still clicks in the right place after dragging the hub and after expanding the rail.
- [ ] Crafting a queued recipe from the pane counts toward the batch.
- [ ] A Queue row of a closed profession shows numbers.
- [ ] ESC in the quantity box leaves the hub open. ESC again closes it.
- [ ] In combat, "Open Cooking" is greyed out and nothing errors.
- [ ] "Blizzard view" with a recipe open selects it there.

## Assumptions

- The search covers direct reagents only. A crafted reagent's own materials keep their last scanned price.
- Pane width stays 200 at font 10, scaled. The buttons fit in two rows at that width.
