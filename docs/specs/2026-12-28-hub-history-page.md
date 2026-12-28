# History page in the hub

> Spec session: 2026-12-28
> Issue: #38, second part of its spec 2. Branch: `feat/hub-history`.
> Builds on `2026-12-27-hub-window-shell.md` and `2026-12-28-hub-recipe-pane.md`.

## Summary

- The rail's History entry shows the craft log in the hub instead of opening a pop-up.
- The pop-up stays for relisting at the auction house, restyled to match the hub.
- The "Marginator" button on Blizzard's profession window becomes easy to click.

## Out of scope

| Left out | Where it goes |
| --- | --- |
| Title bar search | Its own spec. Its behavior is not confirmed. |
| Restyling the recipe panel | Rest of spec 2 |
| Craft log storage and rules (`Core/CraftLog.lua`) | No change |

## Key decisions

| Decision | Why |
| --- | --- |
| The pop-up stays. `/marginator log`, the recipe panel's button and the auction house open it. | Owner, Dec 28. The hub is often closed while relisting. |
| The pop-up takes the hub's title bar, outline, colors and buttons, and drags by its title bar. | Owner, Dec 28. |
| The build queue tracker gets the same look and drags by its title bar. The queue's buttons go flat, on the Queue page too. | Owner, Dec 28. |
| Closed on History, the hub reopens there, by the same rule as Queue and All. | Owner, Dec 28. |
| If the auction house or bank closes the profession, the hub stays on History. | Owner, Dec 28. Landing would leave the page being read. |
| The pop-up does not open itself at the auction house while the hub shows History. | Owner, Dec 28. The same list would show twice. |
| An open recipe pane stays on History. | Same as Queue. |

## Terms

- **Entry** gains a fourth kind, `history`.
- **History**: the hub page. **Craft log window**: the pop-up. Both show the craft log.

## Core/Hub.lua

| Function | Change |
| --- | --- |
| `Hub.Tabs(kind)` | `{ "history" }` for `history` |
| `Hub.TabFor(kind, tab)` | New. The tab whose content shows: an entry's only tab, else `tab`. |
| `Hub.OnProfessionClosed(facts)` | New fact `entryKind`. Returns `"stay"` instead of `"land"` when it is `history`. |
| `Hub.Land`, `Hub.Scope`, `Pane.KeepOnLand` | No code change. Tests pin `history`. |

`Hub.Scope` stays non-nil on History, so crafts are still logged there.

## UI

- `UI/CraftLogList.lua` (new, `ns.CraftLogList`) owns the headings, rows, scroll box, empty label and the Clear prompt.
  - `Create(parent)` returns `{ frame, scrollBar }`. The caller anchors `frame`. It refreshes on every show.
  - `ClearButton(parent)` returns a Clear button for the caller to anchor.
  - `Refresh()` redraws every list on screen. Crafts, price scans and Clear all call it.
- `UI/CraftLogWindow.lua` keeps the pop-up's frame, size, position and auction house rules.
- `UI/Style.lua` gains `Style.FlatButton`, `Style.SetEnabled`, `Style.Window` and `Style.TitleBar`, moved out of `UI/Hub/Frame.lua`. The hub, pop-up and tracker share them.
- `UI/Panel/Build.lua` creates the page, with Clear at the left of the heading row. `UI/Panel/Render.lua` shows it on the `history` tab.
- `UI/Hub/Rail.lua` selects History like Queue.
- `UI/Hub/Takeover.lua` acts on `"stay"` by showing the current entry again.

## The switch button

- Likely cause: Blizzard's title strip shares the close button's frame level and covers all but the bottom few pixels. This is from memory, not checked on Forever.
- Fix: `ProfessionsFrame`'s level + 600, the offset TSM uses for its button on the same title bar.

## Tests

`spec/hub_spec.lua`:

1. Closed on History, the hub returns there, and still lands on a different profession.
2. A profession closing at the auction house or bank leaves History up. Anywhere else the hub closes.
3. History ranks the open profession, or every one when none is open.
4. History shows one tab of its own.
5. Queue and History show their own tab whatever tab was last clicked. Other entries show that tab.

`spec/pane_spec.lua`:

6. History keeps the open recipe.

## What the owner checks in-game

Run `/console scriptErrors 1` first.

- [ ] The "Marginator" button on Blizzard's window clicks anywhere on its face.
- [ ] History lights up on the rail and shows the log, with nothing popping up.
- [ ] Clear asks first, then empties the page and the pop-up.
- [ ] A craft made while on History shows up on the page.
- [ ] Opening the auction house on History keeps the page, and the pop-up stays away.
- [ ] Opening it with the hub closed, or on another entry, opens the pop-up.
- [ ] Closing the hub on History and pressing the profession key reopens it on History.
- [ ] The pop-up matches the hub, drags by its title bar, and keeps its size and position across `/reload`.
- [ ] The tracker matches the hub, drags by its title bar, and Shop and Withdraw still work.
- [ ] On the Queue page, Craft next, Clear, Shop and Withdraw work and grey out when they have nothing to do.
- [ ] The hub's title bar and buttons look the same as before.
