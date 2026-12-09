-- Minimal WoW API: only what Gesture calls. State lives in S and is reset by S.install().

local Secret = require("wow.secret")

local S = {}

---------------------------------------------------------------------------
-- Widgets. Stub state is kept in obj.__s so it never clashes with fields the addon sets.
---------------------------------------------------------------------------
local function noop() end

local function methods(list, into)
	into = into or {}
	for _, name in ipairs(list) do
		into[name] = into[name] or noop
	end
	return into
end

local function fire(frame, script, ...)
	local fn = frame.__s.scripts and frame.__s.scripts[script]
	if fn then return fn(frame, ...) end
end
S.fireScript = fire

-- Textures and mask textures.
local Texture = methods({
	"SetPoint", "SetAllPoints", "SetSize", "SetColorTexture", "SetVertexColor",
	"AddMaskTexture", "SetTexture",
})
function Texture:SetShown(shown) self.__s.shown = not not shown end
function Texture:IsShown() return self.__s.shown end
local TextureMeta = { __index = Texture }

-- Text width model: half the size per character, so expected sizes are easy to work out.
function S.TextWidth(text, size)
	return #text * size * 0.5
end

local FontString = methods({ "SetPoint", "SetWidth", "SetWordWrap", "SetMaxLines", "SetJustifyH", "SetAlpha" })
function FontString:SetText(text)
	if S.refuseSecretText and Secret.is(text) then
		error("secret text refused")
	end
	self.__s.text = text
end
function FontString:GetText() return self.__s.text end
function FontString:SetFormattedText(format, ...) self.__s.text = string.format(format, ...) end
function FontString:SetTextColor(r, g, b) self.__s.color = { r, g, b } end
function FontString:SetFont(path, size, flags)
	if type(path) ~= "string" or S.badFonts[path] then
		return false
	end
	self.__s.font = { path, size, flags }
	return true
end
function FontString:GetFont()
	local font = self.__s.font
	if font then return font[1], font[2], font[3] end
end
function FontString:GetUnboundedStringWidth()
	local text, font = self.__s.text, self.__s.font
	if not text or not font then return 0 end
	return S.TextWidth(text, font[2])
end
FontString.GetStringWidth = FontString.GetUnboundedStringWidth
function FontString:SetShown(shown) self.__s.shown = not not shown end
function FontString:Show() self.__s.shown = true end
function FontString:Hide() self.__s.shown = false end
function FontString:IsShown() return self.__s.shown end
local FontStringMeta = { __index = FontString }

-- Frames.
local Frame = methods({
	"SetFrameStrata", "EnableMouse", "EnableMouseWheel", "SetClampedToScreen",
	"SetMovable", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
})

local function children(frame)
	return frame.__s.children
end

local function IsVisible(frame)
	local s = frame.__s
	if not s.shown then return false end
	if s.parent then return IsVisible(s.parent) end
	return true
end

