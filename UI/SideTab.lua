local _, ns = ...

-- Our tab on the strip beside the profession window. The strip is the global
-- ProfessionsFrameTabSideBar, shared with ForeverLedger, All the Things and
-- Profession Shopping List: `Tabs` by slot, `selTab` the open one's slot or
-- 0. Opening one panel closes the open one by calling its tab's OnMouseUp
-- with no mouse button, so one addon panel shows at a time.
-- Every touch of another addon's tab, or of the strip's position, runs in
-- pcall. Forever's own profession tabs are never moved.
local SideTab = {}
ns.SideTab = SideTab

local TAB_SIZE = 36
SideTab.TAB_SIZE = TAB_SIZE
local DEFAULT_STEP = 48
local FIRST_SLOT = 3
local POLL_SECONDS = 0.25
local PLACE_DELAYS = { 0.5, 2 }
local ICON = "Interface\\Icons\\INV_Misc_Coin_01"
local GAME_TAB_KEYS = { "Overview", 1, 2, 3, 4, 5, 6, 7 }

local tab
local slot
local regenFrame
local pendingOther

local blizzard = ns.Integrations.Blizzard

local function inCombat()
  return InCombatLockdown and InCombatLockdown()
end

-- The shared strip, created the way ForeverLedger does when no addon has
-- made it yet, with our tab in its slot.
local function strip()
  local bar = _G.ProfessionsFrameTabSideBar
  if not bar then
    bar = CreateFrame("Frame", nil, blizzard.Frame())
    bar:SetWidth(1)
    bar:SetPoint("TOPLEFT", blizzard.Frame(), "TOPRIGHT")
    bar:SetPoint("BOTTOMLEFT", blizzard.Frame(), "BOTTOMRIGHT")
    _G.ProfessionsFrameTabSideBar = bar
  end
  bar.Tabs = bar.Tabs or {}
  bar.selTab = bar.selTab or 0
  if tab and not (slot and bar.Tabs[slot] == tab) then
    local index = FIRST_SLOT
    while bar.Tabs[index] and bar.Tabs[index] ~= tab do
      index = index + 1
    end
    slot = index
    bar.Tabs[index] = tab
  end
  return bar
end

local function setChecked(checked)
  if tab then
    tab.glow:SetShown(checked)
  end
end

-- Moves the strip back beside the profession window. Another addon may have
-- docked it to its own panel.
local function dockStrip(bar)
  if inCombat() then
    return
  end
  pcall(function()
    local _, relative = bar:GetPoint(1)
    if relative == blizzard.Frame() then
      return
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", blizzard.Frame(), "TOPRIGHT")
    bar:SetPoint("BOTTOMLEFT", blizzard.Frame(), "BOTTOMRIGHT")
  end)
end

-- Closes another addon's open panel by calling its tab with no mouse button.
local function closeOther(bar, otherSlot)
  local other = bar.Tabs[otherSlot]
  if type(other) ~= "table" or other == tab or not other.GetScript then
    return
  end
  pcall(function()
    local onMouseUp = other:GetScript("OnMouseUp")
    if onMouseUp then
      onMouseUp(other)
    end
  end)
end

-- How far the strip's tabs reach past the profession window's right edge:
-- Forever's own tabs, ours and other addons'. Falls back to TAB_SIZE before
-- the tabs are laid out.
function SideTab.StripWidth()
  local width = TAB_SIZE
  pcall(function()
    local frameRight = blizzard.Frame():GetRight()
    if not frameRight then
      return
    end
    local function consider(candidate)
      if type(candidate) ~= "table" or not candidate.IsShown or not candidate:IsShown() then
        return
      end
      local right = candidate:GetRight()
      if right and right - frameRight > width then
        width = right - frameRight
      end
    end
    for _, key in ipairs(GAME_TAB_KEYS) do
      consider(blizzard.Frame()["Professions" .. key .. "Tab"])
    end
    local bar = _G.ProfessionsFrameTabSideBar
    for _, other in pairs(bar and bar.Tabs or {}) do
      consider(other)
    end
  end)
  return width
end

