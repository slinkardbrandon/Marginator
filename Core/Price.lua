local _, ns = ...

-- The one sell-price rule shared by Profit, Picks and the build queue.
-- Pure: the listing and usual price come in as arguments.
--
-- Sale = { price, listed|nil, usual|nil, usualSource|nil, spikeLimit|nil,
--          recent|nil, capped, spike, bait, fallback }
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

-- Prices an item at its cheapest listing. A listing far under usual is
-- flagged as bait but keeps its price: a patch can drop a whole market for
-- real, and pricing low only ever undersells a pick. One more than
-- spikeLimit above usual is a fluke and prices at usual instead. A listing
-- above usual but within the limit is a spike and keeps its price.
-- spikeLimit is a share of usual (nil means the default; 0 caps every
-- listing above usual). With nothing listed, prices at `recent` (the recent
-- scan median) and sets fallback. Returns nil when there is neither.
function Price.Sell(listed, usual, usualSource, spikeLimit, recent)
  if type(spikeLimit) ~= "number" then
    spikeLimit = Price.DEFAULT_SPIKE_LIMIT
  end
  spikeLimit = math.max(spikeLimit, 0)
  local hasUsual = positive(usual)

  if not positive(listed) then
    if not positive(recent) then
      return nil
    end
    return {
      price = recent, recent = recent, fallback = true, capped = false, spike = false, bait = false,
      usual = hasUsual and usual or nil, usualSource = hasUsual and usualSource or nil,
      spikeLimit = hasUsual and spikeLimit or nil,
    }
  end

  local sale = { price = listed, listed = listed, capped = false, spike = false, bait = false, fallback = false }
  if not hasUsual then
    return sale
  end

  sale.usual = usual
  sale.usualSource = usualSource
  sale.spikeLimit = spikeLimit
  if listed < usual * Price.BAIT_RATIO then
    sale.bait = true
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
