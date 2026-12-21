local _, ns = ...

-- This character's professions, as the client lists them.
local Snapshot = ns.Snapshot
local blizzard = ns.Integrations.Blizzard

-- Professions with no recipe window. GetProfessions lists them too.
local NO_RECIPES = {
  [182] = true, -- Herbalism
  [393] = true, -- Skinning
  [356] = true, -- Fishing
  [794] = true, -- Archaeology
}

-- Returns { [professionID] = name } and { [professionID] = icon } for this
-- character's crafting professions, or empty tables when the client can't
-- say. A saved snapshot with the same name keeps its own ID, in case the
-- two APIs number a profession apart.
local function readProfessions()
  local known, icons = {}, {}
  local professions = blizzard.Professions()
  if #professions == 0 then
    return known, icons
  end
  local byName = {}
  for id, snapshot in pairs(Snapshot.All()) do
    if snapshot.name then
      byName[snapshot.name] = id
    end
  end
  for _, profession in ipairs(professions) do
    local name, icon, _, _, _, _, skillLine = unpack(profession.info, 1, 7)
    if name and skillLine and not NO_RECIPES[skillLine] then
      local id = byName[name] or skillLine
      known[id] = name
      icons[id] = icon
    end
  end
  return known, icons
end

-- Every profession this character has, gathering and secondary ones too, in
-- the client's order: { { name, icon, rank, maxRank, modifier } }. Empty when
-- the client can't say.
function Snapshot.ProfessionLevels()
  local levels = {}
  for _, profession in ipairs(blizzard.Professions()) do
    local name, icon, rank, maxRank, _, _, _, modifier = unpack(profession.info, 1, 8)
    if name then
      levels[#levels + 1] = { name = name, icon = icon, rank = rank, maxRank = maxRank, modifier = modifier }
    end
  end
  return levels
end

function Snapshot.KnownProfessions()
  return (readProfessions())
end

-- { [professionID] = icon texture }, for compact profession columns.
function Snapshot.ProfessionIcons()
  local _, icons = readProfessions()
  return icons
end
