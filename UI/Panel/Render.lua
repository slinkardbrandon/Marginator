local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal

local EMPTY_PICKS = "Nothing worth crafting right now"

local function columnFacts(searching)
  return {
    -- By what the results cover, which trails the rail for a moment.
    scope = Panel.scope == "all" and "all" or "profession",
    searching = searching,
    hasSaleRate = ns.SaleRate.IsAvailable(),
    canSkillUp = ns.SkillUp.Any(Panel.results),
  }
end

-- Refills the search results from the last ranking and the bags. Does
-- nothing unless searching. `resetScroll` true goes back to the top.
function Panel.RenderSearch(resetScroll)
  local searchTable = Panel.searchTable
  if not searchTable or not ns.Hub.Searching() then
    return
  end
  local search = ns.Hub.state.search
  local hasText = ns.Search.Query(search.text) ~= ""
  if hasText then
    ns.Hub.LoadItemNames()
  end
  searchTable:SetColumns(columnFacts(true))
  local found = ns.Search.Find(Panel.results or {}, search.text, search.canMakeOnly, {
    -- Not Style.ItemName, which makes up a name for an item not loaded yet.
    getItemName = ns.Integrations.Blizzard.ItemName,
    getInBags = ns.Cart.InBags,
  })
  searchTable:SetEmptyText(hasText and "No recipes match" or "Nothing your bags cover")
  searchTable:SetItems(ns.Search.Rows(found, hasText, searchTable:SortKey()), resetScroll)
end

-- Shows the active tab, or the search results over it, and refills it from
-- the last results.
function Panel.Render()
  if not Panel.frame then
    return
  end
  local searching = ns.Hub.Searching()
  -- No tab's content shows while searching.
  local tab = not searching and ns.Hub.ActiveTab() or nil
  ns.Hub.RefreshTabs()

  Panel.recipeTable:SetColumns(columnFacts(false))
  Panel.recipeTable:SetItems(ns.Rank.Rows(Panel.results or {}, Panel.recipeTable:SortKey()))
  Panel.pickView:SetItems(Panel.picks or {})
  Panel.pickView:SetEmptyText(Panel.emptyText or EMPTY_PICKS)

  Panel.searchTable:SetShown(searching)
  Panel.RenderSearch()
  Panel.recipeTable:SetShown(tab == "all")
  internal.renderLearn(tab)
  Panel.pickView:SetShown(tab == "picks")
  Panel.footer:SetShown(tab == "picks")
  -- Showing Queue, History or Settings fires its OnShow, which rebuilds it.
  Panel.queueView.frame:SetShown(tab == "queue")
  Panel.historyView.frame:SetShown(tab == "history")
  Panel.settingsView.frame:SetShown(tab == "settings")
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
  ns.Hub.RepriceRecipe()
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
