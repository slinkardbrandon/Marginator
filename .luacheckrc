std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = {
  "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList", "StaticPopupDialogs",
  "BINDING_HEADER_MARGINATOR", "BINDING_NAME_MARGINATOR_CRAFT_NEXT", "Marginator_CraftNext",
  "MarginatorAPI", "ProfessionsFrameTabSideBar",
}
read_globals = {
  "C_TradeSkillUI", "C_Timer", "C_Item", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants", "ProfessionsFrame",
  "GetMoneyString", "GameTooltip", "print",
  "GetSpellBaseCooldown", "hooksecurefunc", "time", "GetItemCount",
  "Constants", "NUM_BAG_SLOTS", "C_Container", "BankFrame", "UIParent",
  "UnitName", "GetRealmName", "StaticPopup_Show",
  "IsShiftKeyDown", "YES", "NO", "C_Spell", "UnitCastingInfo", "GetTime",
  "GetProfessions", "GetProfessionInfo", "date", "GetMoney",
  "InCombatLockdown", "GetChatWindowInfo", "NUM_CHAT_WINDOWS", "DEFAULT_CHAT_FRAME", "debugstack",
  "SecondsToTime",
}
files["spec"] = { std = "+busted" }
-- Each upstream is read only inside its own adapter folder
-- (spec/lint_fence_spec.lua checks this stays true).
files["Integrations/Auctionator/**/*.lua"] = { read_globals = { "Auctionator" } }
files["Integrations/TSM/**/*.lua"] = { read_globals = { "TSM_API", "TSM_APPHELPER_LOAD_DATA" } }
