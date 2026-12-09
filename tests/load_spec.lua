-- Loading: runtime, .toc order, shared namespace, Bindings.xml, globals.

local Load = require("helpers.load")
local UI = require("helpers.ui")

-- Globals CLAUDE.md allows Gesture to create.
local ALLOWED = {
	GestureDB = true, Gesture_OnBinding = true, BINDING_HEADER_GESTURE = true,
	BINDING_NAME_GESTURE_WHEEL = true, SLASH_GESTURE1 = true,
	GestureWheelFrame = true, GestureConfigFrame = true,
}

-- New or changed globals since the addon started loading.
local function GlobalChanges()
	local changes = {}
	for key, value in pairs(_G) do
		if Load.baseline[key] == nil then
			if not ALLOWED[key] then changes[#changes + 1] = "new: " .. tostring(key) end
		elseif Load.baseline[key] ~= value and not ALLOWED[key] then
			changes[#changes + 1] = "changed: " .. tostring(key)
		end
	end
	table.sort(changes)
	return changes
end

local function SlashKeys()
	local keys = {}
	for key in pairs(SlashCmdList) do keys[#keys + 1] = key end
	table.sort(keys)
	return keys
end

describe("loading", function()
	it("runs on Lua 5.1 (LuaJIT), like WoW", function()
		assert.are.equal("Lua 5.1", _VERSION)
		assert.is_not_nil(rawget(_G, "jit"))
	end)

	it("reads the Forever .toc: interface 16001, GestureDB saved, four files in order", function()
		local toc = Load.Toc()
		assert.are.equal("16001", toc.fields.Interface)
		assert.are.equal("GestureDB", toc.fields.SavedVariables)
		assert.are.same({ "Emotes.lua", "Core.lua", "Wheel.lua", "Config.lua" }, toc.files)
	end)

	it("loads every file in .toc order into one shared namespace", function()
		local ns = Load.Addon()
		assert.are.same(Load.Toc().files, Load.order)
		assert.is_function(ns.BuildEmoteList)   -- Emotes.lua
		assert.is_function(ns.Snapshot)         -- Core.lua
		assert.is_table(ns.Wheel)               -- Wheel.lua
		assert.is_function(ns.InitConfig)       -- Config.lua
		assert.are.equal(ns.db, GestureDB)
	end)

	it("Bindings.xml binds GESTURE_WHEEL, runs on key up, and opens/fires the wheel", function()
		local _, S = Load.Addon()
		local xml = Load.ReadFile("Bindings.xml")
		local attrs, body = xml:match("<Binding%s+([^>]*)>(.-)</Binding>")
		assert.is_truthy(attrs:find('name="GESTURE_WHEEL"', 1, true))
		assert.is_truthy(attrs:find('runOnUp="true"', 1, true))
		local binding = assert(loadstring("local keystate = ...\n" .. body))

		S.units.target = { name = "Bob", player = false }
		S.cursor.x, S.cursor.y = UI.centre.x, UI.centre.y
		binding("down")
		assert.is_true(GestureWheelFrame:IsShown())
		UI.PointAt(0, 100)
		binding("up")
		assert.are.equal("WAVE", UI.LastEmote().token)
	end)
end)

describe("globals", function()
	it("creates only the documented globals while loading and in use", function()
		local _, S = Load.Addon()
		S.units.target = { name = "Bob" }
		UI.Press()
		UI.Tick(0.1)
		UI.ReleaseAt(0)
		UI.Tick(1)
		SlashCmdList.GESTURE("debug")
		SlashCmdList.GESTURE("")                    -- opens the Options page
		local c = UI.Config()
		S.click(c.aim.button)
		S.click(c.bind)
		UI.KeyDown(c.bind, "G")
		S.click(c.reset)
		assert.are.same({}, GlobalChanges())
		assert.are.same({ "GESTURE" }, SlashKeys())
		assert.are.equal("/gesture", SLASH_GESTURE1)
	end)

	it("creates only the documented globals when the fallback window is used", function()
		Load.Addon({ setup = function() _G.Settings = nil end })
		SlashCmdList.GESTURE("")
		assert.is_true(GestureConfigFrame:IsShown())
		assert.are.same({}, GlobalChanges())
	end)
end)