-- Under the lowest of Forever's profession tabs, one step down. Other
-- addons' tabs are ignored, so they place themselves around ours.
local function place()
  if not tab or inCombat() or not blizzard.IsShown() then
    return
  end
  local bar = strip()
  pcall(function()
    local barLeft, barTop = bar:GetLeft(), bar:GetTop()
    if not barLeft or not barTop then
      return
    end
    local tops = {}
    local x, lowest
    for _, key in ipairs(GAME_TAB_KEYS) do
      local gameTab = blizzard.Frame()["Professions" .. key .. "Tab"]
      if gameTab and gameTab:IsShown() and gameTab:GetTop() and gameTab:GetLeft() then
        local top = gameTab:GetTop() - barTop
        tops[#tops + 1] = top
        if not lowest or top < lowest then
          lowest = top
          x = gameTab:GetLeft() - barLeft
        end
      end
    end
    if not lowest then
      -- The game hides its tabs for a moment while it switches professions.
      return
    end
    table.sort(tops, function(a, b) return a > b end)
    local step = DEFAULT_STEP
    if #tops >= 2 then
      step = tops[1] - tops[2]
    end
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", bar, "TOPLEFT", x, lowest - step)
  end)
end

local function placeSoon()
  place()
  for _, delay in ipairs(PLACE_DELAYS) do
    C_Timer.After(delay, place)
  end
end

local function onRegenEnabled()
  regenFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
  local bar = _G.ProfessionsFrameTabSideBar
  local panelFrame = ns.Panel.frame
  if not bar or not panelFrame or not panelFrame:IsVisible() or bar.selTab ~= slot then
    pendingOther = nil
    return
  end
  if pendingOther then
    closeOther(bar, pendingOther)
    pendingOther = nil
  end
  dockStrip(bar)
end

-- The overlay is opening: our slot becomes the strip's open one.
function SideTab.Claim()
  if not tab then
    SideTab.Init()
  end
  if not tab then
    return
  end
  local bar = strip()
  local current = bar.selTab
  if inCombat() then
    if current ~= 0 and current ~= slot then
      pendingOther = current
    end
    regenFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  elseif current ~= 0 and current ~= slot then
    closeOther(bar, current)
  end
  ns.Debug.Log("claim: selTab", current, "->", slot)
  bar.selTab = slot
  setChecked(true)
  dockStrip(bar)
end

-- The overlay closed or the page hid: the strip has no open panel from us.
function SideTab.Release()
  local bar = _G.ProfessionsFrameTabSideBar
  ns.Debug.Log("release: selTab", bar and bar.selTab, "our slot", slot)
  if bar and slot and bar.selTab == slot then
    bar.selTab = 0
  end
  setChecked(false)
end

-- Our slot on the strip, or nil before the tab exists. For diagnostics.
function SideTab.Slot()
  return slot
end

local function showTooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText("Marginator")
  GameTooltip:AddLine("What to craft today, every recipe's profit, and the build queue. Click to show or hide.",
    1, 1, 1, true)
  GameTooltip:Show()
end

local function buildTab(bar)
  -- A plain frame with OnMouseUp only: other addons close the open panel by
  -- calling its tab's OnMouseUp with no mouse button; a real click passes one.
  tab = CreateFrame("Frame", "MarginatorSideTab", bar)
  tab:EnableMouse(true)
  tab:SetSize(TAB_SIZE, TAB_SIZE)
  tab:SetFrameLevel(blizzard.Frame():GetFrameLevel() + 10)

  local background = tab:CreateTexture(nil, "BACKGROUND")
  background:SetAllPoints(tab)
  background:SetColorTexture(0, 0, 0, 0.85)

  tab.icon = tab:CreateTexture(nil, "ARTWORK")
  tab.icon:SetTexture(ICON)
  tab.icon:SetPoint("TOPLEFT", 3, -3)
  tab.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  tab.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  tab.glow = tab:CreateTexture(nil, "OVERLAY")
  tab.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
  tab.glow:SetBlendMode("ADD")
  tab.glow:SetAllPoints(tab.icon)
  tab.glow:Hide()

  local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
  highlight:SetBlendMode("ADD")
  highlight:SetAllPoints(tab.icon)

  tab:SetScript("OnMouseUp", function(self, mouse)
    if mouse and not self:IsMouseOver() then
      -- Pressed here, let go elsewhere.
      return
    end
    ns.Debug.Log("coin OnMouseUp", mouse)
    if mouse == nil then
      -- Another addon is opening its panel.
      ns.Panel.Close(true)
      return
    end
    -- The overlay covers the crafting page or the book page. Neither
    -- showing is the only way this fails.
    if not ns.Panel.Toggle(true) then
      ns.Style.Chat("open a profession's recipes first.")
    end
  end)
  tab:SetScript("OnEnter", showTooltip)
  tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function SideTab.Init()
  if tab or not blizzard.Frame() or not ns.Panel.frame then
    return
  end
  local bar = strip()
  buildTab(bar)
  -- Takes our slot now that the tab exists.
  strip()
  -- A starting spot until the game's tabs can be measured.
  tab:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -DEFAULT_STEP)
  placeSoon()

  regenFrame = CreateFrame("Frame")
  regenFrame:SetScript("OnEvent", onRegenEnabled)

  blizzard.Frame():HookScript("OnShow", placeSoon)

  -- Some addons open their panel without calling our tab. Our own frame, so
  -- SetScript is safe.
  local wait = 0
  ns.Panel.frame:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then
      return
    end
    wait = POLL_SECONDS
    local current = _G.ProfessionsFrameTabSideBar
    if current and current.selTab ~= slot then
      ns.Debug.Log("poll: selTab", current.selTab, "is not our slot", slot, "so closing")
      ns.Panel.Close(true)
    end
  end)
end
