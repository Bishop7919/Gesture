-- Gesture: Wheel.lua
-- Draws the wheel, follows the cursor, and works out which slice is chosen.
-- The wheel opens at the cursor with a zoom-in, only the cursor's direction
-- matters, the chosen slice grows slightly, releasing in the centre (or
-- right-clicking) cancels, and the wheel zooms out as it closes.

local _, ns = ...

-- Local copies of maths functions (shorter, and slightly faster in loops).
local cos, sin, atan2, floor, min, max, deg, rad, pi =
	math.cos, math.sin, math.atan2, math.floor, math.min, math.max, math.deg, math.rad, math.pi

-- Sizes are in UI pixels at 100% wheel size.
local SLICE_SIZE   = 48     -- diameter of a slice
local SLOT_SIZE    = 54     -- space reserved per slice, so neighbours never touch
local DEAD_ZONE    = 40     -- radius of the centre; releasing inside it cancels
local MIN_RADIUS   = 110    -- smallest distance from centre to slice centres
local GROW         = 0.10   -- chosen slice grows by 10% (5% on very large wheels)
local GROW_TIME    = 0.10   -- seconds to grow or shrink fully
local ZOOM_TIME    = 0.25   -- seconds for the opening and closing zoom
local ZOOM_IN_FROM = 1.35   -- opening starts at 135% size and settles to 100%
local ZOOM_OUT_TO  = 1.25   -- closing grows to 125% while fading out
local MIN_FPS      = 20     -- below this frame rate, skip animations
local MIN_TEXT     = 6      -- text never shrinks below this size
local SLICE_TEXT_W = SLICE_SIZE - 6       -- room for text inside a slice
local SLICE_TEXT_H = SLICE_SIZE - 8
local CENTRE_TEXT_W = DEAD_ZONE * 2 - 10  -- room for text inside the centre
local CENTRE_TEXT_H = DEAD_ZONE * 2 - 10
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- a round mask

local Wheel = {}
ns.Wheel = Wheel

-- Everything about the wheel while it is on screen.
--   phase: nil (hidden), "open" (being held), "closing" (zooming out)
local state = {}

---------------------------------------------------------------------------
-- Building the frames (once, when this file loads)
---------------------------------------------------------------------------

-- The wheel's root frame. A named global, so it can join UISpecialFrames.
local root = CreateFrame("Frame", "GestureWheelFrame", UIParent)
root:SetFrameStrata("FULLSCREEN_DIALOG")  -- draw above nearly everything
root:SetSize(1, 1)                        -- just an anchor point; children draw around it
root:EnableMouse(false)                   -- never catch clicks: the world stays usable
root:Hide()
-- Frames listed in UISpecialFrames are closed by the Escape key.
table.insert(UISpecialFrames, "GestureWheelFrame")

-- An invisible full-screen layer, shown only while the key is held. It
-- catches mouse clicks so a right-click cancels the wheel instead of reaching
-- the game world (where it would interact with or attack whatever is under
-- the cursor). Left-clicks are swallowed too while the wheel is open.
-- The emote target was already captured at key down, so covering the world
-- doesn't affect who the emote goes to.
local catcher = CreateFrame("Frame", nil, UIParent)
catcher:SetAllPoints(UIParent)
catcher:SetFrameStrata("FULLSCREEN_DIALOG")
catcher:EnableMouse(true)
catcher:Hide()

-- A round, single-colour texture filling its parent, minus an inset.
local function Circle(parent, layer, sublevel, inset)
	local tex = parent:CreateTexture(nil, layer, nil, sublevel)
	tex:SetPoint("TOPLEFT", inset, -inset)
	tex:SetPoint("BOTTOMRIGHT", -inset, inset)
	tex:SetColorTexture(1, 1, 1, 1)            -- plain white; tinted later
	local mask = parent:CreateMaskTexture()    -- cuts the square into a circle
	mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(tex)
	tex:AddMaskTexture(mask)
	return tex
end

-- The centre ("hub"): its size shows the cancel zone. It holds the label.
local hub = CreateFrame("Frame", nil, root)
hub:SetSize(DEAD_ZONE * 2, DEAD_ZONE * 2)
hub:SetPoint("CENTER")
hub.ring = Circle(hub, "BACKGROUND", 0, 0)
hub.ring:SetVertexColor(0.8, 0.65, 0.2, 0.6)
hub.fill = Circle(hub, "BACKGROUND", 1, 2)
hub.fill:SetVertexColor(0.05, 0.05, 0.07, 0.85)

