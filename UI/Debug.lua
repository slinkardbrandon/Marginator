local _, ns = ...

-- Debug logging for in-game troubleshooting. `/marginator debug` turns it on
-- and off (saved), `/marginator diag` prints the hub's state once.
-- Output goes to a chat window named "Debug" when one exists, otherwise to
-- the main chat window.
local Debug = {}
ns.Debug = Debug

local WINDOW_NAME = "Debug"
local PREFIX = "|cff9d9d9dMarginator|r "

local function target()
  if GetChatWindowInfo and NUM_CHAT_WINDOWS then
    for index = 1, NUM_CHAT_WINDOWS do
      if GetChatWindowInfo(index) == WINDOW_NAME then
        local frame = _G["ChatFrame" .. index]
        if frame then
          return frame
        end
      end
    end
  end
  return DEFAULT_CHAT_FRAME
end

local function write(text)
  local frame = target()
  if frame then
    frame:AddMessage(PREFIX .. text)
  else
    print(PREFIX .. text)
  end
end

local function join(...)
  local parts = {}
  for index = 1, select("#", ...) do
    parts[#parts + 1] = tostring((select(index, ...)))
  end
  return table.concat(parts, " ")
end

function Debug.On()
  return MarginatorDB ~= nil and MarginatorDB.debug == true
end

-- Logs its arguments, space separated, when debug is on.
function Debug.Log(...)
  if Debug.On() then
    write(join(...))
  end
end

-- Who called the function that calls this, as "file:line", for close and
-- hide logs. Empty when debugstack is missing.
function Debug.Caller()
  if not debugstack then
    return ""
  end
  local stack = debugstack(3, 1, 0) or ""
  return (stack:match("([^\\/]+%.lua\"?%]?:%d+)") or stack:gsub("\n", " "))
end

function Debug.Toggle()
  MarginatorDB.debug = not Debug.On()
  write("debug " .. (MarginatorDB.debug and "on" or "off"))
end

local function frameLabel(frame)
  if frame == nil then
    return "nil"
  end
  local name = frame.GetName and frame:GetName()
  if name then
    return name
  end
  local professionsFrame = ns.Integrations.Blizzard.Frame()
  if professionsFrame then
    if frame == professionsFrame then
      return "ProfessionsFrame"
    end
    for key, child in pairs(professionsFrame) do
      if child == frame then
        return "ProfessionsFrame." .. tostring(key)
      end
    end
  end
  return tostring(frame)
end

local function shownText(frame)
  local ok, shown = pcall(frame.IsShown, frame)
  return ok and tostring(shown) or "?"
end

-- The hub's state in one go: what it shows, its size, and Blizzard's window
-- behind it. Always prints, debug on or not.
function Debug.Report(uiReady)
  write("--- diag ---")
  local Hub = ns.Hub
  local state = Hub.state
  write(join("uiReady", uiReady, "entry", state.entry.kind, state.entry.professionID, "tab", Hub.ActiveTab(),
    "tab(saved)", MarginatorDB and MarginatorDB.hub and MarginatorDB.hub.tab))
  write(join("preferBlizzard", state.preferBlizzard, "dismissed", state.dismissed, "atAuctionHouse",
    state.atAuctionHouse, "lastProfessionID", state.lastProfessionID, "open profession", Hub.OpenProfession()))

  local page = ns.Integrations.Blizzard.CraftingPage()
  if page then
    write(join("live CraftingPage", tostring(page), "shown", page:IsShown(), "visible", page:IsVisible(),
      "size", page:GetSize()))
  else
    write("no ProfessionsFrame.CraftingPage")
  end

  -- Which of the window's pages is on screen, to spot a page other than
  -- CraftingPage showing the recipes.
  local professionsFrame = ns.Integrations.Blizzard.Frame()
  if professionsFrame then
    write(join("Blizzard window shown", professionsFrame:IsShown(), "left", professionsFrame:GetLeft(),
      "top", professionsFrame:GetTop()))
    for key, child in pairs(professionsFrame) do
      if type(child) == "table" and type(key) == "string" and child.IsShown and key:find("Page")
          and pcall(child.IsShown, child) and child:IsShown() then
        write(join("shown page: ProfessionsFrame." .. key, "size", child:GetSize()))
      end
    end
  end

  local panel = _G.MarginatorHub
  if not panel then
    write("hub not built")
  else
    write(join("hub shown", panel:IsShown(), "visible", panel:IsVisible(), "size", panel:GetSize(),
      "level", panel:GetFrameLevel(), "strata", panel:GetFrameStrata()))
    write(join("scope", ns.Panel.Scope()))
    local frame, depth = panel:GetParent(), 1
    while frame and depth <= 8 do
      write(join("  parent " .. depth, frameLabel(frame), "shown", shownText(frame)))
      frame, depth = frame:GetParent(), depth + 1
    end
  end

  -- Why Craft today holds what it does.
  local results, ctx = ns.Panel.results, ns.Panel.ctx
  if results and ctx then
    local picks, skipped = ns.Picks.Select(results, ctx)
    local reasons = {}
    for reason, count in pairs(skipped) do
      reasons[#reasons + 1] = reason .. "=" .. count
    end
    table.sort(reasons)
    write(join("recipes", #results, "picks", #picks, "skipped:", table.concat(reasons, " ")))
    write(join("money", ctx.money, "thinMargin", ctx.thinMargin, "slowSaleRate", ctx.slowSaleRate,
      "spikeLimit", MarginatorDB.spikeLimit))
  else
    write("no results yet")
  end

  write("--- end ---")
end
