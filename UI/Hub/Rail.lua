local _, ns = ...

-- The rail: All professions, each profession, Queue, History, Settings, and
-- the arrow that shows names. A profession that is not open needs a secure
-- button to cast its spell; RailSecure.lua lays one over the entry.
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local Style = ns.Style
local THEME = Style.THEME
local blizzard = ns.Integrations.Blizzard

local ICONS = "Interface\\Icons\\"
local ALL_ICON = ICONS .. "Trade_Engineering"
local QUEUE_ICON = ICONS .. "INV_Scroll_03"
local HISTORY_ICON = ICONS .. "INV_Misc_PocketWatch_01"
local SETTINGS_ICON = ICONS .. "INV_Misc_Gear_01"
local UNKNOWN_ICON = ICONS .. "INV_Misc_QuestionMark"

-- Mining's recipes open with Smelting, which TSM casts on Forever too
-- (LibTSMWoW/Source/API/TradeSkill.lua).
local MINING = 186
local SMELTING_SPELL = 2656

-- Tuned for a 10px font. Ten entries fit at the hub's minimum height.
local BASE_ENTRY_HEIGHT = 24
local BASE_ICON = 18
local DIVIDER_GAP = 9

-- Reused in order, one frame per entry.
local entries = {}
local divider
local toggle

-- The spell that opens a profession, or nil when the client can't say.
local function openingSpell(professionID, name)
  if professionID == MINING then
    local info = blizzard.SpellInfo(SMELTING_SPELL)
    return type(info) == "table" and info.name or nil
  end
  return name
end
internal.openingSpell = openingSpell

-- For a click the secure button should have taken.
function internal.couldNotOpen(name)
  Style.Chat("could not open " .. name .. " from here. Open it the usual way.")
end

-- Shows an entry without opening or closing any profession.
local function select(entry)
  internal.keepSearchOnMove(state.entry, entry, true)
  state.entry = entry
  internal.keepRecipeOnLand(entry)
  internal.refreshRail()
  ns.Panel.Render()
  ns.Tracker.Refresh()
  ns.RequestRefresh()
end

local function isSelected(data)
  return data.kind == state.entry.kind
    and (data.kind ~= "profession" or data.professionID == state.entry.professionID)
end

local function onClick(self)
  local data = self.data
  if data.kind ~= "profession" then
    select({ kind = data.kind })
  elseif data.professionID == Hub.OpenProfession() then
    select({ kind = "profession", professionID = data.professionID })
  else
    -- The secure button normally takes this click.
    internal.couldNotOpen(data.name)
  end
end

local function onEnter(self)
  self.hover:Show()
  if not MarginatorDB.hub.railExpanded then
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.data.name)
    GameTooltip:Show()
  end
end

local function onLeave(self)
  self.hover:Hide()
  GameTooltip:Hide()
end

local function createEntry()
  local fontSize = internal.fontSize
  local height = Style.Scaled(BASE_ENTRY_HEIGHT, fontSize)
  local iconSize = Style.Scaled(BASE_ICON, fontSize)
  local entry = CreateFrame("Button", nil, internal.rail)
  entry:SetHeight(height)
  entry.selected = Style.Fill(entry, THEME.TAB_ACTIVE)
  entry.hover = entry:CreateTexture(nil, "BORDER")
  entry.hover:SetAllPoints(entry)
  -- Stronger than a row's wash, which would not show on an icon.
  entry.hover:SetColorTexture(THEME.HOVER[1], THEME.HOVER[2], THEME.HOVER[3], 0.18)
  entry.hover:Hide()
  entry.icon = entry:CreateTexture(nil, "ARTWORK")
  entry.icon:SetSize(iconSize, iconSize)
  -- Centred in the collapsed rail, and in the same place when it expands.
  entry.icon:SetPoint("LEFT", entry, "LEFT", math.floor((Style.Scaled(40, fontSize) - iconSize) / 2), 0)
  entry.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  entry.label = Style.CreateText(entry, "GameFontHighlight", "LEFT", fontSize)
  entry.label:SetPoint("LEFT", entry.icon, "RIGHT", 6, 0)
  entry.label:SetPoint("RIGHT", entry, "RIGHT", -4, 0)
  entry:SetScript("OnClick", onClick)
  entry:SetScript("OnEnter", onEnter)
  entry:SetScript("OnLeave", onLeave)
  return entry
