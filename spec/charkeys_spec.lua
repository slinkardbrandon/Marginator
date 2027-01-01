local helper = require("spec.helper")

describe("CharKeys", function()
  local CharKeys

  before_each(function()
    CharKeys = helper.load().CharKeys
  end)

  describe("Build", function()
    it("keeps both words of a Forever name", function()
      assert.are.equal("Mrs Poppy-PvP", CharKeys.Build("Mrs Poppy", "PvP"))
    end)

    it("gives two characters who share a first name their own keys", function()
      assert.are_not.equal(CharKeys.Build("Poppy Fizzlebolt", ""), CharKeys.Build("Poppy Cinderbloom", ""))
    end)

    it("uses ? for an unknown name or realm", function()
      assert.are.equal("?-?", CharKeys.Build(nil, nil))
    end)
  end)

  describe("Old", function()
    it("is the first-name key older versions filed data under", function()
      assert.are.equal("Mrs-", CharKeys.Old("Mrs Poppy", ""))
    end)

    it("is nil for a one-word name, whose key never changed", function()
      assert.is_nil(CharKeys.Old("Slynk", ""))
    end)
  end)

  describe("Move", function()
    local TABLES = { "queues", "craftLogs" }

    it("moves data from the old key to the new one in each table", function()
      local db = { queues = { ["Mrs-"] = { q = 1 } }, craftLogs = { ["Mrs-"] = { 1, 2 } } }
      assert.are.equal(2, CharKeys.Move(db, TABLES, "Mrs-", "Mrs Poppy-"))
      assert.are.same({ q = 1 }, db.queues["Mrs Poppy-"])
      assert.are.same({ 1, 2 }, db.craftLogs["Mrs Poppy-"])
      assert.is_nil(db.queues["Mrs-"])
      assert.is_nil(db.craftLogs["Mrs-"])
    end)

    it("never overwrites data already under the new key", function()
      local db = { queues = { ["Mrs-"] = { q = "old" }, ["Mrs Poppy-"] = { q = "new" } }, craftLogs = {} }
      assert.are.equal(0, CharKeys.Move(db, TABLES, "Mrs-", "Mrs Poppy-"))
      assert.are.same({ q = "new" }, db.queues["Mrs Poppy-"])
      assert.are.same({ q = "old" }, db.queues["Mrs-"])
    end)

    it("moves a shared old key to the first character only", function()
      local db = { queues = {}, craftLogs = { ["Poppy-"] = { "shared" } } }
      CharKeys.Move(db, TABLES, "Poppy-", "Poppy Fizzlebolt-")
      assert.are.equal(0, CharKeys.Move(db, TABLES, "Poppy-", "Poppy Cinderbloom-"))
      assert.are.same({ "shared" }, db.craftLogs["Poppy Fizzlebolt-"])
      assert.is_nil(db.craftLogs["Poppy Cinderbloom-"])
    end)

    it("skips a table that is missing", function()
      assert.are.equal(0, CharKeys.Move({}, TABLES, "Mrs-", "Mrs Poppy-"))
    end)
  end)
end)
