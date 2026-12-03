# Build queue: part rows, Craft next binding, craft timers

> Spec session: 2026-12-03
> Extends `docs/specs/2026-11-30-build-queue.md`. Reverses its "Queuing or auto-crafting parts" non-goal, with the owner's approval.

## Summary

- Parts (intermediate reagents the frozen plan says to craft) show as indented sub-rows under their queue item, each with its own Craft button.
- Craft next crafts the deepest craftable part first and gets a key binding, so spamming one key walks the whole queue. This is Marginator's "craft all".
- Rows show time left, the summary shows the queue total, and a live countdown runs for the stack just started.

## Key Decisions

| Decision | Why |
| --- | --- |
| Part rows are derived from the frozen plan each refresh, never saved | No new saved state; rows shrink by themselves as parts are crafted or bought. |
| Owned parts are shared out across items in queue order | Matches `Queue.Requirements`, so rows add up to the real crafts needed. |
| Nested parts indent by depth (tree), listed pre-order | Shows what feeds what. |
| Craft next: within the first item that has anything craftable, the deepest craftable part, else the item | Spamming one key crafts in the right order. |
| Craft next does nothing while a stack is running | Spamming the key mid-stack must not restart or cancel the stack. |
| "Craft all" is a key binding on Craft next, not one click | `CraftRecipe` needs a hardware event per call; TSM does the same (`/click TSMCraftingBtn` macro). |
| Key binding through `Bindings.xml`, not a `/click` macro | Native Key Bindings menu, no macro slot. Format verified against FarmHud and TSM on Forever. |
| Timers: per row, queue total, live countdown | The countdown answers "how long until I look again". |
| `PartsSignature` includes crafts, so each part craft rebuilds the list | Rows hold node tables, which are replaced on every recompute. A rebuild happens only when parts change, not on every refresh. |
| An unknown cast time shows `?`, never 0 | Missing data is never zero (AGENTS.md). An instant cast (castTime 0) is a real 0. |

## Terms Clarified

- **Part row**: an indented, derived row for one part node under a queue item. It is not a queue item and has no target or made count.
  _Avoid_: "sub-item", "sub-queue".
- **Countdown**: the live time left for the stack the player just started with one Craft click or key press.
  _Avoid_: "timer" alone (ambiguous with row times).
- **Stack**: the `n` crafts of one recipe started by one `CraftRecipe(recipeID, n)` call.

## Test Cases

`spec/queue_spec.lua`:

- PartsByItem lists a direct part at depth 1 and its own part at depth 2, parent before child
- PartsByItem sets each node's reagents to the part recipe's frozen reagents
- PartsByItem crafts per item ID, summed over all items, equal `Requirements` parts crafts. Fixture: two items share a part with some of it owned, and one item reaches a part two ways.
- PartsByItem gives owned parts to the earlier item first
- PartsByItem leaves out an item whose parts are all owned
- PartsByItem leaves out a ready item whose plan has a part with none owned
- PartsByItem rounds part crafts up by yield
- PartsByItem gives two nodes when two reagents of one item both need the same part
- PartCraftableNow is the minimum over the part's reagents of bags / quantity, capped at the node's crafts
- PartCraftableNow returns the node's crafts for a part with no reagents
- PartCraftableNow on a real PartsByItem node is capped by a bag shortfall of the part's reagent
- Guard, not a red-green step: existing CraftableNow tests stay green after the shared-helper refactor
- NextCraft returns the deepest part whose kind is `craft`, ahead of its parent item
- NextCraft breaks a depth tie by list order
- NextCraft skips parts and items whose kind is not `craft` (cooldown, blocked, closed, waiting)
- NextCraft returns the item with a nil node when none of its parts is `craft`
- NextCraft moves to the next item when the first has nothing `craft`
- NextCraft returns nil when nothing is `craft`
- NextCraft never returns a ready item, even when the stub `kindOf` says `craft` for it
- PartsSignature is equal for equal inputs and changes when a node's crafts change or a node appears or disappears

