-- Emote list: built from the game's EMOTE<n>_TOKEN / EMOTE<n>_CMD1 globals.

local Load = require("helpers.load")

local function Tokens(ns)
	local tokens = {}
	for i, entry in ipairs(ns.emotes) do tokens[i] = entry.token end
	return tokens
end

describe("emote list", function()
	it("reads every emote global, including gaps and high numbers", function()
		local ns = Load.Addon()
		assert.is_not_nil(ns.emoteByToken.AGREE)
		assert.is_not_nil(ns.emoteByToken.CLAP)       -- EMOTE404
		assert.is_not_nil(ns.emoteByToken.ROAR)       -- EMOTE1203
		assert.are.equal(13, #ns.emotes)
	end)

	it("names emotes from their slash command, capitalised", function()
		local ns = Load.Addon({ emoteGlobals = { [1] = { "GOODNIGHT", "/GoodNight" }, [2] = { "HUG", nil } } })
		assert.are.equal("Goodnight", ns.EmoteName("GOODNIGHT"))
		assert.are.equal("Hug", ns.EmoteName("HUG"))   -- no command: from the token
	end)

	it("sorts by name and lists each token once", function()
		local ns = Load.Addon({ emoteGlobals = {
			[1] = { "WAVE", "/wave" }, [2] = { "BOW", "/bow" }, [3] = { "WAVE", "/wave" }, [4] = { "CHEER", "/cheer" },
		} })
		assert.are.same({ "BOW", "CHEER", "WAVE" }, Tokens(ns))
	end)

	it("falls back to a built-in list when the globals are missing", function()
		local ns = Load.Addon({ emoteGlobals = false })
		assert.is_true(#ns.emotes > 50)
		for _, token in ipairs(ns.DEFAULTS) do
			assert.is_not_nil(ns.emoteByToken[token], token .. " missing from the fallback list")
		end
	end)

	it("names unknown tokens from the token itself", function()
		local ns = Load.Addon()
		assert.are.equal("Moonwalk", ns.EmoteName("MOONWALK"))
	end)
end)
