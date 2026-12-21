local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal

-- Freezes the picks into this character's build queue and switches to the
-- Queue tab. Replaces any queue already there: the caller asks first.
function Panel.StartBatch()
  local picks = Panel.picks or {}
  if #picks == 0 or not Panel.ctx then
    return
  end
  ns.SetQueue(ns.Queue.FromPicks(picks, Panel.ctx, time()))
  for key, value in pairs(ns.Overlay.OnStartBatch()) do
    MarginatorDB[key] = value
  end
  -- Views hidden now catch up when they show.
  ns.Batch.Changed()
  Panel.Open(false)
end

-- A batch with work left is only replaced after a prompt.
local function onStartBatchClick()
  local queue = ns.GetQueue()
  if queue and #(ns.Queue.Sections(queue)) > 0 then
    StaticPopup_Show("MARGINATOR_REPLACE_QUEUE")
    return
  end
  Panel.StartBatch()
end

internal.onStartBatchClick = onStartBatchClick
