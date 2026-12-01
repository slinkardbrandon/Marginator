# Marginator

Profit-ranked recipes beside the WoW Forever profession window, priced by Auctionator.

> Status: early alpha. The panel and row tint work in-game but have had little testing.

## What it does

- Docks a panel beside the default profession window that lists your recipes from most to least profitable.
- Tints unprofitable and thin-margin recipes in Blizzard's own recipe list.
- Costs a reagent at the cheaper of buying it or crafting it, when the same profession can craft it.
- Ranks slow sellers below recipes that sell, when TradeSkillMaster is loaded.

## Requirements

- World of Warcraft Forever (interface 16001).
- [Auctionator](https://www.curseforge.com/wow/addons/auctionator), with a recent scan.
- TradeSkillMaster is optional. With it and its desktop app data, the panel adds a Sells column and demotes slow sellers.

## Install

Install from CurseForge, or download the zip from GitHub Releases and extract it into `Interface\AddOns`.

## Usage

Open a profession window. The panel appears to its right, with two tabs.

### Craft today

A short list of what to make and how many. For each recipe it shows the suggested number of crafts, what the reagents for that many cost, and the profit once they sell.

- Hover a row to see every reagent it needs and how many you still have to buy.
- Right-click a row to put its missing reagents on an Auctionator shopping list, with quantities.
- "Shop all" does the same for the whole list. The list is named "Marginator" and sits on Auctionator's Shopping tab; at the auction house it starts searching straight away.
- Vendor reagents and anything already in your bags or bank are left off the shopping list.
- The footer lists what to pick up from a vendor for the whole list, such as vials, and what to fetch from your bank. Both update as your bags change.
- With the bank window open, "Withdraw" moves those reagents to your bags. It takes whole stacks.
- Each row's last cell shows where that recipe stands: `shop`, `in bank`, or `Craft 20` once your bags cover it. Click it to craft.
- The list tracks what you have already made. The Make column counts up (`7/20`) and shows a tick when a recipe is finished, and finished crafts stop asking for reagents.
- Made items count wherever they are: bags, bank, and with TradeSkillMaster your mailbox and active auctions too. Posting a batch does not put it back on the to-do list.
- "Craft next" crafts the first ready recipe on the list. The game crafts one recipe per click, so click it again when each one finishes.
- A recipe that needs something nearby, such as a Fermenter or an Anvil, shows `not here` until you are standing next to one. "Craft next" skips it and moves on.
- Drag the panel by its background to move it. `/marginator dock` snaps it back beside the profession window.

- An item is priced at the lower of its cheapest listing and your realm's TSM market value, so one optimistic listing cannot inflate it.
- Losses, thin margins, slow sellers and recipes on cooldown are left out.
- The quantity is a quarter of what sells per day, cut back when the auction house is already crowded, and capped at 20.
- The list is ranked by total profit and holds at most 8 recipes.
- Without TradeSkillMaster there is no sales data, so the quantity shows `?` and the list ranks by profit per craft.
- A footer shows how old the Auctionator scan and the TSM prices are. Past three hours it turns orange and tells you to rescan or `/reload`.

### All recipes

Every learned recipe with the full numbers.

- Click a column header to sort by it. Click again to flip the direction.
- Click a row to select that recipe in the profession window.
- Hover a column header to see what it means.
- Hover a row for market detail: market value on your realm, profit at that price, how many sell per day, your own sales, and what recent Auctionator scans saw.
- Recipes with a cooldown, such as transmutes, sit above the "Repeatable" divider. Everything below it can be crafted back to back.
- Slow sellers (under 40% sale rate) are dimmed and drop below the recipes that sell.
- Losses and unpriced recipes sit under their own divider, with slow-selling losses last among the priced ones.

| Column | Meaning |
| --- | --- |
| Cost | What the reagents for one craft cost, each at its cheapest source. |
| Profit | Sale price after the auction house cut, minus reagent cost, per craft. |
| Margin | Profit as a percentage of reagent cost. |
| Sells | TSM's region sale rate: the share of posted auctions that sell. |

The list sorts by Profit by default.

| Command | Effect |
| --- | --- |
| `/marginator` | Show or hide the panel. |
| `/marginator dock` | Snap a moved panel back beside the profession window. |
| `/marginator thin <0-100>` | Set the margin, in percent, below which a recipe counts as thin. Default 5. |
| `/marginator slow <0-100>` | Set the sale rate, in percent, below which a recipe counts as a slow seller. Default 40. Needs TSM. |
| `/marginator font <8-24>` | Set the panel's font size. Default 14. Takes effect after `/reload`. |
| `/marginator offset <pixels>` | Move the panel left or right of the profession window's edge. Default 56, which clears the profession tabs. |

## How profit is calculated

- Revenue is the Auctionator price of the output, times the yield, minus the auction house cut.
- Cost is the sum of each reagent at its cheapest known source: vendor, auction or crafting it yourself.
- A recipe with a missing price is listed as unknown, never as zero.

## Limitations

- Vendor prices come from Auctionator's cache, which only knows vendors you have visited.
- Chains only cover recipes in the profession window that is open.
- Sale rate needs TradeSkillMaster with its desktop app data.
- Prices are the lowest listing from your last Auctionator scan. They say nothing about depth.

## Development

```
luacheck Core Data UI Main.lua spec
busted
```

Both need Lua 5.1 with `luacheck` and `busted` installed through LuaRocks. CI runs them on every pull request.

## License

MIT. See `LICENSE`.
