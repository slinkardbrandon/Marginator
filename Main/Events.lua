local _, ns = ...

local Main = ns.Main
local handlers = Main.handlers

local events = CreateFrame("Frame")
-- An unknown event name throws on register, so each one is tried on its own.
for _, event in ipairs({
  "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE",
  "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_MONEY",
  "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
  "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_MULTISELL_UPDATE", "AUCTION_CANCELED", "OWNED_AUCTIONS_UPDATED",
  "MAIL_SHOW",
}) do
  pcall(events.RegisterEvent, events, event)
end
-- Only the player's own casts matter. Fall back to every unit's if the
-- filtered form is missing; the handler checks the unit either way.
for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
  if not pcall(events.RegisterUnitEvent, events, event, "player") then
    pcall(events.RegisterEvent, events, event)
  end
end

events:SetScript("OnEvent", function(_, event, ...)
  -- Saved variables do not exist until our own ADDON_LOADED.
  if event ~= "ADDON_LOADED" and not MarginatorDB then
    return
  end
  local handler = handlers[event]
  if handler then
    handler(...)
  end
end)

-- Key Bindings > AddOns > Marginator. Bindings.xml calls Marginator_CraftNext.
BINDING_HEADER_MARGINATOR = "Marginator"
BINDING_NAME_MARGINATOR_CRAFT_NEXT = "Craft next (build queue)"
function Marginator_CraftNext()
  ns.Batch.CraftNext()
end
