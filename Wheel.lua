-- Gesture: Wheel.lua
-- Draws the wheel, tracks the cursor, picks the slice, runs the animations.

local _, ns = ...

local cos, sin, atan2, floor, min, max, deg, rad, pi =
	math.cos, math.sin, math.atan2, math.floor, math.min, math.max, math.deg, math.rad, math.pi

-- Sizes in UI pixels at 100% wheel size.
local SLICE_SIZE   = 48     -- slice diameter
local SLOT_SIZE    = 54     -- space per slice, so neighbours never touch
local DEAD_ZONE    = 40     -- centre radius; releasing inside cancels
local MIN_RADIUS   = 110    -- minimum ring radius
local GROW         = 0.10   -- chosen slice growth (halved on very large rings)
local GROW_TIME    = 0.10   -- seconds for a full grow or shrink
local ZOOM_TIME    = 0.25   -- seconds for the open and close zoom
local ZOOM_IN_FROM = 1.35
local ZOOM_OUT_TO  = 1.25
local MIN_FPS      = 20     -- below this, skip animations
local MIN_TEXT     = 6
local SLICE_TEXT_W = SLICE_SIZE - 6
local SLICE_TEXT_H = SLICE_SIZE - 8
local CENTRE_TEXT_W = DEAD_ZONE * 2 - 10
local CENTRE_TEXT_H = DEAD_ZONE * 2 - 10
local MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local Wheel = {}
ns.Wheel = Wheel

-- phase: nil (hidden), "open" (held) or "closing" (zooming out).
local state = {}

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

-- Named so Escape closes it via UISpecialFrames.
local root = CreateFrame("Frame", "GestureWheelFrame", UIParent)
root:SetFrameStrata("FULLSCREEN_DIALOG")
root:SetSize(1, 1)                        -- anchor point only
root:EnableMouse(false)
root:Hide()
table.insert(UISpecialFrames, "GestureWheelFrame")

-- Full-screen click catcher while held: right-click cancels, and clicks
-- don't reach the world. The recipient was already snapshotted.
local catcher = CreateFrame("Frame", nil, UIParent)
catcher:SetAllPoints(UIParent)
catcher:SetFrameStrata("FULLSCREEN_DIALOG")
catcher:EnableMouse(true)
catcher:Hide()

-- Round white texture filling parent minus inset; tinted by the caller.
local function Circle(parent, layer, sublevel, inset)
	local tex = parent:CreateTexture(nil, layer, nil, sublevel)
	tex:SetPoint("TOPLEFT", inset, -inset)
	tex:SetPoint("BOTTOMRIGHT", -inset, inset)
	tex:SetColorTexture(1, 1, 1, 1)
	local mask = parent:CreateMaskTexture()
	mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(tex)
	tex:AddMaskTexture(mask)
	return tex
end

-- Centre hub; its size matches the dead zone.
local hub = CreateFrame("Frame", nil, root)
hub:SetSize(DEAD_ZONE * 2, DEAD_ZONE * 2)
hub:SetPoint("CENTER")
hub.ring = Circle(hub, "BACKGROUND", 0, 0)
hub.ring:SetVertexColor(0.8, 0.65, 0.2, 0.6)
hub.fill = Circle(hub, "BACKGROUND", 1, 2)
hub.fill:SetVertexColor(0.05, 0.05, 0.07, 0.85)

local label = hub:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
label:SetPoint("CENTER")
label:SetWidth(CENTRE_TEXT_W)
label:SetWordWrap(false)

-- Slice pool, created on demand.
local slices = {}

local function GetSlice(i)
	if slices[i] then return slices[i] end
	local s = CreateFrame("Frame", nil, root)
	s:SetSize(SLICE_SIZE, SLICE_SIZE)
	s.ring = Circle(s, "BACKGROUND", 0, 0)
	s.fill = Circle(s, "BACKGROUND", 1, 2)
	s.text = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	s.text:SetPoint("CENTER")
	s.text:SetWidth(SLICE_TEXT_W)
	s.text:SetWordWrap(true)
	s.text:SetMaxLines(2)
	slices[i] = s
	return s
end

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

-- SetScale scales offsets too, so divide by the slice's scale.
local function Place(s)
	s:SetScale(s.scale)
	s:SetPoint("CENTER", root, "CENTER", s.x / s.scale, s.y / s.scale)
end

---------------------------------------------------------------------------
-- Text fitting: shrink a point at a time (min MIN_TEXT); wrap only between words.
---------------------------------------------------------------------------

local measure = root:CreateFontString(nil, "BACKGROUND")
measure:SetAlpha(0)

-- Single-line width.
local function Width(text, path, size, outline)
	measure:SetFont(path, size, outline)
	measure:SetText(text)
	if measure.GetUnboundedStringWidth then
		return measure:GetUnboundedStringWidth()
	end
	return measure:GetStringWidth()
end

-- Lines needed when word-wrapped into width; nil if one word is too wide.
local function LinesNeeded(text, path, size, outline, width)
	local lines, current = 1, nil
	for word in text:gmatch("%S+") do
		if Width(word, path, size, outline) > width then
			return nil
		end
		local joined = current and (current .. " " .. word) or word
		if Width(joined, path, size, outline) <= width then
			current = joined
		else
			lines, current = lines + 1, word
		end
	end
	return lines
end

-- Largest size from maxSize down that fits width x height in maxLines.
local function FitSize(text, path, maxSize, outline, width, height, maxLines)
	for size = maxSize, MIN_TEXT, -1 do
		local lines = LinesNeeded(text, path, size, outline, width)
		if lines and lines <= maxLines and lines * size * 1.2 <= height then
			return size
		end
	end
	return MIN_TEXT
