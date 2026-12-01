# Changelog

All notable changes to Marginator are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Profit and ranking core with unit tests.
- "Craft today" tab: a short list of what to make, with a suggested quantity and total profit.
- Docked panel beside the profession window, sortable by cost, profit, margin and sale rate.
- Red and orange tint on loss and thin-margin rows in the recipe list.
- Craft-versus-buy costing for reagents the open profession can make.
- Optional sale-rate weighting from TradeSkillMaster.
- Cooldown recipes grouped above a divider.
- Slow sellers (under 40% sale rate) dimmed and ranked below recipes that sell; losses under their own divider.
- Spend column, reagent breakdown and Auctionator shopping lists (per recipe or for the whole list) on "Craft today".
- Vendor and bank errand lines, a bank Withdraw button, per-recipe craft state and a "Craft next" button on "Craft today".
- Progress tracking on "Craft today": crafted items count toward each recipe's target, and errands cover only what is left.
- Recipes that need something nearby, such as a Fermenter, are skipped by "Craft next" until you are next to one.
- Draggable panel with a saved position, and `/marginator dock` to reset it.
- Data age footer on "Craft today", with a rescan or reload prompt once prices are over three hours old.
- Column header tooltips.
- Row tooltip market detail: realm market value, profit at that price, sold per day, your own sales and recent scan history.
- `/marginator` commands for visibility, thin threshold, font size and panel offset.
