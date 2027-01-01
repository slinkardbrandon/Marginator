local _, ns = ...

-- The page itself: presets on top, the dials in a scroll list under them.
local SettingsPage = ns.SettingsPage
local internal = SettingsPage.internal
local Style = ns.Style

local BASE_ROW_HEIGHT = 22
-- Room for the scroll bar.
local BAR_WIDTH = 18

-- Advanced starts closed after every /reload.
local advancedOpen = false
local page

local function elements()
  local list, advanced = {}, {}
  for _, dial in ipairs(ns.Strategy.DIALS) do
    local target = dial.main and list or advanced
    target[#target + 1] = { dial = dial }
  end
  list[#list + 1] = { heading = (advancedOpen and "- " or "+ ") .. "Advanced" }
  if advancedOpen then
    for _, element in ipairs(advanced) do
      list[#list + 1] = element
    end
  end
  return list
end

-- Redraws the page if it is on screen. It catches up when it shows.
function SettingsPage.Refresh()
  if not page or not page.frame:IsVisible() then
    return
  end
  page.presets.Refresh()
  page.scrollBox:SetDataProvider(CreateDataProvider(elements()), ScrollBoxConstants.RetainScrollPosition)
end

function internal.toggleAdvanced()
  advancedOpen = not advancedOpen
  SettingsPage.Refresh()
end

-- Returns { frame }. The caller anchors `frame`. Called once; needs saved
-- variables.
function SettingsPage.Create(parent)
  -- Read once. Changing it needs a /reload.
  local fontSize = Style.FontSize()
  internal.fontSize = fontSize
  local frame = CreateFrame("Frame", nil, parent)
  page = { frame = frame }

  page.presets = internal.createPresets(frame, fontSize)
  page.presets:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  page.presets:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  page.scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  page.scrollBox:SetPoint("TOPLEFT", page.presets, "BOTTOMLEFT", 0, -4)
  page.scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BAR_WIDTH, 0)

  local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", page.scrollBox, "TOPRIGHT", 6, 0)
  scrollBar:SetPoint("BOTTOMLEFT", page.scrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(Style.Scaled(BASE_ROW_HEIGHT, fontSize))
  listView:SetElementInitializer("Button", internal.initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(page.scrollBox, scrollBar, listView)

  frame:SetScript("OnShow", SettingsPage.Refresh)
  return page
end
