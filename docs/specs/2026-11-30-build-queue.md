<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Build queue

> Spec session -- 2026-11-30
> Issue: none

## Summary

The build queue is a standalone window that holds a frozen batch of recipes for one character and tracks each recipe through buying, banking and crafting until it is ready to list. The "Craft today" tab stops doing that work and only recommends what to make.

## Key Decisions

| Decision | Choice | Rationale |
| --- | --- | --- |
| What starts a batch | A "Start batch" button on Craft today | Explicit, so a rescan cannot change a batch in progress. |
| Editing | Change amounts and remove rows | Suggested amounts are mostly the cap; adding recipes waits. |
| Counting crafts | Count each successful cast of a queued recipe | Exact, and survives selling or mailing the items. |
| Craft today | Stripped back to recommending | One place per job; two views of errands can disagree. |
| Ownership | One queue per character | Bags, bank and mailbox are per character. |
| Finished rows | Move to a "Ready to list" section | The window becomes the posting checklist. |
| Ending a batch | Clear by hand; replacing a batch with work left asks first | Unfinished work never disappears without a prompt. |
| Window | Its own frame, not a tab | Errands happen at the auction house, vendor and bank, with the profession window closed. |
| Frozen plan | Reagent sources are fixed at batch start | A price change must not rewrite the shopping list mid-batch. |
| Empty queue | A queue with no items is deleted | The window then has two states only: no batch, or a batch with items. |
| Shared UI helpers | Moved to `UI/Style.lua` | The queue window needs the panel's private helpers; copying them would fork them. |

## Terms Clarified

- **Pick**: one recommendation on Craft today, built by `Core/Picks.lua`.
- **Queue**: the saved batch for one character. At most one per character. It always has at least one item.
- **Item**: one recipe in a queue, with a target amount and a made count.
  _Avoid_: "row" for the data; a row is the UI for an item.
- **Target**: how many crafts an item should reach. Stored as `quantity`.
- **Made**: successful crafts counted since the batch started.
- **Remaining**: target minus made.
- **Plan**: an item's frozen reagent tree, with each reagent's source decided at batch start.
- **Part**: an intermediate reagent the plan says to craft, not buy.
- **Errand**: something to fetch for the remaining crafts: buy at the auction house, buy from a vendor, or withdraw from the bank.
- **Ready to list**: an item whose made count has reached its target. The UI says "ready" for this and nothing else.
  _Avoid_: "done"; and "ready" for "craftable", which the UI calls "can be crafted".

## Test Cases

Unit tests (busted, `spec/queue_spec.lua`):

- builds one item per pick, with target from the pick and made at zero
- uses a target of one for a pick with no quantity
- copies cost and profit per craft from the pick
- shares no tables with the picks: mutating a pick's recipe afterwards changes nothing in the queue
- freezes a reagent's source as vendor, auction or craft at batch start
- keeps a craft-sourced reagent as craft after the context's prices change
- does not freeze a reagent as craft through a recipe cycle
- finds an item and its index, and returns nil for a recipe that is not queued
- records a craft for a queued recipe and returns true
- ignores a craft of a recipe that is not queued and returns false
- ignores a craft once made equals target and returns false
- marks an item ready when made reaches target
- raises and lowers a target with SetQuantity
- clamps a target to at least 1 and at most 200
- clamps a target to no lower than made, which makes the item ready
- clamps a cooldown item's target to 1
- returns false from SetQuantity and Remove for a recipe that is not queued
- removes an item and keeps the order of the rest
- splits items into active and ready, each in queue order
- lists reagents for remaining crafts only
- lists nothing for a ready item
- expands a part into its own reagents, rounding sub-crafts up by yield
- reports each part with the number of crafts it needs
- subtracts parts already owned before expanding them
- lists the owned parts it used as a requirement, so a bank withdrawal can find them
- does not let two items claim the same owned parts
- treats a nil owned count as zero
- treats nothing as owned when Requirements is called without getOwned
- gives ItemRequirements its own stock: two calls for two items can each claim the same owned parts
- adds up a reagent that is both a direct reagent and reached through a part
- adds up a reagent shared by several items
- shrinks the requirements after a recorded craft and after a lowered target
- counts crafts the bags cover from direct reagents, capped at remaining
- returns remaining from CraftableNow for an item with no reagents
- totals planned spend and profit, made and target crafts, and ready and total items
- survives a save and load: a deep copy through plain tables is equal

Manual in-game checks:

