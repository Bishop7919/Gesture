-- Luacheck: Lua 5.1 (WoW) with the WoW API Gesture uses.
std = "lua51"
max_line_length = false
self = false                    -- unused implicit self in methods is fine
exclude_files = { ".git", ".rocks", "lua_modules" }

-- Globals Gesture deliberately sets (listed in CLAUDE.md).
globals = {
	"GestureDB",
	"Gesture_OnBinding",
	"BINDING_HEADER_GESTURE",
	"BINDING_NAME_GESTURE_WHEEL",
	"SLASH_GESTURE1",
}

-- WoW API Gesture reads.
read_globals = {
	SlashCmdList = { fields = { GESTURE = { read_only = false } } },
	"C_ChatInfo",
	"CreateFrame",
	"DoEmote",
	"GameFontHighlightSmall",
	"GameFontNormalSmall",
	"GetBindingAction",
	"GetBindingKey",
	"GetBindingText",
	"GetBuildInfo",
	"GetCurrentBindingSet",
	"GetCursorPosition",
	"GetFramerate",
	"GetTime",
	"InCombatLockdown",
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsKeyDown",
	"IsShiftKeyDown",
	"LibStub",
	"SaveBindings",
	"SetBinding",
	"Settings",
	"UIParent",
	"UISpecialFrames",
	"UnitExists",
	"UnitIsPlayer",
	"UnitName",
	"issecretvalue",
	"wipe",
}

-- Tests stand in for the game, so they set and read its globals freely.
files["tests/"] = {
	std = "lua51+busted",
	ignore = { "1" },           -- global-variable warnings
}