`spec/crafttime_spec.lua`:

- ItemTime is cast x remaining crafts plus cast x crafts for each part node
- ItemTime treats a cast time of 0 as 0, not unknown
- ItemTime returns nil when the item's or any part's cast time is nil
- NodeTime is cast x crafts, and nil for a nil cast time
- TotalTime sums ItemTime over active items, returns 0 for no active items, nil if any is nil
- Start returns nil for a nil cast time or a count below 1
- Start sets endsAt to now + count x cast
- Step on a matching recipe drops one craft and sets endsAt to now + (new left) x cast
- Step ignores a different recipe ID and returns cd unchanged
- Step returns nil after the last craft, and returns nil for a nil cd
- Left never goes below 0
- IsStale is false until now passes endsAt + 3000, then true
- Format renders 0 as `0:00`, 42000 as `0:42`, 725000 as `12:05`, 3723000 as `1:02:03`, 41001 as `0:42` (rounds up), nil as `?`

## Implementation Plan

### Approach

1. `Core/Queue.lua`: `PartsByItem`, `PartCraftableNow`, `NextCraft`, `PartsSignature`, tests first.
2. New `Core/CraftTime.lua`, tests first. Add it to `CORE_FILES` in `spec/helper.lua` and to `Marginator.toc`, both right after `Core/Queue.lua`.
3. `Data/Recipes.lua` cast time; `Main.lua` events, global, binding strings; new `Bindings.xml`.
4. `UI/QueueWindow.lua`: part rows, Time column, countdown line, Craft next through `NextCraft`.
5. Docs: README, CHANGELOG, build queue spec non-goals and manual checks.

### Data shapes

```lua
-- PartNode: one part to craft for one queue item. Derived, never saved.
{ itemID = number, recipeID = number, yield = number,
  crafts = number,            -- crafts still needed, after owned stock
  depth = number,             -- 1 = direct reagent of the item
  reagents = ReagentPlan[] }  -- the part recipe's frozen reagents (reagent.recipe.reagents)

-- PartsByItem result: keyed by the queue item's recipeID.
{ [recipeID] = PartNode[] }   -- pre-order: a node, then its own parts. Missing key = no parts.

-- Countdown: live state for one started stack. Held in a UI local, never saved.
{ recipeID = number, left = number, castMs = number, endsAt = number }  -- times in ms
```

### Contracts: `Core/Queue.lua`

- `Queue.PartsByItem(queue, getOwned) -> byItem`
  - Walk `queue.items` in order with one shared `stock` table, exactly like `Queue.Requirements`.
  - Implement by giving the existing local `expand` two optional arguments, a `nodes` list and a `depth`. When `crafts > 0`, append the node (with `reagents = reagent.recipe.reagents`) before recursing into sub-reagents at `depth + 1`.
  - No merging: each reagent path that needs a part makes its own node.
  - `Requirements` and `ItemRequirements` keep their outputs unchanged.
  - Items with no nodes and ready items get no key.
- `Queue.PartCraftableNow(node, getInBags) -> number`
  - Extract a local `coverFrom(reagents, limit, getInBags)` from `CraftableNow`. `CraftableNow` becomes `coverFrom(item.reagents, Remaining(item), getInBags)`.
  - `PartCraftableNow` is `coverFrom(node.reagents, node.crafts, getInBags)`.
- `Queue.NextCraft(queue, byItem, kindOf) -> item, node` or nil
  - `kindOf(item, node)` returns a state kind string; `node` is nil when asking about the item itself.
  - For each item in `queue.items` order, skipping ready items: among `byItem[item.recipeID]` nodes with kind `craft`, return the one with the greatest `depth`, first in list on ties. Otherwise, if `kindOf(item, nil) == "craft"`, return `item, nil`. Otherwise continue.
  - Returns nil when nothing qualifies.
- `Queue.PartsSignature(queue, byItem) -> string`
  - Leaves out `depth`, which the frozen plan fixes for each path.
  - Concatenates `recipeID:itemID:crafts` for every node of every item, in queue and list order, separated by `,`.

