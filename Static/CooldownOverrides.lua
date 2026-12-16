local _, ns = ...

-- Hand-written corrections to Static/Cooldowns.lua, for when the client
-- tables are wrong for Forever. Keyed by recipe spell ID. An entry replaces
-- the generated one; false removes it. Use a "c-<name>" group to join
-- recipes the client keeps apart.
ns.COOLDOWN_OVERRIDES = {
  -- [11480] = { group = "c-gold", seconds = 3600 },  -- example only
}
