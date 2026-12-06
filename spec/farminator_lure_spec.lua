local helper = require("spec.helper")

describe("Farminator Lure", function()
  local Lure
  local LURES = {
    [6533] = { bonus = 100, minSkill = 100 }, -- Aquadynamic Fish Attractor
    [6532] = { bonus = 75, minSkill = 100 }, -- Bright Baubles
    [7307] = { bonus = 100, minSkill = 300 },
  }

  before_each(function()
    Lure = helper.loadFarminator().Lure
  end)

  describe("Best", function()
    it("picks the biggest bonus among lures in the bags", function()
      assert.are.equal(100, Lure.Best(LURES, { [6533] = 2, [6532] = 5 }, 265))
    end)

    it("is 0 when the only lure needs more base skill than the player has", function()
      assert.are.equal(0, Lure.Best(LURES, { [7307] = 1 }, 265))
    end)
  end)

  describe("Effective", function()
    it("adds the best bag lure when none is active", function()
      local player = { skills = { fishing = 265 }, skillModifier = 15, lureActive = false, bagCounts = { [6533] = 1 } }
      assert.are.equal(265 + 15 + 100, Lure.Effective(player, LURES))
    end)

    it("adds nothing extra when a lure is active", function()
      local player = { skills = { fishing = 265 }, skillModifier = 115, lureActive = true, bagCounts = { [6533] = 1 } }
      assert.are.equal(265 + 115, Lure.Effective(player, LURES))
    end)
  end)
end)
