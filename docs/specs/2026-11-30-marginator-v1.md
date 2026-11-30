<!--
  Created with spec
  Author: unknown <unknown>
-->

# Marginator v1

> Spec session -- 2026-11-29
> Issue: none (new repo)

## Summary

Marginator is a public WoW Forever addon that docks a profit-ranked recipe panel beside the default profession window and tints unprofitable rows in Blizzard's list. Auctionator supplies prices, TSM optionally supplies sale rate, and the repo ships with lint, unit tests and tag-driven publishing.

## Key Decisions

| Decision | Choice | Rationale |
| --- | --- | --- |
| Name | Marginator | CurseForge slug `marginator` returned 404 on 2026-11-29; `craftmargin` is taken. |
| Hard dependency | Auctionator | It owns the price data and already shows per-recipe profit. |
| TSM | Optional | TSM users already have a profit-sorted crafting window; requiring it shrinks the audience. |
| Clients | Forever only, interface `16001` | One profession frame to hook; the only client tested daily. |
| UI | Docked side panel plus row tint | Blizzard's list is a category tree; replacing its data is fragile. |
| Default sort | Score with TSM, profit without | Raw profit ranks slow sellers first. |
| Chains | Same profession only | Needs no saved recipe cache. |
| Overlap with CraftMargin | Build independently | Owner's call; no dependency on, or feature parity with, that addon. |
| Repo location | A Windows folder outside the WoW install, junctioned into AddOns | `/reload` picks up edits; a client reinstall cannot delete the repo. |
| Publishing | CurseForge and GitHub Releases on `v*` tags | One packager workflow covers both. |
| License | MIT | Standard for public addons. |

## Terms Clarified

- **Profit**: revenue minus cost for one craft, in copper.
  _Avoid_: "margin" for a copper amount.
- **Margin**: profit divided by cost, a ratio.
  _Avoid_: "profit %".
- **Sale rate**: TSM's region sale rate for the output item, a number in 0..1.
- **Score**: profit multiplied by sale rate. It exists only when both are known.
- **Chain**: a recipe with a reagent that is cheaper to craft than to buy, within the same profession.
  _Avoid_: "flip", which means buy and relist.
- **Unknown**: a recipe that lacks a price for its output or a cost for any reagent.
- **Loss**: a recipe with profit below zero.
- **Thin**: a recipe with profit of zero or more and margin below the thin threshold (default 0.05).
- **Panel**: Marginator's own docked list.
- **Recipe list**: Blizzard's built-in tree of recipes.

## Test Cases

Unit tests (busted, `spec/`):

- computes revenue as output price x yield x afterCut, floored
- computes cost as the sum of reagent unit cost x quantity, rounded up
- uses the vendor price when it is lower than the auction price for a reagent
- uses the auction price when the reagent has no vendor price
- prefers vendor over auction on a tie
- marks a recipe unknown when the output has no auction price
- marks a recipe unknown when any reagent has no vendor, auction or craft cost
- costs a same-profession reagent at the craft cost when crafting is cheaper, and reports source `craft`
- keeps the buy price when buying a craftable reagent is cheaper or equal
- divides a sub-recipe's cost by its yield when costing one unit
- terminates on cyclic recipes (A needs B, B needs A) and falls back to the buy price
- uses a craft cost for a reagent five craft levels down, and ignores one six levels down
- classifies status as `loss` below zero, `thin` below the threshold, else `profit`
- classifies zero profit as `thin`
- returns nil margin when cost is zero
- returns nil score when sale rate is nil
- picks `score` as the default key when any result has a score, else `profit`
- puts results with a nil sort value after results with a value, ordered by profit descending
- keeps unknown recipes last for every sort key and direction, ordered by name
- breaks ties by recipe name ascending in both directions
- does not mutate the input table when sorting

Manual in-game checks:

- panel loads with TSM disabled and reports no Lua errors
- panel re-ranks after an Auctionator scan without `/reload`
- clicking a panel row selects that recipe in the profession window
- for a non-equipment recipe with all prices known and no `craft`-sourced reagent, Profit is within 2 copper of Auctionator's "Profit" line
- a recipe that turns profitable after a scan loses its tint without `/reload`
- `/marginator` typed before any profession window was opened reports no Lua errors