- Start batch opens the queue window with the Craft today picks
- a rescan or `/reload` leaves the queue's recipes and amounts unchanged
- crafting through Blizzard's Create button raises the made count
- a x5 craft raises the count by five
- the made count survives `/reload`
- the window stays open and correct with the profession window closed
- closing with Escape keeps the window closed after `/reload`
- Clear leaves an open window reading "No batch", with no Lua error
- Shop creates the Auctionator list with remaining quantities
- Withdraw at the bank moves the listed reagents to the bags
- `Craft <n>` crafts n, not one; if it crafts one, repeated clicks finish the row
- Craft next starts a craft, and skips a "not here" row
- with a different profession open, a row reads `open <profession>`
- with the same profession closed and reopened, the row offers Craft again
- a window left open reappears after `/reload`
- hiding the UI with Alt+Z and showing it again leaves the window open, including after `/reload`
- `/marginator queue` toggles the window
- an alt sees "No batch", or its own queue

## Implementation Plan

### What we're building

A per-character build queue in its own movable window, fed by a Start batch button on Craft today. Queue logic is pure Lua with unit tests; the window is checked in-game.

### Non-goals

- Adding recipes that are not Craft today picks.
- ~~Queuing or auto-crafting parts. A "make parts" state names them; the player crafts them in the profession window.~~ Reversed with the owner's approval: see `docs/specs/2026-12-03-queue-parts-and-timers.md`.
- Detecting that items were posted. Ready rows clear by hand.
- More than one queue per character, or sharing a queue across characters.
- Crafting several recipes from one click. The game needs a hardware event per craft call.
- Pruning queues of renamed or deleted characters.

### Approach

1. Write `Core/Queue.lua` and `spec/queue_spec.lua`, tests first.
2. Remove the inventory-guess functions from `Core/Shopping.lua` and their tests.
3. Extract `UI/Style.lua` from `UI/Panel.lua` with no behaviour change.
4. Add the saved queue, the event dispatch and the slash command in `Main.lua`, and build `UI/QueueWindow.lua`.
5. Strip `UI/Panel.lua` back and add Start batch.

### Data shapes

```lua
-- ReagentPlan: one reagent of a recipe, with its source frozen.
{ itemID = number, quantity = number,           -- per craft of the parent
  source = "vendor"|"auction"|"craft",
  recipe = { id = number, yield = number,        -- only when source == "craft"
             reagents = ReagentPlan[] } }

-- Item
{ recipeID = number, name = string, icon = number|nil,
  outputItemID = number, yield = number,
  professionID = number|nil, professionName = string|nil,
  hasCooldown = boolean,
  quantity = number,                             -- target crafts
  made = number,
  costPerCraft = number, profitPerCraft = number,
  reagents = ReagentPlan[] }

-- Queue
{ version = 1, startedAt = number, items = Item[] }

-- Requirements: what the remaining crafts need, keyed by item.
{ [itemID] = { itemID = number, quantity = number, source = "vendor"|"auction" } }

-- Parts: intermediates still to craft, keyed by item.
{ [itemID] = { itemID = number, recipeID = number, crafts = number } }
```

- A queue holds numbers, strings, booleans and plain tables only, so it saves as is.

### `Core/Queue.lua` (new)

Pure. Starts with `local _, ns = ...` and attaches `ns.Queue`. Uses `ns.Profit.UnitCost` only inside `FromPicks`.

- `ns.Queue.VERSION = 1`
- `ns.Queue.MAX_QUANTITY = 200`

`ns.Queue.FromPicks(picks, ctx, now) -> Queue`

- One item per pick, in pick order.
- `quantity = pick.quantity or 1`, `made = 0`.
- `costPerCraft = pick.result.cost`, `profitPerCraft = pick.profit`.
- `recipeID` is `recipe.id`. `name`, `icon`, `outputItemID`, `yield`, `professionID` and `professionName` are copied from `pick.result.recipe`.
- `hasCooldown = recipe.hasCooldown == true`, so a missing field becomes `false`.
- `reagents = freeze(recipe.reagents, ctx, { [recipe.outputItemID] = true }, 1)`.
- `startedAt = now`, `version = ns.Queue.VERSION`.

`freeze(reagents, ctx, visited, depth) -> ReagentPlan[]`, a local function. For each reagent:

1. `_, source = ns.Profit.UnitCost(reagent.itemID, ctx, visited, depth)`. `UnitCost` already refuses cycles and depth past `ctx.maxDepth`, so it never returns `craft` for those.
2. When `source == "craft"`: `sub = ctx.recipesByOutput[reagent.itemID]`. Copy `visited`, add the item ID, and set `recipe = { id = sub.id, yield = sub.yield, reagents = freeze(sub.reagents, ctx, copy, depth + 1) }`.
3. Otherwise: `source` is `"vendor"` when `ctx.getVendorPrice(reagent.itemID) ~= nil`, else `"auction"`.
4. Emit `{ itemID, quantity, source, recipe }` as new tables.

