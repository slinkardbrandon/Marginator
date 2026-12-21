local _, ns = ...

-- The build queue's state and actions, shared by every place that shows it:
-- the overlay's Queue tab and the tracker. Each of those is a QueueView
-- registered here; this folder owns no frames of its own.
-- Split across the files in this folder's Manifest.xml, in load order.
local Batch = {}
ns.Batch = Batch

-- Shared between the files in UI/Batch only.
Batch.internal = {}

-- Mutable state, shared between the files in UI/Batch only.
Batch.state = {
  -- QueueView instances, in registration order.
  views = {},
  -- Read once at Init. Changing it needs a /reload.
  fontSize = nil,
  -- The stack started by the last Craft click or key press, and its ticker.
  countdown = nil,
  countdownName = nil,
  countdownTicker = nil,
  idleTicks = 0,
}