## Implementation Plan

### What we're building

A profit-ranked panel docked to the right of `ProfessionsFrame`, plus red and orange tints on Blizzard's recipe rows. Ranking math is pure Lua, tested outside the game.

### Non-goals

- Cross-profession or cross-character chains.
- Sell-versus-convert-further on outputs.
- Own auction scanning, price history or trends.
- Skill-up planning, shopping lists, minimap button.
- Any client other than Forever. Any locale other than enUS.
- An options UI. Settings change via slash command only.

### Approach

1. Scaffold repo, CI and release workflow. CI lints `Core spec` only at this stage.
2. Write `Core/` test-first.
3. Gate: read `docs/probe-results.md` (Step 0).
4. Write `Data/`, `Main.lua` and `UI/`, and extend the CI lint paths to cover them.
5. Owner verifies in-game and pushes the `v0.1.0-alpha` tag.

### Step 0 -- In-game probe (owner runs)

An agent cannot run WoW. The owner runs these with a profession window open and a recipe selected, then fills `docs/probe-results.md`.

| # | Command | Pass rule |
| --- | --- | --- |
| P1 | `/dump C_TradeSkillUI.GetAllRecipeIDs ~= nil, C_TradeSkillUI.GetRecipeSchematic ~= nil, C_TradeSkillUI.GetRecipeOutputItemData ~= nil` | three `true` |
| P2 | `/dump ProfessionsFrame.CraftingPage.RecipeList.ScrollBox ~= nil` | `true` |
| P3 | `/run local f; ProfessionsFrame.CraftingPage.RecipeList.ScrollBox:ForEachFrame(function(x) local d=x:GetElementData():GetData(); if d.recipeInfo and not f then f=x end end); print(f:GetElementData():GetData().recipeInfo.recipeID)` | prints a number |
| P4 | `/dump Auctionator.API.v1.GetAuctionPriceByItemID("Marginator", 2447)` | a number |
| P5 | `/dump TSM_API.GetCustomPriceValue("DBRegionSaleRate * 1000", "i:2447")` | a number in 0..1000, or skipped when TSM is not installed |

Gate rules for the implementing agent:

- Steps 1 and 2 never depend on the probe. Build them first.
- `docs/probe-results.md` missing, or any Pass cell blank: finish steps 1 and 2, then stop and hand off to the owner. CI is green at that point.
- The Pass column holds `yes`, `no` or `skipped`.
- P1 or P2 failed: stop. The spec needs a revision for the classic `TradeSkillFrame`.
- P3 failed: build everything except `UI/RowTint.lua`. Leave it out of the `.toc`. `Main.lua` guards every `ns.RowTint` call, so nothing else changes.
- P4 failed: stop. Auctionator has no scan data to test against.
- P5 failed or skipped: build `Data/SaleRate.lua` as specified. It degrades to nil at runtime.

`docs/probe-results.md` template:

```markdown
# Probe results

- Date:
- Client build:

| Probe | Output | Pass |
| --- | --- | --- |
| P1 |  |  |
| P2 |  |  |
| P3 |  |  |
| P4 |  |  |
| P5 |  |  |
```

### Repo layout

```
Marginator.toc
Core/Profit.lua
Core/Rank.lua
Data/Prices.lua
Data/SaleRate.lua
Data/Recipes.lua
UI/Panel.lua
UI/RowTint.lua
Main.lua
spec/helper.lua
spec/profit_spec.lua
spec/rank_spec.lua
docs/specs/
docs/probe-results.md
.github/workflows/ci.yml
.github/workflows/release.yml
.pkgmeta
.luacheckrc
.busted
README.md
CHANGELOG.md
LICENSE
```

### `Marginator.toc`

```
## Interface: 16001
## Title: Marginator
## Notes: Profit-ranked recipes beside the profession window, priced by Auctionator.
## Author: Brandon Slinkard
## Version: @project-version@
## Dependencies: Auctionator
## OptionalDeps: TradeSkillMaster
## SavedVariables: MarginatorDB
## X-License: MIT

Core\Profit.lua
Core\Rank.lua
Data\Prices.lua
Data\SaleRate.lua
Data\Recipes.lua
UI\Panel.lua
UI\RowTint.lua
Main.lua
```

