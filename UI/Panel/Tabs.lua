local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local TAB_LABELS = {
  picks = "Craft today",
  all = "All recipes",
  learn = "Learn",
  queue = "Queue",
}

local function activeTab()
  return ns.Overlay.Tab(MarginatorDB.tab)
end

local function buildTabs(panel)
  local tabs = CreateFrame("Frame", nil, panel)
  tabs:SetHeight(Panel.headerHeight)
  tabs:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
  tabs:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)

  local underline = tabs:CreateTexture(nil, "ARTWORK")
  underline:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  underline:SetHeight(1)
  underline:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", 0, 0)
  underline:SetPoint("BOTTOMRIGHT", tabs, "BOTTOMRIGHT", 0, 0)

  Panel.tabButtons = {}
  local offset = 0
  for _, key in ipairs(ns.Overlay.TABS) do
    local button = CreateFrame("Button", nil, tabs)
    local text = Style.CreateText(button, "GameFontNormal", "LEFT", Panel.fontSize)
    text:SetPoint("LEFT", button, "LEFT", 2, 0)
    text:SetText(TAB_LABELS[key])
    button.Text = text
    button:SetSize(text:GetStringWidth() + 20, Panel.headerHeight)
    button:SetPoint("LEFT", tabs, "LEFT", offset, 0)
    button:SetScript("OnClick", function()
      MarginatorDB.tab = key
      Panel.Render()
    end)
    Panel.tabButtons[key] = button
    offset = offset + button:GetWidth()
  end

  -- Which page the overlay ranks, so the book page and a single profession
  -- can be told apart at a glance. On the book page it also stands in for
  -- the skill bars the overlay covers; hover for names.
  local scope = CreateFrame("Frame", nil, tabs)
  scope:SetPoint("TOPRIGHT", tabs, "TOPRIGHT", -2, 0)
  scope:SetPoint("BOTTOMLEFT", tabs, "BOTTOMLEFT", offset + 8, 0)
  Panel.scopeLabel = Style.CreateText(scope, "GameFontNormal", "RIGHT", Panel.fontSize)
  Panel.scopeLabel:SetAllPoints(scope)
  scope:EnableMouse(true)
  scope:SetScript("OnEnter", function(self)
    if Panel.scope ~= "all" or not Panel.levels or #Panel.levels == 0 then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText("All professions")
    for _, level in ipairs(Panel.levels) do
      local value = tostring(level.rank or "?")
      if level.modifier and level.modifier > 0 then
        value = value .. " (+" .. level.modifier .. ")"
      end
      local label = (level.icon and Style.InlineIcon(level.icon, Panel.fontSize) or "") .. level.name
      Style.StatLine(label, value .. " / " .. tostring(level.maxRank or "?"))
    end
    GameTooltip:Show()
  end)
  scope:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return tabs
end

internal.activeTab = activeTab
internal.buildTabs = buildTabs
