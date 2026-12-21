local _, ns = ...

local Main = ns.Main
local chat = ns.Style.Chat

local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 24

local USAGE = "Marginator: usage: /marginator, /marginator queue, /marginator thin <0-100>, "
  .. "/marginator slow <0-100>, /marginator spike <0-1000>, /marginator font <8-24>, "
  .. "/marginator log, /marginator panel, /marginator debug, or /marginator diag"

SLASH_MARGINATOR1 = "/marginator"
SlashCmdList["MARGINATOR"] = function(input)
  local message = (input or ""):lower():match("^%s*(.-)%s*$")

  if message == "" then
    if not Main.uiReady or not ns.Panel.Toggle(true) then
      chat("open a profession's recipes first.")
    end
    return
  end

  if message == "debug" then
    ns.Debug.Toggle()
    return
  end

  if message == "diag" then
    ns.Debug.Report(Main.uiReady)
    return
  end

  if message == "log" then
    ns.CraftLogWindow.Toggle()
    return
  end

  if message == "panel" then
    MarginatorDB.recipePanelShown = not MarginatorDB.recipePanelShown
    ns.RecipePanel.Refresh()
    chat(MarginatorDB.recipePanelShown and "recipe panel on." or "recipe panel off.")
    return
  end

  if message == "queue" then
    MarginatorDB.queueShown = not MarginatorDB.queueShown
    ns.Tracker.Refresh()
    local text = MarginatorDB.queueShown and "tracker on." or "tracker off."
    if not ns.Overlay.BatchRunning(ns.GetQueue()) then
      text = text .. " it shows while a batch is running."
    end
    chat(text)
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
  elseif command == "spike" and number and number >= 0 and number <= 1000 then
    MarginatorDB.spikeLimit = number / 100
    ns.RequestRefresh()
    if number == 0 then
      chat("listings above their usual price now sell at the usual price")
    else
      chat("listings up to " .. number .. "% above their usual price now sell at the listing")
    end
  elseif command == "font" and number and number >= MIN_FONT_SIZE and number <= MAX_FONT_SIZE then
    MarginatorDB.fontSize = number
    chat("font size set to " .. number .. ". Type /reload to apply it.")
  else
    print(USAGE)
  end
end
