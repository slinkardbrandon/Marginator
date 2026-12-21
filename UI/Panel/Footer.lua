local _, ns = ...

-- Footer ("Craft today" tab): totals, Start batch and data freshness.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- Tuned for a 10px font and scaled with the font size.
local BASE_START_BUTTON_WIDTH = 80

local FOOTER_LINES = 2
local FOOTER_REFRESH_SECONDS = 60

local function buildFooter(panel)
  local lineHeight = Panel.fontSize + 4
  local actionHeight = Panel.fontSize + 12
  local footer = CreateFrame("Frame", nil, panel)
  footer.lineHeight = lineHeight
  footer.actionHeight = actionHeight
  footer.baseHeight = actionHeight + lineHeight * FOOTER_LINES + 12
  footer:SetHeight(footer.baseHeight)
  footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 8)
  footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)

  local rule = footer:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.35)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", footer, "TOPLEFT", 0, 0)
  rule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, 0)

  -- Action line: the whole list's spend and profit, and the Start batch button.
  footer.StartButton = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
  footer.StartButton:SetSize(Style.Scaled(BASE_START_BUTTON_WIDTH, Panel.fontSize), actionHeight)
  footer.StartButton:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -5)
  footer.StartButton:SetText("Start batch")
  footer.StartButton:SetScript("OnClick", internal.onStartBatchClick)
  footer.StartButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Start batch")
    GameTooltip:AddLine(
      "Freezes this list as your build queue and switches to the Queue tab, "
        .. "which tracks the shopping, banking and crafting.",
      1, 1, 1, true
    )
    GameTooltip:AddLine("A rescan will not change a batch once it has started.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  footer.StartButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Brings back every recipe hidden with x. updateFooter sizes and shows it.
  footer.Unhide = Style.TextButton(footer, "", 1, Panel.fontSize, function()
    -- Only this list's recipes, to match the count; another profession's
    -- hidden recipes stay hidden. Cleared in place: Panel.ctx holds this
    -- same table.
    for _, result in ipairs(Panel.results or {}) do
      ns.pickEdits.dismissed[result.recipe.id] = nil
    end
    Panel.Reselect()
  end)
  footer.Unhide:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)
  footer.Unhide:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Unhide")
    GameTooltip:AddLine("Puts back every recipe you hid with x.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  footer.Unhide:HookScript("OnLeave", function() GameTooltip:Hide() end)
  footer.Unhide:Hide()

  footer.Totals = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - actionHeight / 2)
  footer.Totals:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)

  footer.Scan = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Scan:SetPoint("TOPLEFT", footer, "TOPLEFT", 2, -11 - actionHeight)
  footer.Scan:SetPoint("TOPRIGHT", footer, "TOPRIGHT", 0, -11 - actionHeight)

  footer.Tsm = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Tsm:SetPoint("TOPLEFT", footer.Scan, "BOTTOMLEFT", 0, -4)
  footer.Tsm:SetPoint("TOPRIGHT", footer.Scan, "BOTTOMRIGHT", 0, -4)

  -- One line per profession on the book page, empty elsewhere.
  footer.Sync = Style.CreateText(footer, "GameFontHighlight", "LEFT", Panel.fontSize)
  footer.Sync:SetPoint("TOPLEFT", footer.Tsm, "BOTTOMLEFT", 0, -4)
  footer.Sync:SetPoint("TOPRIGHT", footer.Tsm, "BOTTOMRIGHT", 0, -4)
  footer.Sync:SetJustifyV("TOP")
  footer.Sync:SetSpacing(4)

  -- Ages tick over while the window sits open.
  C_Timer.NewTicker(FOOTER_REFRESH_SECONDS, function()
    if footer:IsVisible() then
      internal.updateFooter()
    end
  end)
  return footer
end

internal.buildFooter = buildFooter
