-- What can be fished where, by zone uiMapID.
-- Data adapted from FishMate by AndreiBerkut (MIT License), FishDB.lua and Data.lua.
-- FishMate sourced it from wowforever.ninja (Nov 2026). Hand-converted here and
-- unverified on WoW Forever. Quest-only catches are left out.
-- Felwood (1448) is not in FishMate; its rows are Wowhead Classic observed rates.
-- pct is the chance per catch in percent; a row with pct nil is "the rest"
-- (100 minus everything else in that water). A water may list subzone spots in its name.
-- Bloated fish stay unpriced on purpose: their worth is what they open into, and on
-- Forever that is mostly vendor junk. Their own sell price would overstate them.

local _, ns = ...

local LT = 0.05 -- "<0.1%"

-- Zone fishing base skill (Classic). Catch chance = (skill + bonuses - base) x 1% + 5%.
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
}

-- When time-limited fish bite. Classic rules from FishMate (Advice.lua TimeAdvice),
-- unverified on WoW Forever. Checked by Core/Fish.lua Bites.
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

local START_INLAND = { -- Dun Morogh, Elwynn Forest, Teldrassil
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 40 },
  { itemID = 118, name = "Minor Healing Potion", pct = 0.4 },
  { itemID = 2455, name = "Minor Mana Potion", pct = 0.4 },
  { name = "Bloated Smallfish", pct = 0.2 },
  { name = "10 Pound Mud Snapper", pct = 0.1 },
  { name = "12 Pound Mud Snapper", pct = LT },
  { name = "15 Pound Mud Snapper", pct = LT },
  { itemID = 6291, name = "Raw Brilliant Smallfish", pct = nil },
}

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

local LOW_COAST = { -- coasts, level 10-20
  { itemID = 6303, name = "Raw Slitherskin Mackerel", pct = 33.5 },
  { itemID = 6358, name = "Oily Blackmouth", pct = 15 },
  { itemID = 6307, name = "Message in a Bottle", pct = 0.5 },
  { name = "Dented Crate", pct = 0.5 },
  { name = "Small Chest", pct = 0.5 },
  { itemID = 6361, name = "Raw Rainbow Fin Albacore", pct = nil },
}

local MID_INLAND = { -- Ashenvale, Hillsbrad Foothills
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 35 },
  { itemID = 929, name = "Healing Potion", pct = 0.5 },
  { itemID = 3827, name = "Mana Potion", pct = 0.5 },
  { name = "Bloated Catfish", pct = 0.3 },
  { name = "19 Pound Catfish", pct = 0.2 },
  { name = "22 Pound Catfish", pct = LT },
  { itemID = 6366, name = "Darkwood Fishing Pole", pct = LT },
  { name = "26 Pound Catfish", pct = LT },
  { name = "32 Pound Catfish", pct = LT },
  { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = nil },
}

local MID_COAST = { -- coasts, level 20-30
  { itemID = 6358, name = "Oily Blackmouth", pct = 25 },
  { itemID = 6359, name = "Firefin Snapper", pct = 15 },
  { name = "Small Locked Chest", pct = 0.4 },
  { name = "Waterlogged Crate", pct = 0.4 },
  { itemID = 6307, name = "Message in a Bottle", pct = 0.4 },
  { name = "Steelscale Crushfish", pct = LT },
  { itemID = 6361, name = "Raw Rainbow Fin Albacore", pct = nil },
}

local DEAD_INLAND = { -- Tirisfal Glades, Silverpine Forest
  { itemID = 6289, name = "Raw Longjaw Mud Snapper", pct = 30 },
  { name = "Sickly Looking Fish", pct = 15 },
  { name = "Old Skull", pct = 7 },
  { name = "Old Teamster's Skull", pct = 1.8 },
  { itemID = 118, name = "Minor Healing Potion", pct = 0.4 },
  { itemID = 2455, name = "Minor Mana Potion", pct = 0.4 },
}

