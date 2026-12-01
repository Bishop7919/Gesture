-- Gesture: Emotes.lua
-- Knows which emotes exist and what to call them.
-- Loaded first (see Gesture.toc), so the other files can use what it defines.

-- Every addon file receives two values from the game: the addon's folder name
-- and a table shared by all files of this addon (the "namespace"). We ignore
-- the name here (_ is Lua's convention for "unused") and keep the table as ns.
local _, ns = ...

-- The wheel a new user starts with: emote tokens (the game's internal names),
-- listed clockwise starting from the top slice:
--   top Wave, right Cheer, bottom Bow, left Thank; the diagonals hold
--   Laugh (top-right), Hello (bottom-right), Salute (bottom-left), Dance (top-left).
ns.DEFAULTS = { "WAVE", "LAUGH", "CHEER", "HELLO", "BOW", "SALUTE", "THANK", "DANCE" }

-- A backup list, used only if the game's own emote list can't be read.
local FALLBACK = {
	"AGREE", "AMAZE", "ANGRY", "APOLOGIZE", "APPLAUD", "BASHFUL", "BECKON", "BEG",
	"BITE", "BLINK", "BLUSH", "BOGGLE", "BONK", "BORED", "BOUNCE", "BOW", "BRB",
	"BURP", "BYE", "CACKLE", "CHEER", "CHICKEN", "CHUCKLE", "CLAP", "CONFUSED",
	"CONGRATULATE", "COWER", "CRY", "CURIOUS", "CURTSEY", "DANCE", "DRINK", "DROOL",
	"EAT", "FAREWELL", "FLEX", "FLIRT", "GASP", "GIGGLE", "GLARE", "GREET", "GRIN",
	"GROAN", "HAPPY", "HELLO", "HUG", "KISS", "KNEEL", "LAUGH", "LAYDOWN", "LOVE",
	"NO", "NOD", "PAT", "POINT", "POUNCE", "PRAY", "ROAR", "ROFL", "RUDE", "SALUTE",
	"SHRUG", "SHY", "SIGH", "SIT", "SLEEP", "SMILE", "SOOTHE", "SORRY", "SPIT",
	"STAND", "TAP", "THANK", "THREATEN", "TIRED", "VICTORY", "WAVE", "WELCOME",
	"WHISTLE", "WINK", "YES",
}

-- Turns "/wave" or "WAVE" into "Wave" for display.
local function Pretty(text)
	text = text:gsub("^/", "")                 -- drop a leading slash
	text = text:lower()                        -- "WAVE" -> "wave"
	return (text:gsub("^%l", string.upper))    -- capitalise the first letter
	-- (gsub returns two values; the extra brackets keep only the first)
end

-- Builds ns.emotes (a sorted list of { token = "WAVE", name = "Wave" }) and
-- ns.emoteByToken (the same entries, looked up by token).
-- Called once at login, when the game's emote data is certainly loaded.
function ns.BuildEmoteList()
	local list, seen = {}, {}

	-- The game defines globals named EMOTE1_TOKEN, EMOTE2_TOKEN, ... (the token)
	-- and EMOTE1_CMD1, ... (the localised slash command, e.g. "/wave").
	-- The numbering has gaps, so we check every number rather than stopping
	-- at the first missing one.
	for i = 1, 1500 do
		local token = _G["EMOTE" .. i .. "_TOKEN"]     -- _G is the table of all globals
		if type(token) == "string" and not seen[token] then
			seen[token] = true
			local command = _G["EMOTE" .. i .. "_CMD1"]
			list[#list + 1] = {                          -- #list is the list's length
				token = token,
				name = Pretty(type(command) == "string" and command or token),
			}
		end
	end

	-- Nothing found: use the backup list instead.
	if #list == 0 then
		for _, token in ipairs(FALLBACK) do              -- ipairs walks a list in order
			list[#list + 1] = { token = token, name = Pretty(token) }
		end
	end

	-- Alphabetical by display name, for the settings window.
	table.sort(list, function(a, b) return a.name < b.name end)

	ns.emotes = list
	ns.emoteByToken = {}
	for _, entry in ipairs(list) do
		ns.emoteByToken[entry.token] = entry
	end
end

-- The display name for a token, e.g. "WAVE" -> "Wave".
function ns.EmoteName(token)
	local entry = ns.emoteByToken and ns.emoteByToken[token]
	return entry and entry.name or Pretty(token)
	-- "a and b or c" is Lua's shorthand for "if a then b else c"
end
