local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- One profession's icon and rank, with the cap only when it isn't reached:
-- "300", "56/75".
local function levelText(level)
  local text = (level.icon and Style.InlineIcon(level.icon, Panel.fontSize + 2) or (level.name .. " "))
    .. tostring(level.rank or "?")
  if level.rank and level.maxRank and level.rank < level.maxRank then
    text = text .. "/" .. level.maxRank
  end
  return text
end

-- "[icon] Alchemy" on a crafting page; on the book page every profession's
-- icon and skill, "[icon] 300  [icon] 56/75". Read once per refresh.
local function scopeText(scope)
  if scope == "all" then
    Panel.levels = ns.Snapshot.ProfessionLevels()
    if #Panel.levels == 0 then
      return "All professions"
    end
    local parts = {}
    for index, level in ipairs(Panel.levels) do
      parts[index] = levelText(level)
    end
    return table.concat(parts, "  ")
  end
  local names = ns.Snapshot.KnownProfessions()
  local icons = ns.Snapshot.ProfessionIcons()
  local id = ns.Recipes.OpenProfession()
  local name = id and names[id]
  if not name then
    return ""
  end
  return (icons[id] and Style.InlineIcon(icons[id], Panel.fontSize + 2) or "") .. name
end

internal.scopeText = scopeText
