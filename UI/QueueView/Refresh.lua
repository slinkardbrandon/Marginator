local _, ns = ...

local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Batch = ns.Batch

local READY_DIVIDER = { divider = true, label = "Ready to list" }

function View:UpdateCountdown()
  self.frame.Countdown:SetText(Batch.CountdownText())
end

-- Refills the list. Runs when the set or order of rows changes, including
-- when the part rows change. Does nothing while hidden: OnShow catches up.
function View:Rebuild()
  local frame = self.frame
  if not frame:IsVisible() then
    return
  end
  local elements = {}
  local queue = ns.GetQueue()
  -- Stored before Refresh runs below, so its signature check matches.
  self.currentByItem, self.partSignature = Batch.ComputeParts(queue)
  if queue then
    local active, ready = ns.Queue.Sections(queue)
    for _, item in ipairs(active) do
      elements[#elements + 1] = item
      for _, node in ipairs(self.currentByItem[item.recipeID] or {}) do
        elements[#elements + 1] = { part = node, item = item }
      end
    end
    if #ready > 0 then
      elements[#elements + 1] = READY_DIVIDER
      for _, item in ipairs(ready) do
        elements[#elements + 1] = item
      end
    end
  end
  -- The provider holds the item tables themselves, so rows read live values.
  frame.ScrollBox:SetDataProvider(CreateDataProvider(elements), ScrollBoxConstants.RetainScrollPosition)
  self:Refresh()
end

-- Updates the summary, the errand lines, the buttons and every visible row
-- in place. Never replaces the data provider, so it cannot drop a click or
-- a tooltip.
function View:Refresh()
  local frame = self.frame
  if not frame:IsVisible() then
    return
  end
  local queue = ns.GetQueue()
  local byItem, signature = Batch.ComputeParts(queue)
  if signature ~= self.partSignature then
    -- Parts were crafted or bought: the part rows change.
    self:Rebuild()
    return
  end
  self.currentByItem = byItem
  self:UpdateCountdown()
  if not queue then
    self:ShowNoQueue()
    return
  end
  self:ShowQueue(queue)
  frame.ScrollBox:ForEachFrame(function(row) self:UpdateRow(row) end)
end
