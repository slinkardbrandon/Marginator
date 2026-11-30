std = "lua51"
max_line_length = 120
unused_args = false
exclude_files = { ".lua", ".luarocks", ".install" }
globals = { "MarginatorDB", "SLASH_MARGINATOR1", "SlashCmdList" }
read_globals = {
  "C_TradeSkillUI", "C_Timer", "C_Item", "Enum", "CreateFrame",
  "CreateScrollBoxListLinearView", "CreateDataProvider", "ScrollUtil",
  "ScrollBoxListMixin", "ScrollBoxConstants", "ProfessionsFrame",
  "GetMoneyString", "GameTooltip", "Auctionator", "TSM_API", "print",
}
files["spec"] = { std = "+busted" }
