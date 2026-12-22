local _, ns = ...

-- "Craft today" tab: the inline box that overrides a pick's quantity.
local Panel = ns.Panel
local internal = Panel.internal

local function closeQuantityBox(row)
  local box = row.QuantityBox
  if box then
    box:ClearFocus()
    box:Hide()
  end
end

-- An inline box over the Make cell. Enter stores the typed quantity as an
-- override; Escape or clicking away closes it with no change.
local function openQuantityBox(row)
  local box = row.QuantityBox
  if not box then
    box = CreateFrame("EditBox", nil, row)
    box:SetAllPoints(row.Make)
    box:SetFrameLevel(row.Make:GetFrameLevel() + 2)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetFontObject("GameFontHighlight")
    local path, _, flags = box:GetFont()
    box:SetFont(path, Panel.fontSize, flags)
    box:SetJustifyH("RIGHT")
    box:SetTextInsets(2, 2, 0, 0)
    local background = box:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(box)
    background:SetColorTexture(0, 0, 0, 0.85)
    box:SetScript("OnEnterPressed", function(self)
      -- Rows are recycled: key by the pick the row shows now.
      local pick = row.pick
      local value = ns.Picks.ClampOverride(self:GetText())
      if pick and value then
        ns.pickEdits.overrides[pick.result.recipe.id] = value
      end
      closeQuantityBox(row)
      Panel.Reselect()
    end)
    box:SetScript("OnEscapePressed", function() closeQuantityBox(row) end)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    row.QuantityBox = box
  end
  box:SetText(row.pick.quantity and tostring(row.pick.quantity) or "")
  box:Show()
  box:SetFocus()
  box:HighlightText()
end

internal.closeQuantityBox = closeQuantityBox
internal.openQuantityBox = openQuantityBox
