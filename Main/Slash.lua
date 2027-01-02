local _, ns = ...

local Main = ns.Main
local chat = ns.Style.Chat

local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 24

local USAGE = "Marginator: usage: /marginator, /marginator queue, /marginator thin <0-100>, "
  .. "/marginator slow <0-100>, /marginator spike <0-1000>, /marginator font <8-24>, "
  .. "/marginator log, /marginator panel, /marginator debug, /marginator diag, "
  .. "/marginator preset <classic|peddler|prince|hermit>, /marginator dial <name> <number>, "
  .. "or /marginator hassle <recipeID> <gold>"

local function strategyText()
  local Strategy = ns.Strategy
  local dials = Strategy.Resolve(MarginatorDB.strategy)
  local text = Strategy.PRESET_NAMES[dials.preset]
  if not dials.custom then
    return text
  end
  local changed = {}
  for name, value in pairs(MarginatorDB.strategy.dials) do
    if type(value) == "number" then
      changed[#changed + 1] = name .. " " .. value
    elseif name == "hassle" and type(value) == "table" and next(value) then
      changed[#changed + 1] = "hassle"
    end
  end
  table.sort(changed)
  return text .. " (custom: " .. table.concat(changed, ", ") .. ")"
end

local function dialList()
  chat("dials: " .. table.concat(ns.Strategy.NumericDials(), ", "))
end

-- /marginator preset [name], /marginator dial <name> <number> and
-- /marginator hassle <recipeID> <gold>. Returns true when it handled the
-- message.
local function strategyCommand(message)
  local Strategy = ns.Strategy
  local saved = MarginatorDB.strategy
  if message == "preset" then
    chat("strategy: " .. strategyText())
    return true
  end

  local word = message:match("^preset%s+(%S+)$")
  if word then
    local key = Strategy.PresetKey(word)
    if not key then
      chat("presets: classic, peddler, prince, hermit")
      return true
    end
    saved.preset = key
    -- A new preset starts from its own values.
    saved.dials = {}
    ns.RequestRefresh()
    chat("strategy: " .. Strategy.PRESET_NAMES[key])
    return true
  end

  if message == "dial" or message:match("^dial%s") then
    local nameWord, valueWord = message:match("^dial%s+(%S+)%s+(%S+)$")
    local name = Strategy.DialName(nameWord)
    if not name then
      dialList()
      return true
    end
    local value = tonumber(valueWord)
    if not Strategy.ValidDial(name, value) then
      chat("that is not a usable value for " .. name .. ".")
      return true
    end
    local base = Strategy.PRESETS[Strategy.Resolve(saved).preset]
    saved.dials[name] = value ~= base[name] and value or nil
    ns.RequestRefresh()
    chat(name .. " set to " .. value .. ". strategy: " .. strategyText())
    return true
  end

  if message == "hassle" or message:match("^hassle%s") then
    local recipeID, gold = message:match("^hassle%s+(%d+)%s+(%S+)$")
    recipeID, gold = tonumber(recipeID), tonumber(gold)
    if not recipeID or not gold or gold ~= gold or gold < 0 or gold == math.huge then
      chat("usage: /marginator hassle <recipeID> <gold per craft>, 0 removes it")
      return true
    end
    local hassle = saved.dials.hassle or {}
    hassle[recipeID] = gold > 0 and gold or nil
    saved.dials.hassle = next(hassle) and hassle or nil
    ns.RequestRefresh()
    if gold > 0 then
      chat("hassle tax on recipe " .. recipeID .. " set to " .. gold .. "g per craft.")
    else
      chat("hassle tax on recipe " .. recipeID .. " removed.")
    end
    return true
  end
  return false
end

SLASH_MARGINATOR1 = "/marginator"
SlashCmdList["MARGINATOR"] = function(input)
  local message = (input or ""):lower():match("^%s*(.-)%s*$")

  if message == "" then
    ns.Hub.Toggle()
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
    if not ns.Hub.BatchRunning(ns.GetQueue()) then
      text = text .. " it shows while a batch is running."
    end
    chat(text)
    return
  end

  if strategyCommand(message) then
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
