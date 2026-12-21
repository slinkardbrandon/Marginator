local _, ns = ...

-- "Learn" tab: the trend bars and their tooltip.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local TREND_BAR_WIDTH = 3
local TREND_GAP = 1

local function money(value)
  if value == nil then
    return "?"
  end
  return GetMoneyString(value)
end

-- Bars per crafted item, read once per SetLearn.
internal.trendCache = {}

local function trendBars(itemID)
  local cached = internal.trendCache[itemID]
  if cached == nil then
    cached = ns.Trend.Bars(ns.Market.History(itemID), ns.Trend.DAYS) or false
    internal.trendCache[itemID] = cached
  end
  return cached or nil
end

local function showTrendTooltip(cell)
  local itemID = cell.itemID
  if not itemID then
    return
  end
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:SetText(Style.ItemName(itemID))
  local history = ns.Market.History(itemID)
  local newest = history[1] and history[1].rawDay
  if not newest then
    Style.NoteLine("No Auctionator scans of it yet.", COLORS.GREY)
  end
  for _, entry in ipairs(history) do
    if entry.rawDay and entry.rawDay > newest - ns.Trend.DAYS then
      Style.StatLine(entry.date or "?", money(entry.minSeen))
    end
  end
  local market = ns.Market.Get(itemID)
  if market.marketValue or market.historical then
    GameTooltip:AddLine(" ")
    if market.marketValue then
      Style.StatLine("TSM market value", GetMoneyString(market.marketValue))
    end
    if market.historical then
      Style.StatLine("TSM historical price", GetMoneyString(market.historical))
    end
  end
  GameTooltip:Show()
end

local function buildTrendCell(row, width)
  local cell = CreateFrame("Frame", nil, row)
  cell:SetSize(width, Panel.rowHeight)
  cell.bars = {}
  for index = 1, ns.Trend.DAYS do
    local bar = cell:CreateTexture(nil, "ARTWORK")
    bar:SetColorTexture(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 0.8)
    bar:SetWidth(TREND_BAR_WIDTH)
    bar:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 4 + (index - 1) * (TREND_BAR_WIDTH + TREND_GAP), 3)
    cell.bars[index] = bar
  end
  cell:SetScript("OnEnter", function(self)
    row:LockHighlight()
    showTrendTooltip(self)
  end)
  cell:SetScript("OnLeave", function()
    row:UnlockHighlight()
    GameTooltip:Hide()
  end)
  return cell
end

local function setTrend(cell, itemID)
  cell.itemID = itemID
  local bars = itemID and trendBars(itemID)
  local height = Panel.rowHeight - 6
  for index, bar in ipairs(cell.bars) do
    local value = bars and bars[index]
    if value then
      bar:SetHeight(math.max(1, value * height))
      bar:Show()
    else
      bar:Hide()
    end
  end
end

internal.TREND_BAR_WIDTH = TREND_BAR_WIDTH
internal.TREND_GAP = TREND_GAP
internal.buildTrendCell = buildTrendCell
internal.setTrend = setTrend
