local _, ns = ...

-- Classic zones: uiMapID -> name, level range and faction.
-- Hand-entered and unverified on WoW Forever. The owner spot-checks map IDs with /dump C_Map.GetMapInfo(<id>).
-- Sources, checked Dec 6 2026:
--   uiMapIDs: zone keys in GatherMate2_Data's Forever node data, names cross-checked against
--   LFG - How It Should Be ZoneConnections.lua
--   levels: https://warcraft.wiki.gg/wiki/Zones_by_level_(Classic); no Forever retune found
-- Forever-only zones: IDs from GatherMate2_Data's Forever node data, levels from their warcraft.wiki.gg pages.
-- Continents (1414 Kalimdor, 1415 Eastern Kingdoms) and battlegrounds are left out.
-- Capitals and Moonglade have no level range of their own, so they get 1-60.
-- faction: "alliance" | "horde" | "contested" | "sanctuary" (never PvP)
ns.ZONES = {
  -- Kalimdor
  [1411] = { name = "Durotar", min = 1, max = 10, faction = "horde" },
  [1412] = { name = "Mulgore", min = 1, max = 10, faction = "horde" },
  [1413] = { name = "The Barrens", min = 10, max = 25, faction = "horde" },
  [1438] = { name = "Teldrassil", min = 1, max = 10, faction = "alliance" },
  [1439] = { name = "Darkshore", min = 10, max = 20, faction = "alliance" },
  [1440] = { name = "Ashenvale", min = 18, max = 30, faction = "contested" },
  [1441] = { name = "Thousand Needles", min = 25, max = 35, faction = "contested" },
  [1442] = { name = "Stonetalon Mountains", min = 15, max = 27, faction = "contested" },
  [1443] = { name = "Desolace", min = 30, max = 40, faction = "contested" },
  [1444] = { name = "Feralas", min = 40, max = 50, faction = "contested" },
  [1445] = { name = "Dustwallow Marsh", min = 35, max = 45, faction = "contested" },
  [1446] = { name = "Tanaris", min = 40, max = 50, faction = "contested" },
  [1447] = { name = "Azshara", min = 45, max = 55, faction = "contested" },
  [1448] = { name = "Felwood", min = 48, max = 55, faction = "contested" },
  [1449] = { name = "Un'Goro Crater", min = 48, max = 55, faction = "contested" },
  [1450] = { name = "Moonglade", min = 1, max = 60, faction = "contested" },
  [1451] = { name = "Silithus", min = 55, max = 60, faction = "contested" },
  [1452] = { name = "Winterspring", min = 53, max = 60, faction = "contested" },

  -- Eastern Kingdoms
  [1416] = { name = "Alterac Mountains", min = 30, max = 40, faction = "contested" },
  [1417] = { name = "Arathi Highlands", min = 30, max = 40, faction = "contested" },
  [1418] = { name = "Badlands", min = 35, max = 45, faction = "contested" },
  [1419] = { name = "Blasted Lands", min = 45, max = 55, faction = "contested" },
  [1420] = { name = "Tirisfal Glades", min = 1, max = 10, faction = "horde" },
  [1421] = { name = "Silverpine Forest", min = 10, max = 20, faction = "horde" },
  [1422] = { name = "Western Plaguelands", min = 51, max = 58, faction = "contested" },
  [1423] = { name = "Eastern Plaguelands", min = 53, max = 60, faction = "contested" },
  [1424] = { name = "Hillsbrad Foothills", min = 20, max = 30, faction = "contested" },
  [1425] = { name = "The Hinterlands", min = 40, max = 50, faction = "contested" },
  [1426] = { name = "Dun Morogh", min = 1, max = 10, faction = "alliance" },
  [1427] = { name = "Searing Gorge", min = 43, max = 50, faction = "contested" },
  [1428] = { name = "Burning Steppes", min = 50, max = 58, faction = "contested" },
  [1429] = { name = "Elwynn Forest", min = 1, max = 10, faction = "alliance" },
  [1430] = { name = "Deadwind Pass", min = 55, max = 60, faction = "contested" },
  [1431] = { name = "Duskwood", min = 18, max = 30, faction = "alliance" },
  [1432] = { name = "Loch Modan", min = 10, max = 20, faction = "alliance" },
  [1433] = { name = "Redridge Mountains", min = 15, max = 25, faction = "alliance" },
  [1434] = { name = "Stranglethorn Vale", min = 30, max = 45, faction = "contested" },
  [1435] = { name = "Swamp of Sorrows", min = 35, max = 45, faction = "contested" },
  [1436] = { name = "Westfall", min = 10, max = 20, faction = "alliance" },
  [1437] = { name = "Wetlands", min = 20, max = 30, faction = "alliance" },

  -- Capitals
  [1453] = { name = "Stormwind City", min = 1, max = 60, faction = "alliance" },
  [1454] = { name = "Orgrimmar", min = 1, max = 60, faction = "horde" },
  [1455] = { name = "Ironforge", min = 1, max = 60, faction = "alliance" },
  [1456] = { name = "Thunder Bluff", min = 1, max = 60, faction = "horde" },
  [1457] = { name = "Darnassus", min = 1, max = 60, faction = "alliance" },
  [1458] = { name = "Undercity", min = 1, max = 60, faction = "horde" },

  -- Forever-only
  -- https://warcraft.wiki.gg/wiki/Mount_Hyjal_(Forever)
  [2482] = { name = "Mount Hyjal", min = 60, max = 60, faction = "contested" },
  -- https://warcraft.wiki.gg/wiki/Zephras_Isle (sanctuary, phased by faction)
  [2521] = { name = "Zephras Isle", min = 1, max = 12, faction = "sanctuary" },
  -- https://warcraft.wiki.gg/wiki/Riverglades
  [2548] = { name = "Riverglades", min = 35, max = 45, faction = "contested" },
  -- https://warcraft.wiki.gg/wiki/Shen%27dralas
  [2652] = { name = "Shen'dralas", min = 35, max = 45, faction = "contested" },
}