Item helpers:

- `ns.Queue.Remaining(item)` returns `item.quantity - item.made`.
- `ns.Queue.IsReady(item)` returns `item.made >= item.quantity`.
- `ns.Queue.Find(queue, recipeID)` returns `item, index`, or `nil` when absent.

Mutations. Each takes a non-nil queue and changes it in place:

| Function | Effect | Returns |
| --- | --- | --- |
| `RecordCraft(queue, recipeID)` | Adds 1 to `made` when the item exists and is not ready | `true` when it added, else `false` |
| `SetQuantity(queue, recipeID, quantity)` | Sets `quantity` to the value clamped to `[math.max(1, item.made), limit]` | `true` when the item exists, else `false` |
| `Remove(queue, recipeID)` | Removes the item with `table.remove` | `true` when it removed, else `false` |

- `limit` is 1 for an item with `hasCooldown`, else `MAX_QUANTITY`. When `item.made` exceeds `limit`, the result is `item.made`.

Queries. Each takes a non-nil queue or item:

- `ns.Queue.Sections(queue) -> active, ready`: two new lists of items, each in queue order.
- `ns.Queue.Requirements(queue, getOwned) -> requirements, parts`.
- `ns.Queue.ItemRequirements(item, getOwned) -> requirements, parts`: the same for one item, with its own fresh stock.
- `ns.Queue.CraftableNow(item, getInBags) -> number`: the minimum over direct reagents of `math.floor((getInBags(itemID) or 0) / quantity)`, capped at `Remaining(item)`. An item with no reagents returns `Remaining(item)`.
- `ns.Queue.Totals(queue) -> { spend, profit, made, target, readyItems, totalItems }`. `spend` and `profit` sum `costPerCraft * quantity` and `profitPerCraft * quantity`. `made` and `target` sum crafts.

Expansion rule for `Requirements` and `ItemRequirements`:

- `getOwned(itemID)` returns how many the player has, bank included. It is optional; without it, nothing is owned.
- A `stock` table, local to one call, holds the owned count of each part. It is filled with `getOwned(itemID) or 0` the first time a part is seen.
- Items are walked in queue order. A ready item adds nothing.
- Top level: for each plan reagent, expand `count = reagent.quantity * Remaining(item)`.
- A `vendor` or `auction` reagent adds `count` to `requirements[itemID]`, creating it with that source.
- A `craft` reagent is a part:
  1. `used = math.min(count, stock[itemID])`; subtract `used` from `stock[itemID]`.
  2. When `used > 0`, add `used` to `requirements[itemID]`, creating it with source `"auction"`. The part is then a reagent the player already holds, so `ns.Shopping.ToBuy` reports it as owned and, when it sits in the bank, as a withdrawal.
  3. `need = count - used`. When `need` is 0, stop.
  4. `crafts = math.ceil(need / recipe.yield)`; add `crafts` to `parts[itemID]`, creating it with `recipe.id`.
  5. Expand each sub-reagent with `count = sub.quantity * crafts`.
- Because `stock` is shared across the call, two items cannot both claim the same owned parts.
- Leaf reagents are not reduced by ownership here. `ns.Shopping.ToBuy` does that, as today.

### `Core/Shopping.lua`

- Remove `Requirements`, `CraftableNow`, `Progress` and `Pending`, and the local `expand` and `add`. `Core/Queue.lua` replaces them.
- Keep `ToBuy`, `State`, `BankWithdrawals` and `Totals` unchanged.
- In `spec/shopping_spec.lua`, delete the `Requirements`, `CraftableNow`, `Progress` and `Pending` blocks. The `Totals` block builds picks through `Picks.Evaluate` and stays.

### `spec/helper.lua`

- Add `"Core/Queue.lua"` to `CORE_FILES`.
- `helper.recipe` also sets `hasCooldown = false`.

### `Data/Recipes.lua`

- In `Recipes.Read`, call `C_TradeSkillUI.GetBaseProfessionInfo()` once when that function exists.
- A local `baseProfession()` returns `id, name` from that info: `id = info.parentProfessionID or info.professionID`, `name = info.parentProfessionName or info.professionName`. It returns nil when the function or the info is missing. Preferring the parent keeps the ID stable when the client reports a child skill line.
- `Recipes.Read` sets `professionID` and `professionName` from `baseProfession()` on every recipe returned.
- Add `Recipes.IsProfessionOpen(professionID) -> boolean`:
  1. False when `ProfessionsFrame` is nil or not shown.
  2. True when `professionID` is nil, or `baseProfession()` returns a nil ID.
  3. Otherwise true only when that ID equals the argument.
