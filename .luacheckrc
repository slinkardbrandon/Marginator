std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = {
  "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList", "StaticPopupDialogs",
  "BINDING_HEADER_MARGINATOR", "BINDING_NAME_MARGINATOR_CRAFT_NEXT", "Marginator_CraftNext",
  "MarginatorAPI", "FarminatorDB", "ProfessionsFrameTabSideBar", "SLASH_FARMINATOR1", "SLASH_FARMINATOR2",
}
read_globals = {
  "C_TradeSkillUI", "C_Timer", "C_Item", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants", "ProfessionsFrame",
  "GetMoneyString", "GameTooltip", "Auctionator", "TSM_API", "print",
  "GetSpellBaseCooldown", "hooksecurefunc", "TSM_APPHELPER_LOAD_DATA", "time", "GetItemCount",
  "Constants", "NUM_BAG_SLOTS", "C_Container", "BankFrame", "UIParent",
  "UnitName", "GetRealmName", "StaticPopup_Show", "UISpecialFrames", "tinsert",
  "IsShiftKeyDown", "YES", "NO", "C_Spell", "UnitCastingInfo", "GetTime",
  "GetProfessions", "GetProfessionInfo", "GetWeaponEnchantInfo", "GatherMate2", "UnitLevel", "UnitFactionGroup",
  "C_Map", "GetInventoryItemID", "FishMateDB", "C_DateAndTime", "date", "GetMoney", "GetGameTime",
  "InCombatLockdown", "GetChatWindowInfo", "NUM_CHAT_WINDOWS", "DEFAULT_CHAT_FRAME", "debugstack",
  "SecondsToTime",
}
files["spec"] = { std = "+busted" }
