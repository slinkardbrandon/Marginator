local _, ns = ...

-- Tooltip lines for one recipe's profit and market, shared by All recipes
-- and Learn.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- A listing this many times the market value gets called out.
local OVERPRICED_RATIO = 1.5

-- How the crafted item actually trades on this realm (TSM) and what recent
-- scans saw (Auctionator). Read on hover, not on every refresh.
local function addMarketLines(result)
  local recipe = result.recipe
  local market = ns.Market.Get(recipe.outputItemID)
  local listed = ns.Prices.GetAuctionPrice(recipe.outputItemID)

  if market.marketValue or market.soldPerDay or market.myAvgSell then
    GameTooltip:AddLine(" ")
    Style.NoteLine("Market", COLORS.GOLD)
    if listed then
      Style.StatLine("Lowest listing now", GetMoneyString(listed))
    end
    if market.marketValue then
      Style.StatLine("Market value, your realm", GetMoneyString(market.marketValue))
      if listed and listed >= market.marketValue * OVERPRICED_RATIO then
        Style.NoteLine("Listed well above its market value", COLORS.WARNING)
      end
    end
    if market.historical then
      Style.StatLine("Historical price", GetMoneyString(market.historical))
    end
    if market.soldPerDay then
      Style.StatLine("Sold per day, region", string.format("%.1f", market.soldPerDay))
    end
    if market.available then
      Style.StatLine("Listed at last scan", tostring(market.available))
    end
    if result.saleRate then
      Style.StatLine("Auctions that sell", Style.Percent(result.saleRate))
    end
    if market.myAvgSell then
      Style.StatLine("Your average sale", GetMoneyString(market.myAvgSell))
    end
    if market.mySaleRate then
      Style.StatLine("Your auctions that sell", Style.Percent(market.mySaleRate))
    end
  end

  if #market.history > 0 then
    GameTooltip:AddLine(" ")
    Style.NoteLine("Recent scans", COLORS.GOLD)
    for _, entry in ipairs(market.history) do
      local value = entry.minSeen and GetMoneyString(entry.minSeen) or "?"
      if entry.available then
        value = value .. "  (" .. entry.available .. " listed)"
      end
      Style.StatLine(entry.date or "?", value)
    end
  end
end

-- The profit math behind one recipe's numbers, then its market lines.
local function addProfitLines(result)
  if result.revenue then
    Style.StatLine("Revenue after cut", GetMoneyString(result.revenue))
  end
  if result.sale then
    Style.StatLine("Priced at", GetMoneyString(result.sale.price))
    Style.SaleNotes(result.sale)
  end
  for _, reagent in ipairs(result.reagents) do
    if reagent.source == "craft" then
      Style.NoteLine(
        "Craft " .. Style.ItemName(reagent.itemID) .. ": " .. GetMoneyString(math.ceil(reagent.unitCost)),
        COLORS.GOOD
      )
    elseif reagent.unitCost == nil then
      Style.NoteLine("No price: " .. Style.ItemName(reagent.itemID), COLORS.GREY)
    end
  end
  if result.revenue == nil then
    Style.NoteLine("No price for the crafted item", COLORS.GREY)
  end
  if result.slow then
    Style.NoteLine("Slow seller: only " .. Style.Percent(result.saleRate) .. " of auctions sell", COLORS.WARNING)
  end
  if result.recipe.onCooldown then
    Style.NoteLine("On cooldown", internal.STATUS_COLORS.thin)
  elseif result.recipe.hasCooldown then
    Style.NoteLine("Has a cooldown", internal.STATUS_COLORS.thin)
  end
  addMarketLines(result)
end

internal.addProfitLines = addProfitLines