- Add `Recipes.IsOnCooldown(recipeID) -> boolean`:
  1. False when `C_TradeSkillUI.GetRecipeCooldown` is missing.
  2. `remaining, _, charges, maxCharges = C_TradeSkillUI.GetRecipeCooldown(recipeID)`.
  3. False when `remaining` is nil.
  4. False when `(maxCharges or 0) > 0` and `(charges or 0) > 0`: a charge is still available.
  5. Otherwise true.

### `Data/Cart.lua`

- Remove `Cart.OutputOwned` and the local `tsmQuantity`. Nothing else changes.

### `UI/Style.lua` (new)

Shared look and small helpers, moved out of `UI/Panel.lua` unchanged in behaviour. Attaches `ns.Style`. Loaded before both UI files.

| Member | Contract |
| --- | --- |
| `Style.COLORS` | table with `WHITE`, `GOLD`, `GREY`, `GOOD`, `BAD`, `WARNING`. Each is a positional array of three numbers, read as `color[1]`, `color[2]`, `color[3]`, with the values `UI/Panel.lua` uses today |
| `Style.DONE_ICON` | `"Interface\\RaidFrame\\ReadyCheck-Ready"` |
| `Style.FontSize()` | `MarginatorDB.fontSize or 14` |
| `Style.Scaled(value, fontSize)` | `math.floor(value * fontSize / 10 + 0.5)` |
| `Style.CreateText(parent, template, justify, fontSize)` | a font string from the template, resized to `fontSize`, justified, word wrap off |
| `Style.SetColor(fontString, color, dim)` | sets text colour, multiplying each channel by `dim`, which defaults to 1 |
| `Style.InlineIcon(texture, size)` | the inline texture escape for that icon at that size, with a trailing space, as `inlineIcon` in `UI/Panel.lua` builds it today |
| `Style.ItemName(itemID)` | `C_Item.GetItemNameByID(itemID)`, or `"item:" .. itemID` |
| `Style.Chat(message)` | prints the message with the gold `Marginator:` prefix |
| `Style.ApplyBackdrop(frame)` | the panel's backdrop table and `SetBackdropColor(0, 0, 0, 0.85)` |
| `Style.StyleRow(row)` | the faint white highlight and the `OnLeave` that hides `GameTooltip` |
| `Style.StatLine(label, value, color)` | `GameTooltip:AddDoubleLine` with a grey label; `color` defaults to `COLORS.WHITE` |
| `Style.NoteLine(text, color)` | `GameTooltip:AddLine` with wrapping |
| `Style.EntryDetail(entry)` | the right-hand text for one `Shopping.ToBuy` entry (see below) |

- `Style.EntryDetail(entry)` returns `detail, isSettled`. Parts: `<fromBank> in bank` when `fromBank > 0`; `buy <toBuy>`, plus ` (vendor)` for a vendor reagent, when `toBuy > 0`. Parts join with a comma. With no parts it returns `"in bags", true`.
- `UI/Panel.lua` replaces its local `scaled`, `createText`, `setColor`, `inlineIcon`, `itemName`, `statLine`, `noteLine`, `styleRow`, colour constants and backdrop with these. It passes `Panel.fontSize` where a font size is needed.
- `Panel.fontSize` is set from `ns.Style.FontSize()`. `BASE_FONT_SIZE`, `DEFAULT_FONT_SIZE` and `DONE_ICON` leave `UI/Panel.lua`.
- After the refactor, remove any local luacheck reports as unused. Do not silence the warning.
- `Main.lua` replaces its local `chat` with `ns.Style.Chat`.

### `Main.lua`

Saved state:

- `MarginatorDB.queues` is a table keyed by character, created empty in `initSavedVariables`.
- The key is `UnitName("player") .. "-" .. GetRealmName()`, computed on each call, not cached at load.
- `ns.GetQueue()` returns the current character's queue, or nil.
- `ns.GetQueue()` deletes and returns nil for a stored queue whose `version` is not `ns.Queue.VERSION`, or whose `items` is missing or empty.
- `ns.SetQueue(queue)` stores it. `ns.SetQueue(nil)`, or a queue with no items, deletes the key.

Event dispatch. Replace the single `OnEvent` body with a table of handlers, `handlers[event](...)`, so no event falls through to another's work:

