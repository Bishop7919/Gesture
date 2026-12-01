-- Settings page: registration, key capture, dropdowns, number boxes, reset, wheel list, slash command.

local Load = require("helpers.load")
local UI = require("helpers.ui")

local S, ns, c

local function Open(db, setup)
	ns, S = Load.Addon({ db = db, setup = setup })
	SlashCmdList.GESTURE("")
	c = UI.Config()
end

describe("options page", function()
	it("registers as Gesture under Options > AddOns, created hidden", function()
		ns, S = Load.Addon()
		assert.are.equal("Gesture", S.settings.name)
		assert.are.equal(S.settings.category, S.settings.registered)
		assert.is_false(S.settings.page:IsShown())
	end)

	it("/gesture opens it", function()
		Open()
		assert.are.same({ 77 }, S.settings.opened)
		assert.is_true(c.page:IsVisible())
	end)

	it("/gesture uses a standalone window if the page can't be registered", function()
		ns, S = Load.Addon({ setup = function() _G.Settings = nil end })
		SlashCmdList.GESTURE("")
		assert.is_true(GestureConfigFrame:IsShown())
		local found = false
		for _, name in ipairs(UISpecialFrames) do
			if name == "GestureConfigFrame" then found = true end
		end
		assert.is_true(found, "Escape should close the window")
		SlashCmdList.GESTURE("")
		assert.is_false(GestureConfigFrame:IsShown())
	end)

	it("in combat, says the Options window can't open instead of erroring", function()
		ns, S = Load.Addon()
		S.settings.openFails = true
		S.combat = true
		assert.has_no.errors(function() SlashCmdList.GESTURE("") end)
		assert.is_truthy(S.printed[#S.printed]:find("during combat", 1, true))
	end)

	it("/gesture debug toggles debug output", function()
		ns, S = Load.Addon()
		SlashCmdList.GESTURE("debug")
		assert.is_true(ns.debug)
		assert.is_truthy(S.printed[#S.printed]:find("debug on", 1, true))
		SlashCmdList.GESTURE(" DEBUG")
		assert.is_false(ns.debug)
		assert.are.same({}, S.settings.opened)
	end)
end)

describe("wheel key", function()
	before_each(function() Open() end)

	it("does not capture the keyboard until clicked", function()
		assert.is_false(c.bind:IsKeyboardEnabled())
		assert.are.equal("Not set", c.bind:GetText())
	end)

	it("click, then a free key: binds it at once and stops capturing", function()
		S.click(c.bind)
		assert.is_true(c.bind:IsKeyboardEnabled())
		assert.are.equal("Press a key...", c.bind:GetText())
		UI.KeyDown(c.bind, "G")
		assert.are.equal("GESTURE_WHEEL", S.bindings.G)
		assert.is_true(S.savedBindings > 0)
		assert.is_false(c.bind:IsKeyboardEnabled())
		assert.are.equal("G", c.bind:GetText())
	end)

	it("a new key replaces the old one", function()
		S.bindings.G = "GESTURE_WHEEL"
		S.click(c.bind)
		UI.KeyDown(c.bind, "H")
		assert.is_nil(S.bindings.G)
		assert.are.equal("GESTURE_WHEEL", S.bindings.H)
	end)

	it("a key used for something else must be pressed again; the conflict is named", function()
		S.bindings.SPACE = "JUMP"
		_G.BINDING_NAME_JUMP = "Jump"
		S.click(c.bind)
		UI.KeyDown(c.bind, "SPACE")
		assert.are.equal("JUMP", S.bindings.SPACE)
		assert.are.equal("Press SPACE again", c.bind:GetText())
		assert.is_truthy(UI.Texts(c.content):find("SPACE is used for: Jump", 1, true))
		assert.is_true(c.bind:IsKeyboardEnabled())
		UI.KeyDown(c.bind, "SPACE")
		assert.are.equal("GESTURE_WHEEL", S.bindings.SPACE)
		assert.is_false(c.bind:IsKeyboardEnabled())
	end)

	it("names an action without a display name by its id", function()
		S.bindings.F = "SOMEACTION"
		S.click(c.bind)
		UI.KeyDown(c.bind, "F")
		assert.is_truthy(UI.Texts(c.content):find("F is used for: SOMEACTION", 1, true))
	end)

	it("after a conflict, a different free key binds that key", function()
		S.bindings.SPACE = "JUMP"
		S.click(c.bind)
		UI.KeyDown(c.bind, "SPACE")
		UI.KeyDown(c.bind, "G")
		assert.are.equal("GESTURE_WHEEL", S.bindings.G)
		assert.are.equal("JUMP", S.bindings.SPACE)
	end)

	it("after a conflict, a different conflicting key needs its own second press", function()
		S.bindings.SPACE = "JUMP"
		S.bindings.W = "MOVEFORWARD"
		S.click(c.bind)
		UI.KeyDown(c.bind, "SPACE")
		UI.KeyDown(c.bind, "W")
		assert.are.equal("MOVEFORWARD", S.bindings.W)
		UI.KeyDown(c.bind, "SPACE")
		assert.are.equal("JUMP", S.bindings.SPACE)   -- the earlier press doesn't count
		UI.KeyDown(c.bind, "SPACE")
		assert.are.equal("GESTURE_WHEEL", S.bindings.SPACE)
	end)

	it("the key already on the wheel needs no confirmation", function()
		S.bindings.G = "GESTURE_WHEEL"
		S.click(c.bind)
		UI.KeyDown(c.bind, "G")
		assert.are.equal("GESTURE_WHEEL", S.bindings.G)
		assert.is_false(c.bind:IsKeyboardEnabled())
	end)

	it("Escape cancels without changing anything, also during a conflict", function()
		S.bindings.G = "GESTURE_WHEEL"
		S.bindings.SPACE = "JUMP"
		S.click(c.bind)
		UI.KeyDown(c.bind, "SPACE")
		UI.KeyDown(c.bind, "ESCAPE")
		assert.are.equal("GESTURE_WHEEL", S.bindings.G)
		assert.are.equal("JUMP", S.bindings.SPACE)
		assert.is_false(c.bind:IsKeyboardEnabled())
		assert.are.equal("G", c.bind:GetText())
	end)

	it("right-click clears the key", function()
		S.bindings.G = "GESTURE_WHEEL"
		S.click(c.bind, "RightButton")
		assert.is_nil(S.bindings.G)
		assert.are.equal("Not set", c.bind:GetText())
	end)

	it("adds held modifiers in the game's order", function()
		S.click(c.bind)
		S.mods.alt, S.mods.ctrl, S.mods.shift = true, true, true
		UI.KeyDown(c.bind, "G")
		assert.are.equal("GESTURE_WHEEL", S.bindings["ALT-CTRL-SHIFT-G"])
	end)

	it("ignores a modifier key pressed on its own", function()
		S.click(c.bind)
		UI.KeyDown(c.bind, "LSHIFT")
		assert.is_nil(S.bindings.LSHIFT)
		assert.is_true(c.bind:IsKeyboardEnabled())
	end)

	it("accepts the middle and side mouse buttons", function()
		S.click(c.bind)
		S.fireScript(c.bind, "OnMouseDown", "Button4")
		assert.are.equal("GESTURE_WHEEL", S.bindings.BUTTON4)
	end)

	it("ignores keys when not capturing", function()
		UI.KeyDown(c.bind, "G")
		assert.is_nil(S.bindings.G)
	end)

	it("refuses to change keys in combat", function()
		S.combat = true
		S.click(c.bind)
		UI.KeyDown(c.bind, "G")
		assert.is_nil(S.bindings.G)
		assert.is_truthy(S.printed[#S.printed]:find("during combat", 1, true))
		assert.is_false(c.bind:IsKeyboardEnabled())
	end)

	it("closing the page stops capturing, so the keyboard is released", function()
		S.click(c.bind)
		c.page:Hide()
		assert.is_false(c.bind:IsKeyboardEnabled())
	end)

	it("shows a key bound elsewhere (Options > Keybindings)", function()
		S.bindings.J = "GESTURE_WHEEL"
		S.fire("UPDATE_BINDINGS")
		assert.are.equal("J", c.bind:GetText())
	end)
end)

describe("number boxes", function()
	before_each(function() Open() end)

	it("wheel size: clamps to 60-160 % on Enter", function()
		UI.Enter(c.wheelSize, "125")
		assert.are.equal(1.25, ns.db.scale)
		UI.Enter(c.wheelSize, "500")
		assert.are.equal(1.6, ns.db.scale)
		assert.are.equal("160", c.wheelSize:GetText())
		UI.Enter(c.wheelSize, "10")
		assert.are.equal(0.6, ns.db.scale)
		assert.are.equal("60", c.wheelSize:GetText())
	end)

	it("slice text size: clamps to 6-20 when focus is lost", function()
		c.sliceSize:SetFocus()
		c.sliceSize:SetText("99")
		c.sliceSize:ClearFocus()
		assert.are.equal(20, ns.db.font.sliceSize)
		c.sliceSize:SetFocus()
		c.sliceSize:SetText("1")
		c.sliceSize:ClearFocus()
		assert.are.equal(6, ns.db.font.sliceSize)
		assert.are.equal("6", c.sliceSize:GetText())
	end)

	it("centre text size: clamps to 8-24", function()
		UI.Enter(c.centreSize, "3")
		assert.are.equal(8, ns.db.font.centreSize)
		UI.Enter(c.centreSize, "30")
		assert.are.equal(24, ns.db.font.centreSize)
		UI.Enter(c.centreSize, "15")
		assert.are.equal(15, ns.db.font.centreSize)
	end)

	it("an empty box keeps the saved value", function()
		UI.Enter(c.sliceSize, "")
		assert.are.equal(10, ns.db.font.sliceSize)
		assert.are.equal("10", c.sliceSize:GetText())
	end)

	it("Escape reverts what was typed", function()
		c.wheelSize:SetFocus()
		c.wheelSize:SetText("150")
		S.fireScript(c.wheelSize, "OnEscapePressed")
		assert.are.equal(1, ns.db.scale)
		assert.are.equal("100", c.wheelSize:GetText())
		assert.is_false(c.wheelSize:HasFocus())
	end)

	it("show the saved values when the page opens", function()
		Open({ scale = 1.3, font = { sliceSize = 14, centreSize = 20 } })
		assert.are.equal("130", c.wheelSize:GetText())
		assert.are.equal("14", c.sliceSize:GetText())
		assert.are.equal("20", c.centreSize:GetText())
	end)
end)

describe("dropdowns", function()
	local function RowTexts(dropdown)
		local texts = {}
		for i, row in ipairs(UI.Rows(dropdown)) do texts[i] = row.text:GetText() end
		return texts
	end

	local function Checked(dropdown)
		for _, row in ipairs(UI.Rows(dropdown)) do
			if row.check:IsShown() then return row.text:GetText() end
		end
	end

	local function Choose(dropdown, text)
		S.click(dropdown.button)
		for _, row in ipairs(UI.Rows(dropdown)) do
			if row.text:GetText() == text then
				S.click(row)
				return
			end
		end
		error("no row " .. text)
	end

	before_each(function() Open() end)

	it("aim priority: lists both options, ticks the saved one, and saves a choice", function()
		S.click(c.aim.button)
		assert.is_true(c.aim.list:IsShown())
		assert.are.same({ "Target first", "Mouseover first" }, RowTexts(c.aim))
		assert.are.equal("Target first", Checked(c.aim))
		S.click(UI.Rows(c.aim)[2])
		assert.is_true(ns.db.preferMouseover)
		assert.is_false(c.aim.list:IsShown())
		assert.are.equal("Mouseover first", c.aim.shown:GetText())
	end)

	it("outline: saves the flags", function()
		Choose(c.outline, "Thick outline")
		assert.are.equal("THICKOUTLINE", ns.db.font.outline)
		assert.are.equal("Thick outline", c.outline.shown:GetText())
		Choose(c.outline, "None")
		assert.are.equal("", ns.db.font.outline)
	end)

	it("font: lists the built-in fonts, each shown in its own font", function()
		S.click(c.font.button)
		assert.are.same({ "Game default", "Friz Quadrata", "Arial Narrow", "Skurri", "Morpheus" }, RowTexts(c.font))
		local morpheus = UI.Rows(c.font)[5]
		assert.are.equal("Fonts\\MORPHEUS.TTF", (morpheus.text:GetFont()))
		S.click(morpheus)
		assert.are.equal("Morpheus", ns.db.font.face)
		assert.are.equal("Morpheus", c.font.shown:GetText())
		assert.are.equal("Fonts\\MORPHEUS.TTF", (c.font.shown:GetFont()))
	end)

	it("font: adds LibSharedMedia fonts when another addon provides them", function()
		_G.LibStub = function(name)
			assert.are.equal("LibSharedMedia-3.0", name)
			return {
				List = function() return { "Morpheus", "Expressway" } end,
				Fetch = function(_, _, font) return "Media\\" .. font .. ".ttf" end,
			}
		end
		S.click(c.font.button)
		local texts = RowTexts(c.font)
		assert.are.equal(6, #texts)                        -- Morpheus not repeated
		assert.are.equal("Expressway", texts[6])
	end)

	it("font: shows a saved font that no longer exists as not found", function()
		Open({ font = { face = "Gone Font" } })
		assert.are.equal("Gone Font (not found)", c.font.shown:GetText())
	end)

	it("only one list is open at a time", function()
		S.click(c.aim.button)
		S.click(c.font.button)
		assert.is_false(c.aim.list:IsShown())
		assert.is_true(c.font.list:IsShown())
	end)

	it("clicking the button again closes its list", function()
		S.click(c.aim.button)
		S.click(c.aim.button)
		assert.is_false(c.aim.list:IsShown())
	end)

	it("a click elsewhere closes the open list", function()
		S.click(c.aim.button)
		S.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
		assert.is_false(c.aim.list:IsShown())
	end)

	it("a click inside the open list doesn't close it", function()
		S.click(c.aim.button)
		c.aim.list.__s.mouseOver = true
		S.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
		assert.is_true(c.aim.list:IsShown())
	end)
end)

describe("reset to defaults", function()
	it("resets every setting shown on the page but keeps the key", function()
		Open({ scale = 1.5, preferMouseover = true, emotes = { "HUG", "CLAP" },
			font = { face = "Skurri", sliceSize = 18, centreSize = 22, outline = "OUTLINE" } })
		S.bindings.G = "GESTURE_WHEEL"
		S.click(c.reset)
		assert.are.equal("100", c.wheelSize:GetText())
		assert.are.equal("10", c.sliceSize:GetText())
		assert.are.equal("12", c.centreSize:GetText())
		assert.are.equal("Target first", c.aim.shown:GetText())
		assert.are.equal("Game default", c.font.shown:GetText())
		assert.are.equal("None", c.outline.shown:GetText())
		assert.are.equal(8, #ns.db.emotes)
		assert.are.equal("GESTURE_WHEEL", S.bindings.G)
	end)
end)

describe("wheel list", function()
	local function EmoteRow(token)
		for _, f in ipairs(UI.Descendants(c.content)) do
			if f.token == token then return f end
		end
	end

	local function WheelRows()
		local rows = {}
		for _, f in ipairs(UI.Descendants(c.content)) do
			if f.up and f.down and f.remove then rows[#rows + 1] = f end
		end
		return rows
	end

	it("adds an emote by clicking it, up to 16 slices", function()
		Open()
		S.click(EmoteRow("HUG"))
		assert.are.equal("HUG", ns.db.emotes[9])
		local tokens = {}
		for i = 1, 16 do tokens[i] = "X" .. i end
		ns.db.emotes = tokens
		S.fire("UPDATE_BINDINGS")                          -- any refresh
		S.click(EmoteRow("HUG"))
		assert.are.equal(16, #ns.db.emotes)
	end)

	it("doesn't add an emote that is already on the wheel", function()
		Open()
		S.click(EmoteRow("WAVE"))
		assert.are.equal(8, #ns.db.emotes)
	end)

	it("removes slices down to 2, then disables remove", function()
		Open({ emotes = { "WAVE", "BOW", "HUG" } })
		local rows = WheelRows()
		S.click(rows[3].remove)
		assert.are.same({ "WAVE", "BOW" }, ns.db.emotes)
		assert.is_false(rows[1].remove:IsEnabled())
		S.fireScript(rows[1].remove, "OnClick")            -- even if clicked anyway
		assert.are.same({ "WAVE", "BOW" }, ns.db.emotes)
	end)

	it("moves slices up and down", function()
		Open({ emotes = { "WAVE", "BOW", "HUG" } })
		local rows = WheelRows()
		S.click(rows[1].down)
		assert.are.same({ "BOW", "WAVE", "HUG" }, ns.db.emotes)
		S.click(rows[3].up)
		assert.are.same({ "BOW", "HUG", "WAVE" }, ns.db.emotes)
		assert.is_false(rows[1].up:IsEnabled())
		assert.is_false(rows[3].down:IsEnabled())
	end)
end)
