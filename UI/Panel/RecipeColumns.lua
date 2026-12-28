local _, ns = ...

-- "All recipes" tab: its columns, and fitting them to the view's width.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Numeric columns, left to right. `needsSaleRate` columns only show with TSM.
-- Widths are at a 10px font. Columns.Fit drops the highest `priority` first
-- and never drops 0.
local ALL_COLUMNS = {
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
    key = "saleRate", label = "Sells", minWidth = 40, maxWidth = 60, priority = 4, needsSaleRate = true,
    tip = "TSM's region sale rate: the share of posted auctions that actually sell.",
    format = function(result)
      if result.saleRate == nil then
        return "?"
      end
      return Style.Percent(result.saleRate)
    end,
  },
}

-- Book page only: which profession makes the recipe.
local PROFESSION_COLUMN = {
  key = "profession", label = "Profession", minWidth = 90, maxWidth = 120, priority = 1, justify = "LEFT",
  tip = "The profession that makes it. Open that profession to craft it.",
  format = function(result) return result.recipe.professionName or "?" end,
}

-- The recipe name, left of the columns. It never drops.
local NAME_COLUMN = { minWidth = 120, maxWidth = 260 }

local NAME_INSET = 2

-- Places one header or row from a fit = { visible, nameWidth }. `cells` are
-- its regions in column order, packed against the right edge. Dropped ones hide.
local function applyFit(parent, cells, name, fit)
  local widths = {}
  for _, entry in ipairs(fit.visible) do
    widths[entry.index] = entry.width
  end
  local offset = 0
  for index = #cells, 1, -1 do
    local cell, width = cells[index], widths[index]
    cell:SetShown(width ~= nil)
    if width then
      cell:ClearAllPoints()
      cell:SetPoint("RIGHT", parent, "RIGHT", -offset, 0)
      cell:SetWidth(width)
      offset = offset + width
    end
  end
  -- A width of 0 would size the text to its content instead.
  name:SetWidth(math.max(fit.nameWidth - NAME_INSET, 1))
end

-- Adds view:Layout(width) and keeps the header and every row in view.rows on
-- the current fit. Needs view.columns, view.headerCells and view.nameButton.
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
    local visible, nameWidth = ns.Columns.Fit(self.columns, width, nameColumn)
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
internal.ALL_COLUMNS = ALL_COLUMNS
internal.PROFESSION_COLUMN = PROFESSION_COLUMN
