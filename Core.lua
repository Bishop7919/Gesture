-- Gesture: Core.lua
-- Saved settings, deciding who an emote is for, and performing it.

local addonName, ns = ...   -- addonName is "Gesture" (the folder name)

-- Text shown in Options > Keybindings. The game looks these globals up by
-- name: BINDING_HEADER_<header> and BINDING_NAME_<binding name>.
BINDING_HEADER_GESTURE = "Gesture"
BINDING_NAME_GESTURE_WHEEL = "Open emote wheel (hold)"

ns.MIN_SLICES = 2
ns.MAX_SLICES = 16
ns.MIN_SCALE, ns.MAX_SCALE = 0.6, 1.6

---------------------------------------------------------------------------
-- Secret values
-- On the modern client, some game functions can return "secret" values
-- (mainly about NPCs, and mainly in combat). Addon code may store or display
-- them, but any test like "if value then" on a secret causes an error.
-- Known() checks first, and substitutes a safe answer if the value is secret.
---------------------------------------------------------------------------
local issecretvalue = _G.issecretvalue    -- nil on clients without secrets

local function Known(value, ifSecret)
	if issecretvalue and issecretvalue(value) then
		return ifSecret
	end
	return value
end
ns.Known = Known

-- Do you have a target? If the game won't say, assume yes: the emote then
-- goes to "your current target", which is the right result either way.
function ns.TargetExists()
	return Known(UnitExists("target"), true) and true or false
end

---------------------------------------------------------------------------
-- Saved settings
-- GestureDB is declared in Gesture.toc (## SavedVariables), so the game
-- writes it to disk at logout and gives it back when the addon loads.
-- It is account-wide: every character shares it.
---------------------------------------------------------------------------
local function CopyDefaults()
	local copy = {}
	for i, token in ipairs(ns.DEFAULTS) do
		copy[i] = token
	end
	return copy
end

-- Text settings. face is a font's name from ns.FontList(); "Game default"
-- uses the game's own font. outline is "", "OUTLINE" or "THICKOUTLINE".
ns.FONT_DEFAULTS = { face = "Game default", sliceSize = 10, centreSize = 12, outline = "" }

local function CopyFontDefaults()
	local copy = {}
	for key, value in pairs(ns.FONT_DEFAULTS) do   -- pairs walks every key of a table
		copy[key] = value
	end
	return copy
end

-- Resets everything in the settings window except the wheel key.
function ns.ResetToDefaults()
	ns.db.emotes = CopyDefaults()
	ns.db.scale = 1
	ns.db.font = CopyFontDefaults()
	ns.db.preferMouseover = false
end

---------------------------------------------------------------------------
-- Fonts: a few of the game's own, plus any registered by other addons
-- through LibSharedMedia (a shared library many addons include), if present.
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
	-- LibStub is how addons find shared libraries; true = don't error if missing.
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

-- The file path of the chosen font, or nil for the game's default.
function ns.FontPath()
	local face = ns.db.font.face
	for _, font in ipairs(ns.FontList()) do
		if font.name == face then
			return font.path
		end
	end
	return nil
end

-- An invisible frame used only to listen for game events.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")     -- fires after each addon's files load
events:RegisterEvent("PLAYER_LOGIN")     -- fires once the character is in the world

events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == addonName then
		-- First run: GestureDB doesn't exist yet, so create it.
		if type(GestureDB) ~= "table" then
			GestureDB = {}
		end
		-- Fill in anything missing or broken.
		if type(GestureDB.emotes) ~= "table" or #GestureDB.emotes < ns.MIN_SLICES then
			GestureDB.emotes = CopyDefaults()
		end
		if type(GestureDB.scale) ~= "number" then
			GestureDB.scale = 1
		end
		if type(GestureDB.font) ~= "table" then
			GestureDB.font = CopyFontDefaults()
		end
		for key, value in pairs(ns.FONT_DEFAULTS) do     -- add any newly added font settings
			if type(GestureDB.font[key]) ~= type(value) then
				GestureDB.font[key] = value
			end
		end
		if type(GestureDB.preferMouseover) ~= "boolean" then
			GestureDB.preferMouseover = false             -- default: your target comes first
		end
		ns.db = GestureDB                    -- shorter name for the other files
		self:UnregisterEvent("ADDON_LOADED") -- only needed once
	elseif event == "PLAYER_LOGIN" then
		ns.BuildEmoteList()                  -- Emotes.lua
		ns.InitConfig()                      -- Config.lua
	end
end)

---------------------------------------------------------------------------
-- Who is the emote for? Decided once, when the key goes down.
-- Returns a small table, the "snapshot":
--   { mode = "target" }                            emote at your current target
--   { mode = "player", name = ..., display = ... }  emote at this player by name
--   { mode = "none" }                              emote at no one
---------------------------------------------------------------------------

