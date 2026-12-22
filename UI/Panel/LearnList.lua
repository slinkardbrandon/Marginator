local _, ns = ...

local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

local HIDDEN_GROUPS = {
  { key = "missingPrice", label = "Missing a price" },
  { key = "notProfitable", label = "Not profitable today" },
  { key = "outclassed", label = "Shares a cooldown with a better recipe you know" },
  { key = "slow", label = "Slow sellers" },
}

-- Ranked rows in the chosen sort, then "Hidden (N)" and, when open, each
-- non-empty hidden group under its own subheader.
local function buildLearnList(learn)
  local items = {}
  if not learn then
    return items
  end
  local key, ascending = internal.learnSort()
  for _, row in ipairs(ns.Learn.Sort(learn.ranked, key, ascending)) do
    items[#items + 1] = { learnRow = row }
  end
  local hiddenCount = 0
  for _, group in ipairs(HIDDEN_GROUPS) do
    hiddenCount = hiddenCount + #learn.hidden[group.key]
  end
  if hiddenCount == 0 then
    return items
  end
  local open = MarginatorDB.learnHiddenOpen == true
  items[#items + 1] = { toggle = true, label = (open and "- " or "+ ") .. "Hidden (" .. hiddenCount .. ")" }
  if open then
    for _, group in ipairs(HIDDEN_GROUPS) do
      local rows = learn.hidden[group.key]
      if #rows > 0 then
        items[#items + 1] = { divider = true, label = group.label .. " (" .. #rows .. ")" }
        for _, row in ipairs(rows) do
          items[#items + 1] = { learnRow = row }
        end
      end
    end
  end
  return items
end

-- Which Learn view fits: book page or not, and whether any row needs more
-- skill than the character has. With none, the Skill column says nothing.
local function learnViewKey()
  local key = Panel.learnScope == "all" and "all" or "profession"
  if Panel.learnShowSkill then
    key = key .. "+skill"
  end
  return key
end

internal.renderLearn = function(tab)
  local view = Panel.learnViews[learnViewKey()]
  for _, other in pairs(Panel.learnViews) do
    if other ~= view then
      other:SetShown(false)
    end
  end
  local items = buildLearnList(Panel.learn)
  view:SetEmptyText(Panel.learnEmptyText or "")
  view:SetItems(items)
  local key = internal.learnSort()
  for buttonKey, button in pairs(view.headerButtons) do
    Style.SetColor(button.Text, buttonKey == key and COLORS.WHITE or COLORS.GOLD)
  end
  view:SetShown(tab == "learn")
end

-- view = { scope, hasSnapshot }. Stores the rows; re-renders if Learn is up.
function Panel.SetLearn(learn, view)
  view = view or {}
  Panel.learn = learn
  Panel.learnScope = view.scope
  internal.trendCache = {}
  Panel.learnShowSkill = false
  local count = #learn.ranked
  for _, row in ipairs(learn.ranked) do
    Panel.learnShowSkill = Panel.learnShowSkill or row.tooHigh
  end
  for _, group in ipairs(HIDDEN_GROUPS) do
    local rows = learn.hidden[group.key] or {}
    count = count + #rows
    for _, row in ipairs(rows) do
      Panel.learnShowSkill = Panel.learnShowSkill or row.tooHigh
    end
  end
  internal.professionIcons = view.scope == "all" and ns.Snapshot.ProfessionIcons() or {}
  local empty = count == 0
  if not view.hasSnapshot then
    Panel.learnEmptyText = view.scope == "all" and "Open each profession once" or "Open this profession once"
  elseif empty then
    Panel.learnEmptyText = "You know every recipe here"
  else
    Panel.learnEmptyText = nil
  end
  if Panel.frame and internal.activeTab() == "learn" then
    Panel.Render()
  end
end
