-- Icons beside scaled signs (UI/Icons AutoSwap, UI/IconFit): never on the letters, never outside the sign.
-- Runs the real Icons module on fake labels that behave like Roblox: spaces at the ends of a scaled line
-- don't count, UIPadding moves the images too.
-- Run from the repo root with Lune: `lune run tests/icon_fit_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local LETTER = 0.55 -- width of a letter per line height
local function width(text: string): number
	return utf8.len(text) :: number * LETTER
end

local env: any = setmetatable({}, { __index = getfenv() })
for _, k in { "Color3", "Vector2", "UDim2", "UDim", "Enum" } do
	env[k] = (roblox :: any)[k]
end
local E = env.Enum

-- fake instances ---------------------------------------------------
local new
local methods = {}
function methods.FindFirstChildOfClass(self, class)
	for _, c in self._children do
		if c.ClassName == class then
			return c
		end
	end
	return nil
end
function methods.FindFirstAncestorWhichIsA(self, class)
	return self.Parent
end
function methods.GetChildren(self)
	return table.clone(self._children)
end
function methods.GetDescendants(self)
	return table.clone(self._children)
end
function methods.IsA(self, class)
	return class == self.ClassName or (class == "GuiObject" and (self.ClassName == "TextLabel" or self.ClassName == "ImageLabel"))
end
function methods.GetPropertyChangedSignal(self, prop)
	return { Connect = function(_, fn)
		self._signals[prop] = self._signals[prop] or {}
		table.insert(self._signals[prop], fn)
	end }
end
function methods.Destroy(self)
	self.Parent = nil
end

-- content box of a label: x, y, w, h
local function box(l)
	local w, h = l.AbsoluteSize.X, l.AbsoluteSize.Y
	local p = l:FindFirstChildOfClass("UIPadding")
	if not p then
		return 0, 0, w, h
	end
	local a, b = p.PaddingLeft.Scale * w + p.PaddingLeft.Offset, p.PaddingRight.Scale * w + p.PaddingRight.Offset
	local c, d = p.PaddingTop.Scale * h + p.PaddingTop.Offset, p.PaddingBottom.Scale * h + p.PaddingBottom.Offset
	return a, c, w - a - b, h - c - d
end

local function bounds(l)
	local _, _, w, h = box(l)
	local text = string.gsub(string.gsub(l.Text, utf8.char(0x2003), " "), "^%s*(.-)%s*$", "%1")
	if text == "" then
		return env.Vector2.new(0, 0)
	end
	local size = math.floor(math.min(100, h, w / width(text)))
	return env.Vector2.new(size * width(text), size)
end

function new(class)
	local raw = { ClassName = class, _children = {}, _signals = {} }
	local props: any = { Name = class }
	if class == "UIPadding" then
		for _, k in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
			props[k] = env.UDim.new(0, 0)
		end
	end
	return setmetatable(raw, {
		__index = function(self, k)
			if k == "TextBounds" then
				return bounds(self)
			end
			return if methods[k] then methods[k] else props[k]
		end,
		__newindex = function(self, k, v)
			if k == "Parent" then
				local old = props.Parent
				if old then
					table.remove(old._children, table.find(old._children, self) :: number)
				end
				props.Parent = v
				if v then
					table.insert(v._children, self)
				end
				return
			end
			local same = props[k] == v
			props[k] = v
			if not same then
				for _, fn in raw._signals[k] or {} do
					fn()
				end
			end
		end,
	})
end
env.Instance = { new = new }

local theme = setmetatable({}, { __index = function()
	return env.Color3.new(1, 1, 1)
end })
local assets = setmetatable({}, { __index = function()
	return 1
end, __iter = function()
	return next, { Crate = 1 }
end })
local shared = { WaitForChild = function()
	return "IconAssets"
end }
env.game = { GetService = function(_, name)
	if name == "TextService" then
		return { GetTextSize = function(_, text, size)
			return env.Vector2.new(size * width(text), size)
		end }
	elseif name == "ReplicatedStorage" then
		return { WaitForChild = function()
			return shared
		end }
	end
	return { LocalPlayer = { FindFirstChildOfClass = function() end } }
end }
env.script = { Parent = { Theme = "Theme", IconFit = "IconFit" } }
env.require = function(what)
	if what == "Theme" then
		return theme
	elseif what == "IconAssets" then
		return assets
	end
	return luau.load(fs.readFile("src/client/UI/IconFit.luau"), { debugName = "IconFit" })()
end
local Icons = luau.load(fs.readFile("src/client/UI/Icons.luau"), { debugName = "Icons", environment = env })()

-- a sign -----------------------------------------------------------
local function sign(text: string, w: number, h: number, pad: number?, align: any?, inside: boolean?)
	local l = new("TextLabel")
	l.AbsoluteSize = env.Vector2.new(w, h)
	l.TextScaled, l.RichText, l.TextTransparency, l.ZIndex = true, false, 0, 1
	l.TextXAlignment, l.TextYAlignment = align or E.TextXAlignment.Center, E.TextYAlignment.Center
	l.Font = E.Font.FredokaOne
	l.TextSize, l.LineHeight = 14, 1
	l.Text = text
	if pad then
		local p = new("UIPadding")
		p.PaddingLeft, p.PaddingRight = env.UDim.new(pad, 0), env.UDim.new(pad, 0)
		p.PaddingTop, p.PaddingBottom = env.UDim.new(0.08, 0), env.UDim.new(0.08, 0)
		p.Parent = l
	end
	if inside then
		new("ImageLabel").Parent = l
	end
	local root = new("SurfaceGui")
	root.DescendantAdded = { Connect = function() end }
	l.Parent = root
	Icons.AutoSwap(root)
	-- TextBounds changed: Roblox fires it after the text and the padding settle
	for _ = 1, 3 do
		for _, fn in l._signals.TextBounds do
			fn()
		end
	end
	return l
end

local function icons(l)
	local out = {}
	for _, c in l._children do
		if c.ClassName == "ImageLabel" and c.Size then
			table.insert(out, c)
		end
	end
	return out
end

local function clear(l, name: string, count: number)
	local x, _, w = box(l)
	local tb = bounds(l)
	local align = if l.TextXAlignment == E.TextXAlignment.Left then 0 elseif l.TextXAlignment == E.TextXAlignment.Right then 1 else 0.5
	local left = x + (w - tb.X) * align
	local list = icons(l)
	check(#list == count, name .. ": " .. #list .. " icons, expected " .. count)
	for _, img in list do
		local c, half = x + img.Position.X.Offset, img.Size.X.Offset / 2
		check(tb.X == 0 or c + half <= left + 0.5 or c - half >= left + tb.X - 0.5, name .. ": an icon covers letters")
		check(c - half >= -1 and c + half <= l.AbsoluteSize.X + 1, name .. ": an icon sticks out of the sign")
	end
end

clear(sign("📦 CRATE MEGA STORE", 1064, 168, 0.04), "marquee", 1)
clear(sign("☁️ SKY HIGHWAY ☁️", 480, 62), "race arch", 2)
clear(sign("📦 CRATE MEGA STORE", 520, 100, 0.04), "narrow sign", 1)
clear(sign("🔒 LOCKED", 300, 40, nil, E.TextXAlignment.Left), "left", 1)
clear(sign("🔒 LOCKED", 300, 40, nil, E.TextXAlignment.Right), "right", 1)
clear(sign("🎁", 80, 60, 0.1), "lone icon", 1)

-- texts that read better on two lines, or have something else inside, keep the emoji
local tall = sign("📦 CRATE MEGA STORE", 200, 200)
check(tall.Text == "📦 CRATE MEGA STORE" and #icons(tall) == 0, "tall sign keeps the emoji")
local two = sign("👑 VIP STAGE\n5 slots", 400, 100)
check(two.Text == "👑 VIP STAGE\n5 slots" and #icons(two) == 0, "two lines keep the emoji")
check(sign("🎁 GIFT", 300, 40, nil, nil, true).Text == "🎁 GIFT", "a label with things inside keeps the emoji")

-- the text changes: the padding goes back to the label's own
local l = sign("📦 CRATE", 600, 60, 0.05)
l.Text = "CLOSED"
local p = l:FindFirstChildOfClass("UIPadding")
check(p.PaddingLeft.Offset == 0 and p.PaddingLeft.Scale > 0.04, "own padding is restored")
l = sign("📦 CRATE", 600, 60)
l.Text = "CLOSED"
check(l:FindFirstChildOfClass("UIPadding") == nil and l.Text == "CLOSED", "our padding is removed")
l.Text = "📦 OPEN"
clear(l, "text changed back", 1)

print(if failed == 0 then "icon_fit_test OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
