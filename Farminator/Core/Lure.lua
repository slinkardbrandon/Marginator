local _, ns = ...

-- Fishing skill with the best lure the player could put on. Pure.
local Lure = {}
ns.Lure = Lure

-- The biggest bonus among lures in the bags that the player's base fishing
-- skill can use, or 0.
function Lure.Best(lures, bagCounts, baseFishing)
  local best = 0
  for itemID, lure in pairs(lures) do
    if (bagCounts[itemID] or 0) > 0 and lure.minSkill <= baseFishing and lure.bonus > best then
      best = lure.bonus
    end
  end
  return best
end

-- Effective fishing skill. skillModifier already holds the pole and any
-- active lure, so a bag lure only counts when none is active.
function Lure.Effective(player, lures)
  local fishing = player.skills.fishing
  local lure = 0
  if not player.lureActive then
    lure = Lure.Best(lures, player.bagCounts or {}, fishing)
  end
  return fishing + (player.skillModifier or 0) + lure
end