- Add `## X-Curse-Project-ID: <numeric id>` once the owner supplies it. Omit the line until then.

### Module pattern

- `Main.lua` starts with `local ADDON, ns = ...`. Every other file starts with `local _, ns = ...`.
- Modules attach to `ns`: `ns.Profit`, `ns.Rank`, `ns.Prices`, `ns.SaleRate`, `ns.Recipes`, `ns.Panel`, `ns.RowTint`.
- `Core/` references no WoW globals. `Data/`, `UI/` and `Main.lua` may.

### Data shapes

```lua
-- Recipe (built by Data/Recipes.lua, consumed by Core)
{ id = number, name = string, icon = number|nil,
  outputItemID = number, yield = number,
  reagents = { { itemID = number, quantity = number }, ... },
  onCooldown = boolean }

-- Context passed to Core
{ getAuctionPrice = function(itemID) -> copper|nil,
  getVendorPrice  = function(itemID) -> copper|nil,   -- may be fractional
  getSaleRate     = function(itemID) -> number|nil,   -- 0..1
  recipesByOutput = { [itemID] = Recipe },
  afterCut = number, thinMargin = number, maxDepth = number }

-- Result (one per recipe)
{ recipe = Recipe, status = "profit"|"thin"|"loss"|"unknown",
  cost = copper|nil, revenue = copper|nil, profit = copper|nil,
  margin = number|nil, saleRate = number|nil, score = number|nil,
  reagents = { { itemID = number, quantity = number,
                 unitCost = number|nil,
                 source = "vendor"|"auction"|"craft"|nil }, ... } }
```

### `Core/Profit.lua`

`ns.Profit.UnitCost(itemID, ctx, visited, depth) -> number|nil, source|nil`

- `visited` is a set of item IDs on the current path. `depth` is the craft level of `itemID` below the top recipe; direct reagents are depth 1.
- `buy` is the lower of the non-nil values from `ctx.getVendorPrice` and `ctx.getAuctionPrice`. Source is `vendor` or `auction`; a tie picks `vendor`.
- `craft` is considered only when `ctx.recipesByOutput[itemID]` exists, `visited[itemID]` is nil, and `depth <= ctx.maxDepth`.
- To compute `craft`: copy `visited`, add `itemID` to the copy, and call `UnitCost(sub.itemID, ctx, copy, depth + 1)` for each sub-reagent.
- `craft` is the sum of `subUnitCost x sub.quantity`, divided by the sub-recipe's `yield`. It is nil if any sub-reagent cost is nil.
- Return the lower of `buy` and `craft` with its source. A tie picks `buy`. Return `nil, nil` when both are nil.
- Unit costs are not rounded.

`ns.Profit.Evaluate(recipe, ctx) -> Result`

- Call `UnitCost(reagent.itemID, ctx, { [recipe.outputItemID] = true }, 1)` for each reagent.
- `cost` is `math.ceil` of the sum of `unitCost x quantity`. It is nil if any unit cost is nil.
- `revenue` is `math.floor(ctx.getAuctionPrice(outputItemID) x yield x ctx.afterCut)`. It is nil if the price is nil.
- `profit` is `revenue - cost`, or nil when either is nil.
- `margin` is `profit / cost`, or nil when `profit` is nil or `cost` is 0.
- `saleRate` is `ctx.getSaleRate(outputItemID)`. `score` is `profit x saleRate`, or nil when either is nil.
- `status` rules, first match wins:

| Condition | Status |
| --- | --- |
| `cost` or `revenue` is nil | `unknown` |
| `profit < 0` | `loss` |
| `margin` is non-nil and `margin < ctx.thinMargin` | `thin` |
| otherwise | `profit` |

`ns.Profit.EvaluateAll(recipes, ctx) -> Result[]` maps `Evaluate` over the list.

### `Core/Rank.lua`

- `ns.Rank.Sort(results, key, descending) -> Result[]` returns a new table.
- `key` is one of `score`, `profit`, `margin`, `saleRate`, `name`. The sort value for `name` is `recipe.name`; the others read the result field.
- `ns.Rank.DefaultKey(results)` returns `score` if any result has a non-nil `score`, else `profit`.
- Ordering, applied in this sequence:

