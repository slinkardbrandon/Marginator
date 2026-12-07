-- What can be fished where, by zone uiMapID.
-- Data adapted from FishMate by AndreiBerkut (MIT License), FishDB.lua and Data.lua.
-- FishMate sourced it from wowforever.ninja (Nov 2026). Hand-converted here and
-- unverified on WoW Forever. Quest-only catches are left out.
-- Sources, checked Dec 6 2026:
--   per zone tables: https://wowforever.ninja/zones/<zone-slug>/fishing/ (each table below cites its page)
--   ninja built them from the Forever client plus the cMaNGOS classic-db loot tables, so the
--   rates are Classic drop rates, not measured on Forever. Raw tables:
--   https://github.com/cmangos/classic-db (fishing_loot_template, reference_loot_template)
--   item names: Forever renamed some Classic items; names here follow https://www.wowhead.com/forever/item=<id>
-- Forever hotfixes so far only touch the camp Fishing Rack, not zone tables:
--   https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-november-16-2026/2403040/11
-- pct is the chance per catch in percent; a row with pct nil is "the rest"
-- (100 minus everything else in that water). A water may list subzone spots in its name.
-- Bloated fish stay unpriced on purpose: their worth is what they open into, and on
-- Forever that is mostly vendor junk. Their own sell price would overstate them.

local _, ns = ...

local LT = 0.05 -- "<0.1%"

-- Zone fishing base skill (Classic). Catch chance = (skill + bonuses - base) x 1% + 5%.
-- Values from FishMate Data.lua ZONE_BASE. Forever keeps Classic's zone skills:
-- https://foreverchanges.pro/professions/fishing (bites from base - 4, no escapes at base + 95)
ns.FISH_BASE = {
  [1411] = -70, [1412] = -70, [1413] = -20, [1416] = 130, [1417] = 130,
  [1420] = -70, [1421] = -20, [1422] = 205, [1423] = 330, [1424] = 55,
  [1425] = 205, [1426] = -70, [1428] = 330, [1429] = -70, [1430] = 330,
  [1431] = 55, [1432] = -20, [1433] = 55, [1434] = 130, [1435] = 130,
  [1436] = -20, [1437] = 55, [1438] = -70, [1439] = -20, [1440] = 55,
  [1441] = 130, [1442] = 55, [1443] = 130, [1444] = 205, [1445] = 130,
  [1446] = 205, [1447] = 205, [1448] = 205, [1449] = 205, [1450] = 205,
  [1451] = 330, [1452] = 330, [1453] = -20, [1454] = -20, [1455] = -20,
  [1456] = -20, [1457] = -20, [1458] = -20,
  -- Forever-only zones. Base = the "no escapes" skill minus 95, from
  -- https://www.warcrafttavern.com/forever/guides/fishing-leveling/ (Hyjal 326 minimum, Riverglades 126)
  -- and https://wowforeverdb.net/en/guides/fishing (Zephras Isle, starter tier). Riverglades is marked
  -- unverified there; Shen'dralas has no known skill and no table.
  [2482] = 330, [2521] = -70, [2548] = 130,
}

-- When time-limited fish bite. Classic rules from FishMate (Advice.lua TimeAdvice),
-- unverified on WoW Forever: no Forever source covers them as of Dec 6 2026. Checked by Core/Fish.lua Bites.
-- Nightfin: https://warcraft.wiki.gg/wiki/Raw_Nightfin_Snapper says 18:00 to 06:00 only, which
--   would drop period 2 (06-12). FishMate allows period 2; kept until someone checks in-game.
-- Winter Squid season start and best time: https://warcraft.wiki.gg/wiki/Winter_Squid
-- Summer Bass season and the Mar 19 end date come only from FishMate.
-- periods: server-day periods the fish bites in: 1 = 00-06, 2 = 06-12, 3 = 12-18, 4 = 18-24.
-- season: "winter" (Sep 23 to Mar 19), "summer" (the rest of the year), or nil for all year.
ns.FISH_BITE_RULES = {
  night = { periods = { 1, 2, 4 } },
  day = { periods = { 2, 3, 4 } },
  winter = { periods = { 2, 3, 4 }, season = "winter" },
  summer = { periods = { 2, 3, 4 }, season = "summer" },
}

-- Time-limited fish: itemID -> a FISH_BITE_RULES name. Applies in every water
-- the fish is listed in. Fish not listed here bite at any time.
ns.FISH_TIMES = {
  [13759] = "night", -- Raw Nightfin Snapper
  [13760] = "day", -- Raw Sunscale Salmon
  [13755] = "winter", -- Winter Squid
  [13756] = "summer", -- Raw Summer Bass
}

-- Shared tables (identical in several zones)

