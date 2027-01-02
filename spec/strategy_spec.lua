local helper = require("spec.helper")

describe("Strategy", function()
  local ns, Strategy, Profit, Picks

  before_each(function()
    ns = helper.load()
    Strategy, Profit, Picks = ns.Strategy, ns.Profit, ns.Picks
  end)

  describe("Resolve", function()
    it("returns Classic for a nil saved table", function()
      local dials = Strategy.Resolve(nil)
      assert.are.equal("classic", dials.preset)
      assert.is_false(dials.custom)
      assert.are.equal("tsmDaily", dials.demandModel)
      assert.are.equal(8, dials.maxPicks)
    end)

    it("returns Classic for an unknown preset", function()
      local dials = Strategy.Resolve({ preset = "goblin", dials = {} })
      assert.are.equal("classic", dials.preset)
      assert.is_false(dials.custom)
    end)

    it("returns the named preset", function()
      local dials = Strategy.Resolve({ preset = "hermit", dials = {} })
      assert.are.equal("hermit", dials.preset)
      assert.are.equal(100, dials.worthOfHour)
      assert.are.equal("perHour", dials.goal)
      assert.is_false(dials.custom)
    end)

    it("lays a saved dial over the preset and sets custom", function()
      local dials = Strategy.Resolve({ preset = "peddler", dials = { worthOfHour = 50 } })
      assert.are.equal("peddler", dials.preset)
      assert.are.equal(50, dials.worthOfHour)
      assert.is_true(dials.custom)
    end)

    it("is not custom when a saved dial equals the preset", function()
      local dials = Strategy.Resolve({ preset = "peddler", dials = { worthOfHour = 30, hassle = {} } })
      assert.is_false(dials.custom)
    end)

    it("ignores unknown dial names and values of the wrong type", function()
      local dials = Strategy.Resolve({ preset = "classic", dials = { goblins = 3, maxPicks = "lots" } })
      assert.is_nil(dials.goblins)
      assert.are.equal(8, dials.maxPicks)
      assert.is_false(dials.custom)
    end)

    it("ignores a saved number the dial can't take", function()
      local dials = Strategy.Resolve({ preset = "peddler", dials = { defaultUnitsPerPost = 0, maxPicks = 2.5 } })
      assert.are.equal(5, dials.defaultUnitsPerPost)
      assert.are.equal(8, dials.maxPicks)
      assert.is_false(dials.custom)
    end)

    it("counts a hassle entry as custom and does not share the preset's table", function()
      local dials = Strategy.Resolve({ preset = "classic", dials = { hassle = { [7] = 2 } } })
      assert.is_true(dials.custom)
      assert.are.equal(2, dials.hassle[7])
      assert.is_nil(Strategy.PRESETS.classic.hassle[7])
      dials = Strategy.Resolve(nil)
      dials.hassle[9] = 1
      assert.is_nil(Strategy.PRESETS.classic.hassle[9])
    end)
  end)

  describe("Dial", function()
    it("prefers ctx, then the strategy, then Classic", function()
      local strategy = Strategy.Resolve({ preset = "hermit", dials = {} })
      assert.are.equal(3, Strategy.Dial({ maxPicks = 3, strategy = strategy }, "maxPicks"))
      assert.are.equal(5, Strategy.Dial({ strategy = strategy }, "maxPicks"))
      assert.are.equal(8, Strategy.Dial({}, "maxPicks"))
    end)

    it("Dials resolves every dial", function()
      local dials = Strategy.Dials({ marketShare = 0.5 })
      assert.are.equal(0.5, dials.marketShare)
      assert.are.equal(3, dials.floodDays)
      assert.are.equal("net", dials.goal)
    end)

    it("ctx.maxPicks overrides the strategy's maxPicks", function()
      local recipes, auction = {}, { [2] = 100 }
      for id = 101, 106 do
        recipes[#recipes + 1] = helper.recipe(id, { { 2, 1 } })
        auction[id] = 300
      end
      local strategy = Strategy.Resolve({ preset = "hermit", dials = {} })
      local market = {}
      for id = 101, 106 do
        market[id] = { soldPerDay = 2400 }
      end
      local ctx = helper.ctx({ auction = auction, market = market, strategy = strategy, maxPicks = 2 })
      local selected = Picks.Select(Profit.EvaluateAll(recipes, ctx), ctx)
      assert.are.equal(2, #selected)
      ctx.maxPicks = nil
      selected = Picks.Select(Profit.EvaluateAll(recipes, ctx), ctx)
      assert.are.equal(5, #selected)
    end)
  end)

  describe("Classic", function()
    local function classicPick(options)
      local recipe = helper.recipe(100, { { 2, 1 } }, options.yield)
      local ctx = helper.ctx({
        auction = { [100] = 300, [2] = 100 },
        market = { [100] = options.market },
        overrides = options.overrides,
        castMs = { [100] = 3000 },
      })
      return Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx), ctx
    end

    it("Rank.Net equals rankTotal without an override", function()
      local pick, ctx = classicPick({ market = { soldPerDay = 40 } })
      assert.are.equal(10, pick.suggested)
      local net = Strategy.Rank.Net(pick, ctx)
      assert.are.equal(pick.rankTotal, net)
    end)

    it("Rank.Net equals rankTotal with an override", function()
      local pick, ctx = classicPick({ market = { soldPerDay = 40 }, overrides = { [100] = 12 } })
      assert.is_true(pick.overridden)
      local net = Strategy.Rank.Net(pick, ctx)
      assert.are.equal(pick.rankTotal, net)
      assert.are.equal(185 * 10, net)
    end)

    it("Rank.Net equals rankTotal with no sales data", function()
      local pick, ctx = classicPick({})
      assert.is_nil(pick.suggested)
      assert.are.equal(pick.rankTotal, (Strategy.Rank.Net(pick, ctx)))
    end)

    it("picks carry no fromTSM, so no row gets a badge", function()
      local recipes = { helper.recipe(100, { { 2, 1 } }), helper.recipe(101, { { 2, 1 } }) }
      local ctx = helper.ctx({
        auction = { [100] = 300, [101] = 400, [2] = 100 },
        market = { [100] = { soldPerDay = 40 } },
        strategy = Strategy.Resolve(nil),
      })
      local selected = Picks.Select(Profit.EvaluateAll(recipes, ctx), ctx)
      assert.are.equal(2, #selected)
      for _, pick in ipairs(selected) do
        assert.is_nil(pick.fromTSM)
        assert.is_number(pick.net)
        assert.is_number(pick.hours)
        assert.is_number(pick.goldPerHour)
      end
    end)
  end)

  -- Classic against a frozen copy of Picks.lua from before the engine.
  describe("legacy oracle", function()
    local CASES = 200
    local legacy

    before_each(function()
      legacy = assert(loadfile("spec/fixtures/legacy_picks.lua"))()(ns)
    end)

    -- A small LCG, so cases are the same on every machine.
    local function rng(seed)
      local state = seed
      local function nextValue()
        state = (state * 1103515245 + 12345) % 2147483648
        return state
      end
      return {
        int = function(low, high) return low + nextValue() % (high - low + 1) end,
        chance = function(p) return nextValue() / 2147483648 < p end,
      }
    end

    local function buildCase(seed)
      local r = rng(seed)
      local count = r.int(1, 12)
      local recipes, auction, usual, market = {}, {}, {}, {}
      local overrides, dismissed, cooldowns, castMs = {}, {}, {}, {}
      for index = 1, count do
        local reagentID = 1000 + index
        local outputID = 100 + index
        auction[reagentID] = r.int(1, 500)
        local quantity = r.int(1, 3)
        local yield = r.chance(0.3) and r.int(2, 5) or 1
        -- Some names repeat profit on purpose, so ties fall to the name.
        local recipe = helper.recipe(outputID, { { reagentID, quantity } }, yield,
          "R" .. string.char(64 + r.int(1, 26)) .. index)
        if r.chance(0.15) then
          recipe.hasCooldown = true
        end
        recipes[index] = recipe
        if r.chance(0.9) then
          auction[outputID] = r.int(1, 2000)
        end
        if r.chance(0.5) then
          usual[outputID] = r.int(1, 2000)
        end
        if r.chance(0.85) then
          market[outputID] = {
            soldPerDay = r.chance(0.8) and (r.int(0, 4000) / 10) or nil,
            available = r.chance(0.7) and r.int(0, 3000) or nil,
          }
        end
        if r.chance(0.15) then
          overrides[recipe.id] = r.int(1, 50)
        end
        if r.chance(0.1) then
          dismissed[recipe.id] = true
        end
        if r.chance(0.7) then
          castMs[recipe.id] = r.int(0, 5000)
        end
        if r.chance(0.25) then
          cooldowns[recipe.id] = { group = "c" .. r.int(1, 3), seconds = 86400 }
        end
      end
      local strategies = { nil, Strategy.Resolve(nil), Strategy.Resolve({ preset = "classic", dials = {} }) }
      return recipes, helper.ctx({
        auction = auction,
        usual = usual,
        market = market,
        overrides = overrides,
        dismissed = dismissed,
        cooldowns = cooldowns,
        castMs = castMs,
        money = r.chance(0.6) and r.int(0, 20000) or nil,
        maxPicks = r.chance(0.5) and r.int(1, 8) or nil,
        marketShare = r.chance(0.2) and (r.int(1, 100) / 100) or nil,
        floodDays = r.chance(0.2) and r.int(1, 6) or nil,
        maxQuantity = r.chance(0.2) and r.int(1, 40) or nil,
        strategy = strategies[r.int(1, 3)],
      })
    end

    local FIELDS = { "quantity", "suggested", "overridden", "flooded", "budgetCapped", "spend", "total", "rankTotal" }

    it("matches today's Picks.Select over " .. CASES .. " seeded cases", function()
      local nonEmpty = 0
      for seed = 1, CASES do
        local recipes, ctx = buildCase(seed)
        local results = Profit.EvaluateAll(recipes, ctx)
        local expected, expectedSkipped = legacy.Select(results, ctx)
        local actual, actualSkipped = Picks.Select(results, ctx)
        local label = "seed " .. seed
        assert.are.equal(#expected, #actual, label)
        for i, want in ipairs(expected) do
          local got = actual[i]
          assert.are.equal(want.result.recipe.id, got.result.recipe.id, label .. " pick " .. i)
          for _, field in ipairs(FIELDS) do
            assert.are.equal(want[field], got[field], label .. " pick " .. i .. " " .. field)
          end
        end
        assert.are.same(expectedSkipped, actualSkipped, label)
        if #expected > 0 then
          nonEmpty = nonEmpty + 1
        end
      end
      -- The generator must exercise real lists, not mostly empty ones.
      assert.is_true(nonEmpty > CASES / 2, "only " .. nonEmpty .. " cases had picks")
    end)
  end)

  describe("ownHourly demand", function()
    local dials

    before_each(function()
      dials = Strategy.Resolve({ preset = "peddler", dials = { patienceDays = 7 } })
    end)

    -- soldPerDay that gives a prior of perHour with marketShare 0.25.
    local function soldPerDayFor(perHour)
      return perHour * 24 / 0.25
    end

    it("uses the TSM prior with 0 hours listed and sets fromTSM", function()
      local demand = Strategy.Demand.Estimate({ soldPerDay = soldPerDayFor(20), own = {} }, dials)
      assert.are.equal(20, demand.perHour)
      assert.are.equal(0, demand.ownHours)
      assert.is_true(demand.fromTSM)
    end)

    it("blends 40 own hours at 10/h with a 20/h prior to about 10.9/h", function()
      local own = { { age = 0, hours = 40, sold = 400 } }
      local demand = Strategy.Demand.Estimate({ soldPerDay = soldPerDayFor(20), own = own }, dials)
      -- (10 * 40 + 20 * 4) / 44
      assert.is_true(math.abs(demand.perHour - 480 / 44) < 1e-9)
      assert.is_true(math.abs(demand.perHour - 10.9) < 0.01)
      assert.is_false(demand.fromTSM)
    end)

    it("uses the own rate with no TSM and leaves fromTSM false", function()
      local own = { { age = 0, hours = 2, sold = 6 } }
      local demand = Strategy.Demand.Estimate({ own = own }, dials)
      assert.are.equal(3, demand.perHour)
      assert.is_false(demand.fromTSM)
    end)

    it("has no rate with neither own data nor TSM", function()
      local demand = Strategy.Demand.Estimate({}, dials)
      assert.is_nil(demand.perHour)
      assert.is_false(demand.fromTSM)
    end)

    it("weighs a sale 14 days old a quarter of today's with patienceDays = 7", function()
      assert.are.equal(0.25, Strategy.Demand.Weight(14, 7))
      -- 4 sold 14 days ago over 1 hour listed today: 4 * 0.25 / 1.
      local own = { { age = 0, hours = 1, sold = 0 }, { age = 14, hours = 0, sold = 4 } }
      local demand = Strategy.Demand.Estimate({ own = own }, dials)
      assert.are.equal(1, demand.perHour)
    end)

    it("keeps classic's tsmDaily estimate per day with no badge", function()
      local demand = Strategy.Demand.Estimate({ soldPerDay = 12 }, Strategy.Resolve(nil))
      assert.are.equal(12, demand.perDay)
      assert.is_nil(demand.perHour)
      assert.is_nil(demand.fromTSM)
    end)

    it("sums own buckets into one table", function()
      local sum = Strategy.SumOwn({
        { age = 0, sold = 1, hours = 2, posted = 3, posts = 1, churned = 2, deposits = 10, depositUnits = 3 },
        { age = 1, sold = 2, hours = 1, posted = 4, posts = 2, churned = 1, deposits = 0, depositUnits = 0 },
      })
      assert.are.same({ sold = 3, hours = 3, posted = 7, posts = 3, churned = 3, deposits = 10, depositUnits = 3 }, sum)
      assert.is_nil(Strategy.SumOwn(nil))
    end)
  end)

  describe("ownHourly quantity", function()
    local function evaluate(options)
      local recipe = helper.recipe(100, { { 2, 1 } }, options.yield)
      recipe.hasCooldown = options.hasCooldown or false
      local ctx = helper.ctx({
        auction = { [100] = 300, [2] = 100 },
        market = { [100] = options.market },
        strategy = Strategy.Resolve({ preset = "merchantPrince", dials = options.dials or {} }),
      })
      return Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx)
    end

    it("gives 8 crafts for 100/h over 2h at yield 5 with positionLimit 40", function()
      local recipe = { yield = 5, hasCooldown = false, id = 1 }
      local ctx = { strategy = Strategy.Resolve({ preset = "merchantPrince", dials = {} }) }
      local own = { { age = 0, hours = 10, sold = 1000 } }
      local quantity, flooded, demand = Strategy.Quantity(recipe, { own = own }, ctx)
      assert.are.equal(100, demand.perHour)
      assert.are.equal(8, quantity)
      assert.is_false(flooded)
    end)

    it("rejects a recipe with no own data and no TSM as no demand", function()
      local pick, reason = evaluate({ market = {} })
      assert.is_nil(pick)
      assert.are.equal("no demand", reason)
      pick, reason = evaluate({ market = nil })
      assert.is_nil(pick)
      assert.are.equal("no demand", reason)
    end)

    it("still gives a cooldown recipe 1", function()
      local pick = evaluate({ market = {}, hasCooldown = true })
      assert.are.equal(1, pick.quantity)
    end)

    it("carries the demand rate, the badge and the summed log on the pick", function()
      local own = {
        { age = 0, hours = 1, sold = 2, posted = 5, posts = 1, churned = 3, deposits = 0, depositUnits = 0 },
      }
      local pick = evaluate({ market = { soldPerDay = 2400, own = own } })
      -- (2 * 1 + 25 * 4) / 5
      assert.is_true(math.abs(pick.demandPerHour - 102 / 5) < 1e-9)
      assert.is_true(pick.fromTSM)
      assert.are.equal(5, pick.own.posted)
    end)

    it("does no flood cut", function()
      local own = { { age = 0, hours = 1, sold = 5 } }
      local pick = evaluate({ market = { own = own, soldPerDay = 1, available = 1000 } })
      assert.is_false(pick.flooded)
    end)
  end)

  describe("a non-Classic preset end to end", function()
    -- Quick: small profit, instant cast. Slow: big profit, an hour a craft.
    local function select(goal, money)
      local quick, slow = helper.recipe(101, { { 2, 1 } }, 1, "Quick"), helper.recipe(102, { { 2, 1 } }, 1, "Slow")
      local own = { { age = 0, hours = 10, sold = 20, posted = 20, posts = 20, churned = 0 } }
      local ctx = helper.ctx({
        auction = { [101] = 200, [102] = 2000, [2] = 100 },
        market = { [101] = { own = own }, [102] = { own = own } },
        castMs = { [101] = 0, [102] = 3600000 },
        money = money,
        strategy = Strategy.Resolve({ preset = "merchantPrince", dials = { goal = goal } }),
      })
      return Picks.Select(Profit.EvaluateAll({ quick, slow }, ctx), ctx)
    end

    it("sorts by the strategy's goal inside Select", function()
      assert.are.equal("Slow", select("net")[1].result.recipe.name)
      assert.are.equal("Quick", select("perHour")[1].result.recipe.name)
    end)

    it("budgets in goal order with the preset's reserve", function()
      -- 2 sold per hour x 2h: 4 crafts each at 100. Merchant Prince keeps
      -- 10%, so 540 of 600: Quick takes 400, Slow gets the 140 left.
      local selected = select("perHour", 600)
      assert.are.equal("Quick", selected[1].result.recipe.name)
      assert.are.equal(4, selected[1].quantity)
      assert.is_nil(selected[1].budgetCapped)
      assert.are.equal(1, selected[2].quantity)
      assert.is_true(selected[2].budgetCapped)
    end)
  end)

  describe("TimeCost", function()
    local dials = { defaultUnitsPerPost = 5, secondsPerPost = 3600 }

    it("doubles the post count at churn 0.5", function()
      local calm = Strategy.TimeCost.Hours(10, 1, nil, { posted = 10, posts = 10, churned = 0 }, dials)
      local churny, churn = Strategy.TimeCost.Hours(10, 1, nil, { posted = 10, posts = 10, churned = 5 }, dials)
      assert.are.equal(0.5, churn)
      assert.are.equal(calm * 2, churny)
    end)

    it("stays finite at churn 1.0", function()
      local hours, churn = Strategy.TimeCost.Hours(10, 1, nil, { posted = 10, posts = 10, churned = 10 }, dials)
      assert.are.equal(0.9, churn)
      assert.is_true(hours < math.huge and hours == hours)
    end)

    it("uses defaultUnitsPerPost and adds cast time with no log", function()
      -- 10 crafts x 2 = 20 units / 5 per post = 4 posts of an hour, plus 10 x 3.6s.
      local hours = Strategy.TimeCost.Hours(10, 2, 3600, nil, dials)
      assert.is_true(math.abs(hours - (4 + 0.01)) < 1e-9)
    end)
  end)

  describe("Rank", function()
    local function pick(id, name, profit, suggested, options)
      options = options or {}
      return {
        result = { recipe = { id = id, name = name, yield = options.yield or 1 } },
        profit = profit,
        suggested = suggested,
        demandPerHour = options.demandPerHour,
        own = options.own,
        castMs = options.castMs,
      }
    end

    local function dialsWith(values)
      return Strategy.Resolve({ preset = "peddler", dials = values })
    end

    local function ranked(picks, dials)
      for _, p in ipairs(picks) do
        p.net, p.hours, p.goldPerHour = Strategy.Rank.Net(p, nil, dials)
      end
      table.sort(picks, Strategy.Rank.Comparator(dials.goal))
      return picks
    end

    it("ranks a high-churn item first at worthOfHour 0 and below a fast seller at 100", function()
      -- 8 posts per unit sold: 8 posted one at a time, 1 sold, 7 churned.
      local churny = { posted = 8, posts = 8, sold = 1, churned = 7, deposits = 0, depositUnits = 0 }
      local fast = { posted = 10, posts = 10, sold = 10, churned = 0, deposits = 0, depositUnits = 0 }
      local function both()
        return {
          pick(1, "Churny", 10000, 10, { demandPerHour = 100, own = churny }),
          pick(2, "Fast", 5000, 10, { demandPerHour = 100, own = fast }),
        }
      end
      local list = ranked(both(), dialsWith({ worthOfHour = 0, goal = "net" }))
      assert.are.equal("Churny", list[1].result.recipe.name)
      list = ranked(both(), dialsWith({ worthOfHour = 100, goal = "net" }))
      assert.are.equal("Fast", list[1].result.recipe.name)
    end)

    it("goal perHour ranks a quick small earner above a slow big one that net ranks first", function()
      local function both()
        return {
          pick(1, "Quick", 1000, 10, { demandPerHour = 100, castMs = 1000 }),
          pick(2, "Slow", 10000, 10, { demandPerHour = 100, castMs = 3600000 }),
        }
      end
      local list = ranked(both(), dialsWith({ worthOfHour = 0, goal = "net" }))
      assert.are.equal("Slow", list[1].result.recipe.name)
      list = ranked(both(), dialsWith({ worthOfHour = 0, goal = "perHour" }))
      assert.are.equal("Quick", list[1].result.recipe.name)
    end)

    it("a hassle tax lowers only that recipe's net", function()
      local plain = dialsWith({})
      local taxed = dialsWith({ hassle = { [1] = 1 } })
      local a, b = pick(1, "A", 50000, 4, { demandPerHour = 100 }), pick(2, "B", 50000, 4, { demandPerHour = 100 })
      local aPlain, bPlain = Strategy.Rank.Net(a, nil, plain), Strategy.Rank.Net(b, nil, plain)
      local aTaxed, bTaxed = Strategy.Rank.Net(a, nil, taxed), Strategy.Rank.Net(b, nil, taxed)
      -- 4 crafts x 1 gold.
      assert.are.equal(aPlain - 40000, aTaxed)
      assert.are.equal(bPlain, bTaxed)
    end)

    it("counts only what a session sells and the deposits churn loses", function()
      local own = { posted = 10, posts = 10, sold = 5, churned = 5, deposits = 100, depositUnits = 10 }
      local dials = dialsWith({ worthOfHour = 0 })
      -- 10 crafts, but 2/h x 2h sells 4. Churn 0.5: 10 churned units x 10c.
      local net = Strategy.Rank.Net(pick(1, "A", 1000, 10, { demandPerHour = 2, own = own }), nil, dials)
      assert.are.equal(1000 * 4 - 100, net)
    end)
  end)
end)

describe("Strategy slash helpers", function()
  local Strategy

  before_each(function()
    Strategy = helper.load().Strategy
  end)

  it("maps typed preset words to keys", function()
    assert.are.equal("merchantPrince", Strategy.PresetKey("prince"))
    assert.are.equal("merchantPrince", Strategy.PresetKey("MerchantPrince"))
    assert.are.equal("peddler", Strategy.PresetKey("PEDDLER"))
    assert.is_nil(Strategy.PresetKey("goblin"))
    assert.is_nil(Strategy.PresetKey(nil))
  end)

  it("finds numeric dials by name in any case and skips the others", function()
    assert.are.equal("worthOfHour", Strategy.DialName("worthofhour"))
    assert.is_nil(Strategy.DialName("goal"))
    assert.is_nil(Strategy.DialName("hassle"))
    assert.is_nil(Strategy.DialName("goblins"))
    local names = Strategy.NumericDials()
    assert.are.equal("confidenceHours", names[1])
    for _, name in ipairs(names) do
      assert.is_number(Strategy.PRESETS.classic[name])
    end
  end)

  it("rejects dial values that would break the math", function()
    assert.is_true(Strategy.ValidDial("worthOfHour", 0))
    assert.is_false(Strategy.ValidDial("worthOfHour", -1))
    assert.is_false(Strategy.ValidDial("patienceDays", 0))
    assert.is_false(Strategy.ValidDial("reserve", 1.5))
    assert.is_false(Strategy.ValidDial("maxPicks", 0 / 0))
    assert.is_false(Strategy.ValidDial("maxPicks", 2.5))
    assert.is_false(Strategy.ValidDial("sellingHours", 0))
    assert.is_true(Strategy.ValidDial("sellingHours", 1.5))
  end)
end)
