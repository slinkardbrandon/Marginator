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

  Panel.recipeTable = internal.createRecipeTable(panel, tabs, "No recipes")
  Panel.searchTable = internal.createRecipeTable(panel, tabs, "No recipes match")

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

  Panel.settingsView = ns.SettingsPage.Create(panel)
  Panel.settingsView.frame:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  Panel.settingsView.frame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
  Panel.settingsView.frame:Hide()
end
