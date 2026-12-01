local ADDON, ns = ...

local DEFAULTS = {
  thinMargin = 0.05,
  -- A known sale rate under this marks a recipe as a slow seller.
  slowSaleRate = 0.4,
  sortDescending = true,
  shown = true,
  -- Clears the profession tabs on the right edge of the profession window.
  offsetX = 56,
  fontSize = 14,
}
local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 24
local MAX_DEPTH = 5
local REFRESH_DELAY = 0.2
local USAGE = "Marginator: usage: /marginator, /marginator dock, /marginator thin <0-100>, /marginator slow <0-100>, "
  .. "/marginator offset <pixels>, or /marginator font <8-24>"

local uiReady = false
local refreshPending = false

local function chat(message)
  print("|cffffd100Marginator:|r " .. message)
end

function ns.Refresh()
  local recipes = ns.Recipes.Read()
  local ctx = {
    getAuctionPrice = ns.Prices.GetAuctionPrice,
    getVendorPrice = ns.Prices.GetVendorPrice,
    getSaleRate = ns.SaleRate.Get,
    recipesByOutput = ns.Recipes.IndexByOutput(recipes),
    afterCut = ns.Prices.AfterCut(),
    thinMargin = MarginatorDB.thinMargin,
    slowSaleRate = MarginatorDB.slowSaleRate,
    maxDepth = MAX_DEPTH,
    getMarket = ns.Market.GetForPicks,
  }
  local results = ns.Profit.EvaluateAll(recipes, ctx)
  ns.Panel.SetResults(results, ns.Picks.Select(results, ctx), ctx)
  if ns.RowTint then
    ns.RowTint.SetResults(results)
  end
end

-- The only caller of ns.Refresh. Requests inside the delay are absorbed.
function ns.RequestRefresh()
  if refreshPending then
    return
  end
  refreshPending = true
  C_Timer.After(REFRESH_DELAY, function()
    refreshPending = false
    if not uiReady or not ProfessionsFrame or not ProfessionsFrame:IsShown() then
      return
    end
    ns.Refresh()
  end)
end

-- The profession UI loads on demand, so this runs once it exists.
local function initUI()
  if uiReady or not ProfessionsFrame then
    return
  end
  uiReady = true
  ns.Panel.Init()
  if ns.RowTint then
    ns.RowTint.Init()
  end
end

local function initSavedVariables()
  MarginatorDB = MarginatorDB or {}
  for key, value in pairs(DEFAULTS) do
    if MarginatorDB[key] == nil then
      MarginatorDB[key] = value
    end
  end
  -- Recipe IDs seen on cooldown, so they stay flagged once the cooldown ends.
  MarginatorDB.cooldownRecipes = MarginatorDB.cooldownRecipes or {}
end

local INVENTORY_EVENTS = {
  BAG_UPDATE_DELAYED = true,
  BANKFRAME_OPENED = true,
  BANKFRAME_CLOSED = true,
}

local events = CreateFrame("Frame")
-- An unknown event name throws on register, so each one is tried on its own.
for _, event in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do
  pcall(events.RegisterEvent, events, event)
end
for event in pairs(INVENTORY_EVENTS) do
  pcall(events.RegisterEvent, events, event)
end

events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then
      initSavedVariables()
      ns.Prices.OnUpdate(ns.RequestRefresh)
    end
    if MarginatorDB then
      initUI()
    end
    return
  end

  if not MarginatorDB then
    return
  end
  if INVENTORY_EVENTS[event] then
    -- Only the "have / buy / craft" state depends on these, not the ranking.
    if uiReady then
      ns.Panel.RefreshInventory()
    end
    return
  end
  initUI()
  ns.RequestRefresh()
end)

SLASH_MARGINATOR1 = "/marginator"
SlashCmdList["MARGINATOR"] = function(input)
  local message = (input or ""):lower():match("^%s*(.-)%s*$")

  if message == "" then
    MarginatorDB.shown = not MarginatorDB.shown
    if uiReady then
      ns.Panel.UpdateVisibility()
    end
    return
  end

  if message == "dock" then
    MarginatorDB.position = nil
    if uiReady then
      ns.Panel.Dock()
    end
    chat("panel docked beside the profession window.")
    return
  end

  local command, argument = message:match("^(%a+)%s+(%S+)$")
  local number = tonumber(argument)

  if command == "thin" and number and number >= 0 and number <= 100 then
    MarginatorDB.thinMargin = number / 100
    ns.RequestRefresh()
    chat("thin margin set to " .. number .. "%")
  elseif command == "slow" and number and number >= 0 and number <= 100 then
    MarginatorDB.slowSaleRate = number / 100
    ns.RequestRefresh()
    chat("recipes that sell under " .. number .. "% of the time now count as slow")
  elseif command == "offset" and number then
    MarginatorDB.offsetX = number
    if uiReady then
      ns.Panel.UpdateAnchor()
    end
    chat("panel offset set to " .. number .. " pixels")
  elseif command == "font" and number and number >= MIN_FONT_SIZE and number <= MAX_FONT_SIZE then
    MarginatorDB.fontSize = number
    chat("font size set to " .. number .. ". Type /reload to apply it.")
  else
    print(USAGE)
  end
end
