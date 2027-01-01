local _, ns = ...

-- The look and the small helpers the panel and the queue window share.
local Style = {}
ns.Style = Style

-- Sizes in the UI files are tuned for a 10px font and scale with the font size.
local BASE_FONT_SIZE = 10
local DEFAULT_FONT_SIZE = 14

Style.COLORS = {
  WHITE = { 1, 1, 1 },
  GOLD = { 1, 0.82, 0 },
  GREY = { 0.6, 0.6, 0.6 },
  GOOD = { 0.4, 1, 0.4 },
  BAD = { 1, 0.25, 0.25 },
  WARNING = { 1, 0.45, 0.2 },
}

-- The hub's look, { r, g, b, a }. New UI code takes every colour from here or
-- from COLORS.
Style.THEME = {
  WINDOW = { 0.065, 0.058, 0.048, 0.97 },
  TITLE_BAR = { 0.055, 0.047, 0.038, 1 },
  PANEL = { 0.045, 0.045, 0.055, 0.96 },
  OUTLINE = { 0.50, 0.38, 0.19, 1 },
  DIVIDER = { 0.40, 0.32, 0.20, 0.35 },
  HOVER = { 0.90, 0.66, 0.22, 0.06 },
  HEADER_TEXT = { 0.90, 0.74, 0.42, 1 },
  MUTED_TEXT = { 0.72, 0.70, 0.66, 1 },
  TAB = { 0.085, 0.078, 0.066, 1 },
  TAB_ACTIVE = { 0.21, 0.15, 0.08, 1 },
  TAB_EDGE = { 0.36, 0.28, 0.16, 1 },
  TAB_EDGE_ACTIVE = { 1, 0.80, 0.40, 1 },
  TAB_TEXT = { 0.84, 0.80, 0.72, 1 },
  TAB_TEXT_ACTIVE = { 1, 0.90, 0.62, 1 },
}

Style.DONE_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- Not yet confirmed on Forever.
Style.WARNING_ICON = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew"

local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 12,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function Style.FontSize()
  return MarginatorDB.fontSize or DEFAULT_FONT_SIZE
end

function Style.Scaled(value, fontSize)
  return math.floor(value * fontSize / BASE_FONT_SIZE + 0.5)
end

function Style.CreateText(parent, template, justify, fontSize)
  local text = parent:CreateFontString(nil, "OVERLAY", template)
  local path, _, flags = text:GetFont()
  text:SetFont(path, fontSize, flags)
  text:SetJustifyH(justify)
  text:SetWordWrap(false)
  return text
end

function Style.SetColor(fontString, color, dim)
  dim = dim or 1
  fontString:SetTextColor(color[1] * dim, color[2] * dim, color[3] * dim)
end

function Style.InlineIcon(texture, size)
  return "|T" .. texture .. ":" .. size .. "|t "
end

-- One of the client's atlas icons, with no space after it.
function Style.AtlasIcon(atlas, height, ratio)
  return string.format("|A:%s:%d:%d|a", atlas, height, math.floor(height * ratio + 0.5))
end

function Style.ItemName(itemID)
  return ns.Integrations.Blizzard.ItemName(itemID) or ("item:" .. itemID)
end

function Style.Chat(message)
  print("|cffffd100Marginator:|r " .. message)
end

-- A small text button inside a row: gold, white under the mouse.
function Style.TextButton(row, label, width, fontSize, onClick)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(width, fontSize + 8)
  button.Text = Style.CreateText(button, "GameFontHighlight", "CENTER", fontSize)
  button.Text:SetAllPoints(button)
  button.Text:SetText(label)
  Style.SetColor(button.Text, Style.COLORS.GOLD)
  button:SetScript("OnEnter", function(self) Style.SetColor(self.Text, Style.COLORS.WHITE) end)
  button:SetScript("OnLeave", function(self) Style.SetColor(self.Text, Style.COLORS.GOLD) end)
  button:SetScript("OnClick", onClick)
  return button
