local _, ns = ...

-- The hub's Settings page: Craft today's strategy. A row of presets, then a
-- list of dials. Core/Strategy/Settings.lua has the rules and the wording.
-- Split across the files in this folder's Manifest.xml, in load order.
local SettingsPage = {}
ns.SettingsPage = SettingsPage

-- Shared between the files in UI/Settings only.
SettingsPage.internal = {}
