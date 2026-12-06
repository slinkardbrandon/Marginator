<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Farminator v1: where to gather, priced

> Spec session: 2026-12-04
> Brainstormed and specced in one session. Builds on `docs/specs/2026-12-03-listing-margins.md` (the shared sell price).

## Summary

- Farminator is a second addon shipped from this repo. For the player's level and gathering skills, it lists zones with what they can gather there and what each item sells for.
- Herbs and ore come from GatherMate2's node data (counts per zone). Fish come from catch tables we ship.
- It estimates, it does not measure. There are no sessions and no route building in v1. Fishing shows gold per hour from FishMate's cast timing (amended Dec 6, see "Amendment: fishing per hour").

## Key Decisions

| Decision | Why |
| --- | --- |
| Separate addon `Farminator/`, same repo, hard-depends on Marginator | Farming happens away from the profession window; Marginator keeps its scope (AGENTS.md decisions table). |
| Marginator is not renamed | A rename orphans `MarginatorDB` and breaks the junction and packaging. |
| Marginator exposes one global, `MarginatorAPI` | Addons cannot share `ns`; the API reuses `Price.Sell` so both addons price the same item the same way. |
| Prices use Marginator's rule (`Price.Sell` over the cheapest listing and `Market.Usual`) | Owner chose it over the raw last scan; one undercut or bait listing must not reorder zones. |
| Two sort modes, toggled in the window: Gathering (gather value) and Fishing (fish value). Default Gathering. | Herb value sums every node in a zone while fish value is per cast; summing them would make fish irrelevant to the order. |
| Gather value = sum of (node count x price) over herbs/ore the player can gather | Owner wants node-weighted ordering; node counts and prices stay visible in the row. |
| Fish value = the best water's expected copper per cast; it stays the sort key | One cast is the honest unit for fishing. |
| Fishing also shows copper per hour, from FishMate's cast cycle (amended Dec 6) | Per hour is easier to judge at a glance. One cycle time is shared by every zone, so it never changes the order. |
| Herbs and ore are valued per node, never per hour | GatherMate counts every spawn point ever seen, not what is up at once; a gold/hr would be invented. |
| No session tracking or measured rates | Owner: "not trying to calculate a true exact for the run as it will change every time." |
| Routes integration deferred to v2 | Routes has no public API; v1 must not depend on another addon's internals. |
| Danger is shown, never hidden: level color plus a PvP tag | The player decides; Spy-based PvP risk is a later iteration. |
| Fishing skill assumes the best lure in the bags | FishMate's ranking only counts an active lure and sends the player to low zones. |
| Fish are priced raw in v1 | Cook-versus-sell needs recipe knowledge; deferred. |
| A missing price is unknown and adds 0 to gather or fish value, never a 0 price shown | AGENTS.md: a missing price is nil and shown as unknown. |

## Terms Clarified

- **Farm zone**: a zone row in Farminator, listing what the player can gather there.
  _Avoid_: "farm", "spot".
- **Water**: one fishing table within a zone: the open water, or a named subzone with its own table (e.g. Jademir Lake in Feralas).
  _Avoid_: "pool" (a pool is a fishing node, not a table).
- **Gather value**: sum of node count x price over herbs/ore the player can gather in a zone. Copper; a relative ordering, not income.
  _Avoid_: "score", "gold per hour".
- **Fish value**: the best water's expected copper per cast in a zone, at the player's catch chance.
  _Avoid_: "fish per hour" for the per-cast figure.
- **Fish per hour**: fish value x 3600 / cycle seconds. Display only.

## Test Cases

Core, driven red-green in this order. Use `assert.near` (tolerance 1e-9) for chances and copper values.

Fish (`Core/Fish.lua`):

