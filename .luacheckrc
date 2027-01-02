std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = {
  "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList", "StaticPopupDialogs",
  "BINDING_HEADER_MARGINATOR", "BINDING_NAME_MARGINATOR_CRAFT_NEXT", "Marginator_CraftNext",
  "MarginatorAPI",
}
read_globals = {
  "C_Timer", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants",
  "GetMoneyString", "GameTooltip", "print",
  "hooksecurefunc", "time", "UIParent",
  "StaticPopup_Show",
  "IsShiftKeyDown", "YES", "NO", "GetTime",
  "date",
  "InCombatLockdown", "GetChatWindowInfo", "NUM_CHAT_WINDOWS", "DEFAULT_CHAT_FRAME", "debugstack",
  "SecondsToTime", "UISpecialFrames", "GetPhysicalScreenSize",
}
files["spec"] = { std = "+busted" }
-- Each upstream is read only inside its own adapter folder
-- (spec/lint_fence_spec.lua checks this stays true).
files["Integrations/Auctionator/**/*.lua"] = { read_globals = { "Auctionator", "AuctionatorCancellingFrame" } }
files["Integrations/TSM/**/*.lua"] = { read_globals = { "TSM_API", "TSM_APPHELPER_LOAD_DATA" } }
files["Integrations/Blizzard/**/*.lua"] = {
  read_globals = {
    "C_TradeSkillUI", "BankFrame", "C_Container", "C_Item", "Item", "GetItemCount", "Constants", "NUM_BAG_SLOTS",
    "GetSpellBaseCooldown", "C_Spell", "UnitCastingInfo", "UnitName", "GetRealmName", "GetMoney",
    "GetProfessions", "GetProfessionInfo", "ProfessionsFrame", "HideUIPanel", "GetCVarBool",
    "ProfessionsFrameTabSideBar", "C_AuctionHouse",
    "GetInboxInvoiceInfo", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxNumItems", "TakeInboxMoney", "TakeInboxItem",
    "AutoLootMailItem", "AUCTION_EXPIRED_MAIL_SUBJECT",
  },
}
