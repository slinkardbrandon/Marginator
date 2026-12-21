local _, ns = ...

-- Footer ("Craft today" tab): its text, refreshed in place.
local Panel = ns.Panel
local internal = Panel.internal
local Style = ns.Style
local COLORS = Style.COLORS

-- Text and colour for the Auctionator line.
local function scanLine(now)
  local status = ns.Freshness.Status(now, ns.DataAge.ScanTime(), ns.Freshness.SCAN_LIMIT)
  if not status.known then
    return "No Auctionator scan on record. Scan at the auction house.", COLORS.WARNING
  end
  if status.stale then
    return "Auctionator scan: " .. status.text .. ". Rescan at the auction house.", COLORS.WARNING
  end
  return "Auctionator scan: " .. status.text, COLORS.GREY
end

-- Text and colour for the TSM line, or nil when TSM is not loaded.
local function tsmLine(now)
  if not ns.SaleRate.IsAvailable() then
    return nil
  end
  local status = ns.Freshness.Status(now, ns.DataAge.TsmTime(), ns.Freshness.TSM_LIMIT)
  if not status.known then
    return "TSM prices: age unknown", COLORS.GREY
  end
  if status.stale then
    return "TSM prices: " .. status.text .. ". Type /reload with the TSM app running.", COLORS.WARNING
  end
  return "TSM prices: " .. status.text, COLORS.GREY
end

-- Book page only: when each profession's snapshot was saved.
local function syncLines(now)
  local lines = {}
  if Panel.scope ~= "all" then
    return lines
  end
  for _, line in ipairs(Panel.status or {}) do
    if line.syncedAt then
      lines[#lines + 1] = line.name .. " synced " .. ns.Freshness.FormatAge(math.max(0, now - line.syncedAt))
    else
      lines[#lines + 1] = line.name .. ": open it once to include it"
    end
  end
  return lines
end

-- How many recipes in the current results the player hid with x. Hidden
-- recipes from another profession's list do not count here.
local function dismissedCount()
  local count = 0
  for _, result in ipairs(Panel.results or {}) do
    if ns.pickEdits.dismissed[result.recipe.id] then
      count = count + 1
    end
  end
  return count
end

-- Shows "Unhide N" left of Start batch when anything is hidden, and lets
-- the totals use that space otherwise.
local function updateUnhide(footer)
  local count = dismissedCount()
  footer.Totals:ClearAllPoints()
  footer.Totals:SetPoint("LEFT", footer, "TOPLEFT", 2, -5 - footer.actionHeight / 2)
  if count > 0 then
    footer.Unhide.Text:SetText("Unhide " .. count)
    footer.Unhide:SetWidth(footer.Unhide.Text:GetStringWidth() + 8)
    footer.Unhide:Show()
    footer.Totals:SetPoint("RIGHT", footer.Unhide, "LEFT", -6, 0)
  else
    footer.Unhide:Hide()
    footer.Totals:SetPoint("RIGHT", footer.StartButton, "LEFT", -6, 0)
  end
end

local function updateFooter()
  local footer = Panel.footer
  if not footer then
    return
  end
  local now = time()
  local sync = syncLines(now)
  footer.Sync:SetText(table.concat(sync, "\n"))
  Style.SetColor(footer.Sync, COLORS.GREY)
  footer:SetHeight(footer.baseHeight + footer.lineHeight * #sync)
  local scanText, scanColor = scanLine(now)
  footer.Scan:SetText(scanText)
  Style.SetColor(footer.Scan, scanColor)

  local tsmText, tsmColor = tsmLine(now)
  footer.Tsm:SetText(tsmText or "")
  if tsmColor then
    Style.SetColor(footer.Tsm, tsmColor)
  end

  local picks = Panel.picks or {}
  if #picks == 0 then
    footer.Totals:SetText("")
  else
    local spend, profit = ns.Shopping.Totals(picks)
    footer.Totals:SetText(
      "All " .. #picks .. ": spend " .. GetMoneyString(spend) .. ", profit " .. GetMoneyString(profit)
    )
  end
  footer.StartButton:SetEnabled(#picks > 0)
  updateUnhide(footer)
end

internal.updateFooter = updateFooter
