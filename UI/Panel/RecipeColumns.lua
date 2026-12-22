local _, ns = ...

-- "All recipes" tab: its columns.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style

-- Numeric columns, left to right. `needsSaleRate` columns only show with TSM.
local ALL_COLUMNS = {
  {
    key = "cost", label = "Cost", width = 80,
    tip = "What the reagents for one craft cost, each at its cheapest source: vendor, auction or crafting it.",
    format = function(result)
      if result.cost == nil then
        return "?"
      end
      return GetMoneyString(result.cost)
    end,
  },
  {
    key = "profit", label = "Profit", width = 80,
    tip = "Gold made per craft: the sale price after the auction house cut, minus reagent cost. "
      .. "The sale price is the cheapest listing. A listing far above its usual price "
      .. "(over 50% by default, /marginator spike) uses the usual price instead.",
    format = function(result) return Style.SignedMoney(result.profit) end,
  },
  {
    key = "margin", label = "Margin", width = 45,
    tip = "Profit as a percentage of what the reagents cost.",
    format = function(result)
      if result.margin == nil then
        return "?"
      end
      return Style.Percent(result.margin)
    end,
  },
  {
    key = "saleRate", label = "Sells", width = 40, needsSaleRate = true,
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
  key = "profession", label = "Profession", width = 90, justify = "LEFT",
  tip = "The profession that makes it. Open that profession to craft it.",
  format = function(result) return result.recipe.professionName or "?" end,
}

internal.ALL_COLUMNS = ALL_COLUMNS
internal.PROFESSION_COLUMN = PROFESSION_COLUMN
