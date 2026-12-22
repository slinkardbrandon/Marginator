local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- "Recipe: Flask of the Titans", as a coloured link once the item loads.
local function recipeItemText(itemID)
  local _, link = ns.Integrations.Blizzard.ItemInfo(itemID)
  if link then
    return link
  end
  return ns.Integrations.Blizzard.ItemName(itemID) or ("Recipe item " .. itemID)
end

local VIA_TEXT = { auction = "lowest auction listing", vendor = "vendor price" }

-- A cooldown length: "10min" under an hour, else whole hours, "47h".
local function cooldownText(seconds)
  if seconds < 3600 then
    return math.max(1, math.floor(seconds / 60 + 0.5)) .. "min"
  end
  return math.floor(seconds / 3600 + 0.5) .. "h"
end

local function addCooldownLines(row)
  if not row.cooldown then
    return
  end
  Style.StatLine("Cooldown", cooldownText(row.cooldown.seconds))
  if row.rival then
    if row.group == "outclassed" then
      Style.NoteLine(row.rival.recipe.name .. " makes more on the same cooldown", COLORS.GREY)
    elseif row.marginal then
      Style.NoteLine("Earns " .. Style.ShortMoney(row.marginal) .. " more than " .. row.rival.recipe.name
        .. ", which shares its cooldown", COLORS.WHITE)
    end
  end
  if row.payoffDays then
    Style.NoteLine("Pays off in about " .. row.payoffDays .. " days at one craft per cooldown", COLORS.GOOD)
  end
end

local function showLearnTooltip(frame)
  local row = frame.learnRow
  if not row then
    return
  end
  local result, cost = row.result, row.recipeCost
  GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
  GameTooltip:SetText(row.recipe.name)
  if Panel.learnScope == "all" and row.recipe.professionName then
    Style.StatLine("Profession", row.recipe.professionName)
  end
  if cost.item then
    Style.StatLine("Recipe item", recipeItemText(cost.item))
  end
  if cost.gold then
    Style.StatLine("Recipe cost", GetMoneyString(cost.gold) .. " (" .. VIA_TEXT[cost.via] .. ")")
  elseif cost.kind then
    Style.StatLine("Found as", cost.kind)
    Style.NoteLine("Not seen on the auction house.", COLORS.GREY)
  else
    Style.NoteLine("No recipe item known for it.", COLORS.GREY)
  end
  if row.payoff then
    Style.StatLine("Pays off after", row.payoff .. " crafts", COLORS.GOOD)
  end
  addCooldownLines(row)
  if row.tooHigh then
    Style.NoteLine("Needs skill " .. row.skill .. "; you have " .. row.recipe.professionRank .. ".", COLORS.BAD)
  end
  GameTooltip:AddLine(" ")
  internal.addProfitLines(result)
  GameTooltip:Show()
end

internal.showLearnTooltip = showLearnTooltip
