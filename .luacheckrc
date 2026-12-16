std = "lua51"
max_line_length = 120
globals = { "ForeverUpgradesDB", "SLASH_FOREVERUPGRADES1", "SLASH_FOREVERUPGRADES2" }
read_globals = {
    "C_Bank", "C_Container", "C_Item", "C_PlayerInfo", "C_Timer", "Enum",
    "CreateFrame", "canaccessvalue", "hooksecurefunc", "UnitClass", "UnitLevel", "UnitFactionGroup",
    "GetInventoryItemLink", "EUI_Bags", "ContainerFrameContainer", "ContainerFrameCombinedBags",
    "TSM_API", "TooltipDataProcessor", "GameTooltip", "ItemRefTooltip", "SlashCmdList", "ForeverBiSCharDB",
}
files["tests/runtime.lua"] = { allow_defined_top = true }
