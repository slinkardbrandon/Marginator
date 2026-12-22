local _, ns = ...

-- Which page the overlay covers, and placing and raising it there.
local Panel = ns.Panel
local internal = Panel.internal

-- The page reaches up under the window's title and portrait, and the rank
-- bar draws on top of anything there. The overlay starts below the rank bar,
-- or this far down when there is none.
local RANK_BAR_GAP = 12
local FALLBACK_TOP_INSET = 100
local MAX_TOP_INSET = 200

local function craftingPage()
  return ns.Integrations.Blizzard.CraftingPage()
end

-- Forever's profession overview. TSM reads it unguarded; guarded anyway.
local function bookPage()
  return ns.Integrations.Blizzard.BookPage()
end

local function visible(page)
  return page ~= nil and page:IsVisible()
end

-- What the overlay would rank right now: Overlay.Scope of the live pages.
function Panel.Scope()
  return ns.Overlay.Scope(visible(craftingPage()), visible(bookPage()))
end

-- The page the overlay covers, and its scope, or nil with neither shown.
local function visiblePage()
  local scope = Panel.Scope()
  if scope == "profession" then
    return craftingPage(), scope
  elseif scope == "all" then
    return bookPage(), scope
  end
  return nil
end

-- Covers the page from just below its rank bar down. Measured on open,
-- when the page has a layout.
local function placeOverlay(panel, page)
  local inset = FALLBACK_TOP_INSET
  local rankBar = page.RankBar
  local pageTop = page:GetTop()
  local barBottom = rankBar and rankBar.GetBottom and rankBar:GetBottom()
  if pageTop and barBottom then
    local measured = pageTop - barBottom + RANK_BAR_GAP
    if measured > 0 and measured < MAX_TOP_INSET then
      inset = measured
    end
  end
  ns.Debug.Log("overlay top inset", inset, "rank bar", rankBar ~= nil)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -inset)
  panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
end

-- Strata from lowest to highest. A frame in a higher strata draws above any
-- frame level in a lower one.
local STRATA_RANK = {
  BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

local function higherStrata(a, b)
  return (STRATA_RANK[b] or 0) > (STRATA_RANK[a] or 0) and b or a
end

-- Highest frame level and strata among a frame's descendants, read in
-- pcall: a Blizzard frame is only ever read.
local MAX_SCAN_DEPTH = 6
local function highestLevel(frame, depth)
  local highest, strata = frame:GetFrameLevel(), frame:GetFrameStrata()
  if depth >= MAX_SCAN_DEPTH then
    return highest, strata
  end
  local ok, children = pcall(function() return { frame:GetChildren() } end)
  for _, child in ipairs(ok and children or {}) do
    if child.GetFrameLevel and child.IsShown and child:IsShown() then
      local level, childStrata = highestLevel(child, depth + 1)
      highest = math.max(highest, level)
      strata = higherStrata(strata, childStrata)
    end
  end
  return highest, strata
end

-- Moves our own frame and everything in it up by `delta` levels.
local function raiseTree(frame, delta)
  frame:SetFrameLevel(frame:GetFrameLevel() + delta)
  for _, child in ipairs({ frame:GetChildren() }) do
    raiseTree(child, delta)
  end
end

-- Some of a page's children, such as the book page's skill bars, sit far
-- above the page itself, some in a higher strata (HIGH for the book page's
-- bars). The overlay goes into the highest strata found, never below the
-- window's own, and above the highest level.
local function raiseAbove(panel, page)
  local ok, highest, strata = pcall(highestLevel, page, 0)
  if not ok then
    return
  end
  strata = higherStrata(ns.Integrations.Blizzard.Frame():GetFrameStrata(), strata)
  if panel:GetFrameStrata() ~= strata then
    ns.Debug.Log("overlay strata", panel:GetFrameStrata(), "to", strata)
    panel:SetFrameStrata(strata)
  end
  local needed = highest + internal.FRAME_LEVEL_ABOVE_PAGE
  local current = panel:GetFrameLevel()
  ns.Debug.Log("overlay level", current, "page highest", highest)
  if needed > current then
    raiseTree(panel, needed - current)
  end
end

internal.craftingPage = craftingPage
internal.bookPage = bookPage
internal.visiblePage = visiblePage
internal.placeOverlay = placeOverlay
internal.raiseAbove = raiseAbove
