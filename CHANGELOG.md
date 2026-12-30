# Changelog

All notable changes to Marginator are documented here. release-please writes new entries from commit messages.

## [0.2.0](https://github.com/slinkardbrandon/Marginator/compare/v0.1.0...v0.2.0) (2026-12-30)


### Added

* search recipes by name or ingredient in the hub ([0bc047a](https://github.com/slinkardbrandon/Marginator/commit/0bc047a8a677567090f94039dec879654410ada8))
* search recipes by name or ingredient in the hub, with a "Can make now" filter ([4aae16f](https://github.com/slinkardbrandon/Marginator/commit/4aae16fad51db9d7608ef8942178f3d986ed64d8))
* update prices from the auction house listings you open ([b4ead85](https://github.com/slinkardbrandon/Marginator/commit/b4ead850ffc383b8fe180d839eb30817739f12fc))
* update prices from the auction house listings you open ([f4a272c](https://github.com/slinkardbrandon/Marginator/commit/f4a272c1679e110bd5a31af6b2aaaa8bbd7eea71))


### Fixed

* update the queue and tracker prices after an auction scan ([69beae4](https://github.com/slinkardbrandon/Marginator/commit/69beae4edf8160dd02ed88ae5399c48c0cc16520))

## 0.1.0

### Added

- Marginator has its own window, which opens in place of Blizzard's profession window. Icons on the left switch between All professions, each profession, Queue and History. It can be moved and resized, and remembers both.
- "Blizzard view" switches to Blizzard's profession window, and a "Marginator" button there switches back. The choice lasts until `/reload`.
- Closing the window on Queue, History or All professions reopens it there, until `/reload`.
- Recipe pane: clicking a recipe on Craft today, All recipes or Queue opens it beside the list, with its reagents, prices per item, a quantity box and Craft. It no longer switches to Blizzard's window.
- Recipe pane: "Search AH" searches the item and its reagents in Auctionator, which refreshes the numbers.
- All recipes: columns now fit the width of the list. Spare width widens them, and a narrow list hides Sells first, then Margin, Cost and Profession, instead of squeezing the recipe name.
- Auctionator's Cancelling tab: the total on sale and pending now shows what you get after the auction house cut, marked with Marginator's coin icon.
- Build queue: each row shows Cost, Sale and Profit for its whole target, under a header, on the Queue tab and the tracker. The tracker starts wider to fit them.
- Craft today: "Unhide N" in the footer brings back recipes hidden with `x`, without a `/reload`.
- The build queue tracker and the queue's buttons match the look of Marginator's window. The tracker now drags by its title bar.
- The build queue tracker resizes from its bottom-right corner and remembers its size.
- The craft log resizes from its bottom-right corner and remembers its size.
- Recipe panel beside the profession window: the selected recipe's cost, AH cut, profit and break-even per item at today's prices. `/marginator panel` turns it on or off.
- Craft log: crafts from the last 7 days with break-even at craft time against today's listing. History shows it in Marginator's window. At the auction house it opens in a window of its own, in the same style; `/marginator log` opens that anywhere.
- Cooldown groups: recipes that share a cooldown, such as the Alchemy transmutes, now count as one. Craft today and the build queue suggest only the best of each group, and cooldown recipes stay at one craft even when the client hasn't reported the cooldown yet.
- Learn tab: a cooldown recipe pays off on what it earns over the best recipe you already know on the same cooldown. One that earns nothing more goes under "Shares a cooldown with a better recipe you know", and the tooltip shows the cooldown length and roughly how many days it takes to pay off.
- Learn tab: recipes you haven't learned, ranked by how many crafts pay off the recipe. Recipe cost is the cheaper of its lowest auction and its vendor price. Unpriced, losing and slow-selling recipes sit under a collapsed "Hidden" section, and a 14 day trend shows each product's daily low.
- The overlay opens on the profession book page too, ranking every profession you have opened at least once in one Craft today list, All recipes (with a Profession column) and Queue.
- Each profession's recipes are saved per character whenever its window opens, learned or not, so the book page and Learn tab work without that profession open.
- `/marginator debug` logs overlay events, and `/marginator diag` prints the overlay's state plus why each recipe was left out of Craft today.
- "Craft today" quantities are capped so the batch spends at most 85% of your gold.
- `MarginatorAPI`, a global other addons can use to price an item the way Marginator does.
- Profit and ranking core with unit tests.
- "Craft today" tab: a short list of what to make, with a suggested quantity and total profit.
- Docked panel beside the profession window, sortable by cost, profit, margin and sale rate.
- Red and orange tint on loss and thin-margin rows in the recipe list.
- Craft-versus-buy costing for reagents the open profession can make.
- Optional sale-rate weighting from TradeSkillMaster.
- Cooldown recipes grouped above a divider.
- Slow sellers (under 40% sale rate) dimmed and ranked below recipes that sell; losses under their own divider.
- Spend column and a "Start batch" button on "Craft today".
- Build queue: a window of its own holding one batch per character, started from "Craft today" and opened with `/marginator queue`.
- Build queue rows count each craft as it lands, with editable targets, removable rows and a "Ready to list" section for finished recipes.
- Build queue errands: an Auctionator shopping list, vendor and bank lines, a bank Withdraw button, per-recipe craft state and a "Craft next" button.
- Reagent sources are fixed when a batch starts, so a price change cannot rewrite the shopping list mid-batch.
- Recipes that need something nearby, such as a Fermenter, are skipped by "Craft next" until you are next to one.
- Build queue part rows: parts to craft first show indented under their item, each with its own Craft button.
- "Craft next" crafts the deepest part first and has a key binding ("Craft next (build queue)"), so one key walks the whole queue.
- Build queue craft times: per row, a total for the queue and a live countdown for the stack in progress.
- Draggable panel with a saved position, and `/marginator dock` to reset it.
- Data age footer on "Craft today", with a rescan or reload prompt once prices are over three hours old.
- Column header tooltips.
- Row tooltip market detail: realm market value, profit at that price, sold per day, your own sales and recent scan history.
- `/marginator` commands for visibility, thin threshold, font size and panel offset.
- "Ready to list" rows show the margin at today's price next to the planned margin, with a double-check nudge on a loss, a thin margin or a possible bait listing.
- A listing under half of its usual price is flagged as possible bait and priced at the usual price instead.
- "Craft today" rows can be hidden with `x`, and the Make number can be clicked to type a quantity. Both last until `/reload`.

### Fixed

- The profession book no longer lists recipes twice, once with a blank profession. Saved duplicates are removed on the next load.
- The overlay starts below the rank bar, so the window title no longer clips its tabs, and Auctionator's "To Craft / Profit" text no longer draws on top of it.

### Changed

- The window replaces the overlay and its coin tab. ESC closes it along with the profession.
- The tracker now shows whenever the Queue isn't on screen, and clicking one of its rows always opens the Queue.
- The recipe panel only shows beside Blizzard's own window.
- Rows in every list, the tracker and the craft log have a thin line under them and a softer gold highlight under the mouse.
- Build queue: the summary now spans up to four lines (ready and crafts, time left, spend, profit), so the craft time no longer runs off the edge. Planned profit only shows, as "(was X)", when today's listings have moved it.
- Prices are today-first everywhere: with nothing listed, an item or reagent is priced at the median daily low of your last 5 days of scans instead of showing as unknown. The craft log's "Now" uses the same rule.
- A listing far under its usual price is still flagged as likely bait, but profit, Craft today and the queue now price at the listing, not the usual price. A patch can drop a whole market for real, and the old rule kept recommending crafts that lose money. Tooltips show the usual price next to it, and ready items show profit at the usual price too.
- A listing up to 50% above its usual price now sells at the listing instead of being capped, so pre-raid spikes show up. "Craft today" shows those totals in gold. `/marginator spike <0-1000>` sets the limit; `0` restores the old cap.
- Marginator now lays an overlay over the profession window's crafting page instead of docking a panel beside it. A coin tab on the strip shared with other addons opens and closes it, and the window remembers it.
- The build queue window is gone. The queue is now the overlay's Queue tab, and a small tracker shows the running batch while the overlay is closed.
- Clicking a recipe row closes the overlay and selects the recipe in Blizzard's list.
- `/marginator queue` turns the tracker on or off.

### Removed

- `/marginator dock`, `/marginator offset` and the saved panel position: nothing docks anymore.

- "All recipes", "Craft today" and the build queue share one sell price: the cheapest listing capped at its usual price, so one recipe no longer shows two profits.
- The usual price falls back to the median of recent Auctionator scans when TSM is not installed.
- The row tooltip drops "Profit at market value"; "Priced at" now shows the price profit uses.
