local _, ns = ...

-- The one Farminator window: zones ranked by gather or fish value, each row
-- expanding into what can be gathered and fished there. No business rules;
-- Core/Zones.lua builds and sorts the list.
local Window = {}
ns.Window = Window

local FRAME_NAME = "FarminatorWindow"
local WIDTH, HEIGHT = 560, 440
local FONT_SIZE = 12
local ROW_HEIGHT = FONT_SIZE + 8
local PADDING = 10

local WHITE = { 1, 1, 1 }
local GOLD = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }
local BAD = { 1, 0.25, 0.25 }
-- Blizzard's quest difficulty colors.
local LEVEL_COLORS = {
  red = { 1, 0.1, 0.1 },
  orange = { 1, 0.5, 0.25 },
  yellow = { 1, 1, 0 },
  green = { 0.25, 0.75, 0.25 },
  grey = GREY,
}

local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local FOOTER = "Estimates from GatherMate2 nodes and catch tables, priced like Marginator. Last Auctionator scan: %s."
  .. " Fishing per hour assumes %ds per cast (%s). %s"
local CLOCK_KNOWN = "Fish shown for %02d:00-%02d:00 server time."
local CLOCK_UNKNOWN = "Server time unknown: fish are averaged over the day."
local CYCLE_MEASURED = "your FishMate average"
local CYCLE_DEFAULT = "default until FishMate has 5 catches"
local NO_GATHERMATE = "GatherMate2 is not loaded: showing fishing only."
local NO_PROFESSIONS = "No gathering professions."
local NOTHING = "Nothing to gather or fish yet."

local frame
local mode = "gather"
local expanded = {} -- [uiMapID] = true, this session only
local zones = {}
local buildZones -- function() -> list, set by Window.Init

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------

local function money(copper)
  if copper == nil then
    return "unknown"
  end
  if copper < 1 then
    return "0c"
  end
  return GetMoneyString(math.floor(copper))
end

local function itemName(itemID, fallback)
  if itemID and C_Item and C_Item.GetItemInfo then
    local name = C_Item.GetItemInfo(itemID)
    if name then
      return name
    end
  end
  return fallback or ("item " .. tostring(itemID))
end

local function zoneName(zone)
  if C_Map and C_Map.GetMapInfo then
    local info = C_Map.GetMapInfo(zone.uiMapID)
    if info and info.name then
      return info.name
    end
  end
  return zone.name
end

local function percent(share)
  if share >= 1 then
    return string.format("%d%%", math.floor(share + 0.5))
  end
  return string.format("%.1f%%", share)
end

local function ago(epoch)
  if not epoch then
    return "never"
  end
  local seconds = math.max(0, time() - epoch)
  if seconds < 3600 then
    return math.floor(seconds / 60) .. " min ago"
  elseif seconds < 86400 then
    return math.floor(seconds / 3600) .. " h ago"
  end
  return math.floor(seconds / 86400) .. " days ago"
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function createText(parent, justify, template)
  local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
  local path, _, flags = text:GetFont()
  text:SetFont(path, FONT_SIZE, flags)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

local function setColor(text, color)
  text:SetTextColor(color[1], color[2], color[3])
end

-- Columns of a zone row, right to left from the row's right edge.
local COLUMNS = {
  { key = "Fish", width = 130 },
  { key = "Gather", width = 120 },
  { key = "PvP", width = 34 },
  { key = "Levels", width = 50 },
}

local function setupRow(row)
  if row.Name then
    return
  end
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  local right = row
  local point = "RIGHT"
  for _, column in ipairs(COLUMNS) do
    local text = createText(row, "RIGHT")
    text:SetWidth(column.width)
    text:SetPoint("RIGHT", right, point, right == row and -4 or -6, 0)
    row[column.key] = text
    right, point = text, "LEFT"
  end
  row.Name = createText(row, "LEFT")
  row.Name:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.Name:SetPoint("RIGHT", right, "LEFT", -6, 0)
  row.Detail = createText(row, "LEFT")
  row.Detail:SetPoint("LEFT", row, "LEFT", 20, 0)
  row.Detail:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  row:SetScript("OnClick", function(self)
    local element = self.element
    if element and element.zone then
      local id = element.zone.uiMapID
      expanded[id] = not expanded[id] or nil
      Window.Render()
    end
  end)