1. `Fish.CatchChance(250, 205)` is 0.5; `(205, 205)` is 0.05.
2. `Fish.CatchChance(300, 205)` and `(400, 205)` are 1; `(150, 205)` is 0.
3. `Fish.Resolve` turns `{ {itemID=1, pct=40}, {itemID=2, pct=nil} }` into shares 40 and 60, and does not mutate its input.
4. `Fish.Resolve` with named rows 70 and 50 plus a nil row gives the nil row share 0, not -20.
5. `Fish.WaterValue` with shares 40/60, prices 100/nil and chance 1 returns value 40 and pricedShare 40.
6. `Fish.WaterValue` with the same rows at chance 0.5 returns value 20 and pricedShare 40 (pricedShare is not scaled).

Lure (`Core/Lure.lua`):

7. `Lure.Best` returns 100 when bags hold Aquadynamic (100, min 100) and Bright Baubles (75, min 100) at fishing 265.
8. `Lure.Best` returns 0 when the only lure in bags needs more skill than the player's base fishing.
9. `Lure.Effective` returns `fishing + skillModifier + 100` with no active lure and an Aquadynamic in bags.
10. `Lure.Effective` returns `fishing + skillModifier` when a lure is active, even with lures in bags.

Zones (`Core/Zones.lua`), each test builds a ctx with `helper.farmCtx`:

11. `Zones.LevelColor(48, 55, 41)` is "red"; `(44, 50, 41)` "orange"; `(40, 45, 41)` "yellow"; `(30, 40, 41)` "green"; `(10, 20, 41)` "grey".
12. `Zones.Build` lists a herb at the player's skill and hides one above it, with each gather row carrying `nodes`, `price` and `value`.
13. `Zones.Build` gather value is the sum of node count x price: Purple Lotus 30 nodes at 900 plus Sungrass 20 at 500 gives 37000.
14. `Zones.Build` shows an unpriced herb with `price = nil`, `value = 0`, and adds 0 to gather value.
15. `Zones.Build` omits herb rows when the player lacks herbalism, and ore rows without mining; with mining 250 and 10 nodes of a 230-skill ore priced 300, it adds a `kind = "ore"` row with value 3000, read through `nodeCounts(uiMapID, "ore")`.
16. `Zones.Build` returns fish rows only when the player has fishing.
17. `Zones.Build` applies the best bag lure: fishing 265, base 330, Aquadynamic in bags gives chance 0.40 (`effective = 365`); with no lure in bags it gives 0, `canFish = false`, `need = 326`, `fishValue = 0`, and the waters are still listed.
18. `Zones.Build` keeps a zone whose only content is a water with `canFish = false`, and drops a zone with no gatherable rows and no water.
19. `Zones.Build` with `nodeCounts` returning nil (no GatherMate2) still returns fish-only zones.
20. `Zones.Build` sets `pvp = true` for "contested" and enemy zones, `false` for the player's own faction.
21. `Zones.Sort(list, "gather")` orders by gather value descending, ties by name ascending; `"fish"` orders by fish value.
22. `Zones.Build` fish value: fishing 265, base 205 (chance 0.65), water A (item priced 100 at share 40) and water B (item priced 200 at share 50) give A value 26, B value 65, A `pricedShare` 40, and `fishValue = 65` (the best water).

## Implementation Plan

### Approach

1. Marginator gains `Data/API.lua`, a global `MarginatorAPI` table.
2. Farminator's pure `Core/` is built test-first: `Fish.lua`, `Lure.lua`, `Zones.lua`.
3. Static tables: herbs, ores, lures, fish waters, zones.
4. `Data/` adapters read GatherMate2, the player and Marginator's API, each guarded.
5. `UI/Window.lua` lists zones; `Main.lua` wires events and `/farminator`.

### Data shapes

