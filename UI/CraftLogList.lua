local _, ns = ...

-- The craft log's list: this character's crafts from the last 7 days, with
-- break-even at craft time beside today's listing. The hub's History page
-- and the craft log window each show one.
local CraftLogList = {}
ns.CraftLogList = CraftLogList

local Style = ns.Style
local COLORS = Style.COLORS

local BASE_ROW_HEIGHT = 22
local BASE_AGO_WIDTH = 60
local BASE_MONEY_WIDTH = 80
local BASE_CLEAR_WIDTH = 50
local GAP = 4
-- Room for the scroll bar.
local BAR_WIDTH = 18
local EMPTY_TEXT = "No crafts in the last 7 days."
local DEPOSITS_NOTE = "Relisting deposits aren't included."
local COST_NOTE = "Cost is reagent prices when you crafted, not what you paid."

local lists = {}
local fontSize

-- "5 Min", "2 Hr 10 Min", or whole minutes when the client lacks
-- SecondsToTime.
local function ago(at)
  local seconds = math.max(0, time() - at)
  if SecondsToTime then
    local ok, text = pcall(SecondsToTime, seconds, true)
    if ok and type(text) == "string" and text ~= "" then
      return text
    end
  end
  return math.floor(seconds / 60) .. "m"
end

local function showTooltip(row)
  local entry = row.entry
  if not entry then
    return
  end
  local data = row.data
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(entry.name or "?", COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3])
  Style.StatLine("Cost per item", Style.SignedMoney(data.costPerItem))
  Style.StatLine("Break-even per item", Style.SignedMoney(data.breakEven), COLORS.GOLD)
  Style.NoteLine(DEPOSITS_NOTE, COLORS.GREY)
  Style.NoteLine(COST_NOTE, COLORS.GREY)
  GameTooltip:Show()
end

local function buildRow(row)
  local height = Style.Scaled(BASE_ROW_HEIGHT, fontSize)
  Style.StyleRow(row)
  row:SetScript("OnEnter", showTooltip)

  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(height - 4, height - 4)
  row.Icon:SetPoint("LEFT", row, "LEFT", 2, 0)

  row.Now = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Now:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  row.Now:SetPoint("RIGHT", row, "RIGHT", -GAP, 0)

  row.BreakEven = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.BreakEven:SetWidth(Style.Scaled(BASE_MONEY_WIDTH, fontSize))
  row.BreakEven:SetPoint("RIGHT", row.Now, "LEFT", -GAP, 0)

  row.Ago = Style.CreateText(row, "GameFontHighlight", "RIGHT", fontSize)
  row.Ago:SetWidth(Style.Scaled(BASE_AGO_WIDTH, fontSize))
  row.Ago:SetPoint("RIGHT", row.BreakEven, "LEFT", -GAP, 0)
  Style.SetColor(row.Ago, Style.THEME.MUTED_TEXT)

  row.Name = Style.CreateText(row, "GameFontHighlight", "LEFT", fontSize)
  row.Name:SetPoint("LEFT", row.Icon, "RIGHT", GAP, 0)
  row.Name:SetPoint("RIGHT", row.Ago, "LEFT", -GAP, 0)
end

local function initRow(row, entry)
  if not row.Name then
    buildRow(row)
  end
  local sale = ns.Market.Sale(entry.itemID)
  local listed = sale and sale.price
  local data = ns.CraftLog.Row(entry, listed, ns.Prices.AfterCut())
  row.entry = entry
  row.data = data

  row.Icon:SetTexture(entry.icon)
  row.Name:SetText((entry.name or "?") .. " x" .. (entry.count * entry.yield))
  row.Ago:SetText(ago(entry.at))
  row.BreakEven:SetText(Style.ShortMoney(data.breakEven))
  row.Now:SetText(Style.ShortMoney(listed))
  if data.under == true then
    Style.SetColor(row.Now, COLORS.BAD)
  elseif data.under == false then
    Style.SetColor(row.Now, COLORS.GOOD)
  else
    Style.SetColor(row.Now, COLORS.WHITE)
  end
end

local function refreshList(list)
  local elements = {}
  for index, entry in ipairs(ns.GetCraftLog()) do
    elements[index] = entry
  end
  list.emptyLabel:SetShown(#elements == 0)
  list.scrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
end

-- Redraws every list on screen. A hidden one catches up when it shows.
function CraftLogList.Refresh()
  for _, list in ipairs(lists) do
    if list.frame:IsVisible() then
      refreshList(list)
    end
  end
end

-- Once, before the first list.
local function init()
  -- Read once. Changing it needs a /reload.
  fontSize = Style.FontSize()

  StaticPopupDialogs["MARGINATOR_CLEAR_CRAFT_LOG"] = {
    text = "Clear the craft log?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.CraftLog.Clear(ns.GetCraftLog())
      CraftLogList.Refresh()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }

  -- Today's listings change after a scan. Auctionator has no unregister, so
  -- this registers once.
  ns.Prices.OnUpdate(CraftLogList.Refresh)
end

local function heading(parent, text)
  local label = Style.CreateText(parent, "GameFontNormal", "RIGHT", fontSize)
  label:SetSize(Style.Scaled(BASE_MONEY_WIDTH, fontSize), fontSize + 10)
  label:SetText(text)
  Style.SetColor(label, Style.THEME.HEADER_TEXT)
  return label
end

-- Returns { frame, scrollBar }. The caller anchors `frame`. Needs saved
-- variables.
function CraftLogList.Create(parent)
  if not fontSize then
    init()
  end
  local list = {}
  local frame = CreateFrame("Frame", nil, parent)
  list.frame = frame

  local now = heading(frame, "Now")
  now:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -BAR_WIDTH - GAP, 0)
  local breakEven = heading(frame, "Break-even")
  breakEven:SetPoint("RIGHT", now, "LEFT", -GAP, 0)

  list.scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
  list.scrollBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(fontSize + 10) - 2)
  list.scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BAR_WIDTH, 0)

  list.scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
  list.scrollBar:SetPoint("TOPLEFT", list.scrollBox, "TOPRIGHT", 6, 0)
  list.scrollBar:SetPoint("BOTTOMLEFT", list.scrollBox, "BOTTOMRIGHT", 6, 0)

  local listView = CreateScrollBoxListLinearView()
  listView:SetElementExtent(Style.Scaled(BASE_ROW_HEIGHT, fontSize))
  listView:SetElementInitializer("Button", initRow)
  ScrollUtil.InitScrollBoxListWithScrollBar(list.scrollBox, list.scrollBar, listView)

  list.emptyLabel = Style.CreateText(frame, "GameFontDisable", "CENTER", fontSize)
  list.emptyLabel:SetPoint("CENTER", list.scrollBox, "CENTER", 0, 0)
  list.emptyLabel:SetText(EMPTY_TEXT)

  -- Also fires when the window around it shows.
  frame:SetScript("OnShow", function() refreshList(list) end)
  lists[#lists + 1] = list
  return list
end

-- Empties the log after asking. The caller anchors it, after Create.
function CraftLogList.ClearButton(parent)
  return Style.FlatButton(parent, "Clear", Style.Scaled(BASE_CLEAR_WIDTH, fontSize), fontSize + 8, fontSize, function()
    StaticPopup_Show("MARGINATOR_CLEAR_CRAFT_LOG")
  end)
end
