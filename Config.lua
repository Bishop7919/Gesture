-- Gesture: Config.lua
-- Settings page (Options > AddOns > Gesture), in three columns: General,
-- Wheel (slice order) and Emotes (searchable, click to add). Falls back to a
-- standalone window if the Options page can't be registered.

local _, ns = ...

local max, min, floor = math.max, math.min, math.floor

local ROWS = 16
local ROW_HEIGHT = 20
local LIST_WIDTH = 210
local GENERAL_X, WHEEL_X, EMOTES_X = 16, 246, 486
local TOP_Y = -64

local CONTENT_WIDTH, CONTENT_HEIGHT = 714, 470
local content              -- holds every setting
local category             -- the registered Options page
local wheelRows, emoteRows = {}, {}
local updaters = {}        -- redraw each dropdown's shown value
local inputs = {}          -- { box, getter } pairs
local search, countText, pageText, bindButton
local offset = 0           -- emote list scroll
local filtered = {}        -- emotes matching the search
local capturing = false    -- waiting for a key press
local pendingKey           -- conflicting key awaiting a second press
local bindHint

---------------------------------------------------------------------------
-- Editing the wheel
---------------------------------------------------------------------------
local Refresh   -- defined below

local function PositionOf(token)
	for i, t in ipairs(ns.db.emotes) do
		if t == token then return i end
	end
end

