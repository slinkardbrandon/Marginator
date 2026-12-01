std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = { "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList", "StaticPopupDialogs" }
read_globals = {
  "C_TradeSkillUI", "C_Timer", "C_Item", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants", "ProfessionsFrame",
  "GetMoneyString", "GameTooltip", "Auctionator", "TSM_API", "print",
  "GetSpellBaseCooldown", "hooksecurefunc", "TSM_APPHELPER_LOAD_DATA", "time", "GetItemCount",
  "Constants", "NUM_BAG_SLOTS", "C_Container", "BankFrame", "UIParent",
  "UnitName", "GetRealmName", "StaticPopup_Show", "UISpecialFrames", "tinsert",
  "IsShiftKeyDown", "YES", "NO",
}
files["spec"] = { std = "+busted" }
