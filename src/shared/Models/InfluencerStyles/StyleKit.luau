--!nonstrict
-- StyleKit: shared helpers for the influencer styles in this folder. Pure Luau (PartSpec, see ModelSpec).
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
-- depth of a sticker layer: centre z, thickness. Outline shapes run through the white cut, so the back is coloured too.
function K.plate(layer, edge)
	local front = -layer * 0.045 - 0.045
	local back = if edge then 0.14 + layer * 0.02 else front + 0.09
	return (front + back) / 2, back - front
end

function Builder:part(shape, name, size, p, color, o)
	o = o or {}
	if self.flat then -- 2D sticker: squash onto a layer, later parts lie on top
		local w, h, rz = size[1], size[2], (o.r and o.r[3]) or 0
		if shape == "Cylinder" then
			if o.axis == "z" then
				shape, w = "Ellipsoid", h
			else
				shape = "Block"
				if o.axis == "y" then
					w, h, rz = size[2], size[1], 0
				end
			end
		elseif shape == "Ball" then
			shape = "Ellipsoid"
		elseif shape == "Wedge" then
			shape = "Block"
		end
		self.lay += 0.3
		local layer = if o.back then 0 else o.lay or self.lay
		if o.edge then
			table.insert(self.parts, { n = "Cut" .. name, s = shape, size = { w + 0.34, h + 0.34, 0.1 }, p = { p[1], p[2], 0.06 }, c = K.WHITE, m = self.material, g = o.g or "body", r = { 0, 0, rz } })
		end
		local zc, zt = K.plate(layer, o.edge)
		size, p, o = { w, h, zt }, { p[1], p[2], zc }, { g = o.g, m = o.m, t = o.t, r = { 0, 0, rz } }
	elseif self.snap then -- voxel: axis-aligned boxes on the pixel grid
		local u = self.snap
		if shape == "Cylinder" and o.axis == "y" then
			size = { size[2], size[1], size[3] }
		elseif shape == "Cylinder" and o.axis == "z" then
			size = { size[2], size[2], size[1] }
		end
		local sz, ps2 = {}, {}
		for i = 1, 3 do
			sz[i] = math.max(math.round(size[i] / u), 1) * u
			ps2[i] = math.round(p[i] / u * 2) * u / 2
		end
		if o.thin then -- face details keep their depth, or they would swallow the head
			sz[3], ps2[3] = 0.14, p[3]
		end
		shape, size, p, o = "Block", sz, ps2, { g = o.g, m = o.m, t = o.t }
	end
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
	o.axis = axis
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

----------------------------------------------------------------------
-- Character traits (InfluencerLooks). h describes the head of a style:
-- { y, z, w, h, d = centre and size, top, eye, mouth = heights, ex = eye offset, fz = face front z,
--   mz = front z at the mouth, round = soft shapes }
----------------------------------------------------------------------
local COVERS = { Cap = true, Beanie = true, TopHat = true, Cowboy = true, Chef = true, Hood = true }
K.OwnHats = { Cap = true, Crown = true, Horns = true } -- drawn by the styles themselves

