local _, ns = ...

-- Hosts: the views that show the queue, and setup.
local Batch = ns.Batch
local state = Batch.state
local Style = ns.Style

local REFRESH_SECONDS = 5

function Batch.FontSize()
  return state.fontSize or Style.FontSize()
end

function Batch.Register(view)
  state.views[#state.views + 1] = view
end

-- The queue changed: rows may have moved, so every view rebuilds.
function Batch.Changed()
  for _, view in ipairs(state.views) do
    view:Rebuild()
  end
  ns.Tracker.Refresh()
end

-- Bags, bank or the profession window changed: every view updates in place.
function Batch.Refresh()
  for _, view in ipairs(state.views) do
    view:Refresh()
  end
  ns.Tracker.Refresh()
end

local function definePopups()
  StaticPopupDialogs["MARGINATOR_CLEAR_QUEUE"] = {
    text = "Clear the build queue? Progress will be lost.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.SetQueue(nil)
      Batch.Changed()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
  StaticPopupDialogs["MARGINATOR_REPLACE_QUEUE"] = {
    text = "Replace the batch in progress with a new one?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
      ns.Panel.StartBatch()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

local initialized = false

function Batch.Init()
  if initialized then
    return
  end
  initialized = true
  state.fontSize = Style.FontSize()
  definePopups()
  -- "not here" changes as the player walks up to a Fermenter or Anvil.
  C_Timer.NewTicker(REFRESH_SECONDS, Batch.Refresh)
end
