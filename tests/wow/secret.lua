-- Fake Midnight secret value: errors on comparison, length, indexing,
-- concatenation, arithmetic and tostring. Plain Lua can't make `if v then`
-- error, so tests are built so that testing a secret directly gives a wrong result.

local Secret = {}

local known = setmetatable({}, { __mode = "k" })

local function refuse()
	error("attempt to use a secret value", 2)
end

local meta = {
	__index = refuse, __newindex = refuse, __len = refuse, __concat = refuse,
	__eq = refuse, __lt = refuse, __le = refuse, __call = refuse,
	__add = refuse, __sub = refuse, __mul = refuse, __div = refuse,
	__mod = refuse, __pow = refuse, __unm = refuse, __tostring = refuse,
	__metatable = false,
}

-- Userdata where available: Lua 5.1 ignores __len on tables.
local template = newproxy and newproxy(true)
if template then
	local m = getmetatable(template)
	for key, fn in pairs(meta) do m[key] = fn end
end

function Secret.new()
	local value = template and newproxy(template) or setmetatable({}, meta)
	known[value] = true
	return value
end

-- Stand-in for the game's issecretvalue.
function Secret.is(value)
	local kind = type(value)
	return (kind == "table" or kind == "userdata") and known[value] == true
end

return Secret