```lua
-- Static/Herbs.lua and Static/Ores.lua: GatherMate node ID -> what it yields
ns.HERBS = { [418] = { itemID = 8831, skill = 210, name = "Purple Lotus" }, ... }
ns.ORES  = { [<nodeID>] = { itemID = n, skill = n, name = "..." }, ... }

-- Static/Lures.lua (values from FishMate Data.lua LURES / LURE_MIN_SKILL)
ns.LURES = { [6533] = { bonus = 100, minSkill = 100 }, ... }

-- Static/Fish.lua
ns.FISH_BASE = { [1448] = 205, ... }           -- zone fishing base, by uiMapID
ns.FISH = {                                     -- by uiMapID, list of waters
  [1444] = {
    { name = "Open water", rows = { { itemID = 6308, pct = 40 }, { name = "17 Pound Catfish", pct = 0.1 },
                                    { itemID = 8365, pct = nil } } },
    { name = "Jademir Lake", rows = { ... } },
  },
}
-- pct: percent of catches. Exactly one row per water may have pct = nil ("the rest").
-- A row with no itemID is a catch we can't price (FishMate's itemID 0 rows); it keeps its pct.
-- Quest-only rows (FishMate flag "q") are not copied into this file at all.
-- A FishMate water with several spots becomes one water named by joining them with ", ".

-- Static/Zones.lua
ns.ZONES = { [1448] = { name = "Felwood", min = 48, max = 55, faction = "contested" }, ... }
-- faction: "alliance" | "horde" | "contested"

-- Context passed to Core (built in Main.lua)
ctx = {
  player = { level = n, faction = "alliance"|"horde",   -- lowercased from UnitFactionGroup
             skills = { herbalism = n|nil, mining = n|nil, fishing = n|nil },
             lureActive = bool, skillModifier = n, bagCounts = { [itemID] = n } },
  nodeCounts = function(uiMapID, kind) -> { [nodeID] = count } | nil,   -- kind "herb"|"ore"
  price = function(itemID) -> copper|nil,
  herbs = ns.HERBS, ores = ns.ORES, lures = ns.LURES,
  fish = ns.FISH, fishBase = ns.FISH_BASE, zones = ns.ZONES,
}

-- Zones.Build output, one per zone
FarmZone = {
  uiMapID = n, name = "Felwood", min = 48, max = 55, color = "red", pvp = true,
  gatherValue = copper,                                  -- sort key, mode "gather"
  fishValue = copper,                                    -- sort key, mode "fish"; 0 when no fishing
  gather = { { kind = "herb"|"ore", name, itemID, nodes = n, price = copper|nil, value = copper }, ... },
  fishing = { chance = 0..1, canFish = bool, effective = n, base = n, need = n,
              waters = { { name, value = copper, pricedShare = 0..100,
                           rows = { { itemID|nil, name, share = pct, price = copper|nil } } } } } | nil,
}
-- need = base - 4: the lowest effective skill with a catch chance above 0.
```

### Contracts: `Data/API.lua` (Marginator, new)

- `MarginatorAPI.SellPrice(itemID) -> copper|nil` returns `Price.Sell(listed, Market.Usual(itemID)).price`, where `listed` is `ns.Prices.GetAuctionPrice(itemID)`.
- `MarginatorAPI.Sale(itemID) -> Sale|nil` returns the full `Price.Sell` table, for tooltips.
- `MarginatorAPI.ScanTime() -> epoch|nil` returns `ns.DataAge.ScanTime()`, the existing last-scan reader.
- Non-number `itemID` returns nil. Never throws.
- Listed in `Marginator.toc` after `Data/Market.lua`. `MarginatorAPI` goes in `.luacheckrc` `globals`.

### Contracts: `Farminator/Core/Fish.lua` (`ns.Fish`)

- `Fish.CatchChance(effective, base) -> 0..1` = `math.max(0, math.min(1, (effective - base) * 0.01 + 0.05))` (FishMate `Advice.lua:129`).
- `Fish.Resolve(rows) -> rows`: new rows with `share` (percent) set from `pct`; the nil-`pct` row gets `100 - sum(others)`, floored at 0. Input not mutated.
- `Fish.WaterValue(resolvedRows, price, chance) -> value, pricedShare`. `price` is a function `itemID -> copper|nil`; rows without `itemID` are unpriced. `value = chance * sum(share/100 * price)` over priced rows. `pricedShare` is the sum of priced shares, not scaled by `chance`.

