local _, ns = ...

-- The hub's search: a box and a "Can make now" toggle in the title bar.
-- Using either swaps the tab for a result list, which UI/Panel/Render.lua
-- draws. Core/Search.lua holds the rules.
local Hub = ns.Hub
local internal = Hub.internal
local state = Hub.state
local Search = ns.Search
local Style = ns.Style
local THEME = Style.THEME
local blizzard = ns.Integrations.Blizzard

-- Tuned for a 10px font and scaled with the font size.
local BASE_BOX_WIDTH = 140
local BASE_TOGGLE_WIDTH = 90
local GAP = 6
-- Between the title and the box.
local TITLE_GAP = 14
local INSET = 5
-- The one BetterBlizzFrames uses on Forever.
local SEARCH_ATLAS = "communities-icon-searchmagnifyingglass"
local MAX_LETTERS = 40
-- Item names arrive in bursts. One redraw covers a burst.
local NAMES_DELAY = 0.2

local HUB_NAME = "MarginatorHub"
local ESCAPE_NAME = "MarginatorSearchEscape"

local box, placeholder, clear, toggle
local escape
-- What the hub was last drawn for.
local wasSearching = false
-- Items whose name was asked for this session.
local requested = {}
local namesPending = false

function Hub.Searching()
  return Search.IsActive(state.search.text, state.search.canMakeOnly)
end

local function refreshControls()
  local hasText = state.search.text ~= ""
  placeholder:SetShown(not hasText and not box:HasFocus())
  clear:SetShown(hasText)
  internal.paintButton(toggle, state.search.canMakeOnly)
end

-- Adds or removes a frame name in the list ESC closes.
local function setClosedByEscape(name, wanted)
  if type(UISpecialFrames) ~= "table" then
    return
  end
  for index = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[index] == name then
      if wanted then
        return
      end
      table.remove(UISpecialFrames, index)
    end
  end
  if wanted then
    table.insert(UISpecialFrames, name)
  end
end

-- ESC ends the search first, and closes the hub only after that. Out of
-- combat `escape` takes the key itself, so the client never gets to close
-- Blizzard's parked window, and the hub with it. Combat bars addons from
-- blocking a key, so there the client closes `escape` by name instead.
local function startEscape()
  setClosedByEscape(HUB_NAME, false)
  local locked = internal.locked()
  if not locked then
    -- The ESC that ended the last search left every key blocked.
    escape:SetPropagateKeyboardInput(true)
  end
  escape:EnableKeyboard(not locked)
  escape:Show()
end

local function stopEscape()
  escape:Hide()
  -- One frame later, or the same ESC could go on to close the hub.
  C_Timer.After(0, function()
    if not Hub.Searching() then
      setClosedByEscape(HUB_NAME, true)
    end
  end)
end

-- Redraws after the text or the toggle changed.
local function changed()
  refreshControls()
  local searching = Hub.Searching()
  if searching ~= wasSearching then
    wasSearching = searching
    if searching then
      startEscape()
    else
      stopEscape()
    end
    ns.Panel.Render()
    -- A new search starts at the top, not where the last one was left.
    ns.Panel.RenderSearch(true)
    ns.Tracker.Refresh()
  elseif searching then
    ns.Panel.RenderSearch(true)
  end
end

-- Empties the box and the toggle, and gives the keyboard back.
function Hub.ClearSearch()
  if not box then
    return
  end
  box:ClearFocus()
  local search = state.search
  if search.text == "" and not search.canMakeOnly then
    return
  end
  search.text = ""
  search.canMakeOnly = false
  box:SetText("")
  changed()
end

-- For a move between rail entries, before state.entry and the pane change.
function internal.keepSearchOnMove(from, to, clicked)
  local recipeProfessionID = state.pane and state.pane.professionID
  if not Search.KeepOnMove(from, to, recipeProfessionID, clicked) then
    Hub.ClearSearch()
  end
end

local function onNameLoaded()
  if namesPending then
    return
  end
  namesPending = true
  C_Timer.After(NAMES_DELAY, function()
    namesPending = false
    ns.Panel.RenderSearch()
  end)
end

