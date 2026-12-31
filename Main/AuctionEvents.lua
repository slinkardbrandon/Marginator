local _, ns = ...

-- Records the auction log (Core/AuctionLog.lua): posts and cancels from
-- secure hooks, live sales from owned-auction updates at the auction house,
-- and sale and expired mail when looted. Only items a known recipe makes.
-- Unverified in-game: docs/specs/2026-12-31-craft-today-strategies.md.
local Main = ns.Main
local handlers = Main.handlers
local blizzard = ns.Integrations.Blizzard

-- How long a post or a cancel waits for the game to confirm it.
local CONFIRM_WINDOW = 5
local MAIL_DAYS = 30
-- Loot hooks this close together on one mail key are the same mail.
local MAIL_REPEAT = 0.5
local DAY = 86400

local AuctionEvents = {}
ns.AuctionEvents = AuctionEvents

local crafted = {}
local nameToID = {}
-- Posts hooked and not yet confirmed, oldest first.
local pendingPosts = {}
-- [auctionID] = { itemID, units, t } for cancels not yet confirmed; units
-- is nil when the auction was not in the last snapshot.
local pendingCancels = {}
-- The last OwnedAuctions() list since the auction house opened, or nil.
local lastOwned
-- When each mail key was last handled, so two loot hooks on one mail count
-- it once. A looted mail is deleted and the next one moves up to its index,
-- so a key only blocks for a moment: identical mails stay countable.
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
      if not pending.crafted then
        return
      end
      local deposit
      local money = blizzard.Money()
      if not pending.shared and type(pending.money) == "number" and type(money) == "number"
        and pending.money - money > 0 then
        deposit = pending.money - money
      end
      record({
        at = time(), kind = "post", itemID = pending.itemID, units = pending.units,
        duration = pending.duration, price = pending.price, deposit = deposit, source = "live",
      })
      blizzard.QueryOwned()
      return
    end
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

local function findOwned(auctionID)
  for _, auction in ipairs(lastOwned or {}) do
    if auction.auctionID == auctionID then
      return auction
    end
  end
end

local function onCancel(auctionID)
  if auctionID == nil then
    return
  end
  local auction = findOwned(auctionID)
  local pending = { t = GetTime() }
  if auction then
    pending.itemID, pending.units = auction.itemID, auction.units
  else
    ns.Debug.Log("auction log: cancelled auction not in the owned list", tostring(auctionID))
  end
  pendingCancels[auctionID] = pending
  C_Timer.After(CONFIRM_WINDOW, function()
    if pendingCancels[auctionID] == pending then
      pendingCancels[auctionID] = nil
    end
  end)
end

-- The oldest cancel still waiting, for an event that names no auction.
local function oldestCancel()
  local foundID, found
  for auctionID, pending in pairs(pendingCancels) do
    if not found or pending.t < found.t then
      foundID, found = auctionID, pending
    end
  end
  return foundID, found
end

-- Fires for a cancel and also when an auction sells, so only a pending
-- cancel counts. TSM sees a cancel's event carry auction ID 0.
function handlers.AUCTION_CANCELED(auctionID)
  local pending = auctionID ~= nil and pendingCancels[auctionID]
  if not pending and (auctionID == nil or auctionID == 0) then
    auctionID, pending = oldestCancel()
  end
  if not pending then
    -- An auction sold: the owned list will show it.
    if ns.Hub.state.atAuctionHouse then
      blizzard.QueryOwned()
    end
    return
  end
  pendingCancels[auctionID] = nil
  if GetTime() - pending.t > CONFIRM_WINDOW or not pending.units then
    return
  end
  record({ at = time(), kind = "cancel", itemID = pending.itemID, units = pending.units, source = "live" })
  blizzard.QueryOwned()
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
  local owned = blizzard.OwnedAuctions()
  local cancelIDs = {}
  for auctionID in pairs(pendingCancels) do
    cancelIDs[auctionID] = true
  end
  local now = time()
  for _, sale in ipairs(ns.AuctionLog.DiffOwned(lastOwned, owned, cancelIDs)) do
    record({
      at = now, kind = "sale", itemID = sale.itemID, units = sale.units, price = lotPrice(sale.itemID),
      source = "live",
    })
  end
  lastOwned = owned
end

local function mailTime(daysLeft)
  local now = time()
  if type(daysLeft) ~= "number" then
    return now
  end
  return now + math.floor((daysLeft - MAIL_DAYS) * DAY)
end

local function onMailLoot(index)
  local header = blizzard.Header(index)
  if not header then
    ns.Debug.Log("auction log: no mail header after loot", tostring(index))
    return
  end
  local key = tostring(header.subject) .. tostring(header.money) .. tostring(header.daysLeft) .. tostring(index)
  local seen = handledMail[key]
  if seen and GetTime() - seen < MAIL_REPEAT then
    return
  end
  local at = mailTime(header.daysLeft)
  local invoice = blizzard.Invoice(index)
  if invoice and invoice.type == "seller" then
    handledMail[key] = GetTime()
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
    handledMail[key] = GetTime()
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

-- From AUCTION_HOUSE_SHOW: a new visit starts with no snapshot.
function AuctionEvents.OnAuctionHouseShow()
  lastOwned = nil
  blizzard.QueryOwned()
end
