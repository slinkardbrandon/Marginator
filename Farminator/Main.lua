local ADDON, ns = ...

-- Saved variables, events and slash commands. Builds the ctx Core/Zones.lua
-- reads and hands the window a function that rebuilds the zone list.

local CALLER_ID = "Farminator"
-- Many events can land at once (skill-ups, scans); rebuild once after them.
local REBUILD_DELAY = 0.2

local rebuildPending = false

local function buildZones()
  local player = ns.Player.Read()
  local cycleSeconds, cycleMeasured = ns.Fish.CycleSeconds(ns.Bites.Samples())
  local ctx = {
    player = player,
    nodeCounts = ns.Nodes.Count,
    price = ns.Price.Get,
    herbs = ns.HERBS, ores = ns.ORES, lures = ns.LURES,
    fish = ns.FISH, fishBase = ns.FISH_BASE, zones = ns.ZONES,
    cycleSeconds = cycleSeconds,
  }
  return ns.Zones.Build(ctx), {
    hasProfessions = ns.Player.HasGathering(player),
    hasGatherMate = ns.Nodes.Available(),
    scanTime = ns.Price.ScanTime(),
    cycleSeconds = cycleSeconds,
    cycleMeasured = cycleMeasured,
  }
end

local function requestRebuild()
  if rebuildPending then
    return
  end
  rebuildPending = true
  C_Timer.After(REBUILD_DELAY, function()
    rebuildPending = false
    ns.Window.Rebuild()
  end)
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then
    return
  end
  FarminatorDB = type(FarminatorDB) == "table" and FarminatorDB or {}
  ns.Window.Init(buildZones)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and api.RegisterForDBUpdate then
    pcall(api.RegisterForDBUpdate, CALLER_ID, requestRebuild)
  end
end

handlers.SKILL_LINES_CHANGED = requestRebuild
handlers.PLAYER_LEVEL_UP = requestRebuild

local events = CreateFrame("Frame")
-- An unknown event name throws on register, so each one is tried on its own.
for _, event in ipairs({ "ADDON_LOADED", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, ...)
  if event ~= "ADDON_LOADED" and not FarminatorDB then
    return
  end
  local handler = handlers[event]
  if handler then
    handler(...)
  end
end)

-- /farm only if no addon loaded before us took it.
local function slashTaken(command)
  for key in pairs(SlashCmdList) do
    for index = 1, 10 do
      local existing = _G["SLASH_" .. key .. index]
      if existing == nil then
        break
      end
      if type(existing) == "string" and existing:lower() == command then
        return true
      end
    end
  end
  return false
end

SLASH_FARMINATOR1 = "/farminator"
if not slashTaken("/farm") then
  SLASH_FARMINATOR2 = "/farm"
end
SlashCmdList["FARMINATOR"] = function()
  ns.Window.Toggle()
end
