# Marginator: notes for agents

Marginator is a World of Warcraft addon for the **WoW Forever** client. It opens its own window in place of Blizzard's profession window, ranks recipes by profit using auction prices, and helps buy, bank and craft a batch. See `README.md` for what the player sees and `docs/specs/` for design records.

Read this file before changing code. Most of it is context you cannot get from the repo alone.

## Setting up on a new machine

The owner works on this from several machines. On one that has not been set up, do these in order and say which you could not do.

1. **Clone** the repo anywhere outside the WoW install.
2. **Link it into the game** so the client loads the working tree directly.
   - Windows (PowerShell; elevate only if refused):
     `New-Item -ItemType Junction -Path "<WoW>\_forever_\Interface\AddOns\Marginator" -Target "<repo>"`
   - macOS:
     `ln -s "<repo>" "<WoW>/_forever_/Interface/AddOns/Marginator"`
   - `<WoW>` is usually `C:\Program Files (x86)\World of Warcraft` on Windows and `/Applications/World of Warcraft` on macOS. Ask the owner if it is not there.
   - If `AddOns\Marginator` already exists as a real folder, stop and ask. Do not delete it.
3. **Check the other addons** in the same `AddOns` folder:
   - `Auctionator` is required. Without it Marginator will not load.
   - `TradeSkillMaster` and `TradeSkillMaster_AppHelper` are optional. They need the TSM desktop app running to have data.
   - An agent does not install these. Tell the owner what is missing.
4. **Check the test tooling** as described under "Lint and tests". The game does not need it; only lint and tests do.
5. **Tell the owner what only they can do**: log in, enable the addon, run an Auctionator scan at the auction house, then `/reload`.

What does not come with the repo:

- Auctionator's scan data and vendor price cache are per machine. Prices are empty until the owner scans there.
- Marginator's own settings and any build queue live in that machine's `WTF` saved variables, not in git.
- TSM's market data is downloaded by its desktop app on each machine.

## You cannot run the game

- Nothing here can launch WoW. Lint and unit tests are the only checks an agent can run.
- Never state that something works in-game. Say it is untested and list what the owner should check.
- The owner tests by typing `/reload` in-game and reports back, usually with screenshots.
- To see Lua errors in-game: `/console scriptErrors 1`.
- To probe an API in-game, give the owner a `/dump <expression>` line to paste into chat.

## Sample data

`docs/addons/*.sample.lua` hold real Auctionator, TSM and ForeverLedger data, trimmed to about 10 recipes and anonymized. Read them before guessing at a data shape, especially when you can't reach the game. Each addon doc's "Sample" section explains its encodings.

- They are generated; don't edit them by hand. Refresh with `python3 -I -B tools/snapshot-samples.py` on a machine with the game installed, after a `/reload` or logout.
- The owner's characters become `AltN` and other players `PlayerN`. The script only knows the name fields in `OTHER_PLAYER_KEYS`; add a new one there.
- It writes nothing if a known character name, player name or account ID survives. TSM is optional; ForeverLedger is required because it picks the recipes.

## WoW Forever is newer than your training data

- Forever is a real Blizzard client: interface version `16001`, installed under `_forever_` in the WoW folder.
- It runs vanilla-era content on the modern UI: `ProfessionsFrame`, `C_TradeSkillUI`, `C_Container`, bank tabs, scroll boxes.
- Do not trust memory for what exists on it. Verify, in this order:
  1. Code in this repo that is already confirmed working in-game.
  2. Source of addons installed for Forever, under `<WoW>\_forever_\Interface\AddOns`. Auctionator and TradeSkillMaster both have Forever-specific branches.
  3. A `/dump` probe run by the owner.
- Blizzard's own UI source is not on disk. An unverified Blizzard API must be guarded at runtime (`if C_X and C_X.Y then`).

## How a WoW addon works

- An addon is a folder in `Interface\AddOns` with a `.toc` file of the same name. The `.toc` lists metadata and the Lua files to load, in order.
- Every file receives two varargs: the addon name and a table shared by all of the addon's files. Hence `local _, ns = ...` at the top of each file.
- The language is Lua 5.1. There is no filesystem, network or `require`. The only persistence is saved variables.
- `## SavedVariables: MarginatorDB` makes that global persist. The game reads it before `ADDON_LOADED` fires for the addon and writes it to disk only on logout or `/reload`.
- `## Dependencies` forces another addon to load first. `## OptionalDeps` orders it first only if it is installed.
- Addons otherwise load alphabetically by folder name. `Data/DataAge.lua` relies on Marginator loading after TradeSkillMaster and before TradeSkillMaster_AppHelper.
- Some Blizzard UI loads on demand. `ProfessionsFrame` does not exist until the player first opens a profession, so UI that hooks it is built lazily.
- Code reacts to events registered on a frame. Registering an event name the client does not know throws, so this repo registers through `pcall`.
- Some actions need a hardware event, meaning they must run inside a real click or key press. Crafting, using bank items and anything started from a timer are affected.
- UI is built from frames in Lua. Frame templates such as `WowScrollBoxList` and `UIPanelButtonTemplate` come from Blizzard.

