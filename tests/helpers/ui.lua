-- Finds Gesture's frames among the stubs and drives the wheel.

local S = require("wow.stubs")

local UI = {}

local function Children(frame) return frame.__s.children end

local function Descendants(frame, out)
	out = out or {}
	for _, child in ipairs(Children(frame)) do
		out[#out + 1] = child
		Descendants(child, out)
	end
	return out
end
UI.Descendants = Descendants

---------------------------------------------------------------------------
-- Wheel
---------------------------------------------------------------------------
function UI.Wheel()
	local root = _G.GestureWheelFrame
	local w = { root = root, slices = {} }
	for _, frame in ipairs(S.frames) do
		if frame:GetParent() == _G.UIParent and frame:GetScript("OnMouseDown") then
			w.catcher = frame
		end
	end
	-- The hub is created first, then slices in order.
	for i, child in ipairs(Children(root)) do
		if i == 1 then
			w.hub = child
		else
			w.slices[#w.slices + 1] = child
		end
	end
	w.label = w.hub.__s.fontStrings[1]
	w.measure = root.__s.fontStrings[1]
	return w
end

-- Advances time and runs the wheel's OnUpdate, as the game does each frame while shown.
function UI.Tick(seconds)
	S.time = S.time + seconds
	local root = _G.GestureWheelFrame
	if root:IsVisible() then
		S.fireScript(root, "OnUpdate", seconds)
	end
end

-- Puts the cursor at the wheel's opening point plus an offset in un-zoomed wheel
-- pixels: angle clockwise from the top, distance from the centre.
UI.centre = { x = 500, y = 400 }
function UI.PointAt(degrees, distance, db)
	local scale = _G.UIParent:GetEffectiveScale() * ((db and db.scale) or 1)
	local r = math.rad(degrees)
	S.cursor.x = UI.centre.x + math.sin(r) * distance * scale
	S.cursor.y = UI.centre.y + math.cos(r) * distance * scale
end

function UI.Press()
	S.cursor.x, S.cursor.y = UI.centre.x, UI.centre.y
	_G.Gesture_OnBinding("down")
end

-- Releases with the cursor on the slice at `degrees` (default: slice 1 at the top).
function UI.ReleaseAt(degrees, distance, db)
	UI.PointAt(degrees or 0, distance or 100, db)
	_G.Gesture_OnBinding("up")
end

function UI.LastEmote()
	return S.emoteCalls[#S.emoteCalls]
end

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
function UI.Config()
	local page = S.settings.page
	local c = { page = page, content = Children(page)[1], numbers = {}, dropdowns = {} }
	for _, f in ipairs(Descendants(c.content)) do
		local kind = f.__s.kind
		if f:GetScript("OnKeyDown") then
			c.bind = f
		elseif kind == "EditBox" and f:IsNumeric() then
			c.numbers[#c.numbers + 1] = f
		elseif kind == "EditBox" then
			c.search = f
		elseif f.owner then
			c.dropdowns[#c.dropdowns + 1] = { list = f, button = f.owner, shown = f.owner.__s.fontStrings[1] }
		elseif kind == "Button" and f:GetText() == "Reset to defaults" then
			c.reset = f
		end
	end
	c.wheelSize, c.sliceSize, c.centreSize = c.numbers[1], c.numbers[2], c.numbers[3]
	c.aim, c.font, c.outline = c.dropdowns[1], c.dropdowns[2], c.dropdowns[3]
	return c
end

-- All text currently set on font strings under a frame.
function UI.Texts(frame)
	local texts = {}
	local function Add(f)
		for _, fs in ipairs(f.__s.fontStrings) do
			if fs.__s.text then texts[#texts + 1] = tostring(fs.__s.text) end
		end
	end
	Add(frame)
	for _, f in ipairs(Descendants(frame)) do Add(f) end
	return table.concat(texts, "\n")
end

-- Types into a number box, then presses Enter.
function UI.Enter(box, text)
	box:SetFocus()
	box:SetText(text)
	S.fireScript(box, "OnEnterPressed")
end

-- Shown rows of an open dropdown, in order.
function UI.Rows(dropdown)
	local rows = {}
	for _, row in ipairs(dropdown.list.rows) do
		if row:IsShown() then rows[#rows + 1] = row end
	end
	return rows
end

function UI.KeyDown(frame, key)
	S.fireScript(frame, "OnKeyDown", key)
end

return UI
