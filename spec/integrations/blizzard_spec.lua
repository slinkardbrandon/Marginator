local helper = require("spec.helper")
local contracts = require("spec.integrations.contracts")
local game = require("spec.data.game")

-- Contract: every Blizzard adapter exists, never throws, and returns its
-- failure value when the game API is missing, half there, or throwing.
local CONTRACT = contracts.Blizzard

-- Globals the adapters read, on top of the ones spec/data/game.lua stubs.
local EXTRA = {
  "UnitName", "GetRealmName", "GetMoney", "ProfessionsFrameTabSideBar", "HideUIPanel", "GetCVarBool",
  "Item", "C_AuctionHouse", "hooksecurefunc",
  "GetInboxInvoiceInfo", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxNumItems", "TakeInboxMoney", "TakeInboxItem",
  "AutoLootMailItem", "AUCTION_EXPIRED_MAIL_SUBJECT",
}

local FUNCTIONS = {
  "GetSpellBaseCooldown", "UnitCastingInfo", "GetProfessions", "GetProfessionInfo", "GetItemCount",
  "UnitName", "GetRealmName", "GetMoney", "HideUIPanel", "GetCVarBool",
  "GetInboxInvoiceInfo", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxNumItems", "TakeInboxMoney", "TakeInboxItem",
  "AutoLootMailItem", "hooksecurefunc",
}
local NAMESPACES = { "C_TradeSkillUI", "C_Container", "C_Item", "C_Spell", "Item", "C_AuctionHouse" }
local FRAMES = { "ProfessionsFrame", "BankFrame", "ProfessionsFrameTabSideBar" }

local function boom()
  error("upstream failed")
end

local function clearAll()
  game.clear()
  for _, name in ipairs(EXTRA) do
    _G[name] = nil
  end
end

local function setEach(names, value)
  for _, name in ipairs(names) do
    _G[name] = value
  end
end

-- Every function the adapters call, throwing.
local function throwingNamespace()
  local functionNames = {
    "GetAllRecipeIDs", "GetRecipeInfo", "GetRecipeSchematic", "GetRecipeOutputItemData", "GetRecipeCooldown",
    "GetRecipeRequirements", "GetBaseProfessionInfo", "GetTradeSkillLineForRecipe", "IsTradeSkillLinked",
    "IsTradeSkillGuild", "IsNPCCrafting", "CraftRecipe", "GetContainerNumSlots", "GetContainerItemInfo",
    "UseContainerItem", "GetItemCount", "GetItemNameByID", "GetItemInfo", "GetSpellInfo",
    "CloseTradeSkill", "CreateFromItemID",
    "GetNumCommoditySearchResults", "GetCommoditySearchResultInfo", "GetNumItemSearchResults",
    "GetItemSearchResultInfo",
    "PostItem", "PostCommodity", "ConfirmPostItem", "ConfirmPostCommodity", "CancelAuction",
    "QueryOwnedAuctions", "GetNumOwnedAuctions",
    "GetOwnedAuctionInfo", "GetItemID",
  }
  local namespace = {}
  for _, name in ipairs(functionNames) do
    namespace[name] = boom
  end
  return namespace
end

-- Each scenario sets the globals; `framePresent` means ProfessionsFrame is
-- a table, so Frame() returns it.
local SCENARIOS = {
  missing = { install = function() clearAll() end },
  empty = {
    framePresent = true,
    install = function()
      setEach(NAMESPACES, {})
      _G.ProfessionsFrame = {}
      _G.BankFrame = {}
      _G.Constants = {}
    end,
  },
  wrongTypes = {
    install = function()
      setEach(NAMESPACES, 42)
      setEach(FUNCTIONS, 42)
      setEach(FRAMES, 42)
      _G.Constants = 42
      _G.NUM_BAG_SLOTS = "4"
      _G.AUCTION_EXPIRED_MAIL_SUBJECT = 42
    end,
  },
  wrongFields = {
    framePresent = true,
    install = function()
      _G.ProfessionsFrame = { IsShown = 42, CraftingPage = 42, BookPage = 42 }
      _G.BankFrame = { IsShown = 42 }
      _G.Constants = { InventoryConstants = 42 }
    end,
  },
  throwing = {
    framePresent = true,
    install = function()
      for _, name in ipairs(NAMESPACES) do
        _G[name] = throwingNamespace()
      end
      setEach(FUNCTIONS, boom)
      _G.ProfessionsFrame = { IsShown = boom }
      _G.BankFrame = { IsShown = boom }
      _G.Constants = { InventoryConstants = { NumCharacterBankSlots = 2 } }
    end,
  },
}

