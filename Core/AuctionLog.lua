local _, ns = ...

-- The auction log: posts, sales, cancels and expiries of crafted items, in
-- units, from the last 28 days. Pure: the log, the time and the crafted set
-- come in as arguments (docs/specs/2026-12-31-craft-today-strategies.md).
--
-- AuctionLog = { events = { Event, ... } }, in the order they were recorded.
-- Event = { at, kind, itemID, units, duration|nil, price|nil, deposit|nil,
--   gross|nil, cut|nil, mailed|nil, source }
--   kind is "post", "sale", "cancel" or "expire"; source is "live", "mail"
--   or "backport". Money is copper; duration is seconds.
local AuctionLog = {}
ns.AuctionLog = AuctionLog

AuctionLog.MAX_AGE = 28 * 86400
-- How far back a sale mail may match a live sale.
AuctionLog.MATCH_AGE = 30 * 86400

local DAY = 86400
-- A post with no duration counts as the shortest one.
local DEFAULT_DURATION = 7200

local KINDS = { post = true, sale = true, cancel = true, expire = true }
local CLOSES = { sale = true, cancel = true, expire = true }

local function wholeUnits(units)
  return type(units) == "number" and units >= 1 and units == math.floor(units)
end

-- Drops events older than MAX_AGE, in place.
function AuctionLog.Prune(log, now)
  local events = log.events
  for index = #events, 1, -1 do
    if now - events[index].at > AuctionLog.MAX_AGE then
      table.remove(events, index)
    end
  end
end