end

local GRIP_SIZE = 16
local GRIP_TEXTURE = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
Style.GRIP_SIZE = GRIP_SIZE

-- Sets a frame's size from a saved { width, height }, or the defaults, kept
-- inside bounds = { minWidth, minHeight, maxWidth, maxHeight }.
function Style.ApplySavedSize(frame, saved, width, height, bounds)
  if type(saved) == "table" and type(saved.width) == "number" and type(saved.height) == "number" then
    width, height = saved.width, saved.height
  end
  width = math.max(bounds.minWidth, math.min(width, bounds.maxWidth))
  height = math.max(bounds.minHeight, math.min(height, bounds.maxHeight))
  frame:SetSize(width, height)
end

-- Makes a frame resizable from a bottom-right grip. `above` is the frame the
-- grip must sit over (a scroll bar). onStop runs once sizing ends; sizing
-- re-anchors the frame, so save both size and position there.
function Style.AddResizeGrip(frame, bounds, above, onStop)
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(bounds.minWidth, bounds.minHeight, bounds.maxWidth, bounds.maxHeight)
  end
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(GRIP_SIZE, GRIP_SIZE)
  grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel((above or frame):GetFrameLevel() + 2)
  grip:SetNormalTexture(GRIP_TEXTURE .. "Up")
  grip:SetHighlightTexture(GRIP_TEXTURE .. "Highlight")
  grip:SetPushedTexture(GRIP_TEXTURE .. "Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then
      frame:StartSizing("BOTTOMRIGHT")
    end
  end)
  grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    onStop()
  end)
  return grip
end

function Style.ApplyBackdrop(frame)
  frame:SetBackdrop(BACKDROP)
  frame:SetBackdropColor(0, 0, 0, 0.85)
end

local function colorTexture(frame, layer, color)
  local texture = frame:CreateTexture(nil, layer)
  texture:SetColorTexture(color[1], color[2], color[3], color[4])
  return texture
end

-- Fills a frame with one colour. Returns the texture.
function Style.Fill(frame, color)
  local fill = colorTexture(frame, "BACKGROUND", color)
  fill:SetAllPoints(frame)
  return fill
end