### Contracts: `Farminator/Core/Lure.lua` (`ns.Lure`)

- `Lure.Best(lures, bagCounts, baseFishing) -> bonus`: the highest `bonus` among lures with `bagCounts[id] > 0` and `minSkill <= baseFishing`; 0 when none. `baseFishing` is the skill rank without modifiers.
- `Lure.Effective(player, lures) -> effective` = `player.skills.fishing + player.skillModifier + (player.lureActive and 0 or Lure.Best(lures, player.bagCounts, player.skills.fishing))`. `skillModifier` already includes an active lure and the pole.

### Contracts: `Farminator/Core/Zones.lua` (`ns.Zones`)

- `Zones.Build(ctx) -> { FarmZone, ... }`, unsorted. Iterates `ctx.zones`.
- A gather row exists for a node ID in `nodeCounts` that is in `ctx.herbs`/`ctx.ores`, with `skill <= player skill` and count > 0. Unknown node IDs are skipped.
- `fishing` is set when the player has fishing and `ctx.fish[uiMapID]` exists; `chance = Fish.CatchChance(Lure.Effective(...), fishBase[uiMapID])`.
- `fishing` is nil when `fishBase[uiMapID]` is missing, even if `ctx.fish[uiMapID]` exists.
- `canFish = chance > 0`. Fish value is the best water's value; 0 when `canFish = false`, but the waters are still listed.
- A zone is kept when it has at least one gather row or a `fishing` table; otherwise dropped.
- `pvp = (faction == "contested") or (faction ~= player.faction)`.
- `Zones.Sort(list, mode)` sorts in place; `mode` "gather" by `gatherValue`, "fish" by `fishValue`; descending, then `name` ascending.
- `Zones.LevelColor(min, max, playerLevel)`, with `gap = min - playerLevel`, first match wins: `max <= playerLevel - 10` grey; `gap >= 5` red; `gap >= 3` orange; `gap >= -2` yellow; else green.

### Contracts: `Farminator/Data/`

- `Data/Nodes.lua`: `Nodes.Count(uiMapID, kind)` iterates `GatherMate2:GetNodesForZone(uiMapID, "Herb Gathering"|"Mining", true)`, an iterator of `(coord, nodeID)` (`GatherMate2/GatherMate2.lua:515-528`), inside `pcall`; returns `{ [nodeID] = count }` or nil when GatherMate2 is missing or errors. The third arg `true` ignores the player's GatherMate display filters.
- `Data/Player.lua`: `Player.Read()` returns the `ctx.player` shape. Skills from `GetProfessions` and `GetProfessionInfo` (guarded), mapped by the skillLine return value: 182 herbalism, 186 mining, 356 fishing; `skillModifier` is the fishing entry's modifier return. Before writing it, grep `TradeSkillMaster/LibTSMWoW/Source/API` for `GetProfessionInfo` to confirm the return order on Forever. `lureActive` from `GetWeaponEnchantInfo()`'s main-hand flag while a fishing pole is equipped. `bagCounts` only for `ns.LURES` item IDs via `GetItemCount`.
- `Data/Price.lua`: `Price.Get(itemID)` calls `MarginatorAPI.SellPrice` inside `pcall`; nil on failure.

### Static data sources

