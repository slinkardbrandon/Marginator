local helper = require("spec.helper")

describe("Hub", function()
  local Hub

  local ALCHEMY, TAILORING = 171, 197

  before_each(function()
    Hub = helper.load().Hub
  end)

  local function with(base, overrides)
    local facts = {}
    for key, value in pairs(base) do
      facts[key] = value
    end
    for key, value in pairs(overrides or {}) do
      facts[key] = value
    end
    return facts
  end

  describe("BatchRunning", function()
    local function item(made, quantity)
      return { recipeID = 1, made = made, quantity = quantity }
    end

    it("is false for no queue, an empty one and a finished one", function()
      assert.is_false(Hub.BatchRunning(nil))
      assert.is_false(Hub.BatchRunning({ items = {} }))
      assert.is_false(Hub.BatchRunning({ items = { item(3, 3), item(5, 4) } }))
    end)

    it("is true when one item still has crafts left", function()
      assert.is_true(Hub.BatchRunning({ items = { item(3, 3), item(1, 4) } }))
    end)
  end)

  describe("Land", function()
    it("lands on an open profession even mid-batch, on the last tab", function()
      for _, batchRunning in ipairs({ true, false }) do
        local entry, tab = Hub.Land(ALCHEMY, batchRunning)
        assert.are.same({ kind = "profession", professionID = ALCHEMY }, entry)
        assert.is_nil(tab)
      end
    end)

    it("lands on Queue mid-batch with no profession", function()
      local entry, tab = Hub.Land(nil, true)
      assert.are.same({ kind = "queue" }, entry)
      assert.is_nil(tab)
    end)

    it("lands on Craft today for all professions otherwise", function()
      local entry, tab = Hub.Land(nil, false)
      assert.are.same({ kind = "all" }, entry)
      assert.are.equal("picks", tab)
    end)

    it("returns to Queue, All or History when the player closed the hub there", function()
      for _, kind in ipairs({ "queue", "all", "history", "settings" }) do
        local closed = { kind = kind, professionID = ALCHEMY }
        -- The ID is briefly nil while a profession opens.
        for _, professionID in ipairs({ ALCHEMY, false }) do
          local entry, tab = Hub.Land(professionID or nil, true, closed)
          assert.are.same({ kind = kind }, entry)
          assert.is_nil(tab)
        end
      end
    end)

    it("lands on a profession other than the last one open when the hub closed", function()
      for _, professionID in ipairs({ ALCHEMY, false }) do
        for _, kind in ipairs({ "queue", "history" }) do
          local closed = { kind = kind, professionID = professionID or nil }
          assert.are.same({ kind = "profession", professionID = TAILORING }, (Hub.Land(TAILORING, true, closed)))
        end
      end
    end)

    it("lands as usual when the hub closed on a profession", function()
      local closed = { kind = "profession", professionID = ALCHEMY }
      assert.are.same({ kind = "profession", professionID = ALCHEMY }, (Hub.Land(ALCHEMY, true, closed)))
      assert.are.same({ kind = "queue" }, (Hub.Land(nil, true, closed)))
    end)
  end)

  describe("OnSync", function()
    -- `clear` lists facts to leave nil.
    local function sync(overrides, clear)
      local facts = with({
        professionID = ALCHEMY,
        frameShown = true,
        bookShown = false,
        entryKind = "profession",
        foreign = false,
        preferBlizzard = false,
        inCombat = false,
        hubShown = true,
        dismissed = false,
        lastProfessionID = ALCHEMY,
      }, overrides)
      for _, key in ipairs(clear or {}) do
        facts[key] = nil
      end
      return Hub.OnSync(facts)
    end

    it("lands on a profession opened from a closed hub, or a different one", function()
      assert.are.equal("land", sync({ hubShown = false }, { "lastProfessionID" }))
      assert.are.equal("land", sync({ professionID = TAILORING }))
      assert.are.equal("land", sync({ professionID = TAILORING, entryKind = "queue" }))
    end)

    it("leaves the player on Queue or All when the same profession updates", function()
      for _, kind in ipairs({ "queue", "all", "profession" }) do
        assert.are.equal("stay", sync({ entryKind = kind }))
      end
    end)

    it("lands again on the same profession after it closed", function()
      assert.are.equal("land", sync({ entryKind = "all" }, { "lastProfessionID" }))
      assert.are.equal("land", sync({ hubShown = false }))
    end)

    it("does not bring back a hub the player closed, in or out of combat", function()
      for _, inCombat in ipairs({ true, false }) do
        assert.are.equal("none", sync({ dismissed = true, hubShown = false, inCombat = inCombat }))
      end
    end)

    it("opens a closed hub for the book page", function()
      assert.are.equal("land", sync({ bookShown = true, hubShown = false }, { "professionID" }))
    end)

    it("moves off a profession entry when the book page replaces it", function()
      assert.are.equal("land", sync({ bookShown = true }, { "professionID" }))
    end)

    it("leaves Queue and All alone on the book page", function()
      for _, kind in ipairs({ "queue", "all" }) do
        assert.are.equal("stay", sync({ bookShown = true, entryKind = kind }, { "professionID" }))
      end
    end)

    it("keeps a profession entry while the ID is missing without the book page", function()
      assert.are.equal("stay", sync({}, { "professionID" }))
    end)

    it("does nothing with no profession open and Blizzard's frame hidden", function()
      assert.are.equal("none", sync({ frameShown = false }, { "professionID" }))
      assert.are.equal("none", sync({ frameShown = false, preferBlizzard = true }, { "professionID" }))
    end)

    it("keeps Blizzard's frame for a foreign window or a player who switched", function()
      for _, inCombat in ipairs({ true, false }) do
        assert.are.equal("blizzard", sync({ foreign = true, inCombat = inCombat }))
        assert.are.equal("blizzard", sync({ preferBlizzard = true, inCombat = inCombat }))
      end
    end)

    it("waits for combat to end, then lands", function()
      assert.are.equal("wait", sync({ inCombat = true, hubShown = false }, { "lastProfessionID" }))
      assert.are.equal("land", sync({ inCombat = false, hubShown = false }, { "lastProfessionID" }))
    end)
  end)

  describe("OnProfessionClosed", function()
    local function closed(overrides)
      return Hub.OnProfessionClosed(with({ hubShown = true, frameShown = false, atService = false }, overrides))
    end

    it("lands at the auction house or bank and closes anywhere else", function()
      assert.are.equal("land", closed({ atService = true }))
      assert.are.equal("close", closed())
    end)

    it("leaves History up at the auction house or bank and closes it anywhere else", function()
      assert.are.equal("stay", closed({ entryKind = "history", atService = true }))
      assert.are.equal("close", closed({ entryKind = "history" }))
    end)

    it("leaves Settings up at the auction house or bank too", function()
      assert.are.equal("stay", closed({ entryKind = "settings", atService = true }))
      assert.are.equal("close", closed({ entryKind = "settings" }))
      assert.are.equal("land", closed({ entryKind = "queue", atService = true }))
    end)

    it("does nothing when the player closed the hub first", function()
      for _, atService in ipairs({ true, false }) do
        assert.are.equal("none", closed({ hubShown = false, atService = atService }))
      end
    end)

    it("does nothing on a switch straight to another profession or the book", function()
      for _, atService in ipairs({ true, false }) do
        assert.are.equal("none", closed({ professionID = TAILORING, atService = atService }))
        assert.are.equal("none", closed({ frameShown = true, atService = atService }))
      end
    end)
  end)

  describe("Scope", function()
    it("ranks the open profession on Queue, on its own entry and with the hub hidden", function()
      assert.are.equal("profession", Hub.Scope(true, { kind = "queue" }, ALCHEMY))
      assert.are.equal("profession", Hub.Scope(true, { kind = "profession", professionID = ALCHEMY }, ALCHEMY))
      assert.are.equal("profession", Hub.Scope(false, { kind = "all" }, ALCHEMY))
      assert.are.equal("profession", Hub.Scope(false, nil, ALCHEMY))
    end)

    it("ranks every profession on All, and whenever none is open", function()
      assert.are.equal("all", Hub.Scope(true, { kind = "all" }, ALCHEMY))
      assert.are.equal("all", Hub.Scope(true, { kind = "queue" }, nil))
      assert.are.equal("all", Hub.Scope(false, nil, nil))
    end)

    it("keeps results on History, which craft logging needs", function()
      assert.are.equal("profession", Hub.Scope(true, { kind = "history" }, ALCHEMY))
      assert.are.equal("all", Hub.Scope(true, { kind = "history" }, nil))
    end)
  end)

  describe("TrackerShown", function()
    it("shows beside a recipe tab and hides on Queue", function()
      assert.is_true(Hub.TrackerShown({ batchRunning = true, queueVisible = false, trackerOff = false }))
      assert.is_false(Hub.TrackerShown({ batchRunning = true, queueVisible = true, trackerOff = false }))
    end)

    it("hides with no batch running, or when the player turned it off", function()
      assert.is_false(Hub.TrackerShown({ batchRunning = false, queueVisible = false, trackerOff = false }))
      assert.is_false(Hub.TrackerShown({ batchRunning = true, queueVisible = false, trackerOff = true }))
    end)
  end)

  describe("tabs", function()
    it("falls back to Craft today for a saved tab it does not know", function()
      assert.are.equal("picks", Hub.Tab(nil))
      assert.are.equal("picks", Hub.Tab("bogus"))
      -- An overlay tab, but an entry of its own in the hub.
      assert.are.equal("picks", Hub.Tab("queue"))
      for _, tab in ipairs({ "picks", "all", "learn" }) do
        assert.are.equal(tab, Hub.Tab(tab))
      end
    end)

    it("lists each entry's tabs in display order", function()
      assert.are.same({ "picks", "all", "learn" }, Hub.Tabs("all"))
      assert.are.same({ "picks", "all", "learn" }, Hub.Tabs("profession"))
      assert.are.same({ "queue" }, Hub.Tabs("queue"))
      assert.are.same({ "history" }, Hub.Tabs("history"))
    end)

    it("gives Settings its own tab and no recipe tabs", function()
      assert.are.same({ "settings" }, Hub.Tabs("settings"))
      for _, tab in ipairs({ "picks", "all", "learn" }) do
        assert.are.equal("settings", Hub.TabFor("settings", tab))
      end
      assert.are.equal("picks", Hub.Tab("settings"))
    end)

    it("shows Queue and History whatever tab was last clicked", function()
      for _, tab in ipairs({ "picks", "all", "learn" }) do
        assert.are.equal("queue", Hub.TabFor("queue", tab))
        assert.are.equal("history", Hub.TabFor("history", tab))
        assert.are.equal(tab, Hub.TabFor("all", tab))
        assert.are.equal(tab, Hub.TabFor("profession", tab))
      end
    end)
  end)

  describe("sizes", function()
    local RAIL, RAIL_EXPANDED, PANE, CONTENT = 40, 130, 200, 410

    it("closes the pane rather than shrink the content below its minimum", function()
      local content, paneShown = Hub.Split(660, RAIL, PANE, true, CONTENT)
      assert.are.equal(410, content)
      assert.is_true(paneShown)

      content, paneShown = Hub.Split(659, RAIL, PANE, true, CONTENT)
      assert.are.equal(609, content)
      assert.is_false(paneShown)
    end)

    it("shows a forced pane even when the content falls under its minimum", function()
      local content, paneShown = Hub.Split(500, RAIL, PANE, true, CONTENT, true)
      assert.are.equal(250, content)
      assert.is_true(paneShown)

      content, paneShown = Hub.Split(500, RAIL, PANE, true, CONTENT)
      assert.are.equal(450, content)
      assert.is_false(paneShown)
      assert.is_false(select(2, Hub.Split(500, RAIL, PANE, false, CONTENT, true)))
    end)

    it("leaves the pane closed when it is not wanted", function()
      local content, paneShown = Hub.Split(900, RAIL, PANE, false, CONTENT)
      assert.are.equal(850, content)
      assert.is_false(paneShown)
    end)

    it("keeps the content minimum at the minimum width, rail collapsed or expanded", function()
      assert.are.equal(460, Hub.MinWidth(RAIL, CONTENT))
      assert.are.equal(550, Hub.MinWidth(RAIL_EXPANDED, CONTENT))
      for _, rail in ipairs({ RAIL, RAIL_EXPANDED }) do
        assert.are.equal(CONTENT, (Hub.Split(Hub.MinWidth(rail, CONTENT), rail, PANE, true, CONTENT)))
      end
    end)

    it("snaps to a whole pixel, and snapping twice changes nothing", function()
      for _, scale in ipairs({ 1, 0.64, 0.7111, 1.5 }) do
        for _, value in ipairs({ 0, 10.3, 640, 899.77, -116.4 }) do
          local snapped = Hub.Snap(value, scale)
          local pixels = snapped * scale
          assert.is_true(math.abs(pixels - math.floor(pixels + 0.5)) < 1e-6)
          assert.is_true(math.abs(snapped - value) * scale <= 0.5 + 1e-6)
          assert.are.equal(snapped, Hub.Snap(snapped, scale))
        end
      end
    end)
  end)
end)
