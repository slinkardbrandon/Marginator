local helper = require("spec.helper")

describe("Snapshot", function()
  local Snapshot

  before_each(function()
    Snapshot = helper.load().Snapshot
  end)

  -- A recipe as Data/Recipes/ ReadOne returns it.
  local function read(id, outputItemID, learned, extra)
    local recipe = {
      id = id,
      name = "Recipe " .. id,
      icon = 100 + id,
      outputItemID = outputItemID or id,
      yield = 1,
      learned = learned,
      reagents = { { itemID = 9, quantity = 2 } },
      onCooldown = false,
      hasCooldown = false,
    }
    for key, value in pairs(extra or {}) do
      recipe[key] = value
    end
    return recipe
  end

  local function snapshot(professionID, name, rank, recipes)
    return Snapshot.Build(professionID, name, rank, 300, recipes, 1000)
  end

  describe("Build", function()
    it("builds a snapshot from recipes and drops onCooldown", function()
      local built = Snapshot.Build(171, "Alchemy", 250, 300, {
        read(1, 11, true, { onCooldown = true, hasCooldown = true }),
      }, 1000)
      assert.are.equal("Alchemy", built.name)
      assert.are.equal(250, built.rank)
      assert.are.equal(300, built.maxRank)
      assert.are.equal(1000, built.syncedAt)
      assert.are.equal("250:300:1:1", built.signature)
      local saved = built.recipes[1]
      assert.are.same({
        id = 1, name = "Recipe 1", icon = 101, outputItemID = 11, yield = 1, learned = true,
        reagents = { { itemID = 9, quantity = 2 } }, hasCooldown = true,
      }, saved)
      assert.is_nil(saved.onCooldown)
    end)

    it("keeps unlearned recipes with learned = false", function()
      local built = snapshot(171, "Alchemy", 250, { read(1, 11, true), read(2, 12, false) })
      assert.is_false(built.recipes[2].learned)
      assert.are.equal("250:300:1:2", built.signature)
    end)

    it("returns nil when the recipe list is empty, so an empty read keeps the old snapshot", function()
      assert.is_nil(snapshot(171, "Alchemy", 250, {}))
      assert.is_nil(snapshot(171, "Alchemy", 250, nil))
    end)

    it("replaces the old snapshot: a recipe gone from the read is gone from the snapshot", function()
      local saved = { [171] = snapshot(171, "Alchemy", 250, { read(1, 11, true), read(2, 12, true) }) }
      saved[171] = snapshot(171, "Alchemy", 250, { read(1, 11, true) })
      assert.is_not_nil(saved[171].recipes[1])
      assert.is_nil(saved[171].recipes[2])
    end)

    it("skips recipes whose learned flag is nil", function()
      local built = snapshot(171, "Alchemy", 250, { read(1, 11, true), read(2, 12, nil) })
      assert.is_nil(built.recipes[2])
      assert.are.equal("250:300:1:1", built.signature)
    end)

    it("returns nil when every recipe is still loading", function()
      assert.is_nil(snapshot(171, "Alchemy", 250, { read(2, 12, nil) }))
    end)

    it("copies reagents, so later edits to the read do not reach the snapshot", function()
      local recipe = read(1, 11, true)
      local built = snapshot(171, "Alchemy", 250, { recipe })
      recipe.reagents[1].quantity = 99
      assert.are.equal(2, built.recipes[1].reagents[1].quantity)
    end)
  end)

  describe("Signature and ShouldSave", function()
    it("is true for a snapshot saved before difficulty was, with the same signature", function()
      local signature = Snapshot.Signature(250, 300, 10, 40)
      assert.is_true(Snapshot.ShouldSave({ signature = signature }, signature))
    end)

    it("is false when the signature is unchanged", function()
      local existing = { signature = Snapshot.Signature(250, 300, 10, 40), format = Snapshot.FORMAT }
      assert.is_false(Snapshot.ShouldSave(existing, Snapshot.Signature(250, 300, 10, 40)))
    end)

    it("is true when the learned count changes", function()
      local existing = { signature = Snapshot.Signature(250, 300, 10, 40) }
      assert.is_true(Snapshot.ShouldSave(existing, Snapshot.Signature(250, 300, 11, 40)))
    end)

    it("differs when only the total recipe count changes, and ShouldSave is true for it", function()
      local before = Snapshot.Signature(250, 300, 10, 40)
      local after = Snapshot.Signature(250, 300, 10, 41)
      assert.are_not.equal(before, after)
      assert.is_true(Snapshot.ShouldSave({ signature = before }, after))
    end)

    it("is true with no existing snapshot", function()
      assert.is_true(Snapshot.ShouldSave(nil, Snapshot.Signature(1, 300, 1, 1)))
    end)
  end)

  describe("Merge", function()
    it("marks what can still raise the skill, by the snapshot's own rank", function()
      local saved = {
        [171] = snapshot(171, "Alchemy", 250, { read(1, 11, true, { difficulty = 0 }) }),
        [185] = snapshot(185, "Cooking", 300, { read(2, 12, true, { difficulty = 0 }) }),
      }
      local recipes = Snapshot.Merge(saved)
      assert.are.equal(3, recipes[1].skillUp)
      assert.is_nil(recipes[2].skillUp)
    end)

    local function two()
      return {
        [171] = snapshot(171, "Alchemy", 250, { read(1, 11, true), read(2, 12, false), read(3, 13, true) }),
        [197] = snapshot(197, "Tailoring", 200, { read(4, 14, true), read(5, 13, true) }),
      }
    end

    it("returns learned recipes only, and recipesByOutputFor never indexes an unlearned recipe", function()
      local recipes, byOutputFor = Snapshot.Merge(two())
      local ids = {}
      for _, recipe in ipairs(recipes) do
        ids[#ids + 1] = recipe.id
      end
      table.sort(ids)
      assert.are.same({ 1, 3, 4, 5 }, ids)
      assert.is_nil(byOutputFor(171)[12])
    end)

    it("sets professionID and professionName on every recipe", function()
      local recipes = Snapshot.Merge(two())
      for _, recipe in ipairs(recipes) do
        if recipe.id <= 3 then
          assert.are.equal(171, recipe.professionID)
          assert.are.equal("Alchemy", recipe.professionName)
        else
          assert.are.equal(197, recipe.professionID)
          assert.are.equal("Tailoring", recipe.professionName)
        end
      end
    end)

    it("recipesByOutputFor only returns the given profession's recipes", function()
      local _, byOutputFor = Snapshot.Merge(two())
      assert.are.equal(3, byOutputFor(171)[13].id)
      assert.are.equal(5, byOutputFor(197)[13].id)
      assert.is_nil(byOutputFor(197)[11])
      assert.are.same({}, byOutputFor(999))
      assert.are.same({}, byOutputFor(nil))
    end)

    it("does not write into the saved snapshots", function()
      local saved = two()
      local recipes = Snapshot.Merge(saved)
      recipes[1].onCooldown = true
      for _, snap in pairs(saved) do
        for _, recipe in pairs(snap.recipes) do
          assert.is_nil(recipe.onCooldown)
          assert.is_nil(recipe.professionID)
        end
      end
    end)

    it("returns the same order every time", function()
      local first = Snapshot.Merge(two())
      local second = Snapshot.Merge(two())
      for index, recipe in ipairs(first) do
        assert.are.equal(recipe.id, second[index].id)
      end
    end)

    it("handles no snapshots", function()
      local recipes, byOutputFor = Snapshot.Merge(nil)
      assert.are.same({}, recipes)
      assert.are.same({}, byOutputFor(171))
    end)
  end)

  describe("Unlearned", function()
    local function saved()
      return {
        [171] = snapshot(171, "Alchemy", 250, { read(1, 11, true), read(2, 12, false) }),
        [197] = snapshot(197, "Tailoring", 200, { read(4, 14, false), read(5, 15, true) }),
      }
    end

    it("returns only learned = false recipes across every profession for nil", function()
      local ids = {}
      for _, recipe in ipairs(Snapshot.Unlearned(saved(), nil)) do
        ids[#ids + 1] = recipe.id
      end
      table.sort(ids)
      assert.are.same({ 2, 4 }, ids)
    end)

    it("filters to one profession when given, with profession fields set", function()
      local list = Snapshot.Unlearned(saved(), 197)
      assert.are.equal(1, #list)
      assert.are.equal(4, list[1].id)
      assert.are.equal(197, list[1].professionID)
      assert.are.equal("Tailoring", list[1].professionName)
      assert.are.equal(200, list[1].professionRank)
    end)

    it("is empty for a profession with no snapshot", function()
      assert.are.same({}, Snapshot.Unlearned(saved(), 333))
    end)
  end)

  describe("MarkLearned", function()
    it("flips a saved recipe and returns false for an unknown recipeID", function()
      local saved = { [171] = snapshot(171, "Alchemy", 250, { read(2, 12, false) }) }
      assert.is_true(Snapshot.MarkLearned(saved, 2))
      assert.is_true(saved[171].recipes[2].learned)
      assert.are.same({}, Snapshot.Unlearned(saved, nil))
      assert.is_false(Snapshot.MarkLearned(saved, 2))
      assert.is_false(Snapshot.MarkLearned(saved, 999))
      assert.is_false(Snapshot.MarkLearned(nil, 2))
    end)
  end)

  describe("DropNoProfession", function()
    it("drops profession 0 for every character and keeps the rest", function()
      local alchemy = snapshot(171, "Alchemy", 300, { read(1, 11, true) })
      local cooking = snapshot(185, "Cooking", 300, { read(2, 12, true) })
      local junk = snapshot(0, "", 0, { read(1, 11, true) })
      local all = { ["A-Realm"] = { [0] = junk, [171] = alchemy }, ["B-Realm"] = { [0] = junk, [185] = cooking } }
      Snapshot.DropNoProfession(all)
      assert.are.same({ ["A-Realm"] = { [171] = alchemy }, ["B-Realm"] = { [185] = cooking } }, all)
    end)

    it("does nothing with no snapshots", function()
      Snapshot.DropNoProfession(nil)
      Snapshot.DropNoProfession({})
    end)
  end)

  describe("Filter", function()
    local function ctx(owners, saved)
      return {
        ownerOf = function(id) return owners[id] end,
        savedUnder = function(id) return saved[id] or {} end,
      }
    end

    local function ids(list)
      local out = {}
      for _, recipe in ipairs(list) do
        out[#out + 1] = recipe.id
      end
      return out
    end

    it("drops a recipe ownerOf assigns to another profession", function()
      local kept = Snapshot.Filter({ read(1, 11, false), read(2, 12, false) }, 171, ctx({ [2] = 333 }, {}))
      assert.are.same({ 1 }, ids(kept))
    end)

    it("keeps a recipe ownerOf assigns to this profession, even if saved under another", function()
      local kept = Snapshot.Filter({ read(1, 11, false) }, 171, ctx({ [1] = 171 }, { [1] = { [333] = true } }))
      assert.are.same({ 1 }, ids(kept))
    end)

    it("drops a recipe savedUnder holds under another profession when ownerOf is nil", function()
      local kept = Snapshot.Filter({ read(1, 11, false), read(2, 12, false) }, 171,
        ctx({}, { [2] = { [333] = true } }))
      assert.are.same({ 1 }, ids(kept))
    end)

    it("keeps a recipe when ownerOf is nil and no other snapshot holds it", function()
      local kept = Snapshot.Filter({ read(1, 11, false) }, 171, ctx({}, { [1] = { [171] = true } }))
      assert.are.same({ 1 }, ids(kept))
    end)

    it("keeps learned recipes whatever ownerOf says", function()
      local kept = Snapshot.Filter({ read(1, 11, true) }, 171, ctx({ [1] = 333 }, {}))
      assert.are.same({ 1 }, ids(kept))
    end)

    it("keeps everything with no ctx functions", function()
      assert.are.same({ 1 }, ids(Snapshot.Filter({ read(1, 11, false) }, 171, {})))
    end)
  end)

  describe("Status", function()
    it("lists never-opened professions with nil syncedAt", function()
      local saved = { [171] = Snapshot.Build(171, "Alchemy", 250, 300, { read(1, 11, true) }, 1000) }
      local status = Snapshot.Status(saved, { [171] = "Alchemy", [197] = "Tailoring" }, 4600)
      assert.are.same({
        { professionID = 171, name = "Alchemy", syncedAt = 1000, ageSeconds = 3600 },
        { professionID = 197, name = "Tailoring" },
      }, status)
    end)

    it("still lists saved snapshots when the known list is empty", function()
      local saved = { [171] = Snapshot.Build(171, "Alchemy", 250, 300, { read(1, 11, true) }, 1000) }
      local status = Snapshot.Status(saved, {}, 1000)
      assert.are.equal(1, #status)
      assert.are.equal(0, status[1].ageSeconds)
    end)
  end)

  describe("EmptyReason", function()
    it("counts unpriced products and names never-opened professions", function()
      local results = {
        { sale = nil, cost = 10 },
        { sale = { price = 5 }, cost = nil },
        { sale = nil, cost = nil },
        { sale = { price = 5 }, cost = 3 },
      }
      local status = {
        { professionID = 171, name = "Alchemy", syncedAt = 1, ageSeconds = 2 },
        { professionID = 197, name = "Tailoring" },
        { professionID = 164, name = "Blacksmithing" },
      }
      assert.are.same({
        neverOpened = { "Tailoring", "Blacksmithing" },
        unpricedProducts = 2,
        unpricedReagents = 2,
        total = 4,
      }, Snapshot.EmptyReason(results, status))
    end)
  end)
end)
