local _, ns = ...

-- Builds the views in the hub's content area, once.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Widths below are tuned for a 10px font and scale with the font size.
local BASE_QUANTITY_WIDTH = 40
local BASE_SPEND_WIDTH = 85
local BASE_TOTAL_WIDTH = 85
local BASE_REMOVE_WIDTH = 18

-- What to rank right now: the open profession, or every one.
function Panel.Scope()
  local Hub = ns.Hub
  return Hub.Scope(Hub.IsShown(), Hub.state.entry, Hub.OpenProfession())
end

-- A Queue row opens its recipe in the hub's right pane. A part always comes
-- from its item's profession.
local function onQueueRowClick(item, part)
  ns.Hub.OpenRecipe({
    id = part and part.recipeID or item.recipeID,
    professionID = item.professionID,
    professionName = item.professionName,
    name = part and Style.ItemName(part.itemID) or item.name,
    icon = not part and item.icon or nil,
  })
end

-- Needs the hub's frame and saved variables. The hub renders when it shows.
function Panel.Init()
  local panel, tabs = ns.Hub.content, ns.Hub.tabHeader
  if Panel.frame or not panel then
    return
  end
  Panel.frame = panel

  -- Font size is read once. Changing it needs a /reload.
  Panel.fontSize = Style.FontSize()
  Panel.headerHeight = Panel.fontSize + 10
  Panel.rowHeight = Panel.fontSize + 8
  Panel.quantityWidth = Style.Scaled(BASE_QUANTITY_WIDTH, Panel.fontSize)
  Panel.spendWidth = Style.Scaled(BASE_SPEND_WIDTH, Panel.fontSize)
  Panel.totalWidth = Style.Scaled(BASE_TOTAL_WIDTH, Panel.fontSize)
  Panel.removeWidth = Style.Scaled(BASE_REMOVE_WIDTH, Panel.fontSize)

  local withSaleRate = ns.SaleRate.IsAvailable()
  local function scaled(column)
    return {
      key = column.key,
      label = column.label,
      tip = column.tip,
      format = column.format,
      justify = column.justify,
      priority = column.priority,
      minWidth = Style.Scaled(column.minWidth, Panel.fontSize),
      maxWidth = Style.Scaled(column.maxWidth, Panel.fontSize),
    }
  end
  local columns, allColumns = {}, { scaled(internal.PROFESSION_COLUMN) }
  for _, column in ipairs(internal.ALL_COLUMNS) do
    if withSaleRate or not column.needsSaleRate then
      columns[#columns + 1] = scaled(column)
      allColumns[#allColumns + 1] = scaled(column)
    end
  end

  -- One All recipes view per scope: all professions' has a Profession column.
  local function recipeView(viewColumns)
    local view
    view = internal.createView(panel, tabs,
      function(row, result) internal.initRecipeRow(row, result, view) end, "No recipes")
    view.columns = viewColumns
    view.headerButtons, view.headerCells, view.nameButton = internal.buildRecipeHeader(view.header, viewColumns)
    internal.addRecipeLayout(view)
    view:SetShown(false)
    return view
  end
  Panel.recipeView = recipeView(columns)
  Panel.recipeViewAll = recipeView(allColumns)

  internal.createLearnViews(panel, tabs)

  Panel.footer = internal.buildFooter(panel)
  Panel.pickView = internal.createView(panel, tabs, internal.initPickRow, "Nothing worth crafting right now",
    Panel.footer)
  internal.buildPickHeader(Panel.pickView.header)

  Panel.queueView = ns.QueueView.Create(panel, { compact = false, onRowClick = onQueueRowClick })
  Panel.queueView.frame:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  Panel.queueView.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
  Panel.queueView.frame:Hide()
  ns.Batch.Register(Panel.queueView)

  Panel.historyView = ns.CraftLogList.Create(panel)
  Panel.historyView.frame:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  Panel.historyView.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
  Panel.historyView.frame:Hide()
  ns.CraftLogList.ClearButton(Panel.historyView.frame):SetPoint("TOPLEFT", Panel.historyView.frame, "TOPLEFT", 0, 0)
end
