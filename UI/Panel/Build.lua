local _, ns = ...

-- Builds the overlay once, the first time the crafting page exists.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Widths below are tuned for a 10px font and scale with the font size.
local BASE_QUANTITY_WIDTH = 40
local BASE_SPEND_WIDTH = 85
local BASE_TOTAL_WIDTH = 85
local BASE_REMOVE_WIDTH = 18

-- A Queue tab row: back to Blizzard's view with that recipe selected, when
-- its profession is the one open.
local function onQueueRowClick(item, part)
  if Panel.Scope() ~= "profession" or not ns.Recipes.IsProfessionOpen(item.professionID) then
    return
  end
  Panel.Close(true)
  if part then
    internal.selectRecipe(part.recipeID, Style.ItemName(part.itemID))
  else
    internal.selectRecipe(item.recipeID, item.name)
  end
end

function Panel.Init()
  local page = internal.craftingPage()
  if Panel.frame or not page then
    return
  end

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

  -- Our own frame, on the window so it can follow either page. Blizzard's
  -- frames are only ever hooked.
  local book = internal.bookPage()
  local panel = CreateFrame("Frame", "MarginatorPanel", ns.Integrations.Blizzard.Frame(), "BackdropTemplate")
  Panel.frame = panel
  local pageLevel = math.max(page:GetFrameLevel(), book and book:GetFrameLevel() or 0)
  ns.Debug.Log("overlay built, page level", pageLevel, "book page", book ~= nil)
  internal.placeOverlay(panel, page)
  -- Set before any child is made, so the children start above it too.
  panel:SetFrameLevel(math.max(pageLevel + internal.FRAME_LEVEL_ABOVE_PAGE, internal.MIN_FRAME_LEVEL))
  -- Clicks stop here instead of reaching the page underneath.
  panel:EnableMouse(true)
  Style.ApplyBackdrop(panel)
  -- Opaque, so the page's text does not show through.
  panel:SetBackdropColor(0, 0, 0, 1)
  panel:Hide()

  local tabs = internal.buildTabs(panel)

  -- One All recipes view per page: the book page's has a Profession column.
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

  -- The overlay follows whichever page is on screen.
  local function onPageShow()
    ns.Debug.Log("page OnShow, overlayShown(saved)", MarginatorDB.overlayShown)
    -- Synchronous, so the strip slot is ours before other addons look.
    if MarginatorDB.overlayShown then
      Panel.Open(false)
    end
    internal.updateFooter()
    ns.RequestRefresh()
  end
  local function onPageHide()
    ns.Debug.Log("page OnHide")
    local other = internal.visiblePage()
    if other and panel:IsShown() then
      internal.placeOverlay(panel, other)
      ns.RequestRefresh()
      return
    end
    -- Not remembered: the next page to show reopens it from overlayShown.
    panel:Hide()
    ns.SideTab.Release()
    ns.Tracker.Refresh()
  end
  for _, each in ipairs({ page, book }) do
    each:HookScript("OnShow", onPageShow)
    each:HookScript("OnHide", onPageHide)
  end
  Panel.Render()
  if internal.visiblePage() and MarginatorDB.overlayShown then
    Panel.Open(false)
  end
end
