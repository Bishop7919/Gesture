-- Clients: WoW Forever (Gesture_Camelot.toc) and Retail (Gesture.toc).

local Load = require("helpers.load")
local UI = require("helpers.ui")
local Stubs = require("wow.stubs")

local S

local function Player(first, second) return { name = first, last = second, player = true } end

local function Setup(interface)
	local ns
	ns, S = Load.Addon({ interface = interface })
	return ns
end

-- Hovers a player, opens the wheel and releases on Wave; returns the name sent.
local function EmoteAt(player)
	S.units.mouseover = player
	UI.Press()
	UI.ReleaseAt(0)
	local call = UI.LastEmote()
	assert.are.equal(2, call.n)
	return call.target
end

describe(".toc files", function()
	local forever, retail

	before_each(function()
		forever = Load.Toc(Load.FOREVER_TOC)
		retail = Load.Toc(Load.RETAIL_TOC)
	end)

	it("Forever is interface 16001 and Retail is 12xxxx", function()
		assert.are.equal("16001", forever.fields.Interface)
		assert.is_truthy(retail.fields.Interface:match("^12%d%d%d%d$"))
	end)

	it("list the same files in the same order", function()
		assert.are.same(forever.files, retail.files)
	end)

	it("differ only in ## Interface", function()
		local a, b = {}, {}
		for key, value in pairs(forever.fields) do
			if key ~= "Interface" then a[key] = value end
		end
		for key, value in pairs(retail.fields) do
			if key ~= "Interface" then b[key] = value end
		end
		assert.are.same(a, b)
		for _, key in ipairs({ "Version", "Title", "Notes", "Author", "SavedVariables", "IconTexture" }) do
			assert.is_not_nil(a[key], key .. " missing")
		end
	end)

	it("the stubs' Retail interface matches Gesture.toc", function()
		assert.are.equal(retail.fields.Interface, tostring(Stubs.RETAIL_INTERFACE))
	end)
end)

describe("client detection", function()
	it("IS_FOREVER is true for 16001 (the default)", function()
		assert.is_true(Setup().IS_FOREVER)
		assert.is_true(Setup(16001).IS_FOREVER)
	end)

	it("IS_FOREVER is false for a Retail interface number", function()
		assert.is_false(Setup(Stubs.RETAIL_INTERFACE).IS_FOREVER)
		assert.is_false(Setup(120000).IS_FOREVER)
	end)
end)

describe("player names: Forever", function()
	before_each(function() Setup(Stubs.FOREVER_INTERFACE) end)

	it("first and last name: \"Ann Smith\"", function()
		assert.are.equal("Ann Smith", EmoteAt(Player("Ann", "Smith")))
	end)
end)

describe("player names: Retail", function()
	before_each(function() Setup(Stubs.RETAIL_INTERFACE) end)

	it("another realm: \"Ann-Silvermoon\"", function()
		assert.are.equal("Ann-Silvermoon", EmoteAt(Player("Ann", "Silvermoon")))
	end)

	it("realm with a space: compacted", function()
		assert.are.equal("Ann-ArgentDawn", EmoteAt(Player("Ann", "Argent Dawn")))
	end)

	it("realm with a hyphen: compacted", function()
		assert.are.equal("Ann-AzjolNerub", EmoteAt(Player("Ann", "Azjol-Nerub")))
	end)

	it("own realm (nil): name only", function()
		assert.are.equal("Ann", EmoteAt(Player("Ann", nil)))
	end)

	it("own realm (\"\"): name only", function()
		assert.are.equal("Ann", EmoteAt(Player("Ann", "")))
	end)

	it("secret realm: name only", function()
		assert.are.equal("Ann", EmoteAt(Player("Ann", S.Secret.new())))
	end)
end)

describe("centre label shows the first name only", function()
	local function Label(interface, player)
		Setup(interface)
		S.units.mouseover = player
		UI.Press()
		local w = UI.Wheel()
		UI.PointAt(0, 100)
		UI.Tick(0.05)
		return w.label:GetText()
	end

	it("Forever", function()
		assert.are.equal("Ann", Label(Stubs.FOREVER_INTERFACE, Player("Ann", "Smith")))
	end)

	it("Retail", function()
		assert.are.equal("Ann", Label(Stubs.RETAIL_INTERFACE, Player("Ann", "Argent Dawn")))
	end)
end)