local STARTER_COAST = { -- Rut'theran Village, Tirisfal coast
  { name = "Battered Chest", pct = 2 },
  { itemID = 6303, name = "Raw Slitherskin Mackerel", pct = nil },
}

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
  -- Tirisfal Glades
  [1420] = {
    { name = OPEN, rows = DEAD_INLAND },
    { name = "The North Coast, Whispering Shore", rows = STARTER_COAST },
  },
  -- Silverpine Forest
  [1421] = {
    { name = OPEN, rows = DEAD_INLAND },
    { name = "North Tide's Run, South Tide's Run, The Great Sea, The Skittering Dark", rows = LOW_COAST },
  },
  -- Undercity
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
  -- Westfall
  [1436] = {
    { name = OPEN, rows = CATFISH_INLAND },
    { name = "Longshore, Westfall Lighthouse", rows = LOW_COAST },
  },
  -- Loch Modan (FishMate's source had only one row)
  [1432] = { { name = OPEN, partial = true, rows = {
    { itemID = 6317, name = "Raw Loch Frenzy", pct = 25 },
  } } },
  -- Hillsbrad Foothills
  [1424] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "Eastern Strand, Southshore, Western Strand", rows = MID_COAST },
  },
  -- Ashenvale
  [1440] = {
    { name = OPEN, rows = MID_INLAND },
    { name = "The Zoram Strand", rows = MID_COAST },
  },
  -- Darkshore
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
  -- The Barrens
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
  -- Feralas (FishMate's Verdantis River table held only a quest-only row, so it is left out)
  [1444] = {
    { name = OPEN, rows = {
      { itemID = 6308, name = "Raw Bristle Whisker Catfish", pct = 40 },
      { itemID = 1710, name = "Greater Healing Potion", pct = 0.5 },
      { itemID = 3827, name = "Mana Potion", pct = 0.5 },
      { name = "Bloated Trout", pct = 0.2 },
      { name = "17 Pound Catfish", pct = 0.1 },
      { name = "19 Pound Catfish", pct = 0.1 },
      { name = "22 Pound Catfish", pct = 0.1 },
      { name = "26 Pound Catfish", pct = 0.1 },
      { name = "32 Pound Catfish", pct = LT },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = nil },
    } },
    { name = "Feathermoon Stronghold, Isle of Dread, Ruins of Solarsal, Sardor Isle, The Forgotten Coast",
      partial = true, rows = {
        { itemID = 13755, name = "Winter Squid", pct = 10 },
        { itemID = 13756, name = "Raw Summer Bass", pct = 10 },
      } },
    { name = "Jademir Lake", rows = {
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 17 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 17 },
      { itemID = 13890, name = "Plated Armorfish", pct = 17 },
      { name = "Lightning Eel", pct = 12 },
      { itemID = 13758, name = "Raw Redgill", pct = 5 },
      { itemID = 13446, name = "Major Healing Potion", pct = 0.4 },
      { name = "Bloated Salmon", pct = 0.4 },
      { itemID = 13443, name = "Superior Mana Potion", pct = 0.3 },
      { name = "15 Pound Salmon", pct = 0.2 },
      { name = "18 Pound Salmon", pct = 0.1 },
      { name = "22 Pound Salmon", pct = LT },
      { name = "25 Pound Salmon", pct = LT },
      { name = "29 Pound Salmon", pct = LT },
      { itemID = 13889, name = "Raw Whitescale Salmon", pct = nil },
    } },
  },
  -- Tanaris
  [1446] = { { name = OPEN, rows = {
    { itemID = 13756, name = "Raw Summer Bass", pct = 25 },
    { itemID = 13422, name = "Stonescale Eel", pct = 15 },
    { itemID = 13754, name = "Raw Glossy Mightfish", pct = 15 },
    { itemID = 6359, name = "Firefin Snapper", pct = 10 },
    { itemID = 6362, name = "Raw Rockscale Cod", pct = 10 },
    { itemID = 13755, name = "Winter Squid", pct = 10 },
    { itemID = 7973, name = "Big-mouth Clam", pct = 8 },
    { name = "Heavy Crate", pct = 0.5 },
    { name = "Ironbound Locked Chest", pct = 0.5 },
    { itemID = 13876, name = "40 Pound Grouper", pct = 0.4 },
    { itemID = 13877, name = "47 Pound Grouper", pct = 0.2 },
    { itemID = 13878, name = "53 Pound Grouper", pct = LT },
    { itemID = 13879, name = "59 Pound Grouper", pct = LT },
    { itemID = 13880, name = "68 Pound Grouper", pct = LT },
    { itemID = 4603, name = "Raw Spotted Yellowtail", pct = nil },
  } } },
  -- Un'Goro Crater
  [1449] = {
    { name = OPEN, rows = {
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 18 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 18 },
      { itemID = 6358, name = "Oily Blackmouth", pct = 10 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = 10 },
      { name = "Lightning Eel", pct = 7 },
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
    } },
    { name = "Fire Plume Ridge", rows = {
      { itemID = 3857, name = "Coal", pct = 20 },
      { name = "Old Skull", pct = nil },
    } },
  },
  -- Felwood (not in FishMate; Wowhead Classic observed rates)
  [1448] = {
    { name = OPEN, rows = {
      { itemID = 13758, name = "Raw Redgill", pct = 50.6 },
      { itemID = 13759, name = "Raw Nightfin Snapper", pct = 18.7 },
      { itemID = 8365, name = "Raw Mithril Head Trout", pct = 9.9 },
      { itemID = 6358, name = "Oily Blackmouth", pct = 9.6 },
      { itemID = 13760, name = "Raw Sunscale Salmon", pct = 8.8 },
      { itemID = 13757, name = "Lightning Eel", pct = 1.4 },
      { name = "Other", pct = nil },
    } },
  },
}
