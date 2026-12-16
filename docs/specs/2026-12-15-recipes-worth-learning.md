<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Recipes worth learning

> Spec session: 2026-12-15
> Issue: https://github.com/slinkardbrandon/Marginator/issues/3
> Builds on `docs/specs/2026-12-07-cross-profession-ranking.md` (#14), amended the same day so snapshots keep unlearned recipes. Build #14 first.

## Summary

- A new overlay tab, **Learn**, ranks recipes the character has not learned by profit and by crafts to pay off the recipe.
- It reads #14's snapshots: the open profession on the crafting page, every profession on the book page.
- A generated static map ties each recipe spell to the item that teaches it, so the recipe can be priced.

## Key Decisions

| Decision | Why |
| --- | --- |
| Learn is a fourth overlay tab on both pages, following #14's Scope | Book page gives the cross-profession view for free; Craft today and All recipes stay unchanged. Not "Recipes": too close to "All recipes". |
| Learn always reads snapshots, never the live window | Capture runs on window open, so the open profession's snapshot is as fresh as a live read. One code path. |
| One static map keyed by recipe spell ID; names come from the client | `GetRecipeInfo(id).name` and `C_Item.GetItemNameByID` cover display, in any language. No name-keyed table. |
| Map generated from Wago's client tables for the Forever build, joined with wow-classic-items (MIT) for source kind and vendor cost | Wago covers Forever-only recipes; classic data adds what the client tables lack. ForeverLedger uses the same sources (`ForeverCrafts.lua`, `ClassicRecipes.lua`); no code or data copied from it. |
| Only gold costs get a payoff number | Crafts to pay off needs one unit. Other costs show as text and sort after. |
| Recipe gold cost: cheaper of lowest AH listing and vendor price (Auctionator vendor cache, else the map's vendor cost) | A recipe is a one-off buy, unlike the vendor-errand rule for reagents. |
| Default sort: crafts to pay off, ascending | Region sold per day overstates this realm, so no days-to-pay-off. |
| Hidden rows go in one collapsed "Hidden (N)" section with subheaders "Missing a price", "Not profitable today", "Slow sellers" | Completionism: nothing vanishes. Today's loser may be tomorrow's pick. An unknown price is never shown as a loss (AGENTS.md). |
| Slow sellers (known sale rate under `slowSaleRate`) are hidden like losers | Same rule as Craft today. No TSM means no sale rate, so nothing is slow (#8 per-feature fallback). |
| Trend column: the product's daily low over the 14 calendar days ending at its newest scan day, as tiny bars, gaps for unscanned days | TSM has no day-by-day series; Auctionator does (`Data/Market.lua` already reads it). |
| Sold per day: tooltip only, labelled "region", no column and no filter | TSM's figure is region-wide and overstates this realm. Craft today uses it to size quantities, which Learn doesn't do. |
| The map stores each recipe's profession as its skill line ID, not a name | A leaked recipe from a profession this character lacks still gets an owner, in any client language. |
| `Main.lua` builds the Learn rows; Panel only draws them | AGENTS.md: no business rules in `UI/`. |
| Out of scope, follow-up issues: Commerce Authority currency and rep costs (capture at that vendor), drop locations and rates on hover (pfQuest), skill-up colors | Each needs a new data source. The map's `kind` field leaves room for them. |

## Terms Clarified

- **Learn tab**: the overlay tab listing unlearned recipes.
  _Avoid_: Recipes tab, unlearned tab.
- **Recipe item**: the item that teaches a recipe ("Recipe: Flask of the Titans"). The recipe itself is a spell.
  _Avoid_: scroll, pattern (as a generic term).
- **Recipe map**: `Static/RecipeMap.lua`, recipe spell ID to recipe item, skill, profession skill line ID, source kind and vendor cost.
- **Crafts to pay off**: recipe gold cost divided by profit per craft, rounded up.
  _Avoid_: payback days, ROI.

## Data shapes

```lua
-- Static/RecipeMap.lua (generated; do not edit by hand)
ns.RECIPE_MAP = {
  [17637] = { item = 13521, skill = 300, profID = 171, kind = "drop", vendor = nil },
  --          recipe item  learn skill  profession skill line ID, same ID space as #14's professionID
  --          kind: "vendor" | "drop" | "quest" | "rep" | nil (unknown, e.g. Forever-only)
  --          vendor: Classic vendor cost in copper, or nil
}
```

```lua
-- Core/Learn.lua output
LearnRow = {
  result = <Profit.Evaluate result>,   -- profit, cost (reagents), sale, saleRate, slow
  recipe = <snapshot recipe>,          -- with professionID, professionName, professionRank
  recipeCost = { gold = copper|nil, via = "auction"|"vendor"|nil, item = itemID|nil, kind = string|nil },
  payoff = integer|nil,                -- crafts to pay off
  skill = number|nil, tooHigh = bool,  -- tooHigh: skill > professionRank
  group = "ranked" | "missingPrice" | "notProfitable" | "slow",
}
Learn.Build(unlearned, ctx) -> { ranked = {LearnRow}, hidden = { missingPrice = {...}, notProfitable = {...}, slow = {...} } }
```

- `MarginatorDB.learnHiddenOpen` (bool, default false): whether "Hidden (N)" is expanded.
- `MarginatorDB.learnSort = { key, ascending }`, same pattern as All recipes' sort.

## Function contracts

### `Core/Learn.lua` (new, pure)

- `Learn.RecipeCost(recipeID, ctx)` -> recipeCost table. `ctx.recipeMap`, `ctx.getAuctionPrice`, `ctx.getVendorPrice`.
  - No map entry: `{ gold = nil, kind = nil, item = nil }`.
  - With an entry, `item` and `kind` always come from it, whether or not gold is known.
  - Gold is the cheaper of `getAuctionPrice(item)` and the vendor price; vendor is `getVendorPrice(item)` else `entry.vendor`. `via` names the winner, nil when neither is known.
- `Learn.Payoff(gold, profit)` -> `math.ceil(gold / profit)`; nil when either is nil or profit <= 0; 0 when gold is 0.
- `Learn.Group(result)` -> first that applies: `"missingPrice"` (`result.profit` nil: product or a reagent unpriced), `"notProfitable"` (profit <= 0), `"slow"` (`result.slow`), else `"ranked"`.
- `Learn.Build(unlearned, ctx)` -> output above.
  - Evaluates each recipe with `Profit.Evaluate(recipe, ctx)`, then `RecipeCost`, `Payoff(recipeCost.gold, result.profit)` and `Group`.
  - `skill` is `ctx.recipeMap[recipe.id].skill`. `tooHigh` is `skill > recipe.professionRank`, false when either is nil.
  - `ranked` comes back in the default sort; each hidden bucket sorted by name.
- `Learn.Sort(rows, key, ascending)` -> new list. Keys and fields:

| Key | Field |
| --- | --- |
| `payoff` (default, ascending) | `row.payoff` |
| `recipeCost` | `row.recipeCost.gold` |
| `sale` | `row.result.sale.price` |
| `reagentCost` | `row.result.cost` |
| `profit` | `row.result.profit` |
| `saleRate` | `row.result.saleRate` |
| `skill` | `row.skill` |
| `name` | `row.recipe.name` |

  - Nil values always sort last, either direction. Ties: profit descending, then name.
- `Learn.OwnerOf(recipeID, recipeMap)` -> `recipeMap[recipeID].profID`, or nil when the recipe is unmapped. #14's capture uses it as `ownerOf` when `GetTradeSkillLineForRecipe` returns nil.

### `Core/Trend.lua` (new, pure)

- `Trend.Bars(history, days)` -> list of `days` entries, oldest first, or nil when `history` is empty.
  - `history` is a list of `{ rawDay, minSeen }`, newest first, as `Market.History` returns.
  - The window is the `days` calendar days ending at `history[1].rawDay`. Older entries are ignored.
  - Each entry: `minSeen` scaled 0..1 between the window's min and max, or false for a day with no entry. All lows equal: every bar is 0.5.

### `Core/Overlay.lua`

- `Overlay.TABS = { "picks", "all", "learn", "queue" }`.

### `Data/Market.lua`

- Expose `Market.History(itemID)` -> `scanHistory(itemID, 30)`. `scanHistory` counts entries, not days, so 30 entries always cover a 14-day window.

### `Data/Snapshot.lua` (#14)

- Capture passes `function(id) return ns.Learn.OwnerOf(id, ns.RECIPE_MAP) end` as the fallback `ownerOf`.

### `Main.lua`

- `ns.Refresh()` also builds the Learn rows, after the ranking ctx is ready:
  - `unlearned = Snapshot.Unlearned(Snapshot.All(), scope == "profession" and ns.Recipes.OpenProfession() or nil)`.
  - `Recipes.OpenProfession()` is new in `Data/Recipes.lua`: it returns the ID from the existing local `baseProfession()`.
  - The ctx is the ranking ctx plus `recipeMap = ns.RECIPE_MAP`. It always carries `recipesByOutputFor` from `Snapshot.Merge(Snapshot.All())`, in both scopes, so make-vs-buy uses this character's learned recipes of the same profession.
  - `ns.Panel.SetLearn(ns.Learn.Build(unlearned, ctx))`.
- Initialize `learnHiddenOpen` and `learnSort`.

### `tools/build-recipe-map.py` (new; `.pkgmeta` ignores `tools`)

- Step 1 is a spike: confirm the Wago tables and columns that join a recipe item to the spell it teaches for build `1.60.1.70938` or newer (likely `ItemEffect` to a learning spell, then `SpellEffect` to the taught spell; `SkillLineAbility` for profession; `ItemSparse` for required skill). Record the answer in the script header.
- Joins wow-classic-items by recipe item ID for `kind` and `vendor`.
- Pins inputs in `tools/recipe-map-source.json` (URLs, build, read date). Writes `Static/RecipeMap.lua` sorted by spell ID, with a header naming sources and licenses.
- Fails loudly if fewer than 500 entries come out.

## UI states

- `Panel.SetLearn(learn)` stores the rows and re-renders when the Learn tab is active. No other logic.
- Columns: Recipe, Skill, Recipe cost, Sells for, Reagents, Profit, Pay off, Sale rate, Trend. Profession column on the book page only, as #14 does for All recipes.
- Skill: red when above the profession's rank. Rows are never hidden for skill.
- Recipe cost cell: gold amount; else the kind ("drop", "quest", "rep", "vendor"), with "not seen on AH" in the tooltip; else "?".
- Pay off: "38 crafts" or blank.
- Sale rate: percent, or "?" without TSM.
- Trend: 14 bars from textures, gaps for unscanned days. Hover: each day's low, plus TSM `DBMarket` and `DBHistorical` when present.
- Row tooltip: recipe item name and link (fallback "Recipe item <id>" until it loads), how the cost was found (`via`), profit math as in All recipes, TSM sold per day labelled "region".
- Below the ranked rows: "Hidden (N)", collapsed by default, state saved. Inside, subheaders in this order: "Missing a price", "Not profitable today", "Slow sellers", each with a count, empty ones omitted.
- Empty states: no snapshot for this scope: "Open this profession once"; none unlearned: "You know every recipe here".
- Learning a recipe removes it on the next refresh, including with the window closed (`Snapshot.MarkLearned`, #14).

## Test Cases

`spec/learn_spec.lua`:
- RecipeCost picks the AH listing when it is cheaper than the vendor price
- RecipeCost uses the map's vendor cost when Auctionator never saw the vendor
- RecipeCost returns kind with no gold for a drop recipe with no listing
- RecipeCost returns nothing known for a recipe missing from the map
- Payoff rounds up: 76.75g cost and 1.61g profit is 48 crafts
- Payoff is nil when profit is zero or negative, or cost is unknown
- Group puts an unpriced product or reagent under missingPrice, a loss under notProfitable, a slow seller under slow
- Build sends each row to ranked or the right hidden bucket, and ranked comes back in payoff order
- a recipe with no sale rate (no TSM) is never grouped slow
- Build marks tooHigh when the recipe's skill is above the profession rank, and keeps the row
- Sort by payoff puts gold-priced rows first, then non-gold rows by profit
- nil values sort last in both directions for every key
- OwnerOf returns the map's profID, and nil for a recipe missing from the map
- an Enchanting recipe leaked into an Alchemy read is dropped by Snapshot.Filter using OwnerOf, for a character with no Enchanting snapshot (savedUnder empty)

`spec/trend_spec.lua`:
- Bars returns oldest first with false for unscanned days inside the window
- Bars ignores entries older than the window
- Bars returns nil for empty history
- Bars scales between the window's min and max
- Bars returns 0.5 for every day when all lows are equal

`spec/overlay_spec.lua`:
- a saved "learn" tab comes back as "learn", not the picks default

## Implementation Plan

Build after #14. Each step leaves the tree loadable.

1. `tools/build-recipe-map.py` spike and generation; commit `Static/RecipeMap.lua`. Add it to `Marginator.toc` before `Core\`, and to `.luacheckrc` if it needs a files entry.
2. `Core/Learn.lua`, `Core/Trend.lua` with `spec/learn_spec.lua`, `spec/trend_spec.lua`; add both to `.toc` and `CORE_FILES` in `spec/helper.lua`. The leak test loads `Core/Snapshot.lua` from #14.
3. `Data/Market.lua` `History`; #14's capture uses `Learn.OwnerOf`.
4. `Main.lua` Refresh wiring, then `UI/Panel.lua`: `SetLearn`, the Learn view, columns, hidden section, trend bars. `Overlay.TABS` gains "learn" in this same step, with its label and overlay test, so no tab button exists without a view.
5. `README.md`, `CHANGELOG.md`, `CONTEXT.md` (Learn tab, Recipe item, Recipe map, Crafts to pay off). File the three follow-up issues.

Lint and tests: `luacheck Core Data UI Main.lua spec Farminator` and `busted`, from the repo root.

## Manual checks (owner, in-game)

- Open Alchemy, click the coin, Learn tab: the flask recipes show with AH costs and a pay-off count.
- Book page, Learn tab: unlearned recipes from every opened profession, with the Profession column.
- No Enchanting recipe shows under Alchemy, and the reverse.
- `/dump C_TradeSkillUI.GetRecipeSchematic(<an unlearned recipeID>, false)` returns reagents.
- Learn a recipe from a recipe item with the window closed, open the book page: it is gone from Learn.
- A recipe above your skill shows its skill in red.
- "Hidden (N)" expands, shows its subheaders, and stays open after `/reload`.
- Trend bars match the scan days you remember; hover shows daily lows.
- Without TSM loaded, Sale rate shows "?" and nothing sits under "Slow sellers".

## Assumptions

- Forever's recipe spell IDs equal Wago's `SkillLineAbility` spell IDs for the same build. The spike checks a few against snapshot IDs.
- `GetRecipeSchematic` and `GetRecipeOutputItemData` work for unlearned recipes on Forever; ForeverLedger's recipe book saves both.
- The map's `profID` (Wago skill line) equals #14's `professionID` (the parent ID from `GetBaseProfessionInfo`). The spike checks it; the owner confirms with `/dump C_TradeSkillUI.GetBaseProfessionInfo()` in Alchemy (expect 171).
- `NEW_RECIPE_LEARNED` passes the recipe ID first, as on retail. Guarded with a number check.