local label = hub:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
label:SetPoint("CENTER")
label:SetWidth(CENTRE_TEXT_W)  -- stays inside the centre; long names shrink to fit
label:SetWordWrap(false)

-- Slices are created as needed and reused (a "pool").
local slices = {}

local function GetSlice(i)
	if slices[i] then return slices[i] end
	local s = CreateFrame("Frame", nil, root)
	s:SetSize(SLICE_SIZE, SLICE_SIZE)
	s.ring = Circle(s, "BACKGROUND", 0, 0)
	s.fill = Circle(s, "BACKGROUND", 1, 2)
	s.text = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	s.text:SetPoint("CENTER")
	s.text:SetWidth(SLICE_TEXT_W)     -- stays inside the bubble; long names shrink to fit
	s.text:SetWordWrap(true)
	s.text:SetMaxLines(2)
	slices[i] = s
	return s
end

-- Colours for a slice: highlighted (chosen) or normal.
local function Paint(s, chosen)
	s.chosen = chosen
	if chosen then
		s.ring:SetVertexColor(1, 0.82, 0, 1)
		s.fill:SetVertexColor(0.28, 0.22, 0.06, 0.95)
		s.text:SetTextColor(1, 1, 1)
	else
		s.ring:SetVertexColor(0.45, 0.45, 0.5, 0.8)
		s.fill:SetVertexColor(0.05, 0.05, 0.07, 0.85)
		s.text:SetTextColor(1, 0.82, 0)
	end
end

-- Places a slice. SetScale also scales a frame's offsets, so the offset is
-- divided by the slice's own scale to keep its centre in the same spot.
local function Place(s)
	s:SetScale(s.scale)
	s:SetPoint("CENTER", root, "CENTER", s.x / s.scale, s.y / s.scale)
end

---------------------------------------------------------------------------
-- Text that fits. Text starts at the size set in the settings; if it
-- doesn't fit its bubble, it is shrunk a point at a time until it does
-- (never below MIN_TEXT). It may wrap onto a second line, but only between
-- words, never mid-word.
---------------------------------------------------------------------------

-- An invisible piece of text used only to measure how wide text would be.
local measure = root:CreateFontString(nil, "BACKGROUND")
measure:SetAlpha(0)

-- Width of text on one line at a given font and size.
local function Width(text, path, size, outline)
	measure:SetFont(path, size, outline)
	measure:SetText(text)
	if measure.GetUnboundedStringWidth then
		return measure:GetUnboundedStringWidth()   -- width ignoring any wrapping
	end
	return measure:GetStringWidth()
end

-- How many lines text needs when wrapped between words into width,
-- or nil if a single word is wider than width on its own.
local function LinesNeeded(text, path, size, outline, width)
	local lines, current = 1, nil
	for word in text:gmatch("%S+") do               -- each run of non-space characters
		if Width(word, path, size, outline) > width then
			return nil
		end
		local joined = current and (current .. " " .. word) or word
		if Width(joined, path, size, outline) <= width then
			current = joined                         -- still fits on this line
		else
			lines, current = lines + 1, word         -- start a new line
		end
	end
	return lines
end

-- The largest size, from maxSize down, at which text fits in width x height
-- using at most maxLines lines.
local function FitSize(text, path, maxSize, outline, width, height, maxLines)
	for size = maxSize, MIN_TEXT, -1 do
		local lines = LinesNeeded(text, path, size, outline, width)
		if lines and lines <= maxLines and lines * size * 1.2 <= height then
			return size
		end
	end
	return MIN_TEXT
end

-- The font file to use: the chosen one, or the game's own if it can't load.
local function ResolveFontPath()
	local default = GameFontNormalSmall and GameFontNormalSmall:GetFont()
	local path = ns.FontPath() or default
	if path and not measure:SetFont(path, 12, "") then
		path = default
	end
	return path
end

-- Applies the font settings to the slices in use, shrinking any label that
-- doesn't fit. The centre label is fitted as its text changes (UpdateOpen).
local function ApplyFonts(count)
	local font = ns.db.font
	state.fontPath = ResolveFontPath()
	state.centreText = false                         -- forces the centre to be refitted
	if not state.fontPath then return end
	for i = 1, count do
		local text = slices[i].text
		local size = FitSize(text:GetText(), state.fontPath, font.sliceSize, font.outline,
			SLICE_TEXT_W, SLICE_TEXT_H, 2)
		text:SetFont(state.fontPath, size, font.outline)
	end
	label:SetFont(state.fontPath, font.centreSize, font.outline)
