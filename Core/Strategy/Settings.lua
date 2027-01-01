local _, ns = ...

local Strategy = ns.Strategy

-- Everything the Settings page and the slash commands do to a saved strategy
-- ({ preset, dials }, MarginatorDB.strategy), and how each dial reads on
-- screen.

-- One line per preset, for the Settings page.
Strategy.PRESET_NOTES = {
  classic = "TSM's sales per day, ranked by total profit.",
  peddler = "Quick sellers from your own sales, ranked by gold per hour.",
  merchantPrince = "Your own sales, ranked by profit, smaller stock of each item.",
  hermit = "Your own sales, ranked by gold per hour. Fewer, smaller picks.",
}

-- The values a dial that is not a number can take, in order.
local CHOICES = {
  goal = { "net", "perHour" },
  demandModel = { "tsmDaily", "ownHourly" },
}
local CHOICE_TEXT = {
  net = "Net gold",
  perHour = "Gold per hour",
  tsmDaily = "TSM sales per day",
  ownHourly = "Your own sales",
}

-- Every dial in display order.
--   main   shown without opening Advanced
--   step   how far one click moves it; also its lowest step unless `min`
--   min    lowest value a click reaches
--   suffix { one, many } after the number; `share` shows a percentage
Strategy.DIALS = {
  { name = "worthOfHour", main = true, label = "Worth of an hour", step = 5, min = 0,
    suffix = { "g an hour", "g an hour" },
    help = "What your time is worth. Each pick is charged for the time it takes to craft and post. It matters most "
      .. "when ranking by net gold: by gold per hour, every pick is charged the same rate." },
  { name = "patienceDays", main = true, label = "Patience", step = 1, suffix = { " day", " days" },
    help = "How fast old sales stop counting. A sale this old counts half as much as one today." },
  { name = "reserve", main = true, label = "Coin held back", step = 0.05, min = 0, max = 1, share = true,
    help = "The share of your gold a batch never spends on reagents." },
  { name = "maxPicks", main = true, label = "Picks on the board", step = 1, suffix = { "", "" },
    help = "The most recipes Craft today lists." },
  { name = "goal", main = true, label = "Ranking goal",
    help = "Net gold puts the biggest earners first. Gold per hour puts the best use of your time first." },
  { name = "demandModel", label = "Demand from",
    help = "Where the sales figures come from: TSM's region average per day, or your own sales per hour listed." },
  { name = "confidenceHours", label = "Trust in your own sales", step = 1, min = 0, suffix = { " hour", " hours" },
    help = "How many hours you must have had an item listed before your own sales outweigh TSM's figure." },
  { name = "sellingHours", label = "Selling session", step = 0.5, suffix = { " hour", " hours" },
    help = "How long you plan to keep a batch listed. Quantities cover what sells in that time." },
  { name = "positionLimit", label = "Most of one item", step = 10, suffix = { " unit", " units" },
    help = "The most of one item to make for a session." },
  { name = "maxQuantity", label = "Most crafts of one recipe", step = 5, suffix = { " craft", " crafts" },
    help = "No pick ever suggests more crafts than this." },
  { name = "marketShare", label = "Your share of the market", step = 0.05, min = 0, max = 1, share = true,
    help = "How much of TSM's sales per day you expect to win." },
  { name = "floodDays", label = "Crowded market", step = 1, min = 0, suffix = { " day", " days" },
    help = "Quantities are cut back when the auction house already holds more days of supply than this." },
  { name = "secondsPerPost", label = "Time per post", step = 1, min = 0, suffix = { " second", " seconds" },
    help = "How long posting one auction takes you. Used to charge for your time." },
  { name = "defaultUnitsPerPost", label = "Units per post", step = 1, suffix = { " unit", " units" },
    help = "How many of an item you put in one post, until your own posts show it." },
  { name = "lookbackDays", label = "Sales history read", step = 1, max = 28, suffix = { " day", " days" },
    help = "How many days of your own sales to read, at most 28." },
  { name = "hassle", label = "Hassle tax",
    help = "Gold taken off a recipe's ranking for each craft, for the ones you hate making. "
      .. "Set it with /marginator hassle <recipeID> <gold>. 0 removes it." },
}

