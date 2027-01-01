local _, ns = ...

-- The preset buttons, and the line under them that says what is picked.
local internal = ns.SettingsPage.internal
local Style = ns.Style
local THEME = Style.THEME
local COLORS = Style.COLORS

local BUTTON_GAP = 4
local BUTTON_PADDING = 16
local CUSTOM = "custom"

local function showTooltip(button)
  local Strategy = ns.Strategy
  GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
  if button.key == CUSTOM then
    GameTooltip:AddLine("Custom", COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3])
    Style.NoteLine("Lights up when you change a dial. Pick a preset to go back to its own values.", COLORS.WHITE)
  else
    GameTooltip:AddLine(Strategy.PRESET_NAMES[button.key], COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3])
    Style.NoteLine(Strategy.PRESET_NOTES[button.key], COLORS.WHITE)
    if Strategy.Resolve(MarginatorDB.strategy).custom then
      Style.NoteLine("Clears the dials you changed.", COLORS.WARNING)
    end
  end
  GameTooltip:Show()
end

local function createButton(parent, key, text, fontSize)
  local button = CreateFrame("Button", nil, parent)
  button.key = key
  button.fill = Style.Fill(button, THEME.TAB)
  button.edges = Style.Outline(button, THEME.TAB_EDGE)
  button.Text = Style.CreateText(button, "GameFontHighlight", "CENTER", fontSize)
  button.Text:SetPoint("CENTER", button, "CENTER", 0, 0)
  button.Text:SetText(text)
  button:SetSize(button.Text:GetStringWidth() + BUTTON_PADDING, fontSize + 10)
  button:SetScript("OnEnter", showTooltip)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return button
end

-- Returns a frame the caller anchors by its top corners. `frame.Refresh()`
-- lights the picked preset.
function internal.createPresets(parent, fontSize)
  local Strategy = ns.Strategy
  local frame = CreateFrame("Frame", nil, parent)
  frame:SetHeight(2 * fontSize + 22)

  local buttons = {}
  local function add(key, text)
    local button = createButton(frame, key, text, fontSize)
    if #buttons == 0 then
      button:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    else
      button:SetPoint("LEFT", buttons[#buttons], "RIGHT", BUTTON_GAP, 0)
    end
    buttons[#buttons + 1] = button
    return button
  end
  for _, key in ipairs(Strategy.PRESET_ORDER) do
    add(key, Strategy.PRESET_NAMES[key]):SetScript("OnClick", function()
      GameTooltip:Hide()
      Strategy.SetPreset(MarginatorDB.strategy, key)
      ns.StrategyChanged()
    end)
  end
  -- Only a light: there is nothing to switch to.
  add(CUSTOM, "Custom")

  frame.Note = Style.CreateText(frame, "GameFontHighlight", "LEFT", fontSize)
  frame.Note:SetPoint("TOPLEFT", buttons[1], "BOTTOMLEFT", 2, -6)
  frame.Note:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
  Style.SetColor(frame.Note, THEME.MUTED_TEXT)

  function frame.Refresh()
    local dials = Strategy.Resolve(MarginatorDB.strategy)
    local active = dials.custom and CUSTOM or dials.preset
    for _, button in ipairs(buttons) do
      Style.PaintButton(button, button.key == active)
    end
    frame.Note:SetText(dials.custom and Strategy.PRESET_NAMES[dials.preset] .. ", with your changes in gold."
      or Strategy.PRESET_NOTES[dials.preset])
  end
  return frame
end