describe("Blizzard adapter contract", function()
  after_each(clearAll)

  -- rawget: the fallbacks in Integrations/Init.lua must not count as defined.
  it("defines every contract function", function()
    local adapter = helper.loadAddon().Integrations.Blizzard
    for name in pairs(CONTRACT) do
      assert.is_function(rawget(adapter, name), name)
    end
  end)

  it("is absent on another game type", function()
    local ns = helper.loadAddon({ gameType = "mainline" })
    assert.is_nil(rawget(ns.Integrations.Blizzard, "RecipeInfo"))
  end)

  it("falls back to failure values when no variant loads", function()
    local adapter = helper.loadAddon({ gameType = "mainline" }).Integrations.Blizzard
    for name, spec in pairs(CONTRACT) do
      local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
      contracts.assertFailure(spec, results, "fallback " .. name)
    end
  end)

  for scenario, setup in pairs(SCENARIOS) do
    it("returns failure values without throwing when the game API is " .. scenario, function()
      setup.install()
      local adapter = helper.loadAddon().Integrations.Blizzard
      for name, spec in pairs(CONTRACT) do
        local label = scenario .. " " .. name
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, contracts.ITEM_ID))))
        if spec.existence and setup.framePresent then
          assert.is_table(results[1], label)
        else
          contracts.assertFailure(spec, results, label)
        end
      end
    end)
  end

  it("fails a non-number item ID without calling the client", function()
    local calls = 0
    local function counted()
      calls = calls + 1
      return 1
    end
    _G.C_Item = { GetItemCount = counted, GetItemNameByID = counted, GetItemInfo = counted }
    _G.GetItemCount = counted
    _G.Item = { CreateFromItemID = counted }
    _G.C_AuctionHouse = { GetNumCommoditySearchResults = counted, GetCommoditySearchResultInfo = counted }
    local adapter = helper.loadAddon().Integrations.Blizzard
    for name, spec in pairs(CONTRACT) do
      if spec.itemArg then
        local results = contracts.pack(adapter[name](unpack(contracts.argsFor(spec, "13510"))))
        contracts.assertFailure(spec, results, "non-number " .. name)
      end
    end
    assert.are.equal(0, calls)
  end)

  describe("auction search results", function()
    local ITEM_KEY = { itemID = 13510, itemSuffix = 0 }
    local adapter, rows

    before_each(function()
      rows = {}
      local function count(wanted)
        return function(key) return key == wanted and #rows or 0 end
      end
      local function row(wanted)
        return function(key, index) return key == wanted and rows[index] or nil end
      end
      _G.C_AuctionHouse = {
        GetNumCommoditySearchResults = count(13510),
        GetCommoditySearchResultInfo = row(13510),
        GetNumItemSearchResults = count(ITEM_KEY),
        GetItemSearchResultInfo = row(ITEM_KEY),
      }
      adapter = helper.loadAddon().Integrations.Blizzard
    end)

    it("CommodityLow is the lowest unit price of unsorted rows", function()
      rows = { { unitPrice = 300 }, { unitPrice = 100 }, { unitPrice = 200 } }
      assert.equal(100, adapter.CommodityLow(13510))
    end)

    it("CommodityLow only counts positive numbers", function()
      rows = { { unitPrice = 0 }, { unitPrice = "5" }, {}, { unitPrice = 200 } }
      assert.equal(200, adapter.CommodityLow(13510))
    end)

    it("ItemLow is the lowest buyout, skipping bid-only auctions", function()
      rows = { { bidAmount = 5 }, { buyoutAmount = 300 }, { buyoutAmount = 250 }, { bidAmount = 1, buyoutAmount = 0 } }
      assert.equal(250, adapter.ItemLow(ITEM_KEY))
    end)

    it("ItemLow is nil when every auction is bid-only", function()
      rows = { { bidAmount = 5 }, { bidAmount = 6 } }
      assert.is_nil(adapter.ItemLow(ITEM_KEY))
    end)

    it("is nil with no rows, or when a row throws", function()
      assert.is_nil(adapter.CommodityLow(13510))
      assert.is_nil(adapter.ItemLow(ITEM_KEY))
      rows = { { unitPrice = 100, buyoutAmount = 100 } }
      _G.C_AuctionHouse.GetCommoditySearchResultInfo = boom
      _G.C_AuctionHouse.GetItemSearchResultInfo = boom
      assert.is_nil(adapter.CommodityLow(13510))
      assert.is_nil(adapter.ItemLow(ITEM_KEY))
    end)

    it("ItemLow is nil for a key that is not a table", function()
      assert.is_nil(adapter.ItemLow(13510))
      assert.is_nil(adapter.ItemLow(nil))
    end)
  end)

  describe("own auctions and mail", function()
    local adapter, hooks

    before_each(function()
      hooks = {}
      _G.hooksecurefunc = function(target, name, handler)
        if type(target) == "string" then
          target, name, handler = _G, target, name
        end
        hooks[name] = { target = target, handler = handler }
      end
      _G.C_Item = { GetItemID = function(location) return location.itemID end }
      _G.C_AuctionHouse = {
        PostItem = function() end,
        PostCommodity = function() end,
        ConfirmPostItem = function() end,
        ConfirmPostCommodity = function() end,
        CancelAuction = function() end,
        GetNumOwnedAuctions = function() return 3 end,
        GetOwnedAuctionInfo = function(index)
          return ({
            { auctionID = 11, itemKey = { itemID = 13510 }, quantity = 17, status = 0, timeLeftSeconds = 7200 },
            { auctionID = 12, itemKey = { itemID = 13511 }, status = 1 },
            { auctionID = 13 },
          })[index]
        end,
      }
      _G.Enum = { AuctionStatus = { Sold = 1 } }
      _G.TakeInboxMoney = function() end
      _G.TakeInboxItem = function() end
      _G.AutoLootMailItem = function() end
      _G.GetInboxInvoiceInfo = function(index)
        if index == 1 then
          return "seller", "Flask of the Titans", "Buyer", 50000, 50000, 120, 2500, nil, 1, 0, 5
        end
      end
      _G.GetInboxHeaderInfo = function(index)
        if index == 1 then
          return nil, nil, "Auction House", "Auction successful: Flask of the Titans", 47620, 0, 29.5
        end
      end
      _G.GetInboxNumItems = function() return 50, 63 end
      _G.GetInboxItem = function(index, attachment)
        if index == 2 and attachment == 1 then
          return "Flask of the Titans", 13510, 134829, 4
        end
      end
      _G.AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
      adapter = helper.loadAddon().Integrations.Blizzard
    end)

    after_each(function()
      _G.Enum = nil
    end)

    it("HookPosts reports item, units, seconds and unit price from both post calls", function()
      local posts = {}
      adapter.HookPosts(function(...) posts[#posts + 1] = { ... } end)
      hooks.PostCommodity.handler({ itemID = 13510 }, 1, 5, 9000)
      hooks.PostItem.handler({ itemID = 13511 }, 2, 4, nil, 40000)
      hooks.PostItem.handler({ itemID = 13511 }, 9, 0, nil, 40000)
      hooks.ConfirmPostCommodity.handler({ itemID = 13510 }, 3, 2, 8000)
      hooks.ConfirmPostItem.handler({ itemID = 13511 }, 1, 1, nil, 500)
      assert.same({
        { 13510, 5, 7200, 9000, false, false }, { 13511, 4, 28800, 40000, true, false },
        { 13510, 2, 86400, 8000, false, true }, { 13511, 1, 7200, 500, true, true },
      }, posts)
    end)

    it("HookCancel passes the auction ID, and a throwing callback never escapes", function()
      local seen
      adapter.HookCancel(function(auctionID)
        seen = auctionID
        error("boom")
      end)
      assert.has_no.errors(function() hooks.CancelAuction.handler(11) end)
      assert.equal(11, seen)
    end)

    it("OwnedAuctions maps rows and skips one with no item", function()
      assert.same({
        { auctionID = 11, itemID = 13510, units = 17, status = 0, left = 7200 },
        { auctionID = 12, itemID = 13511, units = 1, status = 1 },
      }, adapter.OwnedAuctions())
    end)

    it("HookMailLoot hooks all three loot calls by name", function()
      local looted = {}
      adapter.HookMailLoot(function(index) looted[#looted + 1] = index end)
      for _, name in ipairs({ "TakeInboxMoney", "TakeInboxItem", "AutoLootMailItem" }) do
        assert.equal(_G, hooks[name].target, name)
        hooks[name].handler(3)
      end
      assert.same({ 3, 3, 3 }, looted)
    end)

    it("reads the invoice, header, attachment and expired subject", function()
      assert.same({ type = "seller", itemName = "Flask of the Titans", gross = 50000, cut = 2500, units = 5 },
        adapter.Invoice(1))
      assert.is_nil(adapter.Invoice(2))
      assert.same({ subject = "Auction successful: Flask of the Titans", money = 47620, daysLeft = 29.5 },
        adapter.Header(1))
      assert.is_nil(adapter.Header(2))
      assert.same({ itemID = 13510, units = 4 }, adapter.Attachment(2))
      assert.is_nil(adapter.Attachment(1))
      assert.equal("Auction expired: ", adapter.ExpiredSubject())
    end)

    it("MailCount gives mails shown and in all, and nil without the API", function()
      assert.same({ 50, 63 }, { adapter.MailCount() })
      _G.GetInboxNumItems = nil
      assert.is_nil(helper.loadAddon().Integrations.Blizzard.MailCount())
    end)
  end)

  describe("with the game API present", function()
    local adapter, w, crafted

    before_each(function()
      w = game.install()
      crafted = {}
      _G.C_TradeSkillUI.CraftRecipe = function(...)
        crafted[#crafted + 1] = { ... }
      end
      _G.C_Item.GetItemNameByID = function(itemID) return itemID == 13510 and "Flask of the Titans" or nil end
      _G.C_Item.GetItemInfo = function(itemID)
        if itemID == 13510 then
          return "Flask of the Titans", "|Hitem:13510|h[Flask of the Titans]|h", 1
        end
      end
      _G.UnitName = function(unit) return unit == "player" and "Alt1" or nil end
      _G.GetRealmName = function() return "Realm" end
      _G.GetMoney = function() return 1234567 end
      _G.ProfessionsFrame.BookPage = { book = true }
      _G.ProfessionsFrame.CraftingPage.RecipeList = { list = true }
      _G.ProfessionsFrame.CraftingPage.SchematicForm = { form = true }
      _G.ProfessionsFrameTabSideBar = { bar = true }
      adapter = helper.loadAddon().Integrations.Blizzard
    end)

    it("passes every return value through", function()
      assert.same({ 3600, true, 0, 0 }, { adapter.RecipeCooldown(17187) })
      assert.same({ 9999, "Line", 171 }, { adapter.LineForRecipe(17635) })
      assert.same({ 86400000, 0 }, { adapter.BaseCooldown(11479) })
      assert.same({ "Flask of the Titans", "|Hitem:13510|h[Flask of the Titans]|h", 1 }, { adapter.ItemInfo(13510) })
      assert.equal(w.recipes[17635].info, adapter.RecipeInfo(17635))
      assert.equal(w.recipes[17635].schematic, adapter.RecipeSchematic(17635))
      assert.equal(w.recipes[17635].output, adapter.OutputItemData(17635))
      assert.equal(w.recipes[17635].requirements, adapter.Requirements(17635))
      assert.equal(w.base, adapter.BaseProfession())
      assert.equal(w.order, adapter.AllRecipeIDs())
      assert.equal("Flask of the Titans", adapter.ItemName(13510))
      assert.equal(3000, adapter.SpellInfo(17635).castTime)
    end)

    it("reports the player", function()
      assert.equal("Alt1", adapter.Name())
      assert.equal("Realm", adapter.Realm())
      assert.equal(1234567, adapter.Money())
      assert.is_false(adapter.IsCasting())
      w.casting = "Flask of the Titans"
      assert.is_true(adapter.IsCasting())
    end)

    it("joins a Forever first and last name", function()
      _G.UnitName = function(unit) if unit == "player" then return "Mrs", "Poppy" end end
      assert.equal("Mrs Poppy", adapter.Name())
    end)

    it("ignores a realm in UnitName's second value", function()
      _G.UnitName = function(unit) if unit == "player" then return "Alt1", "Some-Realm" end end
      assert.equal("Alt1", adapter.Name())
    end)

    it("UsesKeyDown reads the action button setting", function()
      local asked
      _G.GetCVarBool = function(name)
        asked = name
        return true
      end
      assert.is_true(adapter.UsesKeyDown())
      assert.equal("ActionButtonUseKeyDown", asked)
      _G.GetCVarBool = function() return false end
      assert.is_false(adapter.UsesKeyDown())
    end)

    it("lists professions by index with GetProfessionInfo's values, skipping ones that fail", function()
      local professions = adapter.Professions()
      assert.equal(3, #professions)
      assert.equal(1, professions[1].index)
      assert.same({ n = 8, "Alchemy", 136240, 300, 300, 2, 0, 171, 0 }, professions[1].info)
      assert.equal(2, professions[2].index)
      assert.equal(4, professions[3].index)
      assert.equal("Cooking", professions[3].info[1])
    end)

    it("IsForeignWindow is true when any of its three calls is", function()
      assert.is_false(adapter.IsForeignWindow())
      for _, key in ipairs({ "linked", "guild", "npc" }) do
        w.foreign = { [key] = true }
        assert.is_true(adapter.IsForeignWindow(), key)
      end
    end)

    it("Craft passes the recipe and count", function()
      assert.equal(0, select("#", adapter.Craft(17635, 3)))
      assert.same({ { 17635, 3 } }, crafted)
    end)

    it("reads the bank", function()
      assert.is_true(adapter.IsBankOpen())
      assert.same({ 6, 7 }, adapter.BankContainers())
      assert.equal(3, adapter.ContainerSlots(6))
      assert.equal(w.containers[6][3], adapter.ContainerItem(6, 3))
      assert.is_true(adapter.UseContainerItem(7, 2))
      assert.same({ { 7, 2 } }, w.used)
    end)

    it("LoadItem asks for the item and passes the callback on", function()
      local asked, loaded = nil, 0
      _G.Item = {
        CreateFromItemID = function(_, itemID)
          asked = itemID
          return { ContinueOnItemLoad = function(_, callback) callback() end }
        end,
      }
      assert.is_true(adapter.LoadItem(13510, function() loaded = loaded + 1 end))
      assert.equal(13510, asked)
      assert.equal(1, loaded)
    end)

    it("LoadItem is false when the client refuses the item", function()
      _G.Item = {
        CreateFromItemID = function()
          return { ContinueOnItemLoad = function() error("item is empty") end }
        end,
      }
      assert.is_false(adapter.LoadItem(13510, function() end))
    end)

    it("ItemCount prefers C_Item, else the global", function()
      assert.equal(54, adapter.ItemCount(8846, true))
      assert.equal(4, adapter.ItemCount(8846, false))
      _G.C_Item.GetItemCount = nil
      assert.equal(33, adapter.ItemCount(8846, true))
    end)

    it("reaches into the profession window", function()
      assert.equal(_G.ProfessionsFrame, adapter.Frame())
      assert.is_true(adapter.IsShown())
      assert.equal(_G.ProfessionsFrame.CraftingPage, adapter.CraftingPage())
      assert.same({ book = true }, adapter.BookPage())
      assert.same({ list = true }, adapter.RecipeList())
      assert.same({ form = true }, adapter.SchematicForm())
      assert.same({ bar = true }, adapter.TabSideBar())
      w.frame.shown = false
      assert.is_false(adapter.IsShown())
    end)
  end)
end)
