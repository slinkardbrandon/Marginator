<!--
  Created with spec
  Author: Brandon Slinkard <slinkardbrandon@gmail.com>
-->

# Craft today strategies (beta)

> Spec session: 2026-12-31
> Four PRs, in order. Each PR is its own branch off `main`: `feat/auction-log`, `feat/strategy-engine`, `feat/strategy-settings`, `feat/strategy-backtest`.

## Summary

- Craft today ranks with one fixed formula fed by TSM region sold-per-day, which is badly off on Forever (Phalanx: 709.8/day region, x0.25 = 177 suggested; owner sells 24-85/day).
- We replace it with a staged engine: demand, quantity, time cost, net gold, rank. Presets set its dials; every dial is gold or time.
- Demand comes from an auction log Marginator records itself. A backtest checks presets against real sales.
- Classic, the default preset, reproduces today's picks exactly. Nothing changes for the player until they pick another preset.

## Out of scope

| Left out | Why |
| --- | --- |
| Reading ForeverLedger at runtime | Most players don't have it. Only the one-off backport script reads it. |
| Rolling up events older than 28 days | Owner: unneeded complexity for now. Old events are dropped. |
| Ranking by return on gold spent | Owner chose net gold and gold per hour only. |
| Hour-of-day and day-of-week effects | No usable data: Auctionator stores one row per day; sale mail times show when mail was looted. |
| Replacing ForeverLedger | Future goal. The log's shape should not block it. |
| Changing the vendor-errand rule | Decided rule (AGENTS.md). Research found vendor Crystal Vials cost 0.075g vs 0.045g at auction; flagged only. |

## Key Decisions

| Decision | Why |
| --- | --- |
| 4 PRs: log, engine, settings page, backtest | The log ships first so it collects real data while the rest is built. |
| Classic is rebuilt on the new engine and must match `Picks.Select` exactly | A Classic that just calls the old code would make the match test vacuous. |
| Rank by net gold; "ranking goal" can switch to gold per hour | Both are gold. No blended unitless score (AGENTS.md: the Score column was removed). |
| Demand is units sold per hour listed | All posts are 2h; a calendar day counts hours the owner never listed. |
| Hours listed = clock time with at least one unit of the item up | Overlapping posts (list 5, list 5, list 7) must not add their times together. |
| The log counts units per item, never per auction | Sale mail names an item, not an auction; Forever auction IDs change on reload. |
| Little own data blends toward TSM region x share, and the row shows a badge | Owner wants to see when a number is TSM's guess, not their own history. |
| Deposits are measured from the money drop at post | Calculating needs the AH open and the commodity flag; Forever's cancel refund is unconfirmed. |
| Log keeps 28 days of raw events, then drops them | Enough to tune on one window and check on another. |
| Only items some known recipe makes are logged | Owner only cares about sales of things he crafts. |
| Main dials: Worth of an hour, Patience, Coin held back, Picks on the board, Ranking goal | Everything else starts under Advanced until the backtest shows it changes picks. |
| Fantasy names on screen, gold math in the tooltip | Owner wants the UI fantasy-leaning but readable. |

## Terms Clarified

- **Auction log**: Marginator's per-character record of posts, sales, cancels and expiries, in units, for crafted items. _Avoid_: ledger, sales log
- **Lot**: one post: an item, a unit count, a time and a duration. Sales, cancels and expiries take units out of an item's open lots, oldest first. _Avoid_: auction (an auction ID is not durable)
- **Hours listed**: clock time an item had at least one unit in an open lot. _Avoid_: exposure, auction hours
- **Churn**: units cancelled or expired, out of units posted.
- **Strategy**: the engine run with one set of dial values. **Preset**: a named strategy (Classic, Peddler, Merchant Prince, Hermit). Changing any dial makes it **Custom**.
- **Net gold**: profit on the units expected to sell, minus deposits expected lost, minus time spent x Worth of an hour, minus hassle.

## Research findings (Dec 31 snapshot of the owner's saved variables)

These are measured snapshots, not durable facts.

- TSM has no realm-level sale data on Forever. Region is `Forever-US`; the realm key is `PvP-Alliance`. Region and realm prices sit within about 10%, which contradicts `docs/addons/tsm.md` ("several times higher"). Fix that doc line in PR 1.
- TSM's region sale rate is 0.34-0.52 for every item checked, so it can't tell items apart. Region sold-per-day ranks roughly right; its size is wrong.
- TSM's sales log undercounts (Phalanx: 249 units vs ForeverLedger 683). TSM records cancels; it has no deposits per item.
- Auctionator keeps one row per item per day (`h`, `l`, `a` = most units listed that day) for 21 days. No sales, sellers or hours.
- Deposits lost came to 90.4g from Nov 13 to Dec 30, 0.4% of sales. Churn mostly costs time: 170 Titans posts in 2.5h on Dec 31, about 20 sold.
- W53 profit per craft: Titans about 0.9g, Wisdom 0.6g, Supreme Power 0.3g, Phalanx 0.07g, Gift of Arthas 0.05-0.08g.
- Item IDs: Gift of Arthas 9088, Titans 13510, Wisdom 13511, Supreme Power 13512, Draught of Water Walking 8827, Elixir of Fortitude 250334, Greater Fortitude 250335, Phalanx 250329.