-- Appends `event` when its item is crafted, its units are whole and at least
-- 1, and its kind is known; then prunes. True when recorded.
function AuctionLog.Record(log, event, now, crafted)
  if type(event) ~= "table" or not (crafted and crafted[event.itemID]) or not wholeUnits(event.units)
    or not KINDS[event.kind] or type(event.at) ~= "number" then
    return false
  end
  local events = log.events
  events[#events + 1] = event
  AuctionLog.Prune(log, now)
  return true
end

-- `whole` split over `units` of `total`, rounded down. Nil stays nil.
local function share(whole, units, total)
  if type(whole) ~= "number" then
    return nil
  end
  return math.floor(whole * units / total)
end

local function addMoney(current, amount)
  if amount == nil then
    return current
  end
  return (current or 0) + amount
end

-- mail = { itemID, units, gross, cut, at }. Fills money on this item's live
-- sales that no mail has matched yet, oldest first, and records any units
-- left over as a mail sale. Returns the number of units recorded as new.
function AuctionLog.RecordMailSale(log, mail, now, crafted)
  if type(mail) ~= "table" or not (crafted and crafted[mail.itemID]) or not wholeUnits(mail.units) then
    return 0
  end
  local total = mail.units
  local left = total
  local grossLeft, cutLeft = mail.gross, mail.cut
  local oldest = now - AuctionLog.MATCH_AGE
  for _, event in ipairs(log.events) do
    if left == 0 then
      break
    end
    if event.kind == "sale" and event.source == "live" and event.itemID == mail.itemID and event.at >= oldest then
      local unmatched = event.units - (event.mailed or 0)
      if unmatched > 0 then
        local take = math.min(unmatched, left)
        left = left - take
        local gross, cut
        if left == 0 then
          -- The last match takes the remainder, so the mail's money all lands.
          gross, cut = grossLeft, cutLeft
        else
          gross, cut = share(mail.gross, take, total), share(mail.cut, take, total)
        end
        event.mailed = (event.mailed or 0) + take
        event.gross = addMoney(event.gross, gross)
        event.cut = addMoney(event.cut, cut)
        grossLeft = gross and grossLeft and grossLeft - gross
        cutLeft = cut and cutLeft and cutLeft - cut
      end
    end
  end
  if left == 0 then
    return 0
  end
  local price
  if type(grossLeft) == "number" then
    price = math.floor(grossLeft / left)
  end
  local recorded = AuctionLog.Record(log, {
    at = mail.at or now,
    kind = "sale",
    itemID = mail.itemID,
    units = left,
    price = price,
    gross = grossLeft,
    cut = cutLeft,
    source = "mail",
  }, now, crafted)
  return recorded and left or 0
end

-- The item's events replayed into lots, oldest first:
-- { at, units, remaining, price, endAt }. A close takes units from the
-- oldest lot with any left, whatever its time: mail times are day
-- resolution and can land before the post.
function AuctionLog.Lots(log, itemID)
  local lots = {}
  local first = 1
  for _, event in ipairs(log.events) do
    if event.itemID == itemID then
      if event.kind == "post" then
        lots[#lots + 1] = {
          at = event.at,
          units = event.units,
          remaining = event.units,
          price = event.price,
          endAt = event.at + (event.duration or DEFAULT_DURATION),
        }
      elseif CLOSES[event.kind] then
        local units = event.units
        while units > 0 and lots[first] do
          local lot = lots[first]
          if lot.remaining > 0 then
            local take = math.min(lot.remaining, units)
            lot.remaining = lot.remaining - take
            units = units - take
            if lot.remaining == 0 then
              lot.endAt = math.min(lot.endAt, math.max(event.at, lot.at))
            end
          end
          if lot.remaining == 0 then
            first = first + 1
          end
        end
        -- Units with no open lot left are dropped from the lot math.
      end
    end
  end
  return lots
end

-- Hours in the union of the lots' [at, endAt], clipped to [from, to].
local function hoursOf(lots, from, to)
  local spans = {}
  for _, lot in ipairs(lots) do
    local start, stop = math.max(lot.at, from), math.min(lot.endAt, to)
    if stop > start then
      spans[#spans + 1] = { start, stop }
    end
  end
  table.sort(spans, function(a, b) return a[1] < b[1] end)
  local seconds, reach = 0, nil
  for _, span in ipairs(spans) do
    local start, stop = span[1], span[2]
    if reach and start < reach then
      start = reach
    end
    if stop > start then
      seconds = seconds + stop - start
      reach = stop
    end
  end
  return seconds / 3600
end

-- Clock hours in [from, to] with at least one unit of the item up.
function AuctionLog.HoursListed(log, itemID, from, to)
  return hoursOf(AuctionLog.Lots(log, itemID), from, to)
end

local function count(log, itemID, from, to, lots)
  local summary = {
    posted = 0, posts = 0, sold = 0, cancelled = 0, expired = 0, churned = 0,
    deposits = 0, depositUnits = 0, gross = 0, cut = 0,
  }
  for _, event in ipairs(log.events) do
    if event.itemID == itemID and event.at >= from and event.at < to then
      local kind = event.kind
      if kind == "post" then
        summary.posted = summary.posted + event.units
        summary.posts = summary.posts + 1
        if type(event.deposit) == "number" then
          summary.deposits = summary.deposits + event.deposit
          summary.depositUnits = summary.depositUnits + event.units
        end
      elseif kind == "sale" then
        summary.sold = summary.sold + event.units
        summary.gross = summary.gross + (event.gross or 0)
        summary.cut = summary.cut + (event.cut or 0)
      elseif kind == "cancel" then
        summary.cancelled = summary.cancelled + event.units
      elseif kind == "expire" then
        summary.expired = summary.expired + event.units
      end
    end
  end
  summary.churned = summary.cancelled + summary.expired
  summary.hoursListed = hoursOf(lots, from, to)
  return summary
end

-- The item's events with from <= at < to, counted:
-- { posted, posts, sold, cancelled, expired, churned, deposits,
--   depositUnits, gross, cut, hoursListed }.
function AuctionLog.Summary(log, itemID, from, to)
  return count(log, itemID, from, to, AuctionLog.Lots(log, itemID))
end

-- `days` rolling 24h buckets, newest first. Bucket `age = k` covers
-- [now - (k + 1) * 86400, now - k * 86400).
-- { age, sold, hours, posted, posts, churned, deposits, depositUnits }.
function AuctionLog.Daily(log, itemID, now, days)
  local lots = AuctionLog.Lots(log, itemID)
  local buckets = {}
  for age = 0, days - 1 do
    local summary = count(log, itemID, now - (age + 1) * DAY, now - age * DAY, lots)
    buckets[#buckets + 1] = {
      age = age,
      sold = summary.sold,
      hours = summary.hoursListed,
      posted = summary.posted,
      posts = summary.posts,
      churned = summary.churned,
      deposits = summary.deposits,
      depositUnits = summary.depositUnits,
    }
  end
  return buckets
end

-- { [outputItemID] = true } for every recipe that makes an item.
function AuctionLog.Crafted(recipes)
  local set = {}
  for _, recipe in ipairs(recipes or {}) do
    if type(recipe.outputItemID) == "number" then
      set[recipe.outputItemID] = true
    end
  end
  return set
end

-- The live sales between two OwnedAuctions() lists, keyed by auctionID:
-- { { itemID, units }, ... }. Only an auction in both lists can sell: a
-- smaller count is a partial fill, and status 0 to 1 sold what was left. A
-- pending cancel never counts; nor does a first snapshot (`before` nil).
function AuctionLog.DiffOwned(before, after, pendingCancels)
  local sales = {}
  if not before then
    return sales
  end
  pendingCancels = pendingCancels or {}
  local byID = {}
  for _, auction in ipairs(before) do
    if auction.auctionID ~= nil then
      byID[auction.auctionID] = auction
    end
  end
  for _, auction in ipairs(after or {}) do
    local was = byID[auction.auctionID]
    if was and not pendingCancels[auction.auctionID] and was.status == 0 then
      local units
      if auction.status == 1 then
        units = was.units
      elseif auction.status == 0 and auction.units < was.units then
        units = was.units - auction.units
      end
      if units and units > 0 then
        sales[#sales + 1] = { itemID = auction.itemID, units = units }
      end
    end
  end
  return sales
end
