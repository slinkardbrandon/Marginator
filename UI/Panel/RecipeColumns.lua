local _, ns = ...

-- The recipe table's columns, and fitting them to its width.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- By SkillUp.Level: the icons Blizzard's own recipe list uses.
local SKILL_ICONS = {
  [3] = "Professions-Icon-Skill-High",
  [2] = "Professions-Icon-Skill-Medium",
  [1] = "Professions-Icon-Skill-Low",
}
-- Their width over their height.
local SKILL_ICON_RATIO = 13 / 15

local function skillIcon(level)
  local atlas = SKILL_ICONS[level]
  return atlas and Style.AtlasIcon(atlas, Panel.fontSize, SKILL_ICON_RATIO) or ""
end

-- Every column, left to right. `shown(facts)` says when one shows, always
-- without it. See Columns.Visible for the facts. A `leading` column
-- sits left of the name; list those first. `header()` is the
-- header's text when it is not the label.
-- Widths are at a 10px font. Columns.Fit drops the highest `priority` first
-- and never drops 0.
local COLUMNS = {
  {
    key = "skillUp", label = "Skill", minWidth = 15, maxWidth = 15, priority = 1, leading = true,
    header = function() return skillIcon(3) end,
    shown = function(facts) return facts.canSkillUp end,
    tip = "An arrow means a craft can raise your skill, in the game's colors: "
      .. "orange always does, yellow often, green rarely.",
    format = function(result) return skillIcon(result.recipe.skillUp) end,
  },
  {
    key = "profession", label = "Profession", minWidth = 90, maxWidth = 120, priority = 1, justify = "LEFT",
    shown = function(facts) return facts.scope == "all" end,
    tip = "The profession that makes it. Open that profession to craft it.",
    format = function(result) return result.recipe.professionName or "?" end,
  },
  {
    key = "canMake", label = "Can make", minWidth = 60, maxWidth = 80, priority = 0,
    shown = function(facts) return facts.searching end,
    tip = "How many crafts your bags cover right now. The bank does not count.",
    format = function(result) return tostring(result.canMake) end,
  },
  {
    key = "cost", label = "Cost", minWidth = 80, maxWidth = 110, priority = 2,
    tip = "What the reagents for one craft cost, each at its cheapest source: vendor, auction or crafting it.",
    format = function(result)
      if result.cost == nil then
        return "?"
      end
      return GetMoneyString(result.cost)
    end,
  },
  {
    key = "profit", label = "Profit", minWidth = 80, maxWidth = 110, priority = 0,
    tip = "Gold made per craft: the sale price after the auction house cut, minus reagent cost. "
      .. "The sale price is the cheapest listing. A listing far above its usual price "
      .. "(over 50% by default, /marginator spike) uses the usual price instead.",
    format = function(result) return Style.SignedMoney(result.profit) end,
  },
  {
    key = "margin", label = "Margin", minWidth = 45, maxWidth = 70, priority = 3,
    tip = "Profit as a percentage of what the reagents cost.",
    format = function(result)
      if result.margin == nil then
        return "?"
      end
      return Style.Percent(result.margin)
    end,
  },
  {
    key = "saleRate", label = "Sells", minWidth = 40, maxWidth = 60, priority = 4,
    shown = function(facts) return facts.hasSaleRate end,
    tip = "TSM's region sale rate: the share of posted auctions that actually sell.",
    format = function(result)
      if result.saleRate == nil then
        return "?"
      end
      return Style.Percent(result.saleRate)
    end,
  },
}

-- The recipe name, left of the columns. It never drops.
local NAME_COLUMN = { minWidth = 120, maxWidth = 260 }

local NAME_INSET = 2
-- Between a leading column and what follows it, taken from its width.
local LEADING_GAP = 5

-- Places one header or row from a fit = { visible, nameWidth }. `cells` are
-- its regions by column key, packed against the right edge, or
-- the left for leading ones. The rest hide.
local function applyFit(parent, cells, name, fit)
  local widths = {}
  for _, entry in ipairs(fit.visible) do
    widths[entry.key] = entry.width
  end
  for key, cell in pairs(cells) do
    cell:SetShown(widths[key] ~= nil)
  end
  local left, right = NAME_INSET, 0
  for _, entry in ipairs(fit.visible) do
    if entry.leading then
      local cell = cells[entry.key]
      cell:ClearAllPoints()
      cell:SetPoint("LEFT", parent, "LEFT", left, 0)
      cell:SetWidth(entry.width - LEADING_GAP)
      left = left + entry.width
    end
  end
  for index = #fit.visible, 1, -1 do
    local entry = fit.visible[index]
    if not entry.leading then
      local cell = cells[entry.key]
      cell:ClearAllPoints()
      cell:SetPoint("RIGHT", parent, "RIGHT", -right, 0)
      cell:SetWidth(entry.width)
      right = right + entry.width
    end
  end
  name:ClearAllPoints()
  name:SetPoint("LEFT", parent, "LEFT", left, 0)
  -- A width of 0 would size the text to its content instead.
  name:SetWidth(math.max(fit.nameWidth - NAME_INSET, 1))
end

-- Adds view:Layout(width) and view:Refit(), and keeps the header and every row
-- in view.rows on the current fit. Needs view.columns, view.headerCells and
-- view.nameButton.
local function addRecipeLayout(view)
  local nameColumn = {
    minWidth = Style.Scaled(NAME_COLUMN.minWidth, Panel.fontSize),
    maxWidth = Style.Scaled(NAME_COLUMN.maxWidth, Panel.fontSize),
  }
  view.rows = {}

  function view:LayoutRow(row)
    if self.fit then
      applyFit(row, row.cells, row.Name, self.fit)
    end
  end

  function view:Layout(width)
    width = math.floor(width)
    -- No width yet: the frame has no layout until it is first shown.
    if width <= 0 or width == self.layoutWidth then
      return
    end
    self.layoutWidth = width
    self:Refit()
  end

  -- Fits view.columns at the current width. Waits for Layout without one.
  function view:Refit()
    if not self.layoutWidth then
      return
    end
    local visible, nameWidth = ns.Columns.Fit(self.columns, self.layoutWidth, nameColumn)
    for _, entry in ipairs(visible) do
      entry.leading = self.columns[entry.index].leading
    end
    self.fit = { visible = visible, nameWidth = nameWidth }
    applyFit(self.header, self.headerCells, self.nameButton, self.fit)
    for _, row in ipairs(self.rows) do
      self:LayoutRow(row)
    end
  end

  -- The header is as wide as the rows.
  view.header:SetScript("OnSizeChanged", function(_, width) view:Layout(width) end)
  view.header:SetScript("OnShow", function(header) view:Layout(header:GetWidth()) end)
end

internal.NAME_INSET = NAME_INSET
internal.addRecipeLayout = addRecipeLayout
internal.COLUMNS = COLUMNS
