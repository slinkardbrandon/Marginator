# Marginator

Profit-ranked recipes beside the WoW Forever profession window, priced by Auctionator.

> Status: in development. The profit and ranking core is written; the in-game panel is not built yet.

## What it does

- Docks a panel beside the default profession window that lists your recipes from most to least profitable.
- Tints unprofitable and thin-margin recipes in Blizzard's own recipe list.
- Costs a reagent at the cheaper of buying it or crafting it, when the same profession can craft it.
- Weights the ranking by sale rate when TradeSkillMaster is loaded.

## Requirements

- World of Warcraft Forever (interface 16001).
- [Auctionator](https://www.curseforge.com/wow/addons/auctionator), with a recent scan.
- TradeSkillMaster is optional. With it and its desktop app data, the panel adds Sale rate and Score columns.

## Install

Install from CurseForge, or download the zip from GitHub Releases and extract it into `Interface\AddOns`.

## Usage

- Open a profession window. The panel appears to its right.
- Click a column header to sort by it. Click again to flip the direction.
- Click a row to select that recipe in the profession window.

| Command | Effect |
| --- | --- |
| `/marginator` | Show or hide the panel. |
| `/marginator thin <0-100>` | Set the margin, in percent, below which a recipe counts as thin. Default 5. |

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
luacheck Core spec
busted
```

Both need Lua 5.1 with `luacheck` and `busted` installed through LuaRocks. CI runs them on every pull request.

## License

MIT. See `LICENSE`.