local function collect(frame, out)
	out[#out + 1] = frame
	for _, child in ipairs(children(frame)) do
		collect(child, out)
	end
	return out
end

-- Fires OnShow/OnHide on every frame whose visibility changed, as the game does.
local function SetShownState(frame, shown)
	local all = collect(frame, {})
	local before = {}
	for i, f in ipairs(all) do before[i] = IsVisible(f) end
	frame.__s.shown = shown
	for i, f in ipairs(all) do
		local now = IsVisible(f)
		if now ~= before[i] then
			fire(f, now and "OnShow" or "OnHide")
		end
	end
end

function Frame:Show() SetShownState(self, true) end
function Frame:Hide() SetShownState(self, false) end
function Frame:SetShown(shown) SetShownState(self, not not shown) end
function Frame:IsShown() return self.__s.shown end
function Frame:IsVisible() return IsVisible(self) end

function Frame:SetSize(w, h) self.__s.width, self.__s.height = w, h end
function Frame:SetWidth(w) self.__s.width = w end
function Frame:SetHeight(h) self.__s.height = h end
function Frame:GetSize() return self.__s.width, self.__s.height end
function Frame:GetWidth() return self.__s.width end

function Frame:SetPoint(...) table.insert(self.__s.points, { ... }) end
function Frame:SetAllPoints(target) table.insert(self.__s.points, { "ALL", target }) end
function Frame:ClearAllPoints() self.__s.points = {} end

function Frame:SetScale(scale)
	if type(scale) ~= "number" or scale <= 0 then
		error("SetScale: scale must be greater than 0")
	end
	self.__s.scale = scale
end
function Frame:GetScale() return self.__s.scale end
function Frame:GetEffectiveScale()
	local parent = self.__s.parent
	return self.__s.scale * (parent and parent:GetEffectiveScale() or 1)
end
function Frame:SetAlpha(alpha) self.__s.alpha = alpha end
function Frame:GetAlpha() return self.__s.alpha end

function Frame:SetParent(parent)
	local old = self.__s.parent
	if old then
		for i, child in ipairs(children(old)) do
			if child == self then table.remove(children(old), i) break end
		end
	end
	self.__s.parent = parent
	if parent then table.insert(children(parent), self) end
end
function Frame:GetParent() return self.__s.parent end

-- Like the game: an OnKeyDown script turns keyboard capture on.
function Frame:SetScript(script, fn)
	self.__s.scripts[script] = fn
	if fn and (script == "OnKeyDown" or script == "OnKeyUp") then
		self.__s.keyboard = true
	end
end
function Frame:GetScript(script) return self.__s.scripts[script] end
function Frame:EnableKeyboard(enabled) self.__s.keyboard = not not enabled end
function Frame:IsKeyboardEnabled() return self.__s.keyboard end
function Frame:IsMouseOver() return self.__s.mouseOver == true end

function Frame:RegisterEvent(event) self.__s.events[event] = true end
function Frame:UnregisterEvent(event) self.__s.events[event] = nil end

function Frame:CreateTexture()
	local tex = setmetatable({ __s = { shown = true } }, TextureMeta)
	table.insert(self.__s.textures, tex)
	return tex
end
Frame.CreateMaskTexture = Frame.CreateTexture

function Frame:CreateFontString(_, _, template)
	local fs = setmetatable({ __s = { shown = true } }, FontStringMeta)
	local object = template and rawget(_G, template)
	if type(object) == "table" and object.GetFont then
		fs.__s.font = { object:GetFont() }
	end
	table.insert(self.__s.fontStrings, fs)
	return fs
end

-- Buttons.
local Button = methods({ "SetNormalTexture", "SetPushedTexture", "SetDisabledTexture", "SetHighlightTexture" },
	setmetatable({}, { __index = Frame }))
function Button:SetText(text) self.__s.text = text end
function Button:GetText() return self.__s.text end
function Button:SetEnabled(enabled) self.__s.enabled = not not enabled end
function Button:IsEnabled() return self.__s.enabled end
function Button:RegisterForClicks(...) self.__s.clicks = { ... } end

-- Edit boxes.
local EditBox = methods({ "SetAutoFocus", "SetMaxLetters", "SetJustifyH" }, setmetatable({}, { __index = Frame }))
function EditBox:SetNumeric(numeric) self.__s.numeric = numeric end
function EditBox:IsNumeric() return self.__s.numeric end
function EditBox:SetText(text) self.__s.text = text == nil and "" or tostring(text) end
function EditBox:GetText() return self.__s.text end
function EditBox:HasFocus() return self.__s.focus == true end
function EditBox:SetFocus()
	if not self.__s.focus then
		self.__s.focus = true
		fire(self, "OnEditFocusGained")
	end
end
function EditBox:ClearFocus()
	if self.__s.focus then
		self.__s.focus = false
		fire(self, "OnEditFocusLost")
	end
end

-- BackdropTemplate only.
local Backdrop = { "SetBackdrop", "SetBackdropColor" }

local KINDS = {
	Frame = { __index = Frame },
	Button = { __index = Button },
	EditBox = { __index = EditBox },
}

local function NewFrame(kind, name, parent, template)
	local base = KINDS[kind] or error("CreateFrame: unsupported type " .. tostring(kind))
	local index = base.__index
	if template and template:find("BackdropTemplate") then
		index = methods(Backdrop, setmetatable({}, { __index = index }))
	end
	local frame = setmetatable({
		__s = {
			kind = kind, name = name, template = template, shown = true, scale = 1, alpha = 1,
			width = 0, height = 0, points = {}, scripts = {}, events = {},
			children = {}, fontStrings = {}, textures = {}, enabled = true, text = nil,
		},
	}, { __index = index })
	if kind == "EditBox" then frame.__s.text = "" end
	if parent then frame:SetParent(parent) end
	if name then _G[name] = frame end
	return frame
end

function S.CreateFrame(kind, name, parent, template)
	local frame = NewFrame(kind, name, parent, template)
	table.insert(S.frames, frame)
	return frame
end

-- Sends an event to every frame registered for it.
function S.fire(event, ...)
	local targets = {}
	for _, frame in ipairs(S.frames) do
		if frame.__s.events[event] then targets[#targets + 1] = frame end
	end
	for _, frame in ipairs(targets) do
		fire(frame, "OnEvent", event, ...)
	end
end

-- Clicks a button the way a player would (ignored while disabled).
function S.click(button, mouseButton)
	if button.__s.enabled == false then return end
	fire(button, "OnClick", mouseButton or "LeftButton", false)
end

---------------------------------------------------------------------------
-- Globals
---------------------------------------------------------------------------
local function FontObject(path, size)
	return { GetFont = function() return path, size, "" end }
end

S.GAME_FONT = "Fonts\\FRIZQT__.TTF"

S.FOREVER_INTERFACE = 16001
S.RETAIL_INTERFACE = 120107

-- Some real emote globals, with gaps in the numbering.
S.DEFAULT_EMOTE_GLOBALS = {
	[1] = { "AGREE", "/agree" }, [5] = { "BOW", "/bow" }, [9] = { "CHEER", "/cheer" },
	[14] = { "DANCE", "/dance" }, [20] = { "HELLO", "/hello" }, [33] = { "LAUGH", "/laugh" },
	[47] = { "SALUTE", "/salute" }, [58] = { "THANK", "/thank" }, [71] = { "WAVE", "/wave" },
	[90] = { "HUG", "/hug" }, [120] = { "JUMP", "/jump" }, [404] = { "CLAP", "/clap" },
	[1203] = { "ROAR", "/roar" },
}

local function unitEntry(unit) return S.units[unit] end

-- Resets all state and installs the stubbed API into _G.
-- opts.emoteGlobals: { [n] = { token, command } }, or false for none.
function S.install(opts)
	opts = opts or {}
	S.frames = {}
	S.units = {}
	S.cursor = { x = 0, y = 0 }
	S.time = 100
	S.fps = 60
	S.bindings = {}
	S.keysDown = {}
	S.mods = { alt = false, ctrl = false, shift = false }
	S.combat = false
	S.emoteCalls = {}
	S.emoteReturn = nil
	S.emoteError = nil
	S.chatLocked = false
	S.printed = {}
	S.badFonts = {}
	S.savedBindings = 0
	S.settings = { opened = {} }
	S.refuseSecretText = false
	-- Interface number from GetBuildInfo: 16001 (Forever) unless opts.interface or setup changes it.
	S.interface = opts.interface or S.FOREVER_INTERFACE

	_G.CreateFrame = S.CreateFrame
	_G.GetBuildInfo = function()
		return "12.0.0", "00000", "Jan 1 2026", S.interface
	end
	_G.UIParent = NewFrame("Frame", nil, nil)
	_G.UISpecialFrames = {}
	_G.SlashCmdList = {}
	_G.GameFontNormalSmall = FontObject(S.GAME_FONT, 10)
	_G.GameFontHighlightSmall = FontObject(S.GAME_FONT, 10)
	_G.issecretvalue = Secret.is

	_G.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
		table.insert(S.printed, table.concat(parts, " "))
	end
	_G.wipe = function(t)
		for k in pairs(t) do t[k] = nil end
		return t
	end

	_G.GetTime = function() return S.time end
	_G.GetFramerate = function() return S.fps end
	_G.GetCursorPosition = function() return S.cursor.x, S.cursor.y end
	_G.InCombatLockdown = function() return S.combat end
	_G.IsKeyDown = function(key) return S.keysDown[key] == true end
	_G.IsAltKeyDown = function() return S.mods.alt end
	_G.IsControlKeyDown = function() return S.mods.ctrl end
	_G.IsShiftKeyDown = function() return S.mods.shift end

	-- Units: S.units[unit] = { exists = (default true), player = bool, name = first, last = last }.
	_G.UnitExists = function(unit)
		local u = unitEntry(unit)
		if not u then return false end
		if u.exists == nil then return true end
		return u.exists
	end
	_G.UnitIsPlayer = function(unit)
		local u = unitEntry(unit)
		if not u then return false end
		return u.player
	end
	_G.UnitName = function(unit)
		local u = unitEntry(unit)
		if u then return u.name, u.last end
	end

	-- Emotes: every call is recorded with its argument count.
	local function Recorder(fnName)
		return function(...)
			local token, target = ...
			table.insert(S.emoteCalls, { fn = fnName, n = select("#", ...), token = token, target = target })
			if S.emoteError then error(S.emoteError) end
			return S.emoteReturn
		end
	end
	_G.DoEmote = Recorder("DoEmote")
	_G.C_ChatInfo = {
		PerformEmote = Recorder("PerformEmote"),
		InChatMessagingLockdown = function() return S.chatLocked end,
	}

	-- Bindings: S.bindings[key] = action.
	_G.GetBindingKey = function(action)
		local keys = {}
		for key, bound in pairs(S.bindings) do
			if bound == action then keys[#keys + 1] = key end
		end
		table.sort(keys)
		return unpack(keys)
	end
	_G.GetBindingAction = function(key) return S.bindings[key] or "" end
	_G.GetBindingText = function(key) return key end
	_G.SetBinding = function(key, action)
		S.bindings[key] = action
		return true
	end
	_G.SaveBindings = function() S.savedBindings = S.savedBindings + 1 end
	_G.GetCurrentBindingSet = function() return 1 end

	-- Options window.
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(page, name)
			S.settings.page, S.settings.name = page, name
			S.settings.category = { GetID = function() return 77 end }
			return S.settings.category
		end,
		RegisterAddOnCategory = function(category) S.settings.registered = category end,
		OpenToCategory = function(id)
			if S.settings.openFails then error("blocked") end
			table.insert(S.settings.opened, id)
			S.settings.page:Show()
		end,
	}

	local emotes = opts.emoteGlobals
	if emotes == nil then emotes = S.DEFAULT_EMOTE_GLOBALS end
	if emotes then
		for n, pair in pairs(emotes) do
			_G["EMOTE" .. n .. "_TOKEN"] = pair[1]
			_G["EMOTE" .. n .. "_CMD1"] = pair[2]
		end
	end
end

S.Secret = Secret

return S
