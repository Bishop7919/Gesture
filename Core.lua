-- Gesture: Core.lua
-- Saved settings, fonts, snapshot (who the emote is for), performing the emote.

local addonName, ns = ...

BINDING_HEADER_GESTURE = "Gesture"
BINDING_NAME_GESTURE_WHEEL = "Open emote wheel (hold)"

ns.MIN_SLICES = 2
ns.MAX_SLICES = 16
ns.MIN_SCALE, ns.MAX_SCALE = 0.6, 1.6
ns.SLICE_TEXT_MIN, ns.SLICE_TEXT_MAX = 6, 20
ns.CENTRE_TEXT_MIN, ns.CENTRE_TEXT_MAX = 8, 24

-- WoW Forever (Camelot client) uses interface 16xxx-19xxx; anything else is Retail.
local interface = select(4, GetBuildInfo())
ns.IS_FOREVER = type(interface) == "number" and interface >= 16000 and interface <= 19999

---------------------------------------------------------------------------
-- Secret values: testing one errors, so Known() substitutes a fallback.
---------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue    -- nil on clients without secrets

local function Known(value, ifSecret)
	if issecretvalue and issecretvalue(value) then
		return ifSecret
	end
	return value
end
ns.Known = Known

-- Secret counts as yes: the emote then goes to the current target either way.
function ns.TargetExists()
	return Known(UnitExists("target"), true) and true or false
end

---------------------------------------------------------------------------
-- Saved settings (GestureDB, account-wide)
---------------------------------------------------------------------------
local function CopyDefaults()
	local copy = {}
	for i, token in ipairs(ns.DEFAULTS) do
		copy[i] = token
	end
	return copy
end

-- face: a name from ns.FontList(). outline: "", "OUTLINE" or "THICKOUTLINE".
ns.FONT_DEFAULTS = { face = "Game default", sliceSize = 10, centreSize = 12, outline = "" }

local function CopyFontDefaults()
	local copy = {}
	for key, value in pairs(ns.FONT_DEFAULTS) do
		copy[key] = value
	end
	return copy
end

-- Resets everything except the wheel key.
function ns.ResetToDefaults()
	ns.db.emotes = CopyDefaults()
	ns.db.scale = 1
	ns.db.font = CopyFontDefaults()
	ns.db.preferMouseover = false
end