### Contracts: `Core/CraftTime.lua` (new, `ns.CraftTime`)

`getCastTime(recipeID)` returns ms or nil. `now` is ms. `CraftTime.STALE_MS = 3000`.

| Function | Returns |
| --- | --- |
| `NodeTime(node, getCastTime)` | `cast(node.recipeID) * node.crafts`, or nil if the cast is nil |
| `ItemTime(item, nodes, getCastTime)` | `cast(item.recipeID) * Queue.Remaining(item)` plus `NodeTime` of each node; nil if any cast is nil. `nodes` may be nil. |
| `TotalTime(queue, byItem, getCastTime)` | Sum of `ItemTime` over items not ready, with `byItem[item.recipeID]`; 0 if none; nil if any is nil |
| `Start(recipeID, count, castMs, now)` | `{ recipeID, left = count, castMs, endsAt = now + count * castMs }`, or nil when `castMs` is nil or `count < 1` |
| `Step(cd, recipeID, now)` | nil for nil `cd`; `cd` unchanged if the ID differs; else `cd.left = cd.left - 1`, then nil if `cd.left == 0`, else `cd.endsAt = now + cd.left * cd.castMs` and `cd` |
| `Left(cd, now)` | `math.max(0, cd.endsAt - now)` |
| `IsStale(cd, now)` | `now > cd.endsAt + STALE_MS`. Safety net for a missed event. |
| `Format(ms)` | `?` for nil; seconds = `math.ceil(ms / 1000)`; `m:ss` under an hour, `h:mm:ss` from an hour |

### Contracts: `Data/Recipes.lua`

- `Recipes.CastTime(recipeID) -> ms or nil`: guarded `C_Spell and C_Spell.GetSpellInfo`, return `info.castTime` or nil. Same call TSM uses (`LibTSMWoW/Source/API/Spell.lua`).
- `Recipes.IsCasting() -> boolean`: `UnitCastingInfo and UnitCastingInfo("player") ~= nil`. Add `UnitCastingInfo` to `.luacheckrc` `read_globals`.

### Wiring: `Main.lua`, `Bindings.xml`, `.toc`

- `Bindings.xml` at the repo root (the client loads it automatically; not listed in the `.toc`):
  ```xml
  <Bindings>
    <Binding name="MARGINATOR_CRAFT_NEXT" header="MARGINATOR" category="ADDONS">
      Marginator_CraftNext()
    </Binding>
  </Bindings>
  ```
- `Main.lua`: set globals `BINDING_HEADER_MARGINATOR = "Marginator"` and `BINDING_NAME_MARGINATOR_CRAFT_NEXT = "Craft next (build queue)"`. Define global `function Marginator_CraftNext() ns.QueueWindow.CraftNext() end`. Add all three to `.luacheckrc` `globals` (written, not read-only).
- `UNIT_SPELLCAST_SUCCEEDED`: call `ns.QueueWindow.OnCraftSucceeded(spellID)` right after the `unit ~= "player"` guard, before the queue lookup and outside the `RecordCraft` branch. Part recipes are not queue items, so `RecordCraft` returns false for them.
- Register `UNIT_SPELLCAST_INTERRUPTED` and `UNIT_SPELLCAST_FAILED` through the existing pcall pattern (unit event, falling back to plain), player only. Both call `ns.QueueWindow.OnCraftStopped(spellID)`.
- `Marginator.toc`: add `Core/CraftTime.lua` after `Core/Queue.lua` (step 2). `.pkgmeta` needs no change; `Bindings.xml` ships by default.

### UI: `UI/QueueWindow.lua`