- These tables are hand-entered and unverified on Forever. Each file header says so; the owner spot-checks with `/dump C_Item.GetItemInfo(<id>)`.
- `Static/Herbs.lua`: node IDs from `GatherMate2/Constants.lua` (Herb 4xx). Item ID and required skill from each herb's Wowhead Classic item page (`wowhead.com/classic/item=<id>`). Forever-only nodes (4401 Demonsage, 4402 Marefoil) are left out until the owner `/dump`s their item IDs. Byproduct herbs (Wildvine, Swiftthistle) are ignored.
- `Static/Ores.lua`: same, Mining 2xx. Untested in-game (the owner has no Mining).
- `Static/Fish.lua`: seeded from FishMate `FishDB.lua` and `Data.lua` `ZONE_BASE` (MIT; credit in the file header and README). Felwood (1448), which FishMate lacks, uses Wowhead Classic observed rates: Raw Redgill 50.6, Nightfin 18.7, Mithril Head Trout 9.9, Oily Blackmouth 9.6, Sunscale 8.8, Lightning Eel 1.4, plus `{ name = "Other", pct = nil }` for the remaining 1.0. Quest-only rows ("q" flag) are dropped.
- `Static/Zones.lua`: Classic zone level ranges and faction for uiMapIDs 1411-1458, from each zone's warcraft.wiki.gg page. `UI/Window.lua` displays `C_Map.GetMapInfo(uiMapID).name` when available, else the static name; Core only sees the static name.

### UI: `Farminator/UI/Window.lua`

- One movable window, opened by `/farminator` (and `/farm` if free). Position saved in `FarminatorDB`.
- A two-button toggle at the top: "Gathering" and "Fishing", which re-sorts with `Zones.Sort`.
- One row per zone: name, level range colored by `LevelColor`, a "PvP" tag, gather value and fish per hour via `GetMoneyString`.
- Clicking a row expands it: one line per herb/ore ("Purple Lotus: 30 nodes, 9s 12c each"), then each water with its catch chance and rows ("Sunscale Salmon 18%, 7s 75c").
- Item names come from `C_Item.GetItemInfo(itemID)`, falling back to the static `name`, then `"item <id>"` (names can be nil until loaded).
- Unknown prices show "unknown". `canFish = false` shows "can't fish yet (need <need> skill)".
- Footer: "Estimates from GatherMate2 nodes and catch tables, priced like Marginator. Last Auctionator scan: <time>."
- States: GatherMate2 missing shows a one-line notice and fish-only rows. No professions shows "No gathering professions." Rebuilds on open, `SKILL_LINES_CHANGED`, `PLAYER_LEVEL_UP` and Auctionator DB updates via `Auctionator.API.v1.RegisterForDBUpdate("Farminator", ...)`. The footer scan time comes from `MarginatorAPI.ScanTime()`.

### Wiring

- `Farminator/Farminator.toc`: `## Interface: 16001`, `## Dependencies: Marginator, Auctionator`, `## OptionalDeps: GatherMate2, GatherMate2_Data`, `## SavedVariables: FarminatorDB`. Load order: Static, Core, Data, UI, Main.
- `.pkgmeta`: `move-folders: Marginator/Farminator: Farminator`, so the release zip holds two addon folders.
- `spec/helper.lua`: add `helper.loadFarminator()` with its own `FARMINATOR_CORE_FILES` list, loading as `("Farminator", ns)`, and `helper.farmCtx(overrides)` returning the ctx shape above. Defaults: level 41, faction "alliance", skills `{ herbalism = 250, fishing = 265 }`, modifier 0, no lure active, empty bags, `nodeCounts` from `(overrides.nodes or {})[uiMapID]` then `[kind]`, nil when either is missing, replaceable whole by `overrides.nodeCounts`, `price` from `overrides.prices`, and small `herbs`/`ores`/`lures`/`fish`/`fishBase`/`zones` fixtures overridable per test.
- `.luacheckrc` and `.github/workflows/ci.yml`: lint path `luacheck Core Data UI Main.lua spec Farminator`. New globals: `MarginatorAPI`, `FarminatorDB`, `SLASH_FARMINATOR1`, `SLASH_FARMINATOR2`. New read globals: `GetProfessions`, `GetProfessionInfo`, `GetWeaponEnchantInfo`, `GatherMate2`, `UnitLevel`, `UnitFactionGroup`, `C_Map`.
- `AGENTS.md`: a second junction, `AddOns\Farminator` to `<repo>\Farminator`, plus Farminator in the architecture table.
- `README.md` and `CHANGELOG.md`: a Farminator section.

