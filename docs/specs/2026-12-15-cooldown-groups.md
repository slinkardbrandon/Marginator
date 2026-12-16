<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Cooldown groups

> Spec session -- 2026-12-15
> Builds on: `docs/specs/2026-12-15-recipes-worth-learning.md` (#3), `docs/specs/2026-12-07-cross-profession-ranking.md` (#14)

## Summary

- Some recipes share one cooldown: every Alchemy transmute in client category 310 locks the others when cast.
- Today `hasCooldown` caps each recipe at 1 craft on its own, so Craft today can suggest Arcanite and Water to Air together. Only one can be made.
- We add a generated cooldown table (group and length per recipe spell), used by Craft today, the queue and Learn. Nothing in it is profession-specific.

## Key Decisions

- Scope is Craft today, the queue and Learn: the double-transmute suggestion is a real bug in the daily loop.
- Data goes in its own generated file, `Static/Cooldowns.lua`, keyed by spell ID: `RECIPE_MAP` only covers recipes taught by an item, and trainer recipes have cooldowns too.
- Group key is `"c<Category>"` when the client gives a category, else `"s<SpellID>"`: string keys keep category IDs and spell IDs from colliding.
- Length is per spell, `max(CategoryRecoveryTime, RecoveryTime)` in seconds: casting Elemental Fire puts group `c310` on 10 minutes, Arcanite puts it on 47 hours.
- A hand-written override file beats the generated data: the client tables can be wrong for Forever (see Iron to Gold below).
- Learn scores a cooldown recipe on profit above the best recipe this character knows in the same group: learning Legionite when you know Arcanite only earns the difference.
- The Pay off column stays in crafts; days go in the tooltip: one unit keeps sorting honest.
- A recipe that earns nothing over a known recipe in its group goes to a new hidden Learn group, `outclassed`, labelled "Shares a cooldown with a better recipe you know".
- No new queue entry path: the queue is only built from picks (`Queue.FromPicks`), so one pick per group means one queue item per group.

## Terms Clarified

- **Cooldown group**: the set of recipes that lock each other when one is crafted. Key `"c<Category>"` or `"s<SpellID>"` for a recipe alone in its group.
  _Avoid_: "shared cooldown" as a noun, "transmute cooldown" (it is not Alchemy-only).
- **Outclassed**: an unlearned recipe whose group already holds a known recipe that makes at least as much per craft.

## Data found (build 1.60.1.71427)

| Spell | Recipe | Group | Length |
| --- | --- | --- | --- |
| 17187 | Transmute: Arcanite | c310 | 47h |
| 1317279 | Transmute: Legionite | c310 | 47h |
| 17559-17566 | Transmute: elementals (8) | c310 | 23h |
| 25146 | Transmute: Elemental Fire | c310 | 10min |
| 11479 | Transmute: Iron to Gold | s11479 | 1h |
| 11480 | Transmute: Mithril to Truesilver | s11480 | 1h |
| 18560 | Mooncloth (Tailoring) | s18560 | 95h |

- Only Alchemy and Tailoring have craft cooldowns in this build.
- The owner believes Iron to Gold and Mithril to Truesilver share a cooldown. The client tables say they do not. The in-game check below settles it, and any correction goes in the override file.

## Data shapes

```lua
-- Static/Cooldowns.lua (generated, do not edit)
ns.COOLDOWNS = {
  [17187] = { group = "c310", seconds = 169200 },
  [18560] = { group = "s18560", seconds = 342000 },
}

-- Static/CooldownOverrides.lua (hand-written)
-- An entry replaces the generated one; false removes it.
ns.COOLDOWN_OVERRIDES = {
  -- [11480] = { group = "c-gold", seconds = 3600 },  -- example only
}
```

- `ctx.cooldowns`: the merged table, `{ [recipeID] = { group, seconds } }`. Absent means no cooldown data; every behavior below must then match today's.

## Function contracts (Core/Cooldown.lua, pure)

- `Cooldown.Merge(generated, overrides)`: new table. An override entry replaces the generated one, `false` removes it. Inputs are not modified. Either input may be nil.
- `Cooldown.Of(recipeID, cooldowns)`: the entry or nil. Nil `cooldowns` gives nil.
- `Cooldown.Has(recipe, cooldowns)`: `recipe.hasCooldown == true or Cooldown.Of(recipe.id, cooldowns) ~= nil`.
- `Cooldown.GroupOf(recipe, cooldowns)`: `Cooldown.Of(recipe.id, cooldowns).group`, or nil when there is no entry. A recipe flagged `hasCooldown` with no entry has no group, so it never blocks another recipe (today's behavior).
- `Cooldown.BestKnown(results, cooldowns)`: `{ [group] = result }`, the result with the highest `profit` per group. Results with no group (`GroupOf` nil) or nil profit are skipped. Ties go to the lower recipe name, then lower recipe ID.
- `Cooldown.Days(crafts, seconds)`: `math.ceil(crafts * seconds / 86400)`; nil when either is nil. `crafts == 0` gives 0.

## Behavior changes

Picks (`Core/Picks.lua`):

- `suggestQuantity` and the override guard use `Cooldown.Has(recipe, ctx.cooldowns)` in place of `recipe.hasCooldown`.
- `Picks.Evaluate` adds `cooldownGroup = Cooldown.GroupOf(recipe, ctx.cooldowns)` (string or nil) to the pick it returns.
- `Picks.Select`: walk the picks, sorted by `rankTotal` as today. Before the limit and budget checks, if `pick.cooldownGroup` is non-nil and already taken, skip it with reason `"shared cooldown"`. A group is taken only when a pick is selected, so a pick skipped for budget leaves the group open for the next one.

Queue (`Core/Queue.lua`):

- `FromPicks` sets `hasCooldown = Cooldown.Has(recipe, ctx.cooldowns)` and copies `pick.cooldownGroup` (string or nil) onto each item. `Queue.VERSION` stays 1: the new field is optional.

Learn (`Core/Learn.lua`):

- New ctx fields: `cooldowns` and `knownResults` (evaluated learned recipes in the same scope).
- `LearnRow` gains `cooldown` (entry or nil), `rival` (the known best result in its group, or nil), `marginal` (copper per craft above the rival, or nil) and `payoffDays`.
- Payoff uses `marginal` when there is a rival with a profit, else `result.profit` as today.
- `rival = Cooldown.BestKnown(ctx.knownResults, ctx.cooldowns)[group]`, computed once per `Build`, where `group = Cooldown.GroupOf(recipe, ctx.cooldowns)`. No group means no rival.
- `Learn.Group(result)` keeps its signature and today's results. `Build` does the `outclassed` check itself, after `Group` returns `slow` or `ranked`.
- Group order: `missingPrice` (profit nil), `notProfitable` (profit <= 0), then `outclassed` (rival exists and `marginal <= 0`), then `slow`, then `ranked`.
- `payoffDays = Cooldown.Days(payoff, cooldown.seconds)` for cooldown rows; nil otherwise.
- `learn.hidden` gains `outclassed`, sorted by name like the others.

Data (`Data/Recipes.lua`):

- `readCooldown` also sets `hasCooldown` when `ns.Cooldown.Of(recipeID, ns.cooldowns)` is non-nil.

Main (`Main.lua`):

- At file scope, after the Static files have loaded, `ns.cooldowns = ns.Cooldown.Merge(ns.COOLDOWNS, ns.COOLDOWN_OVERRIDES)`.
- `ctx.cooldowns = ns.cooldowns` in `ns.Refresh`, so Picks, Queue and Learn see it.
- `learnCtx.knownResults = results` (the scope's evaluated learned recipes). Groups never span professions, so the scope's results always hold any rival.

UI (`UI/Panel.lua`):

- `HIDDEN_GROUPS` gains `{ key = "outclassed", label = "Shares a cooldown with a better recipe you know" }`. Every place that lists the hidden buckets includes it: the `learnShowSkill` loop (`UI/Panel.lua:1461`) and the empty check (`:1467`). The hidden-group drawing already loops over `HIDDEN_GROUPS`; make these two do the same.
- Learn row name gets the cooldown icon prefix (`COOLDOWN_ICON`) when `row.cooldown` is set.
- Learn tooltip, cooldown rows only:
  - `Cooldown: 47h` (minutes under an hour, e.g. `10min`).
  - With a rival: `Earns 12.3g more than Transmute: Arcanite, which shares its cooldown` (or, when outclassed, `Transmute: Arcanite makes more on the same cooldown`).
  - With `payoffDays`: `Pays off in about 20 days at one craft per cooldown`.

Generator (`tools/build-recipe-map.py`, `tools/recipe-map-source.json`):

- Add `SpellCategories` and `SpellCooldowns` to the source's `tables`.
- Emit `Static/Cooldowns.lua` (`--cooldowns-out`, default `Static/Cooldowns.lua`) next to `RecipeMap.lua`, through a new `render_cooldowns(entries, source)`; leave `render` alone. Same header style (sources, build, read date), global `ns.COOLDOWNS`.
- Include every spell `spell_professions` maps to a configured profession whose `max(CategoryRecoveryTime, RecoveryTime) > 0`, using the `DifficultyID == 0` row. Sorted by spell ID.
- Sanity check: fail if spell 17187 is missing or not `{ group = "c310", seconds = 169200 }`.

Load order (`Marginator.toc`): `Static\Cooldowns.lua` and `Static\CooldownOverrides.lua` after `Static\RecipeMap.lua`; `Core\Cooldown.lua` before `Core\Picks.lua`. Add `Cooldown.lua` to `CORE_FILES` in `spec/helper.lua`.

## Test Cases

TDD order: Cooldown first, then Picks, Queue, Learn.

`spec/cooldown_spec.lua`:

- Merge: an override replaces a generated entry, `false` removes it, and neither input table changes.
- Merge with nil overrides returns a copy of the generated table.
- Has is true for a recipe flagged `hasCooldown` with no table entry, and for one with an entry but no flag.
- GroupOf returns the entry's group, and nil for a `hasCooldown`-only recipe.
- BestKnown picks the highest profit per group and ignores results with nil profit or no group.
- BestKnown keeps groups apart: a `c310` result never becomes the best of `s18560`.
- Days: 10 crafts at 169200 seconds is 20; nil crafts is nil; 0 crafts is 0.

`spec/picks_spec.lua`:

- `Evaluate` sets `cooldownGroup` from the table, and nil for a recipe flagged `hasCooldown` with no entry.
- Two profitable picks in group `c310` yield only the one with the higher `rankTotal`; the other counts as `"shared cooldown"`.
- Recipes in different groups are both selected.
- A pick skipped for budget does not take its group: the next pick in that group can still be selected.
- A recipe with a table entry but no `hasCooldown` flag is suggested at quantity 1 and ignores a typed override.
- A `hasCooldown`-only recipe and a table-entry recipe are both selected: no group never collides.

`spec/queue_spec.lua`:

- FromPicks copies the pick's `cooldownGroup` and sets `hasCooldown` true for a recipe with a table entry but no flag.

`spec/learn_spec.lua`:

- Legionite with known Arcanite in `c310`: payoff uses profit minus Arcanite's profit.
- Legionite earning no more than known Arcanite lands in `hidden.outclassed` with `rival` set to Arcanite.
- A cooldown recipe with no known rival uses its full profit and still gets `payoffDays`.
- A known rival with nil profit is ignored: full profit is used.
- `payoffDays` is nil for a recipe without a cooldown.
- A recipe losing money stays in `notProfitable`, never `outclassed`.
- A rival in another group never affects the row.

Existing tests still pass unchanged.

## Implementation Plan

### What we're building

A generated, profession-agnostic table of cooldown groups and lengths. Craft today picks one recipe per group, the queue inherits that, and Learn scores cooldown recipes against the best one you already know.

### Approach

1. Extend the generator to emit `Static/Cooldowns.lua`, plus a hand-written override file.
2. Add pure `Core/Cooldown.lua` with tests.
3. Make Picks and Queue group-aware, tests first.
4. Teach Learn about rivals, marginal payoff, days and the `outclassed` group, tests first.
5. Wire Data, Main and the Learn UI; update README, CHANGELOG and CONTEXT (term: Cooldown group).

### Files to touch

- `tools/build-recipe-map.py`, `tools/recipe-map-source.json`: read two more tables, emit cooldowns.
- `Static/Cooldowns.lua` (generated), `Static/CooldownOverrides.lua` (new, empty table with a comment).
- `Core/Cooldown.lua` (new), `Core/Picks.lua`, `Core/Queue.lua`, `Core/Learn.lua`.
- `Data/Recipes.lua`, `Main.lua`, `UI/Panel.lua`.
- `Marginator.toc`, `spec/helper.lua`.
- `spec/cooldown_spec.lua` (new), `spec/picks_spec.lua`, `spec/queue_spec.lua`, `spec/learn_spec.lua`.
- `README.md`, `CHANGELOG.md`, `CONTEXT.md`.

### How to verify

- `luacheck Core Data UI Main.lua spec Farminator` clean and `busted` green.
- `lua5.1 -e` load check of `Static/Cooldowns.lua` and the generator's sanity check pass.

### Manual checks (owner, in-game)

- Iron to Gold: craft it, then with Alchemy open `/dump C_TradeSkillUI.GetRecipeCooldown(11480)`. A number means they share; nil means the client tables are right. If shared, add both to `CooldownOverrides.lua` with one group.
- Craft Arcanite, then `/dump C_TradeSkillUI.GetRecipeCooldown(17559)`: should be a number (shared `c310`).
- Craft today never lists two transmutes from `c310` at once.
- Learn: with Arcanite known, Legionite shows a smaller pay off than before or sits under the new hidden group; the tooltip names Arcanite.
- Learn cooldown rows show the cooldown icon and the days line.

### Assumptions

- Elemental Fire's 10-minute length is the client's; nobody has checked it in-game.
- An unpriced known rival is ignored rather than blocking the comparison.
- Cooldown groups never span professions, so the scope's results are enough to find rivals.
