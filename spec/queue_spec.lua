local helper = require("spec.helper")

describe("Queue", function()
  local Queue

  before_each(function()
    Queue = helper.load().Queue
  end)

  -- A hand-built pick: only the fields FromPicks reads.
  local function pickFor(recipe, quantity, cost, profit)
    return { result = { recipe = recipe, cost = cost or 100 }, profit = profit or 50, quantity = quantity }
  end

  local function counts(values)
    return function(itemID) return values[itemID] end
  end

  -- Item 100 needs one of item 2 and one of item 3 from the auction house.
  local function simpleQueue(quantity)
    local recipe = helper.recipe(100, { { 2, 2 }, { 3, 1 } })
    local ctx = helper.ctx({ auction = { [2] = 10, [3] = 10 } })
    return Queue.FromPicks({ pickFor(recipe, quantity) }, ctx, 1000)
  end

  -- Item 100 needs `perCraft` of item 2, which is cheaper to craft from item
  -- 3 (`subQuantity` each, `subYield` per craft) than to buy.
  local function partQueue(quantity, perCraft, subQuantity, subYield)
    local top = helper.recipe(100, { { 2, perCraft or 1 } })
    local sub = helper.recipe(2, { { 3, subQuantity or 2 } }, subYield)
    local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { top, sub } })
    return Queue.FromPicks({ pickFor(top, quantity) }, ctx, 1000)
  end

  -- What a saved variables round trip does: rebuilds every table, and can
  -- only carry numbers, strings, booleans and tables.
  local function deepCopy(value)
    local kind = type(value)
    if kind ~= "table" then
      assert.is_true(kind == "number" or kind == "string" or kind == "boolean")
      return value
    end
    local copy = {}
    for key, inner in pairs(value) do
      copy[deepCopy(key)] = deepCopy(inner)
    end
    return copy
  end

  describe("FromPicks", function()
    it("builds one item per pick, with target from the pick and made at zero", function()
      local first = helper.recipe(100, { { 2, 1 } }, 2, "First")
      local second = helper.recipe(101, { { 2, 3 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local queue = Queue.FromPicks({ pickFor(first, 7), pickFor(second, 3) }, ctx, 1234)

      assert.are.equal(Queue.VERSION, queue.version)
      assert.are.equal(1234, queue.startedAt)
      assert.are.equal(2, #queue.items)
      local item = queue.items[1]
      assert.are.equal(100, item.recipeID)
      assert.are.equal("First", item.name)
      assert.are.equal(100, item.outputItemID)
      assert.are.equal(2, item.yield)
      assert.are.equal(7, item.quantity)
      assert.are.equal(0, item.made)
      assert.is_false(item.hasCooldown)
      assert.are.equal(101, queue.items[2].recipeID)
      assert.are.equal(3, queue.items[2].quantity)
    end)

    it("uses a target of one for a pick with no quantity", function()
      assert.are.equal(1, simpleQueue(nil).items[1].quantity)
    end)

    it("copies cost and profit per craft from the pick", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local item = Queue.FromPicks({ pickFor(recipe, 5, 120, 45) }, ctx, 0).items[1]
      assert.are.equal(120, item.costPerCraft)
      assert.are.equal(45, item.profitPerCraft)
    end)

    it("copies the profession and cooldown fields, defaulting a missing cooldown to false", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      recipe.professionID, recipe.professionName, recipe.icon = 171, "Alchemy", 12345
      recipe.hasCooldown = nil
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local item = Queue.FromPicks({ pickFor(recipe, 1) }, ctx, 0).items[1]
      assert.are.equal(171, item.professionID)
      assert.are.equal("Alchemy", item.professionName)
      assert.are.equal(12345, item.icon)
      assert.is_false(item.hasCooldown)
    end)

    it("copies the pick's cooldownGroup and sets hasCooldown for a table entry with no flag", function()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 10 }, cooldowns = { [100] = { group = "c310", seconds = 169200 } } })
      local pick = pickFor(recipe, 1)
      pick.cooldownGroup = "c310"
      local item = Queue.FromPicks({ pick }, ctx, 0).items[1]
      assert.are.equal("c310", item.cooldownGroup)
      assert.is_true(item.hasCooldown)
      assert.are.equal(1, Queue.VERSION)
    end)

    it("shares no tables with the picks: mutating a pick's recipe afterwards changes nothing in the queue", function()
      local recipe = helper.recipe(100, { { 2, 2 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local pick = pickFor(recipe, 4)
      local queue = Queue.FromPicks({ pick }, ctx, 0)

      recipe.name = "Changed"
      recipe.reagents[1].quantity = 99
      recipe.reagents[2] = { itemID = 7, quantity = 1 }
      pick.quantity = 50

      local item = queue.items[1]
      assert.are.equal("Recipe 100", item.name)
      assert.are.equal(4, item.quantity)
      assert.are.equal(1, #item.reagents)
      assert.are.equal(2, item.reagents[1].quantity)
      assert.are_not.equal(recipe.reagents, item.reagents)
      assert.are_not.equal(recipe.reagents[1], item.reagents[1])
    end)

    it("freezes a reagent's source as vendor, auction or craft at batch start", function()
      local top = helper.recipe(100, { { 2, 1 }, { 3, 1 }, { 4, 1 }, { 5, 1 } })
      local sub = helper.recipe(4, { { 3, 2 } }, 2)
      local ctx = helper.ctx({
        -- Item 5 is cheaper at auction, but a vendor sells it, so it is a vendor errand.
        auction = { [2] = 10, [3] = 10, [4] = 1000, [5] = 1 },
        vendor = { [3] = 5, [5] = 4 },
        recipes = { top, sub },
      })
      local reagents = Queue.FromPicks({ pickFor(top, 1) }, ctx, 0).items[1].reagents

      assert.are.same({ itemID = 2, quantity = 1, source = "auction" }, reagents[1])
      assert.are.same({ itemID = 3, quantity = 1, source = "vendor" }, reagents[2])
      assert.are.same({
        itemID = 4,
        quantity = 1,
        source = "craft",
        recipe = { id = 4, yield = 2, reagents = { { itemID = 3, quantity = 2, source = "vendor" } } },
      }, reagents[3])
      assert.are.same({ itemID = 5, quantity = 1, source = "vendor" }, reagents[4])
    end)

    it("keeps a craft-sourced reagent as craft after the context's prices change", function()
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local auction = { [2] = 1000, [3] = 10 }
      local ctx = helper.ctx({ auction = auction, recipes = { top, sub } })
      local queue = Queue.FromPicks({ pickFor(top, 3) }, ctx, 0)

      -- Buying item 2 is now far cheaper than crafting it.
      auction[2] = 1
      local requirements, parts = Queue.Requirements(queue)
      assert.are.equal("craft", queue.items[1].reagents[1].source)
      assert.are.equal(3, parts[2].crafts)
      assert.is_nil(requirements[2])
      assert.are.equal(6, requirements[3].quantity)
    end)

    it("does not freeze a reagent as craft through a recipe cycle", function()
      -- 100 is made from 2, and 2 is made from 100.
      local top = helper.recipe(100, { { 2, 1 } })
      local sub = helper.recipe(2, { { 100, 1 } })
      local ctx = helper.ctx({ auction = { [100] = 50, [2] = 500 }, recipes = { top, sub } })
      local reagent = Queue.FromPicks({ pickFor(top, 1) }, ctx, 0).items[1].reagents[1]

      assert.are.equal("craft", reagent.source)
      local inner = reagent.recipe.reagents[1]
      assert.are.equal(100, inner.itemID)
      assert.are.equal("auction", inner.source)
      assert.is_nil(inner.recipe)
    end)
  end)

  describe("FromPicks with overridden picks", function()
    it("a batch from overridden picks targets the override", function()
      local ns = helper.load()
      local recipe = helper.recipe(100, { { 2, 1 } })
      local ctx = helper.ctx({
        auction = { [100] = 300, [2] = 100 },
        market = { [100] = { soldPerDay = 80 } },
        maxQuantity = 20,
        overrides = { [100] = 40 },
      })
      local picks = ns.Picks.Select(ns.Profit.EvaluateAll({ recipe }, ctx), ctx)
      assert.are.equal(20, picks[1].suggested)
      local queue = ns.Queue.FromPicks(picks, ctx, 0)
      assert.are.equal(40, queue.items[1].quantity)
    end)
  end)

  describe("Find", function()
    it("finds an item and its index, and returns nil for a recipe that is not queued", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local queue = Queue.FromPicks({ pickFor(first, 1), pickFor(second, 1) }, ctx, 0)

      local item, index = Queue.Find(queue, 101)
      assert.are.equal(queue.items[2], item)
      assert.are.equal(2, index)
      assert.is_nil(Queue.Find(queue, 999))
    end)
  end)

  describe("RecordCraft", function()
    it("records a craft for a queued recipe and returns true", function()
      local queue = simpleQueue(3)
      assert.is_true(Queue.RecordCraft(queue, 100))
      assert.are.equal(1, queue.items[1].made)
      assert.are.equal(2, Queue.Remaining(queue.items[1]))
    end)

    it("ignores a craft of a recipe that is not queued and returns false", function()
      local queue = simpleQueue(3)
      assert.is_false(Queue.RecordCraft(queue, 999))
      assert.are.equal(0, queue.items[1].made)
    end)

    it("ignores a craft once made equals target and returns false", function()
      local queue = simpleQueue(1)
      assert.is_true(Queue.RecordCraft(queue, 100))
      assert.is_false(Queue.RecordCraft(queue, 100))
      assert.are.equal(1, queue.items[1].made)
    end)

    it("marks an item ready when made reaches target", function()
      local queue = simpleQueue(2)
      Queue.RecordCraft(queue, 100)
      assert.is_false(Queue.IsReady(queue.items[1]))
      Queue.RecordCraft(queue, 100)
      assert.is_true(Queue.IsReady(queue.items[1]))
    end)
  end)

  describe("SetQuantity", function()
    it("raises and lowers a target with SetQuantity", function()
      local queue = simpleQueue(5)
      assert.is_true(Queue.SetQuantity(queue, 100, 9))
      assert.are.equal(9, queue.items[1].quantity)
      assert.is_true(Queue.SetQuantity(queue, 100, 2))
      assert.are.equal(2, queue.items[1].quantity)
    end)

    it("clamps a target to at least 1 and at most 200", function()
      local queue = simpleQueue(5)
      Queue.SetQuantity(queue, 100, 0)
      assert.are.equal(1, queue.items[1].quantity)
      Queue.SetQuantity(queue, 100, -4)
      assert.are.equal(1, queue.items[1].quantity)
      Queue.SetQuantity(queue, 100, 5000)
      assert.are.equal(Queue.MAX_QUANTITY, queue.items[1].quantity)
      assert.are.equal(200, queue.items[1].quantity)
    end)

    it("clamps a target to no lower than made, which makes the item ready", function()
      local queue = simpleQueue(5)
      for _ = 1, 3 do
        Queue.RecordCraft(queue, 100)
      end
      Queue.SetQuantity(queue, 100, 1)
      assert.are.equal(3, queue.items[1].quantity)
      assert.is_true(Queue.IsReady(queue.items[1]))
    end)

    it("clamps a cooldown item's target to 1", function()
      local queue = simpleQueue(1)
      queue.items[1].hasCooldown = true
      Queue.SetQuantity(queue, 100, 6)
      assert.are.equal(1, queue.items[1].quantity)
    end)

    it("returns false from SetQuantity and Remove for a recipe that is not queued", function()
      local queue = simpleQueue(5)
      assert.is_false(Queue.SetQuantity(queue, 999, 3))
      assert.is_false(Queue.Remove(queue, 999))
      assert.are.equal(5, queue.items[1].quantity)
      assert.are.equal(1, #queue.items)
    end)
  end)

  describe("Remove and Sections", function()
    local function threeItems()
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local picks = {}
      for index, id in ipairs({ 100, 101, 102 }) do
        picks[index] = pickFor(helper.recipe(id, { { 2, 1 } }), 1)
      end
      return Queue.FromPicks(picks, ctx, 0)
    end

    it("removes an item and keeps the order of the rest", function()
      local queue = threeItems()
      assert.is_true(Queue.Remove(queue, 101))
      assert.are.equal(2, #queue.items)
      assert.are.equal(100, queue.items[1].recipeID)
      assert.are.equal(102, queue.items[2].recipeID)
    end)

    it("splits items into active and ready, each in queue order", function()
      local queue = threeItems()
      Queue.RecordCraft(queue, 101)
      local active, ready = Queue.Sections(queue)
      assert.are.equal(2, #active)
      assert.are.equal(100, active[1].recipeID)
      assert.are.equal(102, active[2].recipeID)
      assert.are.equal(1, #ready)
      assert.are.equal(queue.items[2], ready[1])
    end)
  end)

  describe("Requirements", function()
    it("lists reagents for remaining crafts only", function()
      local queue = simpleQueue(5)
      Queue.RecordCraft(queue, 100)
      Queue.RecordCraft(queue, 100)
      local requirements, parts = Queue.Requirements(queue)
      assert.are.same({ itemID = 2, quantity = 6, source = "auction" }, requirements[2])
      assert.are.same({ itemID = 3, quantity = 3, source = "auction" }, requirements[3])
      assert.are.same({}, parts)
    end)

    it("lists nothing for a ready item", function()
      local queue = simpleQueue(1)
      Queue.RecordCraft(queue, 100)
      local requirements, parts = Queue.Requirements(queue)
      assert.are.same({}, requirements)
      assert.are.same({}, parts)
    end)

    it("expands a part into its own reagents, rounding sub-crafts up by yield", function()
      -- 10 of item 2 at 4 per craft is 3 crafts, each using 2 of item 3.
      local queue = partQueue(10, 1, 2, 4)
      local requirements = Queue.Requirements(queue)
      assert.is_nil(requirements[2])
      assert.are.equal(6, requirements[3].quantity)
    end)

    it("reports each part with the number of crafts it needs", function()
      local queue = partQueue(10, 1, 2, 4)
      local _, parts = Queue.Requirements(queue)
      assert.are.same({ [2] = { itemID = 2, recipeID = 2, crafts = 3 } }, parts)
    end)

    it("subtracts parts already owned before expanding them", function()
      -- Needs 10 of item 2 and owns 4, so 6 are crafted.
      local queue = partQueue(10)
      local requirements, parts = Queue.Requirements(queue, counts({ [2] = 4 }))
      assert.are.equal(6, parts[2].crafts)
      assert.are.equal(12, requirements[3].quantity)
    end)

    it("lists the owned parts it used as a requirement, so a bank withdrawal can find them", function()
      local queue = partQueue(10)
      local requirements, parts = Queue.Requirements(queue, counts({ [2] = 25 }))
      assert.are.same({ itemID = 2, quantity = 10, source = "auction" }, requirements[2])
      assert.is_nil(requirements[3])
      assert.are.same({}, parts)
    end)

    it("does not let two items claim the same owned parts", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { first, second, sub } })
      local queue = Queue.FromPicks({ pickFor(first, 5), pickFor(second, 5) }, ctx, 0)

      local requirements, parts = Queue.Requirements(queue, counts({ [2] = 5 }))
      assert.are.equal(5, requirements[2].quantity)
      assert.are.equal(5, parts[2].crafts)
      assert.are.equal(5, requirements[3].quantity)
    end)

    it("treats a nil owned count as zero", function()
      local queue = partQueue(4)
      local requirements, parts = Queue.Requirements(queue, counts({}))
      assert.are.equal(4, parts[2].crafts)
      assert.is_nil(requirements[2])
    end)

    it("treats nothing as owned when Requirements is called without getOwned", function()
      local queue = partQueue(4)
      local requirements, parts = Queue.Requirements(queue)
      assert.are.equal(4, parts[2].crafts)
      assert.are.equal(8, requirements[3].quantity)
    end)

    it("gives ItemRequirements its own stock: two calls for two items can each claim the same owned parts", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { first, second, sub } })
      local queue = Queue.FromPicks({ pickFor(first, 5), pickFor(second, 5) }, ctx, 0)
      local getOwned = counts({ [2] = 5 })

      for _, item in ipairs(queue.items) do
        local requirements, parts = Queue.ItemRequirements(item, getOwned)
        assert.are.equal(5, requirements[2].quantity)
        assert.are.same({}, parts)
      end
    end)

    it("adds up a reagent that is both a direct reagent and reached through a part", function()
      local top = helper.recipe(100, { { 2, 1 }, { 3, 1 } })
      local sub = helper.recipe(2, { { 3, 2 } })
      local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { top, sub } })
      local queue = Queue.FromPicks({ pickFor(top, 4) }, ctx, 0)
      -- 4 direct, plus 4 crafts of item 2 at 2 each.
      assert.are.equal(12, Queue.Requirements(queue)[3].quantity)
    end)

    it("adds up a reagent shared by several items", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 3 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local queue = Queue.FromPicks({ pickFor(first, 2), pickFor(second, 2) }, ctx, 0)
      assert.are.equal(8, Queue.Requirements(queue)[2].quantity)
    end)

    it("shrinks the requirements after a recorded craft and after a lowered target", function()
      local queue = simpleQueue(5)
      assert.are.equal(10, Queue.Requirements(queue)[2].quantity)
      Queue.RecordCraft(queue, 100)
      assert.are.equal(8, Queue.Requirements(queue)[2].quantity)
      Queue.SetQuantity(queue, 100, 3)
      assert.are.equal(4, Queue.Requirements(queue)[2].quantity)
    end)
  end)

  describe("CraftableNow", function()
    it("counts crafts the bags cover from direct reagents, capped at remaining", function()
      local queue = simpleQueue(5)
      local item = queue.items[1]
      -- Two of item 2 per craft, one of item 3.
      assert.are.equal(3, Queue.CraftableNow(item, counts({ [2] = 7, [3] = 10 })))
      assert.are.equal(0, Queue.CraftableNow(item, counts({ [2] = 20 })))
      assert.are.equal(5, Queue.CraftableNow(item, counts({ [2] = 999, [3] = 999 })))
      Queue.RecordCraft(queue, 100)
      assert.are.equal(4, Queue.CraftableNow(item, counts({ [2] = 999, [3] = 999 })))
    end)

    it("returns remaining from CraftableNow for an item with no reagents", function()
      local recipe = helper.recipe(100, {})
      local queue = Queue.FromPicks({ pickFor(recipe, 4) }, helper.ctx(), 0)
      Queue.RecordCraft(queue, 100)
      assert.are.equal(3, Queue.CraftableNow(queue.items[1], counts({})))
    end)
  end)

  -- Item 100 needs one of item 2, a part crafted from one of item 4, itself
  -- a part crafted from two of item 3, bought.
  local function deepQueue(quantity)
    local top = helper.recipe(100, { { 2, 1 } })
    local mid = helper.recipe(2, { { 4, 1 } })
    local low = helper.recipe(4, { { 3, 2 } })
    local ctx = helper.ctx({ auction = { [2] = 1000, [4] = 1000, [3] = 10 }, recipes = { top, mid, low } })
    return Queue.FromPicks({ pickFor(top, quantity) }, ctx, 0)
  end

  -- Item 100 needs one each of items 4 and 5, both parts crafted from one of
  -- item 2, itself a part crafted from one of item 3.
  local function forkQueue(quantity)
    local top = helper.recipe(100, { { 4, 1 }, { 5, 1 } })
    local left = helper.recipe(4, { { 2, 1 } })
    local right = helper.recipe(5, { { 2, 1 } })
    local base = helper.recipe(2, { { 3, 1 } })
    local ctx = helper.ctx({
      auction = { [2] = 1000, [4] = 1000, [5] = 1000, [3] = 10 },
      recipes = { top, left, right, base },
    })
    return Queue.FromPicks({ pickFor(top, quantity) }, ctx, 0)
  end

  -- A kindOf stub: the kind for a node or an item, looked up by recipe ID.
  local function kinds(byRecipe)
    return function(item, node)
      return byRecipe[node and node.recipeID or item.recipeID]
    end
  end

  describe("PartsByItem", function()
    it("lists a direct part at depth 1 and its own part at depth 2, parent before child", function()
      local queue = deepQueue(3)
      local nodes = Queue.PartsByItem(queue)[100]
      assert.are.equal(2, #nodes)
      assert.are.equal(2, nodes[1].itemID)
      assert.are.equal(2, nodes[1].recipeID)
      assert.are.equal(1, nodes[1].depth)
      assert.are.equal(3, nodes[1].crafts)
      assert.are.equal(4, nodes[2].itemID)
      assert.are.equal(2, nodes[2].depth)
      assert.are.equal(3, nodes[2].crafts)
    end)

    it("sets each node's reagents to the part recipe's frozen reagents", function()
      local queue = deepQueue(3)
      local nodes = Queue.PartsByItem(queue)[100]
      local midPlan = queue.items[1].reagents[1]
      assert.are.equal(midPlan.recipe.reagents, nodes[1].reagents)
      assert.are.equal(midPlan.recipe.reagents[1].recipe.reagents, nodes[2].reagents)
      assert.are.same({ itemID = 3, quantity = 2, source = "auction" }, nodes[2].reagents[1])
    end)

    it("sums crafts per item ID over all items to equal Requirements parts crafts", function()
      -- Item 100 reaches part 2 directly and through part 4; item 101 shares
      -- part 2. Three of part 2 are owned.
      local first = helper.recipe(100, { { 2, 1 }, { 4, 1 } })
      local second = helper.recipe(101, { { 2, 2 } })
      local four = helper.recipe(4, { { 2, 1 }, { 3, 1 } })
      local two = helper.recipe(2, { { 3, 2 } }, 2)
      local ctx = helper.ctx({ auction = { [2] = 1000, [4] = 1000, [3] = 10 }, recipes = { first, second, four, two } })
      local queue = Queue.FromPicks({ pickFor(first, 4), pickFor(second, 3) }, ctx, 0)
      local getOwned = counts({ [2] = 3 })

      local sums = {}
      for _, nodes in pairs(Queue.PartsByItem(queue, getOwned)) do
        for _, node in ipairs(nodes) do
          sums[node.itemID] = (sums[node.itemID] or 0) + node.crafts
        end
      end
      local _, parts = Queue.Requirements(queue, getOwned)
      local expected = {}
      for itemID, part in pairs(parts) do
        expected[itemID] = part.crafts
      end
      assert.are.same(expected, sums)
      assert.is_not_nil(sums[2])
      assert.is_not_nil(sums[4])
    end)

    it("gives owned parts to the earlier item first", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { first, second, sub } })
      local queue = Queue.FromPicks({ pickFor(first, 5), pickFor(second, 5) }, ctx, 0)

      local byItem = Queue.PartsByItem(queue, counts({ [2] = 7 }))
      assert.is_nil(byItem[100])
      assert.are.equal(3, byItem[101][1].crafts)
    end)

    it("leaves out an item whose parts are all owned", function()
      local queue = partQueue(4)
      assert.are.same({}, Queue.PartsByItem(queue, counts({ [2] = 4 })))
    end)

    it("leaves out a ready item whose plan has a part with none owned", function()
      local queue = partQueue(2)
      Queue.RecordCraft(queue, 100)
      Queue.RecordCraft(queue, 100)
      assert.are.same({}, Queue.PartsByItem(queue, counts({})))
    end)

    it("rounds part crafts up by yield", function()
      -- 10 of item 2 at 4 per craft is 3 crafts.
      local queue = partQueue(10, 1, 2, 4)
      local node = Queue.PartsByItem(queue)[100][1]
      assert.are.equal(3, node.crafts)
      assert.are.equal(4, node.yield)
    end)

    it("gives two nodes when two reagents of one item both need the same part", function()
      local nodes = Queue.PartsByItem(forkQueue(2))[100]
      local ids, depths = {}, {}
      for index, node in ipairs(nodes) do
        ids[index] = node.itemID
        depths[index] = node.depth
      end
      assert.are.same({ 4, 2, 5, 2 }, ids)
      assert.are.same({ 1, 2, 1, 2 }, depths)
      assert.are_not.equal(nodes[2], nodes[4])
    end)
  end)

  describe("PartCraftableNow", function()
    it("is the minimum over the part's reagents of bags / quantity, capped at the node's crafts", function()
      local node = { crafts = 5, reagents = { { itemID = 3, quantity = 2 }, { itemID = 6, quantity = 1 } } }
      assert.are.equal(3, Queue.PartCraftableNow(node, counts({ [3] = 7, [6] = 10 })))
      assert.are.equal(0, Queue.PartCraftableNow(node, counts({ [3] = 7 })))
      assert.are.equal(5, Queue.PartCraftableNow(node, counts({ [3] = 999, [6] = 999 })))
    end)

    it("returns the node's crafts for a part with no reagents", function()
      assert.are.equal(4, Queue.PartCraftableNow({ crafts = 4, reagents = {} }, counts({})))
    end)

    it("on a real PartsByItem node is capped by a bag shortfall of the part's reagent", function()
      -- 10 crafts of item 2, two of item 3 each, five of item 3 in bags.
      local node = Queue.PartsByItem(partQueue(10))[100][1]
      assert.are.equal(10, node.crafts)
      assert.are.equal(2, Queue.PartCraftableNow(node, counts({ [3] = 5 })))
    end)
  end)

  describe("NextCraft", function()
    it("returns the deepest part whose kind is craft, ahead of its parent item", function()
      local queue = deepQueue(3)
      local byItem = Queue.PartsByItem(queue)
      local item, node = Queue.NextCraft(queue, byItem, kinds({ [100] = "craft", [2] = "craft", [4] = "craft" }))
      assert.are.equal(queue.items[1], item)
      assert.are.equal(byItem[100][2], node)
      assert.are.equal(2, node.depth)
    end)

    it("breaks a depth tie by list order", function()
      local queue = forkQueue(2)
      local byItem = Queue.PartsByItem(queue)
      local _, node = Queue.NextCraft(queue, byItem, kinds({ [4] = "craft", [5] = "craft" }))
      assert.are.equal(byItem[100][1], node)
      local _, deep = Queue.NextCraft(queue, byItem, kinds({ [2] = "craft" }))
      assert.are.equal(byItem[100][2], deep)
    end)

    it("skips parts and items whose kind is not craft", function()
      local queue = deepQueue(3)
      local byItem = Queue.PartsByItem(queue)
      for _, kind in ipairs({ "cooldown", "blocked", "closed", "waiting" }) do
        local item, node = Queue.NextCraft(queue, byItem, kinds({ [100] = kind, [2] = "craft", [4] = kind }))
        assert.are.equal(byItem[100][1], node)
        assert.are.equal(queue.items[1], item)
      end
    end)

    it("returns the item with a nil node when none of its parts is craft", function()
      local queue = deepQueue(3)
      local item, node = Queue.NextCraft(queue, Queue.PartsByItem(queue), kinds({ [100] = "craft", [2] = "waiting" }))
      assert.are.equal(queue.items[1], item)
      assert.is_nil(node)
    end)

    it("moves to the next item when the first has nothing craft", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 3, 1 } })
      local sub = helper.recipe(2, { { 3, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 1000, [3] = 10 }, recipes = { first, second, sub } })
      local queue = Queue.FromPicks({ pickFor(first, 2), pickFor(second, 2) }, ctx, 0)
      local byItem = Queue.PartsByItem(queue)
      local item, node = Queue.NextCraft(queue, byItem, kinds({ [100] = "waiting", [2] = "cooldown", [101] = "craft" }))
      assert.are.equal(queue.items[2], item)
      assert.is_nil(node)
    end)

    it("returns nil when nothing is craft", function()
      local queue = deepQueue(3)
      assert.is_nil(Queue.NextCraft(queue, Queue.PartsByItem(queue), kinds({})))
    end)

    it("never returns a ready item, even when the stub kindOf says craft for it", function()
      local queue = simpleQueue(1)
      Queue.RecordCraft(queue, 100)
      assert.is_nil(Queue.NextCraft(queue, Queue.PartsByItem(queue), kinds({ [100] = "craft" })))
    end)
  end)

  describe("PartsSignature", function()
    it("is equal for equal inputs and changes when a node's crafts change or a node appears or disappears", function()
      local queue = deepQueue(3)
      local base = Queue.PartsSignature(queue, Queue.PartsByItem(queue, counts({ [2] = 1 })))
      assert.are.equal(base, Queue.PartsSignature(queue, Queue.PartsByItem(queue, counts({ [2] = 1 }))))

      local fewer = Queue.PartsSignature(queue, Queue.PartsByItem(queue, counts({ [2] = 2 })))
      assert.are_not.equal(base, fewer)

      local gone = Queue.PartsSignature(queue, Queue.PartsByItem(queue, counts({ [2] = 3 })))
      assert.are.equal("", gone)
      assert.are_not.equal(fewer, gone)

      local more = Queue.PartsSignature(queue, Queue.PartsByItem(queue))
      assert.are_not.equal(base, more)
      assert.are.equal("2:2:3,4:4:3", more)
    end)
  end)

  describe("Totals", function()
    it("totals planned spend and profit, made and target crafts, and ready and total items", function()
      local first = helper.recipe(100, { { 2, 1 } })
      local second = helper.recipe(101, { { 2, 1 } })
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      local queue = Queue.FromPicks({ pickFor(first, 4, 100, 50), pickFor(second, 2, 200, 30) }, ctx, 0)
      Queue.RecordCraft(queue, 100)
      Queue.RecordCraft(queue, 101)
      Queue.RecordCraft(queue, 101)

      assert.are.same(
        { spend = 800, profit = 260, made = 3, target = 6, readyItems = 1, totalItems = 2 },
        Queue.Totals(queue)
      )
    end)
  end)

  describe("LiveProfit", function()
    local function queueOf(first, second)
      local ctx = helper.ctx({ auction = { [2] = 10 } })
      return Queue.FromPicks({
        pickFor(helper.recipe(100, { { 2, 1 } }), first, 100, 50),
        pickFor(helper.recipe(101, { { 2, 1 } }), second, 200, 30),
      }, ctx, 0)
    end

    it("prices every target craft at today's sale, against the frozen spend", function()
      local prices = { [100] = 200, [101] = 100 }
      local live = Queue.LiveProfit(queueOf(4, 2), function(itemID)
        return { price = prices[itemID] }
      end, 0.95)
      -- 4 * 190 + 2 * 95 = 950 revenue, 4 * 100 + 2 * 200 = 800 spend
      assert.are.equal(150, live)
    end)

    it("is nil when any item has no sale", function()
      local live = Queue.LiveProfit(queueOf(4, 2), function(itemID)
        if itemID == 100 then
          return { price = 200 }
        end
      end, 0.95)
      assert.is_nil(live)
    end)
  end)

  describe("ItemMoney", function()
    local item = { costPerCraft = 1000, yield = 3, quantity = 4 }

    it("gives cost, sale and profit for the whole target", function()
      local money = Queue.ItemMoney(item, { price = 500 }, 0.95)
      -- floor(500 * 3 * 0.95) = 1425 per craft
      assert.are.same({ cost = 4000, sale = 5700, profit = 1700 }, money)
    end)

    it("keeps the cost and leaves sale and profit unknown with no sale", function()
      local money = Queue.ItemMoney(item, nil, 0.95)
      assert.are.equal(4000, money.cost)
      assert.is_nil(money.sale)
      assert.is_nil(money.profit)
    end)

    it("sums to LiveProfit across items with different yields", function()
      local queue = {
        items = {
          { outputItemID = 1, costPerCraft = 1000, yield = 3, quantity = 4 },
          { outputItemID = 2, costPerCraft = 300, yield = 1, quantity = 5 },
        },
      }
      local prices = { [1] = 500, [2] = 333 }
      local function saleFor(itemID)
        return { price = prices[itemID] }
      end
      local sum = 0
      for _, entry in ipairs(queue.items) do
        sum = sum + Queue.ItemMoney(entry, saleFor(entry.outputItemID), 0.95).profit
      end
      -- item 1: 5700 - 4000 = 1700; item 2: floor(333 * 0.95) = 316, 1580 - 1500 = 80
      assert.are.equal(1780, sum)
      assert.are.equal(sum, Queue.LiveProfit(queue, saleFor, 0.95))
    end)
  end)

  describe("ListingCheck", function()
    local function item(overrides)
      local base = { costPerCraft = 100, profitPerCraft = 80, yield = 1, made = 4 }
      for key, value in pairs(overrides or {}) do
        base[key] = value
      end
      return base
    end

    local function sale(price, bait)
      return { price = price, bait = bait or false }
    end

    local function check(itemOverrides, theSale)
      return Queue.ListingCheck(item(itemOverrides), theSale, 0.95, 0.05)
    end

    it("gives spent, returns, current and planned margin", function()
      local c = check(nil, sale(200))
      assert.are.equal(400, c.spent)
      assert.are.equal(760, c.returns)
      assert.are.equal(360, c.profit)
      assert.is_near(0.9, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({}, c.reasons)
      assert.is_false(c.bait)
    end)

    it("uses the yield in returns", function()
      local c = check({ yield = 2 }, sale(200))
      assert.are.equal(400, c.spent)
      assert.are.equal(1520, c.returns)
      assert.are.equal(1120, c.profit)
      assert.is_near(2.8, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({}, c.reasons)
    end)

    it("does not nudge when the margin is below plan but healthy", function()
      local c = check(nil, sale(150))
      assert.are.equal(400, c.spent)
      assert.are.equal(568, c.returns)
      assert.are.equal(168, c.profit)
      assert.is_near(0.42, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({}, c.reasons)
    end)

    it("nudges with loss when profit is negative", function()
      local c = check(nil, sale(100))
      assert.are.equal(400, c.spent)
      assert.are.equal(380, c.returns)
      assert.are.equal(-20, c.profit)
      assert.is_near(-0.05, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({ "loss" }, c.reasons)
    end)

    it("nudges with thin when the margin is under thinMargin", function()
      local c = check(nil, sale(108))
      assert.are.equal(400, c.spent)
      assert.are.equal(408, c.returns)
      assert.are.equal(8, c.profit)
      assert.is_near(0.02, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({ "thin" }, c.reasons)
    end)

    it("nudges with bait when the sale is bait, even with a healthy margin", function()
      local c = check(nil, sale(200, true))
      assert.are.equal(400, c.spent)
      assert.are.equal(760, c.returns)
      assert.are.equal(360, c.profit)
      assert.is_near(0.9, c.margin, 1e-9)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({ "bait" }, c.reasons)
      assert.is_true(c.bait)
    end)

    it("also gives profit and margin at the usual price when the sale is bait", function()
      local c = check(nil, { price = 60, listed = 60, usual = 200, bait = true })
      assert.are.equal(-172, c.profit)
      assert.are.equal(360, c.usualProfit)
      assert.is_near(0.9, c.usualMargin, 1e-9)
    end)

    it("leaves the usual profit nil when the sale is not bait", function()
      local c = check(nil, { price = 200, listed = 200, usual = 200, bait = false })
      assert.is_nil(c.usualProfit)
      assert.is_nil(c.usualMargin)
    end)

    it("leaves returns, profit and margin nil with no sale", function()
      local c = check(nil, nil)
      assert.are.equal(400, c.spent)
      assert.is_nil(c.returns)
      assert.is_nil(c.profit)
      assert.is_nil(c.margin)
      assert.is_near(0.8, c.plannedMargin, 1e-9)
      assert.are.same({}, c.reasons)
      assert.is_false(c.bait)
    end)

    it("leaves the planned margin nil when costPerCraft is 0", function()
      local c = check({ costPerCraft = 0 }, sale(200))
      assert.are.equal(0, c.spent)
      assert.are.equal(760, c.returns)
      assert.are.equal(760, c.profit)
      assert.is_nil(c.margin)
      assert.is_nil(c.plannedMargin)
      assert.are.same({}, c.reasons)
    end)
  end)

  describe("saving", function()
    it("survives a save and load: a deep copy through plain tables is equal", function()
      local queue = partQueue(6, 2, 2, 3)
      Queue.RecordCraft(queue, 100)
      local loaded = deepCopy(queue)

      assert.are.same(queue, loaded)
      assert.are_not.equal(queue.items, loaded.items)
      local getOwned = counts({ [2] = 3 })
      local requirements, parts = Queue.Requirements(queue, getOwned)
      local loadedRequirements, loadedParts = Queue.Requirements(loaded, getOwned)
      assert.are.same(requirements, loadedRequirements)
      assert.are.same(parts, loadedParts)
      assert.is_true(Queue.RecordCraft(loaded, 100))
      assert.are.equal(1, queue.items[1].made)
    end)
  end)

  describe("parts per profession", function()
    it("freezes a part from the item's own profession index", function()
      local top = helper.recipe(100, { { 2, 1 } })
      top.professionID = 197
      local alchemy = helper.recipe(2, { { 3, 3 } })
      local tailoring = helper.recipe(2, { { 4, 1 } })
      tailoring.id = 77
      local ctx = helper.ctx({ auction = { [100] = 5000, [2] = 1000, [3] = 10, [4] = 5 } })
      ctx.recipesByOutput = nil
      ctx.recipesByOutputFor = function(professionID)
        return ({ [171] = { [2] = alchemy }, [197] = { [2] = tailoring } })[professionID] or {}
      end
      local reagent = Queue.FromPicks({ pickFor(top, 1) }, ctx, 0).items[1].reagents[1]
      assert.are.equal("craft", reagent.source)
      assert.are.equal(77, reagent.recipe.id)
      assert.are.equal(4, reagent.recipe.reagents[1].itemID)
    end)
  end)
end)
