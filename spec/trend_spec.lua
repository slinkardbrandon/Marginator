local helper = require("spec.helper")

describe("Trend", function()
  local Trend

  before_each(function()
    Trend = helper.load().Trend
  end)

  local function day(rawDay, minSeen)
    return { rawDay = rawDay, minSeen = minSeen }
  end

  it("returns oldest first with false for unscanned days inside the window", function()
    local bars = Trend.Bars({ day(100, 300), day(98, 100) }, 4)
    assert.are.same({ false, 0, false, 1 }, bars)
  end)

  it("ignores entries older than the window", function()
    local bars = Trend.Bars({ day(100, 200), day(99, 100), day(90, 1) }, 3)
    assert.are.same({ false, 0, 1 }, bars)
  end)

  it("returns nil for empty history", function()
    assert.is_nil(Trend.Bars({}, 14))
    assert.is_nil(Trend.Bars(nil, 14))
  end)

  it("scales between the window's min and max", function()
    local bars = Trend.Bars({ day(10, 400), day(9, 300), day(8, 200) }, 3)
    assert.are.same({ 0, 0.5, 1 }, bars)
  end)

  it("returns 0.5 for every scanned day when all lows are equal", function()
    local bars = Trend.Bars({ day(10, 400), day(8, 400) }, 3)
    assert.are.same({ 0.5, false, 0.5 }, bars)
  end)

  it("returns 14 entries for a 14 day window", function()
    assert.are.equal(14, #Trend.Bars({ day(50, 1) }, 14))
  end)
end)
