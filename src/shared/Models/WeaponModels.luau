--!nonstrict
-- WeaponModels: PartSpec tables for the influencer weapons (contract: docs/weapons.md section 3).
-- Pure Luau: no Roblox globals, no requires. Build with ModelSpec.Build.
-- Hand space: origin = centre of the grip in the right hand, -Z = forward, +Y = up, studs.
local WeaponModels = {}

local rad, deg = math.rad, math.deg
local sin, cos, pi = math.sin, math.cos, math.pi

---------------------------------------------------------------------------
-- Matrix helpers (row-major 3x3, Rx*Ry*Rz like CFrame.Angles)
---------------------------------------------------------------------------
local function rot(rx, ry, rz)
	local a, b, c = rad(rx), rad(ry), rad(rz)
	local ca, sa, cb, sb, cc, sc = cos(a), sin(a), cos(b), sin(b), cos(c), sin(c)
	return {
		cb * cc, -cb * sc, sb,
		ca * sc + sa * sb * cc, ca * cc - sa * sb * sc, -sa * cb,
		sa * sc - ca * sb * cc, sa * cc + ca * sb * sc, ca * cb,
	}
end

local function mul(a, b)
	local o = {}
	for i = 0, 2 do
		for j = 1, 3 do
			o[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j]
		end
	end
	return o
end

local function apply(m, x, y, z)
	return m[1] * x + m[2] * y + m[3] * z, m[4] * x + m[5] * y + m[6] * z, m[7] * x + m[8] * y + m[9] * z
end

local function euler(m)
	local sb = math.clamp(m[3], -1, 1)
	if math.abs(sb) > 0.99999 then -- gimbal lock: put everything in rx
		return deg(math.atan2(m[8], m[5])), deg(math.asin(sb)), 0
	end
	return deg(math.atan2(-m[6], m[9])), deg(math.asin(sb)), deg(math.atan2(-m[2], m[1]))
end

local function round(v)
	local r = math.floor(v * 1000 + 0.5) / 1000
	return if r == 0 then 0 else r
end

---------------------------------------------------------------------------
-- Builder: every shape goes through the current transform (B:at)
---------------------------------------------------------------------------
local B = {}
B.__index = B

local function newBuilder(id, title)
	return setmetatable({ id = id, title = title, parts = {}, m = rot(0, 0, 0), o = { 0, 0, 0 } }, B)
end

-- o = { r = {rx,ry,rz}?, m = material?, g = group?, t = transparency?, light = {}? }
function B:add(shape, n, size, p, c, o)
	o = o or {}
	local r = o.r or { 0, 0, 0 }
	local x, y, z = apply(self.m, p[1], p[2], p[3])
	local rx, ry, rz = euler(mul(self.m, rot(r[1], r[2], r[3])))
	table.insert(self.parts, {
		n = n, s = shape,
		size = { round(size[1]), round(size[2]), round(size[3]) },
		p = { round(x + self.o[1]), round(y + self.o[2]), round(z + self.o[3]) },
		r = { round(rx), round(ry), round(rz) },
		c = c, m = o.m or "SmoothPlastic", t = o.t, g = o.g or "body", light = o.light,
	})
end

function B:block(n, size, p, c, o) self:add("Block", n, size, p, c, o) end
function B:wedge(n, size, p, c, o) self:add("Wedge", n, size, p, c, o) end
function B:ball(n, d, p, c, o) self:add("Ball", n, { d, d, d }, p, c, o) end
function B:ell(n, size, p, c, o) self:add("Ellipsoid", n, size, p, c, o) end

local AXIS = { X = { 0, 0, 0 }, Y = { 0, 0, 90 }, Z = { 0, 90, 0 } }
local function with(o, r)
	local t = {}
	for k, v in pairs(o or {}) do t[k] = v end
	t.r = r
	return t
end
function B:cyl(n, axis, len, d, p, c, o) self:add("Cylinder", n, { len, d, d }, p, c, with(o, AXIS[axis])) end

-- Runs fn with a nested transform
function B:at(x, y, z, rx, ry, rz, fn)
	local m, o = self.m, self.o
	local ax, ay, az = apply(m, x, y, z)
	self.o = { o[1] + ax, o[2] + ay, o[3] + az }
	self.m = mul(m, rot(rx, ry, rz))
	fn()
	self.m, self.o = m, o
