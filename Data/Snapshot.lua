local _, ns = ...

-- Saves the open profession's recipes as this character's snapshot
-- (Core/Snapshot.lua), and reads snapshots back. Modeled on ForeverLedger's
-- capture, which is proven on Forever, with OneForAll's extra guards.
local Snapshot = ns.Snapshot

local CAPTURE_DELAY = 0.5
-- Professions with no recipe window. GetProfessions lists them too.
local NO_RECIPES = {
  [182] = true, -- Herbalism
  [393] = true, -- Skinning
  [356] = true, -- Fishing
  [794] = true, -- Archaeology
}

local capturePending = false

local function call(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then
    return nil
  end
  return a, b, c
end

-- This character's snapshots, created on first use.
function Snapshot.All()
  local all = MarginatorDB.snapshots
  local key = ns.CharKey()
  all[key] = all[key] or {}
  return all[key]
end

-- Another player's, a guild's or an NPC's window is not ours to save.
local function foreignWindow()
  local api = C_TradeSkillUI
  return call(api.IsTradeSkillLinked) or call(api.IsTradeSkillGuild) or call(api.IsNPCCrafting) or false
end

-- The profession a recipe belongs to, or nil when nothing can say. The
-- client's own answer first (unverified on Forever, so pcall), then the
-- static recipe map when it is loaded.
local function ownerOf(recipeID)
  local _, _, root = call(C_TradeSkillUI.GetTradeSkillLineForRecipe, recipeID)
  if type(root) == "number" and root > 0 then
    return root
  end
  if ns.Learn and ns.RECIPE_MAP then
    return ns.Learn.OwnerOf(recipeID, ns.RECIPE_MAP)
  end
  return nil
end

-- The other professions this character's snapshots hold a recipe under.
local function savedUnderFor(snapshots)
  return function(recipeID)
    local set = {}
    for professionID, snapshot in pairs(snapshots) do
      if snapshot.recipes and snapshot.recipes[recipeID] then
        set[professionID] = true
      end
    end
    return set
  end
end

-- Returns { [professionID] = name } and { [professionID] = icon } for this
-- character's crafting professions, or empty tables when the client can't
-- say. A saved snapshot with the same name keeps its own ID, in case the
-- two APIs number a profession apart.
local function readProfessions()
  local known, icons = {}, {}
  if not GetProfessions or not GetProfessionInfo then
    return known, icons
  end
  local byName = {}
  for id, snapshot in pairs(Snapshot.All()) do
    if snapshot.name then
      byName[snapshot.name] = id
    end
  end
  -- GetProfessions returns up to six indexes, some nil.
  local ok, a, b, c, d, e, f = pcall(GetProfessions)
  if not ok then
    return known, icons
  end
  local list = { a, b, c, d, e, f }
  for index = 1, 6 do
    local professionIndex = list[index]
    if professionIndex then
      local read, name, icon, _, _, _, _, skillLine = pcall(GetProfessionInfo, professionIndex)
      if read and name and skillLine and not NO_RECIPES[skillLine] then
        local id = byName[name] or skillLine
        known[id] = name
        icons[id] = icon
      end
    end
  end
  return known, icons
end

-- Every profession this character has, gathering and secondary ones too, in
-- the client's order: { { name, icon, rank, maxRank, modifier } }. Empty when
-- the client can't say.
function Snapshot.ProfessionLevels()
  local levels = {}
  if not GetProfessions or not GetProfessionInfo then
    return levels
  end
  local ok, a, b, c, d, e, f = pcall(GetProfessions)
  if not ok then
    return levels
  end
  local list = { a, b, c, d, e, f }
  for index = 1, 6 do
    local professionIndex = list[index]
    if professionIndex then
      local read, name, icon, rank, maxRank, _, _, _, modifier = pcall(GetProfessionInfo, professionIndex)
      if read and name then
        levels[#levels + 1] = { name = name, icon = icon, rank = rank, maxRank = maxRank, modifier = modifier }
      end
    end
  end
  return levels
end

function Snapshot.KnownProfessions()
  return (readProfessions())
end

-- { [professionID] = icon texture }, for compact profession columns.
function Snapshot.ProfessionIcons()
  local _, icons = readProfessions()
  return icons
end

-- Drops snapshots of professions this character no longer has. Skipped
-- when the client lists none, which is more likely a failed read. `keep` is
-- the profession just read from its open window: it is plainly still known,
-- even if GetProfessions leaves it out or numbers it differently.
local function pruneDropped(snapshots, keep)
  local known = Snapshot.KnownProfessions()
  if next(known) == nil then
    return
  end
  for professionID in pairs(snapshots) do
    if professionID ~= keep and not known[professionID] then
      snapshots[professionID] = nil
    end
  end
end

-- Reads the open window and saves it when it changed. True when it saved.
local function capture()
  if not C_TradeSkillUI or not C_TradeSkillUI.GetAllRecipeIDs or foreignWindow() then
    return false
  end
  local professionID, name, rank, maxRank = ns.Recipes.OpenProfession()
  if not professionID then
    return false
  end
  local ids = call(C_TradeSkillUI.GetAllRecipeIDs)
  if type(ids) ~= "table" or #ids == 0 then
    return false
  end

  -- A cheap pass first: the flags alone decide whether anything changed,
  -- so a list update after every craft costs no schematic reads.
  local flags = {}
  for _, recipeID in ipairs(ids) do
    local info = call(C_TradeSkillUI.GetRecipeInfo, recipeID)
    if type(info) == "table" and info.learned ~= nil then
      flags[#flags + 1] = { id = recipeID, learned = info.learned == true }
    end
  end
  local snapshots = Snapshot.All()
  flags = Snapshot.Filter(flags, professionID, { ownerOf = ownerOf, savedUnder = savedUnderFor(snapshots) })
  local learnedCount = 0
  for _, flag in ipairs(flags) do
    if flag.learned then
      learnedCount = learnedCount + 1
    end
  end
  local signature = Snapshot.Signature(rank, maxRank, learnedCount, #flags)
  if not Snapshot.ShouldSave(snapshots[professionID], signature) then
    return false
  end

  local recipes = {}
  for _, flag in ipairs(flags) do
    local recipe = ns.Recipes.ReadOne(flag.id)
    if recipe then
      recipes[#recipes + 1] = recipe
    end
  end
  local snapshot = Snapshot.Build(professionID, name, rank, maxRank, recipes, time())
  if not snapshot then
    return false
  end
  -- The signature of what the client listed, not of what read cleanly, so
  -- an enchant that makes no item does not force a save on every update.
  snapshot.signature = signature
  snapshots[professionID] = snapshot
  pruneDropped(snapshots, professionID)
  ns.Debug.Log("snapshot saved", name, signature)
  return true
end

-- One capture per burst of events.
function Snapshot.CaptureSoon()
  if capturePending then
    return
  end
  capturePending = true
  C_Timer.After(CAPTURE_DELAY, function()
    capturePending = false
    local ok, saved = pcall(capture)
    if not ok then
      ns.Debug.Log("snapshot capture failed", saved)
    elseif saved then
      ns.RequestRefresh()
    end
  end)
end
