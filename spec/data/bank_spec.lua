local helper = require("spec.helper")
local game = require("spec.data.game")

-- Golden: pins Data/Bank and Cart's item counts against the stub game API
-- in spec/data/game.lua.
describe("Bank (golden)", function()
  local ns, w

  before_each(function()
    w = game.install()
    ns = helper.loadAddon()
    game.wire(ns)
  end)

  after_each(function()
    game.clear()
  end)

  it("IsOpen follows the bank window", function()
    assert.is_true(ns.Bank.IsOpen())
    w.bank.shown = false
    assert.is_false(ns.Bank.IsOpen())
    _G.BankFrame = nil
    assert.is_false(ns.Bank.IsOpen())
  end)

  it("Withdraw takes whole unlocked stacks from the bank tabs until each count is met", function()
    -- Tab 6: 20 Gromsblood (25 wanted, 5 left), a locked stack, then 10 more.
    -- Tab 7: 10 Stonescale Oil for 5 wanted. The reagent bag (5) is not the bank.
    local moved = ns.Bank.Withdraw({ [8846] = 25, [13423] = 5 })
    assert.equal(3, moved)
    assert.same({ { 6, 1 }, { 6, 3 }, { 7, 1 } }, w.used)
  end)

  it("Withdraw does nothing with the bank closed", function()
    w.bank.shown = false
    assert.equal(0, ns.Bank.Withdraw({ [8846] = 25 }))
    assert.same({}, w.used)
  end)

  it("IsOpen counts a truthy IsShown as open", function()
    _G.BankFrame = { IsShown = function() return 1 end }
    assert.is_true(ns.Bank.IsOpen())
  end)

  it("Withdraw moves nothing when the client cannot use container items", function()
    _G.C_Container.UseContainerItem = nil
    assert.equal(0, ns.Bank.Withdraw({ [8846] = 25 }))
  end)

  it("Withdraw counts only stacks whose move did not error", function()
    _G.C_Container.UseContainerItem = function() error("protected") end
    assert.equal(0, ns.Bank.Withdraw({ [8846] = 25 }))
  end)

  it("Withdraw finds no bank tabs without the inventory constants", function()
    _G.Constants = nil
    assert.equal(0, ns.Bank.Withdraw({ [8846] = 25 }))
    assert.same({}, w.used)
  end)
end)

describe("Cart counts (golden)", function()
  local ns

  before_each(function()
    game.install()
    ns = helper.loadAddon()
  end)

  after_each(function()
    game.clear()
  end)

  it("Owned counts the bank, InBags does not", function()
    assert.equal(54, ns.Cart.Owned(8846))
    assert.equal(4, ns.Cart.InBags(8846))
  end)

  it("is 0 for an item the player has none of", function()
    assert.equal(0, ns.Cart.Owned(13510))
  end)

  it("falls back to the global GetItemCount", function()
    _G.C_Item = {}
    assert.equal(33, ns.Cart.Owned(8846))
    assert.equal(3, ns.Cart.InBags(8846))
  end)

  it("is 0 when the client has no item count", function()
    _G.C_Item = {}
    _G.GetItemCount = nil
    assert.equal(0, ns.Cart.Owned(8846))
  end)
end)
