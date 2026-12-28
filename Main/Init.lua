local _, ns = ...

-- Saved variables, events and slash commands. Split across the files in
-- this folder's Manifest.xml, in load order.
local Main = {
  -- Blizzard's profession UI has loaded (Handlers.lua).
  uiReady = false,
  -- One handler per event, so no event falls through to another's work.
  handlers = {},
}
ns.Main = Main

-- Cooldown groups and lengths: the generated table with hand corrections.
-- The Static files load before this one.
ns.cooldowns = ns.Cooldown.Merge(ns.COOLDOWNS, ns.COOLDOWN_OVERRIDES)

-- "Craft today" edits for this session only. Never saved, so /reload or
-- logout clears them. ns.Refresh hands these same tables to Picks.Select.
ns.pickEdits = {
  dismissed = {}, -- [recipeID] = true
  overrides = {}, -- [recipeID] = integer 1..999
}