## Auction events on Forever (verified in installed addon source, not in-game)

Paths are under `<WoW>\_forever_\Interface\AddOns\`. FL = ForeverLedger.

| Event | How | Source |
| --- | --- | --- |
| Post | `hooksecurefunc` on `C_AuctionHouse.PostItem(item, duration, quantity, bid, buyout)` and `PostCommodity(item, duration, quantity, unitPrice)`; item ID via `C_Item.GetItemID(itemLocation)` | FL `Auctions.lua:241-255`, TSM `LibTSMWoW/Source/API/AuctionHouse.lua:660-666` |
| Post confirmed | `AUCTION_HOUSE_AUCTION_CREATED` within 5s; a multi-quantity `PostItem` finishes on `AUCTION_MULTISELL_UPDATE` (created == total) | TSM `AuctionHouseWrapper.lua:190-204` |
| Deposit | `GetMoney()` at the hook; the drop since then is the deposit, read when the post is confirmed or, when the gold has not left yet, at the next `PLAYER_MONEY` within 5s. Reading only at confirmation measured none of 111 posts on Dec 31 | FL `Auctions.lua:256-267` |
| Duration | Index 1/2/3 means 2/8/24h on Forever | FL `Deposits.lua:8-9` |
| Cancel | `hooksecurefunc` on `C_AuctionHouse.CancelAuction(auctionID)`; map the ID to the last owned-auctions snapshot for item and units | TSM `AuctionHouse.lua:243-249`, FL `Auctions.lua:136-138` |
| `AUCTION_CANCELED` | Also fires when an auction sells. Only trust it when matched to a pending cancel | TSM `AuctionHouseWrapper.lua:1008-1016` |
| Owned auctions | `C_AuctionHouse.QueryOwnedAuctions(sorts)`, wait for `OWNED_AUCTIONS_UPDATED`, read `GetNumOwnedAuctions()` / `GetOwnedAuctionInfo(i)`: `auctionID, itemKey.itemID, quantity, status` (0 active, 1 sold). Only at an open AH; ignore updates when closed | FL `Auctions.lua:39-56, 114-138, 361-363` |
| Partial fill | The open row's `quantity` shrinks, and each buyer gets a sold row of their own under the same `auctionID` (seen in FL's saved lists, Dec 31). Sold rows leave once their gold is mailed | FL `Auctions.lua:169-174` |
| Sale notice | `AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION` with `Enum.AuctionHouseNotification.AuctionSold` (item name), or `CHAT_MSG_SYSTEM` matching `ERR_AUCTION_SOLD_S`. Name only | TSM `AuctionHouse.lua:485-490, 738-751`, FL `History.lua:875-883` |
| Sale mail | `GetInboxInvoiceInfo(i)`: `type, itemName, playerName, bid, buyout, deposit, consignment, _, etaHour, etaMin, count`; `type == "seller"` is a sale; `bid` is gross, `consignment` the cut, `count` the units | TSM `Inbox.lua:90, 128-135` |
| Expired mail | No invoice; subject matches `AUCTION_EXPIRED_MAIL_SUBJECT` with `%s` stripped | TSM `Inbox.lua:44-45, 160-168` |
| When to record mail | On loot: `hooksecurefunc` on `TakeInboxMoney` and `AutoLootMailItem`. Never replace the globals (taint) | FL `History.lua:931-932` |
| Mail time | `now + (daysLeft - 30) * 86400`, day resolution | TSM `Mail.lua:188` |

- Owned-auction calls and the notice need the AH open. Wrap every unverified call in `pcall`, as FL does.
- Auction IDs change on reload. Never store one in saved variables.

## Data shapes

```
MarginatorDB.auctionLogs[characterKey] = AuctionLog
AuctionLog = { events = { Event, ... } }   -- oldest first
Event = {
  at       = number,         -- epoch seconds
  kind     = "post"|"sale"|"cancel"|"expire",
  itemID   = number,
  units    = number,         -- whole number > 0
  duration = number|nil,     -- post only, seconds (7200, 28800, 86400)
  price    = number|nil,     -- copper per unit. Post: buyout / units for PostItem, unitPrice for PostCommodity. Sale: gross / units
  deposit  = number|nil,     -- post only, copper paid; nil when not measured
  gross    = number|nil,     -- sale only, copper before the cut
  cut      = number|nil,     -- sale only, copper AH cut
  mailed   = number|nil,     -- live sale only: how many of its units a sale mail has matched
  source   = "live"|"mail"|"backport",
}
MarginatorDB.strategy = { preset = "classic", dials = { [dialName] = value } }   -- PR 2
```

- `characterKey` is `ns.CharKey()` (`Main/Storage.lua`): `"<Name>-<Realm>"`, e.g. `"Mrs Poppy-PvP"`.
- Money dials (`worthOfHour`, `hassle`) are stored in gold and converted to copper (x 10000) inside `Core/Strategy/Rank.lua`.

## Function contracts

### PR 1: `Core/AuctionLog.lua` (pure)

- `AuctionLog.MAX_AGE = 28 * 86400`; `AuctionLog.MATCH_AGE = 30 * 86400` (how far back a mail may match a live sale).
- `AuctionLog.Record(log, event, now, crafted)`: appends the event if `crafted[event.itemID]` is true, `units >= 1` and `kind` is known; then prunes. Returns true when recorded.
- `AuctionLog.RecordMailSale(log, mail, now, crafted)`, `mail = { itemID, units, gross, cut, at }`:
  - Walks live sales of `itemID` with `at >= now - MATCH_AGE`, oldest first, where `mailed < units`. Each takes as many of the mail's units as it has unmatched, adds them to `mailed`, and gets `gross` and `cut` filled in proportionally to its units (floor; the last match takes the remainder).
  - A nil `mailed` counts as 0. A live sale filled by two mails adds the second mail's share to its `gross` and `cut`.
  - Units left over are recorded as a new `source = "mail"` sale at `mail.at`.
  - Returns the number of units recorded as new.
- `AuctionLog.Prune(log, now)`: drops events with `now - at > MAX_AGE`, the same form as `CraftLog.Prune`.
- `AuctionLog.Lots(log, itemID)`: replays the item's events, oldest first, into lots `{ at, units, remaining, endAt }`.
  - A post opens a lot with `remaining = units`, `price = post.price` and `endAt = at + duration`.
  - A sale, cancel or expire takes units from the oldest lot with `remaining > 0`, moving on to the next lot when one runs out. It ignores `at` when choosing, because mail times are day resolution and can land before the post.
  - When a close brings a lot's `remaining` to 0, `endAt` becomes `min(endAt, max(close.at, lot.at))`.
  - Units with no open lot left are dropped from the lot math. `Summary` still counts them.
- `AuctionLog.Summary(log, itemID, from, to)`: counts the item's events with `from <= at < to` into `{ posted, posts, sold, cancelled, expired, churned, deposits, depositUnits, gross, cut, hoursListed }`. `posted` is post units and `posts` is post events. `churned = cancelled + expired`. `deposits` and `depositUnits` cover only posts with a measured deposit. `hoursListed = HoursListed(log, itemID, from, to)`.
- `AuctionLog.HoursListed(log, itemID, from, to)`: the length of the union of every lot's `[at, endAt]`, clipped to `[from, to]`, in hours.
- `AuctionLog.Daily(log, itemID, now, days)`: a list of `days` buckets `{ age, sold, hours, posted, posts, churned, deposits, depositUnits }`. Bucket `age = k` covers `[now - (k + 1) * 86400, now - k * 86400)`. Rolling 24h buckets avoid time zones. `hours` is `HoursListed` over that bucket. `churned` is cancelled plus expired units. `deposits` sums only posts with a measured deposit, and `depositUnits` counts those posts' units.
- `AuctionLog.Crafted(recipes)`: a set `{ [outputItemID] = true }`.
- `AuctionLog.TrackOwned(track, rows, now, cancels)`: takes each `OwnedAuctions()` list of one auction house visit. `track` starts as `{}` and is kept between calls. Returns `{ { kind, itemID, units } }` to record, and whether an auction is missing without an answer yet.
  - Rows are added up per `auctionID`. A sale is the growth in units sold, so a sold row is counted once however often it is listed.
  - The first look at an auction only sets its starting point. Units already sold come in by mail.
  - An open auction that leaves the list is a cancel of its remaining units: at once when its ID is in `cancels`, else when it is still gone `GONE_CONFIRM` (10) seconds later. One that may have run out of time gives nothing; its expired mail records it.

### PR 1: `Integrations/Blizzard/Forever/` (guarded)

- `AuctionHouse.lua` today only reads listing prices. The player's own auctions go in a new `OwnAuctions.lua`, and mail goes in `Mail.lua`.
- `OwnAuctions.lua`:
  - `HookPosts(fn)`, with `fn(itemID, units, durationSeconds, unitPrice)`, called from secure hooks on `PostItem` and `PostCommodity`. Contract kind `none`.
  - `HookCancel(fn)`, with `fn(auctionID)`. Contract kind `none`.
  - `QueryOwned()`. Kind `none`.
  - `OwnedAuctions()`, returning `{ { auctionID, itemID, units, status, left } }`. Kind `list`.
  - A live sale's `price` is the `price` of the oldest lot of that item with `remaining > 0`, read before the sale is recorded, so the adapter needs no buyout field.
- `Mail.lua`:
  - `HookMailLoot(fn)`, with `fn(index)`, called from secure hooks on `TakeInboxMoney`, `TakeInboxItem` and `AutoLootMailItem`. `hooksecurefunc` runs after the call; ForeverLedger reads the invoice in the same post-hook (`ForeverLedger/History.lua:931-932`), so do the same. This is unverified in-game: if `Invoice` or `Attachment` returns nil there, print one debug line through `ns.Debug` so the owner can report it. Kind `none`.
  - `Invoice(index)`, returning `{ type, itemName, gross = bid, cut = consignment, units = count }` or nil. Kind `value`.
  - `Header(index)`, returning `{ subject, money, daysLeft }` or nil. Kind `value`.
  - `Attachment(index)`, returning `{ itemID, units }` from `GetInboxItem(index, 1)` (name, itemID, texture, count) or nil. Kind `value`.
  - `ExpiredSubject()`, returning `AUCTION_EXPIRED_MAIL_SUBJECT` with `%s` stripped, or nil. Kind `value`.
- Add each to `spec/integrations/contracts.lua` and `.luacheckrc` `read_globals`.

### PR 1: `Main/AuctionEvents.lua`, `Main/Storage.lua`, `Main/Events.lua`

- `Main/Events.lua` dispatches one function per event from `handlers[event]`, and `ADDON_LOADED` (`Main/Handlers.lua`) and `AUCTION_HOUSE_SHOW` (`Main/CraftEvents.lua`) already have one. Never redefine an existing handler. `Main/AuctionEvents.lua` defines `ns.AuctionEvents = { OnAddonLoaded, OnAuctionHouseShow }`, and those two existing handlers call them (at the end of `ADDON_LOADED` after saved variables init, and inside `AUCTION_HOUSE_SHOW`).
- `AuctionEvents.lua` defines handlers only for events nobody handles today: `AUCTION_HOUSE_AUCTION_CREATED`, `AUCTION_MULTISELL_UPDATE`, `AUCTION_CANCELED`, `OWNED_AUCTIONS_UPDATED`, `MAIL_SHOW`.
- It loads in `Main/Manifest.xml` after `CraftEvents.lua` and before `Events.lua`.
- `Main/SavedVariables.lua`: `MarginatorDB.auctionLogs = MarginatorDB.auctionLogs or {}`.
- `ns.GetAuctionLog()` in `Storage.lua`, like `ns.GetCraftLog`, creating `{ events = {} }` when missing.
- The crafted set comes from `AuctionLog.Crafted(ns.Snapshot.Merge(ns.Snapshot.All()))`, rebuilt on `ADDON_LOADED` and at the end of `capture()` in `Data/Snapshot/Capture.lua` (one call to `ns.RebuildCraftedSet`, defined in `Main/AuctionEvents.lua`). `ns.Recipes.Read()` is not used, because it is empty away from a profession window.
- Name to ID: built from the crafted set through `ns.Integrations.Blizzard.ItemName`. Skip nil names, and rebuild once when a mail name misses.
- Post: the hook stores a pending post with `GetMoney()`. It's recorded on `AUCTION_HOUSE_AUCTION_CREATED`, or `AUCTION_MULTISELL_UPDATE` with created == total, within 5s; a pending post with no confirmation is dropped. The deposit is the money drop since the hook, read at confirmation or at the next `PLAYER_MONEY`, or nil if another post was pending at the same time.
- Cancel: the hook adds the ID to `pendingCancels` for 30s. `TrackOwned` records the cancel when the auction leaves the owned list, with or without the hook. `AUCTION_CANCELED` only asks for the list again.
- Call `QueryOwned()` after each confirmed post and each recorded cancel, so the snapshot knows new auction IDs.
- Live sale: only from `AuctionLog.TrackOwned` at an open AH, recorded at `time()`. Updates while the AH is closed are ignored. The sale notice by name is not used.
- Sale mail: `type == "seller"` goes to `RecordMailSale`, with `at = time() + (daysLeft - 30) * 86400`, never later than now.
- Expired mail: a subject matching `ExpiredSubject()` records an expire with `Attachment(index)`'s item and units, at the backdated time.
- One mail can be looted more than once: both hooks fire, and a slow mail is asked for again (doubled on Jan 1). Skip a mail already handled this mailbox visit, keyed by index, inbox counts, subject, gross and units; clear the set on `MAIL_SHOW`. The inbox count drops once a mail is gone, so identical mails still count.
- Owned-auction updates go through `AuctionLog.TrackOwned`. Its `track` is reset on `AUCTION_HOUSE_SHOW`.
- Register `AUCTION_HOUSE_AUCTION_CREATED`, `AUCTION_MULTISELL_UPDATE`, `AUCTION_CANCELED`, `OWNED_AUCTIONS_UPDATED` and `MAIL_SHOW` in the `Main/Events.lua` list. `OnAuctionHouseShow` resets the previous snapshot and calls `QueryOwned()`.

### PR 1: `tools/backport-auctions.py`

- Reads every account under `<WoW>\_forever_\WTF\Account`:
  - TSM: keys matching `@internalData@csvSales`, `@internalData@csvExpired` and `@internalData@csvCancelled`, found the way `tsm_csvs` in `tools/snapshot-samples.py` finds them. Columns: `itemString` (`i:<itemID>`), `stackSize`, `quantity` (units), `price` (copper per unit, sales only), `player`, `time`.
  - ForeverLedger: `sales`.
- Reuses `read_saved_variables` from `tools/snapshot-samples.py`, imported with `importlib`.
- Character key: ForeverLedger's character key is already `"Mrs Poppy-PvP"`. A TSM row's `player` is matched to the name part (before the last `-`) of the keys in `MarginatorDB.snapshots`; a name matching zero or several keys is skipped with a printed warning. Only keys present in `MarginatorDB.snapshots` are written.
- Crafted set: the output item IDs in `MarginatorDB.snapshots`.
- Dedupe:
  - Rows that are identical across accounts collapse to one.
  - A ForeverLedger sale and a TSM sale of the same item, the same units, within 1 day of each other, are one sale; keep ForeverLedger's money.
  - Only TSM supplies cancels and expiries.
- Each backported close gets a matching 2h post at its own time minus 2h, because history has no post times.
- Writes events from the last 28 days, `source = "backport"`, and replaces any existing backport events for that character.
- To avoid counting a sale twice once the live recorder has run, it writes only backport events with `at` before the character's oldest non-backport event. The merged list is sorted by `at`, oldest first.
- Writing: the script parses the whole `Marginator.lua`, sets `MarginatorDB.auctionLogs`, and writes it back with a small Lua serializer in the script (tables, strings with escapes, integers, floats, booleans). The game rewrites the file in its own format on the next logout.
- Safety:
  - It refuses to run while `Wow.exe` is running (`tasklist` through `cmd.exe /c` from WSL).
  - It copies `Marginator.lua` to `Marginator.lua.bak-<timestamp>` first.
  - `--dry-run --out <path>` writes elsewhere and prints counts per item.
- Tests: `tools/test_backport.py` (`python3 -I -B -m unittest`) covers a serializer round-trip and both dedupe rules. CI doesn't run these, so say so in the PR.

### PR 2: `Core/Strategy/`

Load order: a new `Core/Strategy/Manifest.xml` lists `Init`, `Presets`, `Demand`, `Quantity`, `TimeCost`, `Rank`, `Run`. `Core/Manifest.xml` includes it (`<Include file="Strategy\Manifest.xml"/>`, the way `UI/Manifest.xml` includes `Panel/`) right before `Picks.lua`. `Core/Rank.lua` already exists and is unrelated; the new one is `ns.Strategy.Rank`. Every cross-module call (`ns.Picks.Evaluate` from `Run`, `ns.Strategy.*` from `Picks`) is looked up at call time, never captured at file load.

- `Presets.lua`:
  - `Strategy.PRESETS = { classic, peddler, merchantPrince, hermit }`, each a full dial table from the table below.
  - `Strategy.Resolve(saved)` copies the preset, overlays `saved.dials` (unknown names ignored), and returns that dial table with two more fields, `preset` (the key) and `custom` (true when any saved dial differs from the preset). A nil saved table, or an unknown preset name, falls back to `classic`.
- Dial lookup: `Strategy.Dial(ctx, name)` returns `ctx[name]` if non-nil, else `ctx.strategy and ctx.strategy[name]` if non-nil, else `PRESETS.classic[name]`. `Strategy.Dials(ctx)` returns the full resolved table. This is how today's `ctx.marketShare`, `floodDays`, `maxQuantity` and `maxPicks` keep working, which `picks_spec` relies on.
- `Demand.lua`, `Demand.Estimate(market, dials)`, where `market` is `GetForPicks`'s table:
  - `tsmDaily` returns `{ perDay = market.soldPerDay }`. `fromTSM` stays nil, so no badge.
  - `ownHourly`:
    - Weights: `w = 0.5 ^ (age / dials.patienceDays)` for each `market.own` bucket, with whole-day `age`.
    - `H = sum w*hours` and `S = sum w*sold`. `own = S / H` when `H > 0`.
    - `prior = soldPerDay * dials.marketShare / 24`, or nil without TSM.
    - `perHour`:
      - `(own*H + prior*K) / (H + K)` when both exist, with `K = dials.confidenceHours`.
      - `own` when there's no prior.
      - `prior` when `H == 0`.
      - nil when there's neither.
    - Returns `{ perHour, ownHours = H, fromTSM = prior ~= nil and H < K }`.
- `Quantity.lua`, `Strategy.Quantity(recipe, market, ctx)` returns `quantity, flooded, demand`. `Picks.Evaluate` calls it instead of its local `suggestQuantity`. It adds to the pick: `demandPerHour = demand.perHour` (units sold per hour listed), `fromTSM = demand.fromTSM`, `own = Strategy.SumOwn(market.own)` (the buckets summed into one `Daily`-shaped table, or nil), and `castMs = ctx.getCastTime and ctx.getCastTime(recipe.id)`.
  - `tsmDaily`: today's `suggestQuantity`, moved here unchanged.
  - `ownHourly`:
    - Cooldown recipe: 1.
    - nil `perHour`: nil, and `Picks.Evaluate` rejects the recipe with "no demand" unless it is on a cooldown (quantity 1).
    - Otherwise `math.floor(perHour * dials.sellingHours / yield + 0.5)`, then `min(that, math.floor(dials.positionLimit / yield), dials.maxQuantity)`. There's no flood cut, since own sales already reflect competition.
  - `< 1` gives "no demand" in both models. Overrides and budget work as today.
- `TimeCost.lua`, `TimeCost.Hours(crafts, yield, castMs, log, dials)` returns `hours, churn`:
  - `churn = min(churned / posted, 0.9)`, or 0 with nothing posted.
  - `unitsPerPost = posted / posts`, or `dials.defaultUnitsPerPost`.
  - `posts = crafts * yield / unitsPerPost / (1 - churn)`.
  - Hours = `(castMs or 0) * crafts / 3.6e6 + posts * dials.secondsPerPost / 3600`.
  - `log` is `pick.own`; nil means no log data.
- `Rank.lua`, `Rank.Net(pick, ctx, dials)`, ranking on the suggested quantity (`q = suggested or 1`), as `rankTotal` does today:
  - `tsmDaily`: `net = profit * q`, with hours from `TimeCost` and no churn or deposit terms. With Classic's `worthOfHour = 0` and `hassle = {}`, net equals today's `rankTotal`.
  - `ownHourly`:
    - `expectedUnits = min(q * yield, demandPerHour * sellingHours)`, or `q * yield` when `demandPerHour` is nil (a cooldown pick); `craftsSold = expectedUnits / yield`.
    - `churnedUnits = q * yield * churn / (1 - churn)`.
    - `depositPerUnit = deposits / depositUnits`, or 0.
    - `net = profit * craftsSold - churnedUnits * depositPerUnit - hours * worthOfHour * 10000 - q * (hassle[recipeID] or 0) * 10000`.
  - `goldPerHour = net / max(hours, 1/60)`. `goal = "net"` sorts by `net`; `"perHour"` sorts by `goldPerHour`. Ties sort by recipe name, as today.
- `Run.lua`, `Strategy.Run(results, ctx)`: today's `Picks.Select` steps (dismissed, evaluate, sort, cooldown groups, limit, budget with `RESERVE` from `Dial(ctx, "reserve")`). It returns `selected, skipped`, with `net`, `hours` and `goldPerHour` added to each pick (it already carries `demandPerHour` and `fromTSM` from `Evaluate`).
- `Core/Picks.lua`: `Picks.Select(results, ctx)` becomes `return ns.Strategy.Run(results, ctx)`. `Picks.Evaluate`, `Picks.ClampOverride`, `Picks.RESERVE` and `Picks.MAX_OVERRIDE` stay.
- `Data/Market/ForPicks.lua`: `Market.GetForPicks(itemID, dials)`. When `dials` and `dials.demandModel == "ownHourly"`, it adds `own = AuctionLog.Daily(ns.GetAuctionLog(), itemID, time(), dials.lookbackDays)`, so Classic does no extra work. `Picks.Evaluate` calls `ctx.getMarket(recipe.outputItemID, Strategy.Dials(ctx))`.
- `Main/Refresh.lua`: `ctx.strategy = Strategy.Resolve(MarginatorDB.strategy)` and `ctx.getCastTime = ns.Recipes.CastTime`.
- `Main/SavedVariables.lua`: `MarginatorDB.strategy = MarginatorDB.strategy or { preset = "classic", dials = {} }`.
- `Main/Slash.lua`:
  - `/marginator preset <classic|peddler|prince|hermit>`, where `prince` maps to `merchantPrince`. It clears dial overrides.
  - `/marginator dial <name> <number>` sets one numeric override; an unknown or non-numeric dial name prints the list of dial names.
  - `/marginator hassle <recipeID> <gold>` sets one hassle entry; `0` removes it.
  - `/marginator preset` alone prints the current one.
- Badge: when `pick.fromTSM` is true, `UI/Panel/PickRows.lua` shows a small "TSM" tag. `PickTooltip.lua` adds "Based on TSM's region data: you have N hours listed of your own."

### Starting dial values (tune with the backtest)

| Dial | Screen name | Unit | Classic | Peddler | Merchant Prince | Hermit |
| --- | --- | --- | --- | --- | --- | --- |
| `worthOfHour` | Worth of an hour | gold per hour | 0 | 30 | 0 | 100 |
| `patienceDays` | Patience | days, half-life | 7 | 3 | 7 | 7 |
| `reserve` | Coin held back | share of gold | 0.15 | 0.15 | 0.10 | 0.25 |
| `maxPicks` | Picks on the board | count | 8 | 8 | 6 | 5 |
| `goal` | Ranking goal | `net`/`perHour` | net | perHour | net | perHour |
| `demandModel` | (advanced) | | tsmDaily | ownHourly | ownHourly | ownHourly |
| `lookbackDays` | (advanced) | days, max 28 | 14 | 14 | 14 | 14 |
| `confidenceHours` | Trust in your own sales | hours | 4 | 4 | 4 | 4 |
| `sellingHours` | Selling session | hours | 2 | 2 | 2 | 2 |
| `positionLimit` | Most of one item | units | 400 | 80 | 40 | 20 |
| `secondsPerPost` | Time per post | seconds | 0 | 5 | 5 | 10 |
| `defaultUnitsPerPost` | (advanced) | units | 5 | 5 | 1 | 5 |
| `hassle` | Hassle tax | gold per craft, keyed by recipeID | {} | {} | {} | {} |
| `marketShare`, `floodDays`, `maxQuantity` | (advanced) | | 0.25, 3, 20 | 0.25, 3, 20 | 0.25, 3, 20 | 0.25, 3, 20 |

Classic ignores the dials its `tsmDaily` model doesn't read.

### PR 3: Settings page

- `Core/Hub.lua`: new entry kind `"settings"` with its own tab (`OWN_TABS.settings = { "settings" }`). Its rail icon sits after History.
- `UI/Settings/`:
  - A preset row with one button each. Custom lights up when a dial has been edited.
  - The 5 main dials, then a collapsed "Advanced" section with the rest.
  - Each dial shows its value in gold or time, with a tooltip saying what it does.
- Writes `MarginatorDB.strategy`, then calls `ns.RequestRefresh`.
- `README.md` gets a short "Strategies" section.

### PR 4: Backtest

- `Data/Backtest.lua`, `Backtest.Input(dayStarts)`, builds the input from the whole auction log, the craft log, and Auctionator day rows. `ns.Integrations.Auctionator.PriceHistory(itemID, 21)` gives each item's low (`l`, else `h`) for that day as its listing. TSM values are today's, flagged as such.
- `Core/Backtest.lua`, `Backtest.Run(input, dials)`:
  - `input = { log, craftLog, days = { { start, prices, recipes } } }`.
  - For each day, `Run` itself filters `log` to events with `at < day.start` before estimating demand.
  - Forecast check: predicted units per hour listed vs actual (events in `[start, start + 86400)`), for items listed that day.
  - Replay: the strategy's picks vs the craft log that day.
  - Returns `{ days = { { forecast, picks, realGold, projectedGold } }, realGold, projectedGold }`. `realGold` sums net gold from the player's own sales of crafted items that day. `projectedGold` sums the strategy picks' net.
- A Settings section called "Try it on past days". It shows both reports for each preset.
- `spec/backtest_spec.lua` runs on `docs/addons/marginator.sample.lua`. `tools/snapshot-samples.py` generates that sample from the owner's backported log, trimmed like the other samples.

## Test Cases

### PR 1: `spec/auctionlog_spec.lua`, in this order
- records a post, a live sale, a cancel and an expiry for a crafted item
- does not record an event for an item outside the crafted set
- ignores an event with 0 units or an unknown kind
- drops events older than 28 days on the next record
- 20 posted, 3 sold, 17 cancelled 40 minutes later: Summary gives 3 sold and 17 churned, HoursListed about 0.67
- overlapping 2h posts of 5, 5, 7 and 5 at 0, 60, 120 and 180s, with 2 cancelled at 30 minutes: 22 posted, 2 churned, HoursListed 2.05 (the union, 0 to 7380s), not 8
- a lot with no close is listed until `at + duration`, never longer
- a sale mail timed before its post still closes that post's lot
- a repost of cancelled units is a new post and adds no sold units
- a mail for 5 units after live sales of 3 and 4 fills money on the 3 and 2 of the 4, and records nothing new
- a mail with more units than the unmatched live sales records the extra as a mail sale
- TrackOwned: a partial fill of 20 to 17 gives a sale of 3
- TrackOwned: a sold row under a shared ID is counted once across repeated lists
- TrackOwned: a vanished auction gives a cancel of what was left, unless it came back or ran out of time
- Daily buckets hours and sales by rolling 24h age
- `spec/integrations/`: every new adapter returns its failure value when the API is missing

### PR 2: `spec/strategy_spec.lua` and `spec/picks_spec.lua`
- every existing `picks_spec` case passes unchanged through the new `Picks.Select`
- Classic `Rank.Net` equals `rankTotal` for a pick with and without an override
- legacy oracle (write after the Resolve, Dial and Rank.Net tests): copy today's `Core/Picks.lua` into `spec/fixtures/legacy_picks.lua`, before any change, as a function that takes `ns` and returns its `Picks` table instead of assigning `ns.Picks`. `spec/fixtures/` is outside the folders `manifest_spec` checks. Over 200 seeded cases, Classic must equal it on each pick's recipe ID order, `quantity`, `suggested`, `overridden`, `flooded`, `budgetCapped`, `spend`, `total` and `rankTotal`, and on the `skipped` table. The cases vary listed price, usual price, soldPerDay, available, yield, money, overrides, dismissed, cooldown groups and maxPicks.
- Classic picks carry no `fromTSM`, so no row gets a badge
- `Resolve` with a nil or unknown preset returns Classic; a dial override sets `custom`
- `ctx.maxPicks` overrides the strategy's `maxPicks`
- demand with 0 hours listed uses the TSM prior and sets `fromTSM`
- demand with 40 hours listed at an own rate of 10/h, prior 20/h and `confidenceHours = 4` gives about 10.9/h and clears `fromTSM`
- demand with own hours but no TSM uses the own rate and leaves `fromTSM` false
- ownHourly with no own data and no TSM rejects the recipe as "no demand"; a cooldown recipe still gets 1
- a sale 14 days old weighs a quarter of today's with `patienceDays = 7`
- `ownHourly` quantity: demand 100/h, `sellingHours = 2`, yield 5, `positionLimit = 40` gives 8 crafts (not 40, and under `maxQuantity = 20`)
- TimeCost with churn 0.5 doubles the post count of churn 0
- TimeCost with churn 1.0 stays finite
- a high-churn item (8 posts per unit sold, more profit per craft) ranks first at `worthOfHour = 0` and below a fast seller at `worthOfHour = 100`
- goal `perHour` ranks a quick small earner above a slow big one that `net` ranks first
- a hassle tax on one recipe lowers only that recipe's net

### PR 3
- the settings entry has its own tab and no recipe tabs (`hub_spec`)

### PR 4
- adding events after a day's start does not change that day's predicted rate
- `realGold` equals the sum of the player's sales net for the day, whatever the picks project
- items not listed that day get no forecast row

## Implementation Plan

### Approach
1. PR 1: auction log core, adapters, event wiring, backport script; fix the `docs/addons/tsm.md` realm-price line.
2. PR 2: copy today's `Picks.lua` into the legacy oracle first, then build `Core/Strategy/` until Classic matches it; wire `ctx.strategy`, saved variables, slash commands and the badge.
3. PR 3: settings rail entry and page.
4. PR 4: backtest input builder, core, page section and the sample-backed test.

### Files to touch
- PR 1:
  - Core: `Core/AuctionLog.lua`, `Core/Manifest.xml`.
  - Data: `Data/Snapshot/Capture.lua` (one call to rebuild the crafted set).
  - Integrations: `Integrations/Blizzard/Forever/OwnAuctions.lua`, `Mail.lua` and that folder's `Manifest.xml`.
  - Main: `Main/AuctionEvents.lua`, `Main/Storage.lua`, `Main/Events.lua`, `Main/Handlers.lua`, `Main/CraftEvents.lua`, `Main/Manifest.xml`, `Main/SavedVariables.lua`.
  - Specs: `spec/auctionlog_spec.lua`, `spec/integrations/contracts.lua`.
  - Tools: `tools/backport-auctions.py`, `tools/test_backport.py`.
  - Other: `.luacheckrc`, `docs/addons/tsm.md`.
- PR 2:
  - Core: `Core/Strategy/*.lua` (with `Quantity.lua`), `Core/Manifest.xml`, `Core/Picks.lua`.
  - Data and Main: `Data/Market/ForPicks.lua`, `Main/Refresh.lua`, `Main/SavedVariables.lua`, `Main/Slash.lua`.
  - UI: `UI/Panel/PickRows.lua`, `UI/Panel/PickTooltip.lua`.
  - Specs: `spec/strategy_spec.lua`, `spec/fixtures/legacy_picks.lua`, `spec/helper.lua` (`helper.ctx` forwards `strategy`, `getCastTime` and the market `own` field).
  - Docs: `README.md`.
- PR 3:
  - Core: `Core/Hub.lua`.
  - UI: `UI/Hub/Rail.lua`, `UI/Settings/*.lua`, `UI/Manifest.xml`.
  - Specs: `spec/hub_spec.lua`.
  - Docs: `README.md`.
- PR 4:
  - Data: `Data/Backtest.lua`.
  - Core: `Core/Backtest.lua`.
  - UI: `UI/Settings/Backtest.lua`.
  - Tools and sample: `tools/snapshot-samples.py`, `docs/addons/marginator.sample.lua`.
  - Specs: `spec/backtest_spec.lua`.

### How to verify
- `luacheck Core Data Integrations UI Main spec` and `busted` pass after each PR, run in WSL.
- PR 1 in-game: post in overlapping batches, let some sell, cancel some, loot the mail, then `/dump MarginatorDB.auctionLogs`.
- PR 1: run the backport with `--dry-run --out` and inspect counts against the research numbers above.
- PR 2 in-game: Classic shows the same list as before. `/marginator preset peddler` reorders it and shows badges on TSM-only rows.

### Assumptions
- Mail lives 30 days on Forever, so `daysLeft` backdating works as it does in TSM and ForeverLedger.
- A cancel may or may not refund part of the deposit. Measuring the money drop covers both.
- Backported history has no post times, so one 2h post per backported close stands in.
- Sales while away from the AH are only known from mail, so their lots stay listed until `at + duration`. That undercounts the hourly rate for fast sellers posted and left.