end

-- Chosen font, or the game's if it fails to load.
local function ResolveFontPath()
	local default = GameFontNormalSmall and GameFontNormalSmall:GetFont()
	local path = ns.FontPath() or default
	if path and not measure:SetFont(path, 12, "") then
		path = default
	end
	return path
end

-- Fits slice text; the centre label is fitted in UpdateOpen.
local function ApplyFonts(count)
	local font = ns.db.font
	state.fontPath = ResolveFontPath()
	state.centreText = false                         -- forces a centre refit
	if not state.fontPath then return end
	for i = 1, count do
		local text = slices[i].text
		local size = FitSize(text:GetText(), state.fontPath, font.sliceSize, font.outline,
			SLICE_TEXT_W, SLICE_TEXT_H, 2)
		text:SetFont(state.fontPath, size, font.outline)
	end
	label:SetFont(state.fontPath, font.centreSize, font.outline)
end

-- Refits the centre label on text change. Secret names keep the set size.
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

-- Re-anchors on each step so the wheel stays centred on the opening point.
local function SetZoom(zoom)
	root:SetScale(state.baseScale * zoom)
	local scale = root:GetEffectiveScale()
	root:ClearAllPoints()
	root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", state.cx / scale, state.cy / scale)
end

-- Cursor offset in un-zoomed wheel pixels, so the dead zone is stable while zooming.
local function CursorOffset()
	local x, y = GetCursorPosition()
	return (x - state.cx) / state.pixelScale, (y - state.cy) / state.pixelScale
end

-- Slice index (1 at top, clockwise), or nil in the dead zone.
local function SliceAt(dx, dy)
	if dx * dx + dy * dy < DEAD_ZONE * DEAD_ZONE then
		return nil
	end
	local n = #state.tokens
	local degrees = deg(atan2(dy, dx))             -- 0 = right, 90 = up
	local fromTop = (90 - degrees) % 360           -- clockwise from up
	return floor(fromTop / (360 / n) + 0.5) % n + 1
end

-- Radius at which neighbours (2r·sin(π/n) apart) are SLOT_SIZE apart.
local function RingRadius(n)
	if n < 2 then return MIN_RADIUS end
	return max(MIN_RADIUS, SLOT_SIZE / (2 * sin(pi / n)))
end

---------------------------------------------------------------------------
-- Failsafe for a missed key release (e.g. alt-tab).
-- Returns true/false, or nil if the key state can't be checked.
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
	return nil
end

-- Zoom progress, 0 to 1.
local function Progress()
	if not state.animate then return 1 end
	return min(1, (GetTime() - state.phaseStart) / ZOOM_TIME)
end

---------------------------------------------------------------------------
-- Per-frame update
---------------------------------------------------------------------------
local function UpdateOpen(self, elapsed)
	-- Opening zoom with ease-out; fade in over the first 60%.
	local p = Progress()
	local ease = 1 - (1 - p) ^ 3
	SetZoom(ZOOM_IN_FROM + (1 - ZOOM_IN_FROM) * ease)
	self:SetAlpha(min(1, p / 0.6))

	local chosen = SliceAt(CursorOffset())

	-- Grow/shrink at a steady rate (instant without animations).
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

	if chosen then
		label:SetTextColor(1, 1, 1)
		ns.SetWhoText(label, state.snapshot)
	else
		label:SetTextColor(1, 0.4, 0.4)
		label:SetText("Cancel")
	end
	FitCentre()

	if state.watchKey and GetTime() - state.openedAt > 0.15 and KeyStillDown() == false then
		Wheel.Close()
	end
end

local function UpdateClosing(self)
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

-- Covers every way of hiding (end of zoom, Escape).
root:SetScript("OnHide", function()
	state.phase = nil
	catcher:Hide()
end)

---------------------------------------------------------------------------
-- Open, release, close
---------------------------------------------------------------------------
function Wheel.Open(snapshot)
	if state.phase == "open" then return end       -- key repeat
	local tokens = ns.db and ns.db.emotes
	if not tokens or #tokens == 0 then return end

	-- Replaces a wheel that is still closing.
	state.phase = "open"
	state.snapshot = snapshot
	state.tokens = tokens
	state.openedAt = GetTime()
	state.phaseStart = state.openedAt
	state.animate = (GetFramerate() >= MIN_FPS)

	-- pixelScale: screen pixels to un-zoomed wheel pixels.
	state.cx, state.cy = GetCursorPosition()
	state.baseScale = ns.db.scale
	state.pixelScale = UIParent:GetEffectiveScale() * state.baseScale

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
	for i = n + 1, #slices do
		slices[i]:Hide()
	end

	label:SetText("")
	SetZoom(state.animate and ZOOM_IN_FROM or 1)
	root:SetAlpha(state.animate and 0 or 1)
	root:Show()
	catcher:Show()
	ApplyFonts(n)          -- after Show, so text can be measured

	-- Use the failsafe only if the key is confirmed down now.
	state.watchKey = (KeyStillDown() == true)
end

function Wheel.Release()
	if state.phase ~= "open" then return end       -- already closed (e.g. Escape)
	local chosen = SliceAt(CursorOffset())
	local token = chosen and state.tokens[chosen]
	local snapshot = state.snapshot
	Wheel.Close()
	if token then
		ns.Perform(token, snapshot)                -- fires now; zoom-out is visual only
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

function Wheel.Cancel()
	Wheel.Close()
end

catcher:SetScript("OnMouseDown", function(_, button)
	if button == "RightButton" then
		Wheel.Cancel()
	end
end)
