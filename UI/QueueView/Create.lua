local _, ns = ...

local QueueView = ns.QueueView
local internal = QueueView.internal
local View = internal.View
local Batch = ns.Batch

function QueueView.RowHeight(fontSize)
  return fontSize + 8
end

-- Height of everything but the rows: summary, countdown, money header and
-- errand lines.
function QueueView.ChromeHeight(fontSize, compact)
  local height = (fontSize + 6) * 2 + 2 + (fontSize + 12) + (fontSize + 6) + (fontSize + 12) + 6
  height = height + fontSize + 6
  if not compact then
    height = height + fontSize + 12
  end
  return height
end

-- opts = { compact = boolean, onRowClick = function(item, part) }. The
-- caller anchors `view.frame`.
function QueueView.Create(parent, opts)
  opts = opts or {}
  local view = setmetatable({
    compact = opts.compact == true,
    onRowClick = opts.onRowClick,
    fontSize = Batch.FontSize(),
    currentByItem = {},
    partSignature = "",
  }, View)
  view.frame = CreateFrame("Frame", nil, parent)
  view:BuildContents()
  -- Every hidden-to-shown change catches up here, the first show included.
  view.frame:SetScript("OnShow", function() view:Rebuild() end)
  return view
end
