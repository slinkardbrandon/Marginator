local _, ns = ...

-- The player: name, realm, money and professions.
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

local function pack(ok, ...)
  if ok then
    return { n = select("#", ...), ... }
  end
end

-- The player's full name. Forever names have a first and last name, and
-- UnitName returns them as two values ("Mrs", "Poppy"). Elsewhere the second
-- value is a realm or nothing, so the first alone is the name.
function Adapter.Name()
  local first, last = call(UnitName, "player")
  if type(first) ~= "string" then
    return nil
  end
  if type(last) == "string" and last ~= "" and not last:find("-", 1, true) then
    return first .. " " .. last
  end
  return first
end

function Adapter.Realm()
  return call(GetRealmName)
end

-- Copper.
function Adapter.Money()
  return call(GetMoney)
end

-- { { index, info }, ... }, one per profession GetProfessions lists, in its
-- order. `info` is GetProfessionInfo(index)'s values packed: name, icon,
-- rank, maxRank, numSpells, spellOffset, skillLine, modifier, ... with `n`.
-- A profession whose info fails to read is left out.
function Adapter.Professions()
  local professions = {}
  if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then
    return professions
  end
  -- GetProfessions returns up to six indexes, some nil.
  local ok, a, b, c, d, e, f = pcall(GetProfessions)
  if not ok then
    return professions
  end
  local indexes = { a, b, c, d, e, f }
  for slot = 1, 6 do
    local index = indexes[slot]
    if index then
      local info = pack(pcall(GetProfessionInfo, index))
      if info then
        professions[#professions + 1] = { index = index, info = info }
      end
    end
  end
  return professions
end

-- True when the player's action buttons act on key down rather than key up.
function Adapter.UsesKeyDown()
  return call(GetCVarBool, "ActionButtonUseKeyDown") and true or false
end
