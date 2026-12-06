local _, ns = ...

-- GatherMate2 adapter: node counts per zone. Optional addon; nil when it is
-- missing or errors.
local Nodes = {}
ns.Nodes = Nodes

local NODE_TYPES = { herb = "Herb Gathering", ore = "Mining" }

function Nodes.Available()
  return type(GatherMate2) == "table" and type(GatherMate2.GetNodesForZone) == "function"
end

-- { [nodeID] = count } for kind "herb" or "ore", or nil.
function Nodes.Count(uiMapID, kind)
  local nodeType = NODE_TYPES[kind]
  if not nodeType or not Nodes.Available() then
    return nil
  end
  local ok, counts = pcall(function()
    local result = {}
    -- The third argument ignores the player's GatherMate display filters.
    for _, nodeID in GatherMate2:GetNodesForZone(uiMapID, nodeType, true) do
      result[nodeID] = (result[nodeID] or 0) + 1
    end
    return result
  end)
  if ok then
    return counts
  end
  return nil
end
