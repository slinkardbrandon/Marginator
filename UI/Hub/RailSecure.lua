local _, ns = ...

-- Secure buttons that cast a profession's spell, one over each rail entry
-- that needs it and over the recipe pane's open button. Only a secure button
-- may cast. Forever refuses to anchor one to an ordinary frame, and a secure
-- child would make the hub itself impossible to close in combat. So they are
-- children of UIParent, placed by screen position, and never touched in
-- combat.
local Hub = ns.Hub
local internal = Hub.internal

-- One strata above the hub.
local STRATA = "HIGH"

local buttons = {}

-- True in combat, from just before the lockdown starts.
local function locked()
  return internal.inCombat or (InCombatLockdown and InCombatLockdown()) or false
end
internal.locked = locked

-- Passes the mouse on to the entry underneath, which draws the hover.
local function forward(script)
  return function(self)
    local handler = self.entry and self.entry:GetScript(script)
    if handler then
      handler(self.entry)
    end
  end
end

local function createButton()
  local button = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  button:SetFrameStrata(STRATA)
  button:RegisterForClicks(ns.Integrations.Blizzard.UsesKeyDown() and "LeftButtonDown" or "LeftButtonUp")
  button:SetAttribute("type", "spell")
  button:SetScript("OnEnter", forward("OnEnter"))
  button:SetScript("OnLeave", forward("OnLeave"))
  button:Hide()
  return button
end

function internal.hideSecure()
  if locked() then
    return
  end
  for _, button in ipairs(buttons) do
    button:Hide()
  end
end

-- Lays a button over each entry that casts, and hides the rest. In combat it
-- waits: Hub.CombatEnded calls it again.
function internal.placeSecure()
  if locked() then
    return
  end
  internal.hideSecure()
  local frame = internal.frame
  if not frame or not frame:IsVisible() then
    return
  end
  for index, entry in ipairs(internal.castingEntries()) do
    local left, bottom = entry:GetLeft(), entry:GetBottom()
    if left and bottom then
      local button = buttons[index]
      if not button then
        button = createButton()
        buttons[index] = button
      end
      local scale = entry:GetEffectiveScale() / UIParent:GetEffectiveScale()
      button.entry = entry
      button:SetAttribute("spell", entry.data.spell)
      button:ClearAllPoints()
      button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
      button:SetSize(entry:GetWidth() * scale, entry:GetHeight() * scale)
      button:Show()
    end
  end
end
