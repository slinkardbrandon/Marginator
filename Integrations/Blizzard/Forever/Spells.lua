local _, ns = ...

-- Spells. A recipe ID is a spell ID, so these take either.
local Adapter = ns.Integrations.Blizzard

local function pass(ok, ...)
  if ok then
    return ...
  end
end

local function call(fn, ...)
  if type(fn) ~= "function" then
    return
  end
  return pass(pcall(fn, ...))
end

-- cooldownMs, gcdMs. Not confirmed on Forever.
function Adapter.BaseCooldown(spellID)
  return call(GetSpellBaseCooldown, spellID)
end

-- { name, castTime = ms, ... }. Same call TSM uses on Forever
-- (LibTSMWoW/Source/API/Spell.lua).
function Adapter.SpellInfo(spellID)
  local api = C_Spell
  return call(type(api) == "table" and api.GetSpellInfo, spellID)
end

function Adapter.IsCasting()
  local ok, name = pcall(function()
    return UnitCastingInfo("player")
  end)
  return ok and name ~= nil
end
