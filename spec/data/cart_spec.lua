local helper = require("spec.helper")
local world = require("spec.data.world")

describe("Cart.Create (golden)", function()
  local ns, w

  before_each(function()
    w = world.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    world.clear()
  end)

  -- Shopping.ToBuy entries: two to buy, one vendor errand, one with no name
  -- loaded yet, one whose convert fails, one already owned.
  local function entries()
    return {
      { itemID = 13468, source = "auction", toBuy = 1 },
      { itemID = 13465, source = "auction", toBuy = 10 },
      { itemID = 8925, source = "vendor", toBuy = 1 },
      { itemID = 13423, source = "auction", toBuy = 30 },
      { itemID = 13463, source = "auction", toBuy = 5 },
      { itemID = 118, source = "auction", toBuy = 0 },
    }
  end

  it("sends the list and counts what it left off", function()
    local created, skipped = ns.Cart.Create(entries())
    assert.equal(2, created)
    assert.equal(2, skipped)
    assert.same({
      { callerID = "Marginator", name = "Marginator",
        searchStrings = { "Black Lotus|true|1", "Mountain Silversage|true|10" } },
    }, w.lists)
  end)

  it("returns 0, 0 without the shopping-list API", function()
    w.v1.CreateShoppingList = nil
    w.v1.ConvertToSearchString = nil
    local created, skipped = ns.Cart.Create(entries())
    assert.equal(0, created)
    assert.equal(0, skipped)
    assert.same({}, w.lists)
  end)
end)
