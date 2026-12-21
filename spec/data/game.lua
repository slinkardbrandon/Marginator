-- Stub Blizzard game API for the golden tests in spec/data/. No sample data
-- exists for it, so shapes follow the fields Data/ reads today and the
-- recipes in docs/addons/foreverledger.sample.lua (Flask of the Titans,
-- 17635 -> item 13510). Stubs are set on _G before helper.loadAddon() and
-- removed by game.clear().
local game = {}

game.NOW = 1797900000
game.CHAR_KEY = "Alt1-Realm"
game.BASIC = 1

local GLOBALS = {
  "C_TradeSkillUI", "Enum", "GetSpellBaseCooldown", "C_Spell", "UnitCastingInfo", "ProfessionsFrame",
  "GetProfessions", "GetProfessionInfo", "MarginatorDB", "C_Timer", "time", "Constants", "NUM_BAG_SLOTS",
  "BankFrame", "C_Container", "C_Item", "GetItemCount",
}

local function slot(itemID, quantity, reagentType)
  return { reagentType = reagentType or game.BASIC, quantityRequired = quantity, reagents = { { itemID = itemID } } }
end

-- recipeID -> what the client reports. `root` is the profession
-- GetTradeSkillLineForRecipe names; `cooldown` is GetRecipeCooldown's four
-- values; `base` is GetSpellBaseCooldown in ms.
local function recipes()
  return {
    [17635] = {
      info = { name = "Flask of the Titans", icon = 134829, learned = true },
      schematic = {
        quantityMin = 1,
        reagentSlotSchematics = {
          slot(8846, 20), slot(13423, 6), slot(13468, 1), slot(8925, 1),
          slot(999, 1, 0),
          { reagentType = game.BASIC, quantityRequired = 1, reagents = {} },
        },
      },
      output = { itemID = 13510 },
      root = 171,
      castTime = 3000,
      requirements = { { name = "Alchemy Lab", met = true }, { name = "Fermenter", met = false } },
    },
    [17187] = {
      info = { name = "Transmute: Arcanite", icon = 132841, learned = true },
      schematic = { quantityMin = 1, reagentSlotSchematics = { slot(12359, 1), slot(12363, 1) } },
      output = { hyperlink = "|cff1eff00|Hitem:12360::::::::60:::::|h[Arcanite Bar]|h|r" },
      root = 171,
      cooldown = { 3600, true, 0, 0 },
      requirements = { { met = false } },
    },
    [11479] = {
      info = { name = "Transmute: Iron to Gold", icon = 133217, learned = true },
      schematic = { reagentSlotSchematics = { slot(3575, 1) } },
      output = { itemID = 3577 },
      root = 171,
      base = 86400000,
      requirements = {},
    },
    [17573] = {
      info = { name = "Greater Arcane Elixir", icon = 134810, learned = false },
      schematic = { quantityMin = 1, reagentSlotSchematics = { slot(13463, 3), slot(13465, 1), slot(8925, 1) } },
      output = { itemID = 13454 },
      root = 171,
    },
    -- An enchant: learned, but it makes no item.
    [99999] = {
      info = { name = "Enchant Something", icon = 1, learned = true },
      schematic = { quantityMin = 1, reagentSlotSchematics = {} },
      root = 171,
    },
    -- Another profession's unlearned recipe, leaked into the list.
    [3000] = {
      info = { name = "Leaked Recipe", icon = 2, learned = false },
      schematic = { quantityMin = 1, reagentSlotSchematics = {} },
      output = { itemID = 3001 },
      root = 164,
    },
    -- Still loading: the learned flag is nil.
    [55555] = {
      info = { name = "Loading Recipe", icon = 3 },
      schematic = { quantityMin = 1, reagentSlotSchematics = {} },
      output = { itemID = 55556 },
      root = 171,
    },
    -- Charges: one left, then none.
    [22222] = { cooldown = { 3600, false, 1, 2 } },
    [22223] = { cooldown = { 3600, false, 0, 2 } },
  }
end

-- GetProfessionInfo values by profession index: name, icon, rank, maxRank,
-- numSpells, spellOffset, skillLine, modifier.
local function professions()
  return {
    [1] = { "Alchemy", 136240, 300, 300, 2, 0, 171, 0 },
    [2] = { "Herbalism", 136246, 290, 300, 1, 2, 182, 15 },
    [4] = { "Cooking", 133971, 225, 300, 1, 3, 185, 0 },
  }
end

local function frame(shown)
  return { shown = shown, IsShown = function(self) return self.shown end }
end

