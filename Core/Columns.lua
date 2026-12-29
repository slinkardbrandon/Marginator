local _, ns = ...

-- Which table columns fit a width, and how wide each one is. Pure.
local Columns = {}
ns.Columns = Columns

-- The columns to show, in order: those whose `shown(facts)` is true. A column
-- with no `shown` always shows.
-- facts = { scope = "profession"|"all", searching = boolean, hasSaleRate = boolean,
--           canSkillUp = boolean }
function Columns.Visible(columns, facts)
  local visible = {}
  for _, column in ipairs(columns) do
    if not column.shown or column.shown(facts) then
      visible[#visible + 1] = column
    end
  end
  return visible
end

-- The shown column to drop next: the highest priority number, or nil when
-- only priority 0 columns are left. A tie drops the one further right.
local function nextToDrop(columns, dropped)
  local worst
  for index, column in ipairs(columns) do
    if not dropped[index] and column.priority > 0
      and (worst == nil or column.priority >= columns[worst].priority) then
      worst = index
    end
  end
  return worst
end

-- `columns` is in display order: { key, minWidth, maxWidth, priority }.
-- `name` is { minWidth, maxWidth }. All widths are whole pixels.
-- Returns `visible, nameWidth`. `visible` is a list of { index, key, width }
-- in display order, where `index` points into `columns`.
-- Priority 0 columns never drop. When they do not fit they keep minWidth and
-- the name gets what remains, never below 0.
function Columns.Fit(columns, width, name)
  local columnsWidth = 0
  for _, column in ipairs(columns) do
    columnsWidth = columnsWidth + column.minWidth
  end

  local dropped = {}
  while columnsWidth + name.minWidth > width do
    local index = nextToDrop(columns, dropped)
    if not index then
      break
    end
    dropped[index] = true
    columnsWidth = columnsWidth - columns[index].minWidth
  end

  local visible = {}
  for index, column in ipairs(columns) do
    if not dropped[index] then
      visible[#visible + 1] = { index = index, key = column.key, width = column.minWidth }
    end
  end

  local spare = width - columnsWidth
  if spare <= name.maxWidth or #visible == 0 then
    return visible, math.max(spare, 0)
  end

  -- The name is full. One even pass over the columns; the name takes the rest.
  local share = math.floor((spare - name.maxWidth) / #visible)
  for _, entry in ipairs(visible) do
    local extra = math.min(share, columns[entry.index].maxWidth - entry.width)
    entry.width = entry.width + extra
    spare = spare - extra
  end
  return visible, spare
end