| Event | Handler |
| --- | --- |
| `ADDON_LOADED` | For Marginator, in this order: `initSavedVariables()`, the price callback, `ns.QueueWindow.Init()`. Then, for any addon, `initUI()` when `MarginatorDB` exists, as today. |
| `TRADE_SKILL_SHOW` | `initUI()`, `ns.RequestRefresh()`, then the delayed queue refresh below |
| `TRADE_SKILL_LIST_UPDATE` | `initUI()`, `ns.RequestRefresh()` |
| `TRADE_SKILL_CLOSE` | the delayed queue refresh below |
| `BAG_UPDATE_DELAYED`, `BANKFRAME_OPENED`, `BANKFRAME_CLOSED` | `ns.QueueWindow.Refresh()` |
| `UNIT_SPELLCAST_SUCCEEDED` | see below |

- Every handler except `ADDON_LOADED` returns at once when `MarginatorDB` is nil.
- The delayed queue refresh is `ns.QueueWindow.Refresh()` now, and again through `C_Timer.After(0.1, ns.QueueWindow.Refresh)`. The profession window may show or hide a moment after its event.
- `OnEvent` passes all event arguments through: `function(_, event, ...)`.
- `UNIT_SPELLCAST_SUCCEEDED` arguments are `unit, castGUID, spellID`. Return unless `unit == "player"`. Then `queue = ns.GetQueue()`; return when nil.
- When `ns.Queue.RecordCraft(queue, spellID)` returns true: call `ns.QueueWindow.Rebuild()` if the item is now ready, else `ns.QueueWindow.Refresh()`.
- Register it with `pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")`. When that fails, fall back to `pcall(events.RegisterEvent, events, "UNIT_SPELLCAST_SUCCEEDED")`.
- All other events register through the existing `pcall(events.RegisterEvent, ...)` loop. Add `TRADE_SKILL_CLOSE` to that loop's list.

Slash command:

| Input | Effect |
| --- | --- |
| `/marginator queue` | `ns.QueueWindow.Toggle()` |

- Handle it as a whole-message match beside the existing `dock` branch, before the `command, argument` pattern. That pattern needs two words and would send `queue` to the usage text.
- Add it to the usage string.

### `UI/QueueWindow.lua` (new)

Module `ns.QueueWindow` with `Init()`, `Show()`, `Hide()`, `Toggle()`, `Rebuild()` and `Refresh()`.

Frame, built in `Init()`:

- `CreateFrame("Frame", "MarginatorQueue", UIParent, "BackdropTemplate")`, then `ns.Style.ApplyBackdrop`.
- `fontSize = ns.Style.FontSize()`, read once. Size: `Scaled(460)` wide, `Scaled(330)` tall.
- `SetFrameStrata("MEDIUM")`, `SetToplevel(true)`, `SetClampedToScreen(true)`, `EnableMouse(true)`, `SetMovable(true)`.
- `RegisterForDrag("LeftButton")`. `OnDragStart` calls `StartMoving`.
- `OnDragStop` calls `StopMovingOrSizing`, then saves `MarginatorDB.queuePosition = { x = GetLeft(), y = GetTop() }` and re-anchors.
- Anchor: `TOPLEFT` to `UIParent` `BOTTOMLEFT` at the saved point, or `CENTER` of `UIParent` when none is saved. This is the pattern `makeMovable` in `UI/Panel.lua` uses.
- `tinsert(UISpecialFrames, "MarginatorQueue")` so Escape closes it.
- A `UIPanelCloseButton` at the top right hides the frame.
- `Init` first copies `MarginatorDB.queueShown` into a local, `wasShown`. It then calls `frame:Hide()` before it attaches the `OnShow` and `OnHide` scripts.
- `OnShow` sets `MarginatorDB.queueShown = true` and calls `Rebuild()`.
- `OnHide` sets `MarginatorDB.queueShown = false` only when `UIParent:IsShown()`. Hiding the whole UI with Alt+Z also fires `OnHide`, and must not count as closing the window.
- Every way of closing, Escape included, goes through these scripts.
- Last, `Init` shows the frame when `wasShown` is true and `ns.GetQueue()` is not nil.
- `queueShown` and `queuePosition` are account-wide by intent: one window, wherever the player last left it.
- `Show()`, `Hide()` and `Toggle()` call the frame's own `Show` and `Hide`.

Layout, top to bottom. All text uses `ns.Style.CreateText` at `fontSize`:

| Region | Height | Content |
| --- | --- | --- |
| Title | `fontSize + 10` | `Build queue` in gold, left; close button, right |
| Summary | `fontSize + 6` | one line, see states below |
| List | fills | scrolling rows |
| Auction line | `fontSize + 12` | text left; `Shop` button right |
| Vendor line | `fontSize + 6` | text only |
| Bank line | `fontSize + 12` | text left; `Withdraw` button right |
| Button row | `fontSize + 12` | `Craft next` left; `Clear` right |