| Group | Members | Order within group |
| --- | --- | --- |
| 1 | status not `unknown`, sort value non-nil | by sort value, in the requested direction |
| 2 | status not `unknown`, sort value nil | by `profit` descending, ignoring direction |
| 3 | status `unknown` | by `recipe.name` ascending, ignoring direction |

- Ties in groups 1 and 2 break on `recipe.name` ascending, ignoring direction.

### `Data/Prices.lua`

- The caller ID is the string `"Marginator"`. Item IDs passed to Auctionator must be numbers; a non-number throws.
- `ns.Prices.GetAuctionPrice(itemID)` returns `Auctionator.API.v1.GetAuctionPriceByItemID("Marginator", itemID)`.
- `ns.Prices.GetVendorPrice(itemID)` returns `Auctionator.API.v1.GetVendorPriceByItemID("Marginator", itemID)`.
- `ns.Prices.OnUpdate(callback)` calls `Auctionator.API.v1.RegisterForDBUpdate("Marginator", callback)` when that function exists. The callback receives no arguments; there is no unregister.
- `ns.Prices.AfterCut()` returns `Auctionator.Constants.AfterAHCut`, or 0.95 when it is nil.

### `Data/SaleRate.lua`

- `ns.SaleRate.IsAvailable()` returns true when `TSM_API` and `TSM_API.GetCustomPriceValue` both exist.
- `ns.SaleRate.Get(itemID)`:
  - Return nil when `IsAvailable()` is false.
  - Call `pcall(TSM_API.GetCustomPriceValue, "DBRegionSaleRate * 1000", "i:" .. itemID)`.
  - Use only the first value after the `pcall` status. Return nil on error or when it is not a number.
  - Return that value divided by 1000.
- The `* 1000` form mirrors TSM's own use in `LibTSMService\Source\Crafting\Crafting.lua`.

### `Data/Recipes.lua`

`ns.Recipes.Read() -> Recipe[]` for the open profession. For each `id` in `C_TradeSkillUI.GetAllRecipeIDs()`:

- `info = C_TradeSkillUI.GetRecipeInfo(id)`. Skip when `info` is nil or `info.learned` is not true.
- `schematic = C_TradeSkillUI.GetRecipeSchematic(id, false)`. Skip when nil.
- `output = C_TradeSkillUI.GetRecipeOutputItemData(id, {})`. Skip when nil.
- `outputItemID = output.itemID`, else `tonumber(output.hyperlink:match("item:(%d+)"))` when `hyperlink` exists. Skip the recipe when still nil (enchants).
- `name = info.name`, `icon = info.icon`, `yield = schematic.quantityMin or 1`.
- Reagents: each `slot` in `schematic.reagentSlotSchematics` where `slot.reagentType == Enum.CraftingReagentType.Basic`, `#slot.reagents > 0` and `slot.reagents[1].itemID ~= nil`. Other slots are ignored.
- Reagent fields: `itemID = slot.reagents[1].itemID`, `quantity = slot.quantityRequired`.
- `onCooldown` is true when `C_TradeSkillUI.GetRecipeCooldown` exists and returns a non-nil first value for `id`. Otherwise false.

`ns.Recipes.IndexByOutput(recipes) -> { [itemID] = Recipe }`. The first recipe wins on duplicate outputs.

### `Main.lua`

- On `ADDON_LOADED` where the argument equals `ADDON`: fill missing keys of `MarginatorDB` from `{ thinMargin = 0.05, sortDescending = true, shown = true }`. `sortKey` stays nil by default.
- The profession UI loads on demand. Run UI init once, when `ProfessionsFrame` exists: check at `ADDON_LOADED` for any addon and at `TRADE_SKILL_SHOW`.
- UI init calls `ns.Panel.Init()`, then `ns.RowTint.Init()` when `ns.RowTint` exists.
- `ns.Refresh()`:
  1. `recipes = ns.Recipes.Read()`.
  2. Build the context from `ns.Prices`, `ns.SaleRate.Get`, `ns.Recipes.IndexByOutput(recipes)`, `ns.Prices.AfterCut()`, `MarginatorDB.thinMargin` and `maxDepth = 5`.
  3. `results = ns.Profit.EvaluateAll(recipes, ctx)`.
  4. `ns.Panel.SetResults(results)`, then `ns.RowTint.SetResults(results)` when `ns.RowTint` exists.
