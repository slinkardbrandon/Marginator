local helper = require("spec.helper")

describe("Overlay", function()
  local Overlay

  before_each(function()
    Overlay = helper.load().Overlay
  end)

  local function item(made, quantity)
    return { recipeID = 1, made = made, quantity = quantity }
  end

  describe("Tab", function()
    it("falls back to picks for nil and unknown values", function()
      assert.are.equal("picks", Overlay.Tab(nil))
      assert.are.equal("picks", Overlay.Tab("bogus"))
    end)

    it("keeps every known tab", function()
      assert.are.equal("picks", Overlay.Tab("picks"))
      assert.are.equal("all", Overlay.Tab("all"))
      assert.are.equal("queue", Overlay.Tab("queue"))
    end)

    it("lists the tabs in display order", function()
      assert.are.same({ "picks", "all", "queue" }, Overlay.TABS)
    end)
  end)

  describe("BatchRunning", function()
    it("is false with no queue", function()
      assert.is_false(Overlay.BatchRunning(nil))
    end)

    it("is false for an empty queue", function()
      assert.is_false(Overlay.BatchRunning({ items = {} }))
    end)

    it("is false when every item is done", function()
      assert.is_false(Overlay.BatchRunning({ items = { item(3, 3), item(5, 4) } }))
    end)

    it("is true when one item still has crafts left", function()
      assert.is_true(Overlay.BatchRunning({ items = { item(3, 3), item(1, 4) } }))
    end)
  end)

  describe("TrackerShown", function()
    it("shows with a running batch, the overlay hidden and the tracker on", function()
      assert.is_true(Overlay.TrackerShown({ batchRunning = true, overlayVisible = false, trackerOff = false }))
    end)

    it("hides while the overlay is visible", function()
      assert.is_false(Overlay.TrackerShown({ batchRunning = true, overlayVisible = true, trackerOff = false }))
    end)

    it("hides with no batch running", function()
      assert.is_false(Overlay.TrackerShown({ batchRunning = false, overlayVisible = false, trackerOff = false }))
    end)

    it("hides when the player turned it off", function()
      assert.is_false(Overlay.TrackerShown({ batchRunning = true, overlayVisible = false, trackerOff = true }))
    end)
  end)

  describe("OnStartBatch", function()
    it("lands on the Queue tab with the overlay and tracker on", function()
      assert.are.same({ tab = "queue", overlayShown = true, queueShown = true }, Overlay.OnStartBatch())
    end)
  end)
end)
