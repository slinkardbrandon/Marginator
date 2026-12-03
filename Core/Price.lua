local _, ns = ...

-- The one sell-price rule shared by Profit, Picks and the build queue.
-- Pure: the listing and usual price come in as arguments.
--
-- Sale = { price, listed, usual|nil, usualSource|nil, capped, bait }
local Price = {}
ns.Price = Price

-- A listing under this share of the usual price is likely bait.
Price.BAIT_RATIO = 0.5
-- Scan days of Auctionator history behind the history usual price.
Price.HISTORY_DAYS = 5

local function positive(value)
  return type(value) == "number" and value > 0
end

-- Prices an item at its cheapest listing, capped at its usual price. A
-- listing far under usual counts as bait and prices at usual instead.
-- Returns nil when nothing is listed.
function Price.Sell(listed, usual, usualSource)
  if not positive(listed) then
    return nil
  end
  local sale = { price = listed, listed = listed, capped = false, bait = false }
  if not positive(usual) then
    return sale
  end

  sale.usual = usual
  sale.usualSource = usualSource
  if listed < usual * Price.BAIT_RATIO then
    sale.price, sale.bait = usual, true
  elseif listed > usual then
    sale.price, sale.capped = usual, true
  end
  return sale
end

-- Median daily low over the most recent HISTORY_DAYS scan days before
-- `today`. history: list of { rawDay = number, minSeen = copper|nil }.
function Price.HistoryUsual(history, today)
  local kept = {}
  for _, entry in ipairs(history or {}) do
    if type(entry.rawDay) == "number" and entry.rawDay < today and type(entry.minSeen) == "number" then
      kept[#kept + 1] = entry
    end
  end
  table.sort(kept, function(a, b) return a.rawDay > b.rawDay end)

  local values = {}
  for index = 1, math.min(#kept, Price.HISTORY_DAYS) do
    values[index] = kept[index].minSeen
  end
  local count = #values
  if count == 0 then
    return nil
  end

  table.sort(values)
  local middle = math.floor((count + 1) / 2)
  if count % 2 == 1 then
    return values[middle]
  end
  return math.floor((values[middle] + values[middle + 1]) / 2)
end
