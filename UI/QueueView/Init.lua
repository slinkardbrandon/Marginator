local _, ns = ...

-- The build queue's rows and errand lines. One instance per host: the
-- overlay's Queue tab (full) and the tracker (compact). Each instance owns
-- its frame, list and part signature; Batch owns the queue's state.
-- Split across the files in this folder's Manifest.xml, in load order.
local QueueView = {}
ns.QueueView = QueueView

-- Shared between the files in UI/QueueView only.
local internal = {}
QueueView.internal = internal

-- An instance's methods. Each file in this folder adds its own.
local View = {}
View.__index = View
internal.View = View
