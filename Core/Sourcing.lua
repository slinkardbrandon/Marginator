local _, ns = ...

-- Where to buy a reagent: the vendor or the auction house. Profit costs a
-- reagent with this and the build queue freezes its errand with it, so the
-- cost shown is the cost paid. Pure: everything comes in through `ctx`.
--
-- ctx = {
--   getVendorPrice  = function(itemID) -> copper|nil,
--   getAuctionPrice = function(itemID) -> copper|nil (lowest live listing),
--   getRecentPrice  = function(itemID) -> copper|nil (optional; recent scan
--                     median, used only for an item no vendor sells),
--   isAlwaysStocked = function(itemID) -> boolean (optional; false means a
--                     vendor sells it only in limited stock, so its vendor
--                     price is ignored and it is bought at auction; nil
--                     trusts every vendor price),
--   vendorPremium   = number|nil (share above the vendor price worth paying
--                     at the auction house to skip the vendor run; nil means
--                     DEFAULT_PREMIUM, negative counts as 0),
-- }
--
-- The vendor price may be this character's (Auctionator's cache, reputation
-- discount included) or the shipped base price; Sourcing does not care which.
local Sourcing = {}
ns.Sourcing = Sourcing

Sourcing.DEFAULT_PREMIUM = 0

-- Guards the limit against float error: 10 * (1 + 0.2) may not be exactly 12.
local EPSILON = 1e-9

function Sourcing.Premium(ctx)
  local premium = ctx.vendorPremium
  if type(premium) ~= "number" then
    return Sourcing.DEFAULT_PREMIUM
  end
  if premium < 0 then
    return 0
  end
  return premium
end

-- The most an auction may cost per item and still win over `vendor`.
-- An auction wins only when it is strictly below this.
function Sourcing.AuctionLimit(vendor, ctx)
  return vendor * (1 + Sourcing.Premium(ctx))
end

-- Price per item and source ("vendor"|"auction"), or nil, nil when unknown.
-- A vendor item uses the live listing only: with nothing listed there is
-- nothing to buy, so the recent median never pulls it off the vendor.
-- A vendor that can run out is no vendor at all here: only an item a vendor
-- always stocks counts as vendor-sold.
function Sourcing.VendorPrice(itemID, ctx)
  if ctx.isAlwaysStocked and not ctx.isAlwaysStocked(itemID) then
    return nil
  end
  return ctx.getVendorPrice(itemID)
end

function Sourcing.Buy(itemID, ctx)
  local vendor = Sourcing.VendorPrice(itemID, ctx)
  local auction = ctx.getAuctionPrice(itemID)
  if vendor then
    if auction and auction < Sourcing.AuctionLimit(vendor, ctx) - EPSILON then
      return auction, "auction"
    end
    return vendor, "vendor"
  end
  if auction == nil and ctx.getRecentPrice then
    auction = ctx.getRecentPrice(itemID)
  end
  if auction then
    return auction, "auction"
  end
  return nil, nil
end
