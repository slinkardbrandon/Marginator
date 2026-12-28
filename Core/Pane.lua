local _, ns = ...

-- Rules for the hub's recipe pane: how many crafts the bags cover, what its
-- main button does, what the auction house search holds, and how wide the
-- hub gets while the pane is open. Pure; UI/Hub/Pane.lua and
-- UI/Hub/Frame.lua pass in live state.
local Pane = {}
ns.Pane = Pane

-- Pixel snapping moves a width by less than this. A player moves it more.
local RESIZE_THRESHOLD = 1

-- How many crafts the bags cover right now. Direct reagents only: a part has
-- to be crafted first.
function Pane.Max(recipe, getInBags)
  if not recipe.reagents or #recipe.reagents == 0 then
    return 0
  end
  return ns.Queue.CoverFrom(recipe.reagents, recipe.hasCooldown and 1 or ns.Picks.MAX_OVERRIDE, getInBags)
end

-- The typed quantity as a number, 1 when it is not usable.
function Pane.Quantity(text)
  return ns.Picks.ClampOverride(text) or 1
end

-- The main button: { kind, text, enabled, count }. First match wins; count
-- is set only for "craft".
-- facts = { professionOpen, professionName, canOpen, inCombat, busy, max,
--           typed, onCooldown, missing }
function Pane.Action(facts)
  if not facts.professionOpen then
    return {
      kind = "open",
      text = "Open " .. (facts.professionName or "profession"),
      enabled = facts.canOpen == true and not facts.inCombat,
    }
  end
  if facts.busy then
    return { kind = "busy", text = "Crafting", enabled = false }
  end
  if facts.max < 1 then
    return { kind = "reagents", text = "Missing reagents", enabled = false }
  end
  if facts.onCooldown then
    return { kind = "cooldown", text = "On cooldown", enabled = false }
  end
  if facts.missing then
    return { kind = "blocked", text = "Needs " .. facts.missing, enabled = false }
  end
  local count = math.min(facts.typed, facts.max)
  return { kind = "craft", text = "Craft " .. count, enabled = true, count = count }
end

-- Prices one recipe from `recipes`, or nil when it is not there. ctx is the
-- ranking's; its parts are looked up in recipesByOutputFor instead.
function Pane.Result(recipes, recipeID, recipesByOutputFor, ctx)
  for _, recipe in ipairs(recipes) do
    if recipe.id == recipeID then
      local own = {}
      for key, value in pairs(ctx) do
        own[key] = value
      end
      own.recipesByOutputFor = recipesByOutputFor
      return ns.Profit.Evaluate(recipe, own)
    end
  end
  return nil
end

-- One row per reagent for `quantity` crafts, in recipe order.
function Pane.Reagents(result, quantity, getOwned, getInBags)
  local rows = {}
  for index, reagent in ipairs(result.reagents) do
    local need = reagent.quantity * quantity
    local inBags = getInBags(reagent.itemID) or 0
    rows[index] = {
      itemID = reagent.itemID,
      need = need,
      inBags = inBags,
      inBank = math.max((getOwned(reagent.itemID) or 0) - inBags, 0),
      unitCost = reagent.unitCost,
      source = reagent.source,
      enough = inBags >= need,
    }
  end
  return rows
end

-- Profit.PerItem plus the margin. Unknown fields stay nil.
function Pane.Summary(result, afterCut)
  local summary = ns.Profit.PerItem(result, afterCut)
  summary.margin = result.margin
  return summary
end

-- What to search at the auction house: the crafted item, then each reagent
-- no vendor sells, with the quantity needed.
function Pane.SearchItems(result, quantity, getVendorPrice)
  local outputItemID = result.recipe.outputItemID
  local items, seen = { { itemID = outputItemID } }, { [outputItemID] = true }
  for _, reagent in ipairs(result.reagents) do
    if not seen[reagent.itemID] and getVendorPrice(reagent.itemID) == nil then
      seen[reagent.itemID] = true
      items[#items + 1] = { itemID = reagent.itemID, quantity = reagent.quantity * quantity }
    end
  end
  return items
end

-- Whether the open recipe stays when the rail moves to `entry`.
function Pane.KeepOnLand(entry, recipeProfessionID)
  return entry.kind ~= "profession" or entry.professionID == recipeProfessionID
end

-- `widened` = { before, at }: the player's own width, and the one we last
-- set. Nil when we did not widen, or the player has resized since.
local function current(width, widened)
  if widened and math.abs(width - widened.at) < RESIZE_THRESHOLD then
    return widened
  end
  return nil
end

-- Makes room for the pane: `newWidth, widened`.
function Pane.Widen(width, needed, maxWidth, widened)
  widened = current(width, widened)
  local target = math.min(math.max(width, needed), maxWidth)
  if target <= width then
    return width, widened
  end
  return target, { before = widened and widened.before or width, at = target }
end

-- The width to save, which is never the temporary one.
function Pane.SavedWidth(width, widened)
  widened = current(width, widened)
  return widened and widened.before or width
end

-- The width to go back to when the pane closes.
function Pane.CloseWidth(width, widened, minWidth)
  return math.max(Pane.SavedWidth(width, widened), minWidth)
end
