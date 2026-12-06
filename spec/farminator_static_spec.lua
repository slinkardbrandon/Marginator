local helper = require("spec.helper")

-- Shape checks over the shipped Farminator data, so adding a zone, a water or
-- a time-limited fish fails here instead of silently in-game.
describe("Farminator static data", function()
  local static = helper.loadFarminatorStatic()

  local function sortedKeys(map)
    local keys = {}
    for key in pairs(map) do
      keys[#keys + 1] = key
    end
    table.sort(keys)
    return keys
  end

  it("gives every fishing zone a base skill and a zone entry", function()
    for _, uiMapID in ipairs(sortedKeys(static.FISH)) do
      assert(static.FISH_BASE[uiMapID], "FISH_BASE is missing zone " .. uiMapID)
      assert(static.ZONES[uiMapID], "ZONES is missing zone " .. uiMapID)
    end
  end)

  it("keeps each water's rows to at most one rest row and 100 percent", function()
    for _, uiMapID in ipairs(sortedKeys(static.FISH)) do
      for _, water in ipairs(static.FISH[uiMapID]) do
        local where = uiMapID .. " " .. tostring(water.name)
        assert(type(water.name) == "string", "water without a name in " .. uiMapID)
        assert(type(water.rows) == "table" and #water.rows > 0, "no rows in " .. where)
        local rest, named = 0, 0
        for _, row in ipairs(water.rows) do
          assert(row.itemID or row.name, "row with no itemID or name in " .. where)
          if row.pct == nil then
            rest = rest + 1
          else
            assert(type(row.pct) == "number" and row.pct >= 0, "bad pct in " .. where)
            named = named + row.pct
          end
        end
        assert(rest <= 1, "more than one row without pct in " .. where)
        assert(named <= 100 + 1e-9, "named rows pass 100 percent in " .. where)
      end
    end
  end)

  it("points every time-limited fish at a valid rule", function()
    for _, itemID in ipairs(sortedKeys(static.FISH_TIMES)) do
      local name = static.FISH_TIMES[itemID]
      local rule = static.FISH_BITE_RULES[name]
      assert(rule, "FISH_BITE_RULES has no rule " .. tostring(name) .. " for item " .. itemID)
      assert(rule.season == nil or rule.season == "winter" or rule.season == "summer",
        "bad season in rule " .. name)
      for _, period in ipairs(rule.periods or {}) do
        assert(period == 1 or period == 2 or period == 3 or period == 4, "bad period in rule " .. name)
      end
    end
  end)

  it("gives every herb and ore node an item and a skill", function()
    for _, kind in ipairs({ "HERBS", "ORES" }) do
      for _, nodeID in ipairs(sortedKeys(static[kind])) do
        local node = static[kind][nodeID]
        assert(type(node.itemID) == "number", kind .. " node " .. nodeID .. " has no itemID")
        assert(type(node.skill) == "number", kind .. " node " .. nodeID .. " has no skill")
      end
    end
  end)
end)