Row data:
- Every row keeps `row.item` as the queue item. A part row also sets `row.part = node`; item rows and dividers set `row.part = nil`.
- Elements: after each active item, append `{ part = node, item = item }` for each node in `byItem[item.recipeID]`. Ready items get no part rows. `initRow` checks `element.part` to tell a part row from an item element.
- `byItem` comes from `ns.Queue.PartsByItem(queue, ns.Cart.Owned)`. Bag counts come from `ns.Cart.InBags`.
- `Rebuild` and `Refresh` each recompute it and store it in a file-local `currentByItem`, which `updateRow`, `updatePartRow` and tooltips read.
- `CraftNext` never reads `currentByItem`. It recomputes `byItem` on every press, because `Refresh` skips work while the window is hidden and the cache can be stale.
- With no queue, `currentByItem = {}` and `partSignature = ""`.

Part rows:
- `updateRow` branches on `row.part` into `updatePartRow`. `Refresh`'s `ForEachFrame(updateRow)` then covers both.
- Name is `Style.ItemName(node.itemID)`, indented with `row.Name:SetPoint("LEFT", row, "LEFT", 2 + node.depth * Style.Scaled(12, fontSize), 0)`. Reset to `2` for item rows. Grey-white like an active item.
- Count shows `node.crafts`. Plus, Minus and Remove are hidden.
- Part state, from a local `partStateOf(item, node)` returning kind, text, craftCount, detail (same shape as `stateOf`):
  1. `PartCraftableNow < 1`: kind `waiting`, text `need reagents`, grey.
  2. Profession not open (parent's `professionID`): kind `closed`, text `open <parent professionName>`. Parts always come from the parent's profession, since `ctx.recipesByOutput` only covers the open window.
  3. `IsOnCooldown(node.recipeID)`: kind `cooldown`, text `cooldown`. `UnmetRequirement(node.recipeID)`: kind `blocked`, text `not here`, with the missing requirement as detail.
  4. Otherwise kind `craft`, text `Craft <n>`, n = `PartCraftableNow`.
- State click: a part row crafts the part; an item row crafts the item. Both go through one local `startCraft(recipeID, n, name)`.
- Row click on a part row: `pcall(C_TradeSkillUI.OpenRecipe, node.recipeID)` under the same profession-open check as items.
- Tooltip on a part row: the part's name, then `For <parent name>`, then `<crafts> crafts needed`, then one `Style.StatLine` per `node.reagents` entry: left `<quantity * crafts> <ItemName>`, right `<InBags> in bags`, white when short and grey when covered.
- Item state is unchanged, including `make parts`.

Time column:
- New `row.Time` text, `BASE_TIME_WIDTH = 40`. Right-to-left layout becomes: Remove, State, Time, Plus, Count, Minus. `BASE_WIDTH` grows from 460 to 500.
- An item row shows `Format(ItemTime(item, byItem[item.recipeID], ns.Recipes.CastTime))`; a part row shows `Format(NodeTime(node, ns.Recipes.CastTime))`. Blank on ready rows and dividers.

Summary and countdown:
- Summary line: append `, ~<Format(TotalTime)> of crafting` while there are active items.
- New `frame.Countdown` text line under `frame.Summary`, `fontSize + 6` tall, always reserved. The ScrollBox's `TOPLEFT` anchors to `frame.Countdown`'s bottom instead of `frame.Summary`. `BASE_HEIGHT` grows by `fontSize + 6` worth (330 to 346).
- The line reads `Crafting <name>: <Format(Left)> left` while `countdown` is set, and is empty otherwise.
- `startCraft(recipeID, n, name)`:
  - Returns false without crafting while `countdown` is set or `ns.Recipes.IsCasting()` is true.
  - Calls `C_TradeSkillUI.CraftRecipe(recipeID, n)`, then `countdown = CraftTime.Start(recipeID, n, ns.Recipes.CastTime(recipeID), GetTime() * 1000)`, remembers `name`, and starts a 1s `C_Timer.NewTicker` if `countdown` is set.
- The ticker updates `frame.Countdown`. It clears `countdown` and cancels itself when `CraftTime.IsStale` is true, or when `ns.Recipes.IsCasting()` is false on two ticks in a row (a stack has no gap that long, so the stack ended or never ran).
- `QueueWindow.OnCraftSucceeded(id)`: `countdown = CraftTime.Step(countdown, id, GetTime() * 1000)`. When it becomes nil, cancel the ticker and blank the line.
- `QueueWindow.OnCraftStopped(id)`: when `countdown` is set, `id == countdown.recipeID` and `ns.Recipes.IsCasting()` is false, clear it, cancel the ticker and blank the line.

Rebuild trigger:
- A file-local `partSignature`. `Rebuild` computes `PartsSignature` and stores it in `partSignature` before it sets the data provider.
- `Refresh` computes `PartsSignature`. When it differs from `partSignature`, it calls `Rebuild` and returns. `Rebuild` stored the new value first, so its own `Refresh` call matches and cannot loop.

Craft next:
- `QueueWindow.CraftNext()` replaces the local `craftNext`; the button and the binding both call it. `Init` builds the frame at `ADDON_LOADED`, so it exists; skip UI updates when the frame is hidden, as `Refresh` already does.
- Returns at once, silently, when `countdown` is set or `ns.Recipes.IsCasting()` is true.
- Otherwise `ns.Queue.NextCraft(queue, byItem, kindOf)`, where `kindOf(item, node)` returns `partStateOf(item, node)` for a node and `stateOf(item)` for nil. On a hit, `startCraft` with the part or the item and print `crafting <name>.`.
- On no hit, keep today's waiting messages. Change each `waiting` entry to `{ name = ..., professionName = ..., detail = ... }` (part name or item name; the parent item's `professionName`), and update the message code to read those fields.
- Fill `waiting` per item in queue order: its part rows first, in list order, then the item. The first entry for each kind wins, as today. Parts in kind `waiting` land in `waiting.waiting`, which has no message, so they fall through to "nothing can be crafted yet". Intended.