end

-- Refits the centre label when its text has changed. Names the game keeps
-- secret can't be measured, so they stay at the chosen size.
local function FitCentre()
	local text = ns.Known(label:GetText(), nil)
	if text == state.centreText or not state.fontPath then return end
	state.centreText = text
	local font = ns.db.font
	local size = font.centreSize
	if type(text) == "string" and text ~= "" then
		size = FitSize(text, state.fontPath, size, font.outline, CENTRE_TEXT_W, CENTRE_TEXT_H, 1)
	end
	label:SetFont(state.fontPath, size, font.outline)
end

---------------------------------------------------------------------------
-- Geometry
---------------------------------------------------------------------------

-- Zoom: the root's size at this moment, relative to normal (1 = 100%).
-- The root is re-anchored so it stays centred on the opening point.
local function SetZoom(zoom)
	root:SetScale(state.baseScale * zoom)
	local scale = root:GetEffectiveScale()
	root:ClearAllPoints()
	root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", state.cx / scale, state.cy / scale)
end

-- Where the cursor is relative to the wheel's centre, in wheel pixels at
-- normal size. Uses the un-zoomed scale, so the cancel zone doesn't change
-- size during the opening zoom.
local function CursorOffset()
	local x, y = GetCursorPosition()
	return (x - state.cx) / state.pixelScale, (y - state.cy) / state.pixelScale
end

-- Which slice the cursor points towards, or nil inside the cancel zone.
-- Slice 1 is at the top; numbering runs clockwise.
local function SliceAt(dx, dy)
	if dx * dx + dy * dy < DEAD_ZONE * DEAD_ZONE then
		return nil                                 -- in the centre: cancel
	end
	local n = #state.tokens
	local degrees = deg(atan2(dy, dx))             -- 0 = right, 90 = up
	local fromTop = (90 - degrees) % 360           -- 0 = up, 90 = right (clockwise)
	return floor(fromTop / (360 / n) + 0.5) % n + 1
end

-- How far out the slices sit: far enough that neighbouring slots
-- (SLOT_SIZE wide) don't overlap, and never closer than MIN_RADIUS.
-- Neighbours are 2 * radius * sin(180deg / n) apart, so solve for radius.
local function RingRadius(n)
	if n < 2 then return MIN_RADIUS end
	return max(MIN_RADIUS, SLOT_SIZE / (2 * sin(pi / n)))
end

---------------------------------------------------------------------------
-- Failsafe: if the key's release is missed (e.g. alt-tab), close anyway.
-- Only used if, at the moment of opening, the game confirms the key is down;
-- otherwise we can't trust the check and skip it.
---------------------------------------------------------------------------
local function KeyStillDown()
	if type(IsKeyDown) ~= "function" then return nil end
	local anyChecked = false
	for _, key in ipairs({ GetBindingKey("GESTURE_WHEEL") }) do
		local main = key:match("([^%-]+)$")        -- "SHIFT-G" -> "G"
		local ok, down = pcall(IsKeyDown, main)
		if ok then
			anyChecked = true
			if down then return true end
		end
	end
	if anyChecked then return false end
	return nil                                     -- couldn't check
end

-- Animation progress, 0 at the start of a zoom and 1 at its end.
local function Progress()
	if not state.animate then return 1 end
	return min(1, (GetTime() - state.phaseStart) / ZOOM_TIME)
end

---------------------------------------------------------------------------
-- Every frame while on screen
---------------------------------------------------------------------------
local function UpdateOpen(self, elapsed)
	-- Opening zoom: starts large and settles to normal size, fading in over
	-- the first 60%. "ease" starts fast and slows down as it arrives.
	local p = Progress()
	local ease = 1 - (1 - p) ^ 3
	SetZoom(ZOOM_IN_FROM + (1 - ZOOM_IN_FROM) * ease)
	self:SetAlpha(min(1, p / 0.6))

	-- Which slice is the cursor pointing at?
	local chosen = SliceAt(CursorOffset())

	-- Grow the chosen slice and shrink the others at a steady speed
	-- (instant if animations are off).
	local step = state.animate and (state.grow / GROW_TIME) * elapsed or 1
	for i = 1, #state.tokens do
		local s = slices[i]
		local isChosen = (i == chosen)
		local want = isChosen and (1 + state.grow) or 1
		if s.scale ~= want then
			if want > s.scale then
				s.scale = min(want, s.scale + step)
			else
				s.scale = max(want, s.scale - step)
			end
			Place(s)
		end
		if s.chosen ~= isChosen then
			Paint(s, isChosen)
		end
	end

	-- Centre label: "Cancel" in the centre, otherwise who it's for.
	if chosen then
		label:SetTextColor(1, 1, 1)
		ns.SetWhoText(label, state.snapshot)
	else
		label:SetTextColor(1, 0.4, 0.4)
		label:SetText("Cancel")
	end
	FitCentre()

	-- Failsafe for a missed key release (checked after a short grace period).
	if state.watchKey and GetTime() - state.openedAt > 0.15 and KeyStillDown() == false then
		Wheel.Close()
	end
