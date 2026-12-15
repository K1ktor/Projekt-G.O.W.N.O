--!nonstrict
-- "Apex GT" — low, wide mid-engine supercar coupe: wedge nose between raised front fenders, cab-forward
-- glasshouse, flying buttresses over a glass engine cover, big haunches, side intakes, wing and diffuser.
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Apex GT", category = "sports" }

-- Block with round wheel-arch cut-outs at any x (like K.lowerBody but offset + optional dark well).
-- o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, mat, name, slices, well={x,w}?}
local function archBlock(b, o)
	local slices = o.slices or 11
	local name = o.name or "ArchBlock"
	local function block(z0, z1, yb)
		if z1 - z0 > 0.001 and o.y1 - yb > 0.001 then
			b:P(name, "Block", { o.w, o.y1 - yb, z1 - z0 }, { o.x, (o.y1 + yb) / 2, (z0 + z1) / 2 }, o.color, o.mat)
		end
	end
	local cursor = o.z0
	for _, a in ipairs(o.arches) do
		local R = a.R
		block(cursor, a.z - R, o.y0)
		for i = 0, slices - 1 do
			local z0 = a.z - R + i * 2 * R / slices
			local z1 = z0 + 2 * R / slices
			local zi = math.min(math.abs(z0 - a.z), math.abs(z1 - a.z))
			local zm = (z0 < a.z and z1 > a.z) and 0 or zi
			local yb = math.max(a.y + math.sqrt(math.max(0, R * R - zm * zm)), o.y0)
			block(z0, z1, math.min(yb, o.y1))
		end
		if o.well then
			local top = a.y + R + 0.15
			local bot = a.y - 0.4
			b:P(name .. "Well", "Block", { o.well.w, top - bot, 2 * R - 0.06 }, { o.well.x, (top + bot) / 2, a.z }, "#0d0d10")
		end
		cursor = a.z + R
	end
	block(cursor, o.z1, o.y0)
end

