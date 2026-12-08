local _, ns = ...

-- The one sell-price rule shared by Profit, Picks and the build queue.
-- Pure: the listing and usual price come in as arguments.
--
-- Sale = { price, listed, usual|nil, usualSource|nil, spikeLimit|nil,
--          capped, spike, bait }
local Price = {}
ns.Price = Price

-- A listing under this share of the usual price is likely bait.
Price.BAIT_RATIO = 0.5
-- How far above the usual price a listing still counts, as a share of usual.
-- Up to this, the listing is a real spike (raid night) and prices at itself.
-- Past it, the listing is treated as a fluke and prices at usual.
Price.DEFAULT_SPIKE_LIMIT = 0.5
-- Scan days of Auctionator history behind the history usual price.
Price.HISTORY_DAYS = 5

local function positive(value)
  return type(value) == "number" and value > 0
end

-- Prices an item at its cheapest listing. A listing far under usual counts
-- as bait, and one more than spikeLimit above usual as a fluke; both price
-- at usual instead. A listing above usual but within the limit is a spike
-- and keeps its price. spikeLimit is a share of usual (nil means the
-- default; 0 caps every listing above usual). Returns nil when nothing is
-- listed.
function Price.Sell(listed, usual, usualSource, spikeLimit)
  if not positive(listed) then
    return nil
  end
  local sale = { price = listed, listed = listed, capped = false, spike = false, bait = false }
  if not positive(usual) then
    return sale
  end

  if type(spikeLimit) ~= "number" then
    spikeLimit = Price.DEFAULT_SPIKE_LIMIT
  end
  spikeLimit = math.max(spikeLimit, 0)

  sale.usual = usual
  sale.usualSource = usualSource
  sale.spikeLimit = spikeLimit
  if listed < usual * Price.BAIT_RATIO then
    sale.price, sale.bait = usual, true
  elseif listed > usual * (1 + spikeLimit) then
    sale.price, sale.capped = usual, true
  elseif listed > usual then
    sale.spike = true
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
