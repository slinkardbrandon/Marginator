local helper = require("spec.helper")

-- The loader walks a .toc and its manifests the way the game does. The
-- fixture in spec/fixtures/toc/ has one line of each kind it must handle.
local TOC = "spec/fixtures/toc/Fixture.toc"

local function loaded(opts)
  opts = opts or {}
  opts.toc = TOC
  return helper.loadAddon(opts).loaded
end

describe("helper.loadAddon", function()
  it("loads camelot lines, nested manifests in order, and skips UI and comments by default", function()
    assert.same({
      "Marginator:A",
      "Marginator:Nested/First",
      "Marginator:Nested/Deeper/One",
      "Marginator:Nested/Last",
      "Marginator:Camelot",
      "Marginator:ExcludeOnly",
      "Marginator:Both",
      "Marginator:Last",
    }, loaded())
  end)

  it("honors Allow and Exclude for another game type", function()
    assert.same({
      "Marginator:A",
      "Marginator:Nested/First",
      "Marginator:Nested/Deeper/One",
      "Marginator:Nested/Last",
      "Marginator:Mainline",
      "Marginator:Last",
    }, loaded({ gameType = "mainline" }))
  end)

  it("drops a line whose Exclude list names the game type even when Allow does too", function()
    assert.same({
      "Marginator:A",
      "Marginator:Nested/First",
      "Marginator:Nested/Deeper/One",
      "Marginator:Nested/Last",
      "Marginator:ExcludeOnly",
      "Marginator:Last",
    }, loaded({ gameType = "classic" }))
  end)

  it("skips per line by first path segment and keeps walking", function()
    assert.same({
      "Marginator:A",
      "Marginator:Camelot",
      "Marginator:ExcludeOnly",
      "Marginator:Both",
      "Marginator:UI/Skipped",
      "Marginator:Last",
    }, loaded({ skip = { "Nested" } }))
  end)

  it("returns a fresh namespace each call", function()
    local first = helper.loadAddon({ toc = TOC })
    local second = helper.loadAddon({ toc = TOC })
    assert.are_not.equal(first, second)
    assert.equal(8, #second.loaded)
  end)

  it("fails loudly on a missing file", function()
    assert.has_error(function()
      helper.loadAddon({ toc = "spec/fixtures/toc/Missing.toc" })
    end)
  end)
end)

describe("helper.load", function()
  it("loads Static and Core only", function()
    local ns = helper.load()
    assert.is_table(ns.Price)
    assert.is_table(ns.COOLDOWNS)
    assert.is_nil(ns.Market)
    assert.is_nil(ns.Integrations)
  end)
end)