-- https://wowforever.ninja/zones/dun-morogh/fishing/ (same table on elwynn-forest and teldrassil)
local START_INLAND = { -- Dun Morogh, Elwynn Forest, Teldrassil
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 40 },
  { itemID = 118, name = "Minor Healing Potion", pct = 0.4 },
  { itemID = 2455, name = "Minor Mana Potion", pct = 0.4 },
  { name = "Bloated Brilliant Smallfish", pct = 0.2 },
  { name = "10 Pound Mud Snapper", pct = 0.1 },
  { name = "12 Pound Mud Snapper", pct = LT },
  { name = "15 Pound Mud Snapper", pct = LT },
  { itemID = 6291, name = "Raw Brilliant Smallfish", pct = nil },
}

-- https://wowforever.ninja/zones/ironforge/fishing/
local CATFISH_INLAND = { -- Ironforge, Westfall, Barrens rivers
  { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 30 },
  { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 18 },
  { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
  { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
  { name = "17 Pound Catfish", pct = 0.4 },
  { name = "Bloated Mud Snapper", pct = 0.3 },
  { name = "19 Pound Catfish", pct = 0.2 },
  { name = "22 Pound Catfish", pct = LT },
  { name = "The 1 Ring", pct = LT },
  { name = "26 Pound Catfish", pct = LT },
  { name = "32 Pound Catfish", pct = LT },
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
}

-- https://wowforever.ninja/zones/westfall/fishing/ (Longshore)
local LOW_COAST = { -- coasts, level 10-20
  { itemID = 6303, name = "Raw Slitherskin Mackerel", pct = 33.5 },
  { itemID = 6358, name = "Oily Blackmouth", pct = 15 },
  { itemID = 6307, name = "Message in a Bottle", pct = 0.5 },
  { name = "Dented Crate", pct = 0.5 },
  { name = "Small Chest", pct = 0.5 },
  { itemID = 6361, name = "Raw Rainbow Fin Albacore", pct = nil },
}

-- https://wowforever.ninja/zones/hillsbrad-foothills/fishing/
local MID_INLAND = { -- Ashenvale, Hillsbrad Foothills
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 35 },
  { itemID = 929, name = "Healing Potion", pct = 0.5 },
  { itemID = 3827, name = "Mana Potion", pct = 0.5 },
  { name = "Bloated Bristle Whisker Catfish", pct = 0.3 },
  { name = "19 Pound Catfish", pct = 0.2 },
  { name = "22 Pound Catfish", pct = LT },
  { itemID = 6366, name = "Darkwood Fishing Pole", pct = LT },
  { name = "26 Pound Catfish", pct = LT },
  { name = "32 Pound Catfish", pct = LT },
  { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = nil },
}

-- https://wowforever.ninja/zones/hillsbrad-foothills/fishing/ (Southshore)
local MID_COAST = { -- coasts, level 20-30
  { itemID = 6358, name = "Oily Blackmouth", pct = 25 },
  { itemID = 6359, name = "Firefin Snapper", pct = 15 },
  { name = "Small Locked Chest", pct = 0.4 },
  { name = "Waterlogged Crate", pct = 0.4 },
  { itemID = 6307, name = "Message in a Bottle", pct = 0.4 },
  { name = "Steelscale Crushfish", pct = LT },
  { itemID = 6361, name = "Raw Rainbow Fin Albacore", pct = nil },
}

-- https://wowforever.ninja/zones/tirisfal-glades/fishing/
-- Incomplete at the source: rows add up to 54.6% with no "the rest" row (cMaNGOS table 11099).
-- Wowhead Forever also shows Raw Brilliant Smallfish fished in Tirisfal and 17 Pound Catfish in Silverpine.
local DEAD_INLAND = { -- Tirisfal Glades, Silverpine Forest
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 30 },
  { name = "Sickly Looking Fish", pct = 15 },
  { name = "Old Skull", pct = 7 },
  { name = "Old Teamster's Skull", pct = 1.8 },
  { itemID = 118, name = "Minor Healing Potion", pct = 0.4 },
  { itemID = 2455, name = "Minor Mana Potion", pct = 0.4 },
}

-- https://wowforever.ninja/zones/teldrassil/fishing/ (Rut'theran Village)
local STARTER_COAST = { -- Rut'theran Village, Tirisfal coast
  { name = "Battered Chest", pct = 2 },
  { itemID = 6303, name = "Raw Slitherskin Mackerel", pct = nil },
}

