local _, ns = ...

-- Queues and snapshots are saved per character: bags, bank, mailbox and
-- recipes are per character. Computed on each call, not cached at load.
function ns.CharKey()
  local blizzard = ns.Integrations.Blizzard
  return (blizzard.Name() or "?") .. "-" .. (blizzard.Realm() or "?")
end
local queueKey = ns.CharKey

-- This character's queue, or nil. A stored queue from another version, or
-- one with no items, is deleted.
function ns.GetQueue()
  local key = queueKey()
  local queue = MarginatorDB.queues[key]
  if not queue then
    return nil
  end
  if queue.version ~= ns.Queue.VERSION or not queue.items or #queue.items == 0 then
    MarginatorDB.queues[key] = nil
    return nil
  end
  return queue
end

-- Stores this character's queue. Nil, or a queue with no items, deletes it.
function ns.SetQueue(queue)
  if queue and #queue.items == 0 then
    queue = nil
  end
  MarginatorDB.queues[queueKey()] = queue
end

-- This character's craft log, newest first (Core/CraftLog.lua).
function ns.GetCraftLog()
  local key = ns.CharKey()
  local log = MarginatorDB.craftLogs[key]
  if not log then
    log = {}
    MarginatorDB.craftLogs[key] = log
  end
  return log
end

-- This character's auction log, oldest first (Core/AuctionLog.lua).
function ns.GetAuctionLog()
  local key = ns.CharKey()
  local log = MarginatorDB.auctionLogs[key]
  if not log or type(log.events) ~= "table" then
    log = { events = {} }
    MarginatorDB.auctionLogs[key] = log
  end
  return log
end
