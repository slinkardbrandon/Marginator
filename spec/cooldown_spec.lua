local helper = require("spec.helper")

describe("Cooldown", function()
  local Cooldown

  before_each(function()
    Cooldown = helper.load().Cooldown
  end)

  local ARCANITE = { group = "c310", seconds = 169200 }
  local MOONCLOTH = { group = "s18560", seconds = 342000 }

  describe("Merge", function()
    it("replaces a generated entry with an override, removes one set to false, and changes neither input", function()
      local generated = { [17187] = ARCANITE, [18560] = MOONCLOTH, [11480] = { group = "s11480", seconds = 3600 } }
      local overrides = { [11480] = { group = "c-gold", seconds = 3600 }, [18560] = false }
      local merged = Cooldown.Merge(generated, overrides)
      assert.are.same({ [17187] = ARCANITE, [11480] = { group = "c-gold", seconds = 3600 } }, merged)
      assert.are.same({ group = "s11480", seconds = 3600 }, generated[11480])
      assert.are.same(MOONCLOTH, generated[18560])
      assert.are.same({ [11480] = { group = "c-gold", seconds = 3600 }, [18560] = false }, overrides)
    end)

    it("returns a copy of the generated table with nil overrides", function()
      local generated = { [17187] = ARCANITE }
      local merged = Cooldown.Merge(generated, nil)
      assert.are.same(generated, merged)
      assert.are_not.equal(generated, merged)
    end)

    it("takes nil generated data", function()
      assert.are.same({}, Cooldown.Merge(nil, nil))
      assert.are.same({ [1] = ARCANITE }, Cooldown.Merge(nil, { [1] = ARCANITE, [2] = false }))
    end)
  end)

  describe("Of", function()
    it("returns the entry, or nil without one or without a table", function()
      local cooldowns = { [17187] = ARCANITE }
      assert.are.same(ARCANITE, Cooldown.Of(17187, cooldowns))
      assert.is_nil(Cooldown.Of(1, cooldowns))
      assert.is_nil(Cooldown.Of(17187, nil))
    end)
  end)

  describe("Has", function()
    it("is true for a hasCooldown recipe with no entry and for an entry with no flag", function()
      local cooldowns = { [17187] = ARCANITE }
      assert.is_true(Cooldown.Has({ id = 5, hasCooldown = true }, cooldowns))
      assert.is_true(Cooldown.Has({ id = 17187, hasCooldown = false }, cooldowns))
      assert.is_false(Cooldown.Has({ id = 5, hasCooldown = false }, cooldowns))
      assert.is_false(Cooldown.Has({ id = 5 }, nil))
    end)
  end)

  describe("GroupOf", function()
    it("returns the entry's group, and nil for a hasCooldown-only recipe", function()
      local cooldowns = { [17187] = ARCANITE }
      assert.are.equal("c310", Cooldown.GroupOf({ id = 17187 }, cooldowns))
      assert.is_nil(Cooldown.GroupOf({ id = 5, hasCooldown = true }, cooldowns))
      assert.is_nil(Cooldown.GroupOf({ id = 17187 }, nil))
    end)
  end)

  describe("BestKnown", function()
    local cooldowns = {
      [1] = { group = "c310", seconds = 169200 },
      [2] = { group = "c310", seconds = 82800 },
      [3] = { group = "c310", seconds = 82800 },
      [4] = { group = "s18560", seconds = 342000 },
    }

    local function result(id, profit, name)
      return { recipe = { id = id, name = name or ("R" .. id) }, profit = profit }
    end

    it("picks the highest profit per group and skips nil profit or no group", function()
      local best = Cooldown.BestKnown({
        result(1, 500), result(2, 900), result(3, nil), result(9, 5000),
      }, cooldowns)
      assert.are.equal(2, best.c310.recipe.id)
      assert.is_nil(best.s9)
      local count = 0
      for _ in pairs(best) do
        count = count + 1
      end
      assert.are.equal(1, count)
    end)

    it("keeps groups apart", function()
      local best = Cooldown.BestKnown({ result(1, 9000), result(4, 10) }, cooldowns)
      assert.are.equal(1, best.c310.recipe.id)
      assert.are.equal(4, best.s18560.recipe.id)
    end)

    it("breaks ties by name, then recipe ID", function()
      local best = Cooldown.BestKnown({ result(2, 100, "B"), result(1, 100, "A") }, cooldowns)
      assert.are.equal(1, best.c310.recipe.id)
      best = Cooldown.BestKnown({ result(3, 100, "Same"), result(2, 100, "Same") }, cooldowns)
      assert.are.equal(2, best.c310.recipe.id)
    end)

    it("returns an empty table for nil results", function()
      assert.are.same({}, Cooldown.BestKnown(nil, cooldowns))
    end)
  end)

  describe("Days", function()
    it("rounds crafts times length up to whole days", function()
      assert.are.equal(20, Cooldown.Days(10, 169200))
      assert.is_nil(Cooldown.Days(nil, 169200))
      assert.is_nil(Cooldown.Days(10, nil))
      assert.are.equal(0, Cooldown.Days(0, 169200))
    end)
  end)
end)
