-- Fishing lures: itemID -> skill bonus and the minimum base fishing skill needed to apply it.
-- Data adapted from FishMate by AndreiBerkut (MIT License), Data.lua (LURES, LURE_MIN_SKILL).
-- Checked Dec 6 2026 against Forever tooltips, eg https://www.wowhead.com/forever/item=6533
-- ("Requires Fishing (100)", +100). Shiny Bauble 6529 has no requirement, hence minSkill 1.

local _, ns = ...

ns.LURES = {
  [6533] = { bonus = 100, minSkill = 100 }, -- Aquadynamic Fish Attractor
  [6532] = { bonus = 75, minSkill = 100 }, -- Bright Baubles
  [7307] = { bonus = 75, minSkill = 100 }, -- Flesh Eating Worm
  [6530] = { bonus = 50, minSkill = 50 }, -- Nightcrawlers
  [6811] = { bonus = 50, minSkill = 50 }, -- Aquadynamic Fish Lens
  [6529] = { bonus = 25, minSkill = 1 }, -- Shiny Bauble
}
