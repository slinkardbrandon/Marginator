<!--
  Created with spec
  Author: Brandon Slinkard
-->

# Integrations layer for game variants

> Spec session: 2026-12-21
> Base: `main` at `ffe9470` (after PRs #29, #30, #31)
> Closes: #19 (superseded). PR 0 closes #13, #15.

## Summary

- Every call into Auctionator, TSM or Blizzard moves behind `Integrations/<Upstream>/<Variant>/`. Only `Forever/` is written now; `Retail/` slots in later without touching `Core/`, `Data/` or `UI/`.
- Files get split into small single-purpose files in nested folders, loaded through one `Manifest.xml` per folder.
- Delivered as 4 PRs, each built by one worker agent test-first, then reviewed twice and checked in-game by the owner.

## Key Decisions

| Decision | Why |
| --- | --- |
| Upstream first, variant inside (`Integrations/Auctionator/Forever/`) | An upstream API change lands in one folder. Variant-first (`Platform/Forever/`) would spread it across every platform. |
| No inline `if IsForever()` branching | TSM does this and ends up with 1225-line files. It is the scatter this refactor removes. |
| Variant picked by `.toc` load conditions: `[AllowLoadGameType camelot]` | Forever's game type is `camelot`. Auctionator loads `Source_Forever` this way on Forever (`Auctionator.toc:55-56`). Wrong-variant code never loads. |
| One `Manifest.xml` per folder (`<Script>` + `<Include>`) | Auctionator's pattern, proven on Forever. Keeps the `.toc` short. |
| `spec/helper.lua` loads through the `.toc` and manifests, honoring load conditions | Tests and game share one load order. Replaces the hand-kept `CORE_FILES` list. |
| Adapters are thin pass-throughs, one guarded upstream call each | Business rules and reshaping stay in `Data/` and `Core/`. |
| `Data/` keeps its public names (`ns.Market.Sale`, `ns.Prices.AfterCut`, ...) | `UI/` and `Main.lua` do not churn in PR 1. |
| TSM price-source strings (`"DBMarket"`, `"* 1000"`) live only in `Integrations/TSM/` | `Data/` asks for `MarketValue(itemID)`, not a TSM expression. |
| `ProfessionsFrame` reach-ins go behind accessors (PR 2) | Retail's frame layout is the most likely thing to differ. 9 files reach in today, counting `Main.lua`. |
| `Data/API.lua` (`MarginatorAPI`) stays, outbound only | Free public hook for other addons. Internal code never calls it. |
| Splitting large `UI/` files is its own PR (PR 3) | Keeps each in-game check small. |
| Lint fences each upstream to its folder, checked by a busted test | A leak fails CI, and so does a later edit that widens the fence. |

Flagged, not solved: retail crafting quality (tiered reagents and results) will change `Core/` pricing. No adapter layout absorbs that.

## Terms Clarified

- **Upstream**: something Marginator consumes: Auctionator, TSM, or Blizzard's game API. _Avoid_: provider, dependency.
- **Variant**: a game client family, named by its `.toc` game type. Today only Forever (`camelot`). _Avoid_: flavor, platform, version.
- **Adapter**: one file under `Integrations/<Upstream>/<Variant>/` exposing guarded functions. _Avoid_: wrapper.
- **Contract**: per upstream, the function names, arguments, return values and failure values every variant must provide. Written in this spec; `spec/integrations/contracts.lua` holds the names and failure values the tests check.
- **Manifest**: a folder's `Manifest.xml` listing its files in load order.
- **Golden test**: a characterization test in `spec/data/` that pins what a `Data/` function returns today, from hand-built stub data, with hand-computed expected values.

## Test Cases

Confirmed with the owner. Each is assigned to a step in the PR sections below.

- Never throws: every adapter returns its contract failure value when its upstream global is missing, when the upstream call errors, and when `itemID` is not a number.
- TSM scaling: a stub `GetCustomPriceValue` that evaluates `"<source> * 1000"` and rounds to a whole number like TSM. `RegionSaleRate` returns `0.42` for a stored `0.42`, and `RegionSoldPerDay` returns `3.5` for `3.5`.
- Golden: `Data/` functions return the same values before and after the move. Every golden case asserts a non-nil, hand-computed value, except cases written to pin a nil.
- Contract: for each upstream, the loaded variant defines every function in `contracts.lua`.
- Manifests: every `.lua` under `Static/`, `Core/`, `Data/`, `Integrations/`, `UI/` is listed in exactly one manifest, and every manifest is reachable from `Marginator.toc`.
- Variant gating: at least one `.toc` line points into a variant folder, and every such line (`Forever/`, later `Retail/`) carries an `[AllowLoadGameType ...]` condition. An extra `[ExcludeLoadGameType ...]` is allowed.
- Lint fences: a busted test fails if a fenced global is readable anywhere outside its own `Integrations/` folder, including through a new `files[...]` override, an `ignore` of the undefined-global warnings, a custom `std`, an inline `-- luacheck:` comment, `rawget(_G, ...)`, `getfenv`, or `_G.<name>` / `_G["<name>"]` (which luacheck does not flag).

## Implementation Plan

### Layout after PR 2

```
Marginator.toc
Static/Manifest.xml
Core/Manifest.xml
Integrations/
  Manifest.xml              -- Init.lua only
  Init.lua                  -- ns.Integrations = { Auctionator = {}, TSM = {}, Blizzard = {} }
  Auctionator/Forever/      -- Manifest.xml + small files, fill ns.Integrations.Auctionator
  TSM/Forever/
  Blizzard/Forever/
Data/Manifest.xml           -- includes Data/<Module>/Manifest.xml per split module
UI/Manifest.xml
Main.lua
```

`.toc` body after PR 1 (order is load order; the Blizzard line comes in PR 2):

```
Static\Manifest.xml
Core\Manifest.xml
Integrations\Manifest.xml
Integrations\Auctionator\Forever\Manifest.xml [AllowLoadGameType camelot]
Integrations\TSM\Forever\Manifest.xml [AllowLoadGameType camelot]
Data\Manifest.xml
UI\Manifest.xml
Main.lua
```

### Conventions

- A manifest is `<Ui xmlns="http://www.blizzard.com/wow/ui/">` with `<Script file="X.lua"/>` and `<Include file="Sub\Manifest.xml"/>` lines, paths relative to the manifest, backslashes. Copy the shape from Auctionator's `Source/Manifest.xml`.
- A split module is a folder: `Data/Market/Init.lua` creates `ns.Market = {}` and is first in that folder's manifest. Other files start `local _, ns = ...` then `local Market = ns.Market`.
- One exported concern per file. Aim for under ~150 lines; a file over 250 needs a reason in the PR.
- Adapters attach to `ns.Integrations.<Upstream>`. Every upstream access is inside `pcall` or a nil-check.
- At `ADDON_LOADED`, `Main.lua` checks `ns.Integrations.Auctionator.AuctionPrice` exists. If not, it prints one line: "Marginator: no integration loaded for this game client." This catches a load condition that silently matched nothing.

### Test loader (`spec/helper.lua`)

- `helper.loadAddon(opts)` returns a fresh `ns`. It reads `opts.toc` (default `"Marginator.toc"`; manifest paths resolve relative to the toc's folder), ignores blank lines and lines starting with `#`, and for each remaining line:
  - parses trailing `[AllowLoadGameType a, b]` and `[ExcludeLoadGameType c]` tags. The line loads only if `opts.gameType` (default `"camelot"`) is in the Allow list when one exists, and not in the Exclude list.
  - loads a `.lua` path with `loadfile(path)("Marginator", ns)`, or follows a `.xml` manifest: `<Script file>` loads in order, `<Include file>` recurses. Backslashes become `/`; paths are relative to the manifest's folder.
  - skips the line when its first path segment is in `opts.skip` (default `{ "UI", "Main.lua" }`). Skipping is per line; the walk continues.
- Stubs are globals the test sets as `_G.Auctionator = ...` (never a bare global, so `luacheck spec` stays clean after the fences) before calling `loadAddon`, and clears in `after_each`.
- `helper.load()` becomes `helper.loadAddon({ skip = { "Integrations", "Data", "UI", "Main.lua" } })`: only `Static/` and `Core/` load, so existing specs keep working. `helper.ctx()` is unchanged.

### Failure values

| Return kind | Failure value |
| --- | --- |
| a value (copper, number, epoch, table, frame) | `nil` |
| a list | `{}` |
| a boolean | `false` |
| `ReplaceShoppingList` | `0, skipped`, where `skipped` counts failed converts; `0, 0` when the API is missing |
| no return (`OnScan`, `Craft`) | nothing; must not throw |
| `UseContainerItem` | `false`; `true` when the call ran, so `Bank.Withdraw` counts only real moves |

### Contract: Auctionator (PR 1)

| Function | Wraps | Returns |
| --- | --- | --- |
| `AuctionPrice(itemID)` | `API.v1.GetAuctionPriceByItemID` | copper |
| `VendorPrice(itemID)` | `API.v1.GetVendorPriceByItemID` | copper |
| `OnScan(callback)` | `API.v1.RegisterForDBUpdate` | nothing |
| `AfterCut()` | `Constants.AfterAHCut` | factor |
| `ScanTime()` | newest number among `SavedState.TimeOfLastReplicateScan`, `TimeOfLastBrowseScan`, `TimeOfLastGetAllScan` | epoch (today's `DataAge.ScanTime`, moved whole) |
| `ScanDay0()` | `Constants.SCAN_DAY_0` | number |
| `PriceHistory(itemID, maxEntries)` | private `Database:GetPriceHistory(tostring(itemID))` | list of `{ date, rawDay, minSeen, available }`, newest first, at most `maxEntries` (today's `scanHistory`, moved whole) |
| `HasShoppingLists()` | `API.v1.CreateShoppingList` and `ConvertToSearchString` both exist | boolean |
| `ReplaceShoppingList(listName, items)` | `ConvertToSearchString` per item (`isExact = true`), then `CreateShoppingList` | `created, skipped` |

- `items` is a list of `{ name = string, quantity = number }`. `skipped` counts items whose `ConvertToSearchString` failed. No items converted, or `CreateShoppingList` failed: `0, skipped`.
- `Data/Cart.lua` keeps the rest of `Cart.Create`: returns `0, 0` when `HasShoppingLists()` is false, filters to non-vendor entries with `toBuy > 0`, looks up names, counts missing names as skipped, and returns `created, nameSkipped + adapterSkipped`.

### Contract: TSM (PR 1)

| Function | TSM source | Returns |
| --- | --- | --- |
| `IsAvailable()` | `TSM_API.GetCustomPriceValue` exists | boolean |
| `MarketValue(itemID)` | `DBMarket` | copper |
| `Historical(itemID)` | `DBHistorical` | copper |
| `AvgSell(itemID)` | `AvgSell` | copper |
| `RegionSaleRate(itemID)` | `DBRegionSaleRate * 1000`, divided | number |
| `RegionSoldPerDay(itemID)` | `DBRegionSoldPerDay * 1000`, divided | number |
| `SaleRate(itemID)` | `SaleRate * 1000`, divided | number |
| `DownloadTime()` | today's `TSM_APPHELPER_LOAD_DATA` hook and `_DATA` tag rule from `DataAge.lua`, moved whole | epoch |

- One private helper in `Integrations/TSM/Forever/CustomPrice.lua` replaces `Data/Market.lua`'s `tsmValue` and the unnamed inline copy in `Data/SaleRate.lua:20-26`.

### Contract: Blizzard (PR 2)

Adapters pass arguments through and return the wrapped call's values unchanged. Reshaping stays in `Data/`. Exceptions are marked.

| File | Function | Wraps |
| --- | --- | --- |
| `TradeSkill` | `AllRecipeIDs()` | `C_TradeSkillUI.GetAllRecipeIDs` (list) |
| | `RecipeInfo(recipeID)` | `GetRecipeInfo` |
| | `RecipeSchematic(recipeID)` | `GetRecipeSchematic(recipeID, false)` |
| | `OutputItemData(recipeID)` | `GetRecipeOutputItemData` |
| | `RecipeCooldown(recipeID)` | `GetRecipeCooldown` |
| | `Requirements(recipeID)` | `GetRecipeRequirements` (list) |
| | `BaseProfession()` | `GetBaseProfessionInfo` |
| | `LineForRecipe(recipeID)` | `GetTradeSkillLineForRecipe` |
| | `IsForeignWindow()` | true if any of `IsTradeSkillLinked`, `IsTradeSkillGuild`, `IsNPCCrafting` is true (combines, boolean) |
| | `Craft(recipeID, count)` | `CraftRecipe` |
| `Bank` | `IsBankOpen()` | `BankFrame:IsShown()` (boolean) |
| | `BankContainers()` | today's `bankContainers` from `Data/Bank.lua`, moved whole (list) |
| | `ContainerSlots(bag)` | `C_Container.GetContainerNumSlots` |
| | `ContainerItem(bag, slot)` | `C_Container.GetContainerItemInfo` |
| | `UseContainerItem(bag, slot)` | `C_Container.UseContainerItem` (boolean: whether the call ran) |
| | `ItemCount(itemID, includeBank)` | `C_Item.GetItemCount`, else global `GetItemCount` |
| `Items` | `ItemName(itemID)` | `C_Item.GetItemNameByID` |
| | `ItemInfo(itemID)` | `C_Item.GetItemInfo` |
| `Spells` | `BaseCooldown(spellID)` | `GetSpellBaseCooldown` |
| | `SpellInfo(spellID)` | `C_Spell.GetSpellInfo` |
| | `IsCasting()` | `UnitCastingInfo("player") ~= nil` (boolean) |
| `Player` | `Name()`, `Realm()`, `Money()` | `UnitName("player")`, `GetRealmName`, `GetMoney` |
| | `Professions()` | list of `{ index, GetProfessionInfo(index) packed }` for each non-nil index from `GetProfessions` (list) |
| `ProfessionsFrame` | `Frame()` | `ProfessionsFrame` global |
| | `IsShown()` | `ProfessionsFrame:IsShown()` (boolean) |
| | `CraftingPage()`, `BookPage()` | `ProfessionsFrame.CraftingPage`, `.BookPage` |
| | `RecipeList()`, `SchematicForm()` | `CraftingPage.RecipeList`, `CraftingPage.SchematicForm` |
| | `TabSideBar()` | `_G.ProfessionsFrameTabSideBar` (read only; `UI/SideTab.lua` still creates it) |

- `Enum.CraftingReagentType` and `Constants.InventoryConstants` reads move into the file that uses them.
- Stays direct, not variant-specific: `time`, `date`, `GetTime`, `C_Timer`, `C_DateAndTime`, `SecondsToTime`, `CreateFrame` and widget templates, `ScrollBoxConstants`, `UISpecialFrames`, `GameTooltip`, `GetMoneyString`, `StaticPopup*`, chat-window globals (`DEFAULT_CHAT_FRAME`, `GetChatWindowInfo`, `NUM_CHAT_WINDOWS`), `InCombatLockdown`, `IsShiftKeyDown`, event registration in `Main.lua`.
- Stub shapes for PR 2 golden tests: no sample data exists for Blizzard. Build stubs from the field names today's `Data/` code reads (`Data/Recipes.lua`, `Data/Snapshot.lua`, `Data/Bank.lua`) and from ForeverLedger's usage in `docs/addons/foreverledger.md`.

### PR 0: remove Farminator

- Delete `Farminator/`, `spec/farminator_*_spec.lua`, `docs/specs/2026-12-04-farminator.md`.
- Remove Farminator entries from `.luacheckrc` (`FarminatorDB`, `SLASH_FARMINATOR1`, `SLASH_FARMINATOR2`, `GatherMate2`, `FishMateDB`, and any other global only Farminator reads), `.pkgmeta`, `.github/workflows/ci.yml`, `spec/helper.lua`, `README.md`, `AGENTS.md` (setup links, architecture rows, lint command).
- `CHANGELOG.md`: one "Removed" line. Older specs that mention Farminator stay as history.
- `Data/API.lua` comment: "other addons" instead of "(Farminator)".
- Close #13 and #15 as not planned and #19 as superseded by this spec. Tag `farminator-final` already exists on origin.
- Owner: delete the `AddOns\Farminator` junction and the Farminator lines in the local `CLAUDE.local.md`.

### PR 1: manifests, Auctionator, TSM

Each step is red, then green. Golden tests are the exception: they pin current behavior, so they pass on write. Prove each golden test can fail by changing one stub value and seeing it go red, then put the value back.

1. **Loader and manifests.**
   - Red: `spec/manifest_spec.lua` with the drift test, plus `spec/helper_spec.lua` running `helper.loadAddon` against fixture files in `spec/fixtures/toc/` (a toc with a `camelot`-only line, an Exclude line, a `#` comment, a skipped folder, and a nested manifest). The drift test fails because no manifests exist yet; the helper test fails because `loadAddon` doesn't exist.
   - Green: write `Static/`, `Core/`, `Data/`, `UI/` manifests in today's `.toc` order, switch the `.toc` to them, write `helper.loadAddon`, and rebase `helper.load()` on it. All existing specs pass.
2. **Golden tests** in `spec/data/`, loading with `helper.loadAddon()` (skips `UI` and `Main.lua`). The same test file runs unchanged after Integrations lines join the `.toc` in step 3.
   - Stubs: `Auctionator` (API.v1 functions, `Constants`, `SavedState`, `Database:GetPriceHistory`), `TSM_API.GetCustomPriceValue` (evaluates `"<source>"` and `"<source> * 1000"` against a per-item table, rounds like TSM), `TSM_APPHELPER_LOAD_DATA`, a `hooksecurefunc(name, fn)` stub that wraps `_G[name]` so calling it runs the hook, `MarginatorDB`, `C_Item.GetItemNameByID`, `time`.
   - Seed values from `docs/addons/auctionator.sample.lua` and `docs/addons/tsm-appdata.sample.lua`. Every field a case reads must be non-nil.
   - Cases (each asserts hand-computed literals):
     - `Market.Usual`: via TSM `"market"`, via `"history"` when TSM has nothing, and nil when both are empty.
     - `Market.Sale`: listing under the spike limit, listing past it (falls back to usual), and no listing.
     - `Market.Recent`, `Market.History`, `Market.GetForPicks`, `Market.Get`: one case each with every field populated.
     - `Prices.GetAuctionPrice`, `GetVendorPrice`, `AfterCut`, `OnUpdate` (callback registered).
     - `SaleRate.IsAvailable` both ways, `SaleRate.Get`.
     - `DataAge.ScanTime` picks the newest of three fields. `DataAge.TsmTime` ignores a non-`_DATA` tag after the test calls `TSM_APPHELPER_LOAD_DATA` with two tags.
     - `Cart.Create`: list name and search strings sent, `created, skipped` with one vendor entry, one missing name, one failed convert; and `0, 0` with no shopping-list API.
3. **Contracts.**
   - Red: `spec/integrations/contracts.lua` (names and failure values from the tables above) and one spec per upstream: every function exists, never throws (global missing, call errors, non-number `itemID`), returns its failure value in each case, and TSM scaling. Add the variant gating test to `spec/manifest_spec.lua` here; it fails because no variant line exists yet.
   - Green: `Integrations/Init.lua`, `Integrations/Manifest.xml`, `Integrations/Auctionator/Forever/`, `Integrations/TSM/Forever/`, plus their `.toc` lines.
4. **Repoint `Data/`** at `ns.Integrations.*`. Split `Data/Market.lua` into `Data/Market/`. Golden tests stay green without edits.
5. **Fences.**
   - Red: `spec/lint_fence_spec.lua`, driven by a table `FENCES = { Auctionator = "Integrations/Auctionator/", TSM_API = "Integrations/TSM/", TSM_APPHELPER_LOAD_DATA = "Integrations/TSM/" }`.
     - Static: load `.luacheckrc` with `loadfile` plus `setfenv` into an empty env table. Assert each fenced name is absent from top-level `globals` and `read_globals`, and that every `files[key]` listing it (in `globals` or `read_globals`) has a key starting with its own folder.
     - Probe: for each fenced name, run `luacheck --config .luacheckrc --filename <path> -` through `io.popen` with `local x = <name>` on stdin. Paths: `Core/Leak.lua`, `Data/Leak.lua`, `UI/Leak.lua`, `Main.lua`, and a file in another upstream's folder. Each must report an undefined variable. A file in its own folder (`Integrations/Auctionator/Forever/Leak.lua`) must not.
     - Config loopholes: write `checkConfig(config, FENCES)` returning a list of problems. No `files[key]` outside a fenced name's own folder may `ignore` codes `111`, `112` or `113`, and no `std` or `stds` entry may define a fenced name.
     - Source scan: write `scanSource(path, text, FENCES)` returning a list of problems. Run it on every `.lua` under `Static/`, `Core/`, `Data/`, `Integrations/`, `UI/` and `Main.lua` (not `spec/`). A fenced name is allowed only in a file under its own folder. Flag:
       - `_G.X`, `_G["X"]`, `_G['X']`, and spaced forms like `_G [ "X" ]`
       - `rawget(_G, "X")`, `rawget(_G, 'X')`, and `getfenv(...)` followed by `.X` or `["X"]`
       - Matches are whole identifiers: `_G.ProfessionsFrameTabSideBar` is not a hit for `ProfessionsFrame`. Plant `_G.AuctionatorFoo` and expect no problem.
       - Out of scope: aliasing (`local G = _G; G.Auctionator`).
       - any `luacheck:` inline comment outside `Integrations/` (no inline lint directives in the scanned folders)
     - Prove both functions fire: unit-test `scanSource` and `checkConfig` on planted inputs, one per spelling and loophole above, each expecting one problem, plus one clean input expecting none. These go red before the functions exist; the real-tree run is green after.
   - Green: move those globals into `files["Integrations/Auctionator/**/*.lua"]` and `files["Integrations/TSM/**/*.lua"]`. The full `luacheck` run passing proves the adapters can still read them.
6. Lint and test command becomes `luacheck Core Data Integrations UI Main.lua spec`. Update `ci.yml` and `AGENTS.md`.
7. Add the `ADDON_LOADED` integration check in `Main.lua` (manual check; `Main.lua` is not loaded in tests).

### PR 2: Blizzard

1. Golden tests first, for `Recipes.*`, the `Data/` half of `Snapshot.*`, `Bank.*`, `Cart.Owned`, `Cart.InBags`. Stubs per "Contract: Blizzard". They pass on write; prove each can fail.
2. Red: Blizzard contract specs (exists, never throws, failure values, `IsForeignWindow` true when any of its three calls is true).
3. Green: `Integrations/Blizzard/Forever/` plus its `.toc` line.
4. Repoint `Data/`. Split `Recipes`, `Snapshot`, `Bank`, `Cart` into folders. Golden tests stay green.
5. Replace direct calls in `UI/Panel.lua`, `UI/Batch.lua`, `UI/RecipePanel.lua`, `UI/SideTab.lua`, `UI/Style.lua`, `UI/Tracker.lua`, `UI/RowTint.lua`, `UI/Debug.lua`, `Main.lua`. Edit only the call sites.
6. Red, then green: add the Blizzard globals from the contract table to `FENCES` in `spec/lint_fence_spec.lua`, fenced to `Integrations/Blizzard/` via `files["Integrations/Blizzard/**/*.lua"]`. `ProfessionsFrameTabSideBar` is not fenced; `UI/SideTab.lua` keeps its `_G.ProfessionsFrameTabSideBar` writes. The existing `_G` reads in `UI/Debug.lua` (`ChatFrame<n>`, `ProfessionsFrameTabSideBar`, `MarginatorSideTab`) touch no fenced name and stay. `ProfessionsFrameTabSideBar` stays a writable global for `UI/SideTab.lua`.
7. `AGENTS.md`: add an `Integrations/` architecture row, update the "Other addons" table's "Read before changing" paths, change the `Data/` rule to "no upstream globals; call `ns.Integrations`", and replace the `CORE_FILES` note with the manifest rule.

### PR 3: split large UI files (outline)

- `UI/Panel.lua` (~2025 lines on Dec 21), `UI/QueueView.lua`, `UI/Batch.lua`, `Main.lua` become folders under the same conventions. Pure moves, no behavior change.
- Gets its own short brief when PR 2 is merged.

### Per-PR workflow

1. One worker agent (strongest model) gets the brief below. PRs run one after the other.
2. The worker follows the PR's steps in order, runs lint and tests, reviews its own diff, and reports. It does not commit.
3. The main session reads the diff against this spec. A fresh reviewer agent reviews the diff without the main session's conclusions.
4. Owner runs the in-game checks. Then the PR opens.

### Worker brief (template)

- Read `AGENTS.md`, this spec, and `docs/addons/<upstream>.md` for each upstream you touch.
- Check every upstream call against the installed source under `<WoW>\_forever_\Interface\AddOns\<Addon>`, not memory.
- Your files: the ones in this PR's section. No other edits.
- Run `luacheck Core Data Integrations UI Main.lua spec` and `busted` from the repo root, in WSL on Windows.
- The game cannot be run. Never say something works in-game; list what the owner must check.
- No commits, no pushes, no em dashes.
- Report: what you ran and its output, each golden test's forced-failure check, what you could not verify, any file over 250 lines and why.

### How to verify

- `luacheck` and `busted` pass, including loader, drift, gating, golden, contract and fence tests.
- In-game after each PR, `/console scriptErrors 1` then `/reload`:
  - no Lua errors, and no "no integration loaded" line
  - panel prices, profit and TSM columns match a screenshot taken before the PR
  - the TSM age line and Auctionator scan age still show
  - PR 1: build the queue's shopping list at the AH
  - PR 2: open a profession, select a recipe, craft one from the queue, withdraw from the bank, check the side tab and recipe panel

### Assumptions

- `[AllowLoadGameType camelot]` alone is enough on Forever. Auctionator also adds `[ExcludeLoadGameType classic, standard]`; if the plain form doesn't load, copy Auctionator's exactly. The `ADDON_LOADED` check makes this visible.
- Whether `camelot` also matches `mainline` is unknown. It matters only when `Retail/` is added; probe then.
- luacheck 1.2.0 accepts `**` globs in `files` keys (checked during spec review, Dec 21).
- `ns.Snapshot` stays shared between `Core/Snapshot.lua` and `Data/Snapshot.lua`. Untangling it is out of scope.
- No player-visible change, so `README.md` is untouched and `CHANGELOG.md` gets no entry for PRs 1 to 3.
