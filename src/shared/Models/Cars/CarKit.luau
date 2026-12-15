--!nonstrict
-- CarKit: shared building blocks for procedural car models (PartSpec format, see ../ModelSpec.luau).
-- Read docs/car-modeling.md first. Coordinates: ground y=0, front = -Z, right = +X, studs.
--
-- Roblox shape facts the kit relies on:
--   Cylinder axis = local X.          Axis along Z: r = {0, 90, 0}.  Axis along Y: r = {0, 0, 90}.
--   WedgePart: full bottom, tall face at +Z, slope runs down toward -Z (slope normal = up & -Z).
--     r={0,180,0} slope faces +Z (rear); r={0,90,0} slope faces -X; r={0,-90,0} slope faces +X.
--   Rotations are CFrame.Angles(rx, ry, rz) in degrees (matrix Rx*Ry*Rz). Rotation about X by +a
--   tilts a part's top toward +Z (backwards) - e.g. a windshield is r = {+a, 0, 0}.
local K = {}

----------------------------------------------------------------------------- colours
local function hx(c)
	c = c:gsub("#", "")
	return tonumber(c:sub(1, 2), 16), tonumber(c:sub(3, 4), 16), tonumber(c:sub(5, 6), 16)
end
local function toHex(r, g, b)
	local function cl(v)
		return math.max(0, math.min(255, math.floor(v + 0.5)))
	end
	return string.format("#%02x%02x%02x", cl(r), cl(g), cl(b))
end
-- shade("#ff0000", 0.8) darker, 1.2 lighter
function K.shade(c, f)
	local r, g, b = hx(c)
	if f > 1 then
		local t = f - 1
		return toHex(r + (255 - r) * t, g + (255 - g) * t, b + (255 - b) * t)
	end
	return toHex(r * f, g * f, b * f)
