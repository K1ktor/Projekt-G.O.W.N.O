--!nonstrict
-- StyleKit: shared helpers for the influencer style candidates in this folder. Pure Luau (PartSpec, see ModelSpec).
-- Model space: feet on y=0, front = -Z, the character's right hand is at +X. Groups: body / head / armR.
local K = {}

K.WHITE, K.BLACK, K.GOLD = "#FFFFFF", "#15151A", "#FFB81C"

-- The same three characters are built in every style, so only the style differs between booths.
K.Characters = {
	{ id = "gym_bro_brody", name = "Gym Bro Brody", rarity = "Uncommon", accent = "#5ADC5A", color = "#2F6BFF", pants = "#2B2D38", shoe = "#F4F4F4", skin = "#E3AE82", hair = "#4A2C18", hat = "Cap", hatColor = "#E23434", prop = "dumbbell" },
	{ id = "rizz_lord", name = "Rizz Lord", rarity = "Rare", accent = "#4DB8FF", color = "#E0208C", pants = "#3A1D5C", shoe = "#FFFFFF", skin = "#8D5A3B", hair = "#17110F", hat = "Crown", hatColor = K.GOLD, prop = "phone" },
	{ id = "ohio_overlord", name = "Ohio Overlord", rarity = "Mythic", accent = "#FF3C5A", color = "#8A1020", pants = "#1D1A22", shoe = "#2A2A30", skin = "#F2C9A0", hair = "#ECECF2", hat = "Horns", hatColor = "#241C22", prop = "phone", evil = true },
}

local function rgb(h)
	h = string.gsub(h, "#", "")
	return tonumber(string.sub(h, 1, 2), 16), tonumber(string.sub(h, 3, 4), 16), tonumber(string.sub(h, 5, 6), 16)
end
function K.mix(a, b, t)
	local r1, g1, b1 = rgb(a)
	local r2, g2, b2 = rgb(b)
	local function c(x, y)
		return math.clamp(math.floor(x + (y - x) * t + 0.5), 0, 255)
	end
	return string.format("#%02X%02X%02X", c(r1, r2), c(g1, g2), c(b1, b2))
end
function K.dark(a, t)
	return K.mix(a, "#000000", t)
end
function K.light(a, t)
	return K.mix(a, "#FFFFFF", t)
end

-- z of the front surface of an ellipsoid (centre c, full size s) at offset dx, dy from its centre
function K.front(c, s, dx, dy)
	local q = 1 - (2 * dx / s[1]) ^ 2 - (2 * dy / s[2]) ^ 2
	return c[3] - s[3] / 2 * math.sqrt(math.max(q, 0))
end

local Builder = {}
Builder.__index = Builder

-- opts: { g = group, r = rotation, m = material, t = transparency }
function Builder:part(shape, name, size, p, color, o)
	o = o or {}
	local ps = { n = name, s = shape, size = size, p = p, c = color, m = o.m or self.material, g = o.g or "body", r = o.r, t = o.t }
	table.insert(self.parts, ps)
	return ps
end
function Builder:box(...)
	return self:part("Block", ...)
end
function Builder:ell(...)
	return self:part("Ellipsoid", ...)
end
function Builder:wedge(...)
	return self:part("Wedge", ...)
end
function Builder:ball(name, d, p, color, o)
	return self:part("Ball", name, { d, d, d }, p, color, o)
end
-- cylinder along an axis: "x" | "y" | "z"
function Builder:cyl(name, axis, len, d, p, color, o)
	o = table.clone(o or {})
	o.r = if axis == "y" then { 0, 0, 90 } elseif axis == "z" then { 0, 90, 0 } else { 0, 0, 0 }
	return self:part("Cylinder", name, { len, d, d }, p, color, o)
end

