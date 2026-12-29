local helper = require("spec.helper")
local game = require("spec.data.game")

-- Golden: pins what Data/Recipes returns from the stub game API. Expected
-- values are worked out by hand from spec/data/game.lua.
describe("Recipes (golden)", function()
  local ns, w

  before_each(function()
    w = game.install()
    ns = helper.loadAddon()
    game.wire(ns)
  end)

  after_each(function()
    game.clear()
  end)

  describe("ReadOne", function()
    it("reads basic reagents only, and an item ID output", function()
      assert.same({
        id = 17635,
        name = "Flask of the Titans",
        icon = 134829,
        outputItemID = 13510,
        yield = 1,
        learned = true,
        reagents = {
          { itemID = 8846, quantity = 20 },
          { itemID = 13423, quantity = 6 },
          { itemID = 13468, quantity = 1 },
          { itemID = 8925, quantity = 1 },
        },
        onCooldown = false,
        hasCooldown = false,
      }, ns.Recipes.ReadOne(17635))
    end)

    it("reads a hyperlink output and a running cooldown, and remembers it", function()
      assert.same({
        id = 17187,
        name = "Transmute: Arcanite",
        icon = 132841,
        outputItemID = 12360,
        yield = 1,
        learned = true,
        reagents = { { itemID = 12359, quantity = 1 }, { itemID = 12363, quantity = 1 } },
        onCooldown = true,
        hasCooldown = true,
      }, ns.Recipes.ReadOne(17187))
      assert.is_true(_G.MarginatorDB.cooldownRecipes[17187])
    end)

    it("infers a cooldown from the spell's base cooldown, and yield 1 by default", function()
      local recipe = ns.Recipes.ReadOne(11479)
      assert.equal(3577, recipe.outputItemID)
      assert.equal(1, recipe.yield)
      assert.is_false(recipe.onCooldown)
      assert.is_true(recipe.hasCooldown)
    end)

    it("infers a cooldown seen before or listed in the cooldown table", function()
      _G.MarginatorDB.cooldownRecipes[17635] = true
      assert.is_true(ns.Recipes.ReadOne(17635).hasCooldown)
      _G.MarginatorDB.cooldownRecipes[17635] = nil
      ns.cooldowns = { [17635] = { "flask", 3600 } }
      assert.is_true(ns.Recipes.ReadOne(17635).hasCooldown)
    end)

    it("is nil for a recipe that makes no item or that the client does not know", function()
      assert.is_nil(ns.Recipes.ReadOne(99999))
      assert.is_nil(ns.Recipes.ReadOne(424242))
    end)
  end)

  it("Read keeps learned recipes that read, tagged with the parent profession", function()
    local recipes = ns.Recipes.Read()
    local ids = {}
    for index, recipe in ipairs(recipes) do
      ids[index] = recipe.id
      assert.equal(171, recipe.professionID)
      assert.equal("Alchemy", recipe.professionName)
    end
    assert.same({ 17635, 17187, 11479 }, ids)
  end)

  it("Read marks what can still raise the skill, and nothing at the cap", function()
    w.recipes[17635].info.relativeDifficulty = 1
    assert.is_nil(ns.Recipes.Read()[1].skillUp)
    w.base.skillLevel = 290
    assert.equal(2, ns.Recipes.Read()[1].skillUp)
    assert.is_nil(ns.Recipes.Read()[2].skillUp)
  end)

  it("IndexByOutput keeps the first recipe per item", function()
    local first = { id = 1, outputItemID = 10 }
    local index = ns.Recipes.IndexByOutput({ first, { id = 2, outputItemID = 10 }, { id = 3, outputItemID = 11 } })
    assert.equal(first, index[10])
    assert.equal(3, index[11].id)
  end)

  describe("UnmetRequirement", function()
    it("names the first unmet requirement", function()
      assert.equal("Fermenter", ns.Recipes.UnmetRequirement(17635))
    end)

    it("falls back to a generic name", function()
      assert.equal("something nearby", ns.Recipes.UnmetRequirement(17187))
    end)

    it("is nil when nothing is unmet or the client says nothing", function()
      assert.is_nil(ns.Recipes.UnmetRequirement(11479))
      assert.is_nil(ns.Recipes.UnmetRequirement(17573))
    end)
  end)

  describe("OpenProfession", function()
    it("prefers the parent profession", function()
      assert.same({ 171, "Alchemy", 300, 300 }, { ns.Recipes.OpenProfession() })
    end)

    it("uses the profession itself without a parent", function()
      w.base.parentProfessionID = nil
      w.base.parentProfessionName = nil
      assert.same({ 2259, "Classic Alchemy", 300, 300 }, { ns.Recipes.OpenProfession() })
    end)

    it("is nil when the client says nothing", function()
      w.base = nil
      assert.is_nil(ns.Recipes.OpenProfession())
    end)

    it("is nil for profession 0, which the client reports while it has none", function()
      w.base = { professionID = 0, professionName = "", skillLevel = 0, maxSkillLevel = 0 }
      assert.is_nil(ns.Recipes.OpenProfession())
    end)

    it("uses the profession itself when the parent is 0", function()
      w.base.parentProfessionID = 0
      w.base.parentProfessionName = ""
      assert.same({ 2259, "Classic Alchemy", 300, 300 }, { ns.Recipes.OpenProfession() })
    end)
  end)

  describe("IsProfessionOpen", function()
    it("matches the open profession", function()
      assert.is_true(ns.Recipes.IsProfessionOpen(171))
      assert.is_false(ns.Recipes.IsProfessionOpen(164))
      assert.is_true(ns.Recipes.IsProfessionOpen(nil))
    end)

    it("counts any crafting page when the client cannot name the profession", function()
      w.base = nil
      assert.is_true(ns.Recipes.IsProfessionOpen(164))
    end)

    it("is false while the client reports profession 0, which is none", function()
      w.base = { professionID = 0, professionName = "" }
      assert.is_false(ns.Recipes.IsProfessionOpen(171))
      w.base = { parentProfessionID = 0, parentProfessionName = "" }
      assert.is_false(ns.Recipes.IsProfessionOpen(171))
    end)

    it("is false with the window hidden, the book page up, or no window", function()
      w.frame.CraftingPage.visible = false
      assert.is_false(ns.Recipes.IsProfessionOpen(171))
      w.frame.CraftingPage.visible = true
      w.frame.shown = false
      assert.is_false(ns.Recipes.IsProfessionOpen(171))
      _G.ProfessionsFrame = nil
      assert.is_false(ns.Recipes.IsProfessionOpen(171))
    end)
  end)

  describe("IsOnCooldown", function()
    it("is true while a cooldown runs", function()
      assert.is_true(ns.Recipes.IsOnCooldown(17187))
      assert.is_false(ns.Recipes.IsOnCooldown(17635))
    end)

    it("is false while charges are left", function()
      assert.is_false(ns.Recipes.IsOnCooldown(22222))
      assert.is_true(ns.Recipes.IsOnCooldown(22223))
    end)

    it("is false when the client refuses", function()
      assert.is_false(ns.Recipes.IsOnCooldown(66666))
    end)
  end)

  it("CastTime reads the spell's cast time", function()
    assert.equal(3000, ns.Recipes.CastTime(17635))
    assert.is_nil(ns.Recipes.CastTime(17187))
  end)

  it("IsCasting follows the player's cast", function()
    assert.is_false(ns.Recipes.IsCasting())
    w.casting = "Flask of the Titans"
    assert.is_true(ns.Recipes.IsCasting())
  end)
end)
