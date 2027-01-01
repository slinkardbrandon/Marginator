local helper = require("spec.helper")

-- Loads every file the .toc lists, UI and Main included, against stub
-- globals. Nothing runs past load time, so this only catches a manifest that
-- loads a file before something it reads while loading.
describe("whole addon", function()
  local before, previous

  before_each(function()
    before = {}
    for key, value in pairs(_G) do
      before[key] = value
    end
    previous = getmetatable(_G)
  end)

  after_each(function()
    setmetatable(_G, previous)
    -- Drop globals loading created and put back any it overwrote.
    local created = {}
    for key in pairs(_G) do
      if before[key] == nil then
        created[#created + 1] = key
      end
    end
    for _, key in ipairs(created) do
      _G[key] = nil
    end
    for key, value in pairs(before) do
      if rawget(_G, key) ~= value then
        rawset(_G, key, value)
      end
    end
  end)

  it("loads in .toc order without a load-time error", function()
    local stub = {}
    setmetatable(stub, {
      __index = function() return stub end,
      __call = function() return stub end,
    })
    setmetatable(_G, { __index = function() return stub end })
    local ok, ns = pcall(helper.loadAddon, { skip = {} })
    setmetatable(_G, previous)
    assert.is_true(ok, tostring(ns))
    -- Money moves both the picks and a post's deposit.
    local called = {}
    ns.RequestRefresh = function() called[#called + 1] = "refresh" end
    ns.AuctionEvents.OnMoney = function() called[#called + 1] = "deposit" end
    ns.Main.handlers.PLAYER_MONEY()
    assert.are.same({ "deposit", "refresh" }, called)
  end)
end)
