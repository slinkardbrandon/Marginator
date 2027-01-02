local _, ns = ...

-- Saved data is filed per character under "<Name>-<Realm>". Forever names have
-- a first and last name ("Mrs Poppy"). Older versions kept only the first word,
-- so two characters with the same first name shared one queue, craft log and
-- snapshot. Pure: the saved tables come in as arguments.
local CharKeys = {}
ns.CharKeys = CharKeys

function CharKeys.Build(name, realm)
  return (name or "?") .. "-" .. (realm or "?")
end

-- The key older versions used for this character, or nil when it was the same.
function CharKeys.Old(name, realm)
  local first = type(name) == "string" and name:match("^(%S+)%s")
  if first then
    return CharKeys.Build(first, realm)
  end
end

-- Moves each named table's entry from the old key to the new one, unless the
-- new key already has one. A key two characters shared goes to whichever logs
-- in first. Returns how many entries moved.
function CharKeys.Move(db, tables, old, new)
  local moved = 0
  for _, name in ipairs(tables) do
    local t = db[name]
    if type(t) == "table" and t[old] ~= nil and t[new] == nil then
      t[new], t[old] = t[old], nil
      moved = moved + 1
    end
  end
  return moved
end