-- https://wowforever.ninja/zones/darkshore/fishing/
local DARKSHORE_RIVER = { -- Darkshore rivers (FishMate's quest-only rows dropped)
  { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 18 },
  { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 15 },
  { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
  { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
  { name = "17 Pound Catfish", pct = 0.4 },
  { name = "Bloated Mud Snapper", pct = 0.3 },
  { name = "19 Pound Catfish", pct = 0.2 },
  { name = "22 Pound Catfish", pct = LT },
  { name = "26 Pound Catfish", pct = LT },
  { name = "32 Pound Catfish", pct = LT },
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
}

-- https://wowforever.ninja/zones/ungoro-crater/fishing/ (cMaNGOS reference table 11008,
-- also used by Azshara, Western Plaguelands, Hinterlands, Felwood and Moonglade)
local UNGORO_OPEN = {
  { itemID = 13759, name = "Raw Nightfin Snapper", pct = 18 },
  { itemID = 13760, name = "Raw Sunscale Salmon", pct = 18 },
  { itemID = 6358, name = "Oily Blackmouth", pct = 10 },
  { itemID = 8365, name = "Raw Mithril Head Trout", pct = 10 },
  { itemID = 13757, name = "Lightning Eel", pct = 7 },
  { itemID = 3928, name = "Superior Healing Potion", pct = 0.3 },
  { itemID = 6149, name = "Greater Mana Potion", pct = 0.3 },
  { name = "Bloated Redgill", pct = 0.3 },
  { name = "34 Pound Redgill", pct = 0.3 },
  { name = "37 Pound Redgill", pct = 0.2 },
  { name = "42 Pound Redgill", pct = 0.1 },
  { name = "45 Pound Redgill", pct = LT },
  { name = "49 Pound Redgill", pct = LT },
  { name = "52 Pound Redgill", pct = LT },
  { itemID = 13758, name = "Raw Redgill", pct = nil },
}

-- https://wowforever.ninja/zones/stranglethorn-vale/fishing/ (cMaNGOS reference table 11006,
-- also Alterac, Arathi, Swamp of Sorrows, Thousand Needles, Desolace and Dustwallow open water)
local DEEP_INLAND = {
  { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 40 },
  { itemID = 3827, name = "Mana Potion", pct = 0.7 },
  { name = "Bloated Mithril Head Trout", pct = 0.3 },
  { itemID = 1710, name = "Greater Healing Potion", pct = 0.3 },
  { name = "19 Pound Catfish", pct = 0.2 },
  { name = "22 Pound Catfish", pct = 0.06 },
  { name = "26 Pound Catfish", pct = 0.03 },
  { name = "32 Pound Catfish", pct = 0.01 },
  { itemID = 8365, name = "Raw Mithril Head Trout", pct = nil },
}

-- https://wowforever.ninja/zones/stranglethorn-vale/fishing/ (Booty Bay; same coast table in
-- Arathi, Swamp of Sorrows, Desolace and Dustwallow)
local YELLOWTAIL_COAST = {
  { itemID = 4603, name = "Raw Spotted Yellowtail", pct = 20 },
  { itemID = 6359, name = "Firefin Snapper", pct = 12 },
  { itemID = 6358, name = "Oily Blackmouth", pct = 12 },
  { name = "Sealed Crate", pct = 0.4 },
  { name = "Sturdy Locked Chest", pct = 0.4 },
  { itemID = 6362, name = "Raw Rockscale Cod", pct = nil },
}

-- https://wowforever.ninja/zones/winterspring/fishing/ (cMaNGOS reference table 11010: Feralas's
-- Jademir Lake, Burning Steppes, Eastern Plaguelands, Winterspring and Silithus)
local JADEMIR = {
  { itemID = 13759, name = "Raw Nightfin Snapper", pct = 17 },
  { itemID = 13890, name = "Raw Plated Armorfish", pct = 17 },
  { itemID = 13760, name = "Raw Sunscale Salmon", pct = 17 },
  { itemID = 13757, name = "Lightning Eel", pct = 12 },
  { itemID = 13758, name = "Raw Redgill", pct = 5 },
  { name = "Bloated Whitescale Salmon", pct = 0.4 },
  { itemID = 13446, name = "Major Healing Potion", pct = 0.4 },
  { itemID = 13443, name = "Superior Mana Potion", pct = 0.3 },
  { name = "15 Pound Salmon", pct = 0.2 },
  { name = "18 Pound Salmon", pct = 0.1 },
  { name = "22 Pound Salmon", pct = 0.06 },
  { name = "25 Pound Salmon", pct = 0.03 },
  { name = "29 Pound Salmon", pct = 0.01 },
  { itemID = 13889, name = "Raw Whitescale Salmon", pct = nil },
}

local OPEN = "Open water"

