local _, ns = ...

local Strategy = ns.Strategy

-- Starting values, to be tuned with the backtest. Money dials are gold;
-- Rank.lua turns them into copper.
--   worthOfHour         gold an hour of the player's time is worth
--   patienceDays        half-life, in days, of an own sale's weight
--   reserve             share of gold a batch leaves untouched
--   maxPicks            length of the list
--   goal                "net" or "perHour"
--   demandModel         "tsmDaily" (TSM region sold per day) or "ownHourly"
--   lookbackDays        days of the auction log read, at most 28
--   confidenceHours     own hours listed that weigh as much as the TSM prior
--   sellingHours        hours of one selling session
--   positionLimit       most units of one item to hold for sale
--   secondsPerPost      time one post takes
--   defaultUnitsPerPost units per post with no own posts to go by
--   hassle              { [recipeID] = gold per craft }
--   marketShare, floodDays, maxQuantity: the tsmDaily model's knobs
local function preset(values)
  local dials = {
    lookbackDays = 14,
    confidenceHours = 4,
    sellingHours = 2,
    hassle = {},
    marketShare = 0.25,
    floodDays = 3,
    maxQuantity = 20,
  }
  for name, value in pairs(values) do
    dials[name] = value
  end
  return dials
end

Strategy.PRESETS = {
  classic = preset({
    worthOfHour = 0, patienceDays = 7, reserve = 0.15, maxPicks = 8, goal = "net",
    demandModel = "tsmDaily", positionLimit = 400, secondsPerPost = 0, defaultUnitsPerPost = 5,
  }),
  peddler = preset({
    worthOfHour = 30, patienceDays = 3, reserve = 0.15, maxPicks = 8, goal = "perHour",
    demandModel = "ownHourly", positionLimit = 80, secondsPerPost = 5, defaultUnitsPerPost = 5,
  }),
  merchantPrince = preset({
    worthOfHour = 0, patienceDays = 7, reserve = 0.10, maxPicks = 6, goal = "net",
    demandModel = "ownHourly", positionLimit = 40, secondsPerPost = 5, defaultUnitsPerPost = 1,
  }),
  hermit = preset({
    worthOfHour = 100, patienceDays = 7, reserve = 0.25, maxPicks = 5, goal = "perHour",
    demandModel = "ownHourly", positionLimit = 20, secondsPerPost = 10, defaultUnitsPerPost = 5,
  }),
}

-- Display order and screen names.
Strategy.PRESET_ORDER = { "classic", "peddler", "merchantPrince", "hermit" }
Strategy.PRESET_NAMES = {
  classic = "Classic",
  peddler = "Peddler",
  merchantPrince = "Merchant Prince",
  hermit = "Hermit",
}

local function copyTable(source)
  local copy = {}
  for key, value in pairs(source) do
    copy[key] = value
  end
  return copy
end

local function sameTable(a, b)
  for key, value in pairs(a) do
    if b[key] ~= value then
      return false
    end
  end
  for key in pairs(b) do
    if a[key] == nil then
      return false
    end
  end
  return true
end

-- saved = { preset = key, dials = { [name] = value } } (MarginatorDB.strategy).
-- Returns the preset's dials with the saved ones laid over, plus `preset`
-- (the key) and `custom` (true when a saved dial differs from the preset).
-- A nil saved table or an unknown preset gives Classic. A saved dial with an
-- unknown name, of another type than the preset's, or a number ValidDial
-- refuses, is ignored.
function Strategy.Resolve(saved)
  local key = type(saved) == "table" and saved.preset
  if not Strategy.PRESETS[key] then
    key = "classic"
  end
  local base = Strategy.PRESETS[key]
  local dials = {}
  for name, value in pairs(base) do
    dials[name] = type(value) == "table" and copyTable(value) or value
  end
  local custom = false
  local overrides = type(saved) == "table" and type(saved.dials) == "table" and saved.dials or {}
  for name, value in pairs(overrides) do
    local default = base[name]
    local usable = type(value) == type(default)
      and (type(value) ~= "number" or Strategy.ValidDial(name, value))
    if default ~= nil and usable then
      if type(value) == "table" then
        dials[name] = copyTable(value)
        custom = custom or not sameTable(value, default)
      else
        dials[name] = value
        custom = custom or value ~= default
      end
    end
  end
  dials.preset = key
  dials.custom = custom
  return dials
end

-- Words the player can type for a preset, lowercase.
local PRESET_WORDS = {
  classic = "classic",
  peddler = "peddler",
  prince = "merchantPrince",
  merchantprince = "merchantPrince",
  hermit = "hermit",
}

-- A preset key from a typed word, any case, or nil.
function Strategy.PresetKey(word)
  return PRESET_WORDS[tostring(word or ""):lower()]
end

-- Dials that hold one number, sorted by name.
function Strategy.NumericDials()
  local names = {}
  for name, value in pairs(Strategy.PRESETS.classic) do
    if type(value) == "number" then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  return names
end

-- Numeric dials that must stay above 0 (they divide), and those that are a
-- share from 0 to 1.
local POSITIVE = {
  patienceDays = true, lookbackDays = true, defaultUnitsPerPost = true, sellingHours = true, maxQuantity = true,
}
local SHARE = { reserve = true, marketShare = true }
-- Counts: whole numbers only.
local WHOLE = { maxPicks = true, maxQuantity = true, positionLimit = true, lookbackDays = true }

-- The auction log keeps no more (Core/AuctionLog.lua).
local MAX_LOOKBACK_DAYS = 28

-- A numeric dial's name from a typed word, any case, or nil.
function Strategy.DialName(word)
  word = tostring(word or ""):lower()
  for _, name in ipairs(Strategy.NumericDials()) do
    if name:lower() == word then
      return name
    end
  end
  return nil
end

-- Whether value is allowed for the numeric dial `name`.
function Strategy.ValidDial(name, value)
  if type(value) ~= "number" or value ~= value or value == math.huge or value < 0 then
    return false
  end
  if POSITIVE[name] and value <= 0 then
    return false
  end
  if SHARE[name] and value > 1 then
    return false
  end
  if WHOLE[name] and value ~= math.floor(value) then
    return false
  end
  if name == "lookbackDays" and value > MAX_LOOKBACK_DAYS then
    return false
  end
  return true
end
