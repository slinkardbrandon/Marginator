local helper = require("spec.helper")

local EPSILON = 1e-9

local function byID(list)
  local map = {}
  for _, zone in ipairs(list) do
    map[zone.uiMapID] = zone
  end
  return map
end

local function gatherRow(zone, name)
  for _, row in ipairs(zone.gather) do
    if row.name == name then
      return row
    end
  end
end

describe("Farminator Zones", function()
  local Zones

  before_each(function()
    Zones = helper.loadFarminator().Zones
  end)

  describe("LevelColor", function()
    it("matches the first rule that fits", function()
      assert.are.equal("red", Zones.LevelColor(48, 55, 41))
      assert.are.equal("orange", Zones.LevelColor(44, 50, 41))
      assert.are.equal("yellow", Zones.LevelColor(40, 45, 41))
      assert.are.equal("green", Zones.LevelColor(30, 40, 41))
      assert.are.equal("grey", Zones.LevelColor(10, 20, 41))
    end)
  end)

  describe("Build", function()
    it("lists a herb at the player's skill and hides one above it", function()
      local ctx = helper.farmCtx({
        nodes = { [1448] = { herb = { [418] = 30, [431] = 4 } } },
        prices = { [8831] = 900, [13468] = 50000 },
      })
      local felwood = byID(Zones.Build(ctx))[1448]
      assert.are.equal(1, #felwood.gather)
      local lotus = felwood.gather[1]
      assert.are.equal("herb", lotus.kind)
      assert.are.equal("Purple Lotus", lotus.name)
      assert.are.equal(8831, lotus.itemID)
      assert.are.equal(30, lotus.nodes)
      assert.are.equal(900, lotus.price)
      assert.are.equal(27000, lotus.value)
    end)

    it("sums node count times price into gather value", function()
      local ctx = helper.farmCtx({
        nodes = { [1448] = { herb = { [418] = 30, [419] = 20 } } },
        prices = { [8831] = 900, [8838] = 500 },
      })
      assert.are.equal(37000, byID(Zones.Build(ctx))[1448].gatherValue)
    end)

    it("shows an unpriced herb as unknown and adds 0", function()
      local ctx = helper.farmCtx({
        nodes = { [1448] = { herb = { [418] = 30, [419] = 20 } } },
        prices = { [8831] = 900 },
      })
      local felwood = byID(Zones.Build(ctx))[1448]
      local sungrass = gatherRow(felwood, "Sungrass")
      assert.is_nil(sungrass.price)
      assert.are.equal(0, sungrass.value)
      assert.are.equal(27000, felwood.gatherValue)
    end)

    it("needs the matching profession for herb and ore rows", function()
      local nodes = { [1448] = { herb = { [418] = 30 }, ore = { [210] = 10 } } }
      local prices = { [8831] = 900, [7911] = 300 }

      local herbsOnly = byID(Zones.Build(helper.farmCtx({ nodes = nodes, prices = prices })))[1448]
      assert.are.equal(1, #herbsOnly.gather)
      assert.are.equal("herb", herbsOnly.gather[1].kind)

      local asked = {}
      local mining = helper.farmCtx({ skills = { mining = 250 }, prices = prices })
      mining.nodeCounts = function(uiMapID, kind)
        asked[#asked + 1] = kind
        local zone = nodes[uiMapID]
        return zone and zone[kind]
      end
      local felwood = byID(Zones.Build(mining))[1448]
      assert.are.equal(1, #felwood.gather)
      local ore = felwood.gather[1]
      assert.are.equal("ore", ore.kind)
      assert.are.equal(10, ore.nodes)
      assert.are.equal(3000, ore.value)
      assert.are.equal(3000, felwood.gatherValue)
      for _, kind in ipairs(asked) do
        assert.are.equal("ore", kind)
      end
    end)

    it("returns fish rows only when the player has fishing", function()
      local fish = { [1444] = { { name = "Open water", rows = { { itemID = 1, pct = 40 }, { itemID = 2 } } } } }
      local fishBase = { [1444] = 205 }

      local fisher = byID(Zones.Build(helper.farmCtx({ fish = fish, fishBase = fishBase })))
      assert.is_table(fisher[1444].fishing)

      local nonFisher = byID(Zones.Build(helper.farmCtx({
        skills = { herbalism = 250 }, fish = fish, fishBase = fishBase,
      })))
      assert.is_nil(nonFisher[1444])
    end)

    it("applies the best bag lure to the catch chance", function()
      local fish = { [1448] = { { name = "Open water", rows = { { itemID = 1, pct = 50 }, { itemID = 2 } } } } }
      local fishBase = { [1448] = 330 }

      local lured = byID(Zones.Build(helper.farmCtx({
        fish = fish, fishBase = fishBase, bagCounts = { [6533] = 1 },
      })))[1448].fishing
      assert.are.equal(365, lured.effective)
      assert.near(0.40, lured.chance, EPSILON)
      assert.is_true(lured.canFish)

      local bare = byID(Zones.Build(helper.farmCtx({ fish = fish, fishBase = fishBase })))[1448]
      assert.are.equal(0, bare.fishing.chance)
      assert.is_false(bare.fishing.canFish)
      assert.are.equal(326, bare.fishing.need)
      assert.are.equal(330, bare.fishing.base)
      assert.are.equal(0, bare.fishValue)
      assert.are.equal(1, #bare.fishing.waters)
    end)

    it("keeps a zone with only an unfishable water and drops an empty one", function()
      local ctx = helper.farmCtx({
        fish = { [1448] = { { name = "Open water", rows = { { itemID = 1 } } } } },
        fishBase = { [1448] = 330 },
      })
      local zones = byID(Zones.Build(ctx))
      assert.is_table(zones[1448])
      assert.is_false(zones[1448].fishing.canFish)
      assert.is_nil(zones[1444])
    end)

    it("still returns fish zones when node counts are unavailable", function()
      local ctx = helper.farmCtx({
        nodeCounts = function() return nil end,
        fish = { [1444] = { { name = "Open water", rows = { { itemID = 1 } } } } },
        fishBase = { [1444] = 205 },
      })
      local zones = byID(Zones.Build(ctx))
      assert.is_table(zones[1444])
      assert.are.equal(0, #zones[1444].gather)
      assert.are.equal(0, zones[1444].gatherValue)
    end)

    it("drops fishing when the zone has no fishing base", function()
      local ctx = helper.farmCtx({ fish = { [1444] = { { name = "Open water", rows = { { itemID = 1 } } } } } })
      assert.is_nil(byID(Zones.Build(ctx))[1444])
    end)

    it("marks contested and enemy zones as PvP", function()
      local herb = { herb = { [418] = 1 } }
      local ctx = helper.farmCtx({ nodes = { [1448] = herb, [1429] = herb, [1411] = herb } })
      local zones = byID(Zones.Build(ctx))
      assert.is_true(zones[1448].pvp)
      assert.is_true(zones[1411].pvp)
      assert.is_false(zones[1429].pvp)
    end)

    it("never marks a sanctuary as PvP", function()
      local ctx = helper.farmCtx({
        nodes = { [2521] = { herb = { [418] = 1 } } },
        zones = { [2521] = { name = "Zephras Isle", min = 1, max = 12, faction = "sanctuary" } },
      })
      assert.is_false(byID(Zones.Build(ctx))[2521].pvp)
    end)

    it("carries name, level range and color", function()
      local ctx = helper.farmCtx({ nodes = { [1448] = { herb = { [418] = 1 } } } })
      local felwood = byID(Zones.Build(ctx))[1448]
      assert.are.equal("Felwood", felwood.name)
      assert.are.equal(48, felwood.min)
      assert.are.equal(55, felwood.max)
      assert.are.equal("red", felwood.color)
    end)

    it("prices fish waters and takes the best water as fish value", function()
      local ctx = helper.farmCtx({
        fish = { [1444] = {
          { name = "A", rows = { { itemID = 1, pct = 40 }, { name = "Junk" } } },
          { name = "B", rows = { { itemID = 2, pct = 50 }, { itemID = 3 } } },
        } },
        fishBase = { [1444] = 205 },
        prices = { [1] = 100, [2] = 200 },
      })
      local fishing = byID(Zones.Build(ctx))[1444].fishing
      assert.near(0.65, fishing.chance, EPSILON)
      local a, b = fishing.waters[1], fishing.waters[2]
      assert.are.equal("A", a.name)
      assert.near(26, a.value, EPSILON)
      assert.near(40, a.pricedShare, EPSILON)
      assert.near(65, b.value, EPSILON)
      assert.near(65, byID(Zones.Build(ctx))[1444].fishValue, EPSILON)

      local junk = a.rows[2]
      assert.are.equal("Junk", junk.name)
      assert.near(60, junk.share, EPSILON)
      assert.is_nil(junk.price)
      assert.are.equal(100, a.rows[1].price)
    end)
  end)

  describe("Build per hour", function()
    local function twoWaters(cycleSeconds)
      local ctx = helper.farmCtx({
        fish = { [1444] = {
          { name = "A", rows = { { itemID = 1, pct = 40 }, { name = "Junk" } } },
          { name = "B", rows = { { itemID = 2, pct = 50 }, { itemID = 3 } } },
        } },
        fishBase = { [1444] = 205 },
        prices = { [1] = 100, [2] = 200 },
      })
      ctx.cycleSeconds = cycleSeconds
      return byID(Zones.Build(ctx))[1444]
    end

    it("converts each water and the zone to copper per hour at the cycle time", function()
      local zone = twoWaters(12)
      assert.near(26 * 300, zone.fishing.waters[1].perHour, EPSILON)
      assert.near(65 * 300, zone.fishing.waters[2].perHour, EPSILON)
      assert.near(65 * 300, zone.fishPerHour, EPSILON)
      assert.are.equal(12, zone.fishing.cycleSeconds)
    end)

    it("falls back to a 13.5 second cycle without one in ctx", function()
      local zone = twoWaters(nil)
      assert.near(65 * 3600 / 13.5, zone.fishPerHour, EPSILON)
      assert.are.equal(13.5, zone.fishing.cycleSeconds)
    end)

    it("is 0 per hour for a zone without fishing", function()
      local ctx = helper.farmCtx({ nodes = { [1448] = { herb = { [418] = 1 } } } })
      assert.are.equal(0, byID(Zones.Build(ctx))[1448].fishPerHour)
    end)
  end)

  describe("Build by time of day", function()
    local function twoWaters(clock)
      local ctx = helper.farmCtx({
        fish = { [1444] = {
          { name = "A", rows = { { itemID = 1, pct = 40 }, { name = "Junk" } } },
          { name = "B", rows = { { itemID = 2, pct = 50 }, { itemID = 3 } } },
        } },
        fishBase = { [1444] = 205 },
        prices = { [1] = 100, [2] = 200 },
        fishTimes = { [2] = "night" },
        fishRules = { night = { periods = { 1, 2, 4 } } },
        clock = clock,
      })
      return byID(Zones.Build(ctx))[1444]
    end

    it("drops a night fish during the day, so the best water changes", function()
      local zone = twoWaters({ hour = 14, month = 7, day = 1 })
      local waterB = zone.fishing.waters[2]
      assert.are.equal(0, waterB.rows[1].share)
      assert.near(100, waterB.rows[2].share, EPSILON)
      assert.near(0, waterB.value, EPSILON)
      assert.near(26, zone.fishValue, EPSILON)
    end)

    it("keeps the night fish at night", function()
      assert.near(65, twoWaters({ hour = 2, month = 7, day = 1 }).fishValue, EPSILON)
    end)

    it("averages over the day without a clock", function()
      assert.near(65, twoWaters(nil).fishValue, EPSILON)
    end)
  end)

  describe("Sort", function()
    local function zone(name, gatherValue, fishValue)
      return { name = name, gatherValue = gatherValue, fishValue = fishValue }
    end

    it("orders by the mode's value, then by name", function()
      local list = { zone("B", 10, 5), zone("A", 10, 1), zone("C", 30, 0) }
      Zones.Sort(list, "gather")
      assert.are.same({ "C", "A", "B" }, { list[1].name, list[2].name, list[3].name })

      Zones.Sort(list, "fish")
      assert.are.same({ "B", "A", "C" }, { list[1].name, list[2].name, list[3].name })
    end)
  end)
end)
