local _, ns = ...

-- Records the auction log (Core/AuctionLog.lua): posts from secure hooks,
-- live sales and cancels from owned-auction updates at the auction house, and
-- sale and expired mail when looted. Only items a known recipe makes.
-- Unverified in-game: docs/specs/2026-12-31-craft-today-strategies.md.
local Main = ns.Main
local handlers = Main.handlers
local blizzard = ns.Integrations.Blizzard

-- How long a post waits for the game to confirm it, and then for its deposit.
local CONFIRM_WINDOW = 5
-- How long a cancel waits for the auction to leave the owned list.
local CANCEL_WINDOW = 30
local MAIL_DAYS = 30
local DAY = 86400

local AuctionEvents = {}
ns.AuctionEvents = AuctionEvents

local crafted = {}
local nameToID = {}
-- Posts hooked and not yet confirmed, oldest first.
local pendingPosts = {}
-- { event|nil, money, t } for the last confirmed post whose deposit has not
-- left the player's gold yet, or nil. No event for an item nobody crafts.
local awaitingDeposit
-- [auctionID] = true for auctions the player just asked to cancel.
local pendingCancels = {}
-- AuctionLog.TrackOwned's memory of this auction house visit.
local track = {}
local settling = false
-- Mail keys already handled this visit, so a mail looted again counts once.
local handledMail = {}
local hooked = false

local function log()
  return ns.GetAuctionLog()
end

local function record(event)
  return ns.AuctionLog.Record(log(), event, time(), crafted)
end

local function buildNames()
  nameToID = {}
  for itemID in pairs(crafted) do
    local name = blizzard.ItemName(itemID)
    if type(name) == "string" then
      nameToID[name] = itemID
    end
  end
end

-- The crafted set from every saved snapshot, not just the open window.
function ns.RebuildCraftedSet()
  local recipes = ns.Snapshot.Merge(ns.Snapshot.All())
  crafted = ns.AuctionLog.Crafted(recipes)
  buildNames()
end

-- An item ID from a mail's item name, rebuilding the names once on a miss:
-- the client may not have had the name loaded last time.
local function itemIDFor(name)
  if type(name) ~= "string" then
    return nil
  end
  if not nameToID[name] then
    buildNames()
  end
  return nameToID[name]
end

local function dropStalePosts(now)
  for index = #pendingPosts, 1, -1 do
    if now - pendingPosts[index].t > CONFIRM_WINDOW then
      table.remove(pendingPosts, index)
    end
  end
end

