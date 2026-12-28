local _, ns = ...

-- The recipe views in the hub's content area:
--   "Craft today": a short list of what to make and how many.
--   "All recipes": every learned recipe with the full numbers.
--   "Learn": recipes not learned yet.
--   "Queue": the build queue, with shopping, banking and crafting.
-- They rank the open profession, or every profession from snapshots. The
-- window, its tabs and what is selected belong to UI/Hub/.
-- Split across the files in this folder's Manifest.xml, in load order.
local Panel = {}
ns.Panel = Panel

-- Shared between the files in UI/Panel only. Other modules use Panel's
-- public functions.
local internal = {}
Panel.internal = internal

internal.STATUS_COLORS = {
  profit = { 1, 1, 1 },
  thin = { 1, 0.6, 0.1 },
  loss = { 1, 0.25, 0.25 },
  unknown = { 0.5, 0.5, 0.5 },
}

internal.COOLDOWN_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
