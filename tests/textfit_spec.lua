-- Shrink-to-fit text. The stub measures text as characters x size x 0.5.
-- Slice text box: 42 x 40 px, up to two lines. Centre label: 70 px, one line.
-- A line needs size x 1.2 px of height.

local Load = require("helpers.load")
local UI = require("helpers.ui")

local S, ns

-- Opens a wheel whose slices show the given names.
local function SliceSizes(names, font)
	local globals, tokens = {}, {}
	for i, name in ipairs(names) do
		tokens[i] = "T" .. i
		globals[i] = { tokens[i], "/" .. name }
	end
	if #tokens < 2 then tokens[2], globals[2] = "PAD", { "PAD", "/x" } end
	ns, S = Load.Addon({ emoteGlobals = globals, db = { emotes = tokens, font = font } })
	UI.Press()
	local sizes = {}
	for i, slice in ipairs(UI.Wheel().slices) do
		local _, size = slice.text:GetFont()
		sizes[i] = size
	end
	return sizes
end

local function SliceSize(name, sliceSize)
	return SliceSizes({ name }, { sliceSize = sliceSize })[1]
end

describe("slice text", function()
	it("keeps the user's size when the text fits", function()
		assert.are.equal(10, SliceSize("wave", 10))
		assert.are.equal(20, SliceSize("wave", 20))
	end)

	it("shrinks one point at a time to the largest size that fits", function()
		assert.are.equal(14, SliceSize("salute", 20))     -- 6 chars: fits at 14, not 15
	end)

	it("wraps onto two lines between words rather than shrinking", function()
		assert.are.equal(10, SliceSize("good night", 10)) -- one line would need size 8
	end)

	it("never splits a word: a long word shrinks instead", function()
		assert.are.equal(7, SliceSize("congratulate", 10))
	end)

	it("uses at most two lines", function()
		assert.are.equal(9, SliceSize("aaaa bbbb cccc", 16))
	end)

	it("shrinks when two lines are too tall", function()
		assert.are.equal(16, SliceSize("ab cd", 20))       -- two lines at 17+ exceed 40 px
	end)

	it("stops at 6 points", function()
		assert.are.equal(6, SliceSize("supercalifragilistic", 10))
	end)

	it("fits each slice separately", function()
		local sizes = SliceSizes({ "wave", "congratulate" }, { sliceSize = 10 })
		assert.are.same({ 10, 7 }, sizes)
	end)

	it("uses a size change the next time the wheel opens", function()
		SliceSizes({ "wave", "hug" }, { sliceSize = 10 })
		UI.ReleaseAt(0)
		ns.db.font.sliceSize = 16
		UI.Press()
		local _, size = UI.Wheel().slices[1].text:GetFont()
		assert.are.equal(16, size)
	end)
end)

describe("fonts", function()
	local function SliceFont(font)
		SliceSizes({ "wave", "hug" }, font)
		return UI.Wheel().slices[1].text:GetFont()
	end

	it("uses the game's font for Game default", function()
		assert.are.equal(S.GAME_FONT, (SliceFont({ face = "Game default" })))
	end)

	it("uses the chosen font and outline", function()
		local path, _, flags = SliceFont({ face = "Morpheus", outline = "THICKOUTLINE" })
		assert.are.equal("Fonts\\MORPHEUS.TTF", path)
		assert.are.equal("THICKOUTLINE", flags)
	end)

	it("falls back to the game's font if the chosen font fails to load", function()
		ns, S = Load.Addon({ db = { font = { face = "Morpheus" } } })
		S.badFonts["Fonts\\MORPHEUS.TTF"] = true
		UI.Press()
		assert.are.equal(S.GAME_FONT, (UI.Wheel().slices[1].text:GetFont()))
	end)

	it("falls back to the game's font if the saved font no longer exists", function()
		assert.are.equal(S.GAME_FONT, (SliceFont({ face = "Uninstalled Font" })))
	end)
end)

describe("centre label", function()
	local function CentreSize(name, centreSize)
		ns, S = Load.Addon({ db = { font = { centreSize = centreSize or 12 } } })
		S.units.target = { name = name }
		UI.Press()
		local w = UI.Wheel()
		UI.PointAt(0, 100)
		UI.Tick(0.05)
		assert.are.equal(name, w.label:GetText())
		local _, size = w.label:GetFont()
		return size
	end

	it("keeps the user's size when the text fits", function()
		assert.are.equal(12, CentreSize("Ann"))
		assert.are.equal(24, CentreSize("Ann", 24))
	end)

	it("shrinks a long name", function()
		assert.are.equal(11, CentreSize("Maximilianus"))
	end)

	it("fits on one line: a long name with spaces shrinks rather than wraps", function()
		assert.are.equal(7, CentreSize("Stormwind City Guard"))
	end)

	it("stops at 6 points", function()
		assert.are.equal(6, CentreSize("Abcdefghijklmnopqrstuvwxyzabcd"))
	end)

	it("refits when the text changes (name to Cancel and back)", function()
		CentreSize("Maximilianus")
		local w = UI.Wheel()
		UI.PointAt(0, 5)
		UI.Tick(0.05)
		assert.are.equal("Cancel", w.label:GetText())
		assert.are.equal(12, select(2, w.label:GetFont()))
		UI.PointAt(0, 100)
		UI.Tick(0.05)
		assert.are.equal(11, select(2, w.label:GetFont()))
	end)

	it("uses the centre size, not the slice size, for blank text", function()
		ns, S = Load.Addon({ db = { font = { centreSize = 18, sliceSize = 8 } } })
		UI.Press()
		local w = UI.Wheel()
		UI.PointAt(0, 100)
		UI.Tick(0.05)
		assert.are.equal("", w.label:GetText())
		assert.are.equal(18, select(2, w.label:GetFont()))
	end)
end)
