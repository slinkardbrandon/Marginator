local helper = require("spec.helper")

describe("CraftTime", function()
  local CraftTime

  before_each(function()
    CraftTime = helper.load().CraftTime
  end)

  local function casts(values)
    return function(recipeID) return values[recipeID] end
  end

  local function item(recipeID, quantity, made)
    return { recipeID = recipeID, quantity = quantity, made = made or 0 }
  end

  local function node(recipeID, crafts)
    return { recipeID = recipeID, crafts = crafts }
  end

  describe("NodeTime", function()
    it("is cast x crafts, and nil for a nil cast time", function()
      assert.are.equal(6000, CraftTime.NodeTime(node(2, 3), casts({ [2] = 2000 })))
      assert.is_nil(CraftTime.NodeTime(node(2, 3), casts({})))
    end)
  end)

  describe("ItemTime", function()
    it("is cast x remaining crafts plus cast x crafts for each part node", function()
      local getCast = casts({ [100] = 3000, [2] = 2000, [4] = 1000 })
      -- 4 remaining at 3s, 3 crafts at 2s, 5 crafts at 1s.
      local time = CraftTime.ItemTime(item(100, 5, 1), { node(2, 3), node(4, 5) }, getCast)
      assert.are.equal(12000 + 6000 + 5000, time)
      assert.are.equal(12000, CraftTime.ItemTime(item(100, 5, 1), nil, getCast))
    end)

    it("treats a cast time of 0 as 0, not unknown", function()
      assert.are.equal(0, CraftTime.ItemTime(item(100, 5), { node(2, 3) }, casts({ [100] = 0, [2] = 0 })))
    end)

    it("returns nil when the item's or any part's cast time is nil", function()
      assert.is_nil(CraftTime.ItemTime(item(100, 5), nil, casts({})))
      assert.is_nil(CraftTime.ItemTime(item(100, 5), { node(2, 3) }, casts({ [100] = 1000 })))
    end)
  end)

  describe("TotalTime", function()
    it("sums ItemTime over active items, returns 0 for no active items, nil if any is nil", function()
      local queue = { items = { item(100, 2), item(101, 3, 3), item(102, 1) } }
      local byItem = { [100] = { node(2, 4) } }
      local getCast = casts({ [100] = 1000, [101] = 5000, [102] = 3000, [2] = 500 })
      -- 2s + 2s for item 100, nothing for ready item 101, 3s for item 102.
      assert.are.equal(7000, CraftTime.TotalTime(queue, byItem, getCast))
      assert.are.equal(0, CraftTime.TotalTime({ items = { item(101, 3, 3) } }, {}, getCast))
      assert.are.equal(0, CraftTime.TotalTime({ items = {} }, {}, getCast))
      assert.is_nil(CraftTime.TotalTime(queue, byItem, casts({ [100] = 1000, [2] = 500 })))
    end)
  end)

  describe("Start", function()
    it("returns nil for a nil cast time or a count below 1", function()
      assert.is_nil(CraftTime.Start(100, 3, nil, 0))
      assert.is_nil(CraftTime.Start(100, 0, 1000, 0))
    end)

    it("sets endsAt to now + count x cast", function()
      assert.are.same(
        { recipeID = 100, left = 3, castMs = 2000, endsAt = 16000 },
        CraftTime.Start(100, 3, 2000, 10000)
      )
    end)
  end)

  describe("Step", function()
    it("on a matching recipe drops one craft and sets endsAt to now + (new left) x cast", function()
      local cd = CraftTime.Start(100, 3, 2000, 10000)
      local stepped = CraftTime.Step(cd, 100, 12500)
      assert.are.equal(cd, stepped)
      assert.are.equal(2, cd.left)
      assert.are.equal(16500, cd.endsAt)
    end)

    it("ignores a different recipe ID and returns cd unchanged", function()
      local cd = CraftTime.Start(100, 3, 2000, 10000)
      assert.are.equal(cd, CraftTime.Step(cd, 101, 12000))
      assert.are.same({ recipeID = 100, left = 3, castMs = 2000, endsAt = 16000 }, cd)
    end)

    it("returns nil after the last craft, and returns nil for a nil cd", function()
      local cd = CraftTime.Start(100, 1, 2000, 10000)
      assert.is_nil(CraftTime.Step(cd, 100, 12000))
      assert.is_nil(CraftTime.Step(nil, 100, 12000))
    end)
  end)

  describe("Left", function()
    it("never goes below 0", function()
      local cd = CraftTime.Start(100, 2, 1000, 0)
      assert.are.equal(1500, CraftTime.Left(cd, 500))
      assert.are.equal(0, CraftTime.Left(cd, 9000))
    end)
  end)

  describe("IsStale", function()
    it("is false until now passes endsAt + 3000, then true", function()
      local cd = CraftTime.Start(100, 1, 1000, 0)
      assert.is_false(CraftTime.IsStale(cd, 1000))
      assert.is_false(CraftTime.IsStale(cd, 4000))
      assert.is_true(CraftTime.IsStale(cd, 4001))
    end)
  end)

  describe("Format", function()
    it("renders m:ss under an hour, h:mm:ss from an hour, rounds up, and ? for nil", function()
      assert.are.equal("0:00", CraftTime.Format(0))
      assert.are.equal("0:42", CraftTime.Format(42000))
      assert.are.equal("12:05", CraftTime.Format(725000))
      assert.are.equal("1:02:03", CraftTime.Format(3723000))
      assert.are.equal("0:42", CraftTime.Format(41001))
      assert.are.equal("?", CraftTime.Format(nil))
    end)
  end)
end)
