local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal

-- One tab's content: a header strip, a scrolling list and an empty label.
-- `bottomAnchor` is the frame the list stops above, or nil for the panel edge.
local function createView(panel, tabs, initializer, emptyText, bottomAnchor)
  local view = {}

  view.header = CreateFrame("Frame", nil, panel)
  view.header:SetHeight(Panel.headerHeight)
  view.header:SetPoint("TOPLEFT", tabs, "BOTTOMLEFT", 0, -4)
  view.header:SetPoint("TOPRIGHT", tabs, "BOTTOMRIGHT", -18, -4)

  view.scrollBox = CreateFrame("Frame", nil, panel, "WowScrollBoxList")
  view.scrollBox:SetPoint("TOPLEFT", view.header, "BOTTOMLEFT", 0, -2)
  if bottomAnchor then
    view.scrollBox:SetPoint("BOTTOMRIGHT", bottomAnchor, "TOPRIGHT", -18, 4)
  else
    view.scrollBox:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -26, 8)
  end

  view.scrollBar = CreateFrame("EventFrame", nil, panel, "MinimalScrollBar")
  view.scrollBar:SetPoint("TOPLEFT", view.scrollBox, "TOPRIGHT", 6, 0)
  view.scrollBar:SetPoint("BOTTOMLEFT", view.scrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(Panel.rowHeight)
  listView:SetElementInitializer("Button", initializer)
  ScrollUtil.InitScrollBoxListWithScrollBar(view.scrollBox, view.scrollBar, listView)

  view.emptyLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  view.emptyLabel:SetPoint("CENTER", view.scrollBox, "CENTER", 0, 0)
  view.emptyLabel:SetText(emptyText)

  function view:SetShown(shown)
    self.shown = shown
    self.header:SetShown(shown)
    self.scrollBox:SetShown(shown)
    self.scrollBar:SetShown(shown)
    self.emptyLabel:SetShown(shown and self.isEmpty == true)
  end

  function view:SetEmptyText(text)
    self.emptyLabel:SetText(text)
  end

  -- Keeps the scroll position unless `resetScroll` is true.
  function view:SetItems(items, resetScroll)
    self.isEmpty = #items == 0
    self.scrollBox:SetDataProvider(CreateDataProvider(items),
      not resetScroll and ScrollBoxConstants.RetainScrollPosition)
    self.emptyLabel:SetShown(self.shown == true and self.isEmpty)
  end

  return view
end

internal.createView = createView
