local _, ns = ...

-- Captures the open profession window as this character's snapshot.
-- Modeled on ForeverLedger's capture, which is proven on Forever, with
-- OneForAll's extra guards.
local Snapshot = ns.Snapshot
local blizzard = ns.Integrations.Blizzard

local CAPTURE_DELAY = 0.5

local capturePending = false

-- The profession a recipe belongs to, or nil when nothing can say. The
-- client's own answer first (unverified on Forever), then the static recipe
-- map when it is loaded.
local function ownerOf(recipeID)
  local _, _, root = blizzard.LineForRecipe(recipeID)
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
-- Another player's, a guild's or an NPC's window is not ours to save.
local function capture()
  if blizzard.IsForeignWindow() then
    return false
  end
  local professionID, name, rank, maxRank = ns.Recipes.OpenProfession()
  if not professionID then
    return false
  end
  local ids = blizzard.AllRecipeIDs()
  if #ids == 0 then
    return false
  end

  -- A cheap pass first: the flags alone decide whether anything changed,
  -- so a list update after every craft costs no schematic reads.
  local flags = {}
  for _, recipeID in ipairs(ids) do
    local info = blizzard.RecipeInfo(recipeID)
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
  -- Main/AuctionEvents.lua logs only items a known recipe makes.
  if ns.RebuildCraftedSet then
    ns.RebuildCraftedSet()
  end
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