### Files to touch

- `Data/API.lua`, `Marginator.toc`: the public price API.
- `Farminator/Farminator.toc`, `Farminator/Main.lua`.
- `Farminator/Core/Fish.lua`, `Farminator/Core/Lure.lua`, `Farminator/Core/Zones.lua`.
- `Farminator/Static/Herbs.lua`, `Ores.lua`, `Lures.lua`, `Fish.lua`, `Zones.lua`.
- `Farminator/Data/Nodes.lua`, `Player.lua`, `Price.lua`.
- `Farminator/UI/Window.lua`.
- `spec/helper.lua`, `spec/farminator_fish_spec.lua`, `spec/farminator_lure_spec.lua`, `spec/farminator_zones_spec.lua`.
- `.pkgmeta`, `.luacheckrc`, `.github/workflows/ci.yml`, `AGENTS.md`, `README.md`, `CHANGELOG.md`.

### How to verify

- `luacheck Core Data UI Main.lua spec Farminator` and `busted` pass in WSL.
- Owner creates the junction, `/reload`s, and checks in-game:
  - `/farminator` opens; Felwood lists Purple Lotus, Arthas' Tears and others with node counts and prices.
  - Felwood shows waters with catch chance 100% while the Aquadynamic Fish Attractor is in the bags.
  - Felwood is red with a PvP tag at level 41; Darnassus-area zones are grey.
  - Prices match Marginator's tooltip for the same item.
  - Disabling GatherMate2 leaves fish-only rows and the notice, with no Lua errors (`/console scriptErrors 1`).

### Assumptions

- One node yields one item for gather value. It is a relative ordering, not a yield claim.
- The fishing formula and zone bases are Classic's (FishMate uses the same); Forever may differ.
- uiMapIDs on Forever match Classic's (GatherMate2_Data and FishMate both rely on this).
- `GetProfessionInfo` exists on Forever; guarded, and verified against TSM's source before use.

## Amendment: fishing per hour (Dec 6)

The owner asked for gold per hour on fishing, the way FishMate shows it. Fish value per cast stays the sort key; per hour is a display figure.

- `Fish.CycleSeconds(samples) -> seconds, measured`: average of the positive number samples plus `HANDLING_SECONDS` (3.5). Fewer than `MIN_SAMPLES` (5) usable samples gives `DEFAULT_BITE_SECONDS` (10) + 3.5 = 13.5 and `measured = false`. Same rule as FishMate `Advice.lua` `CastCycleSeconds` and `Meter.lua` `CatchWindow`.
- `Fish.PerHour(perCast, cycleSeconds) = perCast * 3600 / cycleSeconds`.
- `ctx.cycleSeconds` is optional; `Zones.Build` falls back to `Fish.CycleSeconds(nil)`. It adds `fishPerHour` to each FarmZone (0 without fishing), `perHour` to each water, and `cycleSeconds` to `fishing`.
- `Data/Bites.lua`: `Bites.Samples()` returns `FishMateDB.catchTimes` (FishMate keeps the last 30 bite waits there, account-wide), or nil. FishMate joins `OptionalDeps`; `FishMateDB` is a read global.
- UI: the zone row's fish column shows per hour. Each water line shows per hour and per cast. The footer says which cycle was used: "your FishMate average" or the default.

Test cases:

23. `Fish.CycleSeconds({6, 7, 8, 9, 10})` is 11.5, measured.
24. Four samples, or nil, give 13.5, not measured.
25. Non-number and non-positive samples are ignored: `{8, 8, 8, 8, "x", -1}` gives 13.5.
26. `Fish.PerHour(10, 12)` is 3000.
27. `Zones.Build` with `cycleSeconds = 12` on the test 22 fixture gives water A `perHour` 7800, water B 19500, `fishPerHour` 19500.
28. Without `cycleSeconds` it uses 13.5.
29. A zone without fishing has `fishPerHour = 0`.

Manual check: with FishMate loaded and 5+ catches, the footer says "your FishMate average" and per hour matches FishMate's own zone advice for the same zone, give or take price differences.

## Amendment: fish by time of day (Dec 6)

Issue #13. Nightfin Snapper, Sunscale Salmon, Winter Squid and Summer Bass only bite at some times, but the tables list them as an all-day average. Fish value now uses only the fish that bite at the current server time.

- Rules are data, so a new zone or a new time-limited fish needs no code:
  - `ns.FISH_BITE_RULES` (Static/Fish.lua): rule name -> `{ periods = {1..4}, season = "winter"|"summer"|nil }`. Periods of the server day: 1 = 00-06, 2 = 06-12, 3 = 12-18, 4 = 18-24.
  - `ns.FISH_TIMES`: itemID -> rule name. It applies in every water the fish is listed in, so new waters don't need tagging.
- The rules are Classic's, from FishMate `Advice.lua` `TimeAdvice`: Nightfin bites in periods 1, 2 and 4; Sunscale in 2, 3 and 4. Winter Squid (Sep 23 to Mar 19) and Summer Bass (the rest of the year) bite in 2, 3 and 4 of their season. FishMate's "best time" boost is left out: it has no number.
- `Fish.Period(hour)`, `Fish.IsWinter(month, day)`, `Fish.Bites(rule, clock)`. No rule or no clock means it bites.
- `Fish.Resolve(rows, bites)`: a row where `bites(row)` is false gets share 0, and the row with no pct takes its share. A water with no rest row just loses that share.
- `ctx.clock = { hour, month, day }`, `ctx.fishTimes`, `ctx.fishRules`. With no clock, `Zones.Build` keeps the all-day average.
- `Data/Clock.lua`: `Clock.Read()` uses `GetGameTime()` and `C_DateAndTime.GetCurrentCalendarTime()`, guarded the way FishMate reads them, with `date("*t")` as the date fallback. It returns nil when the game time can't be read.
- `Main.lua` checks the clock every 60s and rebuilds when the period or season changes.
- UI: fish that aren't biting drop out of the expanded water lines (share 0 rows are already hidden). The footer names the 6 hour period, "Fish shown for 12:00-18:00 server time.", or says server time is unknown.
- `spec/farminator_static_spec.lua` checks the shipped tables: every fishing zone has a base and a zone entry, each water has at most one rest row and named rows within 100 percent, every `FISH_TIMES` entry names a valid rule, and every herb and ore node has an item and a skill.

Test cases:

30. `Fish.Resolve` with a non-biting row of 20 next to 40 and a rest row gives 40, 0, 60.
31. `Fish.Period` maps hours 0, 5, 6, 12, 17, 23 to 1, 1, 2, 3, 3, 4.
32. `Fish.IsWinter`: Sep 22 false, Sep 23 true, Mar 19 true, Mar 20 false.
33. `Fish.Bites`: night rule false at 14:00, true at 02:00 and 08:00; day rule false at 02:00; winter rule true Dec 6 14:00, false Jul 1 and at 02:00; no rule or no clock is true.
34. `Zones.Build` on the test 22 fixture with item 2 tagged night: at 14:00 water B's value is 0 and `fishValue` is 26; at 02:00 and with no clock it is 65.

Manual checks:

- `/dump GetGameTime()` matches the realm's server time, not local time.
- The footer shows the current period. Around 12:00 or 18:00 server time Nightfin drops out of or returns to Un'Goro and Felwood waters within a minute.
- Feralas' coastal water shows only the in-season one of Winter Squid and Summer Bass.
