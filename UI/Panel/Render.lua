local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local EMPTY_PICKS = "Nothing worth crafting right now"

-- Shows the active tab and refills it from the last results.
function Panel.Render()
  if not Panel.frame then
    return
  end
  local tab = internal.activeTab()
  for key, button in pairs(Panel.tabButtons) do
    Style.SetColor(button.Text, key == tab and COLORS.WHITE or COLORS.GREY)
  end

  local recipeView = Panel.scope == "all" and Panel.recipeViewAll or Panel.recipeView
  local otherRecipeView = recipeView == Panel.recipeView and Panel.recipeViewAll or Panel.recipeView
  recipeView:SetItems(internal.buildRecipeList(Panel.results or {}, recipeView.columns))
  Panel.pickView:SetItems(Panel.picks or {})
  Panel.pickView:SetEmptyText(Panel.emptyText or EMPTY_PICKS)
  internal.updateRecipeHeader(recipeView)

  otherRecipeView:SetShown(false)
  recipeView:SetShown(tab == "all")
  internal.renderLearn(tab)
  Panel.pickView:SetShown(tab == "picks")
  Panel.footer:SetShown(tab == "picks")
  -- Showing the Queue tab fires its OnShow, which rebuilds it.
  Panel.queueView.frame:SetShown(tab == "queue")
  internal.updateFooter()
end

-- Why the book page's Craft today is empty, or nil for the usual text.
local function bookEmptyText(reason)
  if not reason then
    return nil
  end
  if reason.total == 0 then
    return "No snapshots yet: open each profession once"
  end
  if reason.unpricedProducts > 0 then
    return reason.unpricedProducts .. " of " .. reason.total .. " products have no price: run an Auctionator scan"
  end
  if #reason.neverOpened > 0 then
    return EMPTY_PICKS .. ". Open " .. table.concat(reason.neverOpened, ", ") .. " once to include them"
  end
  return nil
end

-- view = { scope = "profession"|"all", status = Snapshot.Status list (book
-- page), emptyReason = Snapshot.EmptyReason (book page) }.
function Panel.SetResults(results, picks, ctx, view)
  view = view or {}
  Panel.results = results
  Panel.picks = picks
  Panel.ctx = ctx
  Panel.scope = view.scope
  if Panel.scopeLabel then
    Panel.scopeLabel:SetText(internal.scopeText(view.scope))
  end
  Panel.status = view.status
  Panel.emptyText = view.scope == "all" and bookEmptyText(view.emptyReason) or nil
  Panel.Render()
  if ns.RecipePanel then
    ns.RecipePanel.Refresh()
  end
end

-- The current result for one recipe, in either scope, or nil.
function Panel.ResultFor(recipeID)
  for _, result in ipairs(Panel.results or {}) do
    if result.recipe.id == recipeID then
      return result
    end
  end
  return nil
end

-- Re-picks from the current results after a dismiss or an override, without
-- re-reading recipes or prices.
function Panel.Reselect()
  if not Panel.results or not Panel.ctx then
    return
  end
  Panel.picks = ns.Picks.Select(Panel.results, Panel.ctx)
  Panel.Render()
end
