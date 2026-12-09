-- Loads Gesture as the game does: .toc file order, one shared namespace,
-- saved variables, then ADDON_LOADED and PLAYER_LOGIN.

local S = require("wow.stubs")

local Load = {}

-- Globals present before any stub or addon code ran.
local pristine = {}
for key in pairs(_G) do pristine[key] = true end

local function ReadFile(path)
	local file = assert(io.open(path, "r"))
	local text = file:read("*a")
	file:close()
	return text
end
Load.ReadFile = ReadFile

Load.FOREVER_TOC = "Gesture_Camelot.toc"
Load.RETAIL_TOC = "Gesture.toc"

-- { files = {...}, fields = { Interface = "16001", ... } }; path defaults to the Forever .toc.
function Load.Toc(path)
	local toc = { files = {}, fields = {} }
	for line in ReadFile(path or Load.FOREVER_TOC):gmatch("[^\r\n]+") do
		local key, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
		if key then
			toc.fields[key] = value
		elseif not line:match("^%s*#") and line:match("%S") then
			toc.files[#toc.files + 1] = line:match("^%s*(.-)%s*$")
		end
	end
	return toc
end

-- opts.db: saved GestureDB (nil for a fresh install).
-- opts.setup(S): runs after the stubs are installed, before the addon loads.
-- opts.login == false: stop after ADDON_LOADED.
function Load.Addon(opts)
	opts = opts or {}
	for key in pairs(_G) do
		if not pristine[key] then _G[key] = nil end
	end
	S.install(opts)
	if opts.setup then opts.setup(S) end

	Load.baseline = {}
	for key, value in pairs(_G) do Load.baseline[key] = value end

	local ns = {}
	Load.order = {}
	for _, file in ipairs(Load.Toc().files) do
		assert(file:match("%.lua$"), "unexpected file in .toc: " .. file)
		local chunk = assert(loadfile(file))
		chunk("Gesture", ns)
		Load.order[#Load.order + 1] = file
	end

	-- Saved variables arrive after the files run.
	_G.GestureDB = opts.db
	S.fire("ADDON_LOADED", "SomeOtherAddon")
	S.fire("ADDON_LOADED", "Gesture")
	if opts.login ~= false then
		S.fire("PLAYER_LOGIN")
	end
	return ns, S
end

return Load
