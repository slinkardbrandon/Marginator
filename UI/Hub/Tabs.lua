local _, ns = ...

-- The tabs along the top of the content, and the scope label at their right.
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local Style = ns.Style
local THEME = Style.THEME

local TAB_LABELS = {
  picks = "Craft today",
  all = "All recipes",
  learn = "Learn",
  queue = "Queue",
  history = "History",
}
local ALL_TABS = { "picks", "all", "learn", "queue", "history" }

local TAB_GAP = 4
local TAB_PADDING = 20
local INSET = 8

local buttons = {}
local scope

-- The tab whose content shows: "picks", "all", "learn", "queue" or
-- "history".
function Hub.ActiveTab()
  return Hub.TabFor(state.entry.kind, state.tab)
end

-- Only a click on a tab is remembered. Landing on one is not.
local function onTabClick(key)
  Hub.ClearSearch()
  -- An entry's only tab is already showing.
  if #Hub.Tabs(state.entry.kind) == 1 then
    return
  end
  state.tab = key
  MarginatorDB.hub.tab = key
  ns.Panel.Render()
end

local function paint(button, active)
  local fill = active and THEME.TAB_ACTIVE or THEME.TAB
  local edge = active and THEME.TAB_EDGE_ACTIVE or THEME.TAB_EDGE
  button.fill:SetColorTexture(fill[1], fill[2], fill[3], fill[4])
  for _, texture in ipairs(button.edges) do
    texture:SetColorTexture(edge[1], edge[2], edge[3], edge[4])
  end
  Style.SetColor(button.Text, active and THEME.TAB_TEXT_ACTIVE or THEME.TAB_TEXT)
end
internal.paintButton = paint

-- Shows the selected entry's tabs, left to right, with the active one lit.
-- None is lit while search results cover them.
function Hub.RefreshTabs()
  local header = Hub.tabHeader
  if not header then
    return
  end
  for _, button in pairs(buttons) do
    button:Hide()
  end
  local active = not Hub.Searching() and Hub.ActiveTab()
  local offset = 0
  for _, key in ipairs(Hub.Tabs(state.entry.kind)) do
    local button = buttons[key]
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", offset, 1)
    button:Show()
    paint(button, key == active)
    offset = offset + button:GetWidth() + TAB_GAP
  end
  scope:ClearAllPoints()
  scope:SetPoint("TOPRIGHT", header, "TOPRIGHT", -2, 0)
  scope:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", offset + INSET, 0)
end

-- Every profession's skill, for the All professions label.
local function showScopeTooltip(self)
  local levels = ns.Panel.levels
  if ns.Panel.scope ~= "all" or not levels or #levels == 0 then
    return
  end
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
  GameTooltip:SetText("All professions")
  for _, level in ipairs(levels) do
    local value = tostring(level.rank or "?")
    if level.modifier and level.modifier > 0 then
      value = value .. " (+" .. level.modifier .. ")"
    end
    local label = (level.icon and Style.InlineIcon(level.icon, internal.fontSize) or "") .. level.name
    Style.StatLine(label, value .. " / " .. tostring(level.maxRank or "?"))
  end
  GameTooltip:Show()
end

function internal.buildTabs()
  local fontSize = internal.fontSize
  local height = fontSize + 14
  local header = CreateFrame("Frame", nil, Hub.content)
  Hub.tabHeader = header
  header:SetHeight(height + 1)
  header:SetPoint("TOPLEFT", Hub.content, "TOPLEFT", INSET, 0)
  header:SetPoint("TOPRIGHT", Hub.content, "TOPRIGHT", -INSET, 0)

  local line = header:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(THEME.OUTLINE[1], THEME.OUTLINE[2], THEME.OUTLINE[3], THEME.OUTLINE[4])
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)

  for _, key in ipairs(ALL_TABS) do
    local button = CreateFrame("Button", nil, header)
    button.fill = Style.Fill(button, THEME.TAB)
    button.edges = Style.Outline(button, THEME.TAB_EDGE, true)
    button.Text = Style.CreateText(button, "GameFontNormal", "CENTER", fontSize)
    button.Text:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.Text:SetText(TAB_LABELS[key])
    button:SetSize(button.Text:GetStringWidth() + TAB_PADDING, height)
    button:SetScript("OnClick", function() onTabClick(key) end)
    buttons[key] = button
  end

  scope = CreateFrame("Frame", nil, header)
  scope:EnableMouse(true)
  scope:SetScript("OnEnter", showScopeTooltip)
  scope:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ns.Panel.scopeLabel = Style.CreateText(scope, "GameFontNormal", "RIGHT", fontSize)
  ns.Panel.scopeLabel:SetAllPoints(scope)
  Style.SetColor(ns.Panel.scopeLabel, THEME.HEADER_TEXT)
  Hub.RefreshTabs()
end