- Insets are 8 on every side. Buttons use `UIPanelButtonTemplate`, `Scaled(80)` wide and as tall as their line.
- Errand text is one line, word wrap off, ending 6 pixels left of its button.

Window states:

| State | Summary | List | Errand lines | Buttons |
| --- | --- | --- | --- | --- |
| No queue (`ns.GetQueue()` is nil) | `No batch.` | empty; centred label `Press Start batch on Craft today.` | all three empty | `Shop` and `Withdraw` hidden; `Craft next` and `Clear` disabled |
| Queue | `<readyItems> of <totalItems> ready, <made> of <target> crafts. Spend <spend>, profit <profit>` | rows; the centred label hidden | as below | `Shop` shown; the rest as below |

- `Rebuild()` and `Refresh()` both check for the no-queue state first and never pass nil to a `ns.Queue` function.
- Each call sets every element for the state it finds, so going from no queue to a queue and back leaves nothing stale.
- Money in the summary uses `GetMoneyString`.

List:

- Same construction as the panel: `WowScrollBoxList`, `MinimalScrollBar`, `CreateScrollBoxListLinearView`, one `"Button"` element type, row height `fontSize + 8`.
- Data, from `ns.Queue.Sections`: every active item, then, when any item is ready, a divider `{ divider = true, label = "Ready to list" }`, then every ready item.
- The data provider holds the item tables themselves, so rows read live values.
- A divider row renders as the panel's does: its label in gold on the left, a 1 pixel gold rule along the bottom, every cell empty, every button hidden, mouse disabled.
- A row stores its element as `row.item`, which is nil for a divider. The in-place refresh, the click handlers and the tooltip all return at once when `row.item` is nil.
- The recipe icon in the Name cell is `fontSize + 2` tall.

`Rebuild()` versus `Refresh()`:

- `Rebuild()` sets a new data provider, then calls `Refresh()`. It runs when the set or order of rows changes: on show, Start batch, Remove, Clear, any Plus or Minus click, and a recorded craft that makes an item ready.
- `Refresh()` returns when the frame is not shown. Otherwise it updates the summary, the errand lines and buttons, and every visible row in place with `ScrollBox:ForEachFrame`. It never replaces the data provider, so it cannot drop a click or a tooltip.
- A `C_Timer.NewTicker(5, ...)` created in `Init` calls `Refresh()`, so "not here" updates as the player moves.

Item row, right to left:

| Cell | Width (base) | Content |
| --- | --- | --- |
| Remove | 18 | button `x` |
| State | 80 | see the state table |
| Plus | 16 | button `+` |
| Count | 50 | `<made>/<quantity>`, centred |
| Minus | 16 | button `-` |
| Name | fills | recipe icon and name |

- Remove calls `ns.Queue.Remove(queue, item.recipeID)`, then `ns.SetQueue(queue)`, then `Rebuild()`. Removing the last item therefore deletes the queue.
- Plus and Minus call `ns.Queue.SetQuantity(queue, item.recipeID, item.quantity + step)` or `- step`, then `Rebuild()`.
- `step` is 5 when `IsShiftKeyDown()`, else 1.
- Plus and Minus are hidden on ready rows and on items with `hasCooldown`. A ready row's name is grey.
- Left click on the row: when `ns.Recipes.IsProfessionOpen(item.professionID)` and `C_TradeSkillUI.OpenRecipe` exists, call `pcall(C_TradeSkillUI.OpenRecipe, item.recipeID)`. Otherwise nothing.

Row state. `ns.QueueWindow` has one local function, `stateOf(item)`, returning `kind, text, craftCount, detail`. First match wins:

| # | Condition | `kind` | Text | Colour |
| --- | --- | --- | --- | --- |
| 1 | `ns.Queue.IsReady(item)` | `ready` | tick icon and `ready` | green |
| 2 | `craftable < 1`, `Shopping.State(entries) == "shop"` | `shop` | `shop` | grey |
| 3 | `craftable < 1`, `Shopping.State(entries) == "bank"` | `bank` | `in bank` | grey |
| 4 | `craftable < 1` | `parts` | `make parts` | grey |
| 5 | profession not open | `closed` | `open <professionName>` | grey |
| 6 | `ns.Recipes.IsOnCooldown(item.recipeID)` | `cooldown` | `cooldown` | grey |
| 7 | `ns.Recipes.UnmetRequirement(item.recipeID)` non-nil | `blocked` | `not here` | orange |
| 8 | otherwise | `craft` | `Craft <craftable>` | green |