- `ns.RequestRefresh()` is the only caller of `ns.Refresh()`. It schedules `C_Timer.After(0.2, ...)` unless a timer is already pending; requests inside that window are absorbed.
- The timer clears the pending flag, then skips the refresh when UI init has not run or `ProfessionsFrame` is not shown.
- Call `ns.RequestRefresh()` on `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, and the `ns.Prices.OnUpdate` callback. `ns.Panel` also calls it from the `CraftingPage` `OnShow` hook.
- Slash commands (`SLASH_MARGINATOR1 = "/marginator"`):

| Input | Effect | Chat output |
| --- | --- | --- |
| `/marginator` | flips `MarginatorDB.shown`, then calls `ns.Panel.UpdateVisibility()` when UI init has run | none |
| `/marginator thin <n>` with `n` a number in 0..100 | sets `thinMargin = n / 100`, then calls `ns.RequestRefresh()` | `Marginator: thin margin set to <n>%` |
| anything else | none | `Marginator: usage: /marginator, or /marginator thin <0-100>` |

### `UI/Panel.lua`

`ns.Panel.Init()` builds the frame, header and list once, and installs the visibility hooks.

Frame:

- `CreateFrame("Frame", "MarginatorPanel", ProfessionsFrame, "BackdropTemplate")`, anchored `TOPLEFT` to `ProfessionsFrame` `TOPRIGHT` with offset `(2, 0)`, and `BOTTOMLEFT` to `BOTTOMRIGHT` with offset `(2, 0)`.
- Width is 440 when `ns.SaleRate.IsAvailable()`, else 320.
- Backdrop: `bgFile = "Interface\\Buttons\\WHITE8x8"`, `edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border"`, `edgeSize = 12`, insets of 3 on each side. `SetBackdropColor(0, 0, 0, 0.85)`.
- `ns.Panel.UpdateVisibility()` shows the panel when `ProfessionsFrame.CraftingPage:IsShown()` and `MarginatorDB.shown` are both true, else hides it.
- `Init` hooks `ProfessionsFrame.CraftingPage` with `HookScript("OnShow")` and `HookScript("OnHide")`. Both call `UpdateVisibility()`; `OnShow` also calls `ns.RequestRefresh()`.

Layout inside the panel:

| Region | Anchors |
| --- | --- |
| Header row, height 22 | `TOPLEFT` panel `(8, -8)`; `TOPRIGHT` panel `(-26, -8)` |
| Scroll box | `TOPLEFT` header `BOTTOMLEFT` `(0, -2)`; `BOTTOMRIGHT` panel `(-26, 8)` |
| Scroll bar | `TOPLEFT` scroll box `TOPRIGHT` `(6, 0)`; `BOTTOMLEFT` scroll box `BOTTOMRIGHT` `(6, 0)` |
| Empty label | `CENTER` of the scroll box |

Columns, left to right:

| Column | Width | Cell content | Sort key |
| --- | --- | --- | --- |
| Name | fills the remainder | markers, icon (16 px), recipe name | `name` |
| Profit | 80 | signed money (see below) of `profit` | `profit` |
| Margin | 45 | `margin x 100` rounded to a whole number plus `%` | `margin` |
| Sale rate | 40 | two decimals; TSM only | `saleRate` |
| Score | 80 | signed money of `score`; TSM only | `score` |

- Signed money of `v`: `GetMoneyString(math.floor(v))` when `v >= 0`, else `"-" .. GetMoneyString(math.floor(-v))`.
- A nil cell value renders as `?`.
- Header buttons: clicking the active column flips `MarginatorDB.sortDescending`. Clicking another column sets `MarginatorDB.sortKey` and descending.
- A nil `sortKey`, or a TSM-only key while TSM is unavailable, falls back to `ns.Rank.DefaultKey(results)`.

List:

