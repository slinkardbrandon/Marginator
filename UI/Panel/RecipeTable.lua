local _, ns = ...

-- The recipe table: a sortable list of recipes with every number we know.
-- It owns its header, sorting, rows, dividers, tooltips and layout. Callers
-- pass facts and rows, so a column or display change reaches every table.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- COLUMNS with their widths at the panel's font size.
local function scaledColumns()
  local list = {}
  for index, column in ipairs(internal.COLUMNS) do
    local copy = {}
    for key, value in pairs(column) do
      copy[key] = value
    end
    copy.minWidth = Style.Scaled(column.minWidth, Panel.fontSize)
    copy.maxWidth = Style.Scaled(column.maxWidth, Panel.fontSize)
    list[index] = copy
  end
  return list
end

local function sameKeys(a, b)
  if #a ~= #b then
    return false
  end
  for index, column in ipairs(a) do
    if column.key ~= b[index].key then
      return false
    end
  end
  return true
end

-- A view from createView, plus SetColumns, SortKey and a SetItems that also
-- repaints the header. It has no columns until the first SetColumns.
local function createRecipeTable(panel, tabs, emptyText)
  local view
  view = internal.createView(panel, tabs,
    function(row, result) internal.initRecipeRow(row, result, view) end, emptyText)
  view.allColumns = scaledColumns()
  view.columns = {}
  internal.buildRecipeHeader(view)
  internal.addRecipeLayout(view)

  -- facts = { scope = "profession"|"all", searching, hasSaleRate, canSkillUp }
  function view:SetColumns(facts)
    self.searching = facts.searching == true
    local columns = ns.Columns.Visible(self.allColumns, facts)
    if sameKeys(columns, self.columns) then
      return
    end
    self.columns = columns
    self:Refit()
  end

  -- What the table is sorted by: `sortKey, descending`.
  function view:SortKey()
    return internal.activeKey(self.columns), MarginatorDB.sortDescending ~= false
  end

  local setItems = view.SetItems
  function view:SetItems(rows, resetScroll)
    setItems(self, rows, resetScroll)
    internal.updateRecipeHeader(self)
  end

  view:SetShown(false)
  return view
end

internal.createRecipeTable = createRecipeTable
