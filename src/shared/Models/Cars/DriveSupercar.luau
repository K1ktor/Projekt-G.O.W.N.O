--!nonstrict
-- "Sponsor Supercar" (garage car, id "sports") — drivable body for VehicleService.
-- Low, wide mid-engine race-bred supercar with a central driving position under a glass bubble canopy,
-- raised front fender pods, rear haunches, a flat crate deck over the engine and a big swan-neck wing.
-- Covered in fictional sponsor decals (coloured panels + pseudo-text bars, a race-number roundel).
-- Physics (VehicleService SPECS "sports", do not change): WheelR 1.35, WheelW 1.3, wheel x ±3.3, z ±3.5,
-- chassis box x ±2.4, y 0.9..1.8, z ±5 (hidden inside the body). Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Sponsor Supercar", category = "garage" }

local sqrt, rad, deg, atan2, cos, sin = math.sqrt, math.rad, math.deg, math.atan2, math.cos, math.sin

-- Block with round wheel-arch cut-outs at any x. o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, name, slices}
local function archBlock(b, o)
	local slices = o.slices or 10
	local name = o.name or "ArchBlock"
	local function block(z0, z1, yb)
		if z1 - z0 > 0.001 and o.y1 - yb > 0.001 then
			b:P(name, "Block", { o.w, o.y1 - yb, z1 - z0 }, { o.x, (o.y1 + yb) / 2, (z0 + z1) / 2 }, o.color, o.mat)
		end
	end
	local cursor = o.z0
	for _, a in ipairs(o.arches) do
		local R = a.R
		block(cursor, math.max(cursor, a.z - R), o.y0)
		for i = 0, slices - 1 do
			local z0 = a.z - R + i * 2 * R / slices
			local z1 = z0 + 2 * R / slices
			local zi = math.min(math.abs(z0 - a.z), math.abs(z1 - a.z))
			local zm = (z0 < a.z and z1 > a.z) and 0 or zi
			local yb = math.max(a.y + sqrt(math.max(0, R * R - zm * zm)), o.y0)
			z0, z1 = math.max(z0, o.z0), math.min(z1, o.z1)
			block(z0, z1, math.min(yb, o.y1))
		end
		cursor = a.z + R
	end
	block(cursor, o.z1, o.y0)
end

-- Elliptic arc of blocks in a Y-Z plane at x (canopy frame bars). Angle t from the top (0), negative = front.
local function arcYZ(b, n, x, cy, cz, ay, az, t0, t1, segs, w, th, col, mat)
	for i = 0, segs - 1 do
		local ta, tb = rad(t0 + (t1 - t0) * i / segs), rad(t0 + (t1 - t0) * (i + 1) / segs)
		local y0, z0 = cy + ay * cos(ta), cz + az * sin(ta)
		local y1, z1 = cy + ay * cos(tb), cz + az * sin(tb)
		local dy, dz = y1 - y0, z1 - z0
		local len = sqrt(dy * dy + dz * dz) + 0.04
		local a = atan2(-dy, dz)
		-- local Y = outward normal: shift by th/2 so the bar sits on the surface
		b:P(n, "Block", { w, th, len }, { x, (y0 + y1) / 2 + cos(a) * th / 2, (z0 + z1) / 2 + sin(a) * th / 2 }, col, mat, { deg(a), 0, 0 })
	end
end
-- Elliptic ring of blocks in the X-Z plane at height y (canopy base seal).
local function ringXZ(b, n, y, cz, ax, az, segs, w, th, col, mat)
	for i = 0, segs - 1 do
		local ta, tb = rad(360 * i / segs), rad(360 * (i + 1) / segs)
		local x0, z0 = ax * sin(ta), cz + az * cos(ta)
		local x1, z1 = ax * sin(tb), cz + az * cos(tb)
		local len = sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) + 0.05
		b:P(n, "Block", { w, th, len }, { (x0 + x1) / 2, y, (z0 + z1) / 2 }, col, mat, { 0, deg(atan2(x1 - x0, z1 - z0)), 0 })
	end
end