-- A 1px square outline just inside a frame, without the bottom edge when
-- `openBottom` is set. Returns the edges: top, left, right, then bottom.
function Style.Outline(frame, color, openBottom)
  local top = colorTexture(frame, "BORDER", color)
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  local edges = { top }
  -- The sides stop short of the top and bottom edges, so a see-through
  -- colour is not drawn twice in the corners.
  for _, side in ipairs({ "LEFT", "RIGHT" }) do
    local edge = colorTexture(frame, "BORDER", color)
    edge:SetWidth(1)
    edge:SetPoint("TOP" .. side, frame, "TOP" .. side, 0, -1)
    edge:SetPoint("BOTTOM" .. side, frame, "BOTTOM" .. side, 0, openBottom and 0 or 1)
    edges[#edges + 1] = edge
  end
  if not openBottom then
    local bottom = colorTexture(frame, "BORDER", color)
    bottom:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    edges[#edges + 1] = bottom
  end
  return edges
end

-- The hub's window look: body and outline.
function Style.Window(frame)
  Style.Fill(frame, Style.THEME.WINDOW)
  Style.Outline(frame, Style.THEME.OUTLINE)
end

-- A flat button in the hub's look.
function Style.FlatButton(parent, label, width, height, fontSize, onClick)
  local theme = Style.THEME
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(width, height)
  Style.Fill(button, theme.TAB)
  Style.Outline(button, theme.TAB_EDGE)
  button.Text = Style.CreateText(button, "GameFontHighlight", "CENTER", fontSize)
  button.Text:SetAllPoints(button)
  button.Text:SetText(label)
  Style.SetColor(button.Text, theme.TAB_TEXT)
  button:SetScript("OnEnter", function(self) Style.SetColor(self.Text, theme.TAB_TEXT_ACTIVE) end)
  button:SetScript("OnLeave", function(self) Style.SetColor(self.Text, theme.TAB_TEXT) end)
  button:SetScript("OnClick", onClick)
  return button
end

-- Lights a button or puts it out. It needs the `fill` from Style.Fill and the
-- `edges` from Style.Outline.
function Style.PaintButton(button, active)
  local theme = Style.THEME
  local fill = active and theme.TAB_ACTIVE or theme.TAB
  local edge = active and theme.TAB_EDGE_ACTIVE or theme.TAB_EDGE
  button.fill:SetColorTexture(fill[1], fill[2], fill[3], fill[4])
  for _, texture in ipairs(button.edges) do
    texture:SetColorTexture(edge[1], edge[2], edge[3], edge[4])
  end
  Style.SetColor(button.Text, active and theme.TAB_TEXT_ACTIVE or theme.TAB_TEXT)
end

-- Greys a flat button out while it does nothing.
function Style.SetEnabled(button, enabled)
  button:SetEnabled(enabled)
  button:SetAlpha(enabled and 1 or 0.4)
end

-- A title bar with a close button. Returns `bar, close`. The bar takes
-- drags; the caller sets OnDragStart and OnDragStop on it.
function Style.TitleBar(frame, text, fontSize, onClose)
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetHeight(fontSize + 14)
  bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
  Style.Fill(bar, Style.THEME.TITLE_BAR)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")

  local title = Style.CreateText(bar, "GameFontNormal", "LEFT", fontSize)
  title:SetPoint("LEFT", bar, "LEFT", 8, 0)
  title:SetText(text)
  Style.SetColor(title, Style.THEME.HEADER_TEXT)

  local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
  close:SetSize(fontSize + 12, fontSize + 12)
  close:SetPoint("RIGHT", bar, "RIGHT", -1, 0)
  close:SetScript("OnClick", onClose)
  return bar, close, title
end

function Style.StyleRow(row)
  -- A faint wash. The stock gold highlight tints the coin icons.
  local hover = Style.THEME.HOVER
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  row:GetHighlightTexture():SetVertexColor(hover[1], hover[2], hover[3], hover[4])
  -- Where section rows put their gold divider, which then covers this line.
  local line = colorTexture(row, "BACKGROUND", Style.THEME.DIVIDER)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
  line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 1)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function Style.StatLine(label, value, color)
  color = color or Style.COLORS.WHITE
  GameTooltip:AddDoubleLine(label, value, 0.8, 0.8, 0.8, color[1], color[2], color[3])
end

function Style.NoteLine(text, color)
  GameTooltip:AddLine(text, color[1], color[2], color[3], true)
end

-- The right-hand text for one Shopping.ToBuy entry, such as "8 in bank,
-- buy 3 (vendor)": only the parts that need doing. Returns detail, isSettled;
-- a settled entry is already in the bags.
function Style.EntryDetail(entry)
  local parts = {}
  if entry.fromBank > 0 then
    parts[#parts + 1] = entry.fromBank .. " in bank"
  end
  if entry.toBuy > 0 then
    parts[#parts + 1] = "buy " .. entry.toBuy .. (entry.source == "vendor" and " (vendor)" or "")
  end
  if #parts == 0 then
    return "in bags", true
  end
  return table.concat(parts, ", "), false
end

-- Copper with a minus sign for a loss, or "?" when unknown.
function Style.SignedMoney(value)
  if value == nil then
    return "?"
  end
  if value >= 0 then
    return GetMoneyString(math.floor(value))
  end
  return "-" .. GetMoneyString(math.floor(-value))
end

-- Copper as one short unit, for narrow columns: "1234g", "36.5g", "98s",
-- "45c", a minus sign for a loss, or "?" when unknown.
function Style.ShortMoney(value)
  if value == nil then
    return "?"
  end
  local sign = value < 0 and "-" or ""
  local copper = math.floor(math.abs(value))
  if copper >= 1000000 then
    return sign .. math.floor(copper / 10000) .. "g"
  end
  if copper >= 10000 then
    local text = string.format("%.1f", math.floor(copper / 1000) / 10):gsub("%.0$", "")
    return sign .. text .. "g"
  end
  if copper >= 100 then
    return sign .. math.floor(copper / 100) .. "s"
  end
  return sign .. copper .. "c"
end

function Style.Percent(rate)
  return string.format("%d%%", math.floor(rate * 100 + 0.5))
end

-- "+12%", "-5%" or "0%". Rounds first, so it never shows "+0%" or "-0%".
function Style.SignedPercent(rate)
  local rounded = math.floor(rate * 100 + 0.5)
  if rounded > 0 then
    return "+" .. rounded .. "%"
  elseif rounded < 0 then
    return "-" .. -rounded .. "%"
  end
  return "0%"
end

-- White when unknown, unless the caller has its own colour for that.
function Style.ProfitColor(value, unknown)
  if value == nil then
    return unknown or Style.COLORS.WHITE
  end
  return value >= 0 and Style.COLORS.GOOD or Style.COLORS.BAD
end

-- A costed reagent's price each and where it comes from: "12s vendor".
function Style.ReagentValue(reagent)
  if not reagent.unitCost then
    return "?"
  end
  local text = GetMoneyString(math.ceil(reagent.unitCost))
  if reagent.source then
    text = text .. " " .. reagent.source
  end
  return text
end

-- One line each on why a Price.Sell result is not simply today's listing:
-- a list of { text, color, bait }. Style.SaleNotes is the tooltip's version.
function Style.ShortSaleNotes(sale)
  local notes = {}
  if not sale then
    return notes
  end
  if sale.price ~= sale.listed then
    if sale.capped then
      notes[#notes + 1] = { text = "Spike: priced at the usual price.", color = Style.COLORS.GREY }
    elseif sale.fallback then
      notes[#notes + 1] = {
        text = "No listing: " .. ns.Price.HISTORY_DAYS .. "-day scan median.",
        color = Style.COLORS.GREY,
      }
    end
  end
  if sale.bait then
    notes[#notes + 1] = { text = "Far under usual: may be bait.", color = Style.COLORS.WARNING, bait = true }
  end
  return notes
end

local USUAL_SOURCE_TEXT = {
  market = "Usual price: TSM market value",
  history = "Usual price: recent Auctionator scans",
}

-- Tooltip notes for a Price.Sell result: why the price differs from the
-- cheapest listing, and where the usual price came from.
function Style.SaleNotes(sale)
  if not sale then
    return
  end
  if sale.fallback then
    Style.NoteLine("No listing today: priced at the " .. ns.Price.HISTORY_DAYS .. "-day scan median.",
      Style.COLORS.GREY)
  end
  if sale.bait then
    Style.StatLine("Usual price", GetMoneyString(sale.usual))
    Style.NoteLine("Cheapest listing is far below its usual price. It may be bait; check before matching it.",
      Style.COLORS.WARNING)
  end
  if sale.capped then
    Style.NoteLine("The cheapest listing is more than " .. Style.Percent(sale.spikeLimit or 0)
      .. " above the usual price, so this uses the usual price.", Style.COLORS.GREY)
  end
  if sale.spike then
    Style.NoteLine("Priced at today's listing, " .. Style.Percent(sale.listed / sale.usual - 1)
      .. " above usual (limit " .. Style.Percent(sale.spikeLimit or 0) .. ").", Style.COLORS.GOLD)
  end
  if (sale.bait or sale.capped or sale.spike) and USUAL_SOURCE_TEXT[sale.usualSource] then
    Style.NoteLine(USUAL_SOURCE_TEXT[sale.usualSource], Style.COLORS.GREY)
  end
end
