-- Saved settings: defaults, repair of missing or invalid values, reset.

local Load = require("helpers.load")

local DEFAULT_EMOTES = { "WAVE", "LAUGH", "CHEER", "HELLO", "BOW", "SALUTE", "THANK", "DANCE" }
local DEFAULT_FONT = { face = "Game default", sliceSize = 10, centreSize = 12, outline = "" }

local function Loaded(db)
	local ns = Load.Addon({ db = db })
	return ns.db, ns
end

describe("saved settings", function()
	describe("fresh install", function()
		it("creates GestureDB with every default", function()
			local db, ns = Loaded(nil)
			assert.are.equal(GestureDB, db)
			assert.are.same(DEFAULT_EMOTES, db.emotes)
			assert.are.equal(1, db.scale)
			assert.are.same(DEFAULT_FONT, db.font)
			assert.is_false(db.preferMouseover)
			assert.are.same(DEFAULT_EMOTES, ns.DEFAULTS)
		end)

		it("replaces a GestureDB that isn't a table", function()
			local db = Loaded("rubbish")
			assert.are.same(DEFAULT_EMOTES, db.emotes)
		end)

		it("does not share tables with the defaults", function()
			local db, ns = Loaded(nil)
			db.emotes[1] = "HUG"
			db.font.sliceSize = 18
			assert.are.equal("WAVE", ns.DEFAULTS[1])
			assert.are.equal(10, ns.FONT_DEFAULTS.sliceSize)
		end)
	end)

	describe("keeps valid saved values", function()
		it("keeps every valid setting", function()
			local saved = {
				emotes = { "HUG", "CLAP", "ROAR" }, scale = 1.25, preferMouseover = true,
				font = { face = "Morpheus", sliceSize = 14, centreSize = 20, outline = "OUTLINE" },
			}
			local db = Loaded(saved)
			assert.are.same({ "HUG", "CLAP", "ROAR" }, db.emotes)
			assert.are.equal(1.25, db.scale)
			assert.is_true(db.preferMouseover)
			assert.are.same({ face = "Morpheus", sliceSize = 14, centreSize = 20, outline = "OUTLINE" }, db.font)
		end)

		it("keeps the limits themselves (2 and 16 slices, 60 and 160 %)", function()
			local sixteen = {}
			for i = 1, 16 do sixteen[i] = "WAVE" .. i end
			assert.are.equal(16, #Loaded({ emotes = sixteen }).emotes)
			assert.are.same({ "HUG", "BOW" }, Loaded({ emotes = { "HUG", "BOW" } }).emotes)
			assert.are.equal(0.6, Loaded({ scale = 0.6 }).scale)
			assert.are.equal(1.6, Loaded({ scale = 1.6 }).scale)
		end)
	end)

	describe("repairs missing or wrong-type values", function()
		it("emote list missing, not a list, or under 2 slices", function()
			assert.are.same(DEFAULT_EMOTES, Loaded({}).emotes)
			assert.are.same(DEFAULT_EMOTES, Loaded({ emotes = "WAVE" }).emotes)
			assert.are.same(DEFAULT_EMOTES, Loaded({ emotes = { "HUG" } }).emotes)
			assert.are.same(DEFAULT_EMOTES, Loaded({ emotes = {} }).emotes)
		end)

		it("wheel size missing or not a number", function()
			assert.are.equal(1, Loaded({}).scale)
			assert.are.equal(1, Loaded({ scale = "big" }).scale)
		end)

		it("font table missing or not a table", function()
			assert.are.same(DEFAULT_FONT, Loaded({}).font)
			assert.are.same(DEFAULT_FONT, Loaded({ font = 12 }).font)
		end)

		it("font fields missing or of the wrong type, keeping the valid ones", function()
			local db = Loaded({ font = { face = 3, sliceSize = "x", centreSize = 16 } })
			assert.are.same({ face = "Game default", sliceSize = 10, centreSize = 16, outline = "" }, db.font)
		end)

		it("aim priority missing or not true/false", function()
			assert.is_false(Loaded({}).preferMouseover)
			assert.is_false(Loaded({ preferMouseover = "yes" }).preferMouseover)
		end)
	end)

	-- The settings page never saves these, but a hand-edited or damaged file can.
	describe("repairs out-of-range values", function()
		it("clamps wheel size to 60-160 %", function()
			assert.are.equal(0.6, Loaded({ scale = 0 }).scale)
			assert.are.equal(0.6, Loaded({ scale = -1 }).scale)
			assert.are.equal(0.6, Loaded({ scale = 0.1 }).scale)
			assert.are.equal(1.6, Loaded({ scale = 5 }).scale)
			assert.are.equal(1, Loaded({ scale = 0 / 0 }).scale)   -- NaN
		end)

		it("clamps slice text size to 6-20", function()
			assert.are.equal(6, Loaded({ font = { sliceSize = 0 } }).font.sliceSize)
			assert.are.equal(6, Loaded({ font = { sliceSize = 2 } }).font.sliceSize)
			assert.are.equal(20, Loaded({ font = { sliceSize = 50 } }).font.sliceSize)
		end)

		it("clamps centre text size to 8-24", function()
			assert.are.equal(8, Loaded({ font = { centreSize = 0 } }).font.centreSize)
			assert.are.equal(8, Loaded({ font = { centreSize = 4 } }).font.centreSize)
			assert.are.equal(24, Loaded({ font = { centreSize = 99 } }).font.centreSize)
		end)

		it("resets an outline that isn't one of the three options", function()
			assert.are.equal("", Loaded({ font = { outline = "MONOCHROME" } }).font.outline)
		end)

		it("keeps the first 16 of more than 16 emotes", function()
			local many = {}
			for i = 1, 20 do many[i] = "WAVE" .. i end
			local emotes = Loaded({ emotes = many }).emotes
			assert.are.equal(16, #emotes)
			assert.are.equal("WAVE1", emotes[1])
			assert.are.equal("WAVE16", emotes[16])
		end)

		it("drops emote entries that aren't text, keeping the order", function()
			assert.are.same({ "WAVE", "BOW" }, Loaded({ emotes = { "WAVE", 42, {}, "BOW" } }).emotes)
		end)

		it("uses the default wheel if fewer than 2 text entries remain", function()
			assert.are.same(DEFAULT_EMOTES, Loaded({ emotes = { "WAVE", 42 } }).emotes)
		end)

		it("text-size limits match the settings page", function()
			local _, ns = Loaded(nil)
			assert.are.same({ 6, 20, 8, 24 },
				{ ns.SLICE_TEXT_MIN, ns.SLICE_TEXT_MAX, ns.CENTRE_TEXT_MIN, ns.CENTRE_TEXT_MAX })
		end)
	end)

	describe("reset to defaults", function()
		it("resets everything except the wheel key", function()
			local db, ns = Loaded({
				emotes = { "HUG", "CLAP" }, scale = 1.5, preferMouseover = true,
				font = { face = "Skurri", sliceSize = 18, centreSize = 22, outline = "THICKOUTLINE" },
			})
			SetBinding("G", "GESTURE_WHEEL")
			ns.ResetToDefaults()
			assert.are.same(DEFAULT_EMOTES, db.emotes)
			assert.are.equal(1, db.scale)
			assert.are.same(DEFAULT_FONT, db.font)
			assert.is_false(db.preferMouseover)
			assert.are.equal("G", GetBindingKey("GESTURE_WHEEL"))
		end)
	end)
end)
