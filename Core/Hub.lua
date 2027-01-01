local _, ns = ...

-- Rules for the hub, Marginator's own window: where it lands, when it opens
-- and closes around Blizzard's profession window, what it ranks and how its
-- width is shared. Pure; UI/Hub/ passes in live frame state.
--
-- entry = { kind = "all"|"profession"|"queue"|"history"|"settings",
--           professionID = number|nil },
-- what the rail has selected.
local Hub = {}
ns.Hub = Hub

local RECIPE_TABS = { "picks", "all", "learn" }
-- Entries with one tab of their own.
local OWN_TABS = { queue = { "queue" }, history = { "history" }, settings = { "settings" } }
-- Entries that stay on screen when a profession closes at the auction house
-- or bank.
local KEPT_AT_SERVICE = { history = true, settings = true }
local DEFAULT_TAB = "picks"

-- Both side edges together.
local EDGE_PADDING = 10

-- The saved tab, or "picks" when it is missing or unknown.
function Hub.Tab(saved)
  for _, tab in ipairs(RECIPE_TABS) do
    if tab == saved then
      return saved
    end
  end
  return DEFAULT_TAB
end

-- The tabs an entry shows, in display order.
function Hub.Tabs(kind)
  return OWN_TABS[kind] or RECIPE_TABS
end

-- The tab whose content shows: an entry's own, else `tab`.
function Hub.TabFor(kind, tab)
  local own = OWN_TABS[kind]
  return own and own[1] or tab
end

-- True when a queue has at least one item with crafts left.
function Hub.BatchRunning(queue)
  if not queue or not queue.items then
    return false
  end
  for _, item in ipairs(queue.items) do
    if ns.Queue.Remaining(item) > 0 then
      return true
    end
  end
  return false
end

-- Where the hub opens: `entry, tab`. A nil tab means the tab last clicked.
-- closed = { kind, professionID }, or nil: the entry the player closed the
-- hub on and the last profession open by then. Closed on Queue, All,
-- History or Settings, the hub returns there unless a different profession opens.
function Hub.Land(professionID, batchRunning, closed)
  if closed and closed.kind ~= "profession"
    and (professionID == nil or professionID == closed.professionID) then
    return { kind = closed.kind }, nil
  end
  if professionID then
    return { kind = "profession", professionID = professionID }, nil
  end
  if batchRunning then
    return { kind = "queue" }, nil
  end
  return { kind = "all" }, DEFAULT_TAB
end

-- What gets ranked: "profession" (the open one's live recipes) or "all"
-- (every snapshot). Never nil: craft logging and the row tint need results
-- on Queue, History and Settings, and while Blizzard's frame is up.
function Hub.Scope(hubShown, entry, professionID)
  if hubShown and entry and entry.kind == "all" then
    return "all"
  end
  return professionID and "profession" or "all"
end

-- What to do when Blizzard's profession window opens or updates. First
-- match wins.
--   "none": nothing.
--   "blizzard": leave Blizzard's frame up and hide the hub.
--   "wait": combat; ask again when it ends.
--   "land": open the hub on Hub.Land.
--   "stay": keep the entry and tab.
-- facts = { professionID, frameShown, bookShown, entryKind, foreign,
--           preferBlizzard, inCombat, hubShown, dismissed, lastProfessionID }
function Hub.OnSync(facts)
  local professionID = facts.professionID
  if facts.dismissed or (not professionID and not facts.frameShown) then
    return "none"
  end
  if facts.foreign or facts.preferBlizzard then
    return "blizzard"
  end
  if facts.inCombat then
    return "wait"
  end
  if not facts.hubShown then
    return "land"
  end
  if professionID then
    return professionID ~= facts.lastProfessionID and "land" or "stay"
  end
  -- A missing ID alone is not the book page: it is briefly nil while a
  -- profession opens.
  if facts.bookShown and facts.entryKind == "profession" then
    return "land"
  end
  return "stay"
end

-- What to do once a profession has closed: "none", "land", "stay" or
-- "close". Opening the auction house or bank can close the profession, so
-- the hub stays up there, and History and Settings stay on screen.
-- facts = { hubShown, professionID, frameShown, atService, entryKind }
function Hub.OnProfessionClosed(facts)
  if not facts.hubShown or facts.professionID or facts.frameShown then
    return "none"
  end
  if not facts.atService then
    return "close"
  end
  return KEPT_AT_SERVICE[facts.entryKind] and "stay" or "land"
end

-- state = { batchRunning, queueVisible, trackerOff }. `queueVisible` is true
-- while the hub shows the queue, which would list the same rows twice.
function Hub.TrackerShown(state)
  return state.batchRunning == true and not state.queueVisible and not state.trackerOff
end

-- Shares the hub's width: `contentWidth, paneShown`. The right pane shows
-- only if the content keeps contentMin, or always with `force`.
function Hub.Split(width, railWidth, paneWidth, paneWanted, contentMin, force)
  local available = width - railWidth - EDGE_PADDING
  if paneWanted and (force or available - paneWidth >= contentMin) then
    return available - paneWidth, true
  end
  return available, false
end

function Hub.MinWidth(railWidth, contentMin)
  return railWidth + contentMin + EDGE_PADDING
end

-- `value` moved to the nearest whole screen pixel.
function Hub.Snap(value, scale)
  return math.floor(value * scale + 0.5) / scale
end