end

local function UpdateClosing(self)
	-- Closing zoom: grows a little while fading out, then hides.
	local p = Progress()
	if p >= 1 then
		self:Hide()
		return
	end
	SetZoom(1 + (ZOOM_OUT_TO - 1) * p)
	self:SetAlpha(1 - p)
end

root:SetScript("OnUpdate", function(self, elapsed)
	if state.phase == "open" then
		UpdateOpen(self, elapsed)
	elseif state.phase == "closing" then
		UpdateClosing(self)
	end
end)

-- However the wheel disappears (end of the zoom, Escape), it is now gone.
root:SetScript("OnHide", function()
	state.phase = nil
	catcher:Hide()
end)

---------------------------------------------------------------------------
-- Opening, releasing, closing
---------------------------------------------------------------------------
function Wheel.Open(snapshot)
	if state.phase == "open" then return end       -- ignore key repeats
	local tokens = ns.db and ns.db.emotes
	if not tokens or #tokens == 0 then return end

	-- (If the previous wheel is still zooming out, this simply replaces it.)
	state.phase = "open"
	state.snapshot = snapshot
	state.tokens = tokens
	state.openedAt = GetTime()
	state.phaseStart = state.openedAt
	state.animate = (GetFramerate() >= MIN_FPS)

	-- Centre on the cursor. baseScale is the size setting; pixelScale turns
	-- screen pixels into wheel pixels at normal (un-zoomed) size.
	state.cx, state.cy = GetCursorPosition()
	state.baseScale = ns.db.scale
	state.pixelScale = UIParent:GetEffectiveScale() * state.baseScale

	-- Lay out the slices around the ring, clockwise from the top.
	local n = #tokens
	local radius = RingRadius(n)
	state.grow = (radius > 200) and GROW / 2 or GROW
	for i = 1, n do
		local s = GetSlice(i)
		local angle = rad(90 - (i - 1) * 360 / n)
		s.x, s.y = radius * cos(angle), radius * sin(angle)
		s.scale = 1
		s:ClearAllPoints()
		Place(s)
		s.text:SetText(ns.EmoteName(tokens[i]))
		Paint(s, false)
		s:Show()
	end
	for i = n + 1, #slices do                       -- hide leftovers from a bigger wheel
		slices[i]:Hide()
	end

	label:SetText("")
	SetZoom(state.animate and ZOOM_IN_FROM or 1)
	root:SetAlpha(state.animate and 0 or 1)
	root:Show()
	catcher:Show()
	ApplyFonts(n)          -- after Show, so text can be measured

	-- Only use the failsafe if the game confirms the key is down right now.
	state.watchKey = (KeyStillDown() == true)
end

function Wheel.Release()
	if state.phase ~= "open" then return end       -- already closed (e.g. Escape)
	-- Read the cursor afresh, so the choice matches the moment of release.
	local chosen = SliceAt(CursorOffset())
	local token = chosen and state.tokens[chosen]
	local snapshot = state.snapshot
	Wheel.Close()
	if token then
		ns.Perform(token, snapshot)                -- fires now; the zoom-out is only visual
	end
end

function Wheel.Close()
	if state.phase ~= "open" then return end
	catcher:Hide()
	if state.animate then
		state.phase = "closing"
		state.phaseStart = GetTime()
	else
		root:Hide()
	end
end

-- Closes the wheel without emoting (used by right-click).
function Wheel.Cancel()
	Wheel.Close()
end

catcher:SetScript("OnMouseDown", function(_, button)
	if button == "RightButton" then
		Wheel.Cancel()
	end
end)
