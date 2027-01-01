local _, ns = ...

-- One dial per row: its name, its value, and - and + to move it. Clicking
-- the value types a number, or moves a choice on. Right-click resets it.
local SettingsPage = ns.SettingsPage
local internal = SettingsPage.internal
local Style = ns.Style
local THEME = Style.THEME
local COLORS = Style.COLORS

-- Tuned for a 10px font.
local BASE_VALUE_WIDTH = 120
local BASE_STEP_WIDTH = 20
local MAX_LETTERS = 8

local function setDial(name, value)
  if ns.Strategy.SetDial(MarginatorDB.strategy, name, value) then
    ns.StrategyChanged()
  end
end

local function step(row, direction)
  local name = row.dial.name
  setDial(name, ns.Strategy.StepDial(name, ns.Strategy.Resolve(MarginatorDB.strategy)[name], direction))
end

local function closeBox(row)
  if row.Box then
    row.Box:ClearFocus()
    row.Box:Hide()
  end
end

-- Enter keeps the typed value; Escape or clicking away changes nothing.
local function openBox(row)
  local box = row.Box
  if not box then
    box = CreateFrame("EditBox", nil, row)
    box:SetAllPoints(row.Value)
    box:SetFrameLevel(row.Value:GetFrameLevel() + 2)
    box:SetAutoFocus(false)
    box:SetMaxLetters(MAX_LETTERS)
    box:SetFontObject("GameFontHighlight")
    local path, _, flags = box:GetFont()
    box:SetFont(path, internal.fontSize, flags)
    box:SetJustifyH("CENTER")
    local background = box:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(box)
    background:SetColorTexture(0, 0, 0, 0.85)
    box:SetScript("OnEnterPressed", function(self)
      -- Rows are recycled: read the dial the row shows now.
      local name = row.dial.name
      local value = ns.Strategy.ParseDial(name, self:GetText())
      closeBox(row)
      if value then
        setDial(name, value)
      else
        Style.Chat("that is not a usable value for " .. row.dial.label .. ".")
      end
    end)
    box:SetScript("OnEscapePressed", function() closeBox(row) end)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    row.Box = box
  end
  -- The number alone, in the unit the row shows.
  local name = row.dial.name
  local text = ns.Strategy.DialText(name, ns.Strategy.Resolve(MarginatorDB.strategy)[name])
  box:SetText(text:match("^[%d%.]+") or "")
  box:Show()
  box:SetFocus()
  box:HighlightText()
end

local function onValueClick(row, button)
  GameTooltip:Hide()
  local dial = row.dial
  if button == "RightButton" then
    ns.Strategy.ResetDial(MarginatorDB.strategy, dial.name)
    ns.StrategyChanged()
  elseif dial.name == "hassle" then
    return
  elseif dial.step then
    openBox(row)
  else
    step(row, 1)
  end
end

local function recipeName(recipeID)
  local result = ns.Panel.ResultFor(recipeID)
  return result and result.recipe.name or ("Recipe " .. recipeID)
end

local function hassleLines(hassle)
  local recipeIDs = {}
  for recipeID in pairs(hassle) do
    recipeIDs[#recipeIDs + 1] = recipeID
  end
  table.sort(recipeIDs)
  for _, recipeID in ipairs(recipeIDs) do
    Style.StatLine(recipeName(recipeID), hassle[recipeID] .. "g per craft")
  end
end

local function showTooltip(row)
  local Strategy = ns.Strategy
  local dial = row.dial
  if not dial then
    return
  end
  local dials = Strategy.Resolve(MarginatorDB.strategy)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(dial.label, COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3])
  Style.NoteLine(dial.help, COLORS.WHITE)
  if dial.name == "hassle" then
    hassleLines(dials.hassle)
  end
  if not Strategy.DialUsed(dials, dial.name) then
    Style.NoteLine("Does nothing while Demand from is set to " .. Strategy.DialText("demandModel", dials.demandModel)
      .. ".", COLORS.WARNING)
  end
  if row.changed then
    Style.StatLine(Strategy.PRESET_NAMES[dials.preset] .. " uses",
      Strategy.DialText(dial.name, Strategy.PRESETS[dials.preset][dial.name]))
    Style.NoteLine("Right-click the value to go back to it.", COLORS.GREY)
  end
  GameTooltip:Show()
end

local function stepButton(row, label, direction)
  local width = Style.Scaled(BASE_STEP_WIDTH, internal.fontSize)
  return Style.TextButton(row, label, width, internal.fontSize, function() step(row, direction) end)
end

local function buildRow(row)
  local fontSize = internal.fontSize
  Style.StyleRow(row)
  row:SetScript("OnEnter", showTooltip)

  row.More = stepButton(row, "+", 1)
  row.More:SetPoint("RIGHT", row, "RIGHT", -4, 0)

  row.Value = CreateFrame("Button", nil, row)
  row.Value:SetSize(Style.Scaled(BASE_VALUE_WIDTH, fontSize), fontSize + 6)
  row.Value:SetPoint("RIGHT", row.More, "LEFT", -2, 0)
  row.Value:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.Value.Text = Style.CreateText(row.Value, "GameFontHighlight", "CENTER", fontSize)
  row.Value.Text:SetAllPoints(row.Value)
  row.Value:SetScript("OnClick", function(_, button) onValueClick(row, button) end)
  row.Value:SetScript("OnEnter", function() showTooltip(row) end)
  row.Value:SetScript("OnLeave", function() GameTooltip:Hide() end)

  row.Less = stepButton(row, "-", -1)
  row.Less:SetPoint("RIGHT", row.Value, "LEFT", -2, 0)

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.Name:SetPoint("RIGHT", row.Less, "LEFT", -4, 0)

  -- The Advanced heading uses the same rows. Shown over the whole row.
  row.Heading = Style.TextButton(row, "", 1, fontSize, function() internal.toggleAdvanced() end)
  row.Heading:ClearAllPoints()
  row.Heading:SetAllPoints(row)
  row.Heading.Text:ClearAllPoints()
  row.Heading.Text:SetPoint("LEFT", row.Heading, "LEFT", 4, 0)
end

-- element = { dial = Strategy.DIALS entry } or { heading = text }.
function internal.initRow(row, element)
  if not row.Name then
    buildRow(row)
  end
  closeBox(row)
  local dial = element.dial
  row.dial = dial
  row.changed = false
  row.Heading:SetShown(dial == nil)
  row.Name:SetShown(dial ~= nil)
  row.Value:SetShown(dial ~= nil)
  local steps = dial ~= nil and dial.name ~= "hassle"
  row.Less:SetShown(steps)
  row.More:SetShown(steps)
  if not dial then
    row.Heading.Text:SetText(element.heading)
    return
  end

  local Strategy = ns.Strategy
  local saved = MarginatorDB.strategy
  local dials = Strategy.Resolve(saved)
  local text = Strategy.DialText(dial.name, dials[dial.name])
  row.changed = saved.dials[dial.name] ~= nil
    and text ~= Strategy.DialText(dial.name, Strategy.PRESETS[dials.preset][dial.name])
  row.Name:SetText(dial.label)
  row.Value.Text:SetText(text)
  Style.SetColor(row.Value.Text, row.changed and COLORS.GOLD or THEME.TAB_TEXT)
  -- Dimmed when the demand model never reads it.
  local alpha = Strategy.DialUsed(dials, dial.name) and 1 or 0.45
  row.Name:SetAlpha(alpha)
  row.Value.Text:SetAlpha(alpha)
end