-- Every post is queued, crafted or not, so another item's confirmation
-- never lands on a crafted post; only crafted ones are recorded.
local function onPost(itemID, units, duration, unitPrice, isItem, isConfirm)
  local now = GetTime()
  dropStalePosts(now)
  local pending = {
    itemID = itemID, units = units, duration = duration, price = unitPrice, isItem = isItem,
    money = blizzard.Money(), t = now, crafted = crafted[itemID] == true,
  }
  -- A confirm finishes a post the game held back, so it takes that post's
  -- place, with the money and time from now.
  if isConfirm then
    for index, other in ipairs(pendingPosts) do
      if other.itemID == itemID and other.units == units and other.isItem == isItem then
        pending.shared = other.shared
        pendingPosts[index] = pending
        return
      end
    end
  end
  -- Two posts in flight share one money drop, so neither gets a deposit.
  if awaitingDeposit then
    pending.shared = now - awaitingDeposit.t <= CONFIRM_WINDOW
    awaitingDeposit = nil
  end
  if #pendingPosts > 0 then
    pending.shared = true
    for _, other in ipairs(pendingPosts) do
      other.shared = true
    end
  end
  pendingPosts[#pendingPosts + 1] = pending
end

-- Records the oldest pending post `accept` agrees to, then asks for the
-- owned list so the snapshot knows the new auction IDs.
local function confirmPost(accept)
  dropStalePosts(GetTime())
  for index, pending in ipairs(pendingPosts) do
    if accept(pending) then
      table.remove(pendingPosts, index)
      local deposit
      local money = blizzard.Money()
      local measurable = not pending.shared and type(pending.money) == "number" and type(money) == "number"
      if measurable and pending.money > money then
        deposit = pending.money - money
      end
      local event
      if pending.crafted then
        event = {
          at = time(), kind = "post", itemID = pending.itemID, units = pending.units,
          duration = pending.duration, price = pending.price, deposit = deposit, source = "live",
        }
        record(event)
        blizzard.QueryOwned()
      end
      if measurable and not deposit then
        awaitingDeposit = { event = event, money = pending.money, t = GetTime() }
      end
      return
    end
  end
end

-- From PLAYER_MONEY: the gold usually leaves after the post is confirmed.
function AuctionEvents.OnMoney()
  local waiting = awaitingDeposit
  if not waiting then
    return
  end
  awaitingDeposit = nil
  local money = blizzard.Money()
  if waiting.event and GetTime() - waiting.t <= CONFIRM_WINDOW and type(money) == "number"
    and waiting.money > money then
    waiting.event.deposit = waiting.money - money
  end
end

-- A multi-unit PostItem makes one auction per unit and finishes on
-- AUCTION_MULTISELL_UPDATE instead (TSM AuctionHouseWrapper.lua).
function handlers.AUCTION_HOUSE_AUCTION_CREATED()
  confirmPost(function(pending)
    return not (pending.isItem and pending.units > 1)
  end)
end

function handlers.AUCTION_MULTISELL_UPDATE(created, total)
  if type(created) ~= "number" or type(total) ~= "number" then
    return
  end
  if created < total then
    -- Still going: a long multisell keeps its post from going stale.
    for _, pending in ipairs(pendingPosts) do
      if pending.isItem and pending.units == total then
        pending.t = GetTime()
        break
      end
    end
    return
  end
  confirmPost(function(pending)
    return pending.isItem and pending.units > 1
  end)
end

local function onCancel(auctionID)
  ns.Debug.Log("auction log: cancel asked for", tostring(auctionID))
  if auctionID == nil then
    return
  end
  pendingCancels[auctionID] = true
  C_Timer.After(CANCEL_WINDOW, function()
    pendingCancels[auctionID] = nil
  end)
end

-- Fires for a cancel and also when an auction sells. The owned list shows
-- which.
function handlers.AUCTION_CANCELED(auctionID)
  ns.Debug.Log("auction log: AUCTION_CANCELED", tostring(auctionID))
  if ns.Hub.state.atAuctionHouse then
    blizzard.QueryOwned()
  end
end

-- The price each of the oldest lot of the item with units left, or nil.
local function lotPrice(itemID)
  for _, lot in ipairs(ns.AuctionLog.Lots(log(), itemID)) do
    if lot.remaining > 0 then
      return lot.price
    end
  end
end

-- Away from the auction house the game may answer with an empty list,
-- which would look like everything vanished.
function handlers.OWNED_AUCTIONS_UPDATED()
  if not ns.Hub.state.atAuctionHouse then
    return
  end
  local changes, waiting = ns.AuctionLog.TrackOwned(track, blizzard.OwnedAuctions(), GetTime(), pendingCancels)
  for _, change in ipairs(changes) do
    local isSale = change.kind == "sale"
    ns.Debug.Log("auction log:", change.kind, change.itemID, "x" .. change.units)
    record({
      at = time(), kind = change.kind, itemID = change.itemID, units = change.units,
      price = isSale and lotPrice(change.itemID) or nil, source = "live",
    })
  end
  if waiting and not settling then
    settling = true
    C_Timer.After(ns.AuctionLog.GONE_CONFIRM + 1, function()
      settling = false
      if ns.Hub.state.atAuctionHouse then
        blizzard.QueryOwned()
      end
    end)
  end
end

local function mailTime(daysLeft)
  local now = time()
  if type(daysLeft) ~= "number" then
    return now
  end
  -- A fresh mail can show a little over 30 days left.
  return now + math.min(0, math.floor((daysLeft - MAIL_DAYS) * DAY))
end

-- A slow mail is looted again until it goes, and its money and days left can
-- change meanwhile. The inbox count only drops once it is gone, so the same
-- count at the same index is the same mail.
local function mailKey(index, header, invoice)
  local shown, total = blizzard.MailCount()
  return table.concat({
    tostring(index), tostring(shown), tostring(total), tostring(header.subject),
    tostring(invoice and invoice.gross), tostring(invoice and invoice.units),
  }, "|")
end

local function onMailLoot(index)
  local header = blizzard.Header(index)
  if not header then
    ns.Debug.Log("auction log: no mail header after loot", tostring(index))
    return
  end
  local invoice = blizzard.Invoice(index)
  local key = mailKey(index, header, invoice)
  if handledMail[key] then
    return
  end
  local at = mailTime(header.daysLeft)
  if invoice and invoice.type == "seller" then
    handledMail[key] = true
    local itemID = itemIDFor(invoice.itemName)
    if itemID and invoice.units then
      ns.AuctionLog.RecordMailSale(log(), {
        itemID = itemID, units = invoice.units, gross = invoice.gross, cut = invoice.cut, at = at,
      }, time(), crafted)
    elseif itemID then
      ns.Debug.Log("auction log: sale mail with no unit count", tostring(invoice.itemName))
    end
    return
  end
  local expired = blizzard.ExpiredSubject()
  if expired and header.subject and header.subject:find(expired, 1, true) then
    handledMail[key] = true
    local attachment = blizzard.Attachment(index)
    if not attachment then
      ns.Debug.Log("auction log: expired mail with no attachment after loot", tostring(index))
      return
    end
    record({ at = at, kind = "expire", itemID = attachment.itemID, units = attachment.units, source = "mail" })
  end
end

function handlers.MAIL_SHOW()
  handledMail = {}
end

-- From ADDON_LOADED, after saved variables exist.
function AuctionEvents.OnAddonLoaded()
  ns.AuctionLog.Prune(ns.GetAuctionLog(), time())
  ns.RebuildCraftedSet()
  if hooked then
    return
  end
  hooked = true
  blizzard.HookPosts(onPost)
  blizzard.HookCancel(onCancel)
  blizzard.HookMailLoot(onMailLoot)
end

-- From AUCTION_HOUSE_SHOW: a new visit starts with no list to compare to.
function AuctionEvents.OnAuctionHouseShow()
  track = {}
  blizzard.QueryOwned()
end
