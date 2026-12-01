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

Style.DONE_ICON = "Interface\\RaidFrame\\ReadyCheck-Ready"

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

function Style.ItemName(itemID)
  return C_Item.GetItemNameByID(itemID) or ("item:" .. itemID)
end

function Style.Chat(message)
  print("|cffffd100Marginator:|r " .. message)
end

function Style.ApplyBackdrop(frame)
  frame:SetBackdrop(BACKDROP)
  frame:SetBackdropColor(0, 0, 0, 0.85)
end

function Style.StyleRow(row)
  -- A faint white wash. The stock gold highlight tints the coin icons.
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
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
