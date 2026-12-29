local _, ns = ...

-- Which crafts can still raise the profession's skill. Pure.
local SkillUp = {}
ns.SkillUp = SkillUp

-- The client's relativeDifficulty -> a level that sorts best first:
-- 0 orange -> 3, 1 yellow -> 2, 2 green -> 1. 3 (grey) never gives a point.
local LEVELS = { [0] = 3, [1] = 2, [2] = 1 }

-- 3 always gives a point, 2 often, 1 rarely, nil when it cannot or the client
-- did not say. Nothing gives one at the profession's current cap.
function SkillUp.Level(difficulty, rank, maxRank)
  if rank and maxRank and maxRank > 0 and rank >= maxRank then
    return nil
  end
  return difficulty and LEVELS[difficulty]
end

-- True when any result's recipe can give a point.
function SkillUp.Any(results)
  for _, result in ipairs(results or {}) do
    if result.recipe.skillUp then
      return true
    end
  end
  return false
end