end
function K.mix(a, b, t)
	local r1, g1, b1 = hx(a)
	local r2, g2, b2 = hx(b)
	return toHex(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
end

-- shared palette (use these so all cars read as one family)
K.C = {
	tyre = "#1c1c20",
	sidewall = "#2b2b31",
	black = "#141418",
	trim = "#22232a", -- black plastic trim, grilles, bumpers' lower parts
	chrome = "#d9dde3",
	steel = "#9aa1aa",
	glass = "#1d2a38",
	head = "#f4f8ff", -- headlight lens (Neon)
	drl = "#cfefff",
	tail = "#ff2233", -- tail light (Neon)
	amber = "#ffa31a", -- indicators (Neon)
	reverse = "#fff6e8",
	interior = "#2c2d33",
	seat = "#3a3b44",
	plate = "#f2f2ea",
}
K.GLASS_T = 0.35

----------------------------------------------------------------------------- builder
-- local b = K.new() ; b:P(name, shape, {sx,sy,sz}, {x,y,z}, colour, material?, {rx,ry,rz}?, transparency?, group?)
local B = {}
B.__index = B
function K.new(defaultGroup)
	return setmetatable({ parts = {}, group = defaultGroup or "body" }, B)
end
local function r3(v)
	return math.floor(v * 1000 + 0.5) / 1000
end
function B:P(n, s, size, p, c, m, r, t, g)
	local part = {
		n = n,
		s = s or "Block",
		size = { r3(size[1]), r3(size[2]), r3(size[3]) },
		p = { r3(p[1]), r3(p[2]), r3(p[3]) },
		c = c or "#a3a2a5",
		m = m or "SmoothPlastic",
		g = g or self.group,
	}
	if r and (r[1] ~= 0 or r[2] ~= 0 or r[3] ~= 0) then
		part.r = { r3(r[1]), r3(r[2]), r3(r[3]) }
	end
	if t and t > 0 then
		part.t = t
	end
	-- degenerate parts (zero/negative size from a generator's arithmetic) are dropped
	if size[1] < 0.01 or size[2] < 0.01 or size[3] < 0.01 then
		return part
	end
	table.insert(self.parts, part)
	return part
end
-- mirrored helper: fn(sx) is called with sx = -1 then +1
function K.sym(fn)
	fn(-1)
	fn(1)
end
function B:spec(id, title, extra)
	local s = { id = id, title = title, parts = self.parts }
	if extra then
		for k, v in pairs(extra) do
			s[k] = v
		end
	end
	return s
end

----------------------------------------------------------------------------- primitives
-- Cylinder along Z (length = len along Z), e.g. rounded edges running front-to-back, round tanks.
function B:cylZ(n, len, d, p, c, m, g)
	return self:P(n, "Cylinder", { len, d, d }, p, c, m, { 0, 90, 0 }, nil, g)
end
-- Cylinder along X (wheels, axles, round lights facing sideways)
function B:cylX(n, len, d, p, c, m, g)
	return self:P(n, "Cylinder", { len, d, d }, p, c, m, nil, nil, g)
end
-- Cylinder along Y (vertical: exhaust stacks, posts, filler caps)
function B:cylY(n, len, d, p, c, m, g)
	return self:P(n, "Cylinder", { len, d, d }, p, c, m, { 0, 0, 90 }, nil, g)
end

-- Box whose 4 edges running along Z are rounded with radius rad (cross-section = rounded rectangle).
-- size = {w, h, len}. Great for hoods, roofs, tanks, bus bodies. Parts: 2 blocks + 4 cylinders.
function B:roundBoxZ(n, size, p, rad, c, m, g)
	local w, h, l = size[1], size[2], size[3]
	rad = math.min(rad, w / 2, h / 2)
	self:P(n, "Block", { w - 2 * rad, h, l }, p, c, m, nil, nil, g)
	self:P(n .. "Side", "Block", { w, h - 2 * rad, l }, p, c, m, nil, nil, g)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			self:cylZ(n .. "Edge", l, 2 * rad, { p[1] + sx * (w / 2 - rad), p[2] + sy * (h / 2 - rad), p[3] }, c, m, g)
		end
	end
end
-- Same but the rounded edges run along X (cross-section in the Y-Z plane): bumpers, nose, tail.
function B:roundBoxX(n, size, p, rad, c, m, g)
	local w, h, l = size[1], size[2], size[3]
	rad = math.min(rad, l / 2, h / 2)
	self:P(n, "Block", { w, h, l - 2 * rad }, p, c, m, nil, nil, g)
	self:P(n .. "Cap", "Block", { w, h - 2 * rad, l }, p, c, m, nil, nil, g)
	for _, sz in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			self:cylX(n .. "Edge", w, 2 * rad, { p[1], p[2] + sy * (h / 2 - rad), p[3] + sz * (l / 2 - rad) }, c, m, g)
		end
	end
end
-- Only the two TOP edges along Z rounded (flat bottom): body shoulders, cab roofs.
function B:roundTopZ(n, size, p, rad, c, m, g)
	local w, h, l = size[1], size[2], size[3]
	rad = math.min(rad, w / 2, h)
	self:P(n, "Block", { w, h - rad, l }, { p[1], p[2] - rad / 2, p[3] }, c, m, nil, nil, g)
	self:P(n .. "Top", "Block", { w - 2 * rad, rad, l }, { p[1], p[2] + h / 2 - rad / 2, p[3] }, c, m, nil, nil, g)
	for _, sx in ipairs({ -1, 1 }) do
		self:cylZ(n .. "Edge", l, 2 * rad, { p[1] + sx * (w / 2 - rad), p[2] + h / 2 - rad, p[3] }, c, m, g)
	end
end

-- Chamfer strip: a wedge running along Z that bevels the top-outer edge of a box (side = -1 left, +1 right).
-- (x,y,z) = the corner edge's position (outer-top edge of the box), size = chamfer width/height.
function B:chamferZ(n, side, len, cw, ch, edge, c, m, g)
	-- wedge slope must face outward/up: slope faces -X with r={0,90,0}, +X with r={0,-90,0}
	-- after rotation local Z (wedge length) maps to X, so wedge size = {len, ch, cw}
	self:P(n, "Wedge", { len, ch, cw }, { edge[1] - side * cw / 2, edge[2] + ch / 2, edge[3] }, c, m, { 0, side < 0 and 90 or -90, 0 }, nil, g)
end

----------------------------------------------------------------------------- wheels
-- K.wheel(b, {x,y,z, r, w, side=-1|1, style, rim, tyre, group, dual, name})
-- style: "alloy5" (5 spokes), "sport" (10 thin spokes + red caliper), "steel" (dished steel + hubcap),
--        "truck" (deep steel disc w/ 8 holes ring + hub), "offroad" (chunky tread + 6 spoke beadlock)
-- dual = true: rear truck dual wheels (two tyres side by side, outer one gets the rim face).
-- y should equal r (wheel touching ground) unless the car is lowered/lifted on purpose.
function K.wheel(b, o)
	local x, y, z, r, w, sx = o.x, o.y or o.r, o.z, o.r, o.w, o.side or (o.x < 0 and -1 or 1)
	local style = o.style or "alloy5"
	local g = o.group or "wheel"
	local tag = o.name or ((z < 0 and "F" or "R") .. (sx < 0 and "L" or "R"))
	local rimC = o.rim or K.C.chrome
	local tyreC = o.tyre or K.C.tyre
	local d = 2 * r
	local tyres = { x }
	if o.dual then
		tyres = { x - sx * (w / 2 + 0.05), x + sx * (w / 2 + 0.05) }
	end
	for i, tx in ipairs(tyres) do
		b:cylX("Tyre" .. tag .. i, w, d, { tx, y, z }, tyreC, "SmoothPlastic", g)
		-- tread shoulder ring: slightly narrower, gives the tyre a rounded profile from 3/4 view
		b:cylX("Shoulder" .. tag .. i, w + 0.08, d * 0.93, { tx, y, z }, K.shade(tyreC, 1.06), "SmoothPlastic", g)
	end
	local ox = tyres[#tyres] -- outer tyre centre
	local face = ox + sx * (w / 2) -- outer face of the tyre
	local rimD = d * (o.rimRatio or (style == "truck" and 0.6 or style == "offroad" and 0.56 or 0.66))
	-- sidewall (dark ring between tread and rim)
	b:cylX("Sidewall" .. tag, 0.06, d * 0.88, { face + sx * 0.03, y, z }, K.C.sidewall, "SmoothPlastic", g)
	if style == "offroad" then
		-- chunky tread blocks around the circumference
		local n = 14
		for i = 0, n - 1 do
			local a = i * 360 / n
			local ar = math.rad(a)
			for _, tx in ipairs(tyres) do
				b:P("Tread" .. tag, "Block", { w + 0.1, 0.22, d * 0.2 }, { tx, y + math.cos(ar) * (r - 0.02), z + math.sin(ar) * (r - 0.02) }, tyreC, "SmoothPlastic", { a, 0, 0 }, nil, g)
			end
		end
	end
	-- rim: bright lip disc, darker recessed dish on top of it (leaves a bright outer ring), spokes above the dish
	b:cylX("RimLip" .. tag, 0.1, rimD, { face + sx * 0.05, y, z }, rimC, "Metal", g)
	b:cylX("RimDish" .. tag, 0.08, rimD * 0.84, { face + sx * 0.08, y, z }, K.shade(rimC, 0.32), "Metal", g)
	local spokeX = face + sx * 0.13
	if style == "sport" then
		-- brake disc + caliper visible through spokes
		b:cylX("Disc" .. tag, 0.06, rimD * 0.72, { face + sx * 0.09, y, z }, "#5d6066", "Metal", g)
		b:P("Caliper" .. tag, "Block", { 0.14, rimD * 0.28, rimD * 0.16 }, { face + sx * 0.11, y + rimD * 0.24, z + (z < 0 and 1 or -1) * rimD * 0.14 }, o.caliper or "#e0262d", "SmoothPlastic", { z < 0 and -25 or 25, 0, 0 }, nil, g)
	end
	local function spokes(n, thick, width, len, col)
		for i = 0, n - 1 do
			local a = i * 360 / n + (o.spokeRot or 0)
			local ar = math.rad(a)
			b:P("Spoke" .. tag, "Block", { thick, len, width }, { spokeX, y + math.cos(ar) * len / 2, z + math.sin(ar) * len / 2 }, col, "Metal", { a, 0, 0 }, nil, g)
		end
	end
	if style == "alloy5" then
		spokes(5, 0.08, rimD * 0.17, rimD * 0.46, rimC)
	elseif style == "sport" then
		spokes(10, 0.07, rimD * 0.07, rimD * 0.47, rimC)
	elseif style == "offroad" then
		spokes(6, 0.1, rimD * 0.2, rimD * 0.45, rimC)
		b:cylX("Beadlock" .. tag, 0.06, rimD * 1.08, { face + sx * 0.03, y, z }, K.shade(rimC, 0.6), "Metal", g)
	elseif style == "steel" then
		b:cylX("Hubcap" .. tag, 0.12, rimD * 0.62, { face + sx * 0.13, y, z }, o.hubcap or K.C.chrome, "Metal", g)
	elseif style == "truck" then
		b:cylX("Disc" .. tag, 0.08, rimD * 0.9, { face + sx * 0.1, y, z }, rimC, "Metal", g)
		local n = 8
		for i = 0, n - 1 do
			local ar = math.rad(i * 360 / n)
			b:cylX("Hole" .. tag, 0.1, rimD * 0.13, { face + sx * 0.12, y + math.cos(ar) * rimD * 0.3, z + math.sin(ar) * rimD * 0.3 }, K.C.black, "SmoothPlastic", g)
		end
	end
	-- hub + lug nuts
	local hubD = rimD * (style == "truck" and 0.36 or 0.26)
	b:cylX("Hub" .. tag, 0.16, hubD, { face + sx * 0.17, y, z }, o.hub or K.shade(rimC, 0.85), "Metal", g)
	if style ~= "steel" then
		local n = style == "truck" and 10 or 5
		for i = 0, n - 1 do
			local ar = math.rad(i * 360 / n)
			b:cylX("Lug" .. tag, 0.08, hubD * 0.18, { face + sx * 0.25, y + math.cos(ar) * hubD * 0.33, z + math.sin(ar) * hubD * 0.33 }, K.C.steel, "Metal", g)
		end
	else
		b:cylX("Hub" .. tag, 0.1, hubD * 0.5, { face + sx * 0.2, y, z }, K.C.steel, "Metal", g)
	end
end

-- Positions all wheels: axles = { {z=..., style?, dual?}, ... }, track = x of wheel centre.
function K.wheels(b, track, r, w, axles, common)
	for _, ax in ipairs(axles) do
		for _, sx in ipairs({ -1, 1 }) do
			local o = {}
			for k, v in pairs(common or {}) do
				o[k] = v
			end
			for k, v in pairs(ax) do
				o[k] = v
			end
			o.x, o.z, o.r, o.w, o.side = sx * track, ax.z, ax.r or r, ax.w or w, sx
			o.y = ax.y or common and common.y or o.r
			K.wheel(b, o)
		end
	end
end

----------------------------------------------------------------------------- body sides with real wheel arches
-- Lower body block (full width) from yBottom to yTop, z from zFront (negative) to zRear, with round arch
-- cut-outs above each wheel. arches = { {z=cz, y=cy (wheel centre), R=arch radius (wheel r + 0.2..0.4)} }.
-- Inside each arch a recessed dark wheel well is added so you never see through the car.
-- slices = number of vertical steps per arch (8..12 looks round once the arch lip covers the steps).
function K.lowerBody(b, o)
	local W, y0, y1, zF, zR = o.w, o.yBottom, o.yTop, o.zFront, o.zRear
	local col, mat = o.color, o.mat or "SmoothPlastic"
	local slices = o.slices or 10
	local name = o.name or "Lower"
	local arches = {}
	for _, a in ipairs(o.arches) do
		table.insert(arches, a)
	end
	table.sort(arches, function(p, q)
		return p.z < q.z
	end)
	local function block(z0, z1, yb)
		if z1 - z0 > 0.001 and y1 - yb > 0.001 then
			b:P(name, "Block", { W, y1 - yb, z1 - z0 }, { 0, (y1 + yb) / 2, (z0 + z1) / 2 }, col, mat)
		end
	end
	local cursor = zF
	for _, a in ipairs(arches) do
		local R = a.R
		block(cursor, a.z - R, y0)
		-- arch slices: each slice spans dz; its bottom is the arch curve at the slice's outer edge
		for i = 0, slices - 1 do
			local z0 = a.z - R + i * 2 * R / slices
			local z1 = z0 + 2 * R / slices
			local zi = math.min(math.abs(z0 - a.z), math.abs(z1 - a.z))
			local zm = (z0 < a.z and z1 > a.z) and 0 or zi -- slice containing the top
			local yb = a.y + math.sqrt(math.max(0, R * R - zm * zm))
			yb = math.max(yb, y0)
			block(z0, z1, math.min(yb, y1))
		end
		-- dark wheel well (recessed 0.15 from the side so it never z-fights)
		local wellTop = math.min(a.y + R, y1) - 0.02
		local wellBottom = math.min(y0, a.y - 0.2)
		b:P(name .. "Well", "Block", { W - 0.3, wellTop - wellBottom, 2 * R - 0.05 }, { 0, (wellTop + wellBottom) / 2, a.z }, o.wellColor or "#0d0d10", "SmoothPlastic")
		cursor = a.z + R
	end
	block(cursor, zR, y0)
end

-- Rounded arch lip / fender flare following the arch: radial segments over the wheel (side = -1/+1).
-- from/to = angles in degrees from vertical (negative = toward front), default -88..88.
function K.archLip(b, o)
	local x, cy, cz, R = o.x, o.y, o.z, o.R
	local w, th = o.width or 0.35, o.thick or 0.2
	local a0, a1 = o.from or -88, o.to or 88
	local n = o.segments or 9
	local step = (a1 - a0) / n
	local segLen = 2 * (R + th) * math.tan(math.rad(step / 2)) + 0.04
	for i = 0, n - 1 do
		local a = a0 + (i + 0.5) * step
		local ar = math.rad(a)
		local rr = R + th / 2
		b:P(o.name or "ArchLip", "Block", { w, th, segLen }, { x, cy + math.cos(ar) * rr, cz + math.sin(ar) * rr }, o.color, o.mat or "SmoothPlastic", { a, 0, 0 }, nil, o.group)
	end
end

----------------------------------------------------------------------------- lights & details
-- Rectangular lamp facing front (dir=-1) or rear (dir=+1): dark housing + glowing lens (+ optional inner DRL bar).
function K.lamp(b, o)
	local x, y, z, w, h, dir = o.x, o.y, o.z, o.w, o.h, o.dir or -1
	b:P((o.name or "Lamp") .. "Housing", "Block", { w + 0.16, h + 0.16, 0.12 }, { x, y, z }, o.housing or K.C.black, "SmoothPlastic", o.r)
	b:P((o.name or "Lamp"), "Block", { w, h, 0.1 }, { x, y, z + dir * 0.04 }, o.color or (dir < 0 and K.C.head or K.C.tail), "Neon", o.r)
	if o.drl then
		b:P((o.name or "Lamp") .. "DRL", "Block", { w * 0.9, 0.08, 0.1 }, { x, y - h / 2 - 0.12, z + dir * 0.04 }, K.C.drl, "Neon", o.r)
	end
end
-- Round lamp (cylinder along Z) with chrome bezel, facing front (dir=-1) or rear (+1).
function K.roundLamp(b, o)
	local x, y, z, d, dir = o.x, o.y, o.z, o.d, o.dir or -1
	b:cylZ((o.name or "Lamp") .. "Bezel", 0.14, d + 0.18, { x, y, z }, o.bezel or K.C.chrome, "Metal")
	b:cylZ(o.name or "Lamp", 0.12, d, { x, y, z + dir * 0.04 }, o.color or (dir < 0 and K.C.head or K.C.tail), "Neon")
end
-- Side mirror (side=-1/+1) on a stalk at (x,y,z) where x = body side surface.
function K.mirror(b, x, y, z, side, col, scale)
	local s = scale or 1
	b:P("MirrorArm", "Block", { 0.35 * s, 0.12 * s, 0.25 * s }, { x + side * 0.15 * s, y, z }, K.C.trim)
	b:P("Mirror", "Block", { 0.25 * s, 0.45 * s, 0.6 * s }, { x + side * 0.42 * s, y + 0.1 * s, z + 0.05 * s }, col or K.C.trim)
	b:P("MirrorGlass", "Block", { 0.2 * s, 0.35 * s, 0.04 }, { x + side * 0.42 * s, y + 0.1 * s, z + 0.36 * s }, "#9fb4c8", "Glass")
end
-- Door handle (flat bar on the side surface x)
function K.handle(b, x, y, z, side)
	b:P("DoorHandle", "Block", { 0.06, 0.12, 0.55 }, { x + side * 0.03, y, z }, K.C.chrome, "Metal")
end
-- License plate facing front (dir=-1) or rear (+1)
function K.plate(b, y, z, dir, w)
	w = w or 1.6
	b:P("Plate", "Block", { w, 0.42, 0.06 }, { 0, y, z + dir * 0.03 }, K.C.plate)
	b:P("PlateText", "Block", { w * 0.7, 0.14, 0.04 }, { 0, y, z + dir * 0.07 }, "#2a3a6a")
end
-- Seat facing -Z. (x, floorY, z) = centre of cushion footprint.
function K.seat(b, x, y, z, col, s)
	s = s or 1
	col = col or K.C.seat
	b:P("SeatCushion", "Block", { 1.5 * s, 0.45 * s, 1.5 * s }, { x, y + 0.22 * s, z }, col, "Fabric", nil, nil, "interior")
	b:P("SeatBack", "Block", { 1.5 * s, 1.9 * s, 0.4 * s }, { x, y + 1.25 * s, z + 0.75 * s }, col, "Fabric", { 12, 0, 0 }, nil, "interior")
	b:P("Headrest", "Block", { 0.9 * s, 0.5 * s, 0.32 * s }, { x, y + 2.45 * s, z + 0.98 * s }, K.shade(col, 0.85), "Fabric", { 12, 0, 0 }, nil, "interior")
end
-- Steering wheel in front of a driver seat at (x, y, z): ring + hub, tilted toward the driver.
function K.steering(b, x, y, z, s)
	s = s or 1
	b:P("SteeringWheel", "Cylinder", { 0.12, 1.15 * s, 1.15 * s }, { x, y, z }, K.C.black, "SmoothPlastic", { -25, 90, 0 }, nil, "interior")
	b:P("SteeringHub", "Cylinder", { 0.16, 0.45 * s, 0.45 * s }, { x, y, z + 0.03 }, "#3a3b42", "SmoothPlastic", { -25, 90, 0 }, nil, "interior")
	b:P("SteeringColumn", "Block", { 0.2, 0.2, 1.0 * s }, { x, y - 0.2, z - 0.45 * s }, K.C.black, "SmoothPlastic", { -25, 0, 0 }, nil, "interior")
end
-- Dashboard across the cabin at z (front of cabin), top at y.
function K.dash(b, w, y, z, col)
	b:P("Dash", "Block", { w, 0.9, 1.2 }, { 0, y - 0.45, z }, col or K.C.interior, "SmoothPlastic", nil, nil, "interior")
	b:P("DashTop", "Block", { w, 0.12, 1.3 }, { 0, y + 0.02, z - 0.05 }, K.C.black, "SmoothPlastic", { -6, 0, 0 }, nil, "interior")
end
-- Glass pane helper (uses the shared tint & transparency). shape = "Block" (default) or "Wedge".
function K.glass(b, n, size, p, r, tint, shape)
	return b:P(n, shape or "Block", size, p, tint or K.C.glass, "Glass", r, K.GLASS_T, "glass")
end

----------------------------------------------------------------------------- QA
-- Returns a dims table for VehicleService wiring + a parts count. Use as spec.dims.
function K.dims(o)
	return { WheelR = o.r, WheelW = o.w, Track = o.track, Axles = o.axles, Length = o.length, Width = o.width, Height = o.height }
end

return K
