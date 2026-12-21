local _, ns = ...

-- The overlay: laid over the profession window's crafting page, or its book
-- page, opened from a tab on the shared strip beside the window. On the book
-- page it ranks every profession from snapshots. Three tabs:
--   "Craft today": a short list of what to make and how many.
--   "All recipes": every learned recipe with the full numbers.
--   "Queue": the build queue, with shopping, banking and crafting.
-- Split across the files in this folder's Manifest.xml, in load order.
local Panel = {}
ns.Panel = Panel

-- Shared between the files in UI/Panel only. Other modules use Panel's
-- public functions.
local internal = {}
Panel.internal = internal

-- Above every child of the crafting page. Auctionator's cost text sits at a
-- fixed level of 520 (AuctionatorCraftingInfoProfessionsFrameTemplate), so
-- the overlay never goes below MIN_FRAME_LEVEL.
internal.FRAME_LEVEL_ABOVE_PAGE = 100
internal.MIN_FRAME_LEVEL = 530

internal.STATUS_COLORS = {
  profit = { 1, 1, 1 },
  thin = { 1, 0.6, 0.1 },
  loss = { 1, 0.25, 0.25 },
  unknown = { 0.5, 0.5, 0.5 },
}

internal.COOLDOWN_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
