local _, ns = ...

-- The countdown of the running stack, and starting one.
local Batch = ns.Batch
local state = Batch.state
local internal = Batch.internal
local CraftTime = ns.CraftTime

local function nowMs()
  return GetTime() * 1000
end

-- The running stack, or "" when nothing is crafting.
function Batch.CountdownText()
  if not state.countdown then
    return ""
  end
  return "Crafting " .. state.countdownName .. ": "
    .. CraftTime.Format(CraftTime.Left(state.countdown, nowMs())) .. " left"
end

-- True while a stack runs or the player is casting anything.
function Batch.IsCrafting()
  return state.countdown ~= nil or ns.Recipes.IsCasting()
end

local function updateCountdown()
  for _, view in ipairs(state.views) do
    view:UpdateCountdown()
  end
  ns.Hub.RefreshRecipe()
end

local function clearCountdown()
  state.countdown = nil
  if state.countdownTicker then
    state.countdownTicker:Cancel()
    state.countdownTicker = nil
  end
  updateCountdown()
end

-- Drops the countdown if a craft event was missed, or once the player has
-- not been casting for two ticks: a stack has no gap that long.
local function tickCountdown()
  if not state.countdown then
    clearCountdown()
    return
  end
  if CraftTime.IsStale(state.countdown, nowMs()) then
    clearCountdown()
    return
  end
  if ns.Recipes.IsCasting() then
    state.idleTicks = 0
  else
    state.idleTicks = state.idleTicks + 1
    if state.idleTicks >= 2 then
      clearCountdown()
      return
    end
  end
  updateCountdown()
end

-- Starts a stack of `n` crafts. Returns true if it did. Never starts one
-- while a stack is running, so spamming the key cannot restart it. Must run
-- from a click or key press: the game only crafts on a hardware event.
function Batch.CraftRecipe(recipeID, n, name)
  if Batch.IsCrafting() then
    return false
  end
  ns.Integrations.Blizzard.Craft(recipeID, n)
  state.countdown = CraftTime.Start(recipeID, n, ns.Recipes.CastTime(recipeID), nowMs())
  state.countdownName = name
  state.idleTicks = 0
  if state.countdownTicker then
    state.countdownTicker:Cancel()
    state.countdownTicker = nil
  end
  if state.countdown then
    state.countdownTicker = C_Timer.NewTicker(1, tickCountdown)
  end
  updateCountdown()
  return true
end

-- Crafts a part when `node` is set, else the item, as many as the bags
-- cover. Returns true and the name when it started.
function Batch.Craft(item, node)
  local kind, _, craftCount = internal.kindOf(item, node)
  if kind ~= "craft" then
    return false
  end
  if node then
    local name = Batch.PartName(node)
    return Batch.CraftRecipe(node.recipeID, craftCount, name), name
  end
  return Batch.CraftRecipe(item.recipeID, craftCount, item.name), item.name
end

-- One step of the countdown: a craft landed.
function Batch.OnCraftSucceeded(recipeID)
  if not state.countdown then
    return
  end
  state.countdown = CraftTime.Step(state.countdown, recipeID, nowMs())
  if state.countdown then
    updateCountdown()
  else
    clearCountdown()
  end
end

-- The stack was interrupted or failed. A different spell failing, or the
-- same one failing while a cast still runs, leaves the countdown alone.
function Batch.OnCraftStopped(recipeID)
  if state.countdown and recipeID == state.countdown.recipeID and not ns.Recipes.IsCasting() then
    clearCountdown()
  end
end
