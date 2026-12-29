local helper = require("spec.helper")

describe("Search", function()
  local Search

  local GOLDTHORN, VIAL, LEATHER, THREAD = 3821, 3371, 4234, 2321
  local ALCHEMY, COOKING = 171, 185

  local itemNames, bags, ctx

  before_each(function()
    Search = helper.load().Search
    itemNames = {
      [GOLDTHORN] = "Goldthorn",
      [VIAL] = "Empty Vial",
      [LEATHER] = "Heavy Leather",
      [THREAD] = "Fine Thread",
    }
    bags = {}
    ctx = {
      getItemName = function(itemID) return itemNames[itemID] end,
      getInBags = function(itemID) return bags[itemID] or 0 end,
    }
  end)

  -- reagents = { [itemID] = quantity }, fields go on the result and
  -- recipeFields on its recipe.
  local function result(name, reagents, fields, recipeFields)
    local recipe = { name = name, reagents = {} }
    for itemID, quantity in pairs(reagents) do
      recipe.reagents[#recipe.reagents + 1] = { itemID = itemID, quantity = quantity }
    end
    for key, value in pairs(recipeFields or {}) do
      recipe[key] = value
    end
    local r = { recipe = recipe, status = "profit", profit = 1 }
    for key, value in pairs(fields or {}) do
      r[key] = value
    end
    return r
  end

  local function names(list)
    local out = {}
    for i, entry in ipairs(list) do
      out[i] = entry.recipe.name
    end
    return out
  end

  -- Recipe names, with dividers as "-- label".
  local function lines(rows)
    local out = {}
    for i, row in ipairs(rows) do
      out[i] = row.divider and "-- " .. row.label or row.recipe.name
    end
    return out
  end

  describe("Find", function()
    it("finds a recipe by name, whatever the case and outer spaces", function()
      local results = {
        result("Goldthorn Tea", { [VIAL] = 1 }),
        result("Bandage", { [THREAD] = 1 }),
      }
      for _, text in ipairs({ "GOLDTHORN", " goldthorn " }) do
        local found = Search.Find(results, text, false, ctx)
        assert.are.same({ "Goldthorn Tea" }, names(found.names))
        assert.are.same({}, names(found.ingredients))
      end
    end)

    it("finds a recipe that only uses the item, under ingredients", function()
      local results = { result("Elixir of Agility", { [GOLDTHORN] = 1, [VIAL] = 1 }) }
      local found = Search.Find(results, "goldthorn", false, ctx)
      assert.are.same({}, names(found.names))
      assert.are.same({ "Elixir of Agility" }, names(found.ingredients))
    end)

    it("lists a recipe that matches both ways once, under names", function()
      local found = Search.Find({ result("Goldthorn Tea", { [GOLDTHORN] = 1 }) }, "goldthorn", false, ctx)
      assert.are.same({ "Goldthorn Tea" }, names(found.names))
      assert.are.same({}, names(found.ingredients))
    end)

    it("takes pattern characters literally", function()
      local results = {
        result("Two-Handed Oil", { [VIAL] = 1 }),
        result("Potion (Minor)", { [VIAL] = 1 }),
        result("Bandage", { [THREAD] = 1 }),
      }
      assert.are.same({ "Two-Handed Oil" }, names(Search.Find(results, "-", false, ctx).names))
      assert.are.same({ "Potion (Minor)" }, names(Search.Find(results, "(", false, ctx).names))
    end)

    it("does not match a reagent with no name yet, and does once it has one", function()
      local results = { result("Elixir of Agility", { [GOLDTHORN] = 1 }) }
      itemNames[GOLDTHORN] = nil
      assert.are.same({}, names(Search.Find(results, "goldthorn", false, ctx).ingredients))
      itemNames[GOLDTHORN] = "Goldthorn"
      assert.are.same({ "Elixir of Agility" }, names(Search.Find(results, "goldthorn", false, ctx).ingredients))
    end)

    it("lists everything the bags cover for the toggle alone, with the count", function()
      bags = { [GOLDTHORN] = 7, [VIAL] = 20 }
      local found = Search.Find({
        result("Elixir of Agility", { [GOLDTHORN] = 2, [VIAL] = 1 }),
        result("Armor Kit", { [LEATHER] = 1 }),
        result("Vial Polish", { [VIAL] = 4 }),
      }, "", true, ctx)
      assert.are.same({ "Elixir of Agility", "Vial Polish" }, names(found.names))
      assert.are.equal(3, found.names[1].canMake)
      assert.are.equal(5, found.names[2].canMake)
      assert.are.same({}, found.ingredients)
    end)

    it("applies the toggle and the text together", function()
      bags = { [GOLDTHORN] = 1, [LEATHER] = 1 }
      local found = Search.Find({
        result("Goldthorn Tea", { [GOLDTHORN] = 1 }),
        result("Goldthorn Vial", { [VIAL] = 1 }),
        result("Elixir of Agility", { [GOLDTHORN] = 1 }),
        result("Big Elixir", { [GOLDTHORN] = 5 }),
        result("Armor Kit", { [LEATHER] = 1 }),
      }, "goldthorn", true, ctx)
      assert.are.same({ "Goldthorn Tea" }, names(found.names))
      assert.are.same({ "Elixir of Agility" }, names(found.ingredients))
    end)

    it("hides a recipe missing a reagent or on cooldown with the toggle, not with text alone", function()
      bags = { [GOLDTHORN] = 5 }
      local results = {
        result("Goldthorn Vial", { [GOLDTHORN] = 1, [VIAL] = 1 }),
        result("Goldthorn Transmute", { [GOLDTHORN] = 1 }, nil, { hasCooldown = true, onCooldown = true }),
      }
      assert.are.same({}, names(Search.Find(results, "goldthorn", true, ctx).names))
      assert.are.same({ "Goldthorn Vial", "Goldthorn Transmute" },
        names(Search.Find(results, "goldthorn", false, ctx).names))
    end)

    it("lists an unpriced recipe the bags cover", function()
      bags = { [VIAL] = 1 }
      local unpriced = result("Mystery", { [VIAL] = 1 }, { status = "unknown" })
      unpriced.profit = nil
      assert.are.same({ "Mystery" }, names(Search.Find({ unpriced }, "", true, ctx).names))
    end)

    it("leaves the results it was given unchanged", function()
      bags = { [VIAL] = 3 }
      local given = result("Polish", { [VIAL] = 1 })
      local results = { given }
      local found = Search.Find(results, "polish", true, ctx)
      assert.are.equal(3, found.names[1].canMake)
      assert.are_not.equal(given, found.names[1])
      assert.is_nil(given.canMake)
      assert.are.same({ result("Polish", { [VIAL] = 1 }) }, results)
    end)
  end)

  it("MissingNames lists each unnamed reagent once", function()
    itemNames[GOLDTHORN], itemNames[VIAL] = nil, nil
    local missing = Search.MissingNames({
      result("Elixir of Agility", { [GOLDTHORN] = 1, [VIAL] = 1 }),
      result("Goldthorn Tea", { [GOLDTHORN] = 1 }),
      result("Armor Kit", { [LEATHER] = 1 }),
    }, ctx.getItemName)
    table.sort(missing)
    assert.are.same({ VIAL, GOLDTHORN }, missing)
  end)

  it("IsActive needs more than spaces, or the toggle", function()
    assert.is_false(Search.IsActive(nil, false))
    assert.is_false(Search.IsActive("", nil))
    assert.is_false(Search.IsActive("   ", false))
    assert.is_true(Search.IsActive("a", false))
    assert.is_true(Search.IsActive("", true))
  end)

  describe("Rows", function()
    local function found()
      return {
        names = {
          result("Leather Loss", {}, { profit = -5, status = "loss" }),
          result("Leather Small", {}, { profit = 2 }),
          result("Leather Big", {}, { profit = 9 }),
        },
        ingredients = { result("Armor Kit", {}, { profit = 50 }) },
      }
    end

    it("labels each section that has rows, with text", function()
      assert.are.same({
        "-- Name matches", "Leather Big", "Leather Small", "Leather Loss",
        "-- Uses a matching ingredient", "Armor Kit",
      }, lines(Search.Rows(found(), true, "profit", true)))

      local onlyNames, onlyIngredients = found(), found()
      onlyNames.ingredients, onlyIngredients.names = {}, {}
      assert.are.same({ "-- Name matches", "Leather Big", "Leather Small", "Leather Loss" },
        lines(Search.Rows(onlyNames, true, "profit", true)))
      assert.are.same({ "-- Uses a matching ingredient", "Armor Kit" },
        lines(Search.Rows(onlyIngredients, true, "profit", true)))
      assert.are.same({}, Search.Rows({ names = {}, ingredients = {} }, true, "profit", true))
    end)

    it("has no dividers without text, and keeps losses last either way round", function()
      local all = { names = found().names, ingredients = {} }
      assert.are.same({ "Leather Big", "Leather Small", "Leather Loss" },
        lines(Search.Rows(all, false, "profit", true)))
      assert.are.same({ "Leather Small", "Leather Big", "Leather Loss" },
        lines(Search.Rows(all, false, "profit", false)))
    end)
  end)

  describe("KeepOnMove", function()
    local ALL, QUEUE, HISTORY = { kind = "all" }, { kind = "queue" }, { kind = "history" }
    local function profession(id)
      return { kind = "profession", professionID = id }
    end

    it("stays when the move lands on the open recipe's profession", function()
      -- "Open Alchemy" in the pane, then the rail.
      assert.is_true(Search.KeepOnMove(ALL, profession(ALCHEMY), ALCHEMY, false))
      assert.is_true(Search.KeepOnMove(ALL, profession(ALCHEMY), ALCHEMY, true))
    end)

    it("clears on another profession, or with no recipe open", function()
      assert.is_false(Search.KeepOnMove(ALL, profession(COOKING), ALCHEMY, true))
      assert.is_false(Search.KeepOnMove(ALL, profession(COOKING), nil, true))
      assert.is_false(Search.KeepOnMove(ALL, { kind = "profession" }, nil, true))
    end)

    it("stays on the way to All professions", function()
      assert.is_true(Search.KeepOnMove(profession(ALCHEMY), ALL, nil, true))
      assert.is_true(Search.KeepOnMove(QUEUE, ALL, nil, true))
    end)

    it("clears on a click of the entry already selected", function()
      assert.is_false(Search.KeepOnMove(ALL, { kind = "all" }, ALCHEMY, true))
      assert.is_false(Search.KeepOnMove(profession(ALCHEMY), profession(ALCHEMY), ALCHEMY, true))
    end)

    it("clears on the way to Queue or History", function()
      assert.is_false(Search.KeepOnMove(ALL, QUEUE, ALCHEMY, true))
      assert.is_false(Search.KeepOnMove(profession(ALCHEMY), HISTORY, ALCHEMY, true))
    end)

    it("stays when the same entry lands again without a click, on History too", function()
      assert.is_true(Search.KeepOnMove(ALL, { kind = "all" }, nil, false))
      assert.is_true(Search.KeepOnMove(profession(COOKING), profession(COOKING), nil, false))
      assert.is_true(Search.KeepOnMove(HISTORY, { kind = "history" }, nil, false))
    end)
  end)
end)
