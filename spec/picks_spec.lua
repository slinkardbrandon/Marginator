local helper = require("spec.helper")

describe("Picks", function()
  local Profit, Picks

  before_each(function()
    local ns = helper.load()
    Profit, Picks = ns.Profit, ns.Picks
  end)

  -- One recipe: item 100 from one of item 2. Reagent costs 100.
  local function setup(options)
    options = options or {}
    local recipe = helper.recipe(100, { { 2, 1 } }, options.yield, options.name)
    recipe.hasCooldown = options.hasCooldown or false
    recipe.onCooldown = options.onCooldown or false
    local ctx = helper.ctx({
      auction = { [100] = options.listed or 300, [2] = 100 },
      saleRate = { [100] = options.saleRate },
      market = { [100] = options.market },
      usual = { [100] = options.usual },
      marketShare = options.marketShare,
      maxQuantity = options.maxQuantity,
      maxPicks = options.maxPicks,
      dismissed = options.dismissed,
      overrides = options.overrides,
      spikeLimit = options.spikeLimit,
      cooldowns = options.cooldowns,
    })
    return Profit.Evaluate(recipe, ctx), ctx
  end

  describe("pricing", function()
    it("prices at the cheapest listing when there is no usual price", function()
      local pick = Picks.Evaluate(setup({ listed = 300 }))
      assert.are.equal(300, pick.sellPrice)
      assert.is_false(pick.capped)
      assert.is_false(pick.bait)
      -- 300 * 0.95 = 285, minus 100
      assert.are.equal(185, pick.profit)
    end)

    it("caps at the usual price when the listing is past the spike limit", function()
      local pick = Picks.Evaluate(setup({ listed = 400, usual = 200 }))
      assert.are.equal(200, pick.sellPrice)
      assert.is_true(pick.capped)
      assert.is_false(pick.spike)
      assert.is_false(pick.bait)
      -- 200 * 0.95 = 190, minus 100
      assert.are.equal(90, pick.profit)
    end)

    it("prices at the listing and flags spike when it is within the limit above usual", function()
      local pick = Picks.Evaluate(setup({ listed = 250, usual = 200 }))
      assert.are.equal(250, pick.sellPrice)
      assert.is_true(pick.spike)
      assert.is_false(pick.capped)
      -- 250 * 0.95 = 237.5, floored 237, minus 100
      assert.are.equal(137, pick.profit)
    end)

    it("caps any listing above usual when the spike limit is 0", function()
      local pick = Picks.Evaluate(setup({ listed = 250, usual = 200, spikeLimit = 0 }))
      assert.are.equal(200, pick.sellPrice)
      assert.is_true(pick.capped)
      assert.is_false(pick.spike)
    end)

    it("keeps the listing when the usual price is higher", function()
      local pick = Picks.Evaluate(setup({ listed = 300, usual = 500 }))
      assert.are.equal(300, pick.sellPrice)
      assert.is_false(pick.capped)
      assert.is_false(pick.bait)
      assert.are.equal(185, pick.profit)
    end)

    it("prices at the usual price and flags bait when the listing is under half of it", function()
      local pick = Picks.Evaluate(setup({ listed = 100, usual = 400 }))
      assert.are.equal(400, pick.sellPrice)
      assert.is_false(pick.capped)
      assert.is_true(pick.bait)
      -- 400 * 0.95 = 380, minus 100
      assert.are.equal(280, pick.profit)
    end)

    it("agrees with Profit.Evaluate on profit per craft", function()
      assert.are.equal(90, (setup({ listed = 400, usual = 200 })).profit)
      assert.are.equal(280, (setup({ listed = 100, usual = 400 })).profit)
    end)
  end)

  describe("filters", function()
    it("drops a recipe that only profits at an inflated listing", function()
      assert.is_nil(Picks.Evaluate(setup({ listed = 300, usual = 100 })))
    end)

    it("drops a recipe with a thin margin", function()
      -- 110 * 0.95 = 104, profit 4 on a cost of 100
      assert.is_nil(Picks.Evaluate(setup({ listed = 110 })))
    end)

    it("drops a slow seller", function()
      assert.is_nil(Picks.Evaluate(setup({ saleRate = 0.2 })))
    end)

    it("drops a recipe that is on cooldown", function()
      assert.is_nil(Picks.Evaluate(setup({ hasCooldown = true, onCooldown = true })))
    end)

    it("drops a recipe with no listing for its output", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 100 } })
      assert.is_nil(Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx))
    end)

    it("drops a recipe with an unpriced reagent", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [100] = 300 } })
      assert.is_nil(Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx))
    end)

    it("drops a recipe that sells less than one craft a day", function()
      assert.is_nil(Picks.Evaluate(setup({ market = { soldPerDay = 1 } })))
    end)

    it("says why it dropped a recipe", function()
      local function reason(options)
        return select(2, Picks.Evaluate(setup(options)))
      end
      assert.are.equal("thin", reason({ listed = 110 }))
      assert.are.equal("slow", reason({ saleRate = 0.2 }))
      assert.are.equal("cooldown", reason({ hasCooldown = true, onCooldown = true }))
      assert.are.equal("loss", reason({ listed = 300, usual = 100 }))
      assert.are.equal("no demand", reason({ market = { soldPerDay = 1 } }))
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 100 } })
      assert.are.equal("unpriced", select(2, Picks.Evaluate(Profit.Evaluate(recipe, ctx), ctx)))
    end)
  end)

  describe("quantity", function()
    it("suggests a quarter of daily sales by default", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40 } }))
      assert.are.equal(10, pick.quantity)
      assert.is_false(pick.flooded)
      assert.are.equal(1000, pick.spend)
      assert.are.equal(1850, pick.total)
    end)

    it("uses the market share from the context", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40 }, marketShare = 0.5 }))
      assert.are.equal(20, pick.quantity)
    end)

    it("divides by the recipe yield", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40 }, yield = 5 }))
      -- 10 items a day is 2 crafts of 5
      assert.are.equal(2, pick.quantity)
    end)

    it("caps the quantity", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 4000 } }))
      assert.are.equal(20, pick.quantity)
    end)

    it("cuts the quantity when the auction house is flooded", function()
      -- 240 listed against 40 a day is 6 days of supply: half of 10
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40, available = 240 } }))
      assert.are.equal(5, pick.quantity)
      assert.is_true(pick.flooded)
    end)

    it("leaves the quantity alone under three days of supply", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40, available = 100 } }))
      assert.are.equal(10, pick.quantity)
      assert.is_false(pick.flooded)
    end)

    it("suggests one craft for a cooldown recipe that is ready", function()
      local pick = Picks.Evaluate(setup({ hasCooldown = true, market = { soldPerDay = 400 } }))
      assert.are.equal(1, pick.quantity)
      assert.are.equal(185, pick.total)
    end)

    it("leaves quantity nil without demand data and totals one craft", function()
      local pick = Picks.Evaluate(setup())
      assert.is_nil(pick.quantity)
      assert.are.equal(185, pick.total)
    end)
  end)

  describe("ClampOverride", function()
    it("ClampOverride rejects 0, negatives, blank, non-numbers, NaN and inf", function()
      assert.is_nil(Picks.ClampOverride(0))
      assert.is_nil(Picks.ClampOverride("0"))
      assert.is_nil(Picks.ClampOverride(-5))
      assert.is_nil(Picks.ClampOverride(""))
      assert.is_nil(Picks.ClampOverride(nil))
      assert.is_nil(Picks.ClampOverride("abc"))
      assert.is_nil(Picks.ClampOverride(0 / 0))
      assert.is_nil(Picks.ClampOverride(math.huge))
      assert.is_nil(Picks.ClampOverride(-math.huge))
    end)

    it("ClampOverride floors 12.7 to 12 and caps 1000 at 999", function()
      assert.are.equal(12, Picks.ClampOverride(12.7))
      assert.are.equal(12, Picks.ClampOverride("12"))
      assert.are.equal(999, Picks.ClampOverride(1000))
      assert.are.equal(999, Picks.MAX_OVERRIDE)
    end)
  end)

  describe("overrides", function()
    it("applies an override above maxQuantity", function()
      local pick = Picks.Evaluate(setup({
        market = { soldPerDay = 80 }, maxQuantity = 20, overrides = { [100] = 40 },
      }))
      assert.are.equal(40, pick.quantity)
      assert.are.equal(20, pick.suggested)
      assert.is_true(pick.overridden)
      assert.are.equal(100 * 40, pick.spend)
      assert.are.equal(185 * 40, pick.total)
      assert.are.equal(185 * 20, pick.rankTotal)
    end)

    it("ignores an override on a cooldown recipe", function()
      local pick = Picks.Evaluate(setup({
        hasCooldown = true, market = { soldPerDay = 400 }, overrides = { [100] = 40 },
      }))
      assert.are.equal(1, pick.quantity)
      assert.is_falsy(pick.overridden)
    end)

    it("gives a pick with no market data the overridden quantity and totals", function()
      local pick = Picks.Evaluate(setup({ overrides = { [100] = 40 } }))
      assert.is_nil(pick.suggested)
      assert.are.equal(40, pick.quantity)
      assert.are.equal(185 * 40, pick.total)
    end)

    it("rankTotal equals total and overridden is falsy when ctx has no overrides table", function()
      local pick = Picks.Evaluate(setup({ market = { soldPerDay = 40 } }))
      assert.are.equal(pick.total, pick.rankTotal)
      assert.is_falsy(pick.overridden)
    end)
  end)

  describe("Select", function()
    -- options: { maxPicks, dismissed, overrides }
    local function build(options)
      options = options or {}
      local big = helper.recipe(100, { { 2, 1 } }, 1, "Big")
      local small = helper.recipe(101, { { 2, 1 } }, 1, "Small")
      local popular = helper.recipe(102, { { 2, 1 } }, 1, "Popular")
      local loser = helper.recipe(103, { { 2, 1 } }, 1, "Loser")
      local ctx = helper.ctx({
        auction = { [100] = 1000, [101] = 200, [102] = 200, [103] = 50, [2] = 100 },
        market = {
          [100] = { soldPerDay = 8 },
          [101] = { soldPerDay = 8 },
          [102] = { soldPerDay = 80 },
          [103] = { soldPerDay = 80 },
        },
        maxPicks = options.maxPicks,
        dismissed = options.dismissed,
        overrides = options.overrides,
        money = options.money,
      })
      return Picks.Select(Profit.EvaluateAll({ small, loser, popular, big }, ctx), ctx)
    end

    local function names(picks)
      local list = {}
      for index, pick in ipairs(picks) do
        list[index] = pick.result.recipe.name
      end
      return list
    end

    it("ranks by total profit, not profit per craft", function()
      -- Big: 850 x 2. Popular: 90 x 20. Small: 90 x 2. Loser is dropped.
      assert.are.same({ "Popular", "Big", "Small" }, names(build()))
    end)

    it("keeps only the best maxPicks", function()
      assert.are.same({ "Popular", "Big" }, names(build({ maxPicks = 2 })))
    end)

    it("skips a dismissed recipe and backfills from the next-best pick", function()
      -- Undismissed order is Popular, Big, Small.
      assert.are.same({ "Big", "Small" }, names(build({ maxPicks = 2, dismissed = { [102] = true } })))
    end)

    it("ranks by the suggested total, not the overridden total", function()
      -- Popular: 90 x 20 = 1800. Big overridden to 3: 850 x 3 = 2550.
      local picks = build({ overrides = { [100] = 3 } })
      local popular, big = picks[1], picks[2]
      assert.are.equal("Big", big.result.recipe.name)
      assert.is_true(big.total > popular.total)
      assert.are.equal("Popular", popular.result.recipe.name)
    end)

    it("trims quantities to 85% of the player's gold, best pick first", function()
      -- Budget 1000 * 0.85 = 850. Each craft costs 100.
      -- Popular wants 20, gets 8. Big wants 2, gets 0 and is dropped. Small likewise.
      local picks = build({ money = 1000 })
      assert.are.same({ "Popular" }, names(picks))
      assert.are.equal(8, picks[1].quantity)
      assert.are.equal(800, picks[1].spend)
      assert.are.equal(720, picks[1].total)
      assert.is_true(picks[1].budgetCapped)
      assert.are.equal(20, picks[1].suggested)
    end)

    it("leaves quantities alone when the gold covers them", function()
      local picks = build({ money = 100000 })
      assert.are.same({ "Popular", "Big", "Small" }, names(picks))
      assert.are.equal(20, picks[1].quantity)
      assert.is_falsy(picks[1].budgetCapped)
    end)

    it("keeps a typed quantity even over budget", function()
      local picks = build({ money = 1000, overrides = { [102] = 50 } })
      assert.are.equal(50, picks[1].quantity)
      assert.is_falsy(picks[1].budgetCapped)
    end)

    it("counts what it skipped and why", function()
      local _, skipped = build({ money = 1000, dismissed = { [101] = true } })
      -- Loser loses money, Small is dismissed, Big no longer fits the budget.
      assert.are.same({ loss = 1, dismissed = 1, budget = 1 }, skipped)
    end)

    it("counts picks cut by maxPicks", function()
      local _, skipped = build({ maxPicks = 1 })
      assert.are.same({ loss = 1, limit = 2 }, skipped)
    end)

    it("returns an empty list when nothing qualifies", function()
      local ctx = helper.ctx()
      assert.are.same({}, Picks.Select({}, ctx))
    end)
  end)

  describe("cooldown groups", function()
    local C310 = { group = "c310", seconds = 169200 }

    it("sets cooldownGroup from the table, and nil for a hasCooldown-only recipe", function()
      local pick = Picks.Evaluate(setup({ cooldowns = { [100] = C310 } }))
      assert.are.equal("c310", pick.cooldownGroup)
      pick = Picks.Evaluate(setup({ hasCooldown = true }))
      assert.is_nil(pick.cooldownGroup)
    end)

    it("suggests one craft for a table-entry recipe with no flag and ignores a typed override", function()
      local pick = Picks.Evaluate(setup({
        cooldowns = { [100] = C310 }, market = { soldPerDay = 400 }, overrides = { [100] = 40 },
      }))
      assert.are.equal(1, pick.quantity)
      assert.are.equal(1, pick.suggested)
      assert.is_falsy(pick.overridden)
    end)

    -- Arcanite (100), Fire (101) and Mooncloth (102), each from item 2 or 3.
    -- Mooncloth is always alone in its own group, so every pick is one craft.
    -- options: { cooldowns, money, arcaniteReagent, hasCooldown = {[id]=true} }
    local function select(options)
      local cooldowns = { [102] = { group = "s18560", seconds = 342000 } }
      for id, entry in pairs(options.cooldowns or {}) do
        cooldowns[id] = entry
      end
      local arcanite = helper.recipe(100, { { options.arcaniteReagent or 2, 1 } }, 1, "Arcanite")
      local fire = helper.recipe(101, { { 2, 1 } }, 1, "Fire")
      local mooncloth = helper.recipe(102, { { 2, 1 } }, 1, "Mooncloth")
      for _, recipe in ipairs({ arcanite, fire, mooncloth }) do
        recipe.hasCooldown = (options.hasCooldown or {})[recipe.id] or false
      end
      local ctx = helper.ctx({
        auction = { [100] = 20000, [101] = 500, [102] = 300, [2] = 100, [3] = 10000 },
        market = {
          [100] = { soldPerDay = 400 },
          [101] = { soldPerDay = 400 },
          [102] = { soldPerDay = 400 },
        },
        cooldowns = cooldowns,
        money = options.money,
      })
      return Picks.Select(Profit.EvaluateAll({ fire, mooncloth, arcanite }, ctx), ctx)
    end

    local function names(picks)
      local list = {}
      for index, pick in ipairs(picks) do
        list[index] = pick.result.recipe.name
      end
      return list
    end

    it("keeps only the best pick in a group and counts the rest as shared cooldown", function()
      local picks, skipped = select({ cooldowns = { [100] = C310, [101] = C310 } })
      assert.are.same({ "Arcanite", "Mooncloth" }, names(picks))
      assert.are.equal(1, skipped["shared cooldown"])
    end)

    it("selects recipes in different groups", function()
      local picks, skipped = select({ cooldowns = { [100] = C310, [101] = { group = "s101", seconds = 600 } } })
      assert.are.same({ "Arcanite", "Fire", "Mooncloth" }, names(picks))
      assert.is_nil(skipped["shared cooldown"])
    end)

    it("leaves a group open when its best pick is skipped for budget", function()
      -- Arcanite needs a 10000c reagent; 85% of 2000 is 1700.
      local picks, skipped = select({
        cooldowns = { [100] = C310, [101] = C310 }, money = 2000, arcaniteReagent = 3,
      })
      assert.are.same({ "Fire", "Mooncloth" }, names(picks))
      assert.are.equal(1, skipped.budget)
      assert.is_nil(skipped["shared cooldown"])
    end)

    it("never lets a recipe with no group collide with one in a group", function()
      local picks = select({ cooldowns = { [100] = C310 }, hasCooldown = { [101] = true } })
      assert.are.same({ "Arcanite", "Fire", "Mooncloth" }, names(picks))
    end)
  end)

  describe("across professions", function()
    local function build(money)
      local recipes = {}
      local auction = { [2] = 100 }
      local market = {}
      for index, professionID in ipairs({ 171, 197, 164, 171, 197, 164, 171, 197, 164, 171 }) do
        local id = 100 + index
        local recipe = helper.recipe(id, { { 2, 1 } }, 1, "R" .. index)
        recipe.professionID = professionID
        recipes[index] = recipe
        auction[id] = 200 + index * 100
        market[id] = { soldPerDay = 8 }
      end
      local ctx = helper.ctx({ auction = auction, market = market, money = money })
      return Picks.Select(Profit.EvaluateAll(recipes, ctx), ctx)
    end

    it("keeps the best maxPicks across professions under one gold budget", function()
      local picks = build(2000)
      local spend = 0
      for _, pick in ipairs(picks) do
        spend = spend + pick.spend
      end
      assert.is_true(spend <= math.floor(2000 * (1 - Picks.RESERVE)))
      assert.are.equal("R10", picks[1].result.recipe.name)
      assert.is_true(#build(nil) == 8)
    end)

    it("keeps each pick's recipe professionID", function()
      for _, pick in ipairs(build(nil)) do
        local index = pick.result.recipe.id - 100
        local expected = ({ 171, 197, 164, 171, 197, 164, 171, 197, 164, 171 })[index]
        assert.are.equal(expected, pick.result.recipe.professionID)
      end
    end)
  end)
end)
