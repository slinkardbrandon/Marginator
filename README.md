# Marginator

Profit-ranked recipes and a build queue for WoW Forever professions, priced by Auctionator.

> Status: early alpha. The window, tracker and row tint have had little testing in-game.

## What it does

- Opens its own window in place of Blizzard's profession window, listing your recipes from most to least profitable.
- Turns the day's best recipes into a build queue that tracks buying, banking and crafting until each one is ready to list.
- Tints unprofitable and thin-margin recipes in Blizzard's own recipe list.
- Costs a reagent at the cheaper of buying it or crafting it, when the same profession can craft it.
- Ranks slow sellers below recipes that sell, when TradeSkillMaster is loaded.
- Ranks every profession you have opened together, under All professions.
- Lists recipes you haven't learned yet, with what the recipe costs and how many crafts pay it off.

## Requirements

- World of Warcraft Forever (interface 16001).
- [Auctionator](https://www.curseforge.com/wow/addons/auctionator), with a recent scan.
- TradeSkillMaster is optional. With it and its desktop app data, All recipes adds a Sells column and demotes slow sellers.

## Install

Install from CurseForge, or download the zip from GitHub Releases and extract it into `Interface\AddOns`.

## Usage

Open a profession and Marginator's window opens in place of Blizzard's. `/marginator` opens it without a profession.

- The icons down the left pick what it shows: All professions, each profession, Queue, History (the [craft log](#craft-log)) and Settings (the [strategy](#strategies-beta)). The arrow at the bottom shows their names.
- Clicking a profession's icon opens that profession. In combat, professions that aren't open are hidden.
- All professions and each profession have three tabs: Craft today, All recipes and Learn. The window remembers the last one you clicked.
- The right end of the tab row says what is being ranked: the profession, or every profession's icon and skill level. Hover the levels for the names.
- Clicking a recipe row opens it in the recipe pane on the right. See [Recipe pane](#recipe-pane).
- ESC or the corner `x` closes the window and the profession. While you are searching, the first ESC only ends the search.
- Close it on Queue, History, Settings or All professions and it reopens there, unless you open a different profession. This lasts until `/reload`.
- Otherwise it opens on the open profession. With none open, it opens on Queue while a batch is running, else on All professions.
- "Blizzard view" switches to Blizzard's window, and its "Marginator" button switches back. The choice lasts until `/reload`.
- Another player's, a guild's or an NPC's profession stays in Blizzard's window.
- Drag the title bar to move the window and the bottom-right corner to resize it. Size and position stick across `/reload`.

### Search

The box and the "Can make now" button in the title bar search the recipes you know. On All professions that is every profession, otherwise the open one.

- Text finds recipes by name first, then recipes that use a matching ingredient.
- "Can make now" lists only recipes your bags cover right now. The bank does not count, and recipes on cooldown are left out. It works with or without text.
- Results have the same columns as All recipes, plus Can make: how many crafts your bags cover.
- Click a result to open it in the recipe pane. The results stay.
- Clicking a tab, Queue, History or Settings ends the search. So does another profession's icon, unless the open recipe belongs to it.

### All professions

Ranks every profession together, whether or not one is open.

- Marginator saves each profession's recipes when you open it. Open each profession once so it can be included.
- Craft today is one list of up to 8 recipes across all professions, with one gold budget. Hover a row to see its profession.
- All recipes adds a Profession column you can sort by.
- The footer shows when each profession was last saved, or asks you to open one that never was.
- Start batch works the same. Crafting a queued item still needs its profession open.
- A reagent is only counted as craftable by the same profession as the recipe using it.

### Craft today

A short list of what to make and how many. For each recipe it shows the suggested number of crafts, what the reagents for that many cost, and the profit once they sell.

- Hover a row to see why it is on the list: spend, profit, the price it assumes and how many sell per day.
- Click a row to open that recipe in the recipe pane.
- `x` hides a recipe and the next-best one takes its slot.
- "Unhide N" in the footer, left of "Start batch", brings back every recipe you hid in this list.
- Click the Make number to type your own quantity, from 1 to 999. Spend, profit, the footer and "Start batch" all use it. Right-click the number to go back to the suggestion. Cooldown recipes stay at one craft.
- Hidden recipes and typed quantities last until `/reload` or logout. A rescan keeps them.
- The footer totals the spend and profit for the whole list.
- "Start batch" freezes the list into a build queue and switches to the Queue. That is where the shopping, banking and crafting happen.
- Losses, thin margins, slow sellers and recipes on cooldown are left out.
- Recipes that share a cooldown, such as the transmutes, count as one: only the best of them is listed.
- The quantity is a quarter of what sells per day, cut back when the auction house is already crowded, and capped at 20.
- The whole list's reagent spend stays within 85% of your gold. The best pick gets its quantity first; a pick you can't afford one craft of drops off. Typed quantities aren't cut.
- The list is ranked by total profit and holds at most 8 recipes.
- Without TradeSkillMaster there is no sales data, so the quantity shows `?` and the list ranks by profit per craft.
- A footer shows how old the Auctionator scan and the TSM prices are. Past three hours it turns orange and tells you to rescan or `/reload`.

#### Strategies (beta)

The rules above are the Classic strategy, the default. Other presets rank the list differently. Pick one on the Settings page (the gear icon on the left) or with `/marginator preset`.

| Preset | Plays like |
| --- | --- |
| Classic | The rules above: TSM's sales per day, ranked by total profit. |
| Peddler | Your own sales per hour listed, ranked by gold per hour, with your time worth 30g an hour. |
| Merchant Prince | Your own sales per hour listed, ranked by profit, smaller stock of each item. |
| Hermit | Your own sales per hour listed, ranked by gold per hour, with your time worth 100g an hour. Fewer, smaller picks. |

- Each preset is a set of dials. Settings shows the five main ones, and "Advanced" opens the rest. Hover a dial to see what it does.
- Use `-` and `+` to move a dial, or click its value to type a number. Changed dials turn gold and "Custom" lights up. Right-click a value to put it back.
- Picking a preset clears the dials you changed. A dimmed dial does nothing with the current "Demand from" setting.
- The new presets read Marginator's own auction log. Until an item has a few hours of your own listings, they lean on TSM's region data, and the row shows a grey `TSM` tag. The tooltip says how many hours of your own it has.
- An item with neither your own sales nor TSM data is left out, unless it is a cooldown recipe.

### Queue

The build queue holds one batch per character and tracks each recipe until it is ready to list. It has its own icon on the left of the window. While a batch is running and the Queue isn't on screen, a small tracker shows the same rows and errands, so it can follow you to the auction house, a vendor and the bank.

- "Start batch" on Craft today fills it with the current list. A rescan or `/reload` never changes a batch in progress.
- Starting a new batch while the old one has work left asks first.
- Each row shows crafts made against the target, such as `7/20`. Crafts are counted as they land, so selling or mailing the items does not undo them.
- `+` and `-` change a row's target; hold Shift for steps of 5. `x` removes the row. Cooldown recipes stay at one craft.
- The cell beside the count says what the row is waiting for:

| State | Meaning |
| --- | --- |
| `shop` | A reagent still has to be bought. |
| `in bank` | Everything is owned, but some of it is in the bank. |
| `make parts` | A reagent that is cheaper to craft has to be crafted first. Hover the row to see which. |
| `open <profession>` | Your bags cover it, but that profession's window is not open. |
| `cooldown` | The recipe is on cooldown. |
| `not here` | It needs something nearby, such as a Fermenter or an Anvil. |
| `Craft 20` | Your bags cover that many. Click it to craft them. |
| `+12% (18%)` | The target is met and the row sits under "Ready to list". It shows the margin at today's price, with the margin planned at batch start in brackets. |

- Cost, Sale and Profit show each row's money for its whole target. Cost is what the reagents were worth at batch start, Sale is today's cheapest listing after the auction house cut, so the rows add up to the summary's Profit. `?` means the item has no known price. Part rows leave these blank. Sale and Profit update after each Auctionator scan and whenever you open an item's listings at the auction house, here and in the tracker.
- Hover a row for its reagents: how many are needed, how many are in the bank and how many to buy.
- Click a row to open its recipe in the recipe pane. A part row opens the part's recipe.
- Three errand lines cover what is left of the whole batch: what to buy at the auction house, what to buy from a vendor, and what to fetch from your bank.
- "Shop" puts the missing auction reagents on an Auctionator shopping list named "Marginator", with quantities. At the auction house it starts searching straight away.
- With the bank window open, "Withdraw" moves the listed reagents to your bags. It takes whole stacks.
- Parts the batch has to craft first show as indented rows under their item, with their own Craft button. A part of a part sits one step further in. Part rows shrink and disappear as you craft or buy the parts.
- Part rows show `need reagents` while your bags cannot cover even one craft of them.
- "Craft next" crafts the deepest part your bags cover first, then its item. The game crafts one recipe per click, so press it again when each stack finishes.
- To craft the whole queue from one key, bind "Craft next (build queue)" under Key Bindings > AddOns > Marginator and keep pressing it. Pressing it while a stack is still crafting does nothing, so it is safe to spam. It works with the window and the tracker closed.
- Each row shows how long its crafts take, the summary shows the whole queue's crafting time, and a countdown under the summary tracks the stack you just started. `?` means the cast time is unknown.
- Where a reagent comes from is decided when the batch starts and does not change with later prices.
- "Ready to list" is your posting checklist. Remove rows as you post them, or press "Clear" to end the batch.
- A ready row turns orange with a warning icon when today's price means a loss, a margin under your thin threshold, or a possible bait listing. That is a nudge to double-check, not a verdict. Hover it for what you spent, what it returns today and the margins.
- The tracker shows the summary, the countdown, each row's progress, money and state, and the errand lines with Shop and Withdraw. Editing stays on the Queue.
- Click a tracker row to open the window on the Queue.
- The tracker hides when the batch finishes or the Queue is on screen. Its `x` turns it off until the next "Start batch" or `/marginator queue`. Drag its title bar to move it.
- Drag the tracker's bottom-right corner to resize it. Size and position stick across `/reload`.

### All recipes

Every learned recipe with the full numbers.

- Click a column header to sort by it. Click again to flip the direction.
- Click a row to open that recipe in the recipe pane.
- Hover a column header to see what it means.
- When the list is too narrow for every column, Sells hides first, then Margin, Cost, Profession and Skill. Profit always stays.
- Hover a row for market detail: the price it is figured at, market value on your realm, how many sell per day, your own sales, and what recent Auctionator scans saw.
- Recipes with a cooldown, such as transmutes, sit above the "Repeatable" divider. Everything below it can be crafted back to back.
- Slow sellers (under 40% sale rate) are dimmed and drop below the recipes that sell.
- Losses and unpriced recipes sit under their own divider, with slow-selling losses last among the priced ones.

| Column | Meaning |
| --- | --- |
| Skill (arrow) | A craft can raise your skill, in the game's colors: orange always, yellow often, green rarely. No arrow means it can't. Hidden at your current skill cap, such as 225/225. |
| Cost | What the reagents for one craft cost, each at its cheapest source. |
| Profit | Sale price after the auction house cut, minus reagent cost, per craft. |
| Margin | Profit as a percentage of reagent cost. |
| Sells | TSM's region sale rate: the share of posted auctions that sell. |

The list sorts by Profit by default.

| Command | Effect |
| --- | --- |
| `/marginator` | Open or close the window. |
| `/marginator queue` | Turn the build queue tracker on or off. |
| `/marginator debug` | Turn debug logging on or off. Logs go to a chat window named `Debug` if you have one. |
| `/marginator diag` | Print the window's current state once, for bug reports. |
| `/marginator thin <0-100>` | Set the margin, in percent, below which a recipe counts as thin. Default 5. |
| `/marginator slow <0-100>` | Set the sale rate, in percent, below which a recipe counts as a slow seller. Default 40. Needs TSM. |
| `/marginator spike <0-1000>` | Set how far above its usual price, in percent, a listing still sells at the listing. Default 50. `0` always uses the usual price when the listing is higher. |
| `/marginator font <8-24>` | Set the font size. Default 14. Takes effect after `/reload`. |
| `/marginator preset` | Print the current Craft today strategy. |
| `/marginator preset <classic\|peddler\|prince\|hermit>` | Switch the Craft today strategy. Clears any dials you changed. |
| `/marginator dial <name> <number>` | Change one strategy dial, such as `worthOfHour 50` (gold per hour of your time). `/marginator dial` lists them. |
| `/marginator hassle <recipeID> <gold>` | Charge a recipe a hassle tax per craft in the ranking. `0` removes it. |

### Learn

Recipes your character hasn't learned yet, for the open profession, or for every profession under All professions.

- Pay off is the recipe's gold cost divided by its profit per craft, rounded up: "38 crafts". The list sorts by it, fewest first.
- A recipe on a shared cooldown, such as Transmute: Legionite, only counts what it earns over the best recipe you know on that cooldown, since you can only make one of them. Its tooltip shows the cooldown and about how many days it takes to pay off.
- Recipe cost is the cheaper of the recipe item's lowest auction and its vendor price. With neither, the column says how it's found: drop, quest, rep or vendor.
- Skill turns red when the recipe needs more skill than you have. The row stays listed.
- Trend shows the crafted item's daily low over its last 14 scan days. Hover it for each day's price and TSM's market and historical values.
- Unpriced recipes, losses, slow sellers and recipes outclassed by one you know on the same cooldown go under "Hidden (N)" at the bottom. Click it to open or close; it stays as you left it.
- A recipe you learn drops off the list, even if you learn it with the window closed.
- Recipe items come from a map generated from Blizzard's game tables and [wow-classic-items](https://github.com/nexus-devs/wow-classic-items). Rebuild it with `python3 tools/build-recipe-map.py`, which also writes the cooldown table, `Static/Cooldowns.lua`. Corrections to cooldowns go in `Static/CooldownOverrides.lua`.

### Recipe pane

Click a recipe on Craft today, All recipes or Queue and it opens on the right of Marginator's window. The window widens if the pane doesn't fit, and goes back when you close the pane. If you resize it meanwhile, your size stays.

- Reagents show what your bags hold against what the quantity needs, red when short, with bank stock beside it. Hover one for its price and where it comes from.
- Cost, sale price, profit and margin are per item. `?` means a price is unknown.
- Type a quantity, step it with `-` and `+`, or press Max for as many as your bags cover. It starts at 1.
- "Craft" makes that many, or as many as your bags cover: with reagents for 2, typing 3 reads "Craft 2". When it can't craft, the button says why, such as "Needs Anvil".
- For a recipe of a profession that isn't open, the button opens that profession instead. It can't in combat.
- At the auction house, "Search AH" searches the item and its reagents in Auctionator's Shopping tab, and the numbers update from the results. Reagents a vendor sells are left out. Your `Marginator` shopping list isn't touched.
- Crafts from the pane count toward a running batch.
- "Blizzard view" with a recipe open selects it in Blizzard's list, if its profession is open.

### Recipe panel

A panel beside Blizzard's window shows the recipe selected in its list, at today's prices, per item. It only shows in Blizzard view.

- Cost per item, with each reagent's price and where it comes from: vendor, auction or craft.
- Listing now is the cheapest listing. When the price used differs (a spike past the limit), "Priced at" shows the one used. Likely bait also shows the usual price.
- AH cut, profit and break-even per item.
- Break-even is the lowest listing that still covers the reagents after the auction house cut: `ceil(cost / (yield * 0.95))`. Relisting deposits aren't included.
- The `x` hides it until `/marginator panel`.

### Auctionator's Cancelling tab

Auctionator's total on the Cancelling tab counts what buyers pay, so the mail always brings less. Marginator rewrites it to what you get after the auction house cut, for what is on sale and what is pending. A coin icon beside the total marks it as Marginator's; hover it to check.

### Craft log

Every craft from the last 7 days, per character, with its break-even when you made it. The History icon shows it in Marginator's window. The recipe panel's Craft log button and `/marginator log` open it in a window of its own.

- Its own window opens itself at the auction house and closes with it, unless History is already showing. Open or close it by hand and it stays that way.
- Back-to-back crafts of one recipe within 10 minutes share a row, so Create All makes one row.
- Now is the cheapest listing. It updates when you open the item's listings at the auction house, in Blizzard's tabs or Auctionator's. It turns red under break-even and green at or above it.
- Cost is what the reagents were worth when you crafted, not what you paid. Deposits aren't included.
- Clear empties the log after asking.
- Drag its own window by the title bar, and resize it from the bottom-right corner. Size and position stick across `/reload`.

## How profit is calculated

- Revenue is the sell price of the output, times the yield, minus the auction house cut.
- The sell price is the cheapest listing: from the last Auctionator scan, or from the auction house if you've opened that item's listings since. Both tabs and the build queue use this same price.
- A listing up to 50% above the usual price counts as a real spike, like the night before raid reset, and sells at the listing. "Craft today" shows its total in gold, and the tooltip says how far above usual it is. Past the limit, the listing is treated as a fluke and the usual price is used. Change the limit with `/marginator spike`.
- The usual price is your realm's TSM market value. Without TSM, it is the median daily low over Auctionator's last 5 scan days. With neither, the listing is used as is.
- A listing under half of the usual price is flagged as likely bait. Profit still uses the listing, since a patch can drop a whole market for real. The tooltip shows the usual price next to it.
- With nothing listed, an item is priced at the median daily low of your last 5 days of scans, and the tooltip says so. Reagents work the same way.
- Cost is the sum of each reagent at its cheapest known source: vendor, auction or crafting it yourself.
- A recipe with a missing price is listed as unknown, never as zero.

## Limitations

- Vendor prices come from Auctionator's cache, which only knows vendors you have visited.
- Chains only cover recipes of the same profession as the recipe being priced.
- All professions only knows professions you have opened at least once on that character.
- Recipe kinds and vendor costs come from Classic data and may differ on Forever.
- Sale rate needs TradeSkillMaster with its desktop app data.
- Prices are the lowest listing from your last Auctionator scan, or from the item's listings if you've opened them since. Those live prices last until `/reload` or logout. Neither says anything about depth.

## Development

```
luacheck Core Data Integrations UI Main spec
busted
```

Both need Lua 5.1 with `luacheck` and `busted` installed through LuaRocks. CI runs them on every pull request and push to `main`. Per-platform setup notes are in `AGENTS.md`.

To play from a clone, link the repo root into `Interface\AddOns` as `Marginator`. `AGENTS.md` has the exact commands. The release zip doesn't need this.

## License

MIT. See `LICENSE`.
