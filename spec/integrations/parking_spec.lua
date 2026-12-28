local helper = require("spec.helper")
local game = require("spec.data.game")

-- Holding Blizzard's profession window off screen, letting it go and closing
-- it, against a fake frame that records its point.
describe("ProfessionsFrame parking", function()
  local adapter, frame, inCombat, hidden

  local OFF_SCREEN = { "TOPLEFT", "UIParent", "TOPLEFT", 100000, 100000 }
  local FIRST = { "TOPLEFT", "UIParent", "TOPLEFT", 20, -100 }
  local SECOND = { "TOPLEFT", "UIParent", "TOPLEFT", 400, -100 }

  local function fakeFrame()
    local f = { shown = true, moves = 0 }
    function f:IsShown() return self.shown end
    function f:GetPoint()
      if self.point then
        return unpack(self.point)
      end
    end
    function f:ClearAllPoints() self.point = nil end
    function f:SetPoint(...)
      self.point = { ... }
      self.moves = self.moves + 1
    end
    return f
  end

  -- What Blizzard's panel manager does.
  local function place(point)
    frame:ClearAllPoints()
    frame:SetPoint(unpack(point))
  end

  before_each(function()
    game.install()
    inCombat = false
    hidden = {}
    frame = fakeFrame()
    frame:SetPoint(unpack(FIRST))
    frame.moves = 0
    _G.ProfessionsFrame = frame
    _G.UIParent = "UIParent"
    _G.InCombatLockdown = function() return inCombat end
    _G.hooksecurefunc = function(target, name, hook)
      local original = target[name]
      target[name] = function(...)
        original(...)
        hook(...)
      end
    end
    _G.HideUIPanel = function(target)
      hidden[#hidden + 1] = target
      target.shown = false
    end
    adapter = helper.loadAddon().Integrations.Blizzard
  end)

  after_each(function()
    game.clear()
    for _, name in ipairs({ "UIParent", "InCombatLockdown", "hooksecurefunc", "HideUIPanel" }) do
      _G[name] = nil
    end
  end)

  it("holds the frame off screen and restores Blizzard's last point, not its first", function()
    assert.is_true(adapter.ParkFrame())
    assert.same(OFF_SCREEN, frame.point)
    place(SECOND)
    assert.same(OFF_SCREEN, frame.point)
    assert.is_true(adapter.UnparkFrame())
    assert.same(SECOND, frame.point)
  end)

  it("leaves the frame alone once unparked, and remembers where it was by the next park", function()
    adapter.ParkFrame()
    adapter.UnparkFrame()
    assert.same(FIRST, frame.point)
    place(SECOND)
    assert.same(SECOND, frame.point)
    adapter.ParkFrame()
    adapter.UnparkFrame()
    assert.same(SECOND, frame.point)
  end)

  it("hooks SetPoint once", function()
    local hooks = 0
    local install = _G.hooksecurefunc
    _G.hooksecurefunc = function(...)
      hooks = hooks + 1
      install(...)
    end
    for _ = 1, 3 do
      adapter.ParkFrame()
      adapter.UnparkFrame()
    end
    assert.equal(1, hooks)
  end)

  it("does not move a frame it never parked", function()
    assert.is_true(adapter.UnparkFrame())
    assert.equal(0, frame.moves)
  end)

  it("restores to the default spot when there was no point", function()
    frame.point = nil
    adapter.ParkFrame()
    adapter.UnparkFrame()
    assert.same({ "TOPLEFT", "UIParent", "TOPLEFT", 15, -116 }, frame.point)
  end)

  -- TSM parks the same frame at the same spot through its own hook.
  it("never takes another addon's off-screen point for Blizzard's", function()
    adapter.ParkFrame()
    place(OFF_SCREEN)
    adapter.UnparkFrame()
    assert.same(FIRST, frame.point)

    place(OFF_SCREEN)
    adapter.ParkFrame()
    adapter.UnparkFrame()
    assert.same(FIRST, frame.point)
  end)

  it("does not move the frame in combat", function()
    inCombat = true
    assert.is_false(adapter.ParkFrame())
    assert.same(FIRST, frame.point)

    inCombat = false
    adapter.ParkFrame()
    local moves = frame.moves
    inCombat = true
    assert.is_false(adapter.UnparkFrame())
    assert.is_false(adapter.ParkFrame())
    assert.equal(moves, frame.moves)
    assert.same(OFF_SCREEN, frame.point)
  end)

  it("leaves Blizzard's combat move alone and restores it afterwards", function()
    adapter.ParkFrame()
    inCombat = true
    place(SECOND)
    assert.same(SECOND, frame.point)
    inCombat = false
    assert.is_true(adapter.UnparkFrame())
    assert.same(SECOND, frame.point)
  end)

  it("parks again after a combat move, keeping its point", function()
    adapter.ParkFrame()
    inCombat = true
    place(SECOND)
    inCombat = false
    assert.is_true(adapter.ParkFrame())
    assert.same(OFF_SCREEN, frame.point)
    adapter.UnparkFrame()
    assert.same(SECOND, frame.point)
  end)

  it("returns false when it cannot hook or move the frame", function()
    local install = _G.hooksecurefunc
    _G.hooksecurefunc = function() error("no hooks") end
    assert.is_false(adapter.ParkFrame())
    assert.same(FIRST, frame.point)
    _G.hooksecurefunc = install
    frame.ClearAllPoints = function() error("protected") end
    assert.is_false(adapter.ParkFrame())
  end)

  describe("CloseProfession", function()
    local closes, closesFrame

    before_each(function()
      closes, closesFrame = 0, true
      _G.C_TradeSkillUI.CloseTradeSkill = function()
        closes = closes + 1
        if closesFrame then
          frame.shown = false
        end
      end
    end)

    it("closes the profession and leaves a hidden frame alone", function()
      assert.is_true(adapter.CloseProfession())
      assert.equal(1, closes)
      assert.same({}, hidden)
    end)

    it("hides a book page that CloseTradeSkill left open", function()
      closesFrame = false
      assert.is_true(adapter.CloseProfession())
      assert.equal(1, closes)
      assert.equal(1, #hidden)
      assert.equal(frame, hidden[1])
    end)

    it("does not hide the frame itself in combat", function()
      closesFrame = false
      inCombat = true
      assert.is_false(adapter.CloseProfession())
      assert.same({}, hidden)
    end)

    it("still closes the profession with no frame", function()
      _G.ProfessionsFrame = nil
      assert.is_false(adapter.CloseProfession())
      assert.equal(1, closes)
    end)
  end)
end)
