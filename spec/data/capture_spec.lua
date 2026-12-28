local helper = require("spec.helper")
local game = require("spec.data.game")

-- Golden: pins the Data/ half of Snapshot (reading professions and capturing
-- the open window) against the stub game API in spec/data/game.lua.
describe("Snapshot capture (golden)", function()
  local ns, w, refreshes

  before_each(function()
    w = game.install()
    ns = helper.loadAddon()
    refreshes = game.wire(ns)
  end)

  after_each(function()
    game.clear()
  end)

  it("All creates this character's snapshots", function()
    local all = ns.Snapshot.All()
    assert.same({}, all)
    assert.equal(all, _G.MarginatorDB.snapshots[game.CHAR_KEY])
  end)

  it("ProfessionLevels lists every profession that reads, in order", function()
    assert.same({
      { name = "Alchemy", icon = 136240, rank = 300, maxRank = 300, modifier = 0 },
      { name = "Herbalism", icon = 136246, rank = 290, maxRank = 300, modifier = 15 },
      { name = "Cooking", icon = 133971, rank = 225, maxRank = 300, modifier = 0 },
    }, ns.Snapshot.ProfessionLevels())
  end)

  it("KnownProfessions and ProfessionIcons leave out gathering", function()
    assert.same({ [171] = "Alchemy", [185] = "Cooking" }, ns.Snapshot.KnownProfessions())
    assert.same({ [171] = 136240, [185] = 133971 }, ns.Snapshot.ProfessionIcons())
  end)

  it("KnownProfessions keeps a saved snapshot's ID for the same name", function()
    ns.Snapshot.All()[900] = { name = "Cooking" }
    assert.same({ [171] = "Alchemy", [900] = "Cooking" }, ns.Snapshot.KnownProfessions())
  end)

  it("reads no professions when the client cannot say", function()
    _G.GetProfessions = nil
    assert.same({}, ns.Snapshot.ProfessionLevels())
    assert.same({}, ns.Snapshot.KnownProfessions())
  end)

  describe("CaptureSoon", function()
    it("saves the open window, drops leaked recipes and lost professions", function()
      ns.Snapshot.All()[202] = { name = "Engineering", signature = "old" }
      ns.Snapshot.CaptureSoon()

      local snapshots = ns.Snapshot.All()
      assert.is_nil(snapshots[202])
      local saved = snapshots[171]
      assert.equal(171, saved.professionID)
      assert.equal("Alchemy", saved.name)
      assert.equal(300, saved.rank)
      assert.equal(300, saved.maxRank)
      assert.equal(game.NOW, saved.syncedAt)
      -- Listed: 4 learned, 1 unlearned of its own (17573); 3000 belongs to
      -- 164 and 55555 is still loading. 99999 makes no item, so it is
      -- counted but not saved.
      assert.equal("300:300:4:5", saved.signature)
      local ids = {}
      for id in pairs(saved.recipes) do
        ids[#ids + 1] = id
      end
      table.sort(ids)
      assert.same({ 11479, 17187, 17573, 17635 }, ids)
      assert.same({
        id = 17573,
        name = "Greater Arcane Elixir",
        icon = 134810,
        outputItemID = 13454,
        yield = 1,
        learned = false,
        reagents = {
          { itemID = 13463, quantity = 3 },
          { itemID = 13465, quantity = 1 },
          { itemID = 8925, quantity = 1 },
        },
        hasCooldown = false,
      }, saved.recipes[17573])
      assert.equal(1, refreshes.count)
    end)

    it("does not save again when nothing changed", function()
      ns.Snapshot.CaptureSoon()
      ns.Snapshot.CaptureSoon()
      assert.equal(1, refreshes.count)
    end)

    it("skips another player's, a guild's or an NPC's window", function()
      for _, key in ipairs({ "linked", "guild", "npc" }) do
        w.foreign = { [key] = true }
        ns.Snapshot.CaptureSoon()
        assert.is_nil(ns.Snapshot.All()[171], key)
      end
      assert.equal(0, refreshes.count)
    end)

    it("skips when the client names no profession or lists no recipes", function()
      w.base = nil
      ns.Snapshot.CaptureSoon()
      w.base = { professionID = 171, professionName = "Alchemy", skillLevel = 1, maxSkillLevel = 300 }
      w.order = {}
      ns.Snapshot.CaptureSoon()
      assert.same({}, ns.Snapshot.All())
    end)

    it("saves nothing under profession 0", function()
      w.base = { professionID = 0, professionName = "", skillLevel = 0, maxSkillLevel = 0 }
      ns.Snapshot.CaptureSoon()
      assert.same({}, ns.Snapshot.All())
    end)
  end)
end)