local function Add(token)
	local list = ns.db.emotes
	if #list < ns.MAX_SLICES and not PositionOf(token) then
		list[#list + 1] = token
		Refresh()
	end
end

local function Remove(i)
	if #ns.db.emotes > ns.MIN_SLICES then
		table.remove(ns.db.emotes, i)
		Refresh()
	end
end

-- direction: -1 up, +1 down.
local function Move(i, direction)
	local list, j = ns.db.emotes, i + direction
	if list[j] then
		list[i], list[j] = list[j], list[i]
		Refresh()
	end
end

---------------------------------------------------------------------------
-- Dropdown items: { text, value, font (optional font path) }
---------------------------------------------------------------------------
local function AimItems()
	return {
		{ text = "Target first", value = false },
		{ text = "Mouseover first", value = true },
	}
end

local function FontItems()
	local items = {}
	for _, font in ipairs(ns.FontList()) do
		items[#items + 1] = { text = font.name, value = font.name, font = font.path }
	end
	return items
end

local function OutlineItems()
	local items = {}
	for _, outline in ipairs(ns.OUTLINES) do
		items[#items + 1] = { text = outline.name, value = outline.flags }
	end
	return items
end

---------------------------------------------------------------------------
-- Wheel key: uses the game's bindings, so it matches Options > Keybindings.
---------------------------------------------------------------------------
local MODIFIER_KEYS = {
	LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
	LALT = true, RALT = true, LMETA = true, RMETA = true,
}
local MOUSE_BUTTONS = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function KeyLabel(key)
	return GetBindingText and GetBindingText(key) or key
end

local function KeyText()
	local key = GetBindingKey("GESTURE_WHEEL")
	return key and KeyLabel(key) or "Not set"
end

-- The key's other action, or nil if free or already ours.
local function ConflictName(key)
	local action = GetBindingAction(key)
	if not action or action == "" or action == "GESTURE_WHEEL" then return nil end
	return _G["BINDING_NAME_" .. action] or action
end

local function StopCapture()
	capturing = false
	pendingKey = nil
	if bindButton then bindButton:EnableKeyboard(false) end
end

-- Binds key (nil clears) and saves.
local function SetWheelKey(key)
	StopCapture()
	if InCombatLockdown() then
		print("|cffffd100Gesture:|r can't change keys during combat.")
		Refresh()
		return
	end
	local ok, problem = pcall(function()
		for _, old in ipairs({ GetBindingKey("GESTURE_WHEEL") }) do
			SetBinding(old)
		end
		if key then
			SetBinding(key, "GESTURE_WHEEL")
		end
		SaveBindings(GetCurrentBindingSet())
	end)
	if not ok then
		print("|cffffd100Gesture:|r couldn't set the key: " .. tostring(problem))
	end
	Refresh()
end

-- A conflicting key must be pressed twice in a row to confirm.
local function OnCapturedKey(key)
	if ConflictName(key) and pendingKey ~= key then
		pendingKey = key
		Refresh()
		return
	end
	SetWheelKey(key)
end

-- "ALT-CTRL-SHIFT-<key>", in the game's order.
local function WithModifiers(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
		.. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

---------------------------------------------------------------------------
-- Redraw from saved settings
---------------------------------------------------------------------------
Refresh = function()
	if not content or not content:IsVisible() then return end
	local list = ns.db.emotes

	-- General column.
	if not capturing then
		bindButton:SetText(KeyText())
		bindHint:SetText("Click, then press a key. Right-click clears.")
	elseif pendingKey then
		bindButton:SetText("Press " .. KeyLabel(pendingKey) .. " again")
		bindHint:SetText("|cffff6060" .. KeyLabel(pendingKey) .. " is used for: " .. ConflictName(pendingKey)
			.. ".|r Press it again to replace, another key to try that, or Escape to cancel.")
	else
		bindButton:SetText("Press a key...")
		bindHint:SetText("Escape cancels.")
	end
	for _, update in ipairs(updaters) do
		update()
	end
	for _, input in ipairs(inputs) do
		if not input[1]:HasFocus() then                 -- don't overwrite while typing
			input[1]:SetText(tostring(input[2]()))
		end
	end

	-- Wheel column.
	countText:SetFormattedText("Your wheel (%d/%d)", #list, ns.MAX_SLICES)
	for i, row in ipairs(wheelRows) do
		local token = list[i]
		if token then
			row.text:SetText(i .. ". " .. ns.EmoteName(token))
			row.up:SetEnabled(i > 1)
			row.down:SetEnabled(i < #list)
			row.remove:SetEnabled(#list > ns.MIN_SLICES)
			row:Show()
		else
			row:Hide()
		end
	end

	-- Emotes column.
	wipe(filtered)
	local query = search:GetText():lower()
	for _, entry in ipairs(ns.emotes or {}) do
		if query == "" or entry.name:lower():find(query, 1, true)
			or entry.token:lower():find(query, 1, true) then
			filtered[#filtered + 1] = entry
		end
	end
	offset = max(0, min(offset, #filtered - ROWS))

	local full = #list >= ns.MAX_SLICES
	for i, row in ipairs(emoteRows) do
		local entry = filtered[offset + i]
		if entry then
			local used = PositionOf(entry.token) ~= nil
			row.token = entry.token
			row.text:SetText(entry.name .. (used and "  (on wheel)" or ""))
			if used or full then
				row.text:SetTextColor(0.5, 0.5, 0.5)
			else
				row.text:SetTextColor(1, 0.82, 0)
			end
			row:SetEnabled(not used and not full)
			row:Show()
		else
			row.token = nil
			row:Hide()
		end
	end

	if #filtered == 0 then
		pageText:SetText("No matches")
	else
		pageText:SetFormattedText("%d-%d of %d  (scroll for more)",
			offset + 1, min(offset + ROWS, #filtered), #filtered)
	end
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

-- Button using a built-in texture set (path .. "-Up"/"-Down"/"-Disabled").
local function IconButton(parent, path, size, onClick, hasDisabled)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b:SetNormalTexture(path .. "-Up")
	b:SetPushedTexture(path .. "-Down")
	if hasDisabled then
		b:SetDisabledTexture(path .. "-Disabled")
	end
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	b:SetScript("OnClick", onClick)
	return b
end

local function Text(parent, template, point, x, y, text)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs:SetPoint(point, x, y)
	if text then fs:SetText(text) end
	return fs
end

local function SmallButton(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function DefaultFontPath()
	return GameFontHighlightSmall and GameFontHighlightSmall:GetFont() or "Fonts\\FRIZQT__.TTF"
end

-- Sets the font, falling back to the default if path fails.
local function ShowInFont(fontString, path, size)
	if not (path and fontString:SetFont(path, size, "")) then
		fontString:SetFont(DefaultFontPath(), size, "")
	end
end

-- Numeric box, clamped to low..high on Enter or focus loss; Escape reverts.
local function NumberBox(x, y, labelText, low, high, suffix, get, set)
	Text(content, "GameFontHighlightSmall", "TOPLEFT", x, y, labelText)
	local box = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
	box:SetSize(44, 20)
	box:SetPoint("TOPLEFT", x + 6, y - 14)        -- template border sits outside
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(3)
	box:SetJustifyH("CENTER")
	local function Commit(self)
		local number = tonumber(self:GetText())
		if number then
			set(max(low, min(high, floor(number))))
		end
		self:SetText(tostring(get()))
	end
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)   -- triggers Commit
	box:SetScript("OnEditFocusLost", Commit)
	box:SetScript("OnEscapePressed", function(self)
		self:SetText(tostring(get()))
		self:ClearFocus()
	end)
	local after = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	after:SetPoint("LEFT", box, "RIGHT", 6, 0)
	after:SetText(suffix .. "(" .. low .. "-" .. high .. ")")
	inputs[#inputs + 1] = { box, get }
end

-- Own dropdowns (Blizzard's menu rows are pooled; don't restyle them).
-- One open at a time; a click elsewhere closes it.
local MAX_VISIBLE = 12        -- longer lists scroll
local ITEM_HEIGHT = 20
local DROPDOWN_WIDTH = 200
local openList

local closer = CreateFrame("Frame")
pcall(closer.RegisterEvent, closer, "GLOBAL_MOUSE_DOWN")
closer:SetScript("OnEvent", function()
	if openList and not openList:IsMouseOver() and not openList.owner:IsMouseOver() then
		openList:Hide()
	end
end)

-- isCurrent(item): is it saved; onSelect(item): save it; missing(): text if none matches.
local function Dropdown(x, y, labelText, getItems, isCurrent, onSelect, missing)
	Text(content, "GameFontHighlightSmall", "TOPLEFT", x, y, labelText)

	local button = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	button:SetSize(DROPDOWN_WIDTH, 22)
	button:SetPoint("TOPLEFT", x, y - 14)
	local arrow = button:CreateTexture(nil, "OVERLAY")
	arrow:SetSize(16, 16)
	arrow:SetPoint("RIGHT", -6, 0)
	arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	local shown = button:CreateFontString(nil, "OVERLAY")
	shown:SetPoint("LEFT", 10, 0)
	shown:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
	shown:SetJustifyH("LEFT")
	shown:SetWordWrap(false)
	ShowInFont(shown, nil, 12)
	shown:SetTextColor(1, 1, 1)

	local list = CreateFrame("Frame", nil, content, "BackdropTemplate")
	list:SetFrameStrata("FULLSCREEN_DIALOG")
	list:SetClampedToScreen(true)
	list:SetWidth(DROPDOWN_WIDTH)
	list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, 2)
	list:SetBackdrop({
		bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	list:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
	list:EnableMouse(true)
	list:EnableMouseWheel(true)
	list:Hide()
	list.owner, list.rows, list.offset, list.items = button, {}, 0, {}

	local more = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	more:SetPoint("BOTTOMRIGHT", -10, 6)

	local function Draw()
		local items, visible = list.items, min(#list.items, MAX_VISIBLE)
		for i = 1, visible do
			local row = list.rows[i]
			if not row then
				row = CreateFrame("Button", nil, list)
				row:SetSize(DROPDOWN_WIDTH - 16, ITEM_HEIGHT)
				row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * ITEM_HEIGHT)
				row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
				row.check = row:CreateTexture(nil, "OVERLAY")
				row.check:SetSize(14, 14)
				row.check:SetPoint("LEFT", 0, 0)
				row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
				row.text = row:CreateFontString(nil, "OVERLAY")
				row.text:SetPoint("LEFT", 18, 0)
				row.text:SetPoint("RIGHT", -2, 0)
				row.text:SetJustifyH("LEFT")
				row.text:SetWordWrap(false)
				row:SetScript("OnClick", function(self)
					onSelect(self.item)
					list:Hide()
					Refresh()
				end)
				list.rows[i] = row
			end
			local item = items[list.offset + i]
			row.item = item
			ShowInFont(row.text, item.font, 13)    -- font names in their own font
			row.text:SetText(item.text)
			row.text:SetTextColor(1, 1, 1)
			row.check:SetShown(isCurrent(item))
			row:Show()
		end
		for i = visible + 1, #list.rows do
			list.rows[i]:Hide()
		end
		list:SetHeight(visible * ITEM_HEIGHT + 16)
		if #items > MAX_VISIBLE then
			more:SetFormattedText("%d-%d of %d", list.offset + 1, list.offset + visible, #items)
		else
			more:SetText("")
		end
	end

	list:SetScript("OnMouseWheel", function(_, delta)
		list.offset = max(0, min(#list.items - MAX_VISIBLE, list.offset - delta))
		Draw()
	end)
	list:SetScript("OnHide", function()
		if openList == list then openList = nil end
	end)

	button:SetScript("OnClick", function()
		if list:IsShown() then
			list:Hide()
			return
		end
		if openList then openList:Hide() end
		list.items = getItems()
		-- Scroll the current choice into view.
		local current = 1
		for i, item in ipairs(list.items) do
			if isCurrent(item) then current = i end
		end
		list.offset = max(0, min(#list.items - MAX_VISIBLE, current - floor(MAX_VISIBLE / 2)))
		Draw()
		list:Show()
		openList = list
	end)

	updaters[#updaters + 1] = function()
		for _, item in ipairs(getItems()) do
			if isCurrent(item) then
				ShowInFont(shown, item.font, 12)
				shown:SetText(item.text)
				return
			end
		end
		ShowInFont(shown, nil, 12)
		shown:SetText(missing and missing() or "")
	end
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
local function Build(parent)
	content = CreateFrame("Frame", nil, parent)
	content:SetSize(CONTENT_WIDTH, CONTENT_HEIGHT)
	content:SetScript("OnShow", function() Refresh() end)
	content:SetScript("OnHide", StopCapture)
	-- Track changes made in Options > Keybindings.
	content:RegisterEvent("UPDATE_BINDINGS")
	content:SetScript("OnEvent", function() Refresh() end)

	-- General column --------------------------------------------------------
	local x = GENERAL_X
	Text(content, "GameFontNormal", "TOPLEFT", x, -36, "General")

	Text(content, "GameFontHighlightSmall", "TOPLEFT", x, -60, "Wheel key (hold to open)")
	bindButton = SmallButton(content, "", 200, nil)
	bindButton:SetPoint("TOPLEFT", x, -74)
	bindButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	bindButton:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			SetWheelKey(nil)
		elseif not capturing then
			capturing = true
			self:EnableKeyboard(true)
			Refresh()
		end
	end)
	bindButton:SetScript("OnKeyDown", function(_, key)
		if not capturing or MODIFIER_KEYS[key] then return end
		if key == "ESCAPE" then
			StopCapture()
			Refresh()
		else
			OnCapturedKey(WithModifiers(key))
		end
	end)
	-- OnKeyDown enables keyboard capture, which would swallow every key; enable only while capturing.
	bindButton:EnableKeyboard(false)
	bindButton:SetScript("OnMouseDown", function(_, button)
		if capturing and MOUSE_BUTTONS[button] then
			OnCapturedKey(WithModifiers(MOUSE_BUTTONS[button]))
		end
	end)
	bindHint = Text(content, "GameFontDisableSmall", "TOPLEFT", x, -100)
	bindHint:SetWidth(210)
	bindHint:SetJustifyH("LEFT")
	bindHint:SetMaxLines(3)

	Dropdown(x, -136, "Aim priority (target and mouseover)", AimItems,
		function(item) return item.value == ns.db.preferMouseover end,
		function(item) ns.db.preferMouseover = item.value end)

	NumberBox(x, -184, "Wheel size", floor(ns.MIN_SCALE * 100), floor(ns.MAX_SCALE * 100), "%  ",
		function() return floor(ns.db.scale * 100 + 0.5) end,
		function(percent) ns.db.scale = percent / 100 end)

	Text(content, "GameFontNormal", "TOPLEFT", x, -232, "Text")

	Dropdown(x, -256, "Font", FontItems,
		function(item) return item.value == ns.db.font.face end,
		function(item) ns.db.font.face = item.value end,
		function() return ns.db.font.face .. " (not found)" end)

	NumberBox(x, -304, "Slice text size", ns.SLICE_TEXT_MIN, ns.SLICE_TEXT_MAX, "",
		function() return ns.db.font.sliceSize end,
		function(size) ns.db.font.sliceSize = size end)

	NumberBox(x, -352, "Centre text size", ns.CENTRE_TEXT_MIN, ns.CENTRE_TEXT_MAX, "",
		function() return ns.db.font.centreSize end,
		function(size) ns.db.font.centreSize = size end)

	Dropdown(x, -400, "Outline", OutlineItems,
		function(item) return item.value == ns.db.font.outline end,
		function(item) ns.db.font.outline = item.value end)

	local reset = SmallButton(content, "Reset to defaults", 200, function()
		ns.ResetToDefaults()
		Refresh()
	end)
	reset:SetPoint("TOPLEFT", x, -446)

	-- Wheel column ----------------------------------------------------------
	countText = Text(content, "GameFontNormal", "TOPLEFT", WHEEL_X, -36)
	Text(content, "GameFontDisableSmall", "TOPLEFT", WHEEL_X, -50, "Slice 1 is at the top; clockwise.")

	for i = 1, ROWS do
		local row = CreateFrame("Frame", nil, content)
		row:SetSize(LIST_WIDTH, ROW_HEIGHT)
		row:SetPoint("TOPLEFT", WHEEL_X, TOP_Y - (i - 1) * ROW_HEIGHT)
		row.text = Text(row, "GameFontHighlightSmall", "LEFT", 4, 0)

		row.up = IconButton(row, "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton", 20,
			function() Move(i, -1) end, true)
		row.up:SetPoint("RIGHT", -40, 0)
		row.down = IconButton(row, "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton", 20,
			function() Move(i, 1) end, true)
		row.down:SetPoint("RIGHT", -20, 0)
		row.remove = IconButton(row, "Interface\\Buttons\\UI-MinusButton", 14,
			function() Remove(i) end, false)
		row.remove:SetPoint("RIGHT", -2, 0)

		wheelRows[i] = row
	end

	-- Emotes column ---------------------------------------------------------
	Text(content, "GameFontNormal", "TOPLEFT", EMOTES_X, -36, "All emotes (click to add)")

	search = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
	search:SetSize(LIST_WIDTH - 10, 20)
	search:SetPoint("TOPLEFT", EMOTES_X + 6, -48)
	search:SetAutoFocus(false)
	local hint = Text(search, "GameFontDisableSmall", "LEFT", 2, 0, "Search...")
	search:SetScript("OnTextChanged", function(self)
		hint:SetShown(self:GetText() == "")
		offset = 0
		Refresh()
	end)
	search:SetScript("OnEscapePressed", search.ClearFocus)
	search:SetScript("OnEnterPressed", search.ClearFocus)

	-- Mouse-wheel scrolling for the emote list.
	local listArea = CreateFrame("Frame", nil, content)
	listArea:SetPoint("TOPLEFT", EMOTES_X, TOP_Y - 8)
	listArea:SetSize(LIST_WIDTH, ROWS * ROW_HEIGHT)
	listArea:EnableMouseWheel(true)
	listArea:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta * 3
		Refresh()
	end)

	for i = 1, ROWS do
		local row = CreateFrame("Button", nil, listArea)
		row:SetSize(LIST_WIDTH, ROW_HEIGHT)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.text = Text(row, "GameFontNormalSmall", "LEFT", 6, 0)
		row:SetScript("OnClick", function(self)
			if self.token then Add(self.token) end
		end)
		emoteRows[i] = row
	end

	pageText = Text(content, "GameFontDisableSmall", "TOPLEFT", EMOTES_X + 4, TOP_Y - 14 - ROWS * ROW_HEIGHT)

	Text(content, "GameFontDisableSmall", "TOPLEFT", WHEEL_X, TOP_Y - 30 - ROWS * ROW_HEIGHT,
		"Changes apply the next time you open the wheel.")
end

---------------------------------------------------------------------------
-- Options page and fallback window
---------------------------------------------------------------------------

-- Shrinks (never enlarges) the content to fit the page.
local function FitToPage(page)
	local width, height = page:GetSize()
	if not width or width <= 0 then return end
	local scale = min(1, (width - 20) / CONTENT_WIDTH, (height - 50) / CONTENT_HEIGHT)
	content:SetScale(scale)
	content:ClearAllPoints()
	content:SetPoint("TOPLEFT", page, "TOPLEFT", 10 / scale, -40 / scale)   -- offsets scale too
end

-- Called at login; on failure, /gesture uses the fallback window.
function ns.InitConfig()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
	pcall(function()
		local page = CreateFrame("Frame")
		page:Hide()                                    -- shown by the Options window
		local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOPLEFT", 16, -14)
		title:SetText("Gesture Options")
		Build(page)
		page:SetScript("OnShow", function(self) FitToPage(self); Refresh() end)
		page:SetScript("OnSizeChanged", FitToPage)
		category = Settings.RegisterCanvasLayoutCategory(page, "Gesture")
		Settings.RegisterAddOnCategory(category)
	end)
end

local fallbackWindow
local function ToggleFallbackWindow()
	if not fallbackWindow then
		fallbackWindow = CreateFrame("Frame", "GestureConfigFrame", UIParent, "BasicFrameTemplateWithInset")
		fallbackWindow:SetSize(CONTENT_WIDTH, CONTENT_HEIGHT + 10)
		fallbackWindow:SetPoint("CENTER")
		fallbackWindow:SetFrameStrata("DIALOG")
		fallbackWindow:SetMovable(true)
		fallbackWindow:EnableMouse(true)
		fallbackWindow:RegisterForDrag("LeftButton")
		fallbackWindow:SetScript("OnDragStart", fallbackWindow.StartMoving)
		fallbackWindow:SetScript("OnDragStop", fallbackWindow.StopMovingOrSizing)
		fallbackWindow:Hide()
		table.insert(UISpecialFrames, "GestureConfigFrame")   -- Escape closes it
		local title = fallbackWindow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		title:SetPoint("TOP", 0, -5)
		title:SetText("Gesture")
		if not content then Build(fallbackWindow) end
		content:SetParent(fallbackWindow)
		content:ClearAllPoints()
		content:SetPoint("TOPLEFT", 0, 0)
	end
	fallbackWindow:SetShown(not fallbackWindow:IsShown())
end

function ns.ToggleConfig()
	if category then
		local ok = pcall(Settings.OpenToCategory, category:GetID())
		if ok then return end
		if InCombatLockdown() then
			print("|cffffd100Gesture:|r the Options window can't open during combat.")
			return
		end
	end
	ToggleFallbackWindow()
end
