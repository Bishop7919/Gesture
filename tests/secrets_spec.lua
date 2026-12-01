-- Midnight secret values: always passed through ns.Known(), never tested directly.
-- A secret is truthy in plain Lua, so each case is set up so that testing it
-- directly would pick a different recipient than the spec.

local Load = require("helpers.load")
local UI = require("helpers.ui")

local S, Secret

local function Setup(preferMouseover)
	local ns
	ns, S = Load.Addon({ db = { preferMouseover = preferMouseover } })
	Secret = S.Secret
	return ns
end

local function Sent()
	local call = UI.LastEmote()
	if call.n == 1 then return "target" end
	return call.target
end

describe("the fake secret value", function()
	it("errors on comparison, length, indexing, joining and tostring", function()
		local secret = require("wow.secret").new()
		assert.has_error(function() return secret < 1 end)
		assert.has_error(function() return #secret end)
		assert.has_error(function() return secret.x end)
		assert.has_error(function() return "a" .. secret end)
		assert.has_error(function() return tostring(secret) end)
		assert.has_error(function() return secret == require("wow.secret").new() end)
	end)
end)

describe("ns.Known", function()
	it("returns the fallback for a secret and the value otherwise", function()
		local ns = Setup(false)
		assert.are.equal("fallback", ns.Known(Secret.new(), "fallback"))
		assert.are.equal("Ann", ns.Known("Ann", "fallback"))
		assert.is_false(ns.Known(false, true))
		assert.is_nil(ns.Known(nil, "fallback"))
	end)

	it("passes values through when the client has no issecretvalue", function()
		local ns = Load.Addon({ setup = function() _G.issecretvalue = nil end })
		assert.are.equal("Ann", ns.Known("Ann", "fallback"))
	end)
end)

describe("secret unit data", function()
	it("secret target existence counts as a target (target first)", function()
		Setup(false)
		S.units.target = { exists = Secret.new(), name = Secret.new() }
		S.units.mouseover = { name = "Ann", last = "Smith", player = true }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("target", Sent())
	end)

	it("secret target existence counts as a target (mouseover first, NPC under cursor)", function()
		Setup(true)
		S.units.target = { exists = Secret.new(), name = Secret.new() }
		S.units.mouseover = { name = "Innkeeper", player = false }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("target", Sent())
	end)

	it("secret mouseover existence counts as no player", function()
		Setup(true)
		S.units.mouseover = { exists = Secret.new(), name = "Ann", last = "Smith", player = true }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("none", Sent())
	end)

	it("secret is-player counts as no player", function()
		Setup(false)
		S.units.mouseover = { name = "Ann", last = "Smith", player = Secret.new() }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("none", Sent())
	end)

	it("secret first name counts as no player", function()
		Setup(false)
		S.units.mouseover = { name = Secret.new(), last = "Smith", player = true }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("none", Sent())
	end)

	it("secret second name part: first name only", function()
		Setup(false)
		S.units.mouseover = { name = "Ann", last = Secret.new(), player = true }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("Ann", Sent())
	end)

	it("a secret emote return value prints nothing", function()
		Setup(false)
		S.emoteReturn = Secret.new()
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal(0, #S.printed)
	end)
end)

describe("secret target name in the centre label", function()
	it("is shown without being measured", function()
		local ns = Setup(false)
		local name = Secret.new()
		S.units.target = { exists = Secret.new(), name = name }
		UI.Press()
		local w = UI.Wheel()
		UI.PointAt(0, 100)
		assert.has_no.errors(function() UI.Tick(0.05) end)
		assert.is_true(rawequal(name, w.label:GetText()))
		local _, size = w.label:GetFont()
		assert.are.equal(ns.db.font.centreSize, size)
		assert.is_false(Secret.is(w.measure:GetText()))
	end)

	it("is left blank if the label refuses it", function()
		Setup(false)
		S.refuseSecretText = true
		S.units.target = { name = Secret.new() }
		UI.Press()
		local w = UI.Wheel()
		UI.PointAt(0, 100)
		assert.has_no.errors(function() UI.Tick(0.05) end)
		assert.are.equal("", w.label:GetText())
	end)
end)

describe("debug output with secrets", function()
	it("prints <hidden> instead of erroring", function()
		Setup(false)
		SlashCmdList.GESTURE("debug")
		S.units.target = { exists = Secret.new(), name = Secret.new() }
		S.units.mouseover = { exists = Secret.new(), player = Secret.new(), name = Secret.new() }
		assert.has_no.errors(function()
			UI.Press()
			UI.ReleaseAt(0)
		end)
		local all = table.concat(S.printed, "\n")
		assert.is_truthy(all:find("<hidden>", 1, true))
		assert.is_truthy(all:find("sent", 1, true))
	end)
end)
