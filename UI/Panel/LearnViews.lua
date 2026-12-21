local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Built in Init: one view per page, as for All recipes, each with and
-- without the Skill column.
local function createLearnViews(panel, tabs)
  local function scaled(column)
    local copy = {}
    for key, value in pairs(column) do
      copy[key] = value
    end
    if not column.trend and not column.fixed then
      copy.width = Style.Scaled(column.width, Panel.fontSize)
    end
    return copy
  end
  local function columnsFor(book, withSkill)
    local list = book and { scaled(internal.LEARN_PROFESSION_COLUMN) } or {}
    for _, column in ipairs(internal.LEARN_COLUMNS) do
      if withSkill or column.key ~= "skill" then
        list[#list + 1] = scaled(column)
      end
    end
    return list
  end
  local function learnView(viewColumns)
    local view = internal.createView(panel, tabs,
      function(row, item) internal.initLearnRow(row, item, viewColumns) end, "")
    view.columns = viewColumns
    view.headerButtons = internal.buildLearnHeader(view.header, viewColumns)
    view:SetShown(false)
    return view
  end
  Panel.learnViews = {
    profession = learnView(columnsFor(false, false)),
    ["profession+skill"] = learnView(columnsFor(false, true)),
    all = learnView(columnsFor(true, false)),
    ["all+skill"] = learnView(columnsFor(true, true)),
  }
end

internal.createLearnViews = createLearnViews
