local _, ns = ...

-- Craft today's strategy engine: demand, quantity, time cost, net gold,
-- rank. A strategy is the engine run with one table of dials; a preset is a
-- named one (Presets.lua). Pure: everything arrives through ctx.
-- See docs/specs/2026-12-31-craft-today-strategies.md.
--
-- ctx adds to the Picks context:
--   strategy     = Strategy.Resolve(saved) result, or nil for Classic
--   getCastTime  = function(recipeID) -> milliseconds|nil
-- A dial set directly on ctx (ctx.maxPicks, ctx.marketShare, ...) wins over
-- the strategy's.
local Strategy = {}
ns.Strategy = Strategy

-- One dial: ctx first, then the strategy, then Classic.
function Strategy.Dial(ctx, name)
  local value = ctx and ctx[name]
  if value ~= nil then
    return value
  end
  value = ctx and ctx.strategy and ctx.strategy[name]
  if value ~= nil then
    return value
  end
  return Strategy.PRESETS.classic[name]
end

-- Every dial, resolved as Dial does. A new table each call.
function Strategy.Dials(ctx)
  local dials = {}
  for name in pairs(Strategy.PRESETS.classic) do
    dials[name] = Strategy.Dial(ctx, name)
  end
  return dials
end
