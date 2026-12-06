local _, ns = ...

-- Classic herb nodes: GatherMate2 node ID -> the herb it yields.
-- Hand-entered and unverified on WoW Forever. The owner spot-checks with /dump C_Item.GetItemInfo(<id>).
-- Sources: node IDs from GatherMate2 Constants.lua ("Herb Gathering"); item IDs and required
-- Herbalism skill are the standard Classic values (wowhead.com/classic).
-- Byproduct herbs (Swiftthistle, Wildvine) are not nodes of their own and are left out.
-- Forever-only nodes 4401 Demonsage and 4402 Marefoil are left out until the owner dumps their item IDs.
ns.HERBS = {
  [401] = { itemID = 2447, skill = 1, name = "Peacebloom" },
  [402] = { itemID = 765, skill = 1, name = "Silverleaf" },
  [403] = { itemID = 2449, skill = 15, name = "Earthroot" },
  [404] = { itemID = 785, skill = 50, name = "Mageroyal" },
  [405] = { itemID = 2450, skill = 70, name = "Briarthorn" },
  [407] = { itemID = 3820, skill = 85, name = "Stranglekelp" },
  [408] = { itemID = 2453, skill = 100, name = "Bruiseweed" },
  [409] = { itemID = 3355, skill = 115, name = "Wild Steelbloom" },
  [410] = { itemID = 3369, skill = 120, name = "Grave Moss" },
  [411] = { itemID = 3356, skill = 125, name = "Kingsblood" },
  [412] = { itemID = 3357, skill = 150, name = "Liferoot" },
  [413] = { itemID = 3818, skill = 160, name = "Fadeleaf" },
  [414] = { itemID = 3821, skill = 170, name = "Goldthorn" },
  [415] = { itemID = 3358, skill = 185, name = "Khadgar's Whisker" },
  [416] = { itemID = 3819, skill = 195, name = "Wintersbite" },
  [417] = { itemID = 4625, skill = 205, name = "Firebloom" },
  [418] = { itemID = 8831, skill = 210, name = "Purple Lotus" },
  [420] = { itemID = 8836, skill = 220, name = "Arthas' Tears" },
  [421] = { itemID = 8838, skill = 230, name = "Sungrass" },
  [422] = { itemID = 8839, skill = 235, name = "Blindweed" },
  [423] = { itemID = 8845, skill = 245, name = "Ghost Mushroom" },
  [424] = { itemID = 8846, skill = 250, name = "Gromsblood" },
  [425] = { itemID = 13464, skill = 260, name = "Golden Sansam" },
  [426] = { itemID = 13463, skill = 270, name = "Dreamfoil" },
  [427] = { itemID = 13465, skill = 280, name = "Mountain Silversage" },
  [428] = { itemID = 13466, skill = 285, name = "Plaguebloom" },
  [429] = { itemID = 13467, skill = 290, name = "Icecap" },
  [431] = { itemID = 13468, skill = 300, name = "Black Lotus" },
}
