local _, ns = ...

-- Snapshots: one profession's recipes for one character, learned or not,
-- saved when its window was last open. They let the book page rank every
-- profession and the Learn tab list recipes not yet learned. Pure; the
-- capture in Data/Snapshot/ passes in what the client reports.
--
-- Snapshot = { name, rank, maxRank, syncedAt, signature, format,
--              recipes = { [recipeID] = { id, name, icon, outputItemID, yield,
--                                         learned, reagents, hasCooldown,
--                                         difficulty } } }
-- snapshots = { [professionID] = Snapshot }, one character's.
local Snapshot = {}
ns.Snapshot = Snapshot

-- Raise it when a snapshot gains a field, so older ones are saved again.
-- 2 added difficulty.
Snapshot.FORMAT = 2

-- "rank:maxRank:learned:total". The total catches recipes a patch adds.
function Snapshot.Signature(rank, maxRank, learnedCount, totalCount)
  return table.concat({ tostring(rank), tostring(maxRank), tostring(learnedCount), tostring(totalCount) }, ":")
end

local function holdsElsewhere(set, professionID)
  for id in pairs(set or {}) do
    if id ~= professionID then
      return true
    end
  end
  return false
end

-- The recipes kept for this profession. Unlearned recipes from another
-- profession's window leak into the client's list on Forever, so an
-- unlearned recipe is dropped when ctx.ownerOf(id) names another profession,
-- or when ownerOf can't say and ctx.savedUnder(id) holds it under another.
-- A learned recipe is always this window's own.
function Snapshot.Filter(recipes, professionID, ctx)
  local kept = {}
  for _, recipe in ipairs(recipes or {}) do
    local keep = true
    if recipe.learned == false then
      local owner = ctx.ownerOf and ctx.ownerOf(recipe.id)
      if owner ~= nil then
        keep = owner == professionID
      elseif ctx.savedUnder then
        keep = not holdsElsewhere(ctx.savedUnder(recipe.id), professionID)
      end
    end
    if keep then
      kept[#kept + 1] = recipe
    end
  end
  return kept
end

local function copyReagents(reagents)
  local list = {}
  for index, reagent in ipairs(reagents or {}) do
    list[index] = { itemID = reagent.itemID, quantity = reagent.quantity }
  end
  return list
end

-- A new snapshot, or nil when nothing usable was read. A recipe whose
-- learned flag is nil is still loading and is skipped.
function Snapshot.Build(professionID, name, rank, maxRank, recipes, now)
  local saved, learnedCount, totalCount = {}, 0, 0
  for _, recipe in ipairs(recipes or {}) do
    if recipe.learned ~= nil then
      saved[recipe.id] = {
        id = recipe.id,
        name = recipe.name,
        icon = recipe.icon,
        outputItemID = recipe.outputItemID,
        yield = recipe.yield,
        learned = recipe.learned == true,
        reagents = copyReagents(recipe.reagents),
        hasCooldown = recipe.hasCooldown == true,
        difficulty = recipe.difficulty,
      }
      totalCount = totalCount + 1
      if recipe.learned then
        learnedCount = learnedCount + 1
      end
    end
  end
  if totalCount == 0 then
    return nil
  end
  return {
    professionID = professionID,
    name = name,
    rank = rank,
    maxRank = maxRank,
    syncedAt = now,
    signature = Snapshot.Signature(rank, maxRank, learnedCount, totalCount),
    format = Snapshot.FORMAT,
    recipes = saved,
  }
end

function Snapshot.ShouldSave(existing, signature)
  return not (existing and existing.signature == signature and existing.format == Snapshot.FORMAT)
end

local function sortedIDs(map)
  local ids = {}
  for id in pairs(map or {}) do
    ids[#ids + 1] = id
  end
  table.sort(ids)
  return ids
end

-- A copy with profession fields, so callers never write into saved data.
local function tagged(recipe, professionID, snapshot)
  local copy = {}
  for key, value in pairs(recipe) do
    copy[key] = value
  end
  copy.professionID = professionID
  copy.professionName = snapshot.name
  copy.professionRank = snapshot.rank
  return copy
end

-- Every learned recipe in a stable order, and recipesByOutputFor(id): that
-- profession's learned recipes by output item. The lowest recipe ID wins
-- when two make the same item. Unlearned recipes never feed make-vs-buy.
function Snapshot.Merge(snapshots)
  local recipes, indexes = {}, {}
  for _, professionID in ipairs(sortedIDs(snapshots)) do
    local snapshot = snapshots[professionID]
    local index = {}
    indexes[professionID] = index
    for _, recipeID in ipairs(sortedIDs(snapshot.recipes)) do
      local recipe = snapshot.recipes[recipeID]
      if recipe.learned then
        local copy = tagged(recipe, professionID, snapshot)
        copy.skillUp = ns.SkillUp.Level(recipe.difficulty, snapshot.rank, snapshot.maxRank)
        recipes[#recipes + 1] = copy
        if not index[copy.outputItemID] then
          index[copy.outputItemID] = copy
        end
      end
    end
  end
  local function recipesByOutputFor(professionID)
    return (professionID ~= nil and indexes[professionID]) or {}
  end
  return recipes, recipesByOutputFor
end

-- Unlearned recipes of one profession, or of every one for nil, each with
-- professionID, professionName and professionRank set.
function Snapshot.Unlearned(snapshots, professionID)
  local list = {}
  for _, id in ipairs(sortedIDs(snapshots)) do
    if professionID == nil or id == professionID then
      local snapshot = snapshots[id]
      for _, recipeID in ipairs(sortedIDs(snapshot.recipes)) do
        local recipe = snapshot.recipes[recipeID]
        if recipe.learned == false then
          list[#list + 1] = tagged(recipe, id, snapshot)
        end
      end
    end
  end
  return list
end

-- Flips a saved unlearned recipe to learned. True when it changed one.
function Snapshot.MarkLearned(snapshots, recipeID)
  local changed = false
  for _, snapshot in pairs(snapshots or {}) do
    local recipe = snapshot.recipes and snapshot.recipes[recipeID]
    if recipe and recipe.learned == false then
      recipe.learned = true
      changed = true
    end
  end
  return changed
end

-- Drops snapshots saved under profession 0, for every character. Older
-- versions saved the open recipes there when the client named no profession,
-- which listed them twice. `all` is keyed by character, then profession.
function Snapshot.DropNoProfession(all)
  for _, snapshots in pairs(all or {}) do
    snapshots[0] = nil
  end
end

-- One line per profession, known or saved, sorted by name. A profession
-- never opened has nil syncedAt and ageSeconds.
function Snapshot.Status(snapshots, knownProfessions, now)
  local names = {}
  for id, name in pairs(knownProfessions or {}) do
    names[id] = name
  end
  for id, snapshot in pairs(snapshots or {}) do
    names[id] = names[id] or snapshot.name
  end
  local status = {}
  for id, name in pairs(names) do
    local snapshot = snapshots and snapshots[id]
    local syncedAt = snapshot and snapshot.syncedAt
    status[#status + 1] = {
      professionID = id,
      name = name,
      syncedAt = syncedAt,
      ageSeconds = syncedAt and now and math.max(0, now - syncedAt) or nil,
    }
  end
  table.sort(status, function(a, b)
    if a.name ~= b.name then
      return tostring(a.name) < tostring(b.name)
    end
    return a.professionID < b.professionID
  end)
  return status
end

-- Why the book page has nothing to suggest.
function Snapshot.EmptyReason(results, status)
  local reason = { neverOpened = {}, unpricedProducts = 0, unpricedReagents = 0, total = #(results or {}) }
  for _, line in ipairs(status or {}) do
    if line.syncedAt == nil then
      reason.neverOpened[#reason.neverOpened + 1] = line.name
    end
  end
  for _, result in ipairs(results or {}) do
    if result.sale == nil then
      reason.unpricedProducts = reason.unpricedProducts + 1
    end
    if result.cost == nil then
      reason.unpricedReagents = reason.unpricedReagents + 1
    end
  end
  return reason
end
