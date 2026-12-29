local helper = require("spec.helper")

describe("Rank", function()
  local Rank

  before_each(function()
    Rank = helper.load().Rank
  end)

  local function result(name, fields)
    local r = { recipe = { name = name }, status = "profit" }
    for key, value in pairs(fields or {}) do
      r[key] = value
    end
    return r
  end

  local function names(results)
    local list = {}
    for i, r in ipairs(results) do
      list[i] = r.recipe.name
    end
    return list
  end

  describe("Partition", function()
    it("separates cooldown recipes from repeatable ones, keeping order", function()
      local transmute = result("Transmute", { profit = 50 })
      transmute.recipe.hasCooldown = true
      local second = result("Second transmute", { profit = 10 })
      second.recipe.hasCooldown = true
      local input = {
        result("Potion", { profit = 5 }),
        transmute,
        result("Elixir", { profit = 9 }),
        second,
      }
      local limited, repeatable = Rank.Partition(input)
      assert.are.same({ "Transmute", "Second transmute" }, names(limited))
      assert.are.same({ "Potion", "Elixir" }, names(repeatable))
    end)

    it("returns two empty lists for an empty input", function()
      local limited, repeatable = Rank.Partition({})
      assert.are.same({}, limited)
      assert.are.same({}, repeatable)
    end)
  end)

  describe("Arrange", function()
    local function input()
      return {
        result("DeadLoss", { profit = -1, status = "loss", slow = true }),
        result("SlowBig", { profit = 90, slow = true }),
        result("NoPrice", { status = "unknown" }),
        result("GoodSmall", { profit = 5 }),
        result("Loss", { profit = -20, status = "loss" }),
        result("SlowThin", { profit = 2, status = "thin", slow = true }),
        result("GoodBig", { profit = 50 }),
      }
    end

    it("puts slow but profitable recipes after the ones that sell", function()
      local worth = Rank.Arrange(input(), "profit", true)
      assert.are.same({ "GoodBig", "GoodSmall", "SlowBig", "SlowThin" }, names(worth))
    end)

    it("puts losses, then slow losses, then unknown recipes in the second list", function()
      local _, notWorth = Rank.Arrange(input(), "profit", true)
      assert.are.same({ "Loss", "DeadLoss", "NoPrice" }, names(notWorth))
    end)

    it("keeps the tiers when the sort direction flips", function()
      local worth, notWorth = Rank.Arrange(input(), "profit", false)
      assert.are.same({ "GoodSmall", "GoodBig", "SlowThin", "SlowBig" }, names(worth))
      assert.are.same({ "Loss", "DeadLoss", "NoPrice" }, names(notWorth))
    end)

    it("keeps the tiers when sorting by name", function()
      local worth = Rank.Arrange(input(), "name", false)
      assert.are.same({ "GoodBig", "GoodSmall", "SlowBig", "SlowThin" }, names(worth))
    end)

    it("returns two empty lists for an empty input", function()
      local worth, notWorth = Rank.Arrange({}, "profit", true)
      assert.are.same({}, worth)
      assert.are.same({}, notWorth)
    end)
  end)

  describe("Sort", function()
    it("sorts by the key descending", function()
      local sorted = Rank.Sort({
        result("Low", { profit = 1 }),
        result("High", { profit = 9 }),
        result("Mid", { profit = 5 }),
      }, "profit", true)
      assert.are.same({ "High", "Mid", "Low" }, names(sorted))
    end)

    it("sorts by the key ascending", function()
      local sorted = Rank.Sort({
        result("Low", { profit = 1 }),
        result("High", { profit = 9 }),
        result("Mid", { profit = 5 }),
      }, "profit", false)
      assert.are.same({ "Low", "Mid", "High" }, names(sorted))
    end)

    it("sorts negative values below positive ones", function()
      local sorted = Rank.Sort({
        result("Loss", { profit = -5, status = "loss" }),
        result("Gain", { profit = 5 }),
      }, "profit", true)
      assert.are.same({ "Gain", "Loss" }, names(sorted))
    end)

    it("sorts by recipe name for the name key", function()
      local input = {
        result("Cherry", { profit = 1 }),
        result("Apple", { profit = 2 }),
        result("Banana", { profit = 3 }),
      }
      assert.are.same({ "Apple", "Banana", "Cherry" }, names(Rank.Sort(input, "name", false)))
      assert.are.same({ "Cherry", "Banana", "Apple" }, names(Rank.Sort(input, "name", true)))
    end)

    it("puts results with a nil sort value after results with a value, by profit descending", function()
      local input = {
        result("RateHigh", { profit = 20, saleRate = 0.9 }),
        result("NoRateLow", { profit = 5 }),
        result("NoRateHigh", { profit = 9 }),
        result("RateLow", { profit = 6, saleRate = 0.3 }),
      }
      assert.are.same(
        { "RateHigh", "RateLow", "NoRateHigh", "NoRateLow" },
        names(Rank.Sort(input, "saleRate", true))
      )
      assert.are.same(
        { "RateLow", "RateHigh", "NoRateHigh", "NoRateLow" },
        names(Rank.Sort(input, "saleRate", false))
      )
    end)

    it("keeps unknown recipes last for every sort key and direction, ordered by name", function()
      local input = {
        result("Zed", { status = "unknown", saleRate = 0.9 }),
        result("Known", { cost = 10, profit = 5, margin = 0.5, saleRate = 0.1 }),
        result("Alpha", { status = "unknown", cost = 99, saleRate = 0.8 }),
        result("Other", { cost = 35, profit = 7, margin = 0.2, saleRate = 0.3 }),
      }
      for _, key in ipairs({ "cost", "profit", "margin", "saleRate", "name" }) do
        for _, descending in ipairs({ true, false }) do
          local sorted = names(Rank.Sort(input, key, descending))
          assert.are.equal("Alpha", sorted[3])
          assert.are.equal("Zed", sorted[4])
        end
      end
    end)

    it("breaks ties by recipe name ascending in both directions", function()
      local input = {
        result("Beta", { profit = 5 }),
        result("Alpha", { profit = 5 }),
        result("Top", { profit = 9 }),
      }
      assert.are.same({ "Top", "Alpha", "Beta" }, names(Rank.Sort(input, "profit", true)))
      assert.are.same({ "Alpha", "Beta", "Top" }, names(Rank.Sort(input, "profit", false)))
    end)

    it("breaks ties by name among results with a nil sort value", function()
      local input = {
        result("Beta", { profit = 5 }),
        result("Alpha", { profit = 5 }),
      }
      assert.are.same({ "Alpha", "Beta" }, names(Rank.Sort(input, "saleRate", true)))
    end)

    it("does not mutate the input table", function()
      local input = {
        result("Low", { profit = 1 }),
        result("High", { profit = 9 }),
      }
      local sorted = Rank.Sort(input, "profit", true)
      assert.are_not.equal(input, sorted)
      assert.are.same({ "Low", "High" }, names(input))
      assert.are.same({ "High", "Low" }, names(sorted))
    end)

    it("returns an empty table for an empty list", function()
      assert.are.same({}, Rank.Sort({}, "profit", true))
    end)
  end)

  describe("Rows", function()
    -- Recipe names, with dividers as "-- label".
    local function lines(rows)
      local list = {}
      for i, row in ipairs(rows) do
        list[i] = row.divider and "-- " .. row.label or row.recipe.name
      end
      return list
    end

    local function cooldown(name, fields)
      local r = result(name, fields)
      r.recipe.hasCooldown = true
      return r
    end

    it("puts cooldown recipes first, then Repeatable, then Losses and unpriced", function()
      local rows = Rank.Rows({
        result("NoPrice", { status = "unknown" }),
        result("Potion", { profit = 5 }),
        cooldown("BadTransmute", { profit = -3, status = "loss" }),
        result("Loss", { profit = -20, status = "loss" }),
        result("Elixir", { profit = 50 }),
        cooldown("Transmute", { profit = 1 }),
      }, "profit", true)
      assert.are.same({
        "Transmute", "BadTransmute",
        "-- Repeatable", "Elixir", "Potion",
        "-- Losses and unpriced", "Loss", "NoPrice",
      }, lines(rows))
    end)

    it("adds no divider above an empty section", function()
      local transmute = cooldown("Transmute", { profit = 1 })
      local potion = result("Potion", { profit = 5 })
      local loss = result("Loss", { profit = -20, status = "loss" })
      assert.are.same({}, lines(Rank.Rows({}, "profit", true)))
      assert.are.same({ "Transmute" }, lines(Rank.Rows({ transmute }, "profit", true)))
      assert.are.same({ "Potion" }, lines(Rank.Rows({ potion }, "profit", true)))
      assert.are.same({ "Loss" }, lines(Rank.Rows({ loss }, "profit", true)))
      assert.are.same({ "Transmute", "-- Repeatable", "Loss" }, lines(Rank.Rows({ transmute, loss }, "profit", true)))
    end)
  end)

  describe("Sort by skillUp", function()
    it("puts the best chance first, for unpriced recipes too", function()
      local function skill(name, level, status)
        local r = result(name, { profit = status ~= "unknown" and 1 or nil, status = status })
        r.recipe.skillUp = level
        return r
      end
      local list = {
        skill("A", nil, "profit"), skill("B", 3, "profit"),
        skill("C", nil, "unknown"), skill("D", 1, "unknown"), skill("E", 3, "unknown"),
      }
      assert.are.same({ "B", "A", "E", "D", "C" }, names(Rank.Sort(list, "skillUp", true)))
      assert.are.same({ "A", "B", "C", "D", "E" }, names(Rank.Sort(list, "skillUp", false)))
    end)
  end)

  describe("Sort by profession", function()
    it("sorts on the recipe's professionName", function()
      local a = result("A", { profit = 1 })
      a.recipe.professionName = "Tailoring"
      local b = result("B", { profit = 1 })
      b.recipe.professionName = "Alchemy"
      assert.are.same({ "B", "A" }, names(Rank.Sort({ a, b }, "profession", false)))
      assert.are.same({ "A", "B" }, names(Rank.Sort({ a, b }, "profession", true)))
    end)
  end)
end)
