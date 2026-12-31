-- What every variant of each upstream adapter must provide: the function
-- names, the arguments a test calls them with, and the kind of failure value
-- (docs/specs/2026-12-21-integrations-layer.md, "Failure values").
--   value    = nil
--   list     = {}
--   boolean  = false
--   none     = returns nothing
--   shopping = 0, skipped (0, 0 when the API is missing)
-- itemArg: the first argument is an item ID, so a non-number must fail too.
-- existence: only checks that upstream functions exist, so it is still true
-- when they exist but throw.
local contracts = {}

contracts.ITEM_ID = 13510

contracts.Auctionator = {
  AuctionPrice = { returns = "value", itemArg = true },
  VendorPrice = { returns = "value", itemArg = true },
  OnScan = { returns = "none", args = { function() end } },
  AfterCut = { returns = "value" },
  ScanTime = { returns = "value" },
  ScanDay0 = { returns = "value" },
  PriceHistory = { returns = "list", itemArg = true, args = { 5 } },
  HasShoppingLists = { returns = "boolean", existence = true },
  ReplaceShoppingList = {
    returns = "shopping",
    args = { "Marginator", { { name = "Black Lotus", quantity = 1 }, { name = "Dreamfoil", quantity = 5 } } },
  },
  HookCancellingTotals = { returns = "none" },
  Search = { returns = "boolean", args = { { { name = "Black Lotus", quantity = 1 } } } },
}

contracts.TSM = {
  IsAvailable = { returns = "boolean", existence = true },
  MarketValue = { returns = "value", itemArg = true },
  Historical = { returns = "value", itemArg = true },
  AvgSell = { returns = "value", itemArg = true },
  RegionSaleRate = { returns = "value", itemArg = true },
  RegionSoldPerDay = { returns = "value", itemArg = true },
  SaleRate = { returns = "value", itemArg = true },
  DownloadTime = { returns = "value" },
  OnCraftingUI = { returns = "boolean", args = { function() end } },
}

contracts.RECIPE_ID = 17635

-- existence: returns the client's frame, so it is a table whenever that
-- global is one, even when everything on it is broken.
contracts.Blizzard = {
  -- TradeSkill
  AllRecipeIDs = { returns = "list" },
  RecipeInfo = { returns = "value", args = { contracts.RECIPE_ID } },
  RecipeSchematic = { returns = "value", args = { contracts.RECIPE_ID } },
  OutputItemData = { returns = "value", args = { contracts.RECIPE_ID } },
  RecipeCooldown = { returns = "value", args = { contracts.RECIPE_ID } },
  Requirements = { returns = "list", args = { contracts.RECIPE_ID } },
  BaseProfession = { returns = "value" },
  LineForRecipe = { returns = "value", args = { contracts.RECIPE_ID } },
  IsForeignWindow = { returns = "boolean" },
  Craft = { returns = "none", args = { contracts.RECIPE_ID, 1 } },
  -- Bank
  IsBankOpen = { returns = "boolean" },
  BankContainers = { returns = "list" },
  ContainerSlots = { returns = "value", args = { 6 } },
  ContainerItem = { returns = "value", args = { 6, 1 } },
  UseContainerItem = { returns = "boolean", args = { 6, 1 } },
  ItemCount = { returns = "value", itemArg = true, args = { true } },
  -- AuctionHouse
  CommodityLow = { returns = "value", itemArg = true },
  ItemLow = { returns = "value", args = { { itemID = contracts.ITEM_ID, itemSuffix = 0 } } },
  -- OwnAuctions
  HookPosts = { returns = "none", args = { function() end } },
  HookCancel = { returns = "none", args = { function() end } },
  QueryOwned = { returns = "none" },
  OwnedAuctions = { returns = "list" },
  -- Mail
  HookMailLoot = { returns = "none", args = { function() end } },
  Invoice = { returns = "value", args = { 1 } },
  Header = { returns = "value", args = { 1 } },
  Attachment = { returns = "value", args = { 1 } },
  ExpiredSubject = { returns = "value" },
  -- Items
  ItemName = { returns = "value", itemArg = true },
  ItemInfo = { returns = "value", itemArg = true },
  LoadItem = { returns = "boolean", itemArg = true, args = { function() end } },
  -- Spells
  BaseCooldown = { returns = "value", args = { contracts.RECIPE_ID } },
  SpellInfo = { returns = "value", args = { contracts.RECIPE_ID } },
  IsCasting = { returns = "boolean" },
  -- Player
  Name = { returns = "value" },
  Realm = { returns = "value" },
  Money = { returns = "value" },
  Professions = { returns = "list" },
  UsesKeyDown = { returns = "boolean" },
  -- ProfessionsFrame
  Frame = { returns = "value", existence = true },
  IsShown = { returns = "boolean" },
  CraftingPage = { returns = "value" },
  BookPage = { returns = "value" },
  RecipeList = { returns = "value" },
  SchematicForm = { returns = "value" },
  TabSideBar = { returns = "value" },
  ParkFrame = { returns = "boolean" },
  UnparkFrame = { returns = "boolean" },
  CloseProfession = { returns = "boolean" },
}

-- The arguments for one call: the item ID first when the function takes one.
function contracts.argsFor(spec, itemID)
  local args = {}
  if spec.itemArg then
    args[1] = itemID
  end
  for _, arg in ipairs(spec.args or {}) do
    args[#args + 1] = arg
  end
  return args
end

-- Asserts that `results` (a packed return list) is the failure value.
-- `skipped` is what a shopping failure should report.
function contracts.assertFailure(spec, results, label, skipped)
  local kind = spec.returns
  if kind == "value" then
    assert(results.n <= 1 and results[1] == nil, label .. ": expected nil, got " .. tostring(results[1]))
  elseif kind == "list" then
    assert(type(results[1]) == "table" and next(results[1]) == nil, label .. ": expected {}")
  elseif kind == "boolean" then
    assert(results[1] == false, label .. ": expected false, got " .. tostring(results[1]))
  elseif kind == "none" then
    assert(results.n == 0, label .. ": expected no return values")
  elseif kind == "shopping" then
    assert(results[1] == 0 and results[2] == (skipped or 0),
      label .. ": expected 0, " .. tostring(skipped or 0) .. ", got " .. tostring(results[1]) .. ", "
        .. tostring(results[2]))
  else
    error("unknown failure kind " .. tostring(kind))
  end
end

function contracts.pack(...)
  return { n = select("#", ...), ... }
end

return contracts