function Builder:traits(P, h)
	local w, hh, d, y, z, top = h.w, h.h, h.d, h.y, h.z or 0, h.top
	local fz = h.fz or z - d / 2
	local mz = h.mz or fz
	local G = "head"
	local function mass(name, size, p, c, o) -- hair, cloth: soft on round heads, square on blocky ones
		o = table.clone(o or {})
		o.g = G
		if h.round then
			self:ell(name, { size[1] * 1.08, size[2] * 1.2, size[3] * 1.12 }, p, c, o)
		else
			self:box(name, size, p, c, o)
		end
	end
	local function bar(name, size, p, c, o)
		o = table.clone(o or {})
		o.g, o.thin = G, true
		self:box(name, size, p, c, o)
	end

	-- HAIR
	local style, hc = P.hairStyle, P.hair
	local covered = COVERS[P.hat] == true
	if style and style ~= "own" and style ~= "bald" then
		local function base()
			if covered then
				-- the hat hides the top
			elseif h.flat then
				self:ell("HairTop", { w * 1.08, hh * 0.52, 0.1 }, { 0, top - hh * 0.07, z }, hc, { g = G, lay = 5, edge = true })
			elseif h.round then
				self:ell("HairTop", { w * 1.12, hh * 0.66, d * 1.14 }, { 0, top - hh * 0.14, z + d * 0.08 }, hc, { g = G })
			else
				mass("HairTop", { w * 1.08, hh * 0.3, d * 1.06 }, { 0, top, z + d * 0.05 }, hc, { lay = 5, edge = true })
			end
			mass("HairBack", { w * 1.04, hh * 0.7, d * 0.3 }, { 0, y + hh * 0.12, z + d * 0.45 }, hc, { back = true, edge = true })
		end
		local function fringe(k, dx, rz)
			if not covered then
				mass("Fringe", { w * k, hh * 0.2, d * 0.18 }, { dx or 0, top - hh * 0.1, fz + d * 0.02 }, hc, { r = { 0, 0, rz or 0 }, lay = 7.5 })
			end
		end
		local function curtains(len)
			for i, sx in ipairs({ -1, 1 }) do
				mass("HairSide" .. i, { w * 0.22, hh * len, d * 0.62 }, { sx * w * 0.54, top - hh * (len / 2 - 0.04), z + d * 0.14 }, hc, { lay = 5, edge = true })
			end
			mass("HairFall", { w * 1.02, hh * len, d * 0.26 }, { 0, top - hh * len / 2, z + d * 0.52 }, hc, { back = true, edge = true })
		end
		if style == "short" then
			base()
			fringe(0.7, w * 0.1, -6)
		elseif style == "buzz" then
			if not covered then
				mass("HairTop", { w * 1.03, hh * 0.16, d * 1.02 }, { 0, top - hh * 0.03, z + d * 0.03 }, hc, { lay = 5 })
			end
			mass("HairBack", { w * 1.02, hh * 0.5, d * 0.16 }, { 0, y + hh * 0.22, z + d * 0.47 }, hc, { back = true })
		elseif style == "slick" then
			base()
			if covered then
				-- nothing to comb
			elseif h.round then
				self:ell("Quiff", { w * 0.84, hh * 0.36, d * 0.6 }, { w * 0.1, top + hh * 0.05, z - d * 0.16 }, hc, { g = G, r = { 0, 0, -12 }, lay = 5.5, edge = true })
			else
				mass("Quiff", { w * 0.86, hh * 0.3, d * 0.7 }, { 0, top + hh * 0.17, z - d * 0.12 }, hc, { r = { 10, 0, 0 }, lay = 5.5, edge = true })
			end
		elseif style == "mop" then
			base()
			fringe(1.02)
			curtains(0.55)
		elseif style == "emo" then
			base()
			fringe(0.95, w * 0.06, 10)
			mass("Lock", { w * 0.3, hh * 0.55, d * 0.16 }, { w * 0.36, top - hh * 0.32, fz + d * 0.02 }, hc, { r = { 0, 0, -10 }, lay = 9 })
		elseif style == "long" then
			base()
			fringe(0.55, w * 0.24, -14)
			curtains(1.35)
		elseif style == "bob" then
			base()
			fringe(0.9)
			curtains(0.85)
		elseif style == "bun" then
			base()
			self:ball("Bun", w * 0.5, { 0, top + hh * 0.3, z + d * 0.2 }, hc, { g = G, lay = 4.5, edge = true })
		elseif style == "pony" then
			base()
			fringe(0.6, w * 0.16, -10)
			self:limb("Ellipsoid", "Tail", { if h.flat then w * 0.45 else 0, top, z + d * 0.55 }, { if h.flat then w * 0.8 else 0, y - hh * 0.5, z + d * 0.95 }, w * 0.38, w * 0.38, hc, { g = G, back = true, edge = true })
		elseif style == "afro" then
			if not covered then
				self:ell("Afro", { w * 1.5, hh * 1.15, d * 1.45 }, { 0, top - hh * 0.05, z + d * 0.22 }, hc, { g = G, back = true, edge = true })
				mass("Hairline", { w * 0.98, hh * 0.2, d * 0.3 }, { 0, top - hh * 0.04, fz + d * 0.14 }, hc, { lay = 5 })
			else
				mass("HairBack", { w * 1.25, hh * 0.7, d * 0.5 }, { 0, y + hh * 0.05, z + d * 0.4 }, hc, { back = true, edge = true })
			end
		elseif style == "curly" then
			base()
			if not covered then
				for i, q in ipairs({ { -0.36, 0.06, -0.3 }, { 0, 0.13, -0.36 }, { 0.36, 0.06, -0.3 }, { -0.3, 0.12, 0.2 }, { 0.3, 0.12, 0.2 } }) do
					self:ball("Curl" .. i, w * 0.46, { q[1] * w, top + q[2] * hh, z + q[3] * d }, hc, { g = G, lay = 5 + i * 0.1, edge = i <= 3 })
				end
			end
		elseif style == "dreads" then
			base()
			for i, q in ipairs({ { -0.55, -0.12 }, { -0.5, 0.35 }, { 0.5, 0.35 }, { 0.55, -0.12 } }) do
				self:limb("Ellipsoid", "Dread" .. i, { q[1] * w * 0.9, top + hh * 0.05, z + q[2] * d }, { q[1] * w * 1.12, y - hh * 0.38, z + q[2] * d * 1.15 }, w * 0.2, w * 0.2, hc, { g = G, back = true, edge = true })
			end
			for i, dx in ipairs({ -0.3, 0, 0.3 }) do
				self:limb("Ellipsoid", "DreadFront" .. i, { dx * w * 0.8, top + hh * 0.12, z - d * 0.3 }, { dx * w * 1.1, top - hh * 0.24, fz - d * 0.03 }, w * 0.18, w * 0.18, hc, { g = G, lay = 7 + i * 0.1 })
			end
		elseif style == "twists" then
			base()
			if not covered then
				for i, q in ipairs({ { -0.36, -0.3 }, { 0, -0.36 }, { 0.36, -0.3 }, { -0.2, 0.1 }, { 0.2, 0.1 } }) do
					self:limb("Ellipsoid", "Twist" .. i, { q[1] * w, top, z + q[2] * d }, { q[1] * w * 1.35, top + hh * 0.36, z + q[2] * d * 1.1 }, w * 0.22, w * 0.22, hc, { g = G, lay = 4.6, edge = true })
				end
			end
		elseif style == "spiky" then
			base()
			if not covered then
				for i, q in ipairs({ { -0.4, -0.75, 0.22, -0.2 }, { -0.18, -0.3, 0.42, -0.3 }, { 0.1, 0.12, 0.48, -0.3 }, { 0.32, 0.62, 0.32, -0.2 } }) do
					self:limb(if h.round then "Ellipsoid" else "Block", "Spike" .. i, { q[1] * w, top - hh * 0.02, z + q[4] * d }, { q[2] * w, top + q[3] * hh, z + q[4] * d * 1.2 }, w * 0.26, d * 0.42, hc, { g = G, lay = 4.6, edge = true })
				end
			end
		elseif style == "half" then -- one side shaved, long on the other
			base()
			mass("HairSide", { w * 0.24, hh * 1.4, d * 0.8 }, { w * 0.54, top - hh * 0.66, z + d * 0.05 }, hc, { lay = 5, edge = true })
			mass("Sweep", { w * 0.8, hh * 0.22, d * 0.2 }, { w * 0.2, top - hh * 0.06, fz + d * 0.04 }, hc, { r = { 0, 0, -12 }, lay = 7.5 })
		end
	end

	-- FACE
	if P.fem then
		for i, sx in ipairs({ -1, 1 }) do
			bar("Lash" .. i, { w * 0.2, hh * 0.05, 0.08 }, { sx * h.ex * 1.12, h.eye + hh * 0.155, fz - 0.06 }, K.BLACK, { r = { 0, 0, sx * -14 }, lay = 10 })
		end
		bar("Lips", { w * 0.24, hh * 0.08, 0.08 }, { 0, h.mouth, mz - 0.07 }, P.lips or "#D8345F", { lay = 7 })
	end
	local bc = P.beardColor or P.hair
	if P.beard == "stubble" then
		bc = K.mix(P.skin, bc, 0.4)
	end
	local jaw = P.beard == "full" or P.beard == "long" or P.beard == "stubble"
	if jaw and h.jaw then
		-- the style colours its own jaw (K.jaw)
	elseif jaw and h.flat then
		self:ell("Beard", { w * 0.88, hh * 0.5, 0.1 }, { 0, h.mouth - hh * 0.08, z }, bc, { g = G, lay = 5.5 })
		bar("BeardMouth", { w * 0.26, hh * 0.07, 0.08 }, { 0, h.mouth, mz }, "#5A2020", { lay = 8 })
		if P.beard == "long" then
			self:ell("BeardTip", { w * 0.5, hh * 0.5, 0.1 }, { 0, h.mouth - hh * 0.36, z }, bc, { g = G, lay = 5.4, edge = true })
		end
	elseif jaw then
		mass("Beard", { w * 1.05, hh * 0.3, d * 0.6 }, { 0, h.mouth - hh * 0.1, mz + d * 0.26 }, bc, { lay = 6 })
		bar("BeardMouth", { w * 0.3, hh * 0.06, 0.08 }, { 0, h.mouth, mz - d * 0.06 - 0.06 }, "#5A2020", { lay = 8 })
		if P.beard == "long" then
			mass("BeardTip", { w * 0.6, hh * 0.4, d * 0.3 }, { 0, h.mouth - hh * 0.38, mz + d * 0.12 }, bc, { lay = 6.2, edge = true })
		end
	elseif P.beard == "goatee" then
		mass("Goatee", { w * 0.34, hh * 0.18, d * 0.14 }, { 0, h.mouth - hh * 0.16, mz }, bc, { lay = 8 })
	end
	if P.beard == "mustache" or P.beard == "goatee" or P.beard == "full" or P.beard == "long" then
		bar("Mustache", { w * 0.42, hh * 0.08, 0.12 }, { 0, h.mouth + hh * 0.1, mz - 0.08 }, bc, { lay = 9 })
	end
	if P.glasses == "clear" then
		local gw, gh, t, gz = h.ex * 2 + w * 0.32, hh * 0.24, math.max(w * 0.045, 0.05), fz - d * 0.07 - 0.05
		local gc = P.glassColor or "#1A1A1E"
		bar("GlassTop", { gw, t, 0.06 }, { 0, h.eye + gh / 2, gz }, gc)
		bar("GlassBottom", { gw, t, 0.06 }, { 0, h.eye - gh / 2, gz }, gc)
		for i, x in ipairs({ -gw / 2, 0, gw / 2 }) do
			bar("GlassSide" .. i, { t, gh, 0.06 }, { x, h.eye, gz }, gc)
		end
	elseif P.glasses == "sun" then
		for i, sx in ipairs({ -1, 1 }) do
			bar("Shade" .. i, { w * 0.36, hh * 0.22, 0.08 }, { sx * w * 0.2, h.eye, fz - d * 0.07 - 0.05 }, P.glassColor or "#0C0C10")
		end
		bar("ShadeBar", { w * 0.96, hh * 0.05, 0.08 }, { 0, h.eye + hh * 0.1, fz - d * 0.07 - 0.04 }, P.glassColor or "#0C0C10")
	end

	-- MASKS
	if P.mask == "smile" or P.mask == "marsh" then
		local ww, wh, wy = w * 1.2, hh * 1.22, y + hh * 0.06
		local face
		if P.mask == "marsh" then
			self:cyl("MaskHead", "y", wh, ww * 1.08, { 0, wy, z }, K.WHITE, { g = G, edge = true, lay = 9 })
			face = z - ww * 0.54
		else
			self:cyl("MaskDisc", "z", 0.2, ww, { 0, wy, fz - 0.1 }, K.WHITE, { g = G, edge = true, lay = 9 })
			face = fz - 0.22
		end
		for i, sx in ipairs({ -1, 1 }) do
			if P.mask == "marsh" then
				bar("MaskEyeA" .. i, { w * 0.28, hh * 0.07, 0.1 }, { sx * w * 0.26, wy + hh * 0.16, face }, K.BLACK, { r = { 0, 0, 45 }, lay = 11 })
				bar("MaskEyeB" .. i, { w * 0.28, hh * 0.07, 0.1 }, { sx * w * 0.26, wy + hh * 0.16, face }, K.BLACK, { r = { 0, 0, -45 }, lay = 11 })
			else
				bar("MaskEye" .. i, { w * 0.13, hh * 0.2, 0.1 }, { sx * w * 0.22, wy + hh * 0.14, face }, K.BLACK, { lay = 11 })
			end
			bar("MaskSmile" .. i, { w * 0.24, hh * 0.07, 0.1 }, { sx * w * 0.26, wy - hh * 0.18, face }, K.BLACK, { r = { 0, 0, sx * 32 }, lay = 11 })
		end
		bar("MaskSmile", { w * 0.36, hh * 0.07, 0.1 }, { 0, wy - hh * 0.25, face }, K.BLACK, { lay = 11 })
	elseif P.mask == "cover" then
		mass("FaceCover", { w * 1.05, hh * 0.44, d * 0.66 }, { 0, h.mouth - hh * 0.02, mz + d * 0.24 }, P.maskColor or "#16161B", { lay = 9 })
	end
	if P.ears then
		local ec = P.earColor or P.hair
		for i, sx in ipairs({ -1, 1 }) do
			if P.ears == "mouse" then
				self:cyl("Ear" .. i, "z", d * 0.16, w * 0.62, { sx * w * 0.5, top + hh * 0.18, z }, ec, { g = G, lay = 3, edge = true })
			else
				local tall = P.ears == "bunny" and 1.1 or 0.5
				self:limb("Ellipsoid", "Ear" .. i, { sx * w * 0.26, top - hh * 0.05, z }, { sx * w * 0.44, top + hh * tall, z }, w * 0.3, d * 0.2, ec, { g = G, lay = 3, edge = true })
			end
		end
	end

	-- HATS (the ones the styles do not draw themselves)
	local hat, c = P.hat, P.hatColor or P.color
	local dark = K.dark(c, 0.25)
	if hat == "Beanie" then
		local lift = if self.snap then hh * 0.2 else 0 -- a cube would slide over the eyes
		self:ell("Beanie", { w * 1.18, hh * (if self.snap then 0.5 else 0.86), d * 1.2 }, { 0, top - hh * 0.03 + lift, z + d * 0.02 }, c, { g = G, lay = 6, edge = true })
		mass("BeanieFold", { w * 1.12, hh * 0.18, d * 1.12 }, { 0, top - hh * 0.12 + lift * 0.8, z }, dark, { lay = 8 })
	elseif hat == "Headset" then
		local k = "#24262E"
		if h.round and not h.flat then -- arc over the head
			local rx, ry = w * 0.6, top + hh * 0.16 - h.eye
			local last
			for i = 0, 4 do
				local a = math.pi * i / 4
				local at = { -math.cos(a) * rx, h.eye + math.sin(a) * ry, z }
				if last then
					self:limb("Block", "HeadsetBand" .. i, last, at, w * 0.08, d * 0.2, c, { g = G, extra = w * 0.03 })
				end
				last = at
			end
		elseif h.round then -- a disc behind the head reads as a band
			self:cyl("HeadsetBand", "z", d * 0.2, math.max(w, hh) * 1.26, { 0, y + hh * 0.13, z + d * 0.1 }, c, { g = G, back = true, edge = true })
		else
		self:box("HeadsetBand", { w * 1.26, hh * 0.1, d * 0.24 }, { 0, top + hh * 0.2, z }, c, { g = G, edge = true })
		for i, sx in ipairs({ -1, 1 }) do
			self:box("HeadsetArm" .. i, { w * 0.09, hh * 0.62, d * 0.24 }, { sx * w * 0.6, top - hh * 0.08, z }, c, { g = G })
		end
		end
		for i, sx in ipairs({ -1, 1 }) do
			self:cyl("HeadsetCup" .. i, "x", w * 0.2, hh * 0.46, { sx * w * 0.6, h.eye - hh * 0.05, z }, k, { g = G })
		end
		self:limb("Block", "HeadsetMic", { -w * 0.58, h.mouth + hh * 0.06, z - d * 0.1 }, { -w * 0.26, h.mouth - hh * 0.02, mz - d * 0.12 }, w * 0.07, w * 0.07, k, { g = G })
	elseif hat == "TopHat" then
		self:cyl("HatBrim", "y", hh * 0.08, w * 1.5, { 0, top + hh * 0.06, z }, c, { g = G, edge = true, lay = 8 })
		self:cyl("HatTall", "y", hh * 0.8, w * 0.95, { 0, top + hh * 0.46, z }, c, { g = G, edge = true, lay = 7 })
		self:cyl("HatRibbon", "y", hh * 0.16, w * 0.98, { 0, top + hh * 0.2, z }, P.accent, { g = G, lay = 7.5 })
	elseif hat == "Cowboy" then
		self:ell("HatBrim", { w * 2.0, hh * 0.18, d * 1.7 }, { 0, top + hh * 0.02, z }, c, { g = G, edge = true, lay = 8 })
		mass("HatCrown", { w * 0.9, hh * 0.5, d * 0.95 }, { 0, top + hh * 0.26, z }, c, { edge = true, lay = 7 })
		mass("HatBand", { w * 0.93, hh * 0.1, d * 0.98 }, { 0, top + hh * 0.12, z }, dark, { lay = 8.5 })
	elseif hat == "Chef" then
		self:cyl("HatBand", "y", hh * 0.36, w * 0.98, { 0, top + hh * 0.14, z }, K.WHITE, { g = G, edge = true, lay = 6 })
		self:ell("HatPuff", { w * 1.25, hh * 0.6, d * 1.25 }, { 0, top + hh * 0.5, z }, "#F4F4F0", { g = G, edge = true, lay = 5.5 })
	elseif hat == "Band" then
		mass("Headband", { w * 1.1, hh * 0.14, d * 1.12 }, { 0, top - hh * 0.16, z }, c, { lay = 8.5 })
	elseif hat == "Hood" then
		mass("HoodTop", { w * 1.24, hh * 0.3, d * 1.2 }, { 0, top + hh * 0.08, z + d * 0.06 }, c, { edge = true, lay = 6 })
		mass("HoodBack", { w * 1.22, hh * 1.1, d * 0.34 }, { 0, y + hh * 0.02, z + d * 0.52 }, c, { back = true, edge = true })
		for i, sx in ipairs({ -1, 1 }) do
			mass("HoodSide" .. i, { w * 0.18, hh * 1.05, d * 1.0 }, { sx * w * 0.57, y, z + d * 0.08 }, c, { edge = true, lay = 6.5 })
		end
	elseif hat == "Halo" then
		for i = 0, 5 do
			local a = i * math.pi / 3
			self:box("Halo" .. i, { w * 0.5, hh * 0.09, w * 0.13 }, { math.cos(a) * w * 0.42, top + hh * 0.46, z + math.sin(a) * w * 0.42 }, "#FFF2A0", { g = G, m = "Neon", r = { 0, 90 - i * 60, 0 } })
		end
	elseif hat == "Bubble" then -- space helmet
		self:ball("Helmet", math.max(w, hh, d) * 1.55, { 0, y + hh * 0.06, z }, "#BFE6FF", { g = G, m = "Glass", t = 0.72, lay = 14 })
		self:cyl("HelmetRing", "y", hh * 0.12, w * 1.15, { 0, y - hh * 0.55, z }, "#E8ECF4", { g = G, lay = 9 })
	end