end

-- Hollow ring around the Z axis made of n blocks. colors = one color or a list that repeats.
function B:ring(name, n, r, thick, depth, p, colors, o)
	local seg = 2 * (r + thick / 2) * math.tan(pi / n) + 0.01
	for i = 0, n - 1 do
		local a = 2 * pi * i / n
		local c = if type(colors) == "table" then colors[i % #colors + 1] else colors
		self:block(name, { thick, seg, depth }, { p[1] + r * cos(a), p[2] + r * sin(a), p[3] }, c, with(o, { 0, 0, deg(a) }))
	end
end

-- Isosceles triangle prism in the YZ plane, point up (2 wedges)
function B:tri(name, thick, h, base, p, c, o)
	self:wedge(name, { thick, h, base / 2 }, { p[1], p[2] + h / 2, p[3] - base / 4 }, c, with(o, { 0, 0, 0 }))
	self:wedge(name, { thick, h, base / 2 }, { p[1], p[2] + h / 2, p[3] + base / 4 }, c, with(o, { 0, 180, 0 }))
end

-- Rounded slab: rounded rectangle in the YZ plane, extruded along X (6 parts)
function B:slab(name, w, h, l, rr, p, c, o)
	self:block(name, { w, h - 2 * rr, l }, p, c, o)
	self:block(name, { w - 0.01, h, l - 2 * rr }, p, c, o)
	for _, s in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		self:cyl(name, "X", w - 0.005, 2 * rr, { p[1], p[2] + s[1] * (h / 2 - rr), p[3] + s[2] * (l / 2 - rr) }, c, o)
	end
end

-- Pistol grip in the hand + trigger + guard (7 parts). Top reaches y = 0.6.
function B:grip(main, accent)
	self:at(0, 0, 0, -12, 0, 0, function()
		self:block("Grip", { 0.42, 1.15, 0.34 }, { 0, 0.02, 0 }, main)
		self:cyl("GripFront", "Y", 1.15, 0.42, { 0, 0.021, -0.17 }, main)
		self:cyl("GripBack", "Y", 1.15, 0.42, { 0, 0.021, 0.17 }, main)
		self:block("GripCap", { 0.5, 0.16, 0.82 }, { 0, -0.6, 0 }, accent)
	end)
	self:block("Trigger", { 0.14, 0.34, 0.12 }, { 0, 0.34, -0.5 }, accent, { r = { 15, 0, 0 } })
	self:block("GuardBottom", { 0.16, 0.1, 0.62 }, { 0, 0.08, -0.56 }, main)
	self:block("GuardFront", { 0.16, 0.5, 0.1 }, { 0, 0.3, -0.85 }, main)
end

function B:done(meta)
	return { id = self.id, title = self.title, parts = self.parts, meta = meta }
end

---------------------------------------------------------------------------
-- Models
---------------------------------------------------------------------------
local M = {}

function M.clickbait_trap()
	local b = newBuilder("clickbait_trap", "Clickbait Trap")
	local RED, YELLOW, DARK, STEEL, WHITE = "#ff3c3c", "#ffd52e", "#2b2d3a", "#cfd6e2", "#ffffff"
	-- briefcase handle in the hand
	b:cyl("Handle", "Z", 1.1, 0.34, { 0, 0, -0.1 }, DARK)
	b:block("HandlePost", { 0.44, 0.75, 0.2 }, { 0, -0.17, -0.66 }, RED)
	b:block("HandlePost", { 0.44, 0.75, 0.2 }, { 0, -0.17, 0.46 }, RED)
	b:at(0, -1.45, -0.1, 0, 0, 0, function()
		b:slab("Case", 0.5, 2.05, 2.9, 0.3, { 0, 0, 0 }, DARK)
		b:block("Seam", { 0.56, 0.12, 2.96 }, { 0, 0.78, 0 }, STEEL, { m = "Metal" })
		for _, s in ipairs({ -1, 1 }) do
			b:block("Thumbnail", { 0.1, 1.3, 2.35 }, { s * 0.26, -0.03, 0 }, YELLOW)
			b:cyl("ButtonBase", "X", 0.12, 1.05, { s * 0.32, -0.03, -0.45 }, WHITE)
			b:ell("Button", { 0.42, 0.84, 0.84 }, { s * 0.4, -0.03, -0.45 }, RED)
			b:ell("ButtonShine", { 0.1, 0.16, 0.26 }, { s * 0.575, 0.15, -0.55 }, WHITE)
			b:cyl("ButtonGlow", "X", 0.14, 0.92, { s * 0.325, -0.03, -0.45 }, "#ff9a3c", { m = "Neon", g = "glow" })
			-- arrow pointing at the button
			b:block("ArrowShaft", { 0.08, 0.2, 0.5 }, { s * 0.33, -0.03, 0.78 }, RED)
			b:block("ArrowHead", { 0.081, 0.2, 0.52 }, { s * 0.331, 0.1, 0.46 }, RED, { r = { -45, 0, 0 } })
			b:block("ArrowHead", { 0.082, 0.2, 0.52 }, { s * 0.332, -0.16, 0.46 }, RED, { r = { 45, 0, 0 } })
		end
		-- folded jaw teeth along the bottom edge
		for i = -2, 2 do
			b:at(0, -0.98, i * 0.48, 180, 0, 0, function()
				b:tri("Tooth", 0.3, 0.42, 0.42, { 0, 0, 0 }, STEEL, { m = "Metal" })
			end)
		end
	end)
	return b:done({ length = 2.9, muzzle = { 0, -0.6, -1.7 } })
end

function M.clickbait_trap_placed()
	local b = newBuilder("clickbait_trap_placed", "Clickbait Trap (placed)")
	local RED, YELLOW, DARK, STEEL, WHITE = "#ff2f2f", "#ffd52e", "#2b2d3a", "#cfd6e2", "#ffffff"
	local HX, HY = 2.15, 0.3
	b:cyl("Plate", "Y", 0.24, 4.6, { 0, 0.12, 0 }, DARK)
	b:cyl("PlateTop", "Y", 0.12, 4.1, { 0, 0.25, 0 }, YELLOW)
	b:cyl("ButtonBase", "Y", 0.3, 1.9, { 0, 0.4, 0 }, WHITE)
	b:ell("Button", { 1.6, 0.9, 1.6 }, { 0, 0.6, 0 }, RED)
	b:cyl("ButtonGlow", "Y", 0.1, 1.74, { 0, 0.54, 0 }, "#ff9a3c", { m = "Neon", g = "glow" })
	b:ell("ButtonShine", { 0.5, 0.12, 0.3 }, { -0.28, 0.99, -0.25 }, WHITE, { r = { -18, 30, 18 } })
	-- 4 arrows pointing at the button
	for i = 0, 3 do
		b:at(0, 0.34, 0, 0, i * 90 + 45, 0, function()
			b:block("ArrowShaft", { 0.22, 0.08, 0.7 }, { 0, 0, 1.6 }, RED)
			b:block("ArrowHead", { 0.2, 0.081, 0.5 }, { 0.13, 0.001, 1.27 }, RED, { r = { 0, 45, 0 } })
			b:block("ArrowHead", { 0.2, 0.082, 0.5 }, { -0.13, 0.002, 1.27 }, RED, { r = { 0, -45, 0 } })
		end)
	end
	-- jaws: half rings lying open outside the hinge line
	for _, side in ipairs({ { "jawL", -1 }, { "jawR", 1 } }) do
		local g, s = side[1], side[2]
		b:cyl("Hinge", "Z", 3.7, 0.36, { s * HX, HY, 0 }, DARK, { g = g })
		local R, N = 1.85, 5
		for k = 1, N do
			local a = rad(-90 + 180 * (k - 0.5) / N)
			local x, z = s * (HX + R * cos(a)), R * sin(a)
			local yaw = -deg(a) * s
			b:block("Jaw", { 0.4, 0.26, 2 * (R + 0.2) * math.tan(pi / N / 2) }, { x, HY, z }, STEEL, { m = "Metal", g = g, r = { 0, yaw, 0 } })
			-- tooth: a square standing on its corner
			b:at(x, HY + 0.31, z, 0, yaw, 0, function()
				b:block("Tooth", { 0.2, 0.62, 0.62 }, { 0, 0, 0 }, WHITE, { g = g, r = { 45, 0, 0 } })
			end)
		end
	end
	return b:done({ length = 8.7, hingeL = { -HX, HY, 0 }, hingeR = { HX, HY, 0 }, closeDeg = 120 })
end

function M.confetti_cannon()
	local b = newBuilder("confetti_cannon", "Confetti Cannon")
	local YELLOW, PINK, BLUE, WHITE, DARK = "#ffc828", "#ff4fa3", "#35c3ff", "#ffffff", "#43235f"
	local Y = 1.12
	b:grip(DARK, PINK)
	-- receiver
	b:slab("Receiver", 0.74, 0.86, 1.3, 0.22, { 0, 1.02, 0.02 }, DARK)
	b:cyl("Stripe", "X", 0.82, 0.5, { 0, 1.05, 0.05 }, YELLOW)
	b:cyl("StripeDot", "X", 0.9, 0.24, { 0, 1.05, 0.05 }, PINK, { m = "Neon", g = "glow" })
	-- popper string at the back
	b:cyl("StringCap", "Z", 0.16, 0.6, { 0, Y, 0.72 }, YELLOW)
	b:cyl("String", "Z", 0.45, 0.1, { 0, Y, 0.98 }, WHITE)
	b:ball("StringBall", 0.36, { 0, Y, 1.28 }, PINK)
	-- party popper cone: stripes that flare towards the muzzle
	local cols = { YELLOW, PINK, YELLOW, BLUE, YELLOW, PINK, YELLOW, BLUE }
	for i = 1, 8 do
		local d = 0.78 + (i - 1) * 0.075 + math.max(0, i - 5) ^ 2 * 0.075
		b:cyl("Cone", "Z", 0.32, d, { 0, Y, -0.68 - (i - 1) * 0.3 }, cols[i])
	end
	-- hollow mouth with confetti
	local mz = -3.02
	b:ring("Lip", 12, 0.98, 0.24, 0.42, { 0, Y, mz }, { YELLOW, WHITE })
	b:cyl("Mouth", "Z", 0.08, 1.8, { 0, Y, mz + 0.1 }, "#2a1240")
	local bits = { { 0, 0, PINK }, { 0.4, 0.3, BLUE }, { -0.42, 0.28, "#5dff8f" }, { 0.1, 0.55, YELLOW }, { -0.2, -0.5, WHITE },
		{ 0.45, -0.32, "#ff8a2b" }, { -0.55, -0.18, BLUE }, { 0.12, -0.18, "#5dff8f" }, { -0.18, 0.22, YELLOW } }
	for i, c in ipairs(bits) do
		b:block("Confetti", { 0.3, 0.2, 0.07 }, { c[1], Y + c[2], mz - 0.12 - (i % 3) * 0.2 }, c[3],
			{ r = { i * 37 % 70 - 35, i * 53 % 80 - 40, i * 71 % 180 }, m = i % 3 == 0 and "Neon" or nil, g = i % 3 == 0 and "glow" or nil })
	end
	-- pump
	b:cyl("Pump", "Z", 0.95, 0.62, { 0, 0.52, -1.5 }, DARK)
	for i = -1, 1 do
		b:cyl("PumpRib", "Z", 0.14, 0.72, { 0, 0.52, -1.5 + i * 0.3 }, PINK)
	end
	return b:done({ length = 5.1, muzzle = { 0, Y, -3.7 } })
end

function M.buffer_ray()
	local b = newBuilder("buffer_ray", "Buffering Ray")
	local WHITE, ICE, NAVY, STEEL = "#f2f8ff", "#78e6ff", "#17345c", "#9fb6cf"
	local Y = 1.15
	b:grip(NAVY, ICE)
	b:slab("Body", 0.78, 0.9, 1.7, 0.3, { 0, 1.02, -0.15 }, WHITE)
	b:block("SideStripe", { 0.86, 0.18, 1.2 }, { 0, 0.92, -0.2 }, ICE, { m = "Neon", g = "glow" })
	-- icy tank on top
	b:cyl("Tank", "Z", 1.2, 0.8, { 0, 1.78, 0.05 }, "#bdf3ff", { m = "Glass", t = 0.45 })
	b:cyl("TankCore", "Z", 1.0, 0.4, { 0, 1.78, 0.05 }, ICE, { m = "Neon", g = "glow" })
	b:cyl("TankCap", "Z", 0.2, 0.9, { 0, 1.78, 0.7 }, NAVY)
	b:cyl("TankCap", "Z", 0.2, 0.9, { 0, 1.78, -0.6 }, NAVY)
	for i, c in ipairs({ { 0.42, 14, 0.36 }, { 0.72, 0, 0.42 }, { 0.5, -14, 0.36 } }) do
		b:at(0, 2.02, 0.4 - (i - 1) * 0.36, c[2], 0, 0, function()
			b:tri("IceShard", 0.26, c[1], c[3], { 0, 0, 0 }, "#8fe9ff", { m = "Ice" })
		end)
	end
	-- barrel
	b:cyl("BarrelBase", "Z", 0.35, 0.82, { 0, Y, -1.1 }, NAVY)
	b:cyl("Barrel", "Z", 1.7, 0.5, { 0, Y, -2 }, STEEL, { m = "Metal" })
	b:cyl("BarrelRing", "Z", 0.16, 0.72, { 0, Y, -2.35 }, WHITE)
	b:cyl("BarrelRing", "Z", 0.16, 0.66, { 0, Y, -2.65 }, WHITE)
	b:cyl("Nozzle", "Z", 0.26, 0.76, { 0, Y, -2.95 }, NAVY)
	b:ell("NozzleGlow", { 0.5, 0.5, 0.5 }, { 0, Y, -3.05 }, ICE, { m = "Neon", g = "glow" })
	-- loading spinner around the barrel
	local sz = -1.75
	b:cyl("SpinnerDisc", "Z", 0.16, 2.5, { 0, Y, sz + 0.05 }, NAVY)
	b:cyl("SpinnerHub", "Z", 0.36, 1.2, { 0, Y, sz }, WHITE)
	local n = 10
	for i = 0, n - 1 do
		local a = 2 * pi * i / n
		local f = 1 - i / n -- brightness fades along the circle
		local function ch(lo, hi) return math.floor(lo + (hi - lo) * f ^ 1.7 + 0.5) end
		b:ball("SpinnerDot", 0.28 + 0.16 * f, { 0.94 * cos(a), Y + 0.94 * sin(a), sz }, string.format("#%02x%02x%02x", ch(40, 225), ch(84, 252), ch(130, 255)),
			{ m = i < 5 and "Neon" or nil, g = "spin" })
	end
	return b:done({ length = 4.1, muzzle = { 0, Y, -3.32 }, spin = { 0, Y, sz } })
end

-- drama mask facing +X in local space (6 parts)
local function dramaMask(b, happy, face, ink)
	b:ell("Mask", { 0.34, 1.0, 0.82 }, { 0, 0, 0 }, face)
	for _, s in ipairs({ -1, 1 }) do
		b:block("MaskEye", { 0.1, 0.13, 0.26 }, { 0.15, 0.16, s * 0.19 }, ink, { r = { (happy and 12 or 28) * s, 0, 0 } })
	end
	local e = happy and 1 or -1
	b:block("MaskMouth", { 0.1, 0.12, 0.26 }, { 0.15, -0.2 - 0.04 * e, 0 }, ink)
	for _, s in ipairs({ -1, 1 }) do
		b:block("MaskMouth", { 0.1, 0.12, 0.2 }, { 0.14, -0.2 + 0.03 * e, s * 0.18 }, ink, { r = { -40 * e * s, 0, 0 } })
	end
end

local function rocketNose(b, y, z, d)
	b:cyl("RocketBody", "Z", 0.5, d, { 0, y, z + 0.2 }, "#fff4e4")
	b:cyl("RocketBand", "Z", 0.14, d + 0.05, { 0, y, z }, "#ffc62e")
	b:ell("RocketNose", { d, d, 1.3 }, { 0, y, z - 0.08 }, "#ff3b52")
	b:ball("RocketTip", 0.26, { 0, y, z - 0.7 }, "#ffe27a", { m = "Neon", g = "glow" })
end

function M.drama_rocket()
	local b = newBuilder("drama_rocket", "Drama Launcher")
	local RED, DEEP, GOLD, DARK, CREAM = "#d4293f", "#98142b", "#ffc62e", "#33182a", "#fff4e4"
	local Y = 1.3
	b:grip(DARK, GOLD)
	b:cyl("Tube", "Z", 3.5, 1.05, { 0, Y, -0.35 }, DEEP)
	b:block("GripMount", { 0.5, 0.3, 1.1 }, { 0, 0.72, -0.2 }, DARK)
	-- pleated theatre curtain wrapped around the front half
	for i = 0, 11 do
		local a = 2 * pi * i / 12
		b:cyl("Curtain", "Z", 1.25, 0.36, { 0.52 * cos(a), Y + 0.52 * sin(a), -1.45 }, i % 2 == 0 and RED or DEEP)
	end
	b:cyl("CurtainTie", "Z", 0.18, 1.48, { 0, Y, -0.86 }, GOLD)
	b:cyl("FrontBand", "Z", 0.22, 1.56, { 0, Y, -2.12 }, GOLD)
	b:cyl("FrontHole", "Z", 0.06, 1.2, { 0, Y, -2.22 }, DARK)
	rocketNose(b, Y, -2.5, 0.92)
	-- masks: comedy on the left, tragedy on the right
	b:at(-0.6, Y + 0.02, 0.0, 0, 180, 0, function() dramaMask(b, true, GOLD, DARK) end)
	b:at(0.6, Y + 0.02, 0.0, 0, 0, 0, function() dramaMask(b, false, CREAM, DARK) end)
	-- rear
	b:cyl("RearBand", "Z", 0.18, 1.2, { 0, Y, 0.8 }, GOLD)
	b:cyl("RearFlare", "Z", 0.3, 1.25, { 0, Y, 1.2 }, RED)
	b:cyl("RearFlare", "Z", 0.3, 1.45, { 0, Y, 1.45 }, GOLD)
	b:cyl("RearGlow", "Z", 0.06, 1.1, { 0, Y, 1.62 }, "#ff8a2b", { m = "Neon", g = "glow" })
	-- star sight
	b:block("SightPost", { 0.12, 0.4, 0.14 }, { 0, 2.0, -0.35 }, DARK)
	b:block("Star", { 0.16, 0.36, 0.36 }, { 0, 2.35, -0.35 }, GOLD, { m = "Neon", g = "glow" })
	b:block("Star", { 0.17, 0.36, 0.36 }, { 0, 2.35, -0.35 }, GOLD, { m = "Neon", g = "glow", r = { 45, 0, 0 } })
	return b:done({ length = 4.9, muzzle = { 0, Y, -3.35 } })
end

function M.drama_rocket_shell()
	local b = newBuilder("drama_rocket_shell", "Drama Rocket")
	local RED, GOLD, DARK, CREAM = "#ff3b52", "#ffc62e", "#33182a", "#fff4e4"
	b:cyl("Body", "Z", 1.3, 0.92, { 0, 0, 0.05 }, CREAM)
	b:cyl("Band", "Z", 0.16, 0.98, { 0, 0, -0.52 }, GOLD)
	b:cyl("Band", "Z", 0.2, 0.98, { 0, 0, 0.5 }, RED)
	b:ell("Nose", { 0.92, 0.92, 1.3 }, { 0, 0, -0.6 }, RED)
	b:ball("Tip", 0.26, { 0, 0, -1.22 }, "#ffe27a", { m = "Neon", g = "glow" })
	-- angry eyes
	for _, s in ipairs({ -1, 1 }) do
		b:ell("Eye", { 0.16, 0.36, 0.42 }, { s * 0.44, 0.1, -0.15 }, "#ffffff")
		b:ball("Pupil", 0.18, { s * 0.49, 0.08, -0.22 }, DARK)
		b:block("Brow", { 0.16, 0.12, 0.52 }, { s * 0.46, 0.31, -0.15 }, DARK, { r = { -22, 0, 0 } })
	end
	-- fins
	for i = 0, 3 do
		b:at(0, 0, 0, 0, 0, i * 90 + 45, function()
			b:wedge("Fin", { 0.16, 0.55, 0.75 }, { 0, 0.68, 0.55 }, GOLD)
		end)
	end
	b:cyl("Nozzle", "Z", 0.22, 0.7, { 0, 0, 0.78 }, DARK)
	b:ell("FlameOuter", { 0.62, 0.62, 1.1 }, { 0, 0, 1.15 }, "#ff8a2b", { m = "Neon", g = "glow" })
	b:ell("FlameInner", { 0.36, 0.36, 1.5 }, { 0, 0, 1.2 }, "#ffe27a", { m = "Neon", g = "glow" })
	return b:done({ length = 3.3 })
end

function M.cancel_cannon()
	local b = newBuilder("cancel_cannon", "Cancel Cannon")
	local BLACK, PURPLE, GOLD, NEON, RED = "#211a30", "#5a1f96", "#ffc02e", "#c94bff", "#ff2a55"
	local Y = 1.3
	b:grip(BLACK, GOLD)
	b:slab("Body", 1.0, 1.2, 1.9, 0.35, { 0, 1.25, -0.05 }, BLACK)
	b:block("Spine", { 0.5, 0.24, 1.7 }, { 0, 1.93, -0.1 }, GOLD)
	b:block("KeelMount", { 0.6, 0.3, 1.2 }, { 0, 0.66, -0.9 }, PURPLE)
	-- energy core at the back
	b:cyl("CoreRim", "Z", 0.2, 1.1, { 0, Y, 0.98 }, GOLD)
	b:ball("Core", 0.86, { 0, Y, 1.08 }, NEON, { m = "Neon", g = "glow", light = { range = 8, brightness = 1 } })
	-- cancel emblems on both sides
	for _, s in ipairs({ -1, 1 }) do
		b:cyl("SignRing", "X", 0.14, 1.15, { s * 0.53, 1.25, -0.05 }, RED, { m = "Neon", g = "glow" })
		b:cyl("SignFace", "X", 0.16, 0.82, { s * 0.54, 1.25, -0.05 }, "#ffffff")
		b:block("SignSlash", { 0.18, 0.2, 0.95 }, { s * 0.55, 1.25, -0.05 }, RED, { m = "Neon", g = "glow", r = { 45, 0, 0 } })
	end
	-- barrel with glowing rings
	b:cyl("Barrel", "Z", 2.3, 0.72, { 0, Y, -1.95 }, BLACK)
	for i = 0, 2 do
		local z = -1.3 - i * 0.55
		b:cyl("RingHolder", "Z", 0.3, 1.0, { 0, Y, z }, PURPLE)
		b:cyl("GlowRing", "Z", 0.14, 1.16, { 0, Y, z }, NEON, { m = "Neon", g = "glow" })
	end
	-- gold rails over the barrel
	for i = 0, 2 do
		b:at(0, Y, 0, 0, 0, i * 120, function()
			b:block("Rail", { 0.22, 0.18, 2.3 }, { 0, 0.64, -1.95 }, GOLD)
		end)
	end
	-- giant prohibited sign as the muzzle
	local mz = -3.2
	b:cyl("MuzzleCore", "Z", 0.2, 0.9, { 0, Y, mz }, NEON, { m = "Neon", g = "glow" })
	b:cyl("SignBack", "Z", 0.14, 2.1, { 0, Y, mz + 0.06 }, BLACK)
	b:cyl("SignRim", "Z", 0.14, 2.66, { 0, Y, mz + 0.18 }, GOLD)
	b:ring("CancelRing", 14, 1.12, 0.3, 0.34, { 0, Y, mz }, RED, { m = "Neon", g = "spin" })
	b:block("CancelSlash", { 0.3, 2.1, 0.26 }, { 0, Y, mz - 0.08 }, RED, { m = "Neon", g = "spin", r = { 0, 0, 45 } })
	return b:done({ length = 4.9, muzzle = { 0, Y, -3.45 }, spin = { 0, Y, mz } })
end

---------------------------------------------------------------------------
-- API
---------------------------------------------------------------------------
WeaponModels.samples = {
	{ id = "clickbait_trap" },
	{ id = "clickbait_trap_placed" },
	{ id = "confetti_cannon" },
	{ id = "buffer_ray" },
	{ id = "drama_rocket" },
	{ id = "drama_rocket_shell" },
	{ id = "cancel_cannon" },
}

-- for the per-weapon model files in Models/Weapons: local b = newBuilder(id, title) ... return b:done(meta)
WeaponModels.newBuilder = newBuilder

function WeaponModels.build(opts)
	local fn = opts and M[opts.id]
	return if fn then fn() else nil
end

return WeaponModels
