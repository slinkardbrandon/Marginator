local helper = require("spec.helper")

describe("Columns.Fit", function()
  local Columns

  -- All recipes on the All entry, at a 10px font. The minimums and the name
  -- need 455 together.
  local NAME = { minWidth = 120, maxWidth = 260 }
  local COLUMNS = {
    { key = "profession", minWidth = 90, maxWidth = 120, priority = 1 },
    { key = "cost", minWidth = 80, maxWidth = 110, priority = 2 },
    { key = "profit", minWidth = 80, maxWidth = 110, priority = 0 },
    { key = "margin", minWidth = 45, maxWidth = 70, priority = 3 },
    { key = "saleRate", minWidth = 40, maxWidth = 60, priority = 4 },
  }

  before_each(function()
    Columns = helper.load().Columns
  end)

  local function fit(width)
    return Columns.Fit(COLUMNS, width, NAME)
  end

  local function keys(visible)
    local list = {}
    for _, column in ipairs(visible) do
      list[#list + 1] = column.key
    end
    return list
  end

  local function widths(visible)
    local list = {}
    for _, column in ipairs(visible) do
      list[#list + 1] = column.width
    end
    return list
  end

  it("shows every column at its minimum width when they just fit", function()
    local visible, nameWidth = fit(455)
    assert.are.same({
      { index = 1, key = "profession", width = 90 },
      { index = 2, key = "cost", width = 80 },
      { index = 3, key = "profit", width = 80 },
      { index = 4, key = "margin", width = 45 },
      { index = 5, key = "saleRate", width = 40 },
    }, visible)
    assert.are.equal(120, nameWidth)
  end)

  it("drops Sells, then Margin, then Cost, then Profession as the width shrinks", function()
    assert.are.same({ "profession", "cost", "profit", "margin" }, keys(fit(454)))
    assert.are.same({ "profession", "cost", "profit", "margin" }, keys(fit(415)))
    assert.are.same({ "profession", "cost", "profit" }, keys(fit(414)))
    assert.are.same({ "profession", "cost", "profit" }, keys(fit(370)))
    assert.are.same({ "profession", "profit" }, keys(fit(369)))
    assert.are.same({ "profession", "profit" }, keys(fit(290)))
    assert.are.same({ "profit" }, keys(fit(289)))
  end)

  it("never shows a less important column while a more important one is dropped", function()
    -- With Cost gone, 79 is spare: Margin or Sells would fit, but stay out.
    assert.are.same({ "profession", "profit" }, keys(fit(369)))
  end)

  it("gives extra width to the name, then the columns, then the name again", function()
    local visible, nameWidth = fit(595)
    assert.are.equal(260, nameWidth)
    assert.are.same({ 90, 80, 80, 45, 40 }, widths(visible))

    visible, nameWidth = fit(645)
    assert.are.equal(260, nameWidth)
    assert.are.same({ 100, 90, 90, 55, 50 }, widths(visible))

    -- One pass: what Sells cannot take goes to the name, not to the others.
    visible, nameWidth = fit(720)
    assert.are.equal(265, nameWidth)
    assert.are.same({ 115, 105, 105, 70, 60 }, widths(visible))

    visible, nameWidth = fit(830)
    assert.are.equal(360, nameWidth)
    assert.are.same({ 120, 110, 110, 70, 60 }, widths(visible))
  end)

  it("adds up to the available width whenever the minimums fit", function()
    for width = 200, 1000 do
      local visible, nameWidth = fit(width)
      local total = nameWidth
      for _, column in ipairs(visible) do
        total = total + column.width
      end
      assert.are.equal(width, total)
    end
  end)

  it("keeps Profit when nothing fits, with a name width of zero or more", function()
    local visible, nameWidth = fit(150)
    assert.are.same({ { index = 3, key = "profit", width = 80 } }, visible)
    assert.are.equal(70, nameWidth)

    for _, width in ipairs({ 50, 0 }) do
      visible, nameWidth = fit(width)
      assert.are.same({ { index = 3, key = "profit", width = 80 } }, visible)
      assert.are.equal(0, nameWidth)
    end
  end)

  it("keeps display order after a middle column drops", function()
    local visible = fit(369)
    assert.are.same({ "profession", "profit" }, keys(visible))
    assert.are.equal(1, visible[1].index)
    assert.are.equal(3, visible[2].index)
  end)
end)

describe("Columns.Visible", function()
  local Columns

  local COLUMNS = {
    { key = "profession", shown = function(facts) return facts.scope == "all" end },
    { key = "cost" },
    { key = "saleRate", shown = function(facts) return facts.hasSaleRate end },
    { key = "margin" },
  }

  before_each(function()
    Columns = helper.load().Columns
  end)

  local function keys(facts)
    local list = {}
    for _, column in ipairs(Columns.Visible(COLUMNS, facts)) do
      list[#list + 1] = column.key
    end
    return list
  end

  it("keeps display order and drops a column whose rule says no", function()
    assert.are.same({ "profession", "cost", "saleRate", "margin" }, keys({ scope = "all", hasSaleRate = true }))
    assert.are.same({ "cost", "saleRate", "margin" }, keys({ scope = "profession", hasSaleRate = true }))
    assert.are.same({ "profession", "cost", "margin" }, keys({ scope = "all", hasSaleRate = false }))
  end)

  it("always shows a column with no rule", function()
    assert.are.same({ "cost", "margin" }, keys({}))
  end)
end)
