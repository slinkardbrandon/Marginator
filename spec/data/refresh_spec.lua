local helper = require("spec.helper")
local world = require("spec.data.world")

-- Main/ is skipped by helper.loadAddon, so each test loads the files it needs.
describe("Price refresh", function()
  local ns, w, timers, counts, hubShown

  local function loadMain(file)
    assert(loadfile("Main/" .. file))("Marginator", ns)
  end

  -- Runs every timer waiting now, not the ones they start.
  local function runTimers()
    local due = timers
    timers = {}
    for _, callback in ipairs(due) do
      callback()
    end
  end

  local function counter(name)
    counts[name] = 0
    return function() counts[name] = counts[name] + 1 end
  end

  before_each(function()
    w = world.install()
    ns = helper.loadAddon()
    timers, counts, hubShown = {}, {}, true
    _G.C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }

    local function noop() end
    ns.Main = { handlers = {}, initSavedVariables = noop, migrateLayout = noop }
    ns.Style = { Chat = noop }
    ns.Hub = { Init = noop, IsShown = function() return hubShown end }
    ns.Tracker = { Init = noop }
    ns.AuctionEvents = { OnAddonLoaded = noop }
    ns.Batch = { Init = noop, Refresh = counter("batch") }
    ns.CraftLogList = { Refresh = counter("craftLog") }
    ns.GetCraftLog = function() return {} end
    ns.Integrations.Blizzard.IsShown = function() return false end

    loadMain("Refresh.lua")
    ns.Refresh = counter("hub")
  end)

  after_each(function()
    _G.C_Timer = nil
    world.clear()
  end)

  it("is not swallowed by a hub refresh already waiting", function()
    ns.RequestRefresh()
    ns.RequestPriceRefresh()
    runTimers()
    assert.equal(1, counts.craftLog)
    assert.equal(1, counts.batch)
  end)

  it("refreshes each screen once for a burst of requests", function()
    ns.RequestPriceRefresh()
    ns.RequestPriceRefresh()
    ns.RequestPriceRefresh()
    assert.same({ hub = 0, craftLog = 0, batch = 0 }, counts)
    runTimers()
    assert.same({ hub = 1, craftLog = 1, batch = 1 }, counts)
  end)

  it("refreshes again for a request after the burst", function()
    ns.RequestPriceRefresh()
    runTimers()
    ns.RequestPriceRefresh()
    runTimers()
    assert.same({ hub = 2, craftLog = 2, batch = 2 }, counts)
  end)

  it("skips only the ranking while the hub and Blizzard's window are hidden", function()
    hubShown = false
    ns.RequestPriceRefresh()
    runTimers()
    assert.same({ hub = 0, craftLog = 1, batch = 1 }, counts)
  end)

  it("runs after an Auctionator scan, through one registration", function()
    loadMain("Handlers.lua")
    ns.Main.handlers.ADDON_LOADED("Marginator")
    assert.equal(1, #w.registered)
    w.registered[1].callback()
    assert.equal(0, counts.craftLog)
    runTimers()
    assert.same({ hub = 1, craftLog = 1, batch = 1 }, counts)
  end)
end)