- `craftable = ns.Queue.CraftableNow(item, ns.Cart.InBags)`.
- `entries = ns.Shopping.ToBuy(ns.Queue.ItemRequirements(item, ns.Cart.Owned), ns.Cart.Owned, ns.Cart.InBags)`.
- "Profession open" is `ns.Recipes.IsProfessionOpen(item.professionID)`. When `professionName` is nil the text is `open profession`.
- `craftCount` is `craftable` for kind `craft`, else nil. `detail` is the unmet requirement's name for kind `blocked`, else nil.
- Rows 6 and 7 are only reached with the profession open, which those two calls need.
- Each row is judged alone, with its own stock. Two items sharing a reagent, or the same owned parts, can both read `Craft <n>` or skip `make parts` when the bags cover only one. The footer errands, computed across the whole queue, stay correct, and the rows correct themselves on the next bag update.

Crafting:

- A local `craft(item)` calls `stateOf(item)` again at click time. When the kind is `craft` it calls `C_TradeSkillUI.CraftRecipe(item.recipeID, craftCount)` and returns true. Otherwise it returns false.
- Clicking a State cell of kind `craft` calls `craft(item)`. Other kinds do nothing.

Row tooltip:

- Title: the recipe name. Then `Made <made> of <quantity>`.
- For each entry of the item's `parts`, in ascending item ID order: `Craft first: <crafts> x <item name>`, in green.
- For each of `entries`: `<needed> <item name>` on the left, `ns.Style.EntryDetail(entry)` on the right, grey when settled.

Errand lines, for a queue. `entries = ns.Shopping.ToBuy(ns.Queue.Requirements(queue, ns.Cart.Owned), ns.Cart.Owned, ns.Cart.InBags)`:

| Line | Text | Button |
| --- | --- | --- |
| Auction | `Auction house: <count> reagents to buy`, or `Auction house: nothing` | `Shop`, shown; enabled when count > 0 |
| Vendor | `From a vendor: <n> <name>, ...`, or `From a vendor: nothing` | none |
| Bank | `From your bank: <n> <name>, ...`, or `From your bank: nothing` | `Withdraw`, shown only when `ns.Bank.IsOpen()` and the list is not empty |

- The auction count is the number of entries with `source ~= "vendor"` and `toBuy > 0`.
- The vendor list is entries with `source == "vendor"` and `toBuy > 0`, using `toBuy`.
- The bank list is entries with `fromBank > 0`, using `fromBank`.

Button effects and chat messages. Every message goes through `ns.Style.Chat`:

| Button | Effect | Message |
| --- | --- | --- |
| `Shop` | `created, skipped = ns.Cart.Create(entries)` | `created > 0`: `shopping list "Marginator" now holds <created> reagents. It is on Auctionator's Shopping tab.` |
| | | `created == 0` and `skipped == 0`: `could not create the shopping list in Auctionator.` The button is only enabled with something to buy, so this means the call failed. |
| | | `skipped > 0`, in addition: `<skipped> reagents were left off because their names have not loaded yet. Try again in a moment.` |
| `Withdraw` | `moved = ns.Bank.Withdraw(ns.Shopping.BankWithdrawals(entries))` | `moved > 0`: `withdrew <moved> stacks from the bank.` Otherwise: `nothing was withdrawn. Is the bank window open?` |
| `Craft next` | walks active items in order and calls `craft` on the first of kind `craft` | on success: `crafting <name>.` |
| `Clear` | `StaticPopup_Show("MARGINATOR_CLEAR_QUEUE")` | none |

- When `Craft next` finds no item of kind `craft`, it reports the first active item of kind `blocked`, else `cooldown`, else `closed`:

| Kind | Message |
| --- | --- |
| `blocked` | `<name> can be crafted but needs <detail> nearby.` |
| `cooldown` | `<name> is on cooldown.` |
| `closed` | `<name> can be crafted. Open <professionName> first.` When `professionName` is nil: `<name> can be crafted. Open its profession first.` |
| none of these | `nothing can be crafted yet.` |

- `Craft next` and `Clear` are enabled whenever a queue exists.

Popups, defined in `Init`:

| Key | Text | `OnAccept` |
| --- | --- | --- |
| `MARGINATOR_CLEAR_QUEUE` | `Clear the build queue? Progress will be lost.` | `ns.SetQueue(nil)`, then `ns.QueueWindow.Rebuild()` |
| `MARGINATOR_REPLACE_QUEUE` | `Replace the batch in progress with a new one?` | `ns.Panel.StartBatch()` |

