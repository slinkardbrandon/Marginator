local _, ns = ...

-- Saves the open profession's recipes as this character's snapshot
-- (Core/Snapshot.lua), and reads snapshots back. Core creates ns.Snapshot;
-- these files add the parts that touch saved variables and the client.
local Snapshot = ns.Snapshot

-- This character's snapshots, created on first use.
function Snapshot.All()
  local all = MarginatorDB.snapshots
  local key = ns.CharKey()
  all[key] = all[key] or {}
  return all[key]
end
