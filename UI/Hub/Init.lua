local _, ns = ...

-- The hub: Marginator's own window. A rail on the left picks what it shows,
-- tabs run along the top, and UI/Panel/ and UI/QueueView/ draw the content.
-- Blizzard's profession window stays open behind it, held off screen.
-- Core/Hub.lua creates ns.Hub and holds the rules; the files in this
-- folder's Manifest.xml add the frames, in load order.
local Hub = ns.Hub

-- Shared between the files in UI/Hub only.
Hub.internal = {}

-- This session only. Saved settings are in MarginatorDB.hub.
Hub.state = {
  entry = { kind = "all" },
  -- The tab on screen for the all and profession entries.
  tab = "picks",
  -- The player switched to Blizzard's window.
  preferBlizzard = false,
  -- Between AUCTION_HOUSE_SHOW and AUCTION_HOUSE_CLOSED.
  atAuctionHouse = false,
  -- The open profession the hub last landed on.
  lastProfessionID = nil,
  -- The player closed the hub.
  dismissed = false,
  -- The last profession seen open, kept after it closes.
  recentProfessionID = nil,
  -- Where the player closed the hub, for Hub.Land. Nil once it is back up.
  closed = nil,
  -- The recipe open in the right pane, or nil (Pane.lua).
  pane = nil,
  -- The title bar's search box and "Can make now" toggle (Search.lua).
  search = { text = "", canMakeOnly = false },
}

-- From just before combat lockdown starts until it ends.
Hub.internal.inCombat = false
