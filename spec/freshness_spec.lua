local helper = require("spec.helper")

describe("Freshness", function()
  local Freshness

  before_each(function()
    Freshness = helper.load().Freshness
  end)

  describe("FormatAge", function()
    it("says just now under a minute", function()
      assert.are.equal("just now", Freshness.FormatAge(0))
      assert.are.equal("just now", Freshness.FormatAge(59))
    end)

    it("counts whole minutes under an hour", function()
      assert.are.equal("1 min ago", Freshness.FormatAge(60))
      assert.are.equal("59 min ago", Freshness.FormatAge(59 * 60 + 59))
    end)

    it("counts whole hours under two days", function()
      assert.are.equal("1 h ago", Freshness.FormatAge(3600))
      assert.are.equal("47 h ago", Freshness.FormatAge(47 * 3600 + 3599))
    end)

    it("counts whole days from two days on", function()
      assert.are.equal("2 days ago", Freshness.FormatAge(2 * 86400))
      assert.are.equal("9 days ago", Freshness.FormatAge(9 * 86400 + 5))
    end)
  end)

  describe("Status", function()
    local NOW = 1000000
    local LIMIT = 3 * 3600

    it("reports a fresh timestamp as known and not stale", function()
      local status = Freshness.Status(NOW, NOW - 600, LIMIT)
      assert.is_true(status.known)
      assert.is_false(status.stale)
      assert.are.equal(600, status.age)
      assert.are.equal("10 min ago", status.text)
    end)

    it("reports a timestamp past the limit as stale", function()
      local status = Freshness.Status(NOW, NOW - 4 * 3600, LIMIT)
      assert.is_true(status.stale)
      assert.are.equal("4 h ago", status.text)
    end)

    it("is not stale exactly at the limit", function()
      assert.is_false(Freshness.Status(NOW, NOW - LIMIT, LIMIT).stale)
    end)

    it("reports a missing timestamp as unknown, not stale", function()
      local status = Freshness.Status(NOW, nil, LIMIT)
      assert.is_false(status.known)
      assert.is_false(status.stale)
      assert.is_nil(status.text)
    end)

    it("treats zero as a missing timestamp", function()
      assert.is_false(Freshness.Status(NOW, 0, LIMIT).known)
    end)

    it("clamps a timestamp in the future to just now", function()
      local status = Freshness.Status(NOW, NOW + 500, LIMIT)
      assert.are.equal(0, status.age)
      assert.are.equal("just now", status.text)
    end)

    it("ships three-hour limits for both sources", function()
      assert.are.equal(3 * 3600, Freshness.SCAN_LIMIT)
      assert.are.equal(3 * 3600, Freshness.TSM_LIMIT)
    end)
  end)
end)
