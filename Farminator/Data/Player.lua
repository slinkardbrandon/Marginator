local _, ns = ...

-- Reads the player's level, faction, gathering skills and lure state into
-- the ctx.player shape Core/Zones.lua expects.
local Player = {}
ns.Player = Player

-- skillLine IDs, the 7th return of GetProfessionInfo (TSM ProfessionBook.lua).
local SKILL_LINES = { [182] = "herbalism", [186] = "mining", [356] = "fishing" }
-- Fishing poles: item class Weapon (2), subclass Fishing Pole (20). From FishMate.
local POLE_CLASS, POLE_SUBCLASS = 2, 20
local MAIN_HAND_SLOT = 16

local function readSkills()
  local skills, fishingModifier = {}, 0
  if not (GetProfessions and GetProfessionInfo) then
    return skills, fishingModifier
  end
  local ok, prof1, prof2, archaeology, fishing, cooking = pcall(GetProfessions)
  if not ok then
    return skills, fishingModifier
  end
  for _, index in ipairs({ prof1 or false, prof2 or false, archaeology or false, fishing or false,
    cooking or false }) do
    if index then
      -- name, icon, rank, maxRank, numSpells, spellOffset, skillLine, rankModifier
      local infoOk, _, _, rank, _, _, _, skillLine, modifier = pcall(GetProfessionInfo, index)
      local key = infoOk and SKILL_LINES[skillLine]
      if key and type(rank) == "number" then
        skills[key] = rank
        if key == "fishing" then
          fishingModifier = modifier or 0
        end
      end
    end
  end
  return skills, fishingModifier
end

local function poleEquipped()
  if not (GetInventoryItemID and C_Item and C_Item.GetItemInfoInstant) then
    return false
  end
  local itemID = GetInventoryItemID("player", MAIN_HAND_SLOT)
  if not itemID then
    return false
  end
  local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
  return classID == POLE_CLASS and subClassID == POLE_SUBCLASS
end

local function lureActive()
  if not GetWeaponEnchantInfo then
    return false
  end
  local ok, hasMainHandEnchant = pcall(GetWeaponEnchantInfo)
  return ok and hasMainHandEnchant and poleEquipped() or false
end

local function bagCounts()
  local counts = {}
  for itemID in pairs(ns.LURES or {}) do
    local count = GetItemCount and GetItemCount(itemID) or 0
    if count > 0 then
      counts[itemID] = count
    end
  end
  return counts
end

function Player.Read()
  local skills, skillModifier = readSkills()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  return {
    level = UnitLevel("player") or 1,
    faction = type(faction) == "string" and faction:lower() or "contested",
    skills = skills,
    lureActive = lureActive(),
    skillModifier = skillModifier,
    bagCounts = bagCounts(),
  }
end

function Player.HasGathering(player)
  local skills = player.skills
  return skills.herbalism ~= nil or skills.mining ~= nil or skills.fishing ~= nil
end