- Scroll box: `CreateFrame("Frame", nil, panel, "WowScrollBoxList")`. Scroll bar: `CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")`.
- `view = CreateScrollBoxListLinearView()`, `view:SetElementExtent(20)`, `view:SetElementInitializer("Button", initRow)`.
- `ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)`.
- `initRow(row, result)` creates the row's font strings and icon texture on first use, then fills them.
- `ns.Panel.SetResults(results)` sorts with `ns.Rank.Sort` and calls `scrollBox:SetDataProvider(CreateDataProvider(sorted), ScrollBoxConstants.RetainScrollPosition)`.
- Empty state: a centred `No recipes` label, shown when the sorted list is empty.

Rows:

- Text colour by status: `loss` `(1, 0.25, 0.25)`, `thin` `(1, 0.6, 0.1)`, `unknown` `(0.5, 0.5, 0.5)`, `profit` `(1, 1, 1)`.
- Chain marker: prefix the name with `|TInterface\\Icons\\INV_Misc_Gear_01:14|t` when any reagent has source `craft`.
- Cooldown marker: prefix the name with `|TInterface\\Icons\\INV_Misc_PocketWatch_01:14|t` when `recipe.onCooldown`.
- `OnEnter` shows `GameTooltip` anchored `ANCHOR_RIGHT` with the recipe name, then one line per `craft`-sourced reagent: `Craft <item name>: <GetMoneyString(math.ceil(unitCost))>`.
- `<item name>` is `C_Item.GetItemNameByID(itemID)`, or `item:<itemID>` when that returns nil.
- The tooltip adds `On cooldown` when `recipe.onCooldown`. `OnLeave` hides it.
- Left click calls `C_TradeSkillUI.OpenRecipe(recipe.id)` when that function exists; otherwise it does nothing.

### `UI/RowTint.lua`

Built only when P3 passed. The element-data names below match retail's profession frame and are confirmed on Forever by P3.

- The tint is a texture Marginator owns on each row. Blizzard's label colour is never changed, so there is nothing to restore.
- `ns.RowTint.Init()` returns early unless `ScrollBox.RegisterCallback` and `ScrollBoxListMixin.Event.OnInitializedFrame` both exist.
- It then calls `ProfessionsFrame.CraftingPage.RecipeList.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, onInit, ns.RowTint)`.
- Callback signature: `onInit(owner, frame, elementData)`.
- `apply(frame, elementData)` does the work; `onInit` forwards to it.
  1. `data = elementData and elementData:GetData()`. `recipeInfo = data and data.recipeInfo`.
  2. `result` is the lookup entry for `recipeInfo.recipeID`, or nil when `recipeInfo` is nil.
  3. When `result` is `loss` or `thin`: create `frame.MarginatorTint` if missing, colour it, and show it.
  4. Otherwise: hide `frame.MarginatorTint` when it exists.
- `frame.MarginatorTint` is `frame:CreateTexture(nil, "BACKGROUND")` with `SetAllPoints(frame)`.
- Colours: `loss` `SetColorTexture(1, 0.25, 0.25, 0.25)`; `thin` `SetColorTexture(1, 0.6, 0.1, 0.25)`.
- `ns.RowTint.SetResults(results)` rebuilds the `recipeID -> Result` lookup, then calls `ScrollBox:ForEachFrame(function(frame) apply(frame, frame:GetElementData()) end)`.

### `spec/helper.lua`

- Specs load it with `local helper = require("spec.helper")`. `busted` runs from the repo root.
- `helper.load() -> ns` creates one empty `ns` table and loads `Core/Profit.lua` then `Core/Rank.lua` into it with `assert(loadfile(path))("Marginator", ns)`.
- `helper.ctx(overrides) -> ctx` returns a context with price functions backed by plain tables, `afterCut = 0.95`, `thinMargin = 0.05`, `maxDepth = 5`.

### `.busted`

```lua
return { default = { ROOT = { "spec" }, pattern = "_spec" } }
```

### `.luacheckrc`

```lua
std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = { "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList" }
read_globals = {
  "C_TradeSkillUI", "C_Timer", "C_Item", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants", "ProfessionsFrame",
  "GetMoneyString", "GameTooltip", "Auctionator", "TSM_API", "print",
}
files["spec"] = { std = "+busted" }
```

