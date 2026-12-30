local helper = require("spec.helper")

describe("Pane", function()
  local ns, Pane

  local TEARS, VIAL, GIFT = 8839, 8925, 9088
  local COOKING, ALCHEMY = 185, 171
  local AFTER_CUT = 0.95

  before_each(function()
    ns = helper.load()
    Pane = ns.Pane
  end)

  local function counts(map)
    return function(itemID) return map[itemID] end
  end

  -- The sale price rule on a list of listings alone.
  local function saleFrom(prices)
    return function(itemID) return ns.Price.Sell(prices[itemID]) end
  end

  local function recipe(overrides)
    local base = {
      id = 11466,
      outputItemID = GIFT,
      yield = 1,
      reagents = { { itemID = TEARS, quantity = 2 }, { itemID = VIAL, quantity = 1 } },
    }
    for key, value in pairs(overrides or {}) do
      base[key] = value
    end
    return base
  end

  local function evaluate(prices, vendor, recipeOverrides)
    return ns.Profit.Evaluate(recipe(recipeOverrides), {
      getAuctionPrice = counts(prices),
      getSale = saleFrom(prices),
      getVendorPrice = counts(vendor or {}),
      getSaleRate = function() return nil end,
      afterCut = AFTER_CUT,
      thinMargin = 0.05,
      maxDepth = 5,
    })
  end

  describe("Max", function()
    it("is the lowest number of crafts any one reagent covers", function()
      assert.are.equal(3, Pane.Max(recipe(), counts({ [TEARS] = 7, [VIAL] = 20 })))
      assert.are.equal(2, Pane.Max(recipe(), counts({ [TEARS] = 40, [VIAL] = 2 })))
    end)

    it("is 0 when a reagent is missing", function()
      assert.are.equal(0, Pane.Max(recipe(), counts({ [VIAL] = 20 })))
    end)

    it("is 0 for a recipe with no reagents listed", function()
      assert.are.equal(0, Pane.Max(recipe({ reagents = {} }), counts({})))
    end)

    it("is 1 for a cooldown recipe with bags for more", function()
      assert.are.equal(1, Pane.Max(recipe({ hasCooldown = true }), counts({ [TEARS] = 40, [VIAL] = 20 })))
    end)
  end)

  it("Quantity reads a number, and anything unusable as 1", function()
    assert.are.equal(12, Pane.Quantity("12"))
    assert.are.equal(1, Pane.Quantity(""))
    assert.are.equal(1, Pane.Quantity("0"))
    assert.are.equal(1, Pane.Quantity("abc"))
  end)

  describe("Action", function()
    local function action(overrides)
      local facts = {
        professionOpen = true,
        professionName = "Cooking",
        canOpen = true,
        inCombat = false,
        busy = false,
        max = 5,
        typed = 3,
        onCooldown = false,
        missing = nil,
      }
      for key, value in pairs(overrides or {}) do
        facts[key] = value
      end
      return Pane.Action(facts)
    end

    it("crafts the typed number, or only what the bags cover", function()
      assert.same({ kind = "craft", text = "Craft 3", enabled = true, count = 3 }, action())
      assert.same({ kind = "craft", text = "Craft 2", enabled = true, count = 2 }, action({ max = 2 }))
    end)

    it("offers to open a closed profession, even with reagents missing", function()
      assert.same({ kind = "open", text = "Open Cooking", enabled = true },
        action({ professionOpen = false, max = 0 }))
      local facts = { professionOpen = false, canOpen = true, max = 0, typed = 1 }
      assert.are.equal("Open profession", Pane.Action(facts).text)
    end)

    it("cannot open in combat, or with no spell known", function()
      assert.is_false(action({ professionOpen = false, inCombat = true }).enabled)
      assert.is_false(action({ professionOpen = false, canOpen = false }).enabled)
      -- Exactly false: SetEnabled gets it.
      assert.is_false(Pane.Action({ professionOpen = false, max = 0, typed = 1 }).enabled)
    end)

    it("is disabled while a craft runs", function()
      assert.same({ kind = "busy", text = "Crafting", enabled = false }, action({ busy = true, max = 0 }))
    end)

    it("says why it cannot craft: reagents, then a cooldown, then what is not nearby", function()
      assert.same({ kind = "reagents", text = "Missing reagents", enabled = false },
        action({ max = 0, onCooldown = true, missing = "Anvil" }))
      assert.same({ kind = "cooldown", text = "On cooldown", enabled = false },
        action({ onCooldown = true, missing = "Anvil" }))
      assert.same({ kind = "blocked", text = "Needs Anvil", enabled = false }, action({ missing = "Anvil" }))
    end)
  end)

  describe("Reagents", function()
    it("scales the need with the quantity, not the have number", function()
      local result = evaluate({ [TEARS] = 100, [VIAL] = 10, [GIFT] = 1000 })
      local stock = counts({ [TEARS] = 5, [VIAL] = 20 })
      local one = Pane.Reagents(result, 1, stock, stock)
      local six = Pane.Reagents(result, 6, stock, stock)
      assert.same({ itemID = TEARS, need = 2, inBags = 5, inBank = 0, unitCost = 100, source = "auction",
        enough = true }, one[1])
      assert.are.equal(12, six[1].need)
      assert.are.equal(5, six[1].inBags)
      assert.is_false(six[1].enough)
      assert.are.equal(VIAL, six[2].itemID)
      assert.is_true(six[2].enough)
    end)

    it("shows bank stock apart, and does not count it as enough", function()
      local result = evaluate({})
      local rows = Pane.Reagents(result, 1, counts({ [TEARS] = 9 }), counts({ [TEARS] = 1, [VIAL] = 3 }))
      assert.are.equal(1, rows[1].inBags)
      assert.are.equal(8, rows[1].inBank)
      assert.is_false(rows[1].enough)
      -- The two counts can disagree for a moment.
      assert.are.equal(0, rows[2].inBank)
    end)
  end)

  describe("Summary", function()
    it("gives cost, sale, profit and margin per item", function()
      local summary = Pane.Summary(evaluate({ [TEARS] = 100, [VIAL] = 10, [GIFT] = 1000 }), AFTER_CUT)
      assert.are.equal(210, summary.costPerItem)
      assert.are.equal(1000, summary.salePrice)
      assert.are.equal(740, summary.profitPerItem)
      assert.is_true(math.abs(summary.margin - 740 / 210) < 1e-9)
    end)

    it("leaves cost, profit and margin nil when a reagent has no price", function()
      local summary = Pane.Summary(evaluate({ [VIAL] = 10, [GIFT] = 1000 }), AFTER_CUT)
      assert.is_nil(summary.costPerItem)
      assert.is_nil(summary.profitPerItem)
      assert.is_nil(summary.margin)
      assert.are.equal(1000, summary.salePrice)
    end)

    it("still gives the cost when the sale price is unknown", function()
      local summary = Pane.Summary(evaluate({ [TEARS] = 100, [VIAL] = 10 }), AFTER_CUT)
      assert.are.equal(210, summary.costPerItem)
      assert.is_nil(summary.salePrice)
      assert.is_nil(summary.profitPerItem)
      assert.is_nil(summary.margin)
    end)
  end)

  describe("SearchItems", function()
    it("holds the output first, then the reagents with what they need", function()
      assert.same({ { itemID = GIFT }, { itemID = TEARS, quantity = 6 }, { itemID = VIAL, quantity = 3 } },
        Pane.SearchItems(evaluate({}), 3, counts({})))
    end)

    it("leaves out what a vendor sells, even when an auction is cheaper, but never the output", function()
      local vendor = { [VIAL] = 20, [GIFT] = 5000 }
      local result = evaluate({ [TEARS] = 100, [VIAL] = 10, [GIFT] = 1000 }, vendor)
      assert.are.equal("auction", result.reagents[2].source)
      assert.same({ { itemID = GIFT }, { itemID = TEARS, quantity = 2 } },
        Pane.SearchItems(result, 1, counts(vendor)))
    end)

    it("searches an item that is both output and reagent once", function()
      local reagents = { { itemID = GIFT, quantity = 1 }, { itemID = TEARS, quantity = 1 } }
      local result = evaluate({}, nil, { reagents = reagents })
      assert.same({ { itemID = GIFT }, { itemID = TEARS, quantity = 1 } },
        Pane.SearchItems(result, 1, counts({})))
    end)
  end)

  it("drops the recipe only when landing on another profession", function()
    assert.is_false(Pane.KeepOnLand({ kind = "profession", professionID = ALCHEMY }, COOKING))
    assert.is_true(Pane.KeepOnLand({ kind = "profession", professionID = COOKING }, COOKING))
    assert.is_true(Pane.KeepOnLand({ kind = "all" }, COOKING))
    assert.is_true(Pane.KeepOnLand({ kind = "queue" }, COOKING))
    assert.is_true(Pane.KeepOnLand({ kind = "history" }, COOKING))
  end)

  describe("Result", function()
    local ctx
    local function noParts() return {} end

    before_each(function()
      local listings = { [GIFT] = 1000, [TEARS] = 100, [VIAL] = 20 }
      ctx = {
        getAuctionPrice = counts(listings),
        getSale = saleFrom(listings),
        getVendorPrice = counts({}),
        getSaleRate = counts({}),
        recipesByOutput = {},
        afterCut = AFTER_CUT,
        thinMargin = 0.05,
        slowSaleRate = 0.4,
        maxDepth = 5,
      }
    end)

    it("prices the recipe with this ID", function()
      local recipes = { recipe({ id = 1, outputItemID = VIAL }), recipe() }
      local result = Pane.Result(recipes, 11466, noParts, ctx)
      assert.are.equal(recipes[2], result.recipe)
      assert.are.equal(220, result.cost)
    end)

    it("costs parts by the recipes it is given, not the ranking's", function()
      local part = recipe({ id = 2, outputItemID = TEARS, reagents = { { itemID = VIAL, quantity = 1 } } })
      local function parts() return { [TEARS] = part } end
      assert.are.equal(60, Pane.Result({ recipe() }, 11466, parts, ctx).cost)
      assert.is_nil(ctx.recipesByOutputFor)
    end)

    it("is nil for a recipe that is not in the list", function()
      assert.is_nil(Pane.Result({ recipe() }, 999, noParts, ctx))
    end)
  end)

  describe("width", function()
    local NEEDED, SCREEN, MIN = 660, 1000, 460

    it("widens a narrow hub to exactly what is needed", function()
      local width, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      assert.are.equal(NEEDED, width)
      assert.same({ before = 500, at = NEEDED }, widened)
    end)

    it("leaves a wide hub alone, and never passes the screen width", function()
      local width, widened = Pane.Widen(800, NEEDED, SCREEN, nil)
      assert.are.equal(800, width)
      assert.is_nil(widened)
      assert.are.equal(600, (Pane.Widen(500, NEEDED, 600, nil)))
    end)

    it("saves the player's own width while widened, and the real one after a resize", function()
      local width, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      assert.are.equal(500, Pane.SavedWidth(width, widened))
      assert.are.equal(720, Pane.SavedWidth(720, widened))
      assert.are.equal(500, Pane.SavedWidth(500, nil))
    end)

    it("restores the earlier width on close, but keeps one the player set", function()
      local width, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      assert.are.equal(500, Pane.CloseWidth(width, widened, MIN))
      assert.are.equal(500, Pane.CloseWidth(width + 0.6, widened, MIN))
      assert.are.equal(500, Pane.CloseWidth(width - 0.6, widened, MIN))
      assert.are.equal(661, Pane.CloseWidth(661, widened, MIN))
    end)

    it("restores the first width after widening twice", function()
      local width, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      width, widened = Pane.Widen(width, 750, SCREEN, widened)
      assert.are.equal(750, width)
      assert.are.equal(500, Pane.CloseWidth(width, widened, MIN))
    end)

    it("restores the width from just before the only call that widened", function()
      local width, widened = Pane.Widen(700, NEEDED, SCREEN, nil)
      width, widened = Pane.Widen(width, 750, SCREEN, widened)
      assert.are.equal(750, width)
      assert.are.equal(700, Pane.CloseWidth(width, widened, MIN))
    end)

    it("forgets the first width once the player resized between two widenings", function()
      local _, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      local width
      width, widened = Pane.Widen(700, 750, SCREEN, widened)
      assert.are.equal(700, Pane.CloseWidth(width, widened, MIN))
    end)

    it("never closes below the current minimum width", function()
      local width, widened = Pane.Widen(500, NEEDED, SCREEN, nil)
      assert.are.equal(550, Pane.CloseWidth(width, widened, 550))
    end)
  end)
end)
