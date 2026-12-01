-- The wheel: slice layout and selection, dead zone, cancelling, animations.

local Load = require("helpers.load")
local UI = require("helpers.ui")

local S, ns

local function Setup(db)
	ns, S = Load.Addon({ db = db })
	S.units.target = { name = "Bob" }
end

local function Tokens(n)
	local tokens = {}
	for i = 1, n do tokens[i] = "E" .. i end
	return tokens
end

-- Opens, releases at the given direction and distance; returns the token sent, or nil.
local function TokenAt(degrees, distance)
	local before = #S.emoteCalls
	UI.Press()
	UI.ReleaseAt(degrees, distance, ns.db)
	UI.Tick(1)
	if #S.emoteCalls == before then return nil end
	return UI.LastEmote().token
end

-- As TokenAt, for wheels of tokens "E<i>": returns the slice index.
local function ChosenAt(degrees, distance)
	local token = TokenAt(degrees, distance)
	return token and tonumber(token:match("^E(%d+)$"))
end

describe("slice layout", function()
	it("puts slice 1 at the top and goes clockwise", function()
		Setup({ emotes = Tokens(4) })
		UI.Press()
		local slices = UI.Wheel().slices
		local function Offset(s)
			local point = s.__s.points[#s.__s.points]
			return point[4] * s:GetScale(), point[5] * s:GetScale()
		end
		local x1, y1 = Offset(slices[1])
		local x2, y2 = Offset(slices[2])
		local x3, y3 = Offset(slices[3])
		local x4, y4 = Offset(slices[4])
		assert.is_true(math.abs(x1) < 0.001 and y1 > 0)   -- top
		assert.is_true(x2 > 0 and math.abs(y2) < 0.001)   -- right
		assert.is_true(math.abs(x3) < 0.001 and y3 < 0)   -- bottom
		assert.is_true(x4 < 0 and math.abs(y4) < 0.001)   -- left
	end)

	it("shows the default wheel: Wave top, Cheer right, Bow bottom, Thank left", function()
		Setup()
		assert.are.equal("WAVE", TokenAt(0))
		assert.are.equal("CHEER", TokenAt(90))
		assert.are.equal("BOW", TokenAt(180))
		assert.are.equal("THANK", TokenAt(270))
	end)

	it("labels slices with the emote names", function()
		Setup()
		UI.Press()
		local slices = UI.Wheel().slices
		assert.are.equal("Wave", slices[1].text:GetText())
		assert.are.equal("Dance", slices[8].text:GetText())
	end)

	it("hides unused slices when the wheel gets smaller", function()
		Setup({ emotes = Tokens(8) })
		UI.Press()
		UI.ReleaseAt(0)
		GestureDB.emotes = Tokens(3)
		UI.Press()
		local slices = UI.Wheel().slices
		assert.is_true(slices[3]:IsShown())
		assert.is_false(slices[4]:IsShown())
	end)
end)

describe("slice selection by direction", function()
	for n = 2, 16 do
		it(n .. " slices: each slice's centre and both edges pick that slice", function()
			Setup({ emotes = Tokens(n) })
			local width = 360 / n
			for i = 1, n do
				local centre = (i - 1) * width
				assert.are.equal(i, ChosenAt(centre), "centre of slice " .. i)
				assert.are.equal(i, ChosenAt(centre - width / 2 + 1), "left edge of slice " .. i)
				assert.are.equal(i, ChosenAt(centre + width / 2 - 1), "right edge of slice " .. i)
			end
		end)
	end

	it("only the direction matters, not the distance", function()
		Setup({ emotes = Tokens(8) })
		assert.are.equal(3, ChosenAt(90, 45))
		assert.are.equal(3, ChosenAt(90, 150))
		assert.are.equal(3, ChosenAt(90, 2000))
	end)
end)

describe("centre dead zone (40 px)", function()
	it("cancels inside 40 px and picks outside", function()
		Setup()
		assert.is_nil(TokenAt(0, 0))
		assert.is_nil(TokenAt(45, 39))
		assert.are.equal("LAUGH", TokenAt(45, 41))
	end)

	it("scales with the wheel size and the UI scale", function()
		Setup({ scale = 1.5 })
		_G.UIParent:SetScale(0.8)
		assert.is_nil(TokenAt(0, 39))
		assert.are.equal("WAVE", TokenAt(0, 41))
	end)

	it("keeps its size during the opening zoom", function()
		Setup()
		UI.Press()
		local w = UI.Wheel()
		UI.Tick(0.02)                                   -- early in the zoom
		UI.PointAt(0, 41)
		UI.Tick(0.01)
		assert.are_not.equal("Cancel", w.label:GetText())
		UI.PointAt(0, 39)
		UI.Tick(0.01)
		assert.are.equal("Cancel", w.label:GetText())
	end)

	it("sends nothing when released in the dead zone", function()
		Setup()
		UI.Press()
		UI.ReleaseAt(0, 10)
		assert.are.equal(0, #S.emoteCalls)
	end)
end)

describe("opening and closing", function()
	before_each(function() Setup() end)

	it("opens centred on the cursor", function()
		UI.Press()
		local root = UI.Wheel().root
		local point = root.__s.points[#root.__s.points]
		local scale = root:GetEffectiveScale()
		assert.are.equal("CENTER", point[1])
		assert.are.equal("BOTTOMLEFT", point[3])
		assert.is_true(math.abs(point[4] * scale - UI.centre.x) < 0.001)
		assert.is_true(math.abs(point[5] * scale - UI.centre.y) < 0.001)
	end)

	it("right-click while holding cancels; the release then sends nothing", function()
		UI.Press()
		local w = UI.Wheel()
		assert.is_true(w.catcher:IsShown())
		S.fireScript(w.catcher, "OnMouseDown", "RightButton")
		assert.is_false(w.catcher:IsShown())
		UI.ReleaseAt(0)
		assert.are.equal(0, #S.emoteCalls)
	end)

	it("left-click while holding does not cancel", function()
		UI.Press()
		local w = UI.Wheel()
		S.fireScript(w.catcher, "OnMouseDown", "LeftButton")
		UI.ReleaseAt(0)
		assert.are.equal(1, #S.emoteCalls)
	end)

	it("Escape closes it (it is in UISpecialFrames); the release then sends nothing", function()
		local found = false
		for _, name in ipairs(UISpecialFrames) do
			if name == "GestureWheelFrame" then found = true end
		end
		assert.is_true(found)
		UI.Press()
		local w = UI.Wheel()
		w.root:Hide()                                   -- what Escape does
		assert.is_false(w.catcher:IsShown())
		UI.ReleaseAt(0)
		assert.are.equal(0, #S.emoteCalls)
	end)

	it("ignores key repeat while held: the first press's recipient stays", function()
		S.units.target = nil
		S.units.mouseover = { name = "Ann", last = "Smith", player = true }
		UI.Press()
		S.units.mouseover = { name = "Cat", last = "Brown", player = true }
		UI.Press()
		UI.ReleaseAt(0)
		assert.are.equal("Ann Smith", UI.LastEmote().target)
	end)

	it("sends the emote at release, before the closing zoom finishes", function()
		UI.Press()
		UI.Tick(0.3)
		UI.ReleaseAt(0)
		assert.are.equal(1, #S.emoteCalls)
		assert.is_true(UI.Wheel().root:IsShown())       -- still zooming out
	end)

	it("a second release while closing sends nothing more", function()
		UI.Press()
		UI.ReleaseAt(0)
		_G.Gesture_OnBinding("up")
		assert.are.equal(1, #S.emoteCalls)
	end)

	it("pressing again while closing opens a new wheel", function()
		UI.Press()
		UI.ReleaseAt(0)
		UI.Press()
		UI.ReleaseAt(90)
		assert.are.equal(2, #S.emoteCalls)
		assert.are.equal("CHEER", UI.LastEmote().token)
	end)

	it("closes without sending if the key release was missed (failsafe)", function()
		SetBinding("SHIFT-G", "GESTURE_WHEEL")
		S.keysDown.G = true
		UI.Press()
		local w = UI.Wheel()
		UI.Tick(0.2)
		assert.is_true(w.root:IsShown())
		S.keysDown.G = false                            -- released, but no "up" arrived
		UI.Tick(0.05)
		UI.Tick(1)
		assert.is_false(w.root:IsShown())
		UI.ReleaseAt(0)
		assert.are.equal(0, #S.emoteCalls)
	end)
end)

describe("animations", function()
	local function Scale() return UI.Wheel().root:GetScale() end

	it("opens zooming from 135 % to 100 % and fading in over 0.25 s", function()
		Setup()
		UI.Press()
		local root = UI.Wheel().root
		assert.is_true(math.abs(Scale() - 1.35) < 0.001)
		assert.are.equal(0, root:GetAlpha())
		UI.Tick(0.1)
		assert.is_true(Scale() < 1.35 and Scale() > 1)
		assert.is_true(root:GetAlpha() > 0)
		UI.Tick(0.15)
		assert.is_true(math.abs(Scale() - 1) < 0.001)
		assert.are.equal(1, root:GetAlpha())
	end)

	it("closes zooming to 125 % and fading out over 0.25 s", function()
		Setup()
		UI.Press()
		UI.Tick(0.3)
		UI.ReleaseAt(0)
		local root = UI.Wheel().root
		UI.Tick(0.125)
		assert.is_true(math.abs(Scale() - 1.125) < 0.001)
		assert.is_true(math.abs(root:GetAlpha() - 0.5) < 0.001)
		UI.Tick(0.13)
		assert.is_false(root:IsShown())
	end)

	it("includes the wheel size in the zoom", function()
		Setup({ scale = 1.5 })
		UI.Press()
		UI.Tick(0.3)
		assert.is_true(math.abs(Scale() - 1.5) < 0.001)
	end)

	it("grows the chosen slice 10 % in 0.1 s at a steady rate, and shrinks it back", function()
		Setup({ emotes = Tokens(16) })
		UI.Press()
		local s = UI.Wheel().slices
		UI.PointAt(0, 100)
		UI.Tick(0.05)
		assert.is_true(math.abs(s[1]:GetScale() - 1.05) < 0.001)
		UI.Tick(0.05)
		assert.is_true(math.abs(s[1]:GetScale() - 1.10) < 0.001)
		UI.Tick(0.05)
		assert.is_true(math.abs(s[1]:GetScale() - 1.10) < 0.001)
		assert.are.equal(1, s[2]:GetScale())
		UI.PointAt(360 / 16, 100)
		UI.Tick(0.05)
		assert.is_true(math.abs(s[1]:GetScale() - 1.05) < 0.001)
		assert.is_true(math.abs(s[2]:GetScale() - 1.05) < 0.001)
	end)

	it("keeps a growing slice in place (offsets divided by its scale)", function()
		Setup()
		UI.Press()
		local s = UI.Wheel().slices[3]
		UI.PointAt(90, 100)
		UI.Tick(0.2)
		local point = s.__s.points[#s.__s.points]
		local radius = point[4] * s:GetScale()
		assert.is_true(math.abs(radius - 110) < 0.001)
	end)

	it("skips animations below 20 fps", function()
		Setup()
		S.fps = 15
		UI.Press()
		local w = UI.Wheel()
		assert.are.equal(1, Scale())
		assert.are.equal(1, w.root:GetAlpha())
		UI.PointAt(0, 100)
		UI.Tick(0.01)
		assert.is_true(math.abs(w.slices[1]:GetScale() - 1.1) < 0.001)
		UI.ReleaseAt(0)
		assert.is_false(w.root:IsShown())
		assert.are.equal(1, #S.emoteCalls)
	end)
end)