-- Installs every stub and returns the world: tables the tests may edit.
function game.install()
  local w = {
    recipes = recipes(),
    order = { 17635, 17187, 11479, 17573, 99999, 3000, 55555 },
    base = {
      professionID = 2259, professionName = "Classic Alchemy",
      parentProfessionID = 171, parentProfessionName = "Alchemy",
      skillLevel = 300, maxSkillLevel = 300,
    },
    foreign = {},
    professionIndexes = { 1, 2, nil, 4, 5 },
    professions = professions(),
    casting = nil,
    -- Bank: bags 0..4, reagent bag 5, character bank tabs 6 and 7.
    containers = {
      [5] = { { itemID = 8846, stackCount = 20 } },
      [6] = {
        { itemID = 8846, stackCount = 20 },
        { itemID = 8846, stackCount = 20, isLocked = true },
        { itemID = 8846, stackCount = 10 },
      },
      [7] = { { itemID = 13423, stackCount = 10 }, { itemID = 13468, stackCount = 1 } },
    },
    used = {},
    counts = { [8846] = { bags = 4, all = 54 } },
    legacyCounts = { [8846] = { bags = 3, all = 33 } },
  }

  local function cooldownOf(recipeID)
    if recipeID == 66666 then
      error("not your profession")
    end
    local recipe = w.recipes[recipeID]
    local cooldown = recipe and recipe.cooldown
    if cooldown then
      return unpack(cooldown)
    end
    return nil
  end

  _G.C_TradeSkillUI = {
    GetAllRecipeIDs = function() return w.order end,
    GetRecipeInfo = function(recipeID)
      local recipe = w.recipes[recipeID]
      return recipe and recipe.info
    end,
    GetRecipeSchematic = function(recipeID, isRecraft)
      assert(isRecraft == false)
      local recipe = w.recipes[recipeID]
      return recipe and recipe.schematic
    end,
    GetRecipeOutputItemData = function(recipeID)
      local recipe = w.recipes[recipeID]
      return recipe and recipe.output
    end,
    GetRecipeCooldown = cooldownOf,
    GetRecipeRequirements = function(recipeID)
      local recipe = w.recipes[recipeID]
      return recipe and recipe.requirements
    end,
    GetBaseProfessionInfo = function() return w.base end,
    GetTradeSkillLineForRecipe = function(recipeID)
      local recipe = w.recipes[recipeID]
      return 9999, "Line", recipe and recipe.root
    end,
    IsTradeSkillLinked = function() return w.foreign.linked == true end,
    IsTradeSkillGuild = function() return w.foreign.guild == true end,
    IsNPCCrafting = function() return w.foreign.npc == true end,
  }
  _G.Enum = { CraftingReagentType = { Modifying = 0, Basic = game.BASIC } }
  _G.GetSpellBaseCooldown = function(spellID)
    local recipe = w.recipes[spellID]
    return recipe and recipe.base or 0, 0
  end
  _G.C_Spell = {
    GetSpellInfo = function(spellID)
      local recipe = w.recipes[spellID]
      if not recipe or not recipe.castTime then
        return nil
      end
      return { name = recipe.info.name, castTime = recipe.castTime }
    end,
  }
  _G.UnitCastingInfo = function(unit)
    assert(unit == "player")
    return w.casting
  end

  local professionsFrame = frame(true)
  professionsFrame.CraftingPage = {
    visible = true,
    IsVisible = function(self) return self.visible end,
  }
  _G.ProfessionsFrame = professionsFrame
  w.frame = professionsFrame

  _G.GetProfessions = function()
    local list = w.professionIndexes
    return list[1], list[2], list[3], list[4], list[5], list[6]
  end
  _G.GetProfessionInfo = function(index)
    local info = w.professions[index]
    if not info then
      error("bad profession index")
    end
    return unpack(info)
  end

  _G.MarginatorDB = { cooldownRecipes = {}, snapshots = {} }
  _G.C_Timer = { After = function(_, fn) fn() end }
  _G.time = function() return game.NOW end

  _G.Constants = { InventoryConstants = { NumCharacterBankSlots = 2, NumReagentBagSlots = 1 } }
  _G.NUM_BAG_SLOTS = 4
  _G.BankFrame = frame(true)
  w.bank = _G.BankFrame
  _G.C_Container = {
    GetContainerNumSlots = function(bag)
      local slots = w.containers[bag]
      return slots and #slots or 0
    end,
    GetContainerItemInfo = function(bag, slotIndex)
      local slots = w.containers[bag]
      return slots and slots[slotIndex]
    end,
    UseContainerItem = function(bag, slotIndex)
      w.used[#w.used + 1] = { bag, slotIndex }
    end,
  }

  local function counter(source)
    return function(itemID, includeBank)
      local count = source[itemID]
      if not count then
        return 0
      end
      return includeBank and count.all or count.bags
    end
  end
  _G.C_Item = { GetItemCount = counter(w.counts) }
  _G.GetItemCount = counter(w.legacyCounts)

  return w
end

-- What a test sets on the namespace for the parts Main.lua and UI/ supply.
function game.wire(ns)
  local refreshes = { count = 0 }
  ns.CharKey = function() return game.CHAR_KEY end
  ns.Debug = { Log = function() end }
  ns.RequestRefresh = function() refreshes.count = refreshes.count + 1 end
  ns.cooldowns = {}
  return refreshes
end

function game.clear()
  for _, name in ipairs(GLOBALS) do
    _G[name] = nil
  end
end

return game