end

-- clothes on the chest. c = { y, z = front, w, h }. Returns false when the style should draw its own print.
function Builder:chest(P, c)
	local top = P.top
	if not top then
		return false
	end
	local z = c.z
	local function plate(name, w, h, x, y, dz, color, o)
		self:box(name, { c.w * w, c.h * h, 0.08 }, { c.w * x, c.y + c.h * y, z - dz }, color, o)
	end
	if top == "suit" then
		plate("Shirt", 0.36, 1, 0, 0, 0.02, P.inner or K.WHITE)
		plate("Tie", 0.12, 0.8, 0, 0.06, 0.07, P.tie or "#B01E2E")
		for i, sx in ipairs({ -1, 1 }) do
			plate("Lapel" .. i, 0.1, 0.8, sx * 0.2, 0.1, 0.06, K.dark(P.color, 0.3), { r = { 0, 0, sx * -12 } })
		end
	elseif top == "jacket" then
		plate("Shirt", 0.42, 1, 0, 0, 0.02, P.inner or K.WHITE)
		plate("Zip1", 0.05, 1, -0.23, 0, 0.05, P.accent)
		plate("Zip2", 0.05, 1, 0.23, 0, 0.05, P.accent)
	elseif top == "jersey" then
		for i, x in ipairs({ -0.36, 0, 0.36 }) do
			plate("Stripe" .. i, 0.17, 1, x, 0, 0.02, P.inner or K.WHITE)
		end
	elseif top == "band" then
		plate("Stripe", 1.01, 0.26, 0, 0.1, 0.02, P.inner or K.WHITE)
	elseif top == "play" then
		plate("PlayPlate", 0.55, 0.42, 0, 0.12, 0.02, "#FF2A2A")
		self:wedge("PlayMark", { 0.08, c.h * 0.17, c.h * 0.17 }, { 0, c.y + c.h * 0.12, z - 0.08 }, K.WHITE, { r = { 0, 90, 0 } })
	elseif top == "bolt" then
		plate("BoltA", 0.13, 0.42, 0.05, 0.2, 0.02, P.inner or "#FFE14A", { r = { 0, 0, -24 } })
		plate("BoltB", 0.13, 0.42, -0.05, -0.08, 0.03, P.inner or "#FFE14A", { r = { 0, 0, -24 } })
	elseif top == "apron" then
		plate("Apron", 0.7, 1.05, 0, -0.06, 0.03, P.inner or K.WHITE)
		plate("ApronPocket", 0.36, 0.24, 0, -0.2, 0.07, "#D8DAE0")
	elseif top == "chain" then
		for i, sx in ipairs({ -1, 1 }) do
			plate("Chain" .. i, 0.07, 0.42, sx * 0.12, 0.28, 0.03, K.GOLD, { r = { 0, 0, sx * -30 }, m = "Metal" })
		end
		plate("Pendant", 0.17, 0.2, 0, 0.04, 0.06, P.accent, { r = { 0, 0, 45 } })
	elseif top == "stars" then
		for i, q in ipairs({ { -0.26, 0.22 }, { 0.2, 0.06 }, { -0.1, -0.24 } }) do
			plate("Star" .. i, 0.13, 0.14, q[1], q[2], 0.02, P.accent, { r = { 0, 0, 45 }, m = "Neon" })
		end
	end
	return true -- "plain" has nothing on it
