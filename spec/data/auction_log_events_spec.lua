local helper = require("spec.helper")

-- Main/AuctionEvents.lua against stubbed adapters. Main/ is skipped by
-- helper.loadAddon, so this loads the two files it needs.
describe("Auction log events", function()
  local NOW = 1797900000
  local TITANS, WISDOM, LINEN = 13510, 13511, 2589
  local ns, handlers, blizzard, clock, money, owned, timers
  local onPost, onCancel, onLoot, queries
  local mails, mailCount

  local function events()
    return ns.GetAuctionLog().events
  end

  before_each(function()
    clock, money, owned, timers, queries, mails = 100, 10000, {}, {}, 0, {}
    mailCount = 10
    _G.MarginatorDB = { auctionLogs = {}, snapshots = {} }
    _G.time = function() return NOW end
    _G.GetTime = function() return clock end
    _G.C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    ns = helper.loadAddon()
    ns.Main = { handlers = {} }
    handlers = ns.Main.handlers
    ns.Hub = { state = { atAuctionHouse = true } }
    ns.Debug = { Log = function() end }
    ns.Snapshot.All = function() return {} end
    ns.Snapshot.Merge = function()
      return { { outputItemID = TITANS }, { outputItemID = WISDOM } }
    end
    blizzard = ns.Integrations.Blizzard
    blizzard.Name = function() return "Alt1" end
    blizzard.Realm = function() return "Realm" end
    blizzard.Money = function() return money end
    blizzard.ItemName = function(itemID)
      return ({ [TITANS] = "Flask of the Titans", [WISDOM] = "Flask of Distilled Wisdom" })[itemID]
    end
    blizzard.HookPosts = function(fn) onPost = fn end
    blizzard.HookCancel = function(fn) onCancel = fn end
    blizzard.HookMailLoot = function(fn) onLoot = fn end
    blizzard.QueryOwned = function() queries = queries + 1 end
    blizzard.OwnedAuctions = function() return owned end
    blizzard.Header = function(index) return mails[index] and mails[index].header end
    blizzard.Invoice = function(index) return mails[index] and mails[index].invoice end
    blizzard.Attachment = function(index) return mails[index] and mails[index].attachment end
    blizzard.MailCount = function() return mailCount, mailCount end
    blizzard.ExpiredSubject = function() return "Auction expired: " end
    for _, file in ipairs({ "Storage.lua", "AuctionEvents.lua" }) do
      assert(loadfile("Main/" .. file))("Marginator", ns)
    end
    ns.AuctionEvents.OnAddonLoaded()
  end)

  after_each(function()
    for _, name in ipairs({ "MarginatorDB", "time", "GetTime", "C_Timer" }) do
      _G[name] = nil
    end
  end)

  it("records a single post with the money drop as its deposit", function()
    onPost(TITANS, 5, 7200, 9000, false)
    money = 9960
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.equal(1, #events())
    local post = events()[1]
    assert.same({ "post", TITANS, 5, 7200, 9000, 40, "live", NOW },
      { post.kind, post.itemID, post.units, post.duration, post.price, post.deposit, post.source, post.at })
    assert.equal(1, queries)
  end)

  it("takes the deposit from the money event when the gold leaves after the confirmation", function()
    onPost(TITANS, 5, 7200, 9000, false)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.is_nil(events()[1].deposit)
    money = 9960
    ns.AuctionEvents.OnMoney()
    assert.equal(40, events()[1].deposit)
    -- A later purchase is not a deposit.
    money = 5000
    ns.AuctionEvents.OnMoney()
    assert.equal(40, events()[1].deposit)
  end)

  it("takes no deposit from money that moves too late, or after another post", function()
    onPost(TITANS, 5, 7200, 9000, false)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    clock = clock + 6
    money = 9000
    ns.AuctionEvents.OnMoney()
    assert.is_nil(events()[1].deposit)

    onPost(TITANS, 5, 7200, 9000, false)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    onPost(LINEN, 20, 7200, 10, false)
    money = 8900
    ns.AuctionEvents.OnMoney()
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.is_nil(events()[2].deposit)
  end)

  it("records overlapping posts without a deposit, and ignores items no recipe makes", function()
    onPost(TITANS, 5, 7200, 9000, false)
    onPost(LINEN, 20, 7200, 10, false)
    onPost(TITANS, 7, 7200, 9000, false)
    money = 9900
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    -- The linen's confirmation took the linen's place, not the second flask's.
    assert.equal(1, #events())
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.equal(2, #events())
    assert.equal(5, events()[1].units)
    assert.equal(7, events()[2].units)
    assert.is_nil(events()[1].deposit)
    assert.is_nil(events()[2].deposit)
  end)

  it("lets a confirm take the place of the post the game held back", function()
    onPost(TITANS, 5, 7200, 9000, false, false)
    clock = clock + 4
    onPost(TITANS, 5, 7200, 9000, false, true)
    clock = clock + 4
    money = 9960
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.equal(1, #events())
    assert.equal(40, events()[1].deposit)
  end)

  it("drops a post the game does not confirm within 5 seconds", function()
    onPost(TITANS, 5, 7200, 9000, false)
    clock = clock + 6
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    assert.equal(0, #events())
  end)

  it("waits for the multisell to finish for a multi-unit PostItem", function()
    onPost(TITANS, 3, 7200, 9000, true)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    handlers.AUCTION_MULTISELL_UPDATE(2, 3)
    assert.equal(0, #events())
    handlers.AUCTION_MULTISELL_UPDATE(3, 3)
    assert.equal(1, #events())
    assert.equal(3, events()[1].units)
  end)

  it("keeps a long multisell alive while it reports progress", function()
    onPost(TITANS, 20, 7200, 9000, true)
    for created = 1, 19 do
      clock = clock + 1
      handlers.AUCTION_MULTISELL_UPDATE(created, 20)
    end
    clock = clock + 1
    handlers.AUCTION_MULTISELL_UPDATE(20, 20)
    assert.equal(1, #events())
    assert.equal(20, events()[1].units)
  end)

  it("records a partial fill from the owned list at the lot's price, only at the auction house", function()
    onPost(TITANS, 20, 7200, 9000, false)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    ns.AuctionEvents.OnAuctionHouseShow()
    owned = { { auctionID = 1, itemID = TITANS, units = 20, status = 0 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    owned = { { auctionID = 1, itemID = TITANS, units = 17, status = 0 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    assert.equal(2, #events())
    local sale = events()[2]
    assert.same({ "sale", 3, 9000, "live" }, { sale.kind, sale.units, sale.price, sale.source })
    ns.Hub.state.atAuctionHouse = false
    owned = { { auctionID = 1, itemID = TITANS, units = 10, status = 0 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    assert.equal(2, #events())
  end)

  it("records a cancel of the auction's units, and no sale when it leaves the list", function()
    ns.AuctionEvents.OnAuctionHouseShow()
    owned = { { auctionID = 4, itemID = TITANS, units = 17, status = 0 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    onCancel(4)
    handlers.AUCTION_CANCELED(0)
    owned = {}
    handlers.OWNED_AUCTIONS_UPDATED()
    assert.equal(1, #events())
    assert.same({ "cancel", TITANS, 17 }, { events()[1].kind, events()[1].itemID, events()[1].units })
  end)

  it("asks for the list again to settle an auction that left it with no cancel seen", function()
    ns.AuctionEvents.OnAuctionHouseShow()
    owned = { { auctionID = 4, itemID = TITANS, units = 17, status = 0, left = 7200 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    owned = {}
    handlers.OWNED_AUCTIONS_UPDATED()
    handlers.OWNED_AUCTIONS_UPDATED()
    assert.equal(0, #events())
    assert.equal(1, #timers)
    local before = queries
    clock = clock + 11
    timers[1]()
    assert.equal(before + 1, queries)
    handlers.OWNED_AUCTIONS_UPDATED()
    assert.same({ "cancel", 17 }, { events()[1].kind, events()[1].units })
  end)

  it("ignores AUCTION_CANCELED with no pending cancel, which is a sale", function()
    handlers.AUCTION_CANCELED(99)
    assert.equal(0, #events())
    assert.equal(1, queries)
  end)

  it("matches a sale mail to live sales once, however many loot hooks fire", function()
    ns.AuctionEvents.OnAuctionHouseShow()
    onPost(TITANS, 5, 7200, 9000, false)
    handlers.AUCTION_HOUSE_AUCTION_CREATED()
    owned = { { auctionID = 1, itemID = TITANS, units = 5, status = 0 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    owned = { { auctionID = 1, itemID = TITANS, units = 5, status = 1 } }
    handlers.OWNED_AUCTIONS_UPDATED()
    mails[1] = {
      header = { subject = "Auction successful: Flask of the Titans", money = 47500, daysLeft = 29.5 },
      invoice = { type = "seller", itemName = "Flask of the Titans", gross = 50000, cut = 2500, units = 5 },
    }
    handlers.MAIL_SHOW()
    onLoot(1)
    onLoot(1)
    assert.equal(2, #events())
    assert.equal(5, events()[2].mailed)
    assert.equal(50000, events()[2].gross)
  end)

  it("counts two identical mails looted one after another at the same index", function()
    mails[1] = {
      header = { subject = "Auction successful: Flask of Distilled Wisdom", money = 9500, daysLeft = 29 },
      invoice = { type = "seller", itemName = "Flask of Distilled Wisdom", gross = 10000, cut = 500, units = 1 },
    }
    onLoot(1)
    mailCount = 9
    onLoot(1)
    assert.equal(2, #events())
  end)

  it("counts a slow sale mail once when it is looted again later", function()
    mails[1] = {
      header = { subject = "Auction successful: Flask of Distilled Wisdom", money = 9500, daysLeft = 29 },
      invoice = { type = "seller", itemName = "Flask of Distilled Wisdom", gross = 10000, cut = 500, units = 1 },
    }
    onLoot(1)
    clock = clock + 2
    mails[1].header.money = 0
    mails[1].header.daysLeft = 28.99
    onLoot(1)
    assert.equal(1, #events())
  end)

  it("counts a slow expired mail once, and never dates it in the future", function()
    mails[1] = {
      header = { subject = "Auction expired: Flask of the Titans", money = 0, daysLeft = 30.04 },
      attachment = { itemID = TITANS, units = 10 },
    }
    onLoot(1)
    clock = clock + 2
    onLoot(1)
    assert.equal(1, #events())
    assert.equal(NOW, events()[1].at)
  end)

  it("records an unmatched sale mail as a mail sale at the backdated time", function()
    mails[1] = {
      header = { subject = "Auction successful: Flask of Distilled Wisdom", money = 9500, daysLeft = 29 },
      invoice = { type = "seller", itemName = "Flask of Distilled Wisdom", gross = 10000, cut = 500, units = 1 },
    }
    onLoot(1)
    assert.equal(1, #events())
    assert.same({ "sale", WISDOM, 1, "mail", NOW - 86400 },
      { events()[1].kind, events()[1].itemID, events()[1].units, events()[1].source, events()[1].at })
  end)

  it("records an expired mail from its attachment", function()
    mails[2] = {
      header = { subject = "Auction expired: Flask of the Titans", money = 0, daysLeft = 30 },
      attachment = { itemID = TITANS, units = 4 },
    }
    onLoot(2)
    onLoot(2)
    assert.equal(1, #events())
    local expire = events()[1]
    assert.same({ "expire", 4, "mail", NOW }, { expire.kind, expire.units, expire.source, expire.at })
  end)
end)
