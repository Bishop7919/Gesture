-- Gesture: Emotes.lua
-- Default wheel and the list of available emotes.

local _, ns = ...

-- Clockwise from the top: Wave top, Cheer right, Bow bottom, Thank left.
ns.DEFAULTS = { "WAVE", "LAUGH", "CHEER", "HELLO", "BOW", "SALUTE", "THANK", "DANCE" }

-- Used only if the game's emote globals can't be read.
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

-- "/wave" or "WAVE" -> "Wave".
local function Pretty(text)
	text = text:gsub("^/", "")
	text = text:lower()
	return (text:gsub("^%l", string.upper))
end

-- Builds ns.emotes (sorted { token, name } list) and ns.emoteByToken. Called at login.
function ns.BuildEmoteList()
	local list, seen = {}, {}

	-- EMOTE<n>_TOKEN / EMOTE<n>_CMD1 globals; numbering has gaps, so scan the full range.
	for i = 1, 1500 do
		local token = _G["EMOTE" .. i .. "_TOKEN"]
		if type(token) == "string" and not seen[token] then
			seen[token] = true
			local command = _G["EMOTE" .. i .. "_CMD1"]
			list[#list + 1] = {
				token = token,
				name = Pretty(type(command) == "string" and command or token),
			}
		end
	end

	if #list == 0 then
		for _, token in ipairs(FALLBACK) do
			list[#list + 1] = { token = token, name = Pretty(token) }
		end
	end

	table.sort(list, function(a, b) return a.name < b.name end)

	ns.emotes = list
	ns.emoteByToken = {}
	for _, entry in ipairs(list) do
		ns.emoteByToken[entry.token] = entry
	end
end

function ns.EmoteName(token)
	local entry = ns.emoteByToken and ns.emoteByToken[token]
	return entry and entry.name or Pretty(token)
end