local byName = {}
for _, dial in ipairs(Strategy.DIALS) do
  byName[dial.name] = dial
end

-- Dials each demand model never reads.
local UNUSED = {
  tsmDaily = {
    patienceDays = true, lookbackDays = true, confidenceHours = true, sellingHours = true, positionLimit = true,
  },
  ownHourly = { floodDays = true },
}

-- Whether the resolved dials' demand model reads this dial.
function Strategy.DialUsed(dials, name)
  local unused = UNUSED[dials.demandModel]
  return not (unused and unused[name])
end

local function contains(list, value)
  for index, item in ipairs(list) do
    if item == value then
      return index
    end
  end
  return nil
end

-- Switches the preset, which starts from its own values. False for an
-- unknown one.
function Strategy.SetPreset(saved, key)
  if not Strategy.PRESETS[key] then
    return false
  end
  saved.preset = key
  saved.dials = {}
  return true
end

-- Changes one number or choice. The preset's own value clears the change.
-- False, changing nothing, when the dial can't take the value.
function Strategy.SetDial(saved, name, value)
  local usable
  if CHOICES[name] then
    usable = contains(CHOICES[name], value) ~= nil
  else
    usable = type(Strategy.PRESETS.classic[name]) == "number" and Strategy.ValidDial(name, value)
  end
  if not usable then
    return false
  end
  local base = Strategy.PRESETS[Strategy.Resolve(saved).preset]
  saved.dials[name] = value ~= base[name] and value or nil
  return true
end

-- Puts a dial back to the preset's own value.
function Strategy.ResetDial(saved, name)
  saved.dials[name] = nil
end

-- Sets one recipe's hassle tax in gold per craft; 0 removes it. False when
-- the amount is not usable.
function Strategy.SetHassle(saved, recipeID, gold)
  if type(recipeID) ~= "number" or type(gold) ~= "number" or gold ~= gold or gold < 0 or gold == math.huge then
    return false
  end
  local hassle = type(saved.dials.hassle) == "table" and saved.dials.hassle or {}
  hassle[recipeID] = gold > 0 and gold or nil
  saved.dials.hassle = next(hassle) and hassle or nil
  return true
end

-- A dial's value as the page shows it: "30g an hour", "15%", "Net gold".
function Strategy.DialText(name, value)
  local dial = byName[name]
  if CHOICES[name] then
    return CHOICE_TEXT[value] or "?"
  end
  if type(value) == "table" then
    local count = 0
    for _ in pairs(value) do
      count = count + 1
    end
    return count == 0 and "None" or count .. (count == 1 and " recipe" or " recipes")
  end
  if dial.share then
    return tostring(value * 100) .. "%"
  end
  return tostring(value) .. dial.suffix[value == 1 and 1 or 2]
end

-- Steps of 0.05 add up to 0.15000000000000002; this keeps them equal to the
-- presets' values.
local function tidy(value)
  return math.floor(value * 10000 + 0.5) / 10000
end

-- The value typed for a numeric dial, unit or not, or nil when unusable.
function Strategy.ParseDial(name, text)
  local dial = byName[name]
  local value = tonumber(tostring(text or ""):match("^%s*(%-?[%d%.]+)"))
  if not dial or not dial.step or not value then
    return nil
  end
  value = tidy(dial.share and value / 100 or value)
  return Strategy.ValidDial(name, value) and value or nil
end

-- The value one click away, `direction` 1 or -1. Numbers go to the next
-- whole step and stop at the limits; a choice wraps around.
function Strategy.StepDial(name, value, direction)
  local choices = CHOICES[name]
  if choices then
    local index = contains(choices, value) or 1
    return choices[(index - 1 + direction) % #choices + 1]
  end
  local dial = byName[name]
  local step = dial.step
  -- The nudge forgives a value a hair off its step.
  local steps = value / step
  steps = direction > 0 and math.floor(steps + 1e-6) + 1 or math.ceil(steps - 1e-6) - 1
  local stepped = math.max(tidy(steps * step), dial.min or step)
  if direction < 0 then
    -- A typed value can sit below the lowest step.
    return math.min(stepped, value)
  end
  return dial.max and math.min(stepped, dial.max) or stepped
end