-- The player under the cursor (in the world or on a unit frame), as a
-- snapshot, or nil if there isn't one. Secret answers count as "no".
local function MouseoverPlayer()
	if not (Known(UnitExists("mouseover"), false) and Known(UnitIsPlayer("mouseover"), false)) then
		return nil
	end
	local name, lastName = UnitName("mouseover")
	name, lastName = Known(name, nil), Known(lastName, nil)
	if type(name) ~= "string" or name == "" then
		return nil
	end
	-- On Forever, names are "Firstname Lastname", and the game reports the two
	-- parts separately (the second where other versions of the game put a
	-- realm). The emote needs the full name, with a space. The wheel's centre
	-- shows only the first name (display).
	local full = name
	if type(lastName) == "string" and lastName ~= "" then
		full = name .. " " .. lastName
	end
	return { mode = "player", name = full, display = name }
end

function ns.Snapshot()
	-- In debug mode, show what the game reports at the moment of the key press.
	if ns.debug then
		ns.Debug("key down: target exists=", UnitExists("target"),
			"mouseover exists=", UnitExists("mouseover"),
			"is player=", UnitIsPlayer("mouseover"), "name=", UnitName("mouseover"))
	end

	local hasTarget = ns.TargetExists()

	if ns.db.preferMouseover then
		-- "Mouseover first": a player under the cursor wins; otherwise your
		-- target (an NPC under the cursor can't be aimed at by name).
		local player = MouseoverPlayer()
		if player then return player end
		if hasTarget then return { mode = "target" } end
		return { mode = "none" }
	end

	-- "Target first" (default): your target wins; otherwise a player under
	-- the cursor; otherwise no one (NPC under the cursor, or nothing).
	if hasTarget then return { mode = "target" } end
	return MouseoverPlayer() or { mode = "none" }
end

-- Puts the name the emote will go to into a text label (the wheel's centre).
-- Blank when the emote would go to no one.
function ns.SetWhoText(label, snapshot)
	if snapshot.mode == "player" then
		label:SetText(snapshot.display)
	elseif snapshot.mode == "target" and ns.TargetExists() then
		-- Your target's name may be secret (NPCs in combat). Labels can usually
		-- show secrets; pcall ("protected call") catches the error if not.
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
-- DoEmote comes first: your in-game tests confirmed it can aim an emote at a
-- player by name. C_ChatInfo.PerformEmote (the newer name) is only a backup;
-- aiming it by name was never tested. Neither function is protected,
-- so no special buttons are needed and this works in combat.
local function EmoteFunction()
	if type(_G.DoEmote) == "function" then
		return _G.DoEmote, "DoEmote"
	end
	local chat = _G.C_ChatInfo
	if chat and type(chat.PerformEmote) == "function" then
		return chat.PerformEmote, "C_ChatInfo.PerformEmote"
	end
end

-- Debug mode (/gesture debug): prints what the addon saw and what it sent.
-- Not saved; it switches off at logout or /reload.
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

function ns.Perform(token, snapshot)
	local emote, emoteName = EmoteFunction()
	if not emote then return end

	local ok, result, aimedAt
	if snapshot.mode == "target" and ns.TargetExists() then
		-- No second argument = your current target (works for NPCs too).
		aimedAt = "(current target)"
		ok, result = pcall(emote, token)
	elseif snapshot.mode == "player" then
		-- Aimed by name, so it reaches them even after the cursor moved away.
		aimedAt = snapshot.name
		ok, result = pcall(emote, token, snapshot.name)
	else
		-- "none" = at no one, even if you've picked up a target since.
		aimedAt = "none"
		ok, result = pcall(emote, token, "none")
	end
	Debug("sent", emoteName .. "(" .. token .. ", " .. aimedAt .. ")",
		"mode=" .. snapshot.mode, "ok=" .. tostring(ok), "returned=", result)

	if not ok then
		print("|cffffd100Gesture:|r emote failed: " .. tostring(result))
	elseif Known(result, false) == true then
		-- The function returns true for emotes you can't use (e.g. faction ones).
		print("|cffffd100Gesture:|r you can't use that emote.")
	end
end

---------------------------------------------------------------------------
-- The keybinding (Bindings.xml calls this with "down" or "up")
-- A global function, because Bindings.xml can only see globals.
---------------------------------------------------------------------------
function Gesture_OnBinding(keystate)
	if keystate == "down" then
		ns.Wheel.Open(ns.Snapshot())
	else
		ns.Wheel.Release()
	end
end

-- Slash commands: /gesture opens the settings window;
-- /gesture debug switches debug messages on or off.
SLASH_GESTURE1 = "/gesture"
SlashCmdList.GESTURE = function(message)
	if (message or ""):lower():match("^%s*debug") then
		ns.debug = not ns.debug
		print("|cffffd100Gesture:|r debug " .. (ns.debug and "on" or "off"))
	else
		ns.ToggleConfig()
	end
end