### Files to touch

- `Core/Queue.lua`, `Core/CraftTime.lua` (new), `spec/queue_spec.lua`, `spec/crafttime_spec.lua` (new), `spec/helper.lua`
- `Data/Recipes.lua`, `Main.lua`, `Bindings.xml` (new), `.luacheckrc`, `Marginator.toc`
- `UI/QueueWindow.lua`
- `README.md`, `CHANGELOG.md`, `docs/specs/2026-11-30-build-queue.md` (strike the parts non-goal, point here)

### How to verify

- `luacheck Core Data UI Main.lua spec` and `busted` pass in WSL.
- Manual in-game checks for the owner:
  - an item needing a craftable part shows an indented part row with a crafts count
  - a part of a part sits one indent deeper
  - crafting the part shrinks or removes its row within a few seconds, with no `/reload`
  - Craft next crafts the deepest part first, then the parent
  - Key Bindings > AddOns > Marginator lists "Craft next (build queue)", and the bound key crafts like the button
  - the key works with the queue window closed
  - spamming the key mid-stack neither restarts nor cancels the stack, and the next press after it ends crafts the next row
  - row times and the summary total roughly match real cast times
  - the countdown ticks down, drops per finished craft, and clears when the stack ends
  - moving to interrupt a stack clears the countdown
  - casting a different spell that fails (e.g. out of range) does not clear a running countdown
  - an instant-cast recipe shows `0:00`, not `?`

### Assumptions

- Instant casts report `castTime` 0 on Forever. If they report nil, they show `?`; acceptable.
- If `CraftRecipe(id, n)` actually crafts one (unconfirmed, see AGENTS.md), the countdown starts too long, and the two-idle-ticks rule clears it within about 2s of the single craft ending, so Craft next is not locked out. Not worth more special-casing.
- Crafts started from Blizzard's own Create button do not start a countdown.
- `PartCraftableNow` reads bags per node, so a part can show a count that uses reagents a parent or sibling also needs. Accepted; the next refresh corrects it.
- With an unknown cast time there is no countdown, so the mid-stack guard rests on `IsCasting()` alone. A press in the instant between two crafts of a stack can start the next row early. Accepted.