-- Pseudo-text: a row of small bars ("letters") inside a decal. axis = "z" (side decal on an X plane) or "x".
local GLYPHS = { 0.55, 0.35, 0.6, 0.45, 0.3, 0.6, 0.5, 0.4, 0.55, 0.35, 0.5, 0.6 }
local function fakeTextSide(b, x, y, zc, len, h, col, seed)
	local total, ws = 0, {}
	local i = seed or 1
	while true do
		local w = GLYPHS[(i - 1) % #GLYPHS + 1] * h * 1.4
		if total + w > len then
			break
		end
		table.insert(ws, w)
		total = total + w + h * 0.35
		i = i + 1
	end
	local z = zc - total / 2
	for _, w in ipairs(ws) do
		b:P("DecalText", "Block", { 0.03, h, w }, { x, y, z + w / 2 }, col)
		z = z + w + h * 0.35
	end
end

function G.build(p)
	local col = p.color or "#ffc800"
	local acc = p.accent or "#e8202a" -- sponsor red
	local blue = "#1f4fd8"
	local white = "#f4f4f0"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.72)
	local carbon = "#1b1c20"
	local well = "#0d0d10"

	-- ===== manifest (studs) — wheel/chassis numbers are fixed by the physics =====
	local r, ww, wx = 1.35, 1.3, 3.3
	local zF, zR = -3.5, 3.5
	local R = r + 0.65 -- arch radius (suspension travel ±0.6)
	local yB, yLow, yBelt, yPod = 0.65, 1.95, 2.9, 3.45 -- body bottom, lower band top, beltline, fender pod top
	local capH = 0.25
	local zNose, zTail = -6.7, 7.1
	local XO = 3.85 -- fender / haunch outer face (tyre face 3.95)
	local xDoor = 3.55
	local xIn = 2.25 -- cockpit / deck inner edge
	-- bubble canopy (ellipsoid, widest at the beltline)
	local cvX, cvY, cvZ = 2.25, 2.45, 3.2 -- semi-axes
	local cvCY, cvCZ = yBelt, -0.3
	-- driver
	local seatX, seatY, seatZ = 0, 1.2, -0.4
	local yDeck = 3.25 -- crate deck (engine cover) top

	-- ===== wheels (centre-lock race rims) =====
	K.wheels(b, wx, r, ww, { { z = zF }, { z = zR } }, { style = "sport", rim = p.rim or "#2a2c33", rimRatio = 0.74, caliper = acc })

	-- ===== lower band (full width) with arch cut-outs + wheel tunnels =====
	archBlock(b, { name = "Lower", x = 0, w = 2 * 3.65, y0 = yB, y1 = yLow, z0 = zNose + 0.55, z1 = zTail - 0.45, color = col,
		arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } } })
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			-- inner tunnel wall (hides the chassis box) + dark liner round the arch
			b:P("WheelTunnel", "Block", { 0.12, r + R - yB, 2 * R }, { sx * 2.5, yB + (r + R - yB) / 2, az }, well)
			K.archLip(b, { name = "ArchLiner", x = sx * 3.1, y = r, z = az, R = R - 0.14, width = 1.25, thick = 0.12, color = well, from = -90, to = 90, segments = 5 })
		end
	end)
	-- belly pan (dark) under the cockpit
	b:P("BellyPan", "Block", { 4.9, 0.12, 2 * (zR - R) - 0.1 }, { 0, yB + 0.05, 0 }, carbon)

	-- ===== nose + front bumper =====
	b:roundBoxX("Nose", { 2 * 3.45, yLow - yB, 1.1 }, { 0, (yLow + yB) / 2, zNose + 0.55 }, 0.45, col)
	K.sym(function(sx)
		b:cylY("NoseCorner", yLow - yB - 0.1, 1.1, { sx * 3.4, (yLow + yB) / 2, zNose + 0.6 }, col)
	end)

	-- ===== front fender pods =====
	local podX, podW = (2.35 + XO) / 2, XO - 2.35
	local zPod0, zPod1 = zF - R, -1.4
	local noseLen = zPod0 - (zNose + 0.15)
	K.sym(function(sx)
		archBlock(b, { name = "FenderPod", x = sx * podX, w = podW, y0 = yLow, y1 = yPod, z0 = zPod0, z1 = zPod1, color = col,
			arches = { { z = zF, y = r, R = R } } })
		b:P("FenderPodInner", "Block", { 0.12, yPod - yLow, zPod1 - zPod0 }, { sx * 2.41, (yPod + yLow) / 2, (zPod0 + zPod1) / 2 }, col)
		b:roundTopZ("FenderCap", { podW, capH, zPod1 - zPod0 }, { sx * podX, yPod + capH / 2, (zPod0 + zPod1) / 2 }, 0.22, col)
		b:P("FenderNose", "Wedge", { podW, yPod + capH - yLow, noseLen }, { sx * podX, (yPod + capH + yLow) / 2, zNose + 0.15 + noseLen / 2 }, col)
		b:P("FenderRamp", "Wedge", { podW - 0.1, yPod + capH - yBelt, 0.9 }, { sx * (podX - 0.05), (yPod + capH + yBelt) / 2, zPod1 + 0.45 }, col, nil, { 0, 180, 0 })
		K.archLip(b, { x = sx * (XO + 0.04), y = r, z = zF, R = R, color = carbon, width = 0.28, thick = 0.14, from = -82, to = 86, segments = 8 })
		-- fender louvres on the pod top behind the wheel
		for i = 0, 2 do
			b:P("FenderLouvre", "Block", { 1.0, 0.05, 0.12 }, { sx * (podX + 0.05), yPod + capH + 0.01, -2.5 + i * 0.32 }, carbon)
		end
	end)

	-- ===== hood (between the pods) =====
	local zH0, zH1 = zNose + 0.2, cvCZ - cvZ -- hood ends where the canopy starts
	local hoodLen = zH1 - zH0
	local hoodAng = deg(math.atan((yBelt - yLow) / hoodLen))
	local function hoodY(z)
		return yLow + (yBelt - yLow) * (z - zH0) / hoodLen
	end
	b:P("Hood", "Wedge", { 2 * 2.35 + 0.04, yBelt - yLow, hoodLen }, { 0, (yBelt + yLow) / 2, (zH0 + zH1) / 2 }, col)
	-- hood sponsor: white panel with red pseudo-text, black outline
	local zhd = -4.8
	b:P("HoodDecalEdge", "Block", { 3.0, 0.03, 1.25 }, { 0, hoodY(zhd) + 0.02, zhd }, carbon, nil, { -hoodAng, 0, 0 })
	b:P("HoodDecal", "Block", { 2.8, 0.04, 1.05 }, { 0, hoodY(zhd) + 0.04, zhd }, white, nil, { -hoodAng, 0, 0 })
	for i, wdt in ipairs({ 0.38, 0.22, 0.4, 0.3, 0.36 }) do
		b:P("HoodDecalText", "Block", { wdt, 0.04, 0.42 }, { -1.05 + (i - 1) * 0.52 + wdt / 2 - 0.1, hoodY(zhd) + 0.06, zhd - 0.02 }, acc, nil, { -hoodAng, 0, 0 })
	end
	b:P("HoodStripe", "Block", { 0.55, 0.04, 0.9 }, { 0, hoodY(-3.45 - 0.55) + 0.03, -4.0 }, blue, nil, { -hoodAng, 0, 0 })
	b:P("HoodStripeTip", "Block", { 0.55, 0.04, 0.55 }, { 0, hoodY(-6.0) + 0.03, -6.0 }, blue, nil, { -hoodAng, 0, 0 })

	-- headlights: slim lenses on the sloped pod fronts
	local noseH = yPod + capH - yLow
	local nAng = deg(math.atan(noseLen / noseH))
	local sl = sqrt(noseLen ^ 2 + noseH ^ 2)
	local uy, uz = noseH / sl, noseLen / sl
	local ny, nz = noseLen / sl, -noseH / sl
	local function onSlope(t, up, out)
		return yLow + t * noseH + up * uy + out * ny, zNose + 0.15 + t * noseLen + up * uz + out * nz
	end
	K.sym(function(sx)
		local y1, z1 = onSlope(0.5, 0, 0.03)
		b:P("HeadHousing", "Block", { 1.25, 0.62, 0.06 }, { sx * (podX + 0.02), y1, z1 }, C.black, nil, { nAng, 0, 0 })
		local y2, z2 = onSlope(0.5, 0.1, 0.07)
		b:P("HeadLens", "Block", { 1.1, 0.18, 0.06 }, { sx * (podX + 0.02), y2, z2 }, C.head, "Neon", { nAng, 0, 0 })
		local y3, z3 = onSlope(0.5, -0.15, 0.07)
		b:P("HeadDRL", "Block", { 1.1, 0.06, 0.06 }, { sx * (podX + 0.02), y3, z3 }, C.drl, "Neon", { nAng, 0, 0 })
		local y4, z4 = onSlope(0.5, -0.15, 0.08)
		b:P("Indicator", "Block", { 0.22, 0.06, 0.06 }, { sx * (podX + 0.52), y4, z4 }, C.amber, "Neon", { nAng, 0, 0 })
	end)

	-- front face: intakes, splitter, race lights (unrotated "Headlight" parts get the game's spotlights)
	local zf = zNose - 0.01
	b:P("CentreIntake", "Block", { 2.6, 0.55, 0.1 }, { 0, 1.1, zf + 0.04 }, carbon)
	for i = 0, 2 do
		b:P("IntakeMesh", "Block", { 2.5, 0.05, 0.06 }, { 0, 0.92 + i * 0.18, zf }, "#34353c")
	end
	K.sym(function(sx)
		b:P("SideIntake", "Block", { 1.3, 0.7, 0.1 }, { sx * 2.4, 1.15, zf + 0.12 }, carbon)
		for i = 0, 1 do
			b:P("SideIntakeFin", "Block", { 0.05, 0.62, 0.08 }, { sx * (2.15 + i * 0.5), 1.15, zf + 0.07 }, "#34353c")
		end
		b:P("Headlight", "Block", { 0.7, 0.14, 0.06 }, { sx * 1.55, 1.62, zf - 0.02 }, C.head, "Neon")
		b:P("Canard", "Wedge", { 0.7, 0.1, 0.6 }, { sx * 3.3, 1.45, zNose + 0.75 }, carbon, nil, { 0, 0, sx * -8 })
	end)
	b:P("Splitter", "Block", { 2 * 3.55, 0.1, 0.8 }, { 0, yB + 0.02, zNose + 0.3 }, carbon)
	b:P("SplitterLip", "Block", { 2 * 3.5, 0.06, 0.08 }, { 0, yB + 0.08, zNose - 0.08 }, acc)
	b:cylZ("FrontBadge", 0.06, 0.42, { 0, 1.72, zf - 0.02 }, C.chrome, "Metal")
	b:P("TowHookF", "Block", { 0.3, 0.12, 0.25 }, { 1.0, 0.85, zf - 0.1 }, acc)

	-- ===== doors (between pod and haunch) + cockpit sill =====
	K.sym(function(sx)
		local xc = sx * (xIn + xDoor) / 2
		b:roundTopZ("Door", { xDoor - xIn + 0.05, yBelt - yLow, 1.2 - zH1 }, { xc, (yBelt + yLow) / 2, (zH1 + 1.2) / 2 }, 0.25, col)
		local xs = sx * (xDoor + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yB - 0.35, 0.05 }, { xs, (yBelt + yB) / 2 + 0.12, -1.25 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yB - 0.35, 0.05 }, { xs, (yBelt + yB) / 2 + 0.12, 1.1 }, C.black)
		K.handle(b, sx * xDoor, 2.6, 0.7, sx)
		-- side skirt (carbon) with sponsor-red pin stripe
		local skL = 2 * (zR - R) - 0.1
		b:P("SideSkirt", "Block", { 0.16, 0.62, skL }, { sx * 3.68, yB + 0.3, 0 }, carbon)
		b:P("SkirtStripe", "Block", { 0.04, 0.07, skL - 0.2 }, { sx * 3.77, yB + 0.56, 0 }, acc)
		-- race-number roundel on the door: white disc, black "7"
		b:P("Roundel", "Cylinder", { 0.04, 1.15, 1.15 }, { sx * (xDoor + 0.02), 2.3, -0.05 }, white)
		local xn = sx * (xDoor + 0.05)
		b:P("Number", "Block", { 0.03, 0.13, 0.55 }, { xn, 2.62, -0.05 }, C.black)
		b:P("Number", "Block", { 0.03, 0.66, 0.15 }, { xn, 2.28, -0.05 - sx * 0.07 }, C.black, nil, { -sx * 18, 0, 0 })
		-- sponsor strip above the sill: blue panel + white pseudo-text
		b:P("SponsorPanel", "Block", { 0.03, 0.34, 2.0 }, { sx * (xDoor + 0.02), 1.48, -0.05 }, blue)
		fakeTextSide(b, sx * (xDoor + 0.04), 1.48, -0.05, 1.75, 0.2, white, 2)
		-- mirror on the pod's inner shoulder
		K.mirror(b, sx * 2.9, yPod + capH + 0.15, -1.8, sx, col, 0.8)
		b:P("MirrorStem", "Block", { 0.1, 0.3, 0.12 }, { sx * 3.0, yPod + capH + 0.05, -1.8 }, carbon)
	end)

	-- ===== cockpit tub, skin around the canopy opening =====
	local function canopyHalfW(z)
		local t = (z - cvCZ) / cvZ
		return cvX * sqrt(math.max(0, 1 - t * t))
	end
	local zCk1 = 1.3 -- cockpit rear bulkhead
	local nSk = 10
	for i = 0, nSk - 1 do
		-- uniform in angle so slices are finer at the canopy tips
		local ta, tb = math.pi * i / nSk, math.pi * (i + 1) / nSk
		local za, zb = cvCZ - cvZ * cos(ta), cvCZ - cvZ * cos(tb)
		if za < zCk1 then
			zb = math.min(zb, zCk1)
			local hx = math.min(canopyHalfW(za), canopyHalfW(zb))
			local w = xIn + 0.05 - hx
			if w > 0.02 then
				K.sym(function(sx)
					b:P("CockpitSkin", "Block", { w, 0.16, zb - za + 0.02 }, { sx * (hx + w / 2), yBelt - 0.08, (za + zb) / 2 }, col)
				end)
			end
		end
	end
	b:P("CockpitFloor", "Block", { 2 * xIn, 0.08, zCk1 - zH1 }, { 0, 1.84, (zH1 + zCk1) / 2 }, C.interior, nil, nil, nil, "interior")
	K.sym(function(sx)
		b:P("CockpitWall", "Block", { 0.1, yBelt - 1.85 - 0.12, zCk1 - zH1 }, { sx * (xIn - 0.06), (yBelt - 0.12 + 1.85) / 2, (zH1 + zCk1) / 2 }, C.interior, nil, nil, nil, "interior")
	end)
	b:P("Bulkhead", "Block", { 2 * xIn, yBelt - 1.84, 0.14 }, { 0, (yBelt + 1.84) / 2, zCk1 }, carbon, nil, nil, nil, "interior")

	-- ===== interior: central race seat, wheel, dash, harness =====
	K.seat(b, seatX, 1.4, seatZ, p.seat or "#1d1e24", 1.0)
	K.sym(function(sx)
		b:P("SeatBolster", "Block", { 0.25, 1.5, 1.4 }, { seatX + sx * 0.82, 2.25, seatZ + 0.45 }, acc, "Fabric", { 12, 0, 0 }, nil, "interior")
		b:P("Harness", "Block", { 0.16, 1.4, 0.05 }, { seatX + sx * 0.35, 2.85, seatZ + 0.5 }, acc, "Fabric", { 12, 0, 0 }, nil, "interior")
	end)
	K.steering(b, seatX, 2.95, seatZ - 1.65, 0.9)
	b:P("Dash", "Block", { 2.4, 0.7, 0.9 }, { 0, 2.7, -2.75 }, carbon, nil, nil, nil, "interior")
	b:P("DashScreen", "Block", { 0.9, 0.4, 0.05 }, { 0, 3.0, -2.33 }, "#47e0ff", "Neon", { -20, 0, 0 }, nil, "interior")
	b:P("ShiftLights", "Block", { 0.8, 0.06, 0.05 }, { 0, 3.25, -2.38 }, "#3dff6a", "Neon", { -20, 0, 0 }, nil, "interior")
	b:P("Pedals", "Block", { 1.6, 0.5, 0.6 }, { 0, 2.1, -3.1 }, "#3a3b42", "Metal", nil, nil, "interior")

	-- ===== bubble canopy =====
	K.glass(b, "Canopy", { 2 * cvX, 2 * cvY, 2 * cvZ }, { 0, cvCY, cvCZ }, nil, nil, "Ellipsoid")
	ringXZ(b, "CanopySeal", yBelt + 0.03, cvCZ, cvX + 0.05, cvZ + 0.05, 16, 0.36, 0.1, carbon)
	-- frame: centre spine in body colour, two side bars (carbon)
	arcYZ(b, "CanopySpine", 0, cvCY, cvCZ, cvY, cvZ, -62, 85, 9, 0.42, 0.08, col)
	local fx = 1.35
	local f = sqrt(1 - (fx / cvX) ^ 2)
	K.sym(function(sx)
		arcYZ(b, "CanopyFrame", sx * fx, cvCY, cvCZ, cvY * f, cvZ * f, -88, 88, 8, 0.14, 0.08, carbon)
	end)
	-- shark fin from the canopy spine down the engine cover (race number on it)
	local finZ0, finZ1 = 1.5, 4.9
	b:P("SharkFin", "Wedge", { 0.14, 4.95 - yDeck, finZ1 - finZ0 }, { 0, (4.95 + yDeck) / 2, (finZ0 + finZ1) / 2 }, col, nil, { 0, 180, 0 })
	K.sym(function(sx)
		b:P("FinRoundel", "Cylinder", { 0.03, 0.75, 0.75 }, { sx * 0.085, 3.85, 3.0 }, white, nil, nil)
		b:P("FinNumber", "Block", { 0.03, 0.08, 0.34 }, { sx * 0.1, 4.05, 3.0 }, C.black)
		b:P("FinNumber", "Block", { 0.03, 0.42, 0.09 }, { sx * 0.1, 3.83, 3.0 - sx * 0.04 }, C.black, nil, { -sx * 18, 0, 0 })
	end)
	-- roof antenna + camera pod
	b:P("RoofCam", "Block", { 0.3, 0.2, 0.45 }, { 0, cvCY + cvY + 0.15, 0.6 }, carbon)

	-- ===== rear haunches =====
	local hauX, hauW = (2.3 + XO) / 2, XO - 2.3
	local zH2 = zR - R -- 1.5
	K.sym(function(sx)
		archBlock(b, { name = "Haunch", x = sx * hauX, w = hauW, y0 = yLow, y1 = yPod, z0 = zH2, z1 = zTail - 0.1, color = col,
			arches = { { z = zR, y = r, R = R } } })
		b:P("HaunchInner", "Block", { 0.12, yPod - yLow, zTail - 0.1 - zH2 }, { sx * 2.36, (yPod + yLow) / 2, (zTail - 0.1 + zH2) / 2 }, col)
		b:roundTopZ("HaunchCap", { hauW, capH, zTail - 0.1 - zH2 }, { sx * hauX, yPod + capH / 2, (zTail - 0.1 + zH2) / 2 }, 0.24, col)
		b:P("HaunchRamp", "Wedge", { hauW - 0.1, yPod + capH - yBelt, 1.1 }, { sx * (hauX - 0.05), (yPod + capH + yBelt) / 2, zH2 - 0.55 }, col)
		K.archLip(b, { x = sx * (XO + 0.04), y = r, z = zR, R = R, color = carbon, width = 0.28, thick = 0.14, from = -86, to = 82, segments = 8 })
		-- side intake in front of the rear wheel
		b:P("SideIntake", "Wedge", { 0.1, 0.8, 1.1 }, { sx * (xDoor + 0.02), 2.45, zH2 - 0.55 }, carbon, nil, { 0, 180, 0 })
		b:P("SideIntakeLow", "Block", { 0.1, 0.4, 1.1 }, { sx * (xDoor + 0.02), 1.85, zH2 - 0.55 }, carbon)
		-- sponsor panel on the haunch top-side (red with white pseudo-text) and behind the wheel (blue tag)
		b:P("HaunchSponsor", "Block", { 0.03, 0.42, 1.5 }, { sx * (XO + 0.02), 2.95, 6.25 }, acc)
		fakeTextSide(b, sx * (XO + 0.04), 2.95, 6.25, 1.3, 0.2, white, 5)
		b:P("RearSponsor", "Block", { 0.03, 0.3, 1.2 }, { sx * (XO + 0.02), 1.3, 6.3 }, white)
		b:P("RearSponsorBar", "Block", { 0.03, 0.12, 0.9 }, { sx * (XO + 0.04), 1.3, 6.3 }, blue)
		-- haunch-top cooling vents
		for i = 0, 1 do
			b:P("HaunchVent", "Block", { 0.9, 0.05, 0.14 }, { sx * hauX, yPod + capH + 0.01, 2.2 + i * 0.3 }, carbon)
		end
	end)

	-- ===== engine bay under the rear canopy + flat crate deck =====
	local inner = 2 * 2.3 + 0.04
	b:P("EngineTub", "Block", { inner, yBelt - yLow, cvCZ + cvZ - zCk1 + 0.1 }, { 0, (yBelt + yLow) / 2, (zCk1 + cvCZ + cvZ) / 2 }, carbon)
	b:P("Engine", "Block", { 2.2, 0.4, 1.4 }, { 0, yBelt + 0.2, 2.0 }, "#4a4c52", "Metal")
	K.sym(function(sx)
		b:cylZ("CamCover", 1.3, 0.38, { sx * 0.6, yBelt + 0.5, 2.0 }, acc)
	end)
	b:P("Plenum", "Block", { 0.5, 0.28, 1.2 }, { 0, yBelt + 0.55, 2.0 }, C.chrome, "Metal")
	local zD0 = cvCZ + cvZ - 0.05
	b:P("Deck", "Block", { inner, yDeck - yLow, zTail - 0.1 - zD0 }, { 0, (yDeck + yLow) / 2, (zD0 + zTail - 0.1) / 2 }, col)
	b:P("DeckPanel", "Block", { 4.2, 0.03, zTail - 0.5 - zD0 }, { 0, yDeck + 0.005, (zD0 + zTail - 0.3) / 2 }, carbon)
	for i = 0, 4 do
		b:P("DeckLouvre", "Block", { 3.9, 0.02, 0.1 }, { 0, yDeck + 0.02, zD0 + 0.4 + i * 0.75 }, "#2e2f36")
	end
	-- tie-down rails along the deck edges
	K.sym(function(sx)
		b:P("DeckRail", "Block", { 0.1, 0.12, zTail - 0.6 - zD0 }, { sx * 2.15, yDeck + 0.06, (zD0 + zTail - 0.5) / 2 }, C.steel, "Metal")
	end)

	-- ===== rear face =====
	local zb = zTail
	b:roundBoxX("TailCap", { 2 * 3.5, yPod + capH - 0.3 - yB, 0.5 }, { 0, (yPod + capH - 0.3 + yB) / 2, zTail - 0.2 }, 0.2, col)
	b:P("TailBarHousing", "Block", { 2 * 3.55, 0.4, 0.08 }, { 0, 3.0, zb + 0.02 }, C.black)
	b:P("TailBar", "Block", { 2 * 3.3, 0.08, 0.08 }, { 0, 3.05, zb + 0.05 }, C.tail, "Neon")
	K.sym(function(sx)
		b:P("Taillight", "Block", { 1.1, 0.22, 0.08 }, { sx * 2.85, 2.9, zb + 0.06 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.4, 0.14, 0.06 }, { sx * 1.5, 2.9, zb + 0.05 }, C.reverse, "Neon")
		b:P("RearMesh", "Block", { 1.6, 0.85, 0.08 }, { sx * 2.55, 1.75, zb + 0.01 }, carbon)
		for i = 0, 2 do
			b:P("RearMeshBar", "Block", { 1.5, 0.05, 0.06 }, { sx * 2.55, 1.5 + i * 0.25, zb + 0.05 }, "#34353c")
		end
	end)
	b:P("RainLight", "Block", { 0.5, 0.3, 0.08 }, { 0, 1.95, zb + 0.05 }, C.tail, "Neon")
	b:cylZ("ExhaustTip", 0.5, 0.62, { 0, 1.35, zb + 0.15 }, C.chrome, "Metal")
	b:cylZ("ExhaustInner", 0.52, 0.44, { 0, 1.35, zb + 0.17 }, C.black)
	b:P("Diffuser", "Block", { 5.4, 0.5, 0.9 }, { 0, 0.88, zTail - 0.15 }, carbon, nil, { -12, 0, 0 })
	for i = -2, 2 do
		if i ~= 0 then
			b:P("DiffuserFin", "Block", { 0.06, 0.55, 0.95 }, { i * 1.0, 0.86, zTail - 0.1 }, "#2c2d33", nil, { -12, 0, 0 })
		end
	end
	b:P("TowHookR", "Block", { 0.3, 0.12, 0.25 }, { -1.2, 0.95, zb + 0.12 }, acc)
	K.plate(b, 2.35, zb + 0.02, 1, 1.3)

	-- ===== big swan-neck wing =====
	local yW, zW = 5.05, 6.2
	b:P("Wing", "Block", { 7.3, 0.12, 1.7 }, { 0, yW, zW }, carbon, nil, { -8, 0, 0 })
	b:P("WingFlap", "Block", { 7.3, 0.08, 0.65 }, { 0, yW + 0.22, zW + 1.0 }, col, nil, { -22, 0, 0 })
	b:P("WingGurney", "Block", { 7.3, 0.12, 0.05 }, { 0, yW + 0.36, zW + 1.33 }, acc)
	-- wing sponsor: white strip with blue pseudo-text on top
	b:P("WingDecal", "Block", { 3.2, 0.03, 0.55 }, { 0, yW + 0.07, zW - 0.2 }, white, nil, { -8, 0, 0 })
	for i, wdt in ipairs({ 0.4, 0.25, 0.45, 0.3, 0.42, 0.28 }) do
		b:P("WingDecalText", "Block", { wdt, 0.03, 0.26 }, { -1.35 + (i - 1) * 0.52 + wdt / 2, yW + 0.09, zW - 0.2 }, blue, nil, { -8, 0, 0 })
	end
	K.sym(function(sx)
		b:P("WingEndplate", "Block", { 0.1, 0.85, 2.0 }, { sx * 3.68, yW + 0.12, zW + 0.3 }, acc)
		b:P("EndplateStripe", "Block", { 0.12, 0.14, 2.0 }, { sx * 3.68, yW - 0.2, zW + 0.3 }, white)
		-- swan-neck strut: rises from the tail face, hooks over to the wing's underside
		b:P("WingStrut", "Block", { 0.14, yW - (yPod + 0.1), 0.45 }, { sx * 1.5, (yW + yPod + 0.1) / 2, zTail - 0.05 }, carbon)
		b:P("WingStrutHook", "Block", { 0.14, 0.14, zTail - zW + 0.1 }, { sx * 1.5, yW - 0.1, (zTail + zW) / 2 }, carbon)
	end)

	local meta = {
		wheelR = r,
		wheelX = wx,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = { { -1.15, yDeck, 3.95 }, { 1.15, yDeck, 3.95 }, { 0, yDeck, 5.9 } },
		cargoSlots = {},
	}
	return b:spec(p.id, G.info.name, {
		meta = meta,
		dims = K.dims({ r = r, w = ww, track = wx, axles = { zF, zR }, length = zTail - zNose, width = 2 * 4.0, height = yW + 0.5 }),
	})
end

G.samples = {
	{ id = "drive_supercar", color = "#ffc800" },
	{ id = "drive_supercar_blue", color = "#2a6cff", accent = "#ffcc00" },
}

return G
