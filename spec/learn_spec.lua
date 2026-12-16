local helper = require("spec.helper")

describe("Learn", function()
  local ns, Learn

  before_each(function()
    ns = helper.load()
    Learn = ns.Learn
  end)

  -- An unlearned recipe as Snapshot.Unlearned returns it.
  local function unlearned(id, outputItemID, reagents, name, rank)
    local recipe = helper.recipe(outputItemID, reagents, 1, name)
    recipe.id = id
    recipe.learned = false
    recipe.professionID = 171
    recipe.professionName = "Alchemy"
    recipe.professionRank = rank or 250
    return recipe
  end

  local function costCtx(map, auction, vendor)
    return {
      recipeMap = map,
      getAuctionPrice = function(itemID) return (auction or {})[itemID] end,
      getVendorPrice = function(itemID) return (vendor or {})[itemID] end,
    }
  end

  describe("RecipeCost", function()
    local map = {
      [1] = { item = 501, skill = 300, profID = 171, kind = "vendor", vendor = 20000 },
      [2] = { item = 502, skill = 300, profID = 171, kind = "drop" },
    }

    it("picks the AH listing when it is cheaper than the vendor price", function()
      local cost = Learn.RecipeCost(1, costCtx(map, { [501] = 15000 }, { [501] = 18000 }))
      assert.are.same({ gold = 15000, via = "auction", item = 501, kind = "vendor" }, cost)
    end)

    it("prefers Auctionator's vendor price over the map's", function()
      local cost = Learn.RecipeCost(1, costCtx(map, { [501] = 30000 }, { [501] = 18000 }))
      assert.are.same({ gold = 18000, via = "vendor", item = 501, kind = "vendor" }, cost)
    end)

    it("uses the map's vendor cost when Auctionator never saw the vendor", function()
      local cost = Learn.RecipeCost(1, costCtx(map))
      assert.are.same({ gold = 20000, via = "vendor", item = 501, kind = "vendor" }, cost)
    end)

    it("returns kind with no gold for a drop recipe with no listing", function()
      local cost = Learn.RecipeCost(2, costCtx(map))
      assert.are.same({ item = 502, kind = "drop" }, cost)
      assert.is_nil(cost.gold)
      assert.is_nil(cost.via)
    end)

    it("returns nothing known for a recipe missing from the map", function()
      assert.are.same({}, Learn.RecipeCost(3, costCtx(map, { [503] = 1 })))
      assert.are.same({}, Learn.RecipeCost(3, costCtx(nil)))
    end)
  end)

  describe("Payoff", function()
    it("rounds up: 76.75g cost and 1.61g profit is 48 crafts", function()
      assert.are.equal(48, Learn.Payoff(767500, 16100))
    end)

    it("is nil when profit is zero or negative, or cost is unknown", function()
      assert.is_nil(Learn.Payoff(1000, 0))
      assert.is_nil(Learn.Payoff(1000, -5))
      assert.is_nil(Learn.Payoff(nil, 100))
      assert.is_nil(Learn.Payoff(1000, nil))
    end)

    it("is 0 when the recipe is free", function()
      assert.are.equal(0, Learn.Payoff(0, 100))
    end)
  end)

  describe("Group", function()
    it("puts an unpriced product or reagent under missingPrice, a loss under notProfitable, "
      .. "a slow seller under slow", function()
      assert.are.equal("missingPrice", Learn.Group({ profit = nil }))
      assert.are.equal("notProfitable", Learn.Group({ profit = 0 }))
      assert.are.equal("notProfitable", Learn.Group({ profit = -10, slow = true }))
      assert.are.equal("slow", Learn.Group({ profit = 10, slow = true }))
      assert.are.equal("ranked", Learn.Group({ profit = 10, slow = false }))
    end)
  end)

  describe("Build", function()
    -- Recipes 1..5 make items 101..105 from item 2 (10c each).
    local function build(extra)
      extra = extra or {}
      local recipes = {
        unlearned(1, 101, { { 2, 1 } }, "Cheap payoff"),
        unlearned(2, 102, { { 2, 1 } }, "Dear payoff"),
        unlearned(3, 103, { { 2, 1 } }, "Unpriced"),
        unlearned(4, 104, { { 2, 1 } }, "Loser"),
        unlearned(5, 105, { { 2, 1 } }, "Slow"),
      }
      local ctx = helper.ctx({
        auction = { [2] = 10, [101] = 1000, [102] = 1000, [104] = 5, [105] = 1000, [501] = 1000, [502] = 50000 },
        saleRate = extra.saleRate or { [105] = 0.1 },
      })
      ctx.recipeMap = extra.map or {
        [1] = { item = 501, skill = 200, profID = 171 },
        [2] = { item = 502, skill = 300, profID = 171 },
      }
      return Learn.Build(recipes, ctx)
    end

    local function ids(rows)
      local list = {}
      for index, row in ipairs(rows) do
        list[index] = row.recipe.id
      end
      return list
    end

    it("sends each row to ranked or the right hidden bucket, ranked in payoff order", function()
      local learn = build()
      assert.are.same({ 1, 2 }, ids(learn.ranked))
      assert.are.same({ 3 }, ids(learn.hidden.missingPrice))
      assert.are.same({ 4 }, ids(learn.hidden.notProfitable))
      assert.are.same({ 5 }, ids(learn.hidden.slow))
      -- 940 profit a craft: 1000 / 940 is 2 crafts, 50000 / 940 is 54.
      assert.are.equal(2, learn.ranked[1].payoff)
      assert.are.equal(54, learn.ranked[2].payoff)
      assert.are.equal("ranked", learn.ranked[1].group)
      assert.are.equal("slow", learn.hidden.slow[1].group)
    end)

    it("never groups a recipe with no sale rate (no TSM) as slow", function()
      local learn = build({ saleRate = {} })
      assert.are.same({}, learn.hidden.slow)
      assert.are.same({ 1, 2, 5 }, ids(learn.ranked))
    end)

    it("marks tooHigh when the recipe's skill is above the profession rank, and keeps the row", function()
      local learn = build()
      local dear = learn.ranked[2]
      assert.are.equal(300, dear.skill)
      assert.is_true(dear.tooHigh)
      assert.is_false(learn.ranked[1].tooHigh)
      assert.is_false(learn.hidden.slow[1].tooHigh)
    end)

    it("sorts each hidden bucket by name", function()
      local recipes = { unlearned(7, 107, {}, "Zed"), unlearned(6, 106, {}, "Abe") }
      local learn = Learn.Build(recipes, helper.ctx({}))
      assert.are.same({ 6, 7 }, ids(learn.hidden.missingPrice))
    end)
  end)

  describe("Build with cooldown groups", function()
    local LEGIONITE, ARCANITE, MOONCLOTH = 1317279, 17187, 18560
    local COOLDOWNS = {
      [LEGIONITE] = { group = "c310", seconds = 169200 },
      [ARCANITE] = { group = "c310", seconds = 169200 },
      [MOONCLOTH] = { group = "s18560", seconds = 342000 },
    }

    local function known(id, profit, name)
      return { recipe = { id = id, name = name or ("Known " .. id) }, profit = profit }
    end

    -- Legionite makes item 201 from item 2 (10c): 10000 listed is 9490 a
    -- craft. Its recipe item 601 costs 50000. Plain makes item 202 the same way.
    -- options: { knownResults, listed, cooldowns }
    local function build(options)
      local recipes = {
        unlearned(LEGIONITE, 201, { { 2, 1 } }, "Transmute: Legionite"),
        unlearned(5, 202, { { 2, 1 } }, "Plain"),
      }
      local ctx = helper.ctx({
        auction = { [2] = 10, [201] = options.listed or 10000, [202] = 10000, [601] = 50000, [602] = 50000 },
        cooldowns = options.cooldowns or COOLDOWNS,
      })
      ctx.recipeMap = {
        [LEGIONITE] = { item = 601, skill = 300, profID = 171 },
        [5] = { item = 602, skill = 300, profID = 171 },
      }
      ctx.knownResults = options.knownResults
      return Learn.Build(recipes, ctx)
    end

    local function rowFor(learn, id)
      for _, rows in pairs({ learn.ranked, learn.hidden.missingPrice, learn.hidden.notProfitable,
        learn.hidden.slow, learn.hidden.outclassed }) do
        for _, row in ipairs(rows) do
          if row.recipe.id == id then
            return row
          end
        end
      end
    end

    it("pays off Legionite on what it earns over known Arcanite", function()
      local arcanite = known(ARCANITE, 4490, "Transmute: Arcanite")
      local row = rowFor(build({ knownResults = { arcanite } }), LEGIONITE)
      assert.are.equal("ranked", row.group)
      assert.are.equal(arcanite, row.rival)
      assert.are.equal(5000, row.marginal)
      -- 50000 / 5000 is 10 crafts; 10 x 47h is 20 days.
      assert.are.equal(10, row.payoff)
      assert.are.equal(20, row.payoffDays)
      assert.are.same(COOLDOWNS[LEGIONITE], row.cooldown)
    end)

    it("puts Legionite under outclassed when it earns no more than known Arcanite", function()
      local arcanite = known(ARCANITE, 9490, "Transmute: Arcanite")
      local learn = build({ knownResults = { arcanite } })
      assert.are.equal(1, #learn.hidden.outclassed)
      local row = learn.hidden.outclassed[1]
      assert.are.equal(LEGIONITE, row.recipe.id)
      assert.are.equal("outclassed", row.group)
      assert.are.equal(arcanite, row.rival)
      assert.are.equal(0, row.marginal)
      assert.is_nil(row.payoff)
    end)

    it("uses the full profit with no known rival and still gives payoffDays", function()
      local row = rowFor(build({}), LEGIONITE)
      assert.is_nil(row.rival)
      assert.is_nil(row.marginal)
      -- 50000 / 9490 is 6 crafts; 6 x 47h is 12 days (11.75 rounded up).
      assert.are.equal(6, row.payoff)
      assert.are.equal(12, row.payoffDays)
    end)

    it("ignores a known rival with no profit", function()
      local row = rowFor(build({ knownResults = { known(ARCANITE, nil) } }), LEGIONITE)
      assert.is_nil(row.rival)
      assert.are.equal(6, row.payoff)
    end)

    it("gives no payoffDays or cooldown to a recipe without one", function()
      local row = rowFor(build({ knownResults = { known(ARCANITE, 4490) } }), 5)
      assert.is_nil(row.cooldown)
      assert.is_nil(row.rival)
      assert.is_nil(row.payoffDays)
      assert.are.equal(6, row.payoff)
    end)

    it("keeps a money-losing cooldown recipe under notProfitable, never outclassed", function()
      local learn = build({ listed = 5, knownResults = { known(ARCANITE, 4490) } })
      assert.are.equal(LEGIONITE, learn.hidden.notProfitable[1].recipe.id)
      assert.are.same({}, learn.hidden.outclassed)
    end)

    it("never lets a rival in another group touch the row", function()
      local row = rowFor(build({ knownResults = { known(MOONCLOTH, 99999) } }), LEGIONITE)
      assert.is_nil(row.rival)
      assert.are.equal("ranked", row.group)
      assert.are.equal(6, row.payoff)
    end)

    it("behaves as before without cooldown data", function()
      local learn = build({ cooldowns = {}, knownResults = { known(ARCANITE, 9490) } })
      local row = rowFor(learn, LEGIONITE)
      assert.are.equal("ranked", row.group)
      assert.is_nil(row.cooldown)
      assert.is_nil(row.payoffDays)
      assert.are.equal(6, row.payoff)
    end)
  end)

  describe("Sort", function()
    local function row(name, payoff, profit, gold)
      return {
        recipe = { name = name },
        result = { profit = profit, cost = profit and 10, sale = profit and { price = 100 }, saleRate = nil },
        recipeCost = { gold = gold },
        payoff = payoff,
        skill = payoff,
      }
    end

    local function names(rows)
      local list = {}
      for index, r in ipairs(rows) do
        list[index] = r.recipe.name
      end
      return list
    end

    it("puts gold-priced rows first by payoff, then non-gold rows by profit", function()
      local rows = { row("A", nil, 50), row("B", 10, 20, 200), row("C", 3, 5, 15), row("D", nil, 90) }
      assert.are.same({ "C", "B", "D", "A" }, names(Learn.Sort(rows, "payoff", true)))
    end)

    it("sorts nil values last in both directions for every key", function()
      local full = {
        recipe = { name = "Full" },
        result = { profit = 5, cost = 5, sale = { price = 5 }, saleRate = 0.5 },
        recipeCost = { gold = 5 },
        payoff = 5,
        skill = 5,
      }
      local empty = { recipe = { name = "Empty" }, result = {}, recipeCost = {} }
      for _, key in ipairs({ "payoff", "recipeCost", "sale", "reagentCost", "profit", "saleRate", "skill" }) do
        for _, ascending in ipairs({ true, false }) do
          assert.are.same({ "Full", "Empty" }, names(Learn.Sort({ empty, full }, key, ascending)), key)
        end
      end
    end)

    it("reverses with ascending false", function()
      local rows = { row("B", 10, 20, 200), row("C", 3, 5, 15) }
      assert.are.same({ "B", "C" }, names(Learn.Sort(rows, "payoff", false)))
      assert.are.same({ "C", "B" }, names(Learn.Sort(rows, "name", false)))
    end)

    it("returns a new list", function()
      local rows = { row("B", 10, 20, 200), row("C", 3, 5, 15) }
      local sorted = Learn.Sort(rows, "payoff", true)
      assert.are_not.equal(rows, sorted)
      assert.are.equal("B", rows[1].recipe.name)
    end)
  end)

  describe("OwnerOf", function()
    it("returns the map's profID, and nil for a recipe missing from the map", function()
      local map = { [1] = { item = 501, profID = 333 } }
      assert.are.equal(333, Learn.OwnerOf(1, map))
      assert.is_nil(Learn.OwnerOf(2, map))
      assert.is_nil(Learn.OwnerOf(1, nil))
    end)

    it("lets Snapshot.Filter drop an Enchanting recipe leaked into an Alchemy read", function()
      local map = { [10] = { item = 510, profID = 333 }, [11] = { item = 511, profID = 171 } }
      local read = {
        { id = 10, learned = false },
        { id = 11, learned = false },
        { id = 12, learned = false },
      }
      local kept = ns.Snapshot.Filter(read, 171, {
        ownerOf = function(id) return Learn.OwnerOf(id, map) end,
        savedUnder = function() return {} end,
      })
      assert.are.same({ 11, 12 }, { kept[1].id, kept[2].id })
      assert.are.equal(2, #kept)
    end)
  end)
end)