- Add a missing WoW global to `read_globals` when luacheck reports it. Do not relax other rules.

### `.pkgmeta`

```yaml
package-as: Marginator
manual-changelog:
  filename: CHANGELOG.md
  markup-type: markdown
ignore:
  - spec
  - docs
  - README.md
```

### `.github/workflows/ci.yml`

- Triggers: `push` to `main`, `pull_request`, and `workflow_call`.
- `permissions: contents: read`.
- One job named `test`, also exposed for reuse with `workflow_call`.
- Steps: `actions/checkout@v4`; `leafo/gh-actions-lua@v13` with `luaVersion: "5.1"`; `leafo/gh-actions-luarocks@v6`.
- `luarocks install luacheck`, then `luarocks install busted`.
- Run `luacheck Core spec` in step 1 of the Approach. Step 4 changes it to `luacheck Core Data UI Main.lua spec`.
- Then run `busted`.

### `.github/workflows/release.yml`

- Trigger: `push` of tags matching `v*`.
- `permissions: contents: write`.
- Job `test` calls `ci.yml` with `uses: ./.github/workflows/ci.yml`. Job `package` has `needs: test`, so a red commit never ships.
- `package` steps: `actions/checkout@v4` with `fetch-depth: 0`, then `BigWigsMods/packager@v2`.
- Packager env: `CF_API_KEY: ${{ secrets.CF_API_KEY }}` and `GITHUB_OAUTH: ${{ secrets.GITHUB_TOKEN }}`.
- The packager skips the CurseForge upload while the secret or `X-Curse-Project-ID` is missing. GitHub Releases still publishes.
- Once CurseForge is configured, the packager uploads there first and aborts on failure. A CurseForge rejection then blocks the GitHub release too.
- No secret is referenced outside this workflow.

### Docs and license

- `README.md` sections: What it does, Requirements (Auctionator; TSM optional), Install, Usage (panel, columns, slash commands), Limitations, License.
- Limitations to state: vendor prices exist only for vendors the player has visited (Auctionator's cache); chains cover the open profession only; sale rate needs TSM with its desktop app data.
- `CHANGELOG.md` uses Keep a Changelog headings, starting with `## [Unreleased]`.
- `LICENSE` is the MIT text, `Copyright (c) 2026 Brandon Slinkard`.

### Local development

- Link the repo into the client from an elevated PowerShell:
  `New-Item -ItemType Junction -Path "<WoW install>\_forever_\Interface\AddOns\Marginator" -Target "<repo path>"`
- CI is the source of truth for `luacheck` and `busted`. Local runs are optional.

### How to verify

- `luacheck` and `busted` pass in CI on the pull request.
- Every manual in-game check under Test Cases passes.
- Pushing `v0.1.0-alpha` attaches a `Marginator-v0.1.0-alpha*.zip` asset to a GitHub prerelease.

### Owner tasks (not automatable)

- Run Step 0 and fill `docs/probe-results.md`.
- Create the public GitHub repo and push.
- Create the CurseForge project, add the `CF_API_KEY` repo secret, and supply the project ID.
- Create the AddOns junction.
- Run the manual in-game checks, then push the `v0.1.0-alpha` tag.

### Assumptions

- Forever exposes the modern `C_TradeSkillUI` and `ProfessionsFrame` APIs. Auctionator's Forever code path uses `ProfessionsFrame.CraftingPage.SchematicForm`; P1 to P3 confirm.
- `TRADE_SKILL_SHOW` and `TRADE_SKILL_LIST_UPDATE` fire on Forever. The `CraftingPage` `OnShow` hook covers a miss.
- `C_TradeSkillUI.GetRecipeCooldown` reports a cooldown in progress, not that a recipe has one. The marker therefore means "on cooldown now".
- `C_TradeSkillUI.OpenRecipe` selects the recipe in an already-open window. If the manual check fails, v1 ships without click-to-select.
- The packager maps interface `16001` to a CurseForge game version. If the upload is rejected, pass the version with `args: -g <game version>` on the packager step.
- Third-party actions are pinned by major tag. Pinning `BigWigsMods/packager` to a commit SHA is a follow-up.
- Wago and the GitHub repo name `Marginator` were not checked for collisions.