end

-- What the rail lists, top to bottom.
local function listEntries()
  local list = { { kind = "all", name = "All professions", icon = ALL_ICON } }
  local openID = Hub.OpenProfession()
  local icons = ns.Snapshot.ProfessionIcons()
  local professions = {}
  for professionID, name in pairs(ns.Snapshot.KnownProfessions()) do
    local isOpen = professionID == openID
    local spell = openingSpell(professionID, name)
    -- With no spell to cast, an entry could do nothing until it is open.
    if isOpen or spell then
      professions[#professions + 1] = {
        kind = "profession",
        professionID = professionID,
        name = name,
        icon = icons[professionID] or UNKNOWN_ICON,
        -- Set only when a click has to cast.
        spell = not isOpen and spell or nil,
      }
    end
  end
  table.sort(professions, function(a, b)
    if a.name ~= b.name then
      return a.name < b.name
    end
    return a.professionID < b.professionID
  end)
  for _, profession in ipairs(professions) do
    list[#list + 1] = profession
  end
  list[#list + 1] = { kind = "queue", name = "Queue", icon = QUEUE_ICON, divided = true }
  list[#list + 1] = { kind = "history", name = "History", icon = HISTORY_ICON }
  list[#list + 1] = { kind = "settings", name = "Settings", icon = SETTINGS_ICON }
  return list
end

-- Rebuilds the entries, then the secure buttons over them.
function internal.refreshRail()
  local rail = internal.rail
  if not rail then
    return
  end
  local expanded = MarginatorDB.hub.railExpanded
  local list = listEntries()
  local top = 0
  for index, data in ipairs(list) do
    local entry = entries[index]
    if not entry then
      entry = createEntry()
      entries[index] = entry
    end
    if data.divided then
      divider:ClearAllPoints()
      divider:SetPoint("TOPLEFT", rail, "TOPLEFT", 4, -top - 4)
      divider:SetPoint("TOPRIGHT", rail, "TOPRIGHT", -4, -top - 4)
      top = top + DIVIDER_GAP
    end
    entry.data = data
    entry:ClearAllPoints()
    entry:SetPoint("TOPLEFT", rail, "TOPLEFT", 0, -top)
    entry:SetPoint("TOPRIGHT", rail, "TOPRIGHT", 0, -top)
    entry.icon:SetTexture(data.icon)
    entry.label:SetText(data.name)
    entry.label:SetShown(expanded)
    entry.selected:SetShown(isSelected(data))
    -- Nothing can cast from here in combat, so it does not look clickable.
    entry:SetShown(not (data.spell and internal.inCombat))
    top = top + entry:GetHeight()
  end
  for index = #list + 1, #entries do
    entries[index].data = nil
    entries[index]:Hide()
  end
  toggle.Text:SetText(expanded and "<<" or ">>")
  internal.refreshBlizzardButton()
  internal.placeSecure()
end

-- The buttons whose click has to cast a spell: rail entries, and the recipe
-- pane's while it offers to open a profession.
function internal.castingEntries()
  local list = {}
  for _, entry in ipairs(entries) do
    if entry.data and entry.data.spell then
      list[#list + 1] = entry
    end
  end
  list[#list + 1] = internal.paneCastingEntry()
  return list
end

function internal.buildRail()
  local rail = internal.rail
  local fontSize = internal.fontSize
  divider = rail:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(THEME.OUTLINE[1], THEME.OUTLINE[2], THEME.OUTLINE[3], 0.6)
  divider:SetHeight(1)

  toggle = Style.TextButton(rail, ">>", 1, fontSize, function()
    internal.setRailExpanded(not MarginatorDB.hub.railExpanded)
    internal.refreshRail()
  end)
  toggle:ClearAllPoints()
  toggle:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", 0, 0)
  toggle:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", 0, 0)
end