end

-- what the left hand holds, p = the hand
local PROPS = {}
function PROPS.dumbbell(b, p, s)
	b:dumbbell(p, { scale = s })
end
function PROPS.boxing(b, p, s)
	b:ell("Glove", { 1.05 * s, 1.0 * s, 1.1 * s }, p, "#D8202E")
	b:box("GloveCuff", { 0.8 * s, 0.24 * s, 0.8 * s }, { p[1], p[2] + 0.5 * s, p[3] }, K.WHITE)
end
function PROPS.mic(b, p, s)
	b:cyl("MicStick", "y", 0.8 * s, 0.2 * s, { p[1], p[2] + 0.1, p[3] - 0.35 * s }, "#22242C")
	b:ball("MicHead", 0.42 * s, { p[1], p[2] + 0.1 + 0.52 * s, p[3] - 0.35 * s }, "#B9BEC6", { m = "Metal" })
end
function PROPS.pad(b, p, s)
	b:box("Gamepad", { 0.95 * s, 0.5 * s, 0.24 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#22242C")
	b:ball("PadStick", 0.24 * s, { p[1] - 0.26 * s, p[2], p[3] - 0.6 * s }, "#FF3C5A")
	b:ball("PadStick2", 0.24 * s, { p[1] + 0.26 * s, p[2], p[3] - 0.6 * s }, "#4DB8FF")
end
function PROPS.burger(b, p, s)
	local z = p[3] - 0.45 * s
	b:ell("BunTop", { 0.95 * s, 0.5 * s, 0.95 * s }, { p[1], p[2] + 0.22 * s, z }, "#E09A45")
	b:cyl("Patty", "y", 0.18 * s, 1.0 * s, { p[1], p[2] + 0.04 * s, z }, "#5E3319")
	b:cyl("Bun", "y", 0.2 * s, 0.9 * s, { p[1], p[2] - 0.14 * s, z }, "#E09A45")
end
function PROPS.pan(b, p, s)
	b:box("PanGrip", { 0.16 * s, 0.16 * s, 0.7 * s }, { p[1], p[2], p[3] - 0.4 * s }, "#22242C")
	b:cyl("Pan", "y", 0.16 * s, 1.15 * s, { p[1], p[2], p[3] - 1.2 * s }, "#33363F", { m = "Metal" })
	b:ell("Egg", { 0.5 * s, 0.2 * s, 0.5 * s }, { p[1], p[2] + 0.1 * s, p[3] - 1.2 * s }, "#FFD23F")
end
function PROPS.egg(b, p, s)
	b:ell("Egg", { 0.6 * s, 0.8 * s, 0.6 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#FFF3DC")
end
function PROPS.coffee(b, p, s)
	b:cyl("Cup", "y", 0.75 * s, 0.5 * s, { p[1], p[2] + 0.1, p[3] - 0.4 * s }, K.WHITE)
	b:cyl("CupSleeve", "y", 0.3 * s, 0.54 * s, { p[1], p[2] + 0.1, p[3] - 0.4 * s }, "#8A5A33")
end
function PROPS.football(b, p, s)
	b:ball("Football", 0.95 * s, { p[1], p[2] - 0.2 * s, p[3] - 0.55 * s }, K.WHITE)
	b:ball("FootballSpot", 0.4 * s, { p[1] + 0.1 * s, p[2] - 0.1 * s, p[3] - 0.86 * s }, K.BLACK)
end
function PROPS.basketball(b, p, s)
	b:ball("Basketball", 1.0 * s, { p[1], p[2] - 0.2 * s, p[3] - 0.55 * s }, "#E8702A")
end
function PROPS.guitar(b, p, s)
	b:ell("GuitarBody", { 1.0 * s, 1.2 * s, 0.3 * s }, { p[1], p[2] - 0.2 * s, p[3] - 0.45 * s }, "#C8452C")
	b:box("GuitarNeck", { 0.2 * s, 1.7 * s, 0.16 * s }, { p[1], p[2] + 1.0 * s, p[3] - 0.45 * s }, "#4A2C18")
	b:box("GuitarHead", { 0.34 * s, 0.4 * s, 0.18 * s }, { p[1], p[2] + 1.95 * s, p[3] - 0.45 * s }, "#1C1A20")
end
function PROPS.violin(b, p, s)
	b:ell("Violin", { 0.7 * s, 1.0 * s, 0.24 * s }, { p[1], p[2] - 0.1 * s, p[3] - 0.45 * s }, "#A8562A")
	b:box("ViolinNeck", { 0.14 * s, 0.9 * s, 0.12 * s }, { p[1], p[2] + 0.75 * s, p[3] - 0.45 * s }, "#1C1A20")
end
function PROPS.sword(b, p, s)
	b:box("Blade", { 0.26 * s, 1.7 * s, 0.14 * s }, { p[1], p[2] + 1.0 * s, p[3] - 0.45 * s }, "#5CE0E6")
	b:box("Guard", { 0.7 * s, 0.16 * s, 0.2 * s }, { p[1], p[2] + 0.15 * s, p[3] - 0.45 * s }, "#5A4632")
end
function PROPS.pickaxe(b, p, s)
	b:box("Handle", { 0.18 * s, 1.7 * s, 0.18 * s }, { p[1], p[2] + 0.4 * s, p[3] - 0.45 * s }, "#7A5230")
	b:box("Pick", { 1.3 * s, 0.24 * s, 0.22 * s }, { p[1], p[2] + 1.2 * s, p[3] - 0.45 * s }, "#5CE0E6")
end
function PROPS.cash(b, p, s)
	b:box("Cash", { 0.9 * s, 0.5 * s, 0.3 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#3FA85A")
	b:box("CashBand", { 0.24 * s, 0.54 * s, 0.34 * s }, { p[1], p[2], p[3] - 0.45 * s }, K.WHITE)
end
function PROPS.gem(b, p, s)
	b:box("Gem", { 0.55 * s, 0.55 * s, 0.4 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#7FE8FF", { m = "Neon", r = { 0, 0, 45 } })
end
function PROPS.book(b, p, s)
	b:box("Book", { 0.75 * s, 0.95 * s, 0.24 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#2F5FC0")
	b:box("BookMark", { 0.4 * s, 0.12 * s, 0.28 * s }, { p[1], p[2] + 0.2 * s, p[3] - 0.45 * s }, K.GOLD)
end
function PROPS.bottle(b, p, s)
	b:cyl("Bottle", "y", 0.95 * s, 0.42 * s, { p[1], p[2] + 0.1, p[3] - 0.4 * s }, "#FF4FA3")
	b:cyl("BottleCap", "y", 0.18 * s, 0.26 * s, { p[1], p[2] + 0.1 + 0.55 * s, p[3] - 0.4 * s }, K.BLACK)
end
function PROPS.flask(b, p, s)
	b:ball("Flask", 0.7 * s, { p[1], p[2] - 0.05 * s, p[3] - 0.45 * s }, "#5CF29A", { m = "Neon" })
	b:cyl("FlaskNeck", "y", 0.5 * s, 0.24 * s, { p[1], p[2] + 0.45 * s, p[3] - 0.45 * s }, "#DFF3FF")
end
function PROPS.camera(b, p, s)
	b:box("Camera", { 0.9 * s, 0.6 * s, 0.4 * s }, { p[1], p[2], p[3] - 0.45 * s }, "#22242C")
	b:cyl("CameraLens", "z", 0.35 * s, 0.42 * s, { p[1], p[2], p[3] - 0.75 * s }, "#6C8CC8")
end
function PROPS.brush(b, p, s)
	b:cyl("Brush", "y", 0.8 * s, 0.14 * s, { p[1], p[2] + 0.1, p[3] - 0.4 * s }, "#22242C")
	b:ell("BrushTip", { 0.34 * s, 0.42 * s, 0.34 * s }, { p[1], p[2] + 0.65 * s, p[3] - 0.4 * s }, "#FF8FC0")
end
function PROPS.bag(b, p, s)
	b:box("Bag", { 0.9 * s, 0.75 * s, 0.4 * s }, { p[1], p[2] - 0.5 * s, p[3] }, "#E8508A")
	b:box("BagStrap", { 0.5 * s, 0.3 * s, 0.12 * s }, { p[1], p[2] - 0.05 * s, p[3] }, K.GOLD)
end
function PROPS.box(b, p, s)
	b:box("Parcel", { 0.95 * s, 0.85 * s, 0.85 * s }, { p[1], p[2], p[3] - 0.65 * s }, "#C08A4E")
	b:box("ParcelTape", { 0.22 * s, 0.88 * s, 0.88 * s }, { p[1], p[2], p[3] - 0.65 * s }, "#F1E3C0")
end
function PROPS.bird(b, p, s)
	b:ell("Bird", { 0.55 * s, 0.75 * s, 0.6 * s }, { p[1], p[2] + 0.35 * s, p[3] - 0.35 * s }, "#5AC8FA")
	b:ball("BirdBeak", 0.2 * s, { p[1], p[2] + 0.5 * s, p[3] - 0.68 * s }, "#FFB81C")
end
function PROPS.trophy(b, p, s)
	b:ell("Trophy", { 0.75 * s, 0.8 * s, 0.75 * s }, { p[1], p[2] + 0.5 * s, p[3] - 0.45 * s }, K.GOLD, { m = "Metal" })
	b:cyl("TrophyBase", "y", 0.4 * s, 0.4 * s, { p[1], p[2], p[3] - 0.45 * s }, K.GOLD, { m = "Metal" })
end

function PROPS.cake(b, p, s)
	b:cyl("Cake", "y", 0.5 * s, 0.95 * s, { p[1], p[2], p[3] - 0.5 * s }, "#FFE6EE")
	b:cyl("CakeTop", "y", 0.14 * s, 0.98 * s, { p[1], p[2] + 0.28 * s, p[3] - 0.5 * s }, "#FF7FAE")
	b:ball("Cherry", 0.24 * s, { p[1], p[2] + 0.42 * s, p[3] - 0.5 * s }, "#D8202E")
end
function PROPS.disc(b, p, s)
	b:cyl("Disc", "z", 0.14 * s, 1.0 * s, { p[1], p[2], p[3] - 0.5 * s }, "#1C1C22")
	b:cyl("DiscLabel", "z", 0.18 * s, 0.4 * s, { p[1], p[2], p[3] - 0.5 * s }, "#C850DC")
end
function PROPS.globe(b, p, s)
	b:ball("Globe", 0.9 * s, { p[1], p[2] + 0.1 * s, p[3] - 0.5 * s }, "#E8B878")
	b:cyl("GlobeRing", "y", 0.08 * s, 1.35 * s, { p[1], p[2] + 0.1 * s, p[3] - 0.5 * s }, "#FFE6B4")
end
function PROPS.bolt(b, p, s)
	b:box("Taser", { 0.36 * s, 0.7 * s, 0.4 * s }, { p[1], p[2], p[3] - 0.4 * s }, "#22242C")
	b:box("Spark", { 0.4 * s, 0.4 * s, 0.12 * s }, { p[1], p[2] + 0.55 * s, p[3] - 0.45 * s }, "#78E6FF", { m = "Neon", r = { 0, 0, 45 } })
end
function PROPS.rope(b, p, s)
	b:cyl("Rope", "z", 0.3 * s, 0.95 * s, { p[1], p[2] - 0.3 * s, p[3] - 0.3 * s }, "#E8B43C")
	b:cyl("RopeHole", "z", 0.34 * s, 0.5 * s, { p[1], p[2] - 0.3 * s, p[3] - 0.3 * s }, "#5A4632")
end
function PROPS.skateboard(b, p, s)
	b:box("Board", { 0.55 * s, 2.0 * s, 0.14 * s }, { p[1] - 0.1 * s, p[2], p[3] - 0.35 * s }, "#E0A050")
	for i, dy in ipairs({ -0.65, 0.65 }) do
		b:cyl("Wheels" .. i, "x", 0.6 * s, 0.24 * s, { p[1] - 0.1 * s, p[2] + dy * s, p[3] - 0.52 * s }, K.WHITE)
	end
end

-- o.scale = size of the prop for this style's hand
function Builder:prop(P, p, o)
	local f = PROPS[P.prop]
	if f then
		f(self, p, o and o.scale or 1)
	end
end

-- the style's own hair is used unless the look asks for a haircut or wears a hat that hides it
function K.ownHair(P)
	return (P.hairStyle == nil or P.hairStyle == "own") and not COVERS[P.hat]
end

-- jaw colour for styles that paint the beard on the jaw itself
function K.jaw(P)
	if P.beard == "full" or P.beard == "long" then
		return P.beardColor or P.hair
	elseif P.beard == "stubble" then
		return K.mix(P.skin, P.beardColor or P.hair, 0.4)
	end
	return P.skin
end

function K.new(material)
	return setmetatable({ parts = {}, material = material or "SmoothPlastic", lay = 10 }, Builder)
end
-- skip = name prefixes of small details the game leaves out (P.lite): bases show dozens of figures at once
function K.finish(b, P, style, skip)
	if P.lite and skip then
		local kept = {}
		for _, ps in ipairs(b.parts) do
			local drop = false
			for _, prefix in ipairs(skip) do
				if string.sub(ps.n, 1, #prefix) == prefix then
					drop = true
					break
				end
			end
			if not drop then
				table.insert(kept, ps)
			end
		end
		b.parts = kept
	end
	return { id = style .. "_" .. P.id, title = P.name, parts = b.parts }
end

return K
