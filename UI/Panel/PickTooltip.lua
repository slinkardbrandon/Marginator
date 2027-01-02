local _, ns = ...

-- "Craft today" tab: a pick's tooltip.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- Short on purpose: why this recipe is on the list, and nothing else.
local function showPickTooltip(row)
  local pick = row.pick
  if not pick then
    return
  end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(pick.result.recipe.name)
  if Panel.scope == "all" and pick.result.recipe.professionName then
    Style.StatLine("Profession", pick.result.recipe.professionName)
  end
  local yield = pick.result.recipe.yield
  if yield > 1 then
    local crafts = pick.quantity or 1
    Style.StatLine("Makes", crafts .. " crafts x " .. yield .. " = " .. (crafts * yield))
  end
  Style.StatLine("Spend on reagents", GetMoneyString(pick.spend))
  Style.StatLine("Profit after selling", GetMoneyString(pick.total), COLORS.GOOD)
  Style.StatLine("Profit per craft", GetMoneyString(pick.profit))
  Style.StatLine("Priced at", GetMoneyString(pick.sellPrice))
  if pick.soldPerDay then
    Style.StatLine("Sold per day", string.format("%.1f", pick.soldPerDay))
  end
  if pick.demandPerHour then
    Style.StatLine("Sold per hour listed", string.format("%.1f", pick.demandPerHour))
  end
  if pick.overridden then
    Style.StatLine("Suggested", pick.suggested and ("x" .. pick.suggested) or "?")
  end
  Style.SaleNotes(pick.result.sale)
  if pick.spike then
    Style.NoteLine("This profit relies on today's raised price. Sell soon, before it drops back.",
      COLORS.WARNING)
  end
  if pick.flooded then
    Style.NoteLine("Crowded: " .. pick.available .. " already listed, so the quantity is cut back.", COLORS.WARNING)
  end
  if pick.result.recipe.hasCooldown then
    Style.NoteLine("Cooldown recipe: one craft.", COLORS.GREY)
  elseif pick.quantity == nil then
    Style.NoteLine("No sales data for a quantity. TradeSkillMaster supplies it.", COLORS.GREY)
  end
  if pick.fromTSM then
    -- The weighted hours the badge is decided on, so the two agree.
    Style.NoteLine(string.format("Based on TSM's region data: you have %.1f hours listed of your own.",
      pick.ownHours or 0), COLORS.GREY)
    Style.NoteLine("Older listings count for less.", COLORS.GREY)
  end
  if pick.budgetCapped then
    local reserve = ns.Strategy.Dial(Panel.ctx, "reserve")
    Style.NoteLine("Cut back to fit your gold, keeping " .. math.floor(reserve * 100 + 0.5) .. "% in reserve.",
      COLORS.WARNING)
  end
  if pick.overridden then
    Style.NoteLine("Your quantity. Right-click Make to reset.", COLORS.GREY)
  end
  GameTooltip:AddLine(" ")
  Style.NoteLine("Click: open the recipe.", COLORS.GREY)
  if not pick.result.recipe.hasCooldown then
    Style.NoteLine("Click Make: change the quantity.", COLORS.GREY)
  end
  Style.NoteLine("x: hide for this session.", COLORS.GREY)
  GameTooltip:Show()
end

internal.showPickTooltip = showPickTooltip
