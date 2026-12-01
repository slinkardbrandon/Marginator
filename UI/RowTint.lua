local _, ns = ...

-- Tints loss and thin recipes in Blizzard's own recipe list with a texture
-- Marginator owns. Blizzard's label colour is never touched.
local RowTint = {}
ns.RowTint = RowTint

local COLORS = {
  loss = { 1, 0.25, 0.25, 0.25 },
  thin = { 1, 0.6, 0.1, 0.25 },
}

local lookup = {}
local scrollBox

local function apply(frame, elementData)
  local data = elementData and elementData.GetData and elementData:GetData()
  local recipeInfo = data and data.recipeInfo
  local result = recipeInfo and lookup[recipeInfo.recipeID]
  local color = result and COLORS[result.status]

  if color then
    if not frame.MarginatorTint then
      frame.MarginatorTint = frame:CreateTexture(nil, "BACKGROUND")
      frame.MarginatorTint:SetAllPoints(frame)
    end
    frame.MarginatorTint:SetColorTexture(color[1], color[2], color[3], color[4])
    frame.MarginatorTint:Show()
  elseif frame.MarginatorTint then
    frame.MarginatorTint:Hide()
  end
end

local function onInit(_, frame, elementData)
  apply(frame, elementData)
end

function RowTint.Init()
  local page = ProfessionsFrame.CraftingPage
  local box = page and page.RecipeList and page.RecipeList.ScrollBox
  if not box or not box.RegisterCallback then
    return
  end
  if not (ScrollBoxListMixin and ScrollBoxListMixin.Event and ScrollBoxListMixin.Event.OnInitializedFrame) then
    return
  end
  scrollBox = box
  scrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, onInit, RowTint)
end

function RowTint.SetResults(results)
  lookup = {}
  for _, result in ipairs(results) do
    lookup[result.recipe.id] = result
  end
  if scrollBox and scrollBox.ForEachFrame then
    scrollBox:ForEachFrame(function(frame)
      apply(frame, frame.GetElementData and frame:GetElementData())
    end)
  end
end