end

local function initRow(row, element)
  setupRow(row)
  row.element = element
  local zone = element.zone
  local isZone = zone ~= nil
  row.Name:SetShown(isZone)
  row.Detail:SetShown(not isZone)
  for _, column in ipairs(COLUMNS) do
    row[column.key]:SetShown(isZone)
  end
  if not isZone then
    row.Detail:SetText(element.text)
    setColor(row.Detail, element.color or WHITE)
    row.Detail:SetPoint("LEFT", row, "LEFT", element.indent or 20, 0)
    return
  end

  row.Name:SetText((expanded[zone.uiMapID] and "- " or "+ ") .. zoneName(zone))
  setColor(row.Name, GOLD)
  row.Levels:SetText(zone.min .. "-" .. zone.max)
  setColor(row.Levels, LEVEL_COLORS[zone.color] or WHITE)
  row.PvP:SetText(zone.pvp and "PvP" or "")
  setColor(row.PvP, BAD)
  row.Gather:SetText(#zone.gather > 0 and money(zone.gatherValue) or "")
  local fishText = ""
  if zone.fishing then
    fishText = zone.fishing.canFish and (money(zone.fishPerHour) .. " /hr") or "-"
  end
  row.Fish:SetText(fishText)
  setColor(row.Gather, mode == "gather" and WHITE or GREY)
  setColor(row.Fish, mode == "fish" and WHITE or GREY)
end

---------------------------------------------------------------------------
-- Elements
---------------------------------------------------------------------------

local function addDetails(elements, zone)
  local function add(text, color, indent)
    elements[#elements + 1] = { text = text, color = color, indent = indent }
  end
  for _, row in ipairs(zone.gather) do
    add(string.format("%s: %d nodes, %s each", itemName(row.itemID, row.name), row.nodes, money(row.price)))
  end
  local fishing = zone.fishing
  if not fishing then
    return
  end
  if not fishing.canFish then
    add(string.format("Fishing: can't fish yet (need %d skill, have %d)", fishing.need, fishing.effective), BAD)
  end
  for _, water in ipairs(fishing.waters) do
    local header = string.format("%s: %s catch chance", water.name, percent(fishing.chance * 100))
    if fishing.canFish then
      header = header .. string.format(", %s /hr, %s /cast (%s of catches priced)", money(water.perHour),
        money(water.value), percent(water.pricedShare))
    end
    add(header, GOLD)
    for _, row in ipairs(water.rows) do
      if row.share > 0 then
        local name = row.itemID and itemName(row.itemID, row.name) or row.name or "?"
        add(string.format("%s %s, %s", name, percent(row.share), money(row.price)), WHITE, 34)
      end
    end
  end
end

local function elementsFor()
  local elements = {}
  for _, zone in ipairs(zones) do
    elements[#elements + 1] = { zone = zone }
    if expanded[zone.uiMapID] then
      addDetails(elements, zone)
    end
  end
  return elements
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

local function updateModeButtons()
  frame.GatherButton:SetEnabled(mode ~= "gather")
  frame.FishButton:SetEnabled(mode ~= "fish")
end

function Window.Render()
  if not frame then
    return
  end
  ns.Zones.Sort(zones, mode)
  local elements = elementsFor()
  frame.ScrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
  updateModeButtons()
end

-- The 6 hour period the fish values are for. They only change between periods.
local function clockText(clock)
  if not clock then
    return CLOCK_UNKNOWN
  end
  local start = (ns.Fish.Period(clock.hour) - 1) * 6
  return string.format(CLOCK_KNOWN, start, start + 6)
end

-- Rebuilds the zone list from fresh data. Only while shown.
function Window.Rebuild()
  if not frame or not frame:IsShown() then
    return
  end
  local list, state = buildZones()
  zones = list
  local notices = {}
  if not state.hasProfessions then
    notices[#notices + 1] = NO_PROFESSIONS
  elseif not state.hasGatherMate then
    notices[#notices + 1] = NO_GATHERMATE
  end
  frame.Notice:SetText(table.concat(notices, " "))
  frame.EmptyLabel:SetShown(#zones == 0 and state.hasProfessions)
  frame.Footer:SetText(string.format(FOOTER, ago(state.scanTime), math.floor(state.cycleSeconds + 0.5),
    state.cycleMeasured and CYCLE_MEASURED or CYCLE_DEFAULT,
    clockText(state.clock)))
  Window.Render()
end

function Window.Toggle()
  if not frame then
    return
  end
  frame:SetShown(not frame:IsShown())
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------

local function anchor()
  frame:ClearAllPoints()
  local position = FarminatorDB.position
  if position then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position.x, position.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

local function modeButton(label, value)
  local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  button:SetSize(90, 22)
  button:SetText(label)
  button:SetScript("OnClick", function()
    mode = value
    Window.Render()
  end)
  return button
end

local function buildContents()
  local title = createText(frame, "LEFT", "GameFontNormal")
  title:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -PADDING)
  title:SetText("Farminator")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)

  frame.GatherButton = modeButton("Gathering", "gather")
  frame.GatherButton:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
  frame.FishButton = modeButton("Fishing", "fish")
  frame.FishButton:SetPoint("LEFT", frame.GatherButton, "RIGHT", 4, 0)

  frame.Notice = createText(frame, "LEFT")
  frame.Notice:SetPoint("LEFT", frame.FishButton, "RIGHT", 10, 0)
  frame.Notice:SetPoint("RIGHT", frame, "RIGHT", -PADDING, 0)
  setColor(frame.Notice, BAD)

  frame.Footer = createText(frame, "LEFT")
  frame.Footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PADDING, PADDING)
  frame.Footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, PADDING)
  frame.Footer:SetWordWrap(true)
  setColor(frame.Footer, GREY)

  frame.ScrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  frame.ScrollBox:SetPoint("TOPLEFT", frame.GatherButton, "BOTTOMLEFT", 0, -8)
  frame.ScrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING - 18, PADDING + 3 * FONT_SIZE + 8)

  frame.ScrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  frame.ScrollBar:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, 0)
  frame.ScrollBar:SetPoint("BOTTOMLEFT", frame.ScrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(ROW_HEIGHT)
  listView:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox, frame.ScrollBar, listView)

  frame.EmptyLabel = createText(frame, "CENTER", "GameFontDisable")
  frame.EmptyLabel:SetPoint("CENTER", frame.ScrollBox, "CENTER", 0, 0)
  frame.EmptyLabel:SetText(NOTHING)
  frame.EmptyLabel:Hide()
end

-- build: function() -> zones, { hasProfessions, hasGatherMate, scanTime, cycleSeconds, cycleMeasured, clock }
function Window.Init(build)
  if frame then
    return
  end
  buildZones = build

  frame = CreateFrame("Frame", FRAME_NAME, UIParent, "BackdropTemplate")
  frame:SetBackdrop(BACKDROP)
  frame:SetBackdropColor(0, 0, 0, 0.85)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    FarminatorDB.position = { x = self:GetLeft(), y = self:GetTop() }
    anchor()
  end)
  anchor()
  -- Escape closes it.
  tinsert(UISpecialFrames, FRAME_NAME)

  frame:Hide()
  buildContents()
  frame:SetScript("OnShow", Window.Rebuild)
end