## Other addons

Each addon Marginator reads, or learns from, has its own reference in `docs/addons/`. Read the one you need before touching the code that uses it.

| Addon | Role | Read before changing | Reference |
| --- | --- | --- | --- |
| Auctionator | the one hard dependency: auction prices, vendor prices, price history, shopping lists | `Integrations/Auctionator/`, `Data/Prices.lua`, `Data/Market/`, `Data/Cart/`, `Data/DataAge.lua`, `Data/API.lua` | `docs/addons/auctionator.md` |
| TradeSkillMaster (TSM) | optional: realm market value, region sale rate, the player's own sales | `Integrations/TSM/`, `Data/SaleRate.lua`, `Data/Market/`, `Data/DataAge.lua` | `docs/addons/tsm.md` |
| ForeverLedger | not used at runtime; its source proves which Blizzard patterns work on Forever | any `UI/` or `Data/` code that copies one of its patterns | `docs/addons/foreverledger.md` |

The short version:

- Auctionator's price is the lowest listing at the last scan. Its `GetAuctionPriceByItemID` throws on a non-number ID.
- TSM's `TSM_API.GetCustomPriceValue` rounds to whole numbers. Ask for `"<source> * 1000"` for rates and counts.
- Price from realm TSM sources. TSM has no realm-level sale data; region and realm prices were within about 10% of each other on Dec 31, 2026.
- TSM and ForeverLedger log the player's own sales. Only TSM records expired and cancelled auctions, so only TSM gives a real sale rate.

## Blizzard API notes learned the hard way

- A recipe ID is a spell ID. `UNIT_SPELLCAST_SUCCEEDED` reports it when a craft lands.
- `C_TradeSkillUI.GetAllRecipeIDs` and friends only cover the profession window that is open.
- `C_TradeSkillUI.GetRecipeCooldown` returns nil unless the cooldown is running. "Has a cooldown" has to be inferred.
- `C_TradeSkillUI.CraftRecipe(recipeID, count)` needs a hardware event. One click starts one recipe; a queue cannot craft several recipes from a single click.
- `C_TradeSkillUI.GetRecipeRequirements` reports things a recipe needs nearby, such as a Fermenter or an Anvil, and whether each is met.
- A recipe's `quantityMin` is how many items one craft makes. Revenue, quantities and reagent costs all use it.
- `GetItemCount(itemID, true)` includes the bank. The bank's containers come straight after the bags and the reagent bag.
- Money is always copper. The auction house keeps 5 percent; read the factor from `Auctionator.Constants.AfterAHCut`.
- Item names can be nil until the client has loaded them. Always have a fallback.
- Marginator's windows stay on `MEDIUM` strata, like Blizzard's own, or they would always cover bags and the auction house. If something draws over them, check its strata before raising ours: BetterBlizzFrames' "Increase Aura Frame Strata" puts buffs on `FULLSCREEN`.

## Architecture

| Folder | Role | Rule |
| --- | --- | --- |
| `Core/` | pure logic: profit, ranking, picks, shopping, queue | no WoW globals; everything arrives through a context table |
| `Integrations/` | one guarded call per upstream function: `<Upstream>/<Variant>/`, only `Forever/` today, picked by `.toc` load conditions | the only place an upstream global is read; return the contract's failure value, never throw |
| `Data/` | reshapes what `Integrations/` returns for `Core/` and `UI/` | no upstream globals; call `ns.Integrations`; return nil when a source has nothing |
| `UI/` | frames | no business rules; call into `Core/`; reach Blizzard's frames and APIs through `ns.Integrations.Blizzard` |
| `Main/` | saved variables, events, slash commands | |
| `spec/` | busted tests: `Core/`, golden tests for `Data/` in `spec/data/`, adapter contracts in `spec/integrations/`, lint fences | |

- Each file starts with `local _, ns = ...` and attaches one module to `ns`. `Main/Handlers.lua` uses `local ADDON, ns = ...` for the addon name.
- A large module is a folder, like `UI/Panel/`: its `Init.lua` creates the module table and loads first in the folder's `Manifest.xml`. Files in it share private helpers and state through `<Module>.internal` (and `Batch.state`), never through new globals.
- New logic that can be pure goes in `Core/` with tests written first.
- A missing price is nil and shown as unknown. It is never treated as zero.
- Listings come from `ns.Prices.GetAuctionPrice` and sale prices from `ns.Market.Sale` (`ctx.getSale` in `Core/`). Do not call `Price.Sell` elsewhere.
- When prices change, `ns.RequestPriceRefresh` in `Main/Refresh.lua` redraws every screen that shows one. A new screen with prices goes there; it does not subscribe on its own.
- Before writing a small helper inline, look for one in `Core/` or `UI/Style.lua`.

