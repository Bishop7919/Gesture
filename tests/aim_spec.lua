-- Who the emote goes to: decided at key press, for both aim priorities.

local Load = require("helpers.load")
local UI = require("helpers.ui")

local S

local function NPC(name) return { name = name, player = false } end
local function Player(first, last) return { name = first, last = last, player = true } end

-- Asserts the last emote call: "target" = DoEmote(token) with no unit;
-- otherwise the exact name or "none" passed as the second argument.
local function AssertSent(expected, token)
	local call = UI.LastEmote()
	assert.is_not_nil(call, "no emote was sent")
	assert.are.equal("DoEmote", call.fn)
	assert.are.equal(token or "WAVE", call.token)
	if expected == "target" then
		assert.are.equal(1, call.n, "expected no unit, so it goes to the current target")
	else
		assert.are.equal(2, call.n)
		assert.are.equal(expected, call.target)
	end
end

local function Setup(preferMouseover)
	local ns
	ns, S = Load.Addon({ db = { preferMouseover = preferMouseover } })
	return ns
end

describe("aim priority: target first (default)", function()
	before_each(function() Setup(false) end)

	it("target (NPC): emotes at the current target", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("target")
	end)

	it("target and a player under the cursor: the target wins", function()
		S.units.target = NPC("Stormwind Guard")
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("target")
	end)

	it("no target, player under the cursor: that player by full name", function()
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("Ann Smith")
	end)

	it("player without a second name part: first name only", function()
		S.units.mouseover = Player("Ann", nil)
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("Ann")
	end)

	it("player with an empty second name part: first name only", function()
		S.units.mouseover = Player("Ann", "")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("Ann")
	end)

	it("never sends the hyphenated name form", function()
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		UI.ReleaseAt(0)
		assert.is_nil(UI.LastEmote().target:find("-", 1, true))
	end)

	it("no target, NPC under the cursor: untargeted", function()
		S.units.mouseover = NPC("Innkeeper")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("no target, nothing under the cursor: untargeted", function()
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("player under the cursor moves away while holding: still that player", function()
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		S.units.mouseover = nil
		UI.Tick(0.1)
		UI.ReleaseAt(0)
		AssertSent("Ann Smith")
	end)

	it("target lost while holding: untargeted", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		S.units.target = nil
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("target changed while holding: goes to the new target", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		S.units.target = Player("Bob", "Jones")
		UI.ReleaseAt(0)
		AssertSent("target")
	end)

	it("no target at press, target gained while holding: untargeted (snapshot wins)", function()
		UI.Press()
		S.units.target = NPC("Stormwind Guard")
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("player under the cursor at press, target gained while holding: still that player", function()
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		S.units.target = NPC("Stormwind Guard")
		UI.ReleaseAt(0)
		AssertSent("Ann Smith")
	end)
end)

describe("aim priority: mouseover first", function()
	before_each(function() Setup(true) end)

	it("player under the cursor and a target: the player wins", function()
		S.units.target = NPC("Stormwind Guard")
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("Ann Smith")
	end)

	it("NPC under the cursor and a target: the target", function()
		S.units.target = Player("Bob", "Jones")
		S.units.mouseover = NPC("Innkeeper")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("target")
	end)

	it("target only: the target", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("target")
	end)

	it("NPC under the cursor, no target: untargeted", function()
		S.units.mouseover = NPC("Innkeeper")
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("nothing: untargeted", function()
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("target lost while holding (no player at press): untargeted", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		S.units.target = nil
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("nothing at press, target gained while holding: untargeted", function()
		UI.Press()
		S.units.target = NPC("Stormwind Guard")
		UI.ReleaseAt(0)
		AssertSent("none")
	end)
end)

describe("centre label shows who the emote is for", function()
	local w
	local function Open()
		UI.Press()
		w = UI.Wheel()
		UI.PointAt(0, 100)
		UI.Tick(0.05)
	end

	before_each(function() Setup(false) end)

	it("player: first name only", function()
		S.units.mouseover = Player("Ann", "Smith")
		Open()
		assert.are.equal("Ann", w.label:GetText())
	end)

	it("target: the target's name", function()
		S.units.target = NPC("Stormwind Guard")
		Open()
		assert.are.equal("Stormwind Guard", w.label:GetText())
	end)

	it("untargeted: blank", function()
		S.units.mouseover = NPC("Innkeeper")
		Open()
		assert.are.equal("", w.label:GetText())
	end)

	it("target lost while holding: blank", function()
		S.units.target = NPC("Stormwind Guard")
		Open()
		S.units.target = nil
		UI.Tick(0.05)
		assert.are.equal("", w.label:GetText())
	end)

	it("in the dead zone: Cancel", function()
		S.units.target = NPC("Stormwind Guard")
		Open()
		UI.PointAt(0, 10)
		UI.Tick(0.05)
		assert.are.equal("Cancel", w.label:GetText())
	end)
end)

describe("performing the emote", function()
	before_each(function() Setup(false) end)

	it("sends the emote of the chosen slice", function()
		S.units.target = NPC("Stormwind Guard")
		UI.Press()
		UI.ReleaseAt(90)                         -- slice 3 of 8 (right): Cheer
		AssertSent("target", "CHEER")
	end)

	it("falls back to C_ChatInfo.PerformEmote only if DoEmote is missing", function()
		_G.DoEmote = nil
		S.units.mouseover = Player("Ann", "Smith")
		UI.Press()
		UI.ReleaseAt(0)
		local call = UI.LastEmote()
		assert.are.equal("PerformEmote", call.fn)
		assert.are.equal("WAVE", call.token)
		assert.are.equal("Ann Smith", call.target)
	end)

	it("sends nothing during chat lockdown and says so once", function()
		S.chatLocked = true
		for _ = 1, 3 do
			UI.Press()
			UI.ReleaseAt(0)
		end
		assert.are.equal(0, #S.emoteCalls)
		local warnings = 0
		for _, line in ipairs(S.printed) do
			if line:find("blocked", 1, true) then warnings = warnings + 1 end
		end
		assert.are.equal(1, warnings)
	end)

	it("warns again in a later lockdown, and emotes normally in between", function()
		S.chatLocked = true
		UI.Press(); UI.ReleaseAt(0)
		S.chatLocked = false
		S.time = S.time + 1
		UI.Press(); UI.ReleaseAt(0)
		AssertSent("none")
		S.chatLocked = true
		S.time = S.time + 1
		UI.Press(); UI.ReleaseAt(0)
		local warnings = 0
		for _, line in ipairs(S.printed) do
			if line:find("blocked", 1, true) then warnings = warnings + 1 end
		end
		assert.are.equal(2, warnings)
		assert.are.equal(1, #S.emoteCalls)
	end)

	it("treats a secret lockdown answer as locked", function()
		S.chatLocked = S.Secret.new()
		UI.Press()
		assert.has_no.errors(function() UI.ReleaseAt(0) end)
		assert.are.equal(0, #S.emoteCalls)
	end)

	it("emotes normally if the lockdown check is missing", function()
		_G.C_ChatInfo.InChatMessagingLockdown = nil
		UI.Press()
		UI.ReleaseAt(0)
		AssertSent("none")
	end)

	it("does nothing, without errors, if neither emote function exists", function()
		_G.DoEmote, _G.C_ChatInfo = nil, nil
		UI.Press()
		assert.has_no.errors(function() UI.ReleaseAt(0) end)
		assert.are.equal(0, #S.emoteCalls)
	end)

	it("reports an emote error instead of raising it", function()
		S.emoteError = "boom"
		UI.Press()
		assert.has_no.errors(function() UI.ReleaseAt(0) end)
		assert.is_truthy(S.printed[#S.printed]:find("emote failed", 1, true))
	end)

	it("says so when the game reports the emote is unavailable", function()
		S.emoteReturn = true
		UI.Press()
		UI.ReleaseAt(0)
		assert.is_truthy(S.printed[#S.printed]:find("can't use that emote", 1, true))
	end)

	it("prints nothing on success", function()
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal(0, #S.printed)
	end)

	it("never changes the target or focus, and uses no protected calls", function()
		local forbidden = {}
		for _, name in ipairs({ "TargetUnit", "FocusUnit", "ClearTarget", "ClearFocus", "RunMacroText",
			"CastSpellByName", "TargetLastTarget" }) do
			_G[name] = function() forbidden[#forbidden + 1] = name end
		end
		S.units.target = NPC("Stormwind Guard")
		S.units.mouseover = Player("Ann", "Smith")
		for _, preferMouseover in ipairs({ false, true }) do
			GestureDB.preferMouseover = preferMouseover
			UI.Press()
			UI.ReleaseAt(0)
		end
		assert.are.same({}, forbidden)
	end)
end)