function G.build(p)
	local col = p.color or "#ffc400"
	local roofC = p.roof or K.C.black
	local rimC = p.rim or "#3a3d44"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.75)
	local carbon = "#1b1c20"
	-- ===== manifest (studs) =====
	local W = 7.0 -- body width at the doors; haunches 7.2
	local rF, wF, rR, wR = 1.45, 1.2, 1.5, 1.35 -- staggered wheels
	local zF, zR = -4.9, 4.5 -- wheelbase 9.4
	local RF, RR = rF + 0.2, rR + 0.2
	local yB, yLow = 0.55, 1.95 -- sill bottom / top of the lower body
	local yDoor = 2.95 -- door top = windshield base height
	local yPodF, yPodR = rF + RF, rR + RR -- arch tops (3.1 / 3.2); fender caps sit on them
	local zNose, zTail = -7.75, 7.6
	local zWsBase, zWsTop = -2.6, -0.35
	local yRoof = 4.12 -- roof underside (roof top ~4.32)
	local zRoofEnd = 1.0
	local podX, podW = 2.85, 1.3 -- front fender pods (x 2.2..3.5)
	local hauX, hauW = 2.9, 1.5 -- rear haunches (x 2.15..3.65)
	local tilt = 14
	local noseLen, noseH = zF - RF - zNose, yPodF + 0.3 - yLow -- sloped fender fronts -- side glass tumblehome (degrees)

	-- ===== wheels (sport rims, low profile) =====
	local wheelOpt = { style = "sport", rim = rimC, rimRatio = 0.76, caliper = p.caliper or "#e0262d" }
	K.wheels(b, W / 2 - wF / 2 + 0.06, rF, wF, { { z = zF } }, wheelOpt)
	K.wheels(b, hauX + hauW / 2 - wR / 2 + 0.02, rR, wR, { { z = zR } }, wheelOpt)

	-- ===== lower body =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yLow, zFront = zNose + 0.4, zRear = zTail, color = col, slices = 10,
		arches = { { z = zF, y = rF, R = RF }, { z = zR, y = rR, R = RR } } })
	-- rounded nose
	b:roundBoxX("Nose", { W - 0.3, yLow - yB, 0.8 }, { 0, (yLow + yB) / 2, zNose + 0.4 }, 0.42, col)

	-- ===== front fender pods + wedge hood between them =====
	K.sym(function(sx)
		archBlock(b, { name = "FenderF", x = sx * podX, w = podW, y0 = yLow, y1 = yPodF, z0 = zF - RF, z1 = -2.45, color = col,
			arches = { { z = zF, y = rF, R = RF } }, well = { x = sx * (podX - 0.1), w = podW - 0.3 } })
		b:P("FenderFInner", "Block", { 0.2, yPodF - yLow, -2.45 - zF + RF }, { sx * (podX - podW / 2 + 0.09), (yPodF + yLow) / 2, (zF - RF - 2.45) / 2 }, col)
		b:roundTopZ("FenderFCap", { podW, 0.3, -2.45 - zF + RF }, { sx * podX, yPodF + 0.15, (zF - RF - 2.45) / 2 }, 0.28, col)
		-- sloped fender front (headlight face) and rear ramp down to the door
		b:P("FenderFNose", "Wedge", { podW, noseH, noseLen }, { sx * podX, yLow + noseH / 2, zNose + noseLen / 2 }, col)
		b:P("FenderFRamp", "Wedge", { podW, yPodF + 0.3 - yDoor, 1.0 }, { sx * podX, (yPodF + 0.3 + yDoor) / 2, -1.95 }, col, nil, { 0, 180, 0 })
		K.archLip(b, { x = sx * (W / 2 - 0.1), y = rF, z = zF, R = RF, color = dark, width = 0.25, thick = 0.12, from = -80, to = 85 })
	end)
	local hoodLen = zWsBase - zNose
	b:P("Hood", "Wedge", { 2 * (podX - podW / 2) + 0.04, yDoor - yLow, hoodLen }, { 0, (yDoor + yLow) / 2, (zNose + zWsBase) / 2 }, col)
	local hoodAng = math.deg(math.atan((yDoor - yLow) / hoodLen))
	local function hoodY(z)
		return yLow + (yDoor - yLow) * (z - zNose) / hoodLen
	end
	K.sym(function(sx)
		b:P("HoodVent", "Block", { 0.8, 0.06, 1.1 }, { sx * 0.85, hoodY(-4.3) + 0.02, -4.3 }, carbon, nil, { -hoodAng, 0, 0 })
	end)
	b:P("HoodStripe", "Block", { 0.5, 0.04, hoodLen - 0.3 }, { 0, hoodY((zNose + zWsBase) / 2) + 0.02, (zNose + zWsBase) / 2 + 0.1 }, p.stripe or carbon, nil, { -hoodAng, 0, 0 })

	-- thin aggressive headlights on the sloped fender fronts
	local nAng = math.deg(math.atan(noseLen / noseH)) -- slope tilt back from vertical
	local sl = math.sqrt(noseLen ^ 2 + noseH ^ 2)
	local uy, uz = noseH / sl, noseLen / sl -- up the slope
	local ny, nz = noseLen / sl, -noseH / sl -- outward normal
	local function onSlope(t, up, out)
		return yLow + t * noseH + up * uy + out * ny, zNose + t * noseLen + up * uz + out * nz
	end
	K.sym(function(sx)
		local y1, z1 = onSlope(0.58, 0, 0.03)
		b:P("HeadlightHousing", "Block", { 1.1, 0.5, 0.06 }, { sx * (podX + 0.02), y1, z1 }, C.black, nil, { nAng, 0, 0 })
		local y2, z2 = onSlope(0.58, 0.08, 0.07)
		b:P("Headlight", "Block", { 0.95, 0.14, 0.06 }, { sx * (podX + 0.02), y2, z2 }, C.head, "Neon", { nAng, 0, 0 })
		local y3, z3 = onSlope(0.58, -0.13, 0.07)
		b:P("HeadlightDRL", "Block", { 0.95, 0.06, 0.06 }, { sx * (podX + 0.02), y3, z3 }, C.drl, "Neon", { nAng, 0, 0 })
		local y4, z4 = onSlope(0.58, -0.13, 0.08)
		b:P("Indicator", "Block", { 0.2, 0.06, 0.06 }, { sx * (podX + 0.47), y4, z4 }, C.amber, "Neon", { nAng, 0, 0 })
	end)

	-- front intakes, splitter
	local zf = zNose - 0.02
	K.sym(function(sx)
		b:P("SideIntakeF", "Block", { 1.55, 0.75, 0.1 }, { sx * 2.25, 1.2, zf + 0.05 }, carbon)
		for i = 0, 2 do
			b:P("IntakeFin", "Block", { 1.5, 0.05, 0.08 }, { sx * 2.25, 0.98 + i * 0.22, zf - 0.01 }, "#2c2d33")
		end
	end)
	b:P("CentreIntake", "Block", { 2.2, 0.5, 0.1 }, { 0, 1.05, zf + 0.05 }, carbon)
	b:P("Splitter", "Block", { W - 0.2, 0.1, 0.7 }, { 0, yB + 0.03, zNose + 0.25 }, carbon)
	b:P("FrontBadge", "Block", { 0.5, 0.25, 0.06 }, { 0, 1.7, zf - 0.02 }, C.chrome, "Metal")
	K.plate(b, 1.55, zNose - 0.0, -1, 1.3)

	-- ===== doors / mid section =====
	b:roundTopZ("Mid", { W, yDoor - yLow, 4.6 }, { 0, (yDoor + yLow) / 2, -0.15 }, 0.35, col)
	K.sym(function(sx)
		local xs = sx * (W / 2 + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yDoor - yB - 0.35, 0.05 }, { xs, (yDoor + yB) / 2 + 0.1, -2.35 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yDoor - yB - 0.35, 0.05 }, { xs, (yDoor + yB) / 2 + 0.1, 0.75 }, C.black)
		b:P("DoorScoop", "Block", { 0.05, 0.1, 2.9 }, { xs, 2.15, -0.7 }, dark)
		b:P("SideSkirt", "Block", { 0.14, 0.32, zR - RR - (zF + RF) }, { sx * (W / 2 + 0.03), yB + 0.16, (zF + RF + zR - RR) / 2 }, carbon)
		-- side intake ahead of the rear wheel
		b:P("SideIntake", "Wedge", { 0.1, 0.85, 1.4 }, { sx * (W / 2 + 0.02), 2.4, 1.35 }, carbon, nil, { 0, 180, 0 })
		b:P("SideIntakeLow", "Block", { 0.1, 0.45, 1.4 }, { xs, 1.75, 1.35 }, carbon)
		b:P("SideIntakeFin", "Block", { 0.12, 0.05, 1.3 }, { sx * (W / 2 + 0.03), 1.9, 1.4 }, col)
		K.mirror(b, sx * (W / 2 - 0.25), yDoor + 0.3, -1.9, sx, col, 0.85)
	end)

	-- ===== rear haunches + engine bay =====
	K.sym(function(sx)
		archBlock(b, { name = "Haunch", x = sx * hauX, w = hauW, y0 = yLow, y1 = yPodR, z0 = 1.9, z1 = zTail, color = col,
			arches = { { z = zR, y = rR, R = RR } }, well = { x = sx * (hauX - 0.1), w = hauW - 0.3 } })
		b:P("HaunchInner", "Block", { 0.2, yPodR - yLow, zTail - 2.0 }, { sx * (hauX - hauW / 2 + 0.09), (yPodR + yLow) / 2, (zTail + 2.0) / 2 }, col)
		b:roundTopZ("HaunchCap", { hauW, 0.32, zTail - 2.0 }, { sx * hauX, yPodR + 0.16, (zTail + 2.0) / 2 }, 0.3, col)
		b:P("HaunchRamp", "Wedge", { hauW, yPodR + 0.32 - yDoor, 1.6 }, { sx * hauX, (yPodR + 0.32 + yDoor) / 2, 1.2 }, col)
		K.archLip(b, { x = sx * (hauX + hauW / 2 - 0.1), y = rR, z = zR, R = RR, color = dark, width = 0.25, thick = 0.12, from = -85, to = 80 })
		-- flying buttress (tilted inward like the side glass)
		local bh = yRoof + 0.18 - yDoor
		b:P("Buttress", "Wedge", { 0.36, bh, 5.6 }, { sx * 2.6, yDoor + bh / 2, zRoofEnd - 0.1 + 2.8 }, roofC, nil, { 0, 180, -sx * 10 })
	end)
	local inner = 2 * (hauX - hauW / 2) + 0.04
	b:P("EngineBay", "Block", { inner, yDoor - yLow, zTail - 2.0 }, { 0, (yDoor + yLow) / 2, (zTail + 2.0) / 2 }, col)
	-- engine (visible under the glass cover)
	b:P("Engine", "Block", { 2.6, 0.45, 2.6 }, { 0, yDoor + 0.22, 3.6 }, "#4a4c52", "Metal")
	K.sym(function(sx)
		b:cylZ("CamCover", 2.4, 0.42, { sx * 0.75, yDoor + 0.55, 3.6 }, p.engine or "#c4161c")
	end)
	b:P("Plenum", "Block", { 0.6, 0.3, 2.0 }, { 0, yDoor + 0.6, 3.6 }, C.chrome, "Metal")
	-- glass engine cover from the roof down to the deck
	local cz0, cy0, cz1, cy1 = zRoofEnd - 0.1, yRoof + 0.12, 6.4, yDoor + 0.1
	local cLen = math.sqrt((cz1 - cz0) ^ 2 + (cy1 - cy0) ^ 2)
	local cAng = math.deg(math.atan((cy0 - cy1) / (cz1 - cz0)))
	K.glass(b, "EngineCover", { 4.2, 0.08, cLen }, { 0, (cy0 + cy1) / 2, (cz0 + cz1) / 2 }, { cAng, 0, 0 })
	for i = 1, 4 do
		local t = i / 5
		b:P("CoverLouvre", "Block", { 4.15, 0.06, 0.12 }, { 0, cy0 + (cy1 - cy0) * t + 0.05, cz0 + (cz1 - cz0) * t }, carbon, nil, { cAng, 0, 0 })
	end
	b:P("Firewall", "Block", { 4.4, yRoof - yDoor, 0.12 }, { 0, (yRoof + yDoor) / 2, zRoofEnd }, carbon)
	b:P("RearDeck", "Block", { inner, 0.25, zTail - 6.3 }, { 0, yDoor + 0.12, (zTail + 6.3) / 2 }, col)

	-- ===== glasshouse =====
	local hG = yRoof - yDoor
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local yMid = (yRoof + yDoor) / 2
	local gx = 2.95 -- side glass centre (tilted inward by `tilt`)
	K.glass(b, "Windshield", { 5.6, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	b:roundTopZ("Roof", { 5.75, 0.2, zRoofEnd - zWsTop + 0.1 }, { 0, yRoof + 0.1, (zWsTop + zRoofEnd) / 2 }, 0.1, roofC)
	K.sym(function(sx)
		local x = sx * gx
		K.glass(b, "SideGlassF", { 0.1, hG / math.cos(math.rad(tilt)), zWsTop - zWsBase }, { x, yMid, (zWsBase + zWsTop) / 2 }, { 0, 0, sx * tilt }, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, hG / math.cos(math.rad(tilt)), zRoofEnd - zWsTop }, { x, yMid, (zWsTop + zRoofEnd) / 2 }, { 0, 0, sx * tilt })
		b:P("APillar", "Block", { 0.4, wsLen, 0.25 }, { sx * 2.97, yMid, (zWsBase + zWsTop) / 2 }, roofC, nil, { wsAng, 0, sx * tilt })
		b:P("WindowSill", "Block", { 0.12, 0.1, zRoofEnd - zWsBase }, { sx * (gx + 0.2), yDoor + 0.05, (zWsBase + zRoofEnd) / 2 }, carbon)
	end)

	-- ===== rear face: light bar, diffuser, exhausts, wing =====
	local zb = zTail + 0.02
	b:P("TailBarHousing", "Block", { W + 0.1, 0.36, 0.08 }, { 0, 2.95, zb }, C.black)
	b:P("TailBar", "Block", { W - 0.3, 0.1, 0.08 }, { 0, 2.95, zb + 0.03 }, C.tail, "Neon")
	K.sym(function(sx)
		b:P("TailCorner", "Block", { 1.0, 0.22, 0.08 }, { sx * 3.0, 2.72, zb + 0.03 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.4, 0.16, 0.06 }, { sx * 1.6, 2.72, zb + 0.02 }, C.reverse, "Neon")
		b:P("RearVent", "Block", { 1.3, 0.7, 0.08 }, { sx * 2.7, 1.75, zb }, carbon)
		b:cylZ("ExhaustTip", 0.5, 0.55, { sx * 0.55, 1.55, zb + 0.1 }, C.chrome, "Metal")
		b:cylZ("ExhaustInner", 0.52, 0.38, { sx * 0.55, 1.55, zb + 0.12 }, C.black)
		-- wing uprights
		b:P("WingStrut", "Block", { 0.14, 1.25, 0.5 }, { sx * 1.7, yDoor + 0.25 + 0.6, 7.05 }, carbon, nil, { -12, 0, 0 })
		b:P("WingEndplate", "Block", { 0.1, 0.55, 1.3 }, { sx * 3.15, 4.05, 7.25 }, carbon)
	end)
	b:P("Diffuser", "Block", { 5.0, 0.55, 0.9 }, { 0, 0.85, zTail - 0.2 }, carbon, nil, { -12, 0, 0 })
	for i = -2, 2 do
		b:P("DiffuserFin", "Block", { 0.06, 0.6, 0.9 }, { i * 0.95, 0.85, zTail - 0.15 }, "#2c2d33", nil, { -12, 0, 0 })
	end
	b:P("Wing", "Block", { 6.2, 0.1, 1.15 }, { 0, 4.1, 7.25 }, carbon, nil, { -7, 0, 0 })
	b:P("WingGurney", "Block", { 6.2, 0.12, 0.06 }, { 0, 4.12, 7.82 }, col)
	K.plate(b, 2.2, zTail, 1, 1.3)

	-- ===== interior (two seats) =====
	local yFl = 1.15
	K.dash(b, 4.6, yDoor + 0.35, zWsBase + 0.75, carbon)
	K.seat(b, -1.15, yFl, -0.15, p.seat or "#c4161c", 0.85)
	K.seat(b, 1.15, yFl, -0.15, p.seat or "#c4161c", 0.85)
	b:P("Console", "Block", { 0.6, 0.6, 2.4 }, { 0, yDoor - 0.05, -1.0 }, carbon, nil, nil, nil, "interior")
	K.steering(b, -1.15, yDoor + 0.4, -1.25, 0.85)
	b:P("CabFloor", "Block", { 5.2, 0.1, zRoofEnd - zWsBase }, { 0, yDoor + 0.01, (zWsBase + zRoofEnd) / 2 }, C.interior, nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = rR, w = wR, track = hauX + hauW / 2 - wR / 2 + 0.02, axles = { zF, zR }, length = zTail - zNose, width = 7.3, height = yRoof + 0.3 }) })
end

G.samples = {
	{ id = "sports_apex", color = "#ffc400" },
	{ id = "sports_apex_green", color = "#3ddc3a", rim = "#c9ccd2", roof = "#3ddc3a", seat = "#2a2b31", caliper = "#ffc400", engine = "#2a2b31" },
}

return G