## Lint and tests

```
luacheck Core Data Integrations UI Main spec
busted
```

- Both need Lua 5.1 with `luacheck` and `busted` from LuaRocks. Run them from the repo root.
- CI (`.github/workflows/ci.yml`) runs exactly these on Ubuntu for every pull request and push to `main`. It is the reference environment.
- This repo is worked on from several machines: plain Windows, Windows with WSL, and macOS. Do not assume any one of them.
- Before running anything, check what the machine has: `busted --version` and `luacheck --version`, then inside WSL if it exists.
- If the tools are missing, say so and ask before installing anything. Do not report lint or tests as passing when they were not run.
- With no local tooling, the fallback is CI: with the owner's go-ahead, push a branch and read the run.
- `spec/helper.lua` loads files the way the game does: it walks `Marginator.toc` and each folder's `Manifest.xml`. `spec/manifest_spec.lua` fails if a `.lua` file is in no manifest.
- When luacheck flags a WoW global, add it to `read_globals` in `.luacheckrc`. Do not relax other rules, and delete unused locals instead of silencing them.

Setup, by platform:

| Platform | Status | Setup |
| --- | --- | --- |
| Ubuntu, Debian, WSL | verified | `sudo apt install lua5.1 liblua5.1-0-dev luarocks build-essential`, then `sudo luarocks --lua-version 5.1 install busted` and the same for `luacheck` |
| macOS | not verified | needs Lua 5.1 or LuaJIT, LuaRocks and the Xcode command line tools; then the two `luarocks install` commands |
| Windows, Smart App Control off | verified | see "Native Windows, verified" below |
| Windows, Smart App Control on | does not work | see "Native Windows, tried" below; use WSL or CI |

- When you get an unverified platform working, replace its row with the exact commands that worked.

Native Windows, tried on 2026-11-30 on Windows 11 with Smart App Control on:

- `winget install BrechtSanders.WinLibs.POSIX.UCRT` (GCC) and `winget install Python.Python.3.13` both install fine. Open a new terminal afterwards so `PATH` picks them up.
- `python -m pip install hererocks`, then `python -m hererocks <dir> --lua 5.1 --luarocks latest --target mingw` compiles Lua 5.1.5.
- hererocks then fails on LuaRocks (`install.bat` is not found). The standalone `luarocks-<version>-windows-64.zip` from luarocks.github.io is the way round that.
- The dead end: Windows refuses to run the freshly built `lua.exe`, with "An Application Control policy has blocked this file". Smart App Control blocks unsigned executables, and the native modules busted compiles would be unsigned too.
- Do not turn Smart App Control off or try to get round it. It is the owner's security setting, and it cannot be turned back on without reinstalling Windows.
- On such a machine, install WSL (`wsl --install`, then the Ubuntu row above) or rely on CI. Check the state with `(Get-MpComputerStatus).SmartAppControlState`.

Native Windows, verified on 2026-12-03 on Windows 11 with Smart App Control off. Only use this on a machine where it is already off; the rule above still stands. Tools live in `%USERPROFILE%\.lua51`, outside the repo:

1. `winget install --id BrechtSanders.WinLibs.POSIX.UCRT -e` and `winget install --id Python.Python.3.13 -e`.
2. `python` may resolve to the Microsoft Store alias, which prints "Python was not found". Call the real one: `$py = "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe"`.
3. `& $py -m pip install --user hererocks`, then `& $py -m hererocks "$env:USERPROFILE\.lua51" --lua 5.1 --luarocks latest --target mingw`. Lua builds; the LuaRocks step fails on `install.bat` as above. Ignore it.
4. Download `luarocks-3.13.0-windows-64.zip` from luarocks.github.io/luarocks/releases and copy `luarocks.exe` and `luarocks-admin.exe` into `%USERPROFILE%\.lua51\bin`.
5. With that `bin` and GCC on `PATH`: `luarocks --lua-dir="$env:USERPROFILE\.lua51" --tree="$env:USERPROFILE\.lua51" install luacheck`, then the same for `busted`. This writes `luacheck.bat` and `busted.bat` into `bin`.
6. Add `%USERPROFILE%\.lua51\bin` to the user `PATH`. In a new terminal, `luacheck` and `busted` run from the repo root.

## What it is for, and decisions already made

