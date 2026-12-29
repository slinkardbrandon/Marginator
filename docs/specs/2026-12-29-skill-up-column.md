# Skill-up column

All recipes did not say which crafts still raise a profession's skill. A sortable column of arrow icons now does. Built on the recipe table from `2026-12-29-hub-recipe-search.md`.

## Decisions

| Decision | Why |
| --- | --- |
| A column, not a colored recipe name | The name's color already means profit, thin, loss or unpriced. |
| An arrow in the game's colors: orange, yellow or green. Nothing for grey or unknown. | Owner, Dec 29: an icon beats words. |
| Atlases `Professions-Icon-Skill-High`, `-Medium` and `-Low` | Owner, Dec 29: the game's own icons. All three are in the atlas table of build 1.60.1.71619. |
| Far left, headed by the orange icon, 5px before the name | Owner, Dec 29. The word "Skill" made the column three times as wide as its arrows. Divider labels still start at the edge. |
| Hidden when no listed recipe can give a point | It is noise once a profession is capped. |
| At the current cap nothing counts, even orange: 75/75, 225/225 and 300/300 hide it, 50/75 and 225/300 show it | Owner, Dec 29. A craft gives no point until the next rank is trained. |
| Sorting by it also orders unpriced recipes; the profit sections stay | Low level recipes are mostly unpriced. |
| Craft today is unchanged | It stays short, and it is about profit. |

## Data

- `C_TradeSkillUI.GetRecipeInfo(id).relativeDifficulty`: 0 orange, 1 yellow, 2 green, 3 grey. TSM and ForeverLedger both read it on Forever.
- `recipe.difficulty` is that raw value, and goes in snapshots.
- `recipe.skillUp` is `SkillUp.Level(difficulty, rank, maxRank)`: 3, 2, 1 or nil. Worked out on each read, never saved.
- `Snapshot.FORMAT` makes older snapshots save again the next time each profession is opened. Until then their rows on All professions have no arrow.

## What the owner checks in-game

- [ ] Cooking shows the arrows, and their colors match Blizzard's view.
- [ ] A craft that turns a recipe yellow, green or grey updates its row without a `/reload`.
- [ ] Clicking the header arrow puts orange first within each section, unpriced ones included.
- [ ] A capped profession has no arrows and no arrow header.
- [ ] All professions shows it after opening each profession once.
- [ ] The columns still fit with the recipe pane open and in a narrow window.
