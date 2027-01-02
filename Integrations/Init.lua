local _, ns = ...

-- Every call into another addon or the game goes through an adapter here.
-- Each upstream has one folder per game variant under it, and the .toc
-- loads only the variant that matches the client. Adapters fill these.

local function returnNil()
  return nil
end

local function returnNothing() end

local function returnFalse()
  return false
end

local function returnEmptyList()
  return {}
end

-- Failure values for a client no variant matched, so callers get nil and
-- unknown prices instead of "attempt to call a nil value". Main/Handlers.lua checks
-- with rawget, so these never count as a loaded integration.
local FALLBACKS = {
  Auctionator = {
    AuctionPrice = returnNil,
    VendorPrice = returnNil,
    OnScan = returnNothing,
    AfterCut = returnNil,
    ScanTime = returnNil,
    ScanDay0 = returnNil,
    PriceHistory = returnEmptyList,
    HasShoppingLists = returnFalse,
    ReplaceShoppingList = function()
      return 0, 0
    end,
    HookCancellingTotals = returnNothing,
    Search = returnFalse,
  },
  TSM = {
    IsAvailable = returnFalse,
    MarketValue = returnNil,
    Historical = returnNil,
    AvgSell = returnNil,
    RegionSaleRate = returnNil,
    RegionSoldPerDay = returnNil,
    SaleRate = returnNil,
    DownloadTime = returnNil,
    OnCraftingUI = returnFalse,
  },
  Blizzard = {
    AllRecipeIDs = returnEmptyList,
    RecipeInfo = returnNil,
    RecipeSchematic = returnNil,
    OutputItemData = returnNil,
    RecipeCooldown = returnNil,
    Requirements = returnEmptyList,
    BaseProfession = returnNil,
    LineForRecipe = returnNil,
    IsForeignWindow = returnFalse,
    Craft = returnNothing,
    IsBankOpen = returnFalse,
    BankContainers = returnEmptyList,
    ContainerSlots = returnNil,
    ContainerItem = returnNil,
    UseContainerItem = returnFalse,
    ItemCount = returnNil,
    CommodityLow = returnNil,
    ItemLow = returnNil,
    HookPosts = returnNothing,
    HookCancel = returnNothing,
    QueryOwned = returnNothing,
    OwnedAuctions = returnEmptyList,
    HookMailLoot = returnNothing,
    Invoice = returnNil,
    Header = returnNil,
    Attachment = returnNil,
    ExpiredSubject = returnNil,
    ItemName = returnNil,
    ItemInfo = returnNil,
    LoadItem = returnFalse,
    BaseCooldown = returnNil,
    SpellInfo = returnNil,
    IsCasting = returnFalse,
    Name = returnNil,
    Realm = returnNil,
    Money = returnNil,
    Professions = returnEmptyList,
    Frame = returnNil,
    IsShown = returnFalse,
    CraftingPage = returnNil,
    BookPage = returnNil,
    RecipeList = returnNil,
    SchematicForm = returnNil,
    TabSideBar = returnNil,
    ParkFrame = returnFalse,
    UnparkFrame = returnFalse,
    CloseProfession = returnFalse,
    UsesKeyDown = returnFalse,
  },
}

ns.Integrations = {}
for upstream, fallback in pairs(FALLBACKS) do
  ns.Integrations[upstream] = setmetatable({}, { __index = fallback })
end