The owner wants professions on autopilot: open the window, see the handful of things worth making and how many, buy, craft, list. The goal is paying off the recipes he keeps buying. Judge a feature by whether it shortens that loop.

These were decided with the owner. Do not reopen them without asking.

| Decision | Why |
| --- | --- |
| Two levels of detail: "Craft today" stays short, "All recipes" stays detailed | He found the full list overwhelming day to day, but wants the detail when digging into one item. Do not simplify one or complicate the other. |
| "Craft today" only recommends; the build queue owns shopping, banking, crafting and progress | The tab had grown too many jobs. |
| A queue is frozen when the batch starts | A rescan reshuffled a batch halfway through. |
| Progress is counted from craft events, never guessed from inventory | Stock already held counted as done, and sold items came back. |
| A vendor-sold reagent is always a vendor errand, even when an auction is cheaper | Vials turned up on the auction shopping list. |
| Picks price an item at its cheapest listing, falling back to the usual price (realm `DBMarket`) only past the spike limit, 50% above by default | One optimistic listing inflated profit, but a hard cap at `DBMarket` hid real pre-raid spikes. The tool is for flipping in the moment. See `docs/specs/2026-12-07-spike-limit.md`. |
| Columns show money and percentages, not a blended score | A weighted "Score" column was built and removed; he could not tell what it meant. |
| Auctionator is the only hard dependency | He does not want to rely on other addons. A similar addon, CraftMargin, exists and was deliberately not used. |

Not confirmed in-game as of 2026-12-01. Guard these and ask the owner before building on them:

- `Data/Bank/` Withdraw actually moves reagents.
- `C_TradeSkillUI.CraftRecipe(recipeID, n)` crafts n and not one. TSM clamps it to 1.
- Profession detection for the `open <profession>` state.
- `C_TradeSkillUI.GetRecipeRequirements` behaves on Forever as described above.
- The build queue, now the hub's Queue plus the tracker. Its spec lists the manual checks.
- `ProfessionsFrame.CraftingPage.RecipeList:SelectRecipe` selecting a recipe without taint on Create.
- The hub (`UI/Hub/`) in combat, and opening another profession from it. The owner said on 2026-12-28 that the hub and recipe pane work in normal use, but has not reported on every manual check in `docs/specs/2026-12-27-hub-window-shell.md`, `docs/specs/2026-12-28-hub-recipe-pane.md` and `docs/specs/2026-12-28-hub-history-page.md`.

## Adding a feature

1. Anything that touches more than one folder gets a spec first, in `docs/specs/YYYY-MM-DD-<name>.md`. The build queue spec is the model: data shapes, function contracts, UI states, tests, manual checks.
2. Build `Core/` first with tests, then `Data/`, then `UI/`.
3. A new file goes in its folder's `Manifest.xml`. Order in the `.toc` and the manifests is load order.
4. The same change updates `README.md` when the player would notice it. Do not edit `CHANGELOG.md`; release-please writes it from commit messages.
5. Finish by listing what the owner has to check in-game. Lint and tests passing is not "works".

## Splitting work between agents

- `Core/` plus its spec file is self-contained and fully testable. It is the safe thing to hand to a subagent or a smaller model, and several can run at once if each owns its own files.
- `Data/` and `UI/` call APIs nobody here can run. Give them to the strongest model available, and tell it to check each call against the installed addon source first.
- These files are touched by almost every feature, so they get one writer at a time: `Main/`, every `Manifest.xml`, the `Init.lua` of `UI/Panel/`, `UI/Batch/` and `UI/QueueView/`, `UI/Panel/Build.lua`, `UI/Panel/Render.lua`, `Marginator.toc`, `spec/helper.lua`, `.luacheckrc`, `README.md`, `CHANGELOG.md`. When fanning out, let the workers write new files and have one agent do the wiring afterwards.
- A brief for a worker names its files, the contract it must meet, the lint and test commands, and that it must not commit. It also says the game cannot be run.
- A worker reports what it ran and what it could not verify. Read its diff before repeating its claims.

## Working agreements

- Do not commit or push unless the owner asks. Never add co-author or tool-attribution lines.
- No em dashes anywhere: code, comments, docs, commit messages.
- The owner's game loads this folder directly through a directory junction. A saved file is live on the next `/reload`, so do not leave the tree in a broken state between steps.
- Releases are cut by merging the release PR that release-please keeps open. That tags the version, and the BigWigsMods packager uploads the zip to CurseForge and GitHub Releases. `.pkgmeta` controls what ships.
- `feat:` and `fix:` commit subjects become the player's changelog, so write them for players. Use `refactor:`, `chore:`, `ci:`, `test:` or `docs:` for anything a player would not notice.
- `docs/specs/2026-11-30-marginator-v1.md` is the original plan and is partly out of date. The code and the newest spec win.
