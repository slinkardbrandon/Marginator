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

  describe("DefaultKey", function()
    it("picks score when any result has a score", function()
      local results = {
        result("A", { profit = 10 }),
        result("B", { profit = 5, score = 2 }),
      }
      assert.are.equal("score", Rank.DefaultKey(results))
    end)

    it("picks profit when no result has a score", function()
      local results = {
        result("A", { profit = 10, saleRate = 0.5 }),
        result("B", { profit = 5 }),
      }
      assert.are.equal("profit", Rank.DefaultKey(results))
    end)

    it("picks profit for an empty list", function()
      assert.are.equal("profit", Rank.DefaultKey({}))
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
        result("ScoreHigh", { profit = 20, score = 10 }),
        result("NoScoreLow", { profit = 5 }),
        result("NoScoreHigh", { profit = 9 }),
        result("ScoreLow", { profit = 6, score = 3 }),
      }
      assert.are.same(
        { "ScoreHigh", "ScoreLow", "NoScoreHigh", "NoScoreLow" },
        names(Rank.Sort(input, "score", true))
      )
      assert.are.same(
        { "ScoreLow", "ScoreHigh", "NoScoreHigh", "NoScoreLow" },
        names(Rank.Sort(input, "score", false))
      )
    end)

    it("keeps unknown recipes last for every sort key and direction, ordered by name", function()
      local input = {
        result("Zed", { status = "unknown", saleRate = 0.9 }),
        result("Known", { profit = 5, margin = 0.5, saleRate = 0.1, score = 0.5 }),
        result("Alpha", { status = "unknown", saleRate = 0.8 }),
        result("Other", { profit = 7, margin = 0.2, saleRate = 0.3, score = 2.1 }),
      }
      for _, key in ipairs({ "score", "profit", "margin", "saleRate", "name" }) do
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
      assert.are.same({ "Alpha", "Beta" }, names(Rank.Sort(input, "score", true)))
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
end)