- Each uses `button1 = YES`, `button2 = NO`, `timeout = 0`, `whileDead = true`, `hideOnEscape = true`, `preferredIndex = 3`.

### `UI/Panel.lua`

Remove from the Craft today tab:

- The row's action cell, `BASE_ACTION_WIDTH` and `Panel.actionWidth`. Column offsets start from 0 again.
- Right-click on a pick row, and `RegisterForClicks`.
- The `Shop all`, `Craft next` and `Withdraw` buttons, and the vendor and bank lines, with `VENDOR_LINES` and `BANK_LINES`.
- Local functions `pendingFor`, `toBuyFor`, `craftableNow`, `createCart`, `craftPick`, `nextCraftablePick`, `updatePickAction`, `addReagentLines`, `errandSummaries` and `chat`.
- Their call sites in functions that stay: `updatePickAction(row)` in `initPickRow`, and the errand, `CraftButton` and `WithdrawButton` lines in `updateFooter`.
- `Panel.RefreshInventory`. The footer ticker goes back to 60 seconds and calls `updateFooter` when the footer is visible.
- From the pick tooltip: the reagent block, the made-so-far lines, the `Needs <x> nearby` line and the right-click hint.

Keep:

- The Recipe, Make, Spend and Profit columns. Make shows `quantityText(pick)` again, in gold, with no tick or progress. The name keeps its default colour.
- The footer's totals line and the two data-age lines. Footer height is `actionHeight + lineHeight * 2 + 12`.
- Footer anchors, now that the lines between them are gone: the totals text ends 6 pixels left of the `Start batch` button. The scan line sits at `TOPLEFT` and `TOPRIGHT` of the footer, offset `-11 - actionHeight` down. The TSM line stays below the scan line as today.
- In the pick tooltip: `Makes`, `Spend on reagents`, `Profit after selling`, `Profit per craft`, `Priced at`, `Sold per day`, the market-value note, the crowded note, and the cooldown or no-sales-data note. Its last line is `Click: open the recipe.`
- Left click on a pick row opens the recipe.

Add:

- `ns.Panel.StartBatch()`: `ns.SetQueue(ns.Queue.FromPicks(Panel.picks or {}, Panel.ctx, time()))`, then `ns.QueueWindow.Show()`, then `ns.QueueWindow.Rebuild()`. It does nothing when there are no picks or `Panel.ctx` is nil.
- A `Start batch` button where `Shop all` was, enabled when there is at least one pick.
- Its click: when `ns.GetQueue()` is nil, or every item in it is ready, call `ns.Panel.StartBatch()`. Otherwise call `StaticPopup_Show("MARGINATOR_REPLACE_QUEUE")`.

### `Marginator.toc`

- Add `Core\Queue.lua` after `Core\Shopping.lua`.
- Add `UI\Style.lua` before `UI\Panel.lua`.
- Add `UI\QueueWindow.lua` after `UI\RowTint.lua`.

### `.luacheckrc`

- Add to `read_globals`: `UnitName`, `GetRealmName`, `StaticPopup_Show`, `UISpecialFrames`, `tinsert`, `IsShiftKeyDown`, `YES`, `NO`.
- Add to `globals`: `StaticPopupDialogs`.

### Docs

- `README.md`: rewrite the Craft today section for the stripped tab, and add a "Build queue" section covering Start batch, editing, the state cell, errands, Ready to list and Clear.
- `CHANGELOG.md`: add the build queue under `[Unreleased]`, and reword the entries for features that moved.

### How to verify

- `luacheck Core Data UI Main.lua spec` and `busted` pass.
- Every manual in-game check under Test Cases passes.

### Assumptions

- A recipe's ID equals the `spellID` in `UNIT_SPELLCAST_SUCCEEDED`. TSM relies on this for Forever in `LibTSMService\Source\Crafting\Internal\Craft.lua`.
- That event fires once per craft inside a multi-craft run.
- `C_TradeSkillUI.CraftRecipe(recipeID, n)` crafts n. TSM clamps its own call to 1 on this client, citing a Blizzard bug. If it crafts one, the count is still right and the row offers the rest again.
- `C_TradeSkillUI.GetBaseProfessionInfo` exists on Forever with `professionID`. The code guards for both being missing, which degrades to treating any open profession window as the right one.
- `UnitName("player")` and `GetRealmName()` return real values by the time any handler calls `ns.GetQueue()`.
- `ns.Bank.Withdraw` behaves as on retail. It has not been confirmed in-game; the manual checks cover it.
- Planned spend and profit are frozen at batch start and are not repriced.
- A recipe that is both queued and a part of another queued item counts every one of its crafts toward its own row.
- A character rename or realm change orphans its queue under the old key.