local function span(a, b)
	local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	return len, dx / len, dy / len, dz / len, { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
end
-- box / ellipsoid whose local Y runs from a to b
function Builder:limb(shape, name, a, b, w, d, color, o)
	local len, dx, dy, dz, mid = span(a, b)
	o = table.clone(o or {})
	o.r = { math.deg(math.atan2(dz, dy)), 0, -math.deg(math.asin(math.clamp(dx, -1, 1))) }
	return self:part(shape, name, { w, len + (o.extra or 0), d }, mid, color, o)
end
-- cylinder from a to b, with a ball on the far end (round joint) unless o.open
function Builder:tube(name, a, b, d, color, o)
	local len, dx, dy, dz, mid = span(a, b)
	o = table.clone(o or {})
	local rot = { math.deg(math.atan2(dz, dy)), 0, math.deg(math.acos(math.clamp(dx, -1, 1))) }
	self:part("Cylinder", name, { len, d, d }, mid, color, { g = o.g, m = o.m, r = rot })
	if not o.open then
		self:ball(name .. "Joint", d, b, color, { g = o.g, m = o.m })
	end
end

function Builder:phone(p, color, o)
	o = o or {}
	local s = o.scale or 1
	local g = o.g or "armR"
	self:box("Phone", { 0.62 * s, 1.1 * s, 0.14 * s }, p, K.BLACK, { g = g })
	self:box("PhoneScreen", { 0.52 * s, 0.94 * s, 0.05 }, { p[1], p[2], p[3] + 0.08 * s }, K.light(color, 0.3), { g = g, m = "Neon" })
	self:cyl("PhoneCam", "z", 0.06, 0.18 * s, { p[1] + 0.14 * s, p[2] + 0.34 * s, p[3] - 0.08 * s }, "#6C7684", { g = g })
end
function Builder:dumbbell(p, o)
	o = o or {}
	local s = o.scale or 1
	self:cyl("DumbbellBar", "x", 1.5 * s, 0.16 * s, p, "#B9BEC6", { m = "Metal" })
	for i, sx in ipairs({ -1, 1 }) do
		self:cyl("DumbbellPlate" .. i, "x", 0.32 * s, 0.85 * s, { p[1] + sx * 0.6 * s, p[2], p[3] }, "#2A2C33")
	end
end

-- hats. h = { y = top of the head, z = head centre z, w, d = head size, round = bool }
function Builder:hat(P, h)
	local w, d, y, z = h.w, h.d, h.y, h.z or 0
	local o = { g = "head", m = h.m }
	if P.hat == "Cap" then
		local c, dark = P.hatColor, K.dark(P.hatColor, 0.25)
		if h.round then
			self:ell("CapDome", { w * 1.08, w * 0.72, d * 1.08 }, { 0, y - w * 0.16, z }, c, o)
			self:ell("CapBill", { w * 0.84, w * 0.13, d * 1.0 }, { 0, y - w * 0.2, z - d * 0.66 }, dark, { g = "head", m = h.m, r = { -10, 0, 0 } })
			self:ball("CapButton", w * 0.14, { 0, y + w * 0.2, z }, K.WHITE, o)
		else
			self:box("CapCrown", { w + 0.14, w * 0.36, d + 0.14 }, { 0, y + w * 0.08, z }, c, o)
			self:box("CapBill", { w * 0.9, 0.13, d * 0.6 }, { 0, y - w * 0.06, z - d * 0.78 }, dark, o)
			self:box("CapLogo", { w * 0.34, w * 0.2, 0.06 }, { 0, y + w * 0.1, z - d / 2 - 0.1 }, K.WHITE, o)
		end
	elseif P.hat == "Crown" then
		local cw = w * (h.round and 0.72 or 0.86)
		local cy = y + w * (h.round and 0.04 or 0.12)
		self:cyl("CrownBand", "y", w * 0.24, cw, { 0, cy, z }, K.GOLD, o)
		for i = 0, 5 do
			local a = math.rad(i * 60 + 30)
			local px, pz = math.cos(a) * cw * 0.43, z + math.sin(a) * cw * 0.43
			self:box("CrownSpike" .. i, { cw * 0.34, cw * 0.34, cw * 0.1 }, { px, cy + w * 0.13, pz }, K.GOLD, { g = "head", m = h.m, r = { 0, 90 - (i * 60 + 30), 45 } })
		end
		self:ball("CrownGem", w * 0.16, { 0, cy, z - cw / 2 }, P.accent, { g = "head", m = "Neon" })
	elseif P.hat == "Horns" then
		for i, sx in ipairs({ -1, 1 }) do
			local bx = sx * w * 0.32
			local p0 = { bx, y - w * 0.08, z }
			local p1 = { bx + sx * w * 0.22, y + w * 0.2, z }
			local p2 = { bx + sx * w * 0.2, y + w * 0.55, z - w * 0.06 }
			if h.round then
				self:tube("HornBase" .. i, p0, p1, w * 0.24, P.hatColor, o)
				self:limb("Ellipsoid", "HornTip" .. i, { p1[1], p1[2] - w * 0.12, p1[3] }, p2, w * 0.2, w * 0.2, P.accent, { g = "head", m = "Neon" })
			else
				self:limb("Block", "HornBase" .. i, p0, p1, w * 0.22, w * 0.22, P.hatColor, { g = "head", extra = w * 0.08 })
				self:limb("Block", "HornTip" .. i, p1, p2, w * 0.14, w * 0.14, P.accent, { g = "head", m = "Neon" })
			end
		end
	end
end

function K.new(material)
	return setmetatable({ parts = {}, material = material or "SmoothPlastic" }, Builder)
end
function K.finish(b, P, style)
	return { id = style .. "_" .. P.id, title = P.name, parts = b.parts }
end

return K
