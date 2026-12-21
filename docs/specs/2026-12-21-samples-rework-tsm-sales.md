<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Samples rework: move next to addon docs, add real TSM sales

> Spec session: 2026-12-21
> Follows PRs #29 (samples, generator) and #30 (addon docs)

## Summary

- Samples move from `docs/samples/` to `docs/addons/<source>.sample.lua`, next to the doc that explains them.
- The generator picks recipes whose crafted items have real TSM sales history, and keeps every TSM row for the item set. Then `SaleRate` and `AvgSell` can be reproduced by hand from the sample.
- Why: cloud sessions can't reach the game folder, so docs and samples are their only view of real data shapes.

## Key Decisions

- **Recipe pick:** with TSM present, only recipes whose crafted item has 1 or more `csvSales` rows and 1 or more `csvExpired` or `csvCancelled` rows are eligible. The current picks had 2 sales, 1 expired and 0 cancelled. 54 craftable items qualify on this machine (Dec 21).
- The pick stays round-robin across professions, priciest crafted item first. It still needs an Auctionator price and a TSM region sale row.
- Without TSM saved variables, picking falls back to today's rule unchanged.
- **Item CSVs** (`csvSales`, `csvBuys`, `csvExpired`, `csvCancelled`): keep every row whose item is in the item set. Remove the `[:10]` cap and the `lines[1:4]` fallback. No matching rows means header only.
- **Non-item CSVs** (`csvExpense`, `csvIncome`): no item column. Keep the first `--keep` rows (default 5) as a shape example, anonymized as today.
- **File names:** `auctionator.sample.lua`, `foreverledger.sample.lua`, `tsm-appdata.sample.lua`, `tsm-savedvars.sample.lua`. TSM stays two files because they come from two files on disk.
- **`docs/samples/` is deleted.** Its README content is split into the addon docs. No pointer README.
- **`AltN` numbering stays alphabetical.** Stable numbering only reduces diff churn on a rare rerun. It isn't worth a local map file.
- **Fixture test:** a parse check only. Marginator reads `SaleRate` through `TSM_API` and computes nothing from CSV rows, so a formula test would test TSM, not us.
- Out of scope: `docs/addons/blizzard.md` (separate PR), in-game sales logging, ongoing export.

## Terms Clarified

- **Item set**: the picked recipes' crafted items plus their reagents. Every sample is trimmed to it.
- **AltN / PlayerN**: anonymized labels in sample files only. AltN is one of the owner's characters, PlayerN is anyone else. Nothing in the addon uses them.

## Test Cases

- `spec/samples_spec.lua`: each `docs/addons/*.sample.lua` loads with `loadfile` under Lua 5.1, runs in an empty env, and defines its globals:
  - `auctionator.sample.lua`: `AUCTIONATOR_PRICE_DATABASE_DECODED`, `AUCTIONATOR_VENDOR_PRICE_CACHE`
  - `foreverledger.sample.lua`: `ForeverLedgerDB`
  - `tsm-appdata.sample.lua`: `TSM_APPDATA_BLOCKS`, `TSM_APPDATA_DECODED`
  - `tsm-savedvars.sample.lua`: `TSM_ACCOUNTING_CSV`, `TSM_DB_KEYS`
- The spec fails (red) before the move because the files don't exist yet.
- Manual check after the regen: every recipe in the sample header has a crafted item with at least 1 `csvSales` row and at least 1 `csvExpired`/`csvCancelled` row in `TSM_ACCOUNTING_CSV`.
- Manual check: an item CSV with no item-set rows comes out as a single header line.
- Manual check: `--wow` pointed at a copy without `TradeSkillMaster.lua` skips both TSM files and still writes the other two.
- The leak check still refuses to write anything when a known name survives (existing behavior; confirm it runs on the new paths).

## Implementation Plan

### Approach

1. Write `spec/samples_spec.lua` first. It goes red because the files don't exist.
2. Change `tools/snapshot-samples.py`: pick rule, CSV trimming, output names, `--out` default, docstring.
3. Regenerate on the machine with the game: `python3 -I -B tools/snapshot-samples.py`. Then run `luac5.1 -p docs/addons/*.sample.lua` and grep the output for leaks.
4. Split `docs/samples/README.md` into the three addon docs, delete `docs/samples/`, fix every link.
5. Run lint and tests, then have a fresh-context agent check the samples against the real saved variables.

### Files to touch

- `spec/samples_spec.lua`: new. Paths are relative to the repo root, which is where CI runs `busted`. Not a `Core/` file, so `spec/helper.lua` `CORE_FILES` is unchanged.
- `tools/snapshot-samples.py`:
  - `pick_recipes` (around line 540) takes the parsed TSM CSVs, or a precomputed set of eligible item IDs, and filters on it when present.
  - Call site (around line 624): TSM is read before the pick today (line 611), so the order already works.
  - CSV trim (around line 720): item CSVs keep all item-set rows. `csvExpense`/`csvIncome` keep `lines[1:args.keep + 1]`. Tell them apart by header: first column `itemString` or not.
  - Output names at lines 683, 689, 706, 724 become `*.sample.lua`. The `--out` default becomes `docs/addons`.
  - Module docstring: new path, new pick rule.
  - The `render_lua` headers point at `docs/addons/<addon>.md` for encodings.
- `docs/addons/auctionator.md`: line 47 points at `auctionator.sample.lua`. It gets the "Auctionator" decoding notes from `docs/samples/README.md`.
- `docs/addons/tsm.md`: line 66 points at both TSM samples. It gets the "TSM AppData" and "TSM saved variables" notes and the price-source field table.
- `docs/addons/foreverledger.md`: line 51 points at `foreverledger.sample.lua`. It gets the "ForeverLedger" notes, including the 41-recipe `recipeBook` exception.
- Shared README content: the "Refreshing" command, the anonymization rules (`AltN`, `PlayerN`, `OTHER_PLAYER_KEYS`), and "generated, don't hand-edit". Put it in `AGENTS.md` "Sample data", in 3-4 lines.
- Drop the README's "`tsm-savedvars.lua` is out of step" paragraph. The regen fixes it.
- `AGENTS.md` line 45: point at `docs/addons/*.sample.lua`.
- `docs/samples/`: delete the folder (README plus 4 `.lua` files).

### How to verify

- In WSL: `luacheck Core Data UI Main.lua spec Farminator` and `busted` pass.
- `luac5.1 -p docs/addons/*.sample.lua` is clean.
- `grep -rn "docs/samples" .` matches nothing outside git history.
- A fresh-context agent compares each sample against `WTF/Account/<account>/SavedVariables/*.lua` and `AppData.lua`: same shapes, no real character or player names, row counts match the item set.
- No in-game check is needed. Nothing the addon loads changes (`.pkgmeta` ignores `docs`, `tools` and `spec`).

### Assumptions

- `csvExpense` and `csvIncome` are the only non-item CSVs. If another appears, it gets the same `--keep` treatment.
- Only the owner's machine can regenerate. A cloud agent can do steps 1, 2 and 4, but step 3 needs the game data.
- Never quote character names in docs, chat or the PR.