-- Asks once for each reagent name the client does not have yet. An
-- ingredient cannot match before its name is in.
function Hub.LoadItemNames()
  for _, itemID in ipairs(Search.MissingNames(ns.Panel.results or {}, blizzard.ItemName)) do
    if not requested[itemID] then
      requested[itemID] = true
      blizzard.LoadItem(itemID, onNameLoaded)
    end
  end
end

local function buildToggle(bar, height)
  toggle = CreateFrame("Button", nil, bar)
  toggle:SetSize(Style.Scaled(BASE_TOGGLE_WIDTH, internal.fontSize), height)
  toggle:SetPoint("LEFT", box, "RIGHT", GAP, 0)
  toggle.fill = Style.Fill(toggle, THEME.TAB)
  toggle.edges = Style.Outline(toggle, THEME.TAB_EDGE)
  toggle.Text = Style.CreateText(toggle, "GameFontNormal", "CENTER", internal.fontSize)
  toggle.Text:SetAllPoints(toggle)
  toggle.Text:SetText("Can make now")
  toggle:SetScript("OnClick", function()
    state.search.canMakeOnly = not state.search.canMakeOnly
    changed()
  end)
  toggle:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Can make now")
    GameTooltip:AddLine("Only recipes your bags cover right now. The bank does not count.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function buildBox(bar, height)
  local fontSize = internal.fontSize
  box = CreateFrame("EditBox", nil, bar)
  box:SetSize(Style.Scaled(BASE_BOX_WIDTH, fontSize), height)
  box:SetPoint("LEFT", internal.titleText, "RIGHT", TITLE_GAP, 0)
  box:SetAutoFocus(false)
  box:SetMaxLetters(MAX_LETTERS)
  box:SetFontObject("GameFontHighlight")
  local path, _, flags = box:GetFont()
  box:SetFont(path, fontSize, flags)
  box:SetJustifyH("LEFT")
  local textLeft = INSET + fontSize + INSET
  box:SetTextInsets(textLeft, height, 0, 0)
  Style.Fill(box, THEME.WINDOW)
  Style.Outline(box, THEME.TAB_EDGE)

  local icon = box:CreateTexture(nil, "ARTWORK")
  icon:SetAtlas(SEARCH_ATLAS)
  icon:SetSize(fontSize, fontSize)
  icon:SetPoint("LEFT", box, "LEFT", INSET, 0)

  placeholder = Style.CreateText(box, "GameFontHighlight", "LEFT", fontSize)
  placeholder:SetPoint("LEFT", box, "LEFT", textLeft, 0)
  placeholder:SetText("Search recipes")
  Style.SetColor(placeholder, THEME.MUTED_TEXT)

  -- Clears the text only.
  clear = Style.TextButton(box, "x", height, fontSize, function()
    state.search.text = ""
    box:SetText("")
    changed()
  end)
  clear:SetPoint("RIGHT", box, "RIGHT", 0, 0)

  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput then
      state.search.text = self:GetText()
      changed()
    end
  end)
  box:SetScript("OnEditFocusGained", function()
    refreshControls()
    Hub.LoadItemNames()
  end)
  box:SetScript("OnEditFocusLost", refreshControls)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEscapePressed", function() Hub.ClearSearch() end)
end

-- Shown only while searching.
local function buildEscape()
  escape = CreateFrame("Frame", ESCAPE_NAME, internal.frame)
  escape:Hide()
  escape:SetScript("OnKeyDown", function(self, key)
    -- Combat started mid-search. Keys pass through, as last set.
    if internal.locked() then
      return
    end
    self:SetPropagateKeyboardInput(key ~= "ESCAPE")
    if key == "ESCAPE" then
      Hub.ClearSearch()
    end
  end)
  escape:SetScript("OnHide", function(self)
    -- Still shown means only the hub around it was hidden.
    if not self:IsShown() then
      Hub.ClearSearch()
    end
  end)
  setClosedByEscape(ESCAPE_NAME, true)
end

-- Fills the title bar, once. Needs the frame and the tabs.
function internal.buildSearch()
  local height = internal.fontSize + 8
  buildBox(internal.titleBar, height)
  buildToggle(internal.titleBar, height)
  buildEscape()
  refreshControls()
end
