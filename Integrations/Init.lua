local _, ns = ...

-- Every call into another addon or the game goes through an adapter here.
-- Each upstream has one folder per game variant under it, and the .toc
-- loads only the variant that matches the client. Adapters fill these.
ns.Integrations = {
  Auctionator = {},
  TSM = {},
  Blizzard = {},
}
