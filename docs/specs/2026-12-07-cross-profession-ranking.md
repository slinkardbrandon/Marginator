<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Rank and queue across professions

> Spec session: 2026-12-07
> Issue: https://github.com/slinkardbrandon/Marginator/issues/14
> Builds on `docs/specs/2026-12-06-view-inside-profession-window.md` (overlay, strip, Queue tab).
> Amended 2026-12-15 for `docs/specs/2026-12-15-recipes-worth-learning.md` (issue #3): snapshots save every recipe with a `learned` flag. Ranking still reads learned recipes only.
> Prerequisite, separate branch: the overlay fix (Auctionator "To Craft / Profit" text drawn over the overlay, "Recipe" header clipped) plus `/marginator debug` and `/marginator diag`.

## Summary

- Each time a profession window opens, Marginator saves that profession's recipes per character, learned or not: a **snapshot**.
- Ranking and Craft today read only the learned ones. The Learn tab (#3) reads the rest.
- The overlay also opens on Forever's profession **book page** (`ProfessionsFrame.BookPage`). There it ranks every profession from snapshots plus live prices.
- Craft today, All recipes and Queue all work on the book page. The shopping list is reachable without opening a specific profession.

## Key Decisions

| Decision | Why |
| --- | --- |
| One overlay that follows the visible page | One set of tabs, one queue, one strip handoff. A second frame would duplicate all of it. |
| Book page shows all three tabs; All recipes gains a Profession column there only | Keeps "two levels of detail" (AGENTS.md); digging into a recipe doesn't need its profession open. |
| Make-vs-buy stays inside each recipe's own profession | Queue parts carry no `professionID` (`Core/Queue.lua:203`), so Craft next can't ask for a window switch mid-batch. |
| Book page Craft today: one list of `maxPicks` (8), one gold budget | One batch is one shopping trip. Weak professions may get no rows; that is fine. |
| Crafting page keeps reading live, never from snapshots | Live data is always at least as fresh. The capture just also saves it. |
| Capture is modeled on ForeverLedger (`Professions.lua:189-290`), with OneForAll's extra guards | Both are proven on Forever. |
| Cross-character cooldowns are out of scope | Owner call, 2026-12-07. |
| Snapshots keep unlearned recipes too, flagged `learned = false` | One store serves #14 and #3. Widening the shape before it ships avoids a saved-data migration (2026-12-15). |

## Terms Clarified

- **Snapshot**: one profession's recipes for one character, learned or not, saved in `MarginatorDB` when its window was last open.
  _Avoid_: cache, recipe book (ForeverLedger uses "recipe book" for something else).
- **Book page**: Forever's `ProfessionsFrame.BookPage`, the profession overview shown when no single profession's recipes are open.
  _Avoid_: overview, spellbook.
- **Scope**: what the overlay ranks: `"profession"` (the crafting page's live recipes) or `"all"` (every snapshot, on the book page).

## Data shapes

```lua
MarginatorDB.snapshots = {
  [charKey] = {                       -- same key as MarginatorDB.queues (Main.lua queueKey)
    [professionID] = {
      name = "Alchemy",
      rank = 300, maxRank = 300,
      syncedAt = time(),              -- seconds
      signature = "300:300:87:112",   -- rank:maxRank:#learned:#total
      recipes = {
        [recipeID] = {
          id, name, icon, outputItemID, yield,
          learned = bool,             -- false: known to the client, not to this character
          reagents = { { itemID, quantity }, ... },
          hasCooldown = bool,         -- never onCooldown: that is live state
        },
      },
    },
  },
}
```

- Recipe fields match what `Data/Recipes.lua` `ReadOne` returns, minus `onCooldown`.
- `professionID` is the parent ID from `GetBaseProfessionInfo` (`Data/Recipes.lua:baseProfession`).

## Function contracts

### `Core/Snapshot.lua` (new, pure, no WoW globals)

- `Snapshot.Signature(rank, maxRank, learnedCount, totalCount)` -> string `"rank:maxRank:learned:total"`. The total catches recipes a patch adds.
- `Snapshot.Filter(recipes, professionID, ctx)` -> recipes kept for this profession. `ctx`:
  - `ownerOf(recipeID)` -> professionID|nil. nil means "the client can't say", and the recipe is kept.
  - `savedUnder(recipeID)` -> set of other professionIDs this character's snapshots hold it under.
  - Dropped when `ownerOf` names another profession, or when `ownerOf` is nil and `savedUnder` names another profession.
- `Snapshot.Build(professionID, name, rank, maxRank, recipes, now)` -> snapshot table (shape above). Returns nil when `recipes` is empty.
- `Snapshot.ShouldSave(existing, signature)` -> false when `existing` and `existing.signature == signature`.
- `Snapshot.Merge(snapshots)` -> `recipes, recipesByOutputFor`:
  - `recipes`: flat list of **learned** recipes only, each with `professionID` and `professionName` set.
  - `recipesByOutputFor(professionID)`: learned recipes only. An unlearned recipe never feeds make-vs-buy.
- `Snapshot.Unlearned(snapshots, professionID|nil)` -> flat list of unlearned recipes, each with `professionID`, `professionName` and `professionRank` set. A nil `professionID` means every profession.
- `Snapshot.MarkLearned(snapshots, recipeID)` -> true when it flipped a saved recipe to `learned = true`. Lets a recipe learned with the window closed leave the Learn tab at once.
- `Snapshot.Status(snapshots, knownProfessions, now)` -> list of `{ professionID, name, syncedAt|nil, ageSeconds|nil }`, never-opened professions included with nil `syncedAt`.
- `Snapshot.EmptyReason(results, status)` -> `{ neverOpened = {names}, unpricedProducts = n, unpricedReagents = n, total = n }`.

### `Core/Profit.lua`

- Make-vs-buy uses each recipe's own profession index. Add optional `ctx.recipesByOutputFor(professionID)`.
- `Evaluate(recipe, ctx)` picks the index once: `ctx.recipesByOutputFor and ctx.recipesByOutputFor(recipe.professionID)`, else `ctx.recipesByOutput`, else `{}`.
- `UnitCost(itemID, ctx, visited, depth, index)` takes that index and passes it down its recursion, instead of reading `ctx.recipesByOutput` (`Core/Profit.lua:45`). A nil `index` falls back to `ctx.recipesByOutput or {}`, so existing callers are unchanged.
- Any caller of `Evaluate` (EvaluateAll, #3's `Learn.Build`) gets this for free.
- `Core/Queue.lua:27-29` also calls `UnitCost` and reads `ctx.recipesByOutput` directly. Give it the same rule: resolve the index from the part's recipe `professionID` and pass it to `UnitCost`.

### `Core/Overlay.lua`

- `Overlay.Scope(craftingShown, bookShown)` -> `"profession"`, `"all"` or nil. Crafting page wins if both report shown.

### `Data/Snapshot.lua` (new)

- `Snapshot.CaptureSoon()`: debounced 0.5s, one capture per burst.
- Capture:
  - Skip when `C_TradeSkillUI.IsTradeSkillLinked()`, `IsTradeSkillGuild()` or `IsNPCCrafting()` is true (each guarded: `if C_TradeSkillUI.X then`).
  - Read IDs from `GetAllRecipeIDs`, learned and unlearned. Skip any recipe whose `GetRecipeInfo(id).learned` is nil (still loading). Empty list: return, keep the old snapshot.
  - Unlearned recipes from another profession's window leak into this list on Forever (ForeverLedger `RecipeBook.lua` fights the same thing). `Filter` handles it; #3 adds the static recipe map's profession as a fallback `ownerOf`.
  - Build recipes with the shared `readRecipe` from `Data/Recipes.lua`.
  - `ownerOf` uses `C_TradeSkillUI.GetTradeSkillLineForRecipe` (third return, root skill line) when it exists. TSM only calls it on retail, so it is unverified on Forever: pcall it, nil on any failure.
  - Save only when `ShouldSave` is true.
- `Snapshot.All()` -> this character's snapshots table. `Snapshot.KnownProfessions()` -> `{ [professionID] = name }` from `GetProfessions`/`GetProfessionInfo`, guarded.

### `Data/Recipes.lua`

- Expose `Recipes.ReadOne(recipeID)` (today's `readRecipe`) so the capture and `Read` share it. It no longer drops unlearned recipes; it sets `learned` from `GetRecipeInfo`.
- `Recipes.Read()` (the live crafting-page path) keeps only `learned == true`, so the crafting page is unchanged.

### `Main.lua`

- Register `TRADE_SKILL_DATA_SOURCE_CHANGED` and `NEW_RECIPE_LEARNED` (through the existing pcall loop). Call `ns.Snapshot.CaptureSoon()` from them and from `TRADE_SKILL_SHOW` / `TRADE_SKILL_LIST_UPDATE`.
- `NEW_RECIPE_LEARNED` also calls `Snapshot.MarkLearned` with its first argument when that is a number, then `ns.Refresh()`.
- A capture that saved a snapshot calls `ns.Refresh()`, so the first open of a profession fills the book page and Learn tab without a second click.
- `ns.Refresh()` asks `Overlay.Scope`. `"profession"`: today's path. `"all"`: `Snapshot.Merge(Snapshot.All())`, with `recipesByOutputFor` in `ctx`; everything else in `ctx` is unchanged.
- Initialize `MarginatorDB.snapshots = MarginatorDB.snapshots or {}`.
- Cooldowns on the book page: `onCooldown` comes from `ns.Recipes.IsOnCooldown(recipeID)`. If it can't be read without a window, it reads false, and `hasCooldown` still caps quantity.

## UI states

- The overlay is parented to `ProfessionsFrame` and anchored with `SetAllPoints` to the visible page (CraftingPage or BookPage). Frame level is that page's + 100. Re-anchor on each page's OnShow.
- The coin tab opens on either page. With neither page shown it keeps today's chat line, "open a profession's recipes first."
- Book page, Craft today: the same rows and footer. Each row's tooltip names its profession. Start batch works unchanged; queue items already carry `professionID`.
- Book page, All recipes: an extra `Profession` column, sortable like the others.
- Book page, Queue: identical to the crafting page.
- Book page footer: one sync line per profession, "Alchemy synced 2h ago", or "Tailoring: open it once to include it".
- Book page, empty list: instead of "Nothing worth crafting right now", say why, for example "No snapshots yet: open each profession once" or "12 of 40 products have no price: run an Auctionator scan".
- The crafting page looks and behaves exactly as today.

## Test Cases

`spec/snapshot_spec.lua`:
- builds a snapshot from recipes and drops onCooldown
- keeps unlearned recipes with learned = false
- returns nil from Build when the recipe list is empty, so an empty read keeps the old snapshot
- a new snapshot replaces the old one: a recipe gone from the read is gone from the snapshot
- skips recipes whose learned flag is nil
- ShouldSave is false when the signature is unchanged
- ShouldSave is true when the learned count changes
- Signature differs when only the total recipe count changes, and ShouldSave is true for it (build both signatures with `Signature`)
- Merge returns learned recipes only, and recipesByOutputFor never indexes an unlearned recipe
- Unlearned returns only learned = false recipes, filtered to one profession when given
- MarkLearned flips a saved recipe and returns false for an unknown recipeID
- Filter drops a recipe ownerOf assigns to another profession
- Filter drops a recipe savedUnder holds under another profession when ownerOf is nil
- Filter keeps a recipe when ownerOf is nil and no other snapshot holds it
- Merge sets professionID and professionName on every recipe
- recipesByOutputFor only returns the given profession's recipes
- Status lists never-opened professions with nil syncedAt
- EmptyReason counts unpriced products and names never-opened professions

`spec/profit_spec.lua`:
- make-vs-buy ignores another profession's recipe for the same reagent when recipesByOutputFor is set
- Evaluate called directly with only recipesByOutputFor in ctx (no recipesByOutput) prices make-vs-buy without throwing
- existing callers that pass only recipesByOutput are unchanged

`spec/picks_spec.lua`:
- the best maxPicks across professions share one gold budget
- every pick keeps its recipe's professionID

`spec/overlay_spec.lua`:
- Scope is "all" on the book page, "profession" on the crafting page, nil with neither shown, "profession" if both report shown

## Implementation Plan

Build in this order. Each step leaves the tree loadable (the game loads it live).

1. `Core/Snapshot.lua` plus `spec/snapshot_spec.lua`. Add it to `Marginator.toc` and `CORE_FILES` in `spec/helper.lua`.
2. `Core/Profit.lua` `recipesByOutputFor`, `Core/Overlay.lua` `Scope`, with their tests.
3. `Data/Recipes.lua` `ReadOne`, `Data/Snapshot.lua`, and the Main events. Capture runs; nothing reads snapshots yet.
4. The Main scope-aware refresh, the overlay following the page, the SideTab change, then the Profession column, sync line and empty state.
5. `README.md`, `CHANGELOG.md`, `CONTEXT.md` (Snapshot, Book page, Scope). New globals go in `.luacheckrc` `read_globals`.

Lint and tests: `luacheck Core Data UI Main.lua spec Farminator` and `busted`, from the repo root.

## Manual checks (owner, in-game)

- Open Alchemy, `/reload`, open the book page, click the coin: Alchemy recipes are ranked.
- Open a second profession, return to the book page: both are ranked together, with each sync line updated.
- A profession never opened shows "open it once to include it".
- Learn a new recipe: it shows on the book page without reopening the profession (`NEW_RECIPE_LEARNED`).
- Start batch from the book page: the Queue tab shows the shopping list. Crafting asks you to open each item's profession.
- Linking a profession to chat or opening a guildmate's window doesn't change your snapshot.
- `/dump C_TradeSkillUI.GetTradeSkillLineForRecipe(<a known recipeID>)` returns the profession's skill line. If not, the leak guard falls back to `savedUnder`.
- `/dump C_TradeSkillUI.GetRecipeCooldown(<a transmute ID>)` on the book page, mid-cooldown: tells us whether book-page cooldowns are live.
- The crafting page looks and behaves exactly as before.

## Assumptions

- Enchants that make no item stay out, as today (`Data/Recipes.lua` `readRecipe` returns nil without an output item).
- `BookPage` exists whenever `ProfessionsFrame` does on Forever. TSM reads it unguarded (`LibTSMWoW/Source/API/TradeSkill.lua:956`). Guard it anyway.
- Snapshots of professions the character dropped are deleted when `KnownProfessions` no longer lists them.
