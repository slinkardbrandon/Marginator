local _, ns = ...

-- Classic mining nodes: GatherMate2 node ID -> the ore it yields.
-- Hand-entered and unverified on WoW Forever. The owner spot-checks with /dump C_Item.GetItemInfo(<id>).
-- Untested in-game: the owner has no Mining.
-- Sources, checked Dec 6 2026:
--   node IDs: GatherMate2 Constants.lua ("Mining"), installed Forever build
--   item IDs: ForeverLedger ClassicItems.lua and https://www.wowhead.com/forever/item=<id>
--   skills: "Requires Mining (N)" on https://www.wowhead.com/forever/object=<objectID>, same
--   thresholds as https://warcraft.wiki.gg/wiki/Forever_mining_techniques. Forever kept Classic's.
-- Ooze Covered variants use the base vein's ore and skill.
-- GatherMate2 folds "Poor Copper Vein" into 201. Hakkari Thorium Vein (216) is commented out there and skipped here.
ns.ORES = {
  [201] = { itemID = 2770, skill = 1, name = "Copper Vein" },
  [202] = { itemID = 2771, skill = 65, name = "Tin Vein" },
  [203] = { itemID = 2772, skill = 125, name = "Iron Deposit" },
  [204] = { itemID = 2775, skill = 75, name = "Silver Vein" },
  [205] = { itemID = 2776, skill = 155, name = "Gold Vein" },
  [206] = { itemID = 3858, skill = 175, name = "Mithril Deposit" },
  [207] = { itemID = 3858, skill = 175, name = "Ooze Covered Mithril Deposit" },
  [208] = { itemID = 7911, skill = 230, name = "Truesilver Deposit" },
  [209] = { itemID = 2775, skill = 75, name = "Ooze Covered Silver Vein" },
  [210] = { itemID = 2776, skill = 155, name = "Ooze Covered Gold Vein" },
  [211] = { itemID = 7911, skill = 230, name = "Ooze Covered Truesilver Deposit" },
  [212] = { itemID = 10620, skill = 275, name = "Ooze Covered Rich Thorium Vein" },
  [213] = { itemID = 10620, skill = 245, name = "Ooze Covered Thorium Vein" },
  [214] = { itemID = 10620, skill = 245, name = "Small Thorium Vein" },
  [215] = { itemID = 10620, skill = 275, name = "Rich Thorium Vein" },
  [217] = { itemID = 11370, skill = 230, name = "Dark Iron Deposit" },
  [218] = { itemID = 4278, skill = 75, name = "Lesser Bloodstone Deposit" },
  [219] = { itemID = 3340, skill = 65, name = "Incendicite Mineral Vein" },
  [220] = { itemID = 5833, skill = 150, name = "Indurium Mineral Vein" },
  -- Forever-only, Mount Hyjal. Ore: https://www.wowhead.com/forever/item=248815
  -- Skill 300 is from https://warcraft.wiki.gg/wiki/Forever_mining_techniques only; no Wowhead object page found.
  [4201] = { itemID = 248815, skill = 300, name = "Heavy Thorium Vein" },
}
