local helper = require("spec.helper")

describe("CraftLog", function()
  local CraftLog
  local NOW = 1000000

  local function craft(overrides)
    local c = { recipeID = 1, itemID = 100, name = "X", icon = 1, yield = 1, cost = 100 }
    for key, value in pairs(overrides or {}) do
      c[key] = value
    end
    return c
  end

  before_each(function()
    CraftLog = helper.load().CraftLog
  end)

  describe("Record", function()
    it("adds the first craft as one entry with count 1", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      assert.are.equal(1, #log)
      assert.are.equal(1, log[1].count)
      assert.are.equal(100, log[1].cost)
      assert.are.equal(NOW, log[1].at)
      assert.are.equal(1, log[1].recipeID)
      assert.are.equal(100, log[1].itemID)
      assert.are.equal("X", log[1].name)
      assert.are.equal(1, log[1].icon)
      assert.are.equal(1, log[1].yield)
    end)

    it("merges a second craft of the same recipe within 600 seconds", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft(), NOW + 30)
      assert.are.equal(1, #log)
      assert.are.equal(2, log[1].count)
      assert.are.equal(200, log[1].cost)
      assert.are.equal(NOW + 30, log[1].at)
    end)

    it("merges at exactly 600 seconds", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft(), NOW + 600)
      assert.are.equal(1, #log)
      assert.are.equal(2, log[1].count)
    end)

    it("starts a new entry, first in the list, when the gap is 601 seconds", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft({ cost = 50 }), NOW + 601)
      assert.are.equal(2, #log)
      assert.are.equal(NOW + 601, log[1].at)
      assert.are.equal(50, log[1].cost)
      assert.are.equal(NOW, log[2].at)
    end)

    it("starts a new entry for a different recipe, even within 600 seconds", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft({ recipeID = 2 }), NOW + 10)
      assert.are.equal(2, #log)
      assert.are.equal(2, log[1].recipeID)
      assert.are.equal(1, log[2].recipeID)
    end)

    it("keeps a merged cost nil when either craft's cost is nil", function()
      local unknown = craft()
      unknown.cost = nil

      local log = {}
      CraftLog.Record(log, unknown, NOW)
      CraftLog.Record(log, craft(), NOW + 10)
      assert.is_nil(log[1].cost)

      local other = {}
      CraftLog.Record(other, craft(), NOW)
      CraftLog.Record(other, unknown, NOW + 10)
      assert.is_nil(other[1].cost)
      assert.are.equal(2, other[1].count)
    end)

    it("only merges with the newest entry, never an older one", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft({ recipeID = 2 }), NOW + 10)
      CraftLog.Record(log, craft(), NOW + 20)
      assert.are.equal(3, #log)
      assert.are.equal(1, log[1].recipeID)
      assert.are.equal(1, log[1].count)
      assert.are.equal(1, log[3].count)
    end)

    it("prunes, so an old entry is gone after a new craft", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft({ recipeID = 2 }), NOW + CraftLog.MAX_AGE + 1)
      assert.are.equal(1, #log)
      assert.are.equal(2, log[1].recipeID)
    end)
  end)

  describe("Prune", function()
    it("removes entries more than 7 days old and keeps one exactly 7 days old", function()
      local log = {
        { at = NOW, recipeID = 1, count = 1, yield = 1 },
        { at = NOW - 604800, recipeID = 2, count = 1, yield = 1 },
        { at = NOW - 604801, recipeID = 3, count = 1, yield = 1 },
        { at = NOW - 900000, recipeID = 4, count = 1, yield = 1 },
      }
      CraftLog.Prune(log, NOW)
      assert.are.equal(2, #log)
      assert.are.equal(1, log[1].recipeID)
      assert.are.equal(2, log[2].recipeID)
    end)
  end)

  describe("Clear", function()
    it("empties the log in place", function()
      local log = {}
      CraftLog.Record(log, craft(), NOW)
      CraftLog.Record(log, craft({ recipeID = 2 }), NOW + 10)
      local held = log
      CraftLog.Clear(log)
      assert.are.equal(0, #held)
      assert.is_nil(next(held))
    end)
  end)

  describe("Row", function()
    local function entry(cost, count, yield)
      return { at = NOW, recipeID = 1, itemID = 100, name = "X", yield = yield, count = count, cost = cost }
    end

    it("gives costPerItem and breakEven from cost, count and yield", function()
      local row = CraftLog.Row(entry(200, 2, 1), nil, 0.95)
      assert.are.equal(100, row.costPerItem)
      assert.are.equal(106, row.breakEven)
    end)

    it("rounds costPerItem up", function()
      assert.are.equal(51, CraftLog.Row(entry(101, 1, 2), nil, 0.95).costPerItem)
    end)

    it("sets under when the listing is below break-even", function()
      assert.is_true(CraftLog.Row(entry(100, 1, 1), 105, 0.95).under)
      assert.is_false(CraftLog.Row(entry(100, 1, 1), 106, 0.95).under)
      assert.is_false(CraftLog.Row(entry(100, 1, 1), 200, 0.95).under)
    end)

    it("leaves under nil with no listing or no break-even", function()
      assert.is_nil(CraftLog.Row(entry(100, 1, 1), nil, 0.95).under)
      local row = CraftLog.Row(entry(nil, 1, 1), 50, 0.95)
      assert.is_nil(row.under)
      assert.is_nil(row.breakEven)
      assert.is_nil(row.costPerItem)
    end)
  end)
end)
