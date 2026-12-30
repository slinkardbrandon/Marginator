local helper = require("spec.helper")
local world = require("spec.data.world")

-- Main/ is skipped by helper.loadAddon, so this loads the two files it needs
-- and fires events through the frame's own OnEvent script.
describe("Auction search events", function()
  local COMMODITY, ITEM = "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED"
  local GLOBALS = {
    "CreateFrame", "C_AuctionHouse", "BINDING_HEADER_MARGINATOR", "BINDING_NAME_MARGINATOR_CRAFT_NEXT",
    "Marginator_CraftNext",
  }
  local ns, registered, onEvent

  local function fire(event, ...)
    onEvent(nil, event, ...)
  end

  before_each(function()
    world.install()
    ns = helper.loadAddon()
    ns.Main = { handlers = {} }
    registered = {}
    _G.CreateFrame = function()
      return {
        RegisterEvent = function(_, event) registered[event] = true end,
        RegisterUnitEvent = function(_, event) registered[event] = true end,
        SetScript = function(_, _, script) onEvent = script end,
      }
    end
    _G.C_AuctionHouse = {
      GetNumCommoditySearchResults = function() return 2 end,
      GetCommoditySearchResultInfo = function(_, index)
        return ({ { unitPrice = 160000 }, { unitPrice = 154976 } })[index]
      end,
      GetNumItemSearchResults = function() return 2 end,
      GetItemSearchResultInfo = function(_, index)
        return ({ { bidAmount = 1 }, { buyoutAmount = 170000 } })[index]
      end,
    }
    for _, file in ipairs({ "CraftEvents.lua", "Events.lua" }) do
      assert(loadfile("Main/" .. file))("Marginator", ns)
    end
  end)

  after_each(function()
    for _, name in ipairs(GLOBALS) do
      _G[name] = nil
    end
    world.clear()
  end)

  it("registers both", function()
    assert.is_true(registered[COMMODITY])
    assert.is_true(registered[ITEM])
  end)

  it("takes the price from a commodity search", function()
    fire(COMMODITY, 13510)
    assert.equal(154976, ns.Prices.GetAuctionPrice(13510))
  end)

  it("takes the price from an item search", function()
    fire(ITEM, { itemID = 13510, itemSuffix = 0 })
    assert.equal(170000, ns.Prices.GetAuctionPrice(13510))
  end)

  it("takes an item key with no suffix field", function()
    fire(ITEM, { itemID = 13510 })
    assert.equal(170000, ns.Prices.GetAuctionPrice(13510))
  end)

  it("ignores a random-suffix item and a key that is not a table", function()
    fire(ITEM, { itemID = 13510, itemSuffix = 1200 })
    fire(ITEM, 13510)
    fire(ITEM, nil)
    assert.equal(189930, ns.Prices.GetAuctionPrice(13510))
  end)
end)