---------------------------------------------------------------------------
-- Fonts: built-in plus LibSharedMedia, if another addon provides it
---------------------------------------------------------------------------
local BUILTIN_FONTS = {
	{ name = "Game default" },                         -- no path: the game's font
	{ name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" },
	{ name = "Arial Narrow", path = "Fonts\\ARIALN.TTF" },
	{ name = "Skurri", path = "Fonts\\SKURRI.TTF" },
	{ name = "Morpheus", path = "Fonts\\MORPHEUS.TTF" },
}

ns.OUTLINES = {
	{ name = "None", flags = "" },
	{ name = "Outline", flags = "OUTLINE" },
	{ name = "Thick outline", flags = "THICKOUTLINE" },
}

function ns.FontList()
	local list, seen = {}, {}
	for _, font in ipairs(BUILTIN_FONTS) do
		list[#list + 1] = font
		seen[font.name] = true
	end
	local ok, media = pcall(function()
		return LibStub and LibStub("LibSharedMedia-3.0", true)
	end)
	if ok and media then
		for _, name in ipairs(media:List("font")) do
			if not seen[name] then
				list[#list + 1] = { name = name, path = media:Fetch("font", name) }
				seen[name] = true
			end
		end
	end
	return list
end

-- Path of the chosen font, or nil for the game's default.
function ns.FontPath()
	local face = ns.db.font.face
	for _, font in ipairs(ns.FontList()) do
		if font.name == face then
			return font.path
		end
	end
	return nil
end

local function Clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

local function ValidOutline(flags)
	for _, outline in ipairs(ns.OUTLINES) do
		if outline.flags == flags then return true end
	end
	return false
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")

events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == addonName then
		-- Create or repair saved settings.
		if type(GestureDB) ~= "table" then
			GestureDB = {}
		end
		-- Emotes: keep text entries only, at most MAX_SLICES.
		if type(GestureDB.emotes) == "table" then
			local kept = {}
			for i = 1, #GestureDB.emotes do
				local token = GestureDB.emotes[i]
				if type(token) == "string" and #kept < ns.MAX_SLICES then
					kept[#kept + 1] = token
				end
			end
			GestureDB.emotes = kept
		end
		if type(GestureDB.emotes) ~= "table" or #GestureDB.emotes < ns.MIN_SLICES then
			GestureDB.emotes = CopyDefaults()
		end
		if type(GestureDB.scale) ~= "number" or GestureDB.scale ~= GestureDB.scale then   -- NaN
			GestureDB.scale = 1
		end
		GestureDB.scale = Clamp(GestureDB.scale, ns.MIN_SCALE, ns.MAX_SCALE)
		if type(GestureDB.font) ~= "table" then
			GestureDB.font = CopyFontDefaults()
		end
		local font = GestureDB.font
		for key, value in pairs(ns.FONT_DEFAULTS) do
			if type(font[key]) ~= type(value) or font[key] ~= font[key] then
				font[key] = value
			end
		end
		font.sliceSize = Clamp(font.sliceSize, ns.SLICE_TEXT_MIN, ns.SLICE_TEXT_MAX)
		font.centreSize = Clamp(font.centreSize, ns.CENTRE_TEXT_MIN, ns.CENTRE_TEXT_MAX)
		if not ValidOutline(font.outline) then
			font.outline = ns.FONT_DEFAULTS.outline
		end
		if type(GestureDB.preferMouseover) ~= "boolean" then
			GestureDB.preferMouseover = false
		end
		ns.db = GestureDB
		self:UnregisterEvent("ADDON_LOADED")
	elseif event == "PLAYER_LOGIN" then
		ns.BuildEmoteList()
		ns.InitConfig()
	end
end)

---------------------------------------------------------------------------
-- Snapshot: who the emote is for, decided at key press.
--   { mode = "target" }                             current target at release
--   { mode = "player", name = ..., display = ... }  this player by full name
--   { mode = "none" }                               untargeted
---------------------------------------------------------------------------

-- Name to aim an emote at, from UnitName's two values.
-- Forever: second is the last name -> "First Last".
-- Retail: second is the realm (nil or "" on your own realm) -> "Name" or "Name-Realm".
function ns.FullName(name, second)
	if type(second) ~= "string" or second == "" then
		return name
	end
	if ns.IS_FOREVER then
		return name .. " " .. second
	end
	local realm = second:gsub("[%s%-]", "")
	if realm == "" then
		return name
	end
	return name .. "-" .. realm
end

-- Player under the cursor as a snapshot, or nil. Secrets count as no.
local function MouseoverPlayer()
	if not (Known(UnitExists("mouseover"), false) and Known(UnitIsPlayer("mouseover"), false)) then
		return nil
	end
	local name, second = UnitName("mouseover")
	name, second = Known(name, nil), Known(second, nil)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	return { mode = "player", name = ns.FullName(name, second), display = name }
end

function ns.Snapshot()
	if ns.debug then
		ns.Debug("key down: target exists=", UnitExists("target"),
			"mouseover exists=", UnitExists("mouseover"),
			"is player=", UnitIsPlayer("mouseover"), "name=", UnitName("mouseover"))
	end

	local hasTarget = ns.TargetExists()

	if ns.db.preferMouseover then
		local player = MouseoverPlayer()
		if player then return player end
		if hasTarget then return { mode = "target" } end
		return { mode = "none" }
	end

	if hasTarget then return { mode = "target" } end
	return MouseoverPlayer() or { mode = "none" }
end

-- Sets label to the recipient's name; blank when untargeted.
function ns.SetWhoText(label, snapshot)
	if snapshot.mode == "player" then
		label:SetText(snapshot.display)
	elseif snapshot.mode == "target" and ns.TargetExists() then
		-- Target name may be secret; pcall in case the label refuses it.
		if not pcall(label.SetText, label, UnitName("target")) then
			label:SetText("")
		end
	else
		label:SetText("")
	end
end

---------------------------------------------------------------------------
-- Performing the emote
---------------------------------------------------------------------------
-- DoEmote is verified to aim by name; PerformEmote is only a fallback.
local function EmoteFunction()
	if type(_G.DoEmote) == "function" then
		return _G.DoEmote, "DoEmote"
	end
	local chat = _G.C_ChatInfo
	if chat and type(chat.PerformEmote) == "function" then
		return chat.PerformEmote, "C_ChatInfo.PerformEmote"
	end
end

-- /gesture debug; not saved.
ns.debug = false

local function Debug(...)
	if not ns.debug then return end
	local parts = {}
	for i = 1, select("#", ...) do
		local ok, text = pcall(tostring, (select(i, ...)))   -- secrets may refuse
		parts[#parts + 1] = ok and text or "<hidden>"
	end
	print("|cff88ccffGesture debug:|r " .. table.concat(parts, " "))
end
ns.Debug = Debug

-- Midnight blocks addon emotes during chat lockdown (e.g. dungeon combat).
local function ChatLocked()
	local chat = _G.C_ChatInfo
	if not (chat and type(chat.InChatMessagingLockdown) == "function") then return false end
	local ok, locked = pcall(chat.InChatMessagingLockdown)
	return ok and Known(locked, true) and true or false
end

local lockdownWarned = false

function ns.Perform(token, snapshot)
	local emote, emoteName = EmoteFunction()
	if not emote then return end

	if ChatLocked() then
		Debug("not sent", token, "(chat lockdown)")
		if not lockdownWarned then
			lockdownWarned = true
			print("|cffffd100Gesture:|r emotes are currently blocked.")
		end
		return
	end
	lockdownWarned = false

	local ok, result, aimedAt
	if snapshot.mode == "target" and ns.TargetExists() then
		aimedAt = "(current target)"
		ok, result = pcall(emote, token)
	elseif snapshot.mode == "player" then
		aimedAt = snapshot.name
		ok, result = pcall(emote, token, snapshot.name)
	else
		-- Untargeted even if a target was acquired since.
		aimedAt = "none"
		ok, result = pcall(emote, token, "none")
	end
	Debug("sent", emoteName .. "(" .. token .. ", " .. aimedAt .. ")",
		"mode=" .. snapshot.mode, "ok=" .. tostring(ok), "returned=", result)

	if not ok then
		print("|cffffd100Gesture:|r emote failed: " .. tostring(result))
	elseif Known(result, false) == true then
		-- true means the emote is unavailable (e.g. faction-specific).
		print("|cffffd100Gesture:|r you can't use that emote.")
	end
end

---------------------------------------------------------------------------
-- Keybinding (called from Bindings.xml with "down" or "up")
---------------------------------------------------------------------------
function Gesture_OnBinding(keystate)
	if keystate == "down" then
		ns.Wheel.Open(ns.Snapshot())
	else
		ns.Wheel.Release()
	end
end

-- /gesture opens settings; /gesture debug toggles debug output.
SLASH_GESTURE1 = "/gesture"
SlashCmdList.GESTURE = function(message)
	if (message or ""):lower():match("^%s*debug") then
		ns.debug = not ns.debug
		print("|cffffd100Gesture:|r debug " .. (ns.debug and "on" or "off"))
	else
		ns.ToggleConfig()
	end
end
