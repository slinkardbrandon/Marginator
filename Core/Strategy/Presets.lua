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
-- unknown name, or of another type than the preset's, is ignored.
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
    if default ~= nil and type(value) == type(default) then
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
