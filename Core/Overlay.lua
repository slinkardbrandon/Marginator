local _, ns = ...

-- Rules for the overlay inside the profession window and the tracker beside
-- it: which tab shows, whether a batch is running, and when the tracker
-- shows. Pure; the UI passes in live frame state.
local Overlay = {}
ns.Overlay = Overlay

Overlay.TABS = { "picks", "all", "learn", "queue" }

local DEFAULT_TAB = "picks"

-- The saved tab, or "picks" when it is missing or unknown.
function Overlay.Tab(saved)
  for _, tab in ipairs(Overlay.TABS) do
    if tab == saved then
      return saved
    end
  end
  return DEFAULT_TAB
end

-- What the overlay ranks: "profession" on the crafting page (live recipes),
-- "all" on the book page (every snapshot), nil with neither shown. The
-- crafting page wins if both report shown.
function Overlay.Scope(craftingShown, bookShown)
  if craftingShown then
    return "profession"
  end
  if bookShown then
    return "all"
  end
  return nil
end

-- True when a queue has at least one item with crafts left.
function Overlay.BatchRunning(queue)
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

-- state = { batchRunning, overlayVisible, trackerOff }. `overlayVisible` is
-- the live frame state, never the saved overlayShown.
function Overlay.TrackerShown(state)
  return state.batchRunning == true and not state.overlayVisible and not state.trackerOff
end

-- Saved variables to set when a batch starts.
function Overlay.OnStartBatch()
  return { tab = "queue", overlayShown = true, queueShown = true }
end
