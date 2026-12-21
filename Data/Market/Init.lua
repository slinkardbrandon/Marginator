local _, ns = ...

-- Market detail for one item. TSM supplies realm prices and sale statistics;
-- Auctionator supplies its own scan history. Every field is nil when its
-- source has nothing.
ns.Market = {}
