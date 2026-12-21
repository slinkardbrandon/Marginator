local _, ns = ...

-- "Learn" tab: recipes not yet learned, by crafts to pay off the recipe.
-- Main builds the rows (Core/Learn.lua); this folder only draws them.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Learn columns, left to right. `sortKey` is a Learn.Sort key; columns
-- without one do not sort.
local LEARN_COLUMNS = {
  {
    key = "skill", sortKey = "skill", label = "Skill", width = 30,
    tip = "Skill needed to learn it. Red when above your current skill.",
    format = function(row) return row.skill and tostring(row.skill) or "?" end,
  },
  {
    key = "recipeCost", sortKey = "recipeCost", label = "Recipe", width = 50,
    tip = "What the recipe item itself costs: the cheaper of its lowest auction and its vendor price. "
      .. "Without either, how it is found.",
    format = function(row)
      local cost = row.recipeCost
      if cost.gold then
        return Style.ShortMoney(cost.gold)
      end
      return cost.kind or "?"
    end,
  },
  {
    key = "sale", sortKey = "sale", label = "Sells for", width = 50,
    tip = "What one crafted item sells for, priced like All recipes.",
    format = function(row) return Style.ShortMoney(row.result.sale and row.result.sale.price) end,
  },
  {
    key = "reagentCost", sortKey = "reagentCost", label = "Reagents", width = 50,
    tip = "What the reagents for one craft cost.",
    format = function(row) return Style.ShortMoney(row.result.cost) end,
  },
  {
    key = "profit", sortKey = "profit", label = "Profit", width = 50,
    tip = "Gold made per craft after the auction house cut.",
    format = function(row) return Style.ShortMoney(row.result.profit) end,
  },
  {
    key = "payoff", sortKey = "payoff", label = "Pay off", width = 40,
    tip = "How many crafts it takes for the profit to cover the recipe's gold cost. "
      .. "On a shared cooldown, only the profit over the best recipe you know on it counts.",
    format = function(row) return row.payoff and tostring(row.payoff) or "" end,
  },
  {
    key = "saleRate", sortKey = "saleRate", label = "Sells", width = 38,
    tip = "TSM's region sale rate: the share of posted auctions that sell. ? without TSM.",
    format = function(row) return row.result.saleRate and Style.Percent(row.result.saleRate) or "?" end,
  },
  {
    key = "trend", label = "Trend", trend = true,
    width = ns.Trend.DAYS * (internal.TREND_BAR_WIDTH + internal.TREND_GAP) + 4,
    tip = "The crafted item's daily low over its last 14 scan days, from Auctionator. Gaps are days with no scan.",
  },
}

-- Professions' icons, read once per SetLearn.
internal.professionIcons = {}

-- An icon, not a name, so the recipe name keeps its room. Hover the row for
-- the name.
local LEARN_PROFESSION_COLUMN = {
  key = "profession", label = "", width = 22, justify = "CENTER", fixed = true,
  tip = "The profession the recipe belongs to. Hover a row for its name.",
  format = function(row)
    local icon = internal.professionIcons[row.recipe.professionID]
    if icon then
      return Style.InlineIcon(icon, Panel.fontSize + 2)
    end
    return (row.recipe.professionName or "?"):sub(1, 2)
  end,
}

internal.LEARN_COLUMNS = LEARN_COLUMNS
internal.LEARN_PROFESSION_COLUMN = LEARN_PROFESSION_COLUMN