ns.FISH = {
  -- Dun Morogh
  [1426] = { { name = OPEN, rows = START_INLAND } },
  -- Elwynn Forest
  [1429] = { { name = OPEN, rows = START_INLAND } },
  -- Teldrassil
  [1438] = {
    { name = OPEN, rows = START_INLAND },
    { name = "Rut'theran Village", rows = STARTER_COAST },
  },
  -- Tirisfal Glades: https://wowforever.ninja/zones/tirisfal-glades/fishing/
  [1420] = {
    { name = OPEN, rows = DEAD_INLAND },
    { name = "The North Coast, Whispering Shore", rows = STARTER_COAST },
  },
  -- Silverpine Forest: https://wowforever.ninja/zones/silverpine-forest/fishing/
  [1421] = {
    { name = OPEN, rows = DEAD_INLAND },
    { name = "North Tide's Run, South Tide's Run, The Great Sea, The Skittering Dark", rows = LOW_COAST },
  },
  -- Undercity: https://wowforever.ninja/zones/undercity/fishing/
  [1458] = { { name = OPEN, rows = {
    { name = "Old Skull", pct = 15 },
    { name = "Sickly Looking Fish", pct = 15 },
    { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 15 },
    { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 12.5 },
    { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
    { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
    { name = "Old Teamster's Skull", pct = 0.5 },
    { name = "17 Pound Catfish", pct = 0.4 },
    { name = "Bloated Mud Snapper", pct = 0.3 },
    { name = "19 Pound Catfish", pct = 0.2 },
    { name = "22 Pound Catfish", pct = LT },
    { name = "The 1 Ring", pct = LT },
    { name = "26 Pound Catfish", pct = LT },
    { name = "32 Pound Catfish", pct = LT },
    { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
  } } },
  -- Ironforge
  [1455] = { { name = OPEN, rows = CATFISH_INLAND } },
  -- Westfall: https://wowforever.ninja/zones/westfall/fishing/
  [1436] = {
    { name = OPEN, rows = CATFISH_INLAND },
    { name = "Longshore, Westfall Lighthouse", rows = LOW_COAST },
  },
  -- Loch Modan: https://wowforever.ninja/zones/loch-modan/fishing/ has only this row (cMaNGOS zone 38).
  -- cMaNGOS's comment on its catfish table 11002 lists area 38, and Wowhead Forever shows Brilliant
  -- Smallfish and 17 Pound Catfish fished here, so the rest is probably CATFISH_INLAND. Unconfirmed.
  [1432] = { { name = OPEN, partial = true, rows = {
    { itemID = 6317, name = "Raw Loch Frenzy", pct = 25 },
  } } },
  -- Hillsbrad Foothills: https://wowforever.ninja/zones/hillsbrad-foothills/fishing/
  [1424] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "Eastern Strand, Southshore, Western Strand", rows = MID_COAST },
  },
  -- Ashenvale: https://wowforever.ninja/zones/ashenvale/fishing/
  [1440] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "The Zoram Strand", rows = MID_COAST },
  },
  -- Darkshore: https://wowforever.ninja/zones/darkshore/fishing/
  [1439] = {
    { name = OPEN, rows = {
      { itemID = 6303, name = "Raw Slitherskin Mackerel", pct = 18.5 },
      { itemID = 6358, name = "Oily Blackmouth", pct = 10 },
      { itemID = 6307, name = "Message in a Bottle", pct = 0.5 },
      { name = "Dented Crate", pct = 0.5 },
      { name = "Small Chest", pct = 0.5 },
      { itemID = 6361, name = "Raw Rainbow Fin Albacore", pct = nil },
    } },
    { name = "Cliffspring Falls, Cliffspring River, Grove of the Ancients, Wildbend River", rows = DARKSHORE_RIVER },
    { name = "Ruins of Mathystra, Twilight Vale", rows = DARKSHORE_RIVER },
  },
  -- The Barrens: https://wowforever.ninja/zones/the-barrens/fishing/
  [1413] = {
    { name = OPEN, rows = LOW_COAST },
    { name = "Blackthorn Ridge, Dreadmist Peak, Southern Barrens, Southfury River", rows = CATFISH_INLAND },
    { name = "Lushwater Oasis, The Forgotten Pools, The Stagnant Oasis", rows = {
      { itemID = 6522, name = "Deviate Fish", pct = 30 },
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 15 },
      { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 13 },
      { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
      { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
      { name = "17 Pound Catfish", pct = 0.4 },
      { name = "Bloated Mud Snapper", pct = 0.3 },
      { name = "19 Pound Catfish", pct = 0.2 },
      { name = "22 Pound Catfish", pct = LT },
      { name = "26 Pound Catfish", pct = LT },
      { name = "32 Pound Catfish", pct = LT },
      { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
    } },
    { name = "The Sludge Fen", rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 15 },
      { name = "Old Wagonwheel", pct = 10 },
      { name = "Acidic Slime", pct = 10 },
      { name = "Rusted Engineering Parts", pct = 10 },
      { name = "Oil Covered Fish", pct = 10 },
      { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 7 },
      { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
      { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
      { name = "17 Pound Catfish", pct = 0.4 },
      { name = "Bloated Mud Snapper", pct = 0.3 },
      { name = "19 Pound Catfish", pct = 0.2 },
      { name = "Broken Wine Bottle", pct = 0.1 },
      { name = "22 Pound Catfish", pct = LT },
      { name = "26 Pound Catfish", pct = LT },
      { name = "32 Pound Catfish", pct = LT },
      { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
    } },
  },
  -- Feralas: https://wowforever.ninja/zones/feralas/fishing/
  -- Verdantis River has only a quest fish (Feralas Ahi), so it is left out. The coast is partial at the source too.
  [1444] = {
    { name = OPEN, rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 40 },
      { itemID = 1710, name = "Greater Healing Potion", pct = 0.5 },
      { itemID = 3827, name = "Mana Potion", pct = 0.5 },
      { name = "Bloated Mithril Head Trout", pct = 0.2 },
      { name = "17 Pound Catfish", pct = 0.1 },
      { name = "19 Pound Catfish", pct = 0.1 },
      { name = "22 Pound Catfish", pct = 0.1 },
      { name = "26 Pound Catfish", pct = 0.1 },
      { name = "32 Pound Catfish", pct = LT },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = nil },
    } },
    -- The coast's own table is only Winter Squid or Summer Bass, 10% together. On a miss the
    -- server falls back to the zone table, so open water fills the other 90% (cMaNGOS behaviour).
    { name = "Feathermoon Stronghold, Isle of Dread, Ruins of Solarsal, Sardor Isle, The Forgotten Coast", rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 36 },
      { itemID = 13756, name = "Raw Summer Bass", pct = 10 },
      { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
      { itemID = 1710, name = "Greater Healing Potion", pct = 0.45 },
      { itemID = 3827, name = "Mana Potion", pct = 0.45 },
      { name = "Bloated Mithril Head Trout", pct = 0.18 },
      { name = "17 Pound Catfish", pct = 0.09 },
      { name = "19 Pound Catfish", pct = 0.09 },
      { name = "22 Pound Catfish", pct = 0.09 },
      { name = "26 Pound Catfish", pct = 0.09 },
      { name = "32 Pound Catfish", pct = 0.009 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = nil },
    } },
    { name = "Jademir Lake", rows = JADEMIR },
  },
  -- Tanaris: https://wowforever.ninja/zones/tanaris/fishing/
  [1446] = { { name = OPEN, rows = {
    { itemID = 13756, name = "Raw Summer Bass", pct = 25 },
    { itemID = 13422, name = "Stonescale Eel", pct = 15 },
    { itemID = 13754, name = "Raw Glossy Mightfish", pct = 15 },
    { itemID = 6359, name = "Firefin Snapper", pct = 10 },
    { itemID = 6362, name = "Raw Rockscale Cod", pct = 10 },
    { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
    { itemID = 7973, name = "Big-mouth Clam", pct = 8 },
    { name = "Heavy Crate", pct = 0.5 },
    { name = "Ironbound Locked Chest", pct = 0.5 },
    { itemID = 13876, name = "40 Pound Yellowtail", pct = 0.4 },
    { itemID = 13877, name = "47 Pound Yellowtail", pct = 0.2 },
    { itemID = 13878, name = "53 Pound Yellowtail", pct = LT },
    { itemID = 13879, name = "59 Pound Yellowtail", pct = LT },
    { itemID = 13880, name = "68 Pound Yellowtail", pct = LT },
    { itemID = 4603, name = "Raw Spotted Yellowtail", pct = nil },
  } } },
  -- Un'Goro Crater: https://wowforever.ninja/zones/ungoro-crater/fishing/
  [1449] = {
    { name = OPEN, rows = UNGORO_OPEN },
    { name = "Fire Plume Ridge", rows = {
      { itemID = 3857, name = "Coal", pct = 20 },
      { name = "Old Skull", pct = nil },
    } },
  },
  -- Felwood: https://wowforever.ninja/zones/felwood/fishing/
  -- Not in FishMate. Same table as Un'Goro open water (cMaNGOS fishing_loot_template 361 -> 11008).
  [1448] = { { name = OPEN, rows = UNGORO_OPEN } },
  -- Zones below were added Dec 6 2026, generated from cMaNGOS classic-db (fishing_loot_template and
  -- reference_loot_template), the same data wowforever.ninja shows. Quest-only fish are left out.
  -- Badlands, Blasted Lands and Searing Gorge have no fishing table there.
  -- Durotar: https://wowforever.ninja/zones/durotar/fishing/
  [1411] = {
    { name = OPEN, rows = STARTER_COAST },
    { name = "Sen'jin Village, Southfury River, Tor'kren Farm", rows = START_INLAND },
  },
  -- Mulgore: https://wowforever.ninja/zones/mulgore/fishing/
  [1412] = {
    { name = OPEN, rows = START_INLAND },
  },
  -- Alterac Mountains: https://wowforever.ninja/zones/alterac-mountains/fishing/
  [1416] = {
    { name = OPEN, rows = DEEP_INLAND },
  },
  -- Arathi Highlands: https://wowforever.ninja/zones/arathi-highlands/fishing/
  [1417] = {
    { name = OPEN, rows = DEEP_INLAND },
    { name = "Faldir's Cove, The Drowned Reef", rows = YELLOWTAIL_COAST },
  },
  -- Western Plaguelands: https://wowforever.ninja/zones/western-plaguelands/fishing/
  [1422] = {
    { name = OPEN, rows = UNGORO_OPEN },
  },
  -- Eastern Plaguelands: https://wowforever.ninja/zones/eastern-plaguelands/fishing/
  [1423] = {
    { name = OPEN, rows = JADEMIR },
  },
  -- The Hinterlands: https://wowforever.ninja/zones/the-hinterlands/fishing/
  [1425] = {
    { name = OPEN, rows = UNGORO_OPEN },
    -- Own table plus the zone table on a miss, as on the Feralas coast.
    { name = "Revantusk Village, The Overlook Cliffs", rows = {
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 16.2 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 16.2 },
      { itemID = 13756, name = "Raw Summer Bass", pct = 10 },
      { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
      { itemID = 6358, name = "Oily Blackmouth", pct = 9 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = 9 },
      { itemID = 13757, name = "Lightning Eel", pct = 6.3 },
      { name = "34 Pound Redgill", pct = 0.27 },
      { name = "Bloated Redgill", pct = 0.27 },
      { itemID = 6149, name = "Greater Mana Potion", pct = 0.27 },
      { itemID = 3928, name = "Superior Healing Potion", pct = 0.27 },
      { name = "37 Pound Redgill", pct = 0.18 },
      { name = "42 Pound Redgill", pct = 0.09 },
      { name = "45 Pound Redgill", pct = 0.054 },
      { name = "49 Pound Redgill", pct = 0.027 },
      { name = "52 Pound Redgill", pct = 0.009 },
      { itemID = 13758, name = "Raw Redgill", pct = nil },
    } },
  },
  -- Burning Steppes: https://wowforever.ninja/zones/burning-steppes/fishing/
  [1428] = {
    { name = OPEN, rows = JADEMIR },
  },
  -- Deadwind Pass: https://wowforever.ninja/zones/deadwind-pass/fishing/
  [1430] = {
    { name = OPEN, partial = true, rows = {
      { itemID = 13757, name = "Lightning Eel", pct = 7 },
    } },
  },
  -- Duskwood: https://wowforever.ninja/zones/duskwood/fishing/
  [1431] = {
    { name = OPEN, rows = MID_INLAND },
  },
  -- Redridge Mountains: https://wowforever.ninja/zones/redridge-mountains/fishing/
  [1433] = {
    { name = OPEN, rows = MID_INLAND },
  },
  -- Stranglethorn Vale: https://wowforever.ninja/zones/stranglethorn-vale/fishing/
  [1434] = {
    { name = OPEN, rows = DEEP_INLAND },
    -- Own table plus the zone table on a miss, as on the Feralas coast.
    { name = "Jaguero Isle", rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 36 },
      { itemID = 13756, name = "Raw Summer Bass", pct = 10 },
      { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
      { itemID = 3827, name = "Mana Potion", pct = 0.63 },
      { name = "Bloated Mithril Head Trout", pct = 0.27 },
      { itemID = 1710, name = "Greater Healing Potion", pct = 0.27 },
      { name = "19 Pound Catfish", pct = 0.18 },
      { name = "22 Pound Catfish", pct = 0.054 },
      { name = "26 Pound Catfish", pct = 0.027 },
      { name = "32 Pound Catfish", pct = 0.009 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = nil },
    } },
    { name = "Bloodsail Compound, Booty Bay, Grom'gol Base Camp, Ruins of Aboraz, "
      .. "The Cape of Stranglethorn, The Crystal Shore, The Vile Reef, Wild Shore, "
      .. "Yojamba Isle, Zuuldaia Ruins", rows = YELLOWTAIL_COAST },
  },
  -- Swamp of Sorrows: https://wowforever.ninja/zones/swamp-of-sorrows/fishing/
  [1435] = {
    { name = OPEN, rows = DEEP_INLAND },
    { name = "Stagalbog, The Forbidding Sea", rows = YELLOWTAIL_COAST },
  },
  -- Wetlands: https://wowforever.ninja/zones/wetlands/fishing/
  [1437] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "Baradin Bay, Deepwater Tavern, Menethil Bay, Menethil Harbor, The Lost Fleet", rows = MID_COAST },
  },
  -- Thousand Needles: https://wowforever.ninja/zones/thousand-needles/fishing/
  [1441] = {
    { name = OPEN, rows = DEEP_INLAND },
  },
  -- Stonetalon Mountains: https://wowforever.ninja/zones/stonetalon-mountains/fishing/
  [1442] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "Blackwolf River, Cragpool Lake", rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 15 },
      { name = "Acidic Slime", pct = 10 },
      { itemID = 6458, name = "Oil Covered Fish", pct = 10 },
      { name = "Old Wagonwheel", pct = 10 },
      { name = "Rusted Engineering Parts", pct = 10 },
      { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 7 },
      { itemID = 858, name = "Lesser Healing Potion", pct = 0.5 },
      { itemID = 3385, name = "Lesser Mana Potion", pct = 0.5 },
      { name = "17 Pound Catfish", pct = 0.4 },
      { name = "Bloated Mud Snapper", pct = 0.3 },
      { name = "19 Pound Catfish", pct = 0.2 },
      { name = "22 Pound Catfish", pct = 0.06 },
      { name = "26 Pound Catfish", pct = 0.03 },
      { name = "32 Pound Catfish", pct = 0.01 },
      { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = nil },
    } },
  },
  -- Desolace: https://wowforever.ninja/zones/desolace/fishing/
  [1443] = {
    { name = OPEN, rows = DEEP_INLAND },
    { name = "Ethel Rethor, Ranazjar Isle, Shadowprey Village, The Veiled Sea", rows = YELLOWTAIL_COAST },
  },
  -- Dustwallow Marsh: https://wowforever.ninja/zones/dustwallow-marsh/fishing/
  [1445] = {
    { name = OPEN, rows = DEEP_INLAND },
    { name = "Alcaz Island, Dreadmurk Shore, Dustwallow Bay, Theramore Isle, Tidefury Cove", rows = YELLOWTAIL_COAST },
  },
  -- Azshara: https://wowforever.ninja/zones/azshara/fishing/
  [1447] = {
    { name = OPEN, rows = {
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 18 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 18 },
      { itemID = 6358, name = "Oily Blackmouth", pct = 10 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = 10 },
      { itemID = 13756, name = "Raw Summer Bass", pct = 10 },
      { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
      { itemID = 13757, name = "Lightning Eel", pct = 7 },
      { name = "34 Pound Redgill", pct = 0.3 },
      { name = "Bloated Redgill", pct = 0.3 },
      { itemID = 6149, name = "Greater Mana Potion", pct = 0.3 },
      { itemID = 3928, name = "Superior Healing Potion", pct = 0.3 },
      { name = "37 Pound Redgill", pct = 0.2 },
      { name = "42 Pound Redgill", pct = 0.1 },
      { name = "45 Pound Redgill", pct = 0.06 },
      { name = "49 Pound Redgill", pct = 0.03 },
      { name = "52 Pound Redgill", pct = 0.01 },
      { itemID = 13758, name = "Raw Redgill", pct = nil },
    } },
    { name = "Bay of Storms, Hetaera's Clutch, Scalebeard's Cave", rows = {
      { itemID = 13756, name = "Raw Summer Bass", pct = 30 },
      { itemID = 13422, name = "Stonescale Eel", pct = 18 },
      { itemID = 7973, name = "Big-mouth Clam", pct = 10 },
      { itemID = 13755, name = "Raw Winter Squid", pct = 10 },
      { itemID = 13893, name = "Large Raw Mightfish", pct = 5 },
      { itemID = 4603, name = "Raw Spotted Yellowtail", pct = 5 },
      { name = "Heavy Crate", pct = 0.6 },
      { name = "Reinforced Locked Chest", pct = 0.4 },
      { name = "7 Pound Lobster", pct = 0.3 },
      { name = "70 Pound Mightfish", pct = 0.2 },
      { name = "9 Pound Lobster", pct = 0.2 },
      { name = "12 Pound Lobster", pct = 0.15 },
      { name = "15 Pound Lobster", pct = 0.08 },
      { name = "19 Pound Lobster", pct = 0.06 },
      { name = "85 Pound Mightfish", pct = 0.06 },
      { name = "21 Pound Lobster", pct = 0.03 },
      { name = "92 Pound Mightfish", pct = 0.03 },
      { name = "103 Pound Mightfish", pct = 0.01 },
      { name = "22 Pound Lobster", pct = 0.01 },
      { itemID = 13888, name = "Darkclaw Lobster", pct = nil },
    } },
    { name = "Jagged Reef, Southridge Beach, Temple of Arkkoran, The Ruined Reaches, "
      .. "The Shattered Strand, Tower of Eldara", rows = {
      { itemID = 13754, name = "Raw Glossy Mightfish", pct = 15 },
      { itemID = 13756, name = "Raw Summer Bass", pct = 15 },
      { itemID = 13422, name = "Stonescale Eel", pct = 15 },
      { itemID = 6359, name = "Firefin Snapper", pct = 10 },
      { itemID = 6362, name = "Raw Rockscale Cod", pct = 10 },
      { itemID = 7973, name = "Big-mouth Clam", pct = 8 },
      { name = "Heavy Crate", pct = 0.5 },
      { name = "Ironbound Locked Chest", pct = 0.5 },
      { name = "40 Pound Yellowtail", pct = 0.4 },
      { name = "47 Pound Yellowtail", pct = 0.2 },
      { name = "53 Pound Yellowtail", pct = 0.06 },
      { name = "59 Pound Yellowtail", pct = 0.03 },
      { name = "68 Pound Yellowtail", pct = 0.01 },
      { itemID = 4603, name = "Raw Spotted Yellowtail", pct = nil },
    } },
  },
  -- Moonglade: https://wowforever.ninja/zones/moonglade/fishing/
  [1450] = {
    { name = OPEN, rows = UNGORO_OPEN },
  },
  -- Silithus: https://wowforever.ninja/zones/silithus/fishing/
  [1451] = {
    { name = OPEN, rows = JADEMIR },
  },
  -- Winterspring: https://wowforever.ninja/zones/winterspring/fishing/
  [1452] = {
    { name = OPEN, rows = JADEMIR },
  },
  -- Stormwind City: https://wowforever.ninja/zones/stormwind-city/fishing/
  [1453] = {
    { name = OPEN, rows = CATFISH_INLAND },
  },
  -- Orgrimmar: https://wowforever.ninja/zones/orgrimmar/fishing/
  [1454] = {
    { name = OPEN, rows = CATFISH_INLAND },
  },
  -- Thunder Bluff: https://wowforever.ninja/zones/thunder-bluff/fishing/
  [1456] = {
    { name = OPEN, rows = CATFISH_INLAND },
  },
  -- Darnassus: https://wowforever.ninja/zones/darnassus/fishing/
  [1457] = {
    { name = OPEN, rows = CATFISH_INLAND },
  },
  -- Forever-only zones, added Dec 6 2026. No drop tables are published for these (wowforever.ninja's
  -- /fishing/ pages 404), so the rows are player catches logged by GoldScout, open water only.
  -- They are observed shares, not drop rates; refresh them from the same pages.
  -- Shen'dralas (2652) is left out: no catches recorded anywhere as of Dec 6 2026.
  -- Mount Hyjal: https://wowgoldscout.com/fishing/2482 (8166 catches as of Dec 6 2026). The shares there
  -- add up to 114.7%, probably from pool loot mixed in, so they are scaled down to 100. Rows under 0.3% dropped.
  [2482] = {
    { name = OPEN, rows = {
      { itemID = 13889, name = "Raw Whitescale Salmon", pct = 34.87 },
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 14.82 },
      { itemID = 13890, name = "Raw Plated Armorfish", pct = 13.95 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 13.08 },
      { itemID = 13757, name = "Lightning Eel", pct = 8.72 },
      { itemID = 13758, name = "Raw Redgill", pct = 4.71 },
      { itemID = 6359, name = "Firefin Snapper", pct = 3.05 },
      { itemID = 7070, name = "Elemental Water", pct = 1.57 },
      { itemID = 7080, name = "Essence of Water", pct = 1.13 },
      { itemID = 7079, name = "Globe of Water", pct = 1.13 },
      { name = "Bloated Whitescale Salmon", pct = 0.87 },
      { name = "Mithril Bound Trunk", pct = 0.7 },
      { itemID = 3820, name = "Stranglekelp", pct = 0.44 },
      { itemID = 13443, name = "Superior Mana Potion", pct = 0.35 },
      { itemID = 13446, name = "Major Healing Potion", pct = 0.35 },
      { itemID = 21151, name = "Rumsey Rum Black Label", pct = 0.26 },
    } },
  },
  -- Zephras Isle: https://wowgoldscout.com/fishing/2521 (2797 catches as of Dec 6 2026). Matches START_INLAND
  -- in shape, but the observed shares differ, so they are kept as logged.
  [2521] = {
    { name = OPEN, rows = {
      { itemID = 6291, name = "Raw Brilliant Smallfish", pct = 60.94 },
      { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 36.96 },
      { name = "10 Pound Mud Snapper", pct = 1 },
      { name = "12 Pound Mud Snapper", pct = 0.5 },
      { itemID = 2455, name = "Minor Mana Potion", pct = 0.3 },
      { itemID = 118, name = "Minor Healing Potion", pct = 0.3 },
    } },
  },
  -- Riverglades: https://wowgoldscout.com/fishing/2548 (15311 catches as of Dec 6 2026). River and coast are
  -- not split there. The shares add up to 103.5% and are scaled down to 100. Rows under 0.3% dropped.
  [2548] = {
    { name = OPEN, rows = {
      { itemID = 6358, name = "Oily Blackmouth", pct = 15.46 },
      { itemID = 6362, name = "Raw Rockscale Cod", pct = 15.46 },
      { itemID = 6359, name = "Firefin Snapper", pct = 14.49 },
      { itemID = 13422, name = "Stonescale Eel", pct = 12.56 },
      { itemID = 21153, name = "Raw Greater Sagefish", pct = 10.63 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = 7.34 },
      { name = "Mithril Bound Trunk", pct = 6.96 },
      { itemID = 4603, name = "Raw Spotted Yellowtail", pct = 6.18 },
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 3.96 },
      { itemID = 3820, name = "Stranglekelp", pct = 3.38 },
      { itemID = 21151, name = "Rumsey Rum Black Label", pct = 2.13 },
      { name = "Iron Bound Trunk", pct = 1.16 },
      { name = "Bloated Glossy Mightfish", pct = 0.29 },
    } },
  },
}
