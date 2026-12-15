--!nonstrict
-- "LPG Tanker" — modern aero conventional sleeper tractor + round white pressure-vessel (LPG) semi-trailer,
-- built as ONE model. Round cross-section, near-hemispherical heads, single top platform with railing,
-- under-belly valve cabinet & piping, generic "flammable gas 2" placards. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "LPG Tanker", category = "tanker" }

----------------------------------------------------------------------------- local helpers
local function roundBoxY(b, n, size, p, rad, c, m)
	local w, h, l = size[1], size[2], size[3]
	rad = math.min(rad, w / 2, l / 2)
	b:P(n, "Block", { w - 2 * rad, h, l }, p, c, m)
	b:P(n .. "Side", "Block", { w, h, l - 2 * rad }, p, c, m)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			b:cylY(n .. "Edge", h, 2 * rad, { p[1] + sx * (w / 2 - rad), p[2], p[3] + sz * (l / 2 - rad) }, c, m)
		end
	end
end

local function truckWheel(b, o)
	local x, z, r, w, sx = o.x, o.z, o.r, o.w, o.side
	local y, g, d = r, "wheel", 2 * r
	local tag = o.name or "W"
	local tyres = { x }
	if o.dual then
		tyres = { x - sx * (w / 2 + 0.05), x + sx * (w / 2 + 0.05) }
	end
	for i, tx in ipairs(tyres) do
		b:cylX("Tyre" .. tag .. i, w, d, { tx, y, z }, K.C.tyre, "SmoothPlastic", g)
		b:cylX("Shoulder" .. tag .. i, w + 0.08, d * 0.93, { tx, y, z }, K.shade(K.C.tyre, 1.06), "SmoothPlastic", g)
	end
	local face = tyres[#tyres] + sx * (w / 2)
	local rimD = d * 0.6
	local rimC = o.rim or K.C.chrome
	b:cylX("Sidewall" .. tag, 0.06, d * 0.86, { face + sx * 0.03, y, z }, K.C.sidewall, "SmoothPlastic", g)
	b:cylX("RimLip" .. tag, 0.1, rimD, { face + sx * 0.05, y, z }, rimC, "Metal", g)
	b:cylX("RimDish" .. tag, 0.08, rimD * 0.86, { face + sx * 0.08, y, z }, K.shade(rimC, 0.35), "Metal", g)
	b:cylX("RimDisc" .. tag, 0.08, rimD * 0.74, { face + sx * 0.1, y, z }, rimC, "Metal", g)
	if o.holes then
		for i = 0, o.holes - 1 do
			local a = math.rad(i * 360 / o.holes + 18)
			b:cylX("HandHole" .. tag, 0.1, rimD * 0.15, { face + sx * 0.12, y + math.cos(a) * rimD * 0.27, z + math.sin(a) * rimD * 0.27 }, K.C.black, "SmoothPlastic", g)
		end
	end
	b:cylX("Hub" .. tag, 0.2, rimD * 0.36, { face + sx * 0.18, y, z }, K.shade(rimC, 0.8), "Metal", g)
	b:cylX("HubCap" .. tag, 0.22, rimD * 0.2, { face + sx * 0.3, y, z }, rimC, "Metal", g)
end

-- generic hazard placard: red diamond, flame, "2" (flammable gas). normal "x" (side s = -1/+1) or "z" (rear)
local function placard(b, normal, s, cx, cy, cz, size)
	local function at(u, v, du)
		if normal == "x" then
			return { cx + s * du, cy + v, cz + u }
		end
		return { cx + u, cy + v, cz + s * du }
	end
	local function sz3(uw, vh, th)
		if normal == "x" then
			return { th, vh, uw }
		end
		return { uw, vh, th }
	end
	local rot = normal == "x" and { 45, 0, 0 } or { 0, 0, 45 }
	local d = size / math.sqrt(2)
	b:P("PlacardBorder", "Block", sz3(d, d, 0.05), at(0, 0, 0), "#f4f4f0", "SmoothPlastic", rot)
	b:P("Placard", "Block", sz3(d * 0.86, d * 0.86, 0.05), at(0, 0, 0.02), "#d42027", "SmoothPlastic", rot)
	local t, hw, hh = size * 0.05, size * 0.1, size * 0.13
	local vy = -size * 0.2
	local ink = "#141414"
	local right = hw * (normal == "x" and -s or 1) -- viewer's right on this face
	local function seg(u, v, uw, vh)
		b:P("PlacardInk", "Block", sz3(uw, vh, 0.04), at(u, vy + v, 0.05), ink)
	end
	seg(0, hh, hw * 2 + t, t)
	seg(right, hh / 2, t, hh)
	seg(0, 0, hw * 2 + t, t)
	seg(-right, -hh / 2, t, hh)
	seg(0, -hh, hw * 2 + t, t)
	local function rotIn(a)
		return normal == "x" and { -a, 0, 0 } or { 0, 0, a }
	end
	b:P("PlacardFlame", "Ellipsoid", sz3(size * 0.11, size * 0.3, 0.04), at(0, size * 0.2, 0.05), ink)
	b:P("PlacardFlameL", "Ellipsoid", sz3(size * 0.07, size * 0.2, 0.04), at(-size * 0.06, size * 0.14, 0.05), ink, "SmoothPlastic", rotIn(28))
	b:P("PlacardFlameR", "Ellipsoid", sz3(size * 0.07, size * 0.2, 0.04), at(size * 0.06, size * 0.14, 0.05), ink, "SmoothPlastic", rotIn(-28))
	b:P("PlacardFlameBase", "Block", sz3(size * 0.26, size * 0.035, 0.04), at(0, size * 0.03, 0.05), ink)
end

----------------------------------------------------------------------------- build
function G.build(p)
	local col = p.color or "#138a52"
	local tankC = p.tank or "#f4f5f2"
	local stripeC = p.stripe or col
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.75)
	local alu = "#c9ced5"

	-- ===== manifest (studs) =====
	local W, cabW = 8.2, 8.0
	local r, wS, wD = 1.75, 1.1, 1.1
	local zNose = -28.5
	local zSteer = -24.6
	local zD1, zD2 = -8.6, -4.8
	local zFW = -6.7
	local zEnd = -2.6
	local trackS = W / 2 - wS / 2
	local trackD = W / 2 - wD - 0.05
	local yFrame0, yFrame1 = 2.2, 3.4
	local yFW = 4.25
	-- hood / fenders
	local zH0, zH1 = -27.85, -20.4
	local yHoodBase, yHoodFront, yCowl = 4.6, 6.0, 7.55
	local hoodW = 6.4
	-- cab / sleeper
	local zC0, zC1 = -20.4, -15.9
	local yCab0, yBelt, yRoof = 2.6, 7.6, 10.9
	local zWs0, zWs1 = -20.25, -18.35
	local glassW = 7.5
	local zS0, zS1 = -15.9, -11.4
	local ySRoof = 12.7
	-- trailer
	local TD = 7.0
	local TRd = TD / 2
	local yTc = yFW + 0.15 + TRd -- tank centre height
	local yTop = yTc + TRd
	local zT0, zT1 = -7.3, 25.0 -- barrel ends
	local headL = 5.4 -- head depth (ellipsoid z size)
	local rT, wT = 1.6, 1.0
	local zTA = { 16.8, 20.2, 23.6 }
	local trackT = 4.0 - wT - 0.05
	local zLeg = -0.6
	local zPl0, zPl1 = 3.0, 8.4 -- top platform
	local zBumper = 26.6

	-- tank surface helper: y of the tank bottom at lateral offset x
	local function tankBottomY(x)
		return yTc - math.sqrt(math.max(0, TRd * TRd - x * x))
	end
	local function tankTopY(x)
		return yTc + math.sqrt(math.max(0, TRd * TRd - x * x))
	end

	-- ======================================================================= TRACTOR
	K.sym(function(sx)
		K.wheel(b, { x = sx * trackS, z = zSteer, r = r, w = wS, side = sx, style = "truck", rim = "#e8eaee", name = "Steer" .. sx })
		truckWheel(b, { x = sx * trackD, z = zD1, r = r, w = wD, side = sx, dual = true, holes = 5, rim = "#e8eaee", name = "D1" .. sx })
		truckWheel(b, { x = sx * trackD, z = zD2, r = r, w = wD, side = sx, dual = true, holes = 5, rim = "#e8eaee", name = "D2" .. sx })
	end)
	b:cylX("SteerAxle", 2 * trackS - wS, 0.4, { 0, r, zSteer }, C.black)
	for _, z in ipairs({ zD1, zD2 }) do
		b:cylX("DriveAxle", 2 * trackD - 2 * wD, 0.55, { 0, r, z }, C.black)
		b:P("DiffHousing", "Ball", { 1.3, 1.3, 1.3 }, { 0, r, z }, C.black)
	end
	-- frame, suspension, fifth wheel
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, yFrame1 - yFrame0, zEnd - zH0 - 0.6 }, { sx * 1.55, (yFrame0 + yFrame1) / 2, (zEnd + zH0 + 0.6) / 2 }, "#26272c")
		for _, z in ipairs({ zD1, zD2 }) do
			b:P("SpringHanger", "Block", { 0.4, yFrame0 - r + 0.2, 0.5 }, { sx * 1.55, (yFrame0 + r) / 2, z }, C.black)
			b:cylY("AirBag", 0.9, 0.8, { sx * 1.55, yFrame0 - 0.2, z + 1.0 }, "#2a2b30")
		end
		K.archLip(b, { x = sx * trackD, y = r, z = zD1, R = r + 0.2, width = 2.5, thick = 0.12, from = -80, to = 5, segments = 6, color = C.black })
		K.archLip(b, { x = sx * trackD, y = r, z = zD2, R = r + 0.2, width = 2.5, thick = 0.12, from = -5, to = 80, segments = 6, color = C.black })
		b:P("MudFlap", "Block", { 2.4, 2.0, 0.08 }, { sx * trackD, 1.4, zD2 + r + 0.35 }, C.black)
		b:P("MudFlapBar", "Block", { 2.0, 0.15, 0.15 }, { sx * 2.4, 2.45, zD2 + r + 0.3 }, C.steel, "Metal")
		b:cylZ("TractorTail", 0.12, 0.42, { sx * 1.0, 2.7, zEnd + 0.02 }, C.tail, "Neon")
	end)
	b:P("FrameEnd", "Block", { 3.6, 0.8, 0.3 }, { 0, 2.7, zEnd - 0.15 }, "#26272c")
	b:P("DeckPlate", "Block", { 3.4, 0.1, 2.0 }, { 0, yFrame1 + 0.05, zS1 + 1.6 }, "#8a9099", "DiamondPlate")
	b:P("FifthWheelMount", "Block", { 2.6, yFW - 0.3 - yFrame1, 1.4 }, { 0, (yFW - 0.3 + yFrame1) / 2, zFW }, "#2a2b30")
	b:cylY("FifthWheel", 0.3, 3.3, { 0, yFW - 0.15, zFW }, "#1f2024")
	K.sym(function(sx)
		b:P("FifthWheelRamp", "Wedge", { 0.8, 0.3, 1.2 }, { sx * 1.1, yFW - 0.15, zFW + 2.1 }, "#1f2024", nil, { 0, 180, 0 })
	end)

	-- ----- front: lower body (fenders with a real steer arch), aero bumper
	local zLb0 = zH0 + 0.5
	K.lowerBody(b, { w = cabW, yBottom = 2.0, yTop = yHoodBase, zFront = zLb0, zRear = zC0 + 0.05, color = col, arches = { { z = zSteer, y = r, R = r + 0.25 } } })
	b:P("NoseFront", "Block", { cabW - 1.0, yHoodBase - 2.0, 0.5 }, { 0, (yHoodBase + 2.0) / 2, zH0 + 0.25 }, col)
	K.sym(function(sx)
		b:cylY("NoseCorner", yHoodBase - 2.0, 1.0, { sx * (cabW / 2 - 0.5), (yHoodBase + 2.0) / 2, zLb0 }, col)
		K.archLip(b, { x = sx * (cabW / 2 - 0.1), y = r, z = zSteer, R = r + 0.25, width = 0.35, thick = 0.18, from = -95, to = 95, segments = 10, color = dark })
	end)
	b:roundBoxX("Bumper", { W - 0.9, 1.5, 0.9 }, { 0, 1.85, zNose + 0.45 }, 0.35, col)
	K.sym(function(sx)
		b:cylY("BumperCorner", 1.5, 0.9, { sx * (W / 2 - 0.45), 1.85, zNose + 0.45 }, col)
		b:P("BumperCornerFill", "Block", { 0.9, 1.5, 0.9 }, { sx * (W / 2 - 0.45), 1.85, zNose + 0.9 }, col)
		K.lamp(b, { name = "Fog", x = sx * 2.85, y = 1.55, z = zNose - 0.02, w = 0.8, h = 0.3, dir = -1 })
	end)
	b:P("BumperChrome", "Block", { W - 1.6, 0.14, 0.1 }, { 0, 2.35, zNose - 0.01 }, C.chrome, "Metal")
	b:P("AirDam", "Block", { W - 1.4, 0.3, 0.7 }, { 0, 0.95, zNose + 0.5 }, C.black)
	K.plate(b, 1.75, zNose - 0.02, -1, 1.6)

	-- ----- sloped aero hood: base slab + wedge rising to the cowl + side chamfers
	local hL, hZc = zH1 - zH0, (zH0 + zH1) / 2
	b:P("HoodBase", "Block", { hoodW, yHoodFront - yHoodBase, hL }, { 0, (yHoodBase + yHoodFront) / 2, hZc }, col)
	b:P("HoodSlope", "Wedge", { hoodW - 0.6, yCowl - yHoodFront, hL }, { 0, (yHoodFront + yCowl) / 2, hZc }, col)
	b:cylX("HoodNose", hoodW, 0.5, { 0, yHoodFront - 0.25, zH0 + 0.2 }, col)
	-- rounded sloped top edges of the hood
	local hAngX = math.deg(math.atan((yCowl - yHoodFront) / hL))
	local hEdgeLen = math.sqrt(hL * hL + (yCowl - yHoodFront) ^ 2)
	K.sym(function(sx)
		b:P("HoodEdge", "Cylinder", { hEdgeLen, 0.6, 0.6 }, { sx * (hoodW / 2 - 0.3), (yHoodFront + yCowl) / 2 - 0.3, hZc }, col, nil, { -hAngX, 90, 0 })
		b:P("HoodEdgeFill", "Wedge", { 0.3, yCowl - yHoodFront, hL }, { sx * (hoodW / 2 - 0.15), (yHoodFront + yCowl) / 2 - 0.3, hZc }, col)
	end)
	K.sym(function(sx)
		b:chamferZ("FenderChamfer", sx, hL, (cabW - hoodW) / 2, yHoodFront - yHoodBase, { sx * cabW / 2, yHoodBase, hZc }, col)
		-- swept headlight lying on the fender chamfer + front-facing lamp at the corner
		local ang = math.deg(math.atan((yHoodFront - yHoodBase) / ((cabW - hoodW) / 2)))
		local nx, ny = math.sin(math.rad(ang)), math.cos(math.rad(ang)) -- outward normal of the chamfer
		local mx, my = sx * (cabW + hoodW) / 4, (yHoodBase + yHoodFront) / 2
		local slopeLen = math.sqrt(((cabW - hoodW) / 2) ^ 2 + (yHoodFront - yHoodBase) ^ 2)
		b:P("HeadlightHousing", "Block", { slopeLen * 0.95, 0.1, 2.2 }, { mx + sx * nx * 0.05, my + ny * 0.05, zH0 + 1.2 }, C.black, nil, { 0, 0, -sx * ang })
		b:P("Headlight", "Block", { slopeLen * 0.7, 0.1, 1.5 }, { mx + sx * nx * 0.09, my + ny * 0.09, zH0 + 0.95 }, C.head, "Neon", { 0, 0, -sx * ang })
		b:P("HeadlightTurn", "Block", { slopeLen * 0.7, 0.1, 0.35 }, { mx + sx * nx * 0.09, my + ny * 0.09, zH0 + 2.0 }, C.amber, "Neon", { 0, 0, -sx * ang })
		K.lamp(b, { name = "HeadlightFront", x = sx * 3.05, y = yHoodBase - 0.05, z = zH0 - 0.02, w = 1.2, h = 0.5, dir = -1, drl = true })
		b:P("HoodShoulderLine", "Block", { 0.04, 0.06, hL - 2.6 }, { sx * (hoodW / 2 + 0.01), yHoodFront + 0.5, hZc + 1.2 }, dark)
		-- cab steps cut into the fender behind the arch
		for i, y in ipairs({ 1.2, 2.1 }) do
			b:P("StepWell", "Block", { 0.9, 0.6, 1.2 }, { sx * (cabW / 2 - 0.35), y, zC0 - 0.75 }, C.black)
			b:P("Step", "Block", { 0.85, 0.08, 1.1 }, { sx * (cabW / 2 - 0.33), y + 0.32, zC0 - 0.75 }, "#a9afb7", "DiamondPlate")
		end
	end)
	-- grille: tall chrome surround with vertical bars
	local gW, gY0, gY1 = 3.9, 2.7, yHoodFront - 0.1
	b:P("GrilleSurround", "Block", { gW + 0.35, gY1 - gY0 + 0.3, 0.2 }, { 0, (gY0 + gY1) / 2, zH0 - 0.04 }, C.chrome, "Metal")
	b:P("Grille", "Block", { gW, gY1 - gY0, 0.1 }, { 0, (gY0 + gY1) / 2, zH0 - 0.12 }, "#16171b")
	for i = 0, 8 do
		b:P("GrilleBar", "Block", { 0.12, gY1 - gY0 - 0.1, 0.08 }, { -gW / 2 + 0.2 + i * (gW - 0.4) / 8, (gY0 + gY1) / 2, zH0 - 0.17 }, C.chrome, "Metal")
	end
	b:P("GrilleBand", "Block", { gW + 0.2, 0.3, 0.1 }, { 0, gY0 + (gY1 - gY0) * 0.62, zH0 - 0.2 }, col)
	b:cylZ("Badge", 0.1, 0.55, { 0, gY0 + (gY1 - gY0) * 0.62, zH0 - 0.26 }, C.chrome, "Metal")

	-- ----- cab
	local cZc, cL = (zC0 + zC1) / 2, zC1 - zC0
	roundBoxY(b, "CabLower", { cabW, yBelt - yCab0, cL }, { 0, (yBelt + yCab0) / 2, cZc }, 0.6, col)
	b:P("Cowl", "Block", { hoodW + 0.4, 0.3, 0.6 }, { 0, yBelt - 0.05, zC0 + 0.1 }, C.black)
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWs1 - zWs0) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWs1 - zWs0) / hG))
	local yMid = (yRoof + yBelt) / 2
	K.glass(b, "Windshield", { glassW - 0.5, wsLen, 0.1 }, { 0, yMid, (zWs0 + zWs1) / 2 }, { wsAng, 0, 0 })
	b:P("WsCentreSeam", "Block", { 0.08, wsLen, 0.12 }, { 0, yMid, (zWs0 + zWs1) / 2 }, C.black, nil, { wsAng, 0, 0 })
	b:P("CabBackUpper", "Block", { glassW, hG, 0.4 }, { 0, yMid, zC1 - 0.2 }, col)
	b:roundTopZ("CabRoof", { glassW + 0.3, 0.55, zC1 - zWs1 + 0.3 }, { 0, yRoof + 0.27, (zWs1 + zC1) / 2 - 0.15 }, 0.45, col)
	b:cylX("RoofFront", glassW - 0.6, 0.55, { 0, yRoof + 0.27, zWs1 - 0.3 }, col)
	for i = -2, 2 do
		b:P("RoofMarker", "Block", { 0.3, 0.12, 0.14 }, { i * 1.1, yRoof + 0.45, zWs1 - 0.55 }, C.amber, "Neon")
	end
	K.sym(function(sx)
		local x = sx * (glassW / 2)
		b:P("APillar", "Block", { 0.35, wsLen + 0.1, 0.4 }, { x, yMid, (zWs0 + zWs1) / 2 }, col, nil, { wsAng, 0, 0 })
		K.glass(b, "SideGlassF", { 0.1, hG - 0.1, zWs1 - zWs0 }, { x, yMid, (zWs0 + zWs1) / 2 }, nil, nil, "Wedge")
		K.glass(b, "DoorGlass", { 0.1, hG - 0.1, zC1 - zWs1 - 0.7 }, { x, yMid, (zWs1 + zC1 - 0.7) / 2 })
		b:P("BPillar", "Block", { 0.3, hG, 0.7 }, { x, yMid, zC1 - 0.35 }, col)
		b:P("Ledge", "Block", { (cabW - glassW) / 2 + 0.05, 0.12, cL }, { sx * (cabW / 2 - (cabW - glassW) / 4), yBelt + 0.04, cZc }, col)
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yCab0 - 0.3, 0.05 }, { xs, (yBelt + yCab0) / 2 + 0.1, zC0 + 0.6 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yCab0 - 0.3, 0.05 }, { xs, (yBelt + yCab0) / 2 + 0.1, zC1 - 0.25 }, C.black)
		K.handle(b, xs, 6.7, zC1 - 0.8, sx)
		b:P("GrabHandle", "Block", { 0.1, 2.4, 0.12 }, { xs + sx * 0.08, 5.0, zC0 + 0.35 }, C.chrome, "Metal")
		-- aero door mirror: stalk + teardrop head
		b:P("MirrorStalk", "Block", { 0.9, 0.12, 0.25 }, { sx * (cabW / 2 + 0.35), 8.3, zWs0 + 0.9 }, C.black)
		b:P("MirrorHead", "Ellipsoid", { 0.45, 1.5, 0.9 }, { sx * (cabW / 2 + 0.85), 8.6, zWs0 + 0.9 }, col)
		b:P("MirrorGlass", "Block", { 0.3, 1.2, 0.04 }, { sx * (cabW / 2 + 0.85), 8.6, zWs0 + 1.32 }, "#9fb4c8", "Glass")
		b:P("MirrorLow", "Ellipsoid", { 0.4, 0.7, 0.7 }, { sx * (cabW / 2 + 0.85), 7.45, zWs0 + 0.95 }, col)
		b:P("CabPinstripe", "Block", { 0.04, 0.16, cL + (zS1 - zS0) + 0.6 }, { xs, 4.2, (zC0 + zS1) / 2 + 0.3 }, C.chrome, "Metal")
	end)
	-- ----- high-roof sleeper + roof fairing + side extenders + side skirts
	local sZc, sL = (zS0 + zS1) / 2, zS1 - zS0
	roundBoxY(b, "Sleeper", { cabW, ySRoof - 0.6 - yCab0, sL }, { 0, (ySRoof - 0.6 + yCab0) / 2, sZc }, 0.6, col)
	b:roundTopZ("SleeperRoof", { cabW, 0.6, sL }, { 0, ySRoof - 0.3, sZc }, 0.5, col)
	b:P("RoofFairing", "Wedge", { glassW + 0.3, ySRoof - yRoof - 0.55, zS0 - zWs1 }, { 0, (ySRoof + yRoof + 0.55) / 2, (zWs1 + zS0) / 2 }, col)
	K.sym(function(sx)
		b:chamferZ("FairingEdge", sx, zS0 - zWs1 - 0.2, 0.3, ySRoof - yRoof - 0.55, { sx * (glassW / 2 + 0.15), yRoof + 0.55, (zWs1 + zS0) / 2 + 0.1 }, col)
		b:P("SideExtender", "Block", { 0.12, ySRoof - 3.6, 1.4 }, { sx * (cabW / 2 - 0.06), (ySRoof + 3.0) / 2, zS1 + 0.6 }, col)
		b:P("SleeperVent", "Block", { 0.04, 0.6, 1.6 }, { sx * (cabW / 2 + 0.01), 10.4, sZc }, dark)
		b:P("SleeperWindowFrame", "Block", { 0.04, 0.8, 1.3 }, { sx * (cabW / 2 + 0.01), 8.4, sZc + 0.6 }, C.black)
		K.glass(b, "SleeperWindow", { 0.06, 0.6, 1.1 }, { sx * (cabW / 2 + 0.03), 8.4, sZc + 0.6 })
		-- side skirt (fairing) between the steer arch and the drive wheels
		local kz0, kz1 = zC0 + 0.05, zD1 - r - 0.4
		b:P("SideSkirt", "Block", { 0.25, 2.3, kz1 - kz0 }, { sx * (cabW / 2 - 0.12), 2.05, (kz0 + kz1) / 2 }, col)
		b:P("SkirtChrome", "Block", { 0.05, 0.12, kz1 - kz0 - 0.4 }, { sx * (cabW / 2 + 0.02), 1.3, (kz0 + kz1) / 2 }, C.chrome, "Metal")
		b:P("FuelDoor", "Block", { 0.04, 0.5, 0.5 }, { sx * (cabW / 2 + 0.01), 2.65, kz0 + 3.0 }, dark)
		b:P("SkirtGap", "Block", { 0.1, 2.0, 0.1 }, { sx * (cabW / 2 + 0.01), 2.1, kz0 + 0.02 }, C.black)
	end)
	for i = -1, 1 do
		b:P("RoofMarkerR", "Block", { 0.3, 0.12, 0.12 }, { i * 1.0, ySRoof - 0.1, zS1 + 0.03 }, C.tail, "Neon")
	end
	b:cylZ("ExhaustTip", 0.8, 0.4, { 3.0, 1.3, zD1 - r - 0.2 }, C.chrome, "Metal")
	-- interior
	K.dash(b, glassW - 0.4, yBelt + 0.4, zWs0 + 0.9)
	K.seat(b, -1.85, yBelt - 1.55, zC1 - 1.5, C.seat, 1.15)
	K.seat(b, 1.85, yBelt - 1.55, zC1 - 1.5, C.seat, 1.15)
	K.steering(b, -1.85, yBelt + 0.75, zWs0 + 1.8, 1.25)
	b:P("BunkCurtain", "Block", { glassW - 0.4, hG, 0.1 }, { 0, yMid, zC1 - 0.45 }, "#3c3528", "Fabric", nil, nil, "interior")

	-- ======================================================================= TRAILER (LPG)
	local tZc, tL = (zT0 + zT1) / 2, zT1 - zT0
	b:cylZ("Vessel", tL, TD, { 0, yTc, tZc }, tankC)
	b:P("HeadF", "Ellipsoid", { TD, TD, headL }, { 0, yTc, zT0 }, tankC)
	b:P("HeadR", "Ellipsoid", { TD, TD, headL }, { 0, yTc, zT1 }, tankC)
	-- weld seams / reinforcing rings
	for _, z in ipairs({ zT0 + 0.1, zT0 + tL * 0.25, tZc, zT0 + tL * 0.75, zT1 - 0.1 }) do
		b:cylZ("WeldRing", 0.14, TD + 0.06, { 0, yTc, z }, K.shade(tankC, 0.88))
	end
	-- colour stripe + red/white tape along the equator
	K.sym(function(sx)
		b:P("Stripe", "Block", { 0.06, 0.5, tL - 0.6 }, { sx * (TRd + 0.01), yTc + 0.45, tZc }, stripeC)
		local z, i = zT0 + 2.6, 0
		while z + 1.3 < zT1 - 0.6 do
			b:P("Tape", "Block", { 0.06, 0.22, 1.3 }, { sx * (TRd + 0.01), yTc - 0.2, z + 0.65 }, i % 2 == 0 and "#e0242c" or "#f4f4f4")
			z += 1.3
			i += 1
		end
		placard(b, "x", sx, sx * (TRd + 0.04), yTc + 0.1, zT0 + 1.2, 1.4)
		b:P("SideMarker", "Block", { 0.1, 0.2, 0.4 }, { sx * 2.3, tankBottomY(2.3) + 0.15, zT0 + 1.0 }, C.amber, "Neon", { 0, 0, sx * 40 })
		b:P("SideMarker", "Block", { 0.1, 0.2, 0.4 }, { sx * 2.3, tankBottomY(2.3) + 0.15, tZc }, C.amber, "Neon", { 0, 0, sx * 40 })
	end)

	-- ----- top platform with railing (single, mid-tank), relief valves, manway
	local yPl = yTop + 0.35
	local plW = 3.0
	local plZc, plL = (zPl0 + zPl1) / 2, zPl1 - zPl0
	b:P("Platform", "Block", { plW, 0.12, plL }, { 0, yPl, plZc }, "#b3b9c1", "DiamondPlate")
	b:P("PlatformFrame", "Block", { plW + 0.1, 0.18, plL + 0.1 }, { 0, yPl - 0.12, plZc }, "#5d636b", "Metal")
	K.sym(function(sx)
		b:P("PlatformSaddle", "Block", { 0.25, yPl - tankTopY(plW / 2 - 0.2) + 0.1, plL - 0.4 }, { sx * (plW / 2 - 0.2), (yPl + tankTopY(plW / 2 - 0.2)) / 2 - 0.05, plZc }, "#5d636b", "Metal")
	end)
	local railY = yPl + 1.3
	local railC = "#f0c020"
	for _, px in ipairs({ -plW / 2, plW / 2 }) do
		for _, pz in ipairs({ zPl0, plZc, zPl1 }) do
			b:cylY("RailPost", railY - yPl, 0.14, { px, (railY + yPl) / 2, pz }, railC, "Metal")
		end
		b:cylZ("RailTop", plL, 0.16, { px, railY, plZc }, railC, "Metal")
		b:cylZ("RailMid", plL, 0.12, { px, (railY + yPl) / 2 + 0.1, plZc }, railC, "Metal")
	end
	for _, pz in ipairs({ zPl0, zPl1 }) do
		b:cylX("RailEnd", plW, 0.16, { 0, railY, pz }, railC, "Metal")
	end
	b:cylY("Manway", 0.35, 1.7, { 0.3, yPl + 0.22, plZc + 0.9 }, alu, "Metal")
	b:cylY("ManwayLid", 0.12, 1.9, { 0.3, yPl + 0.45, plZc + 0.9 }, K.shade(alu, 1.12), "Metal")
	for i, dz in ipairs({ -1.6, -0.9 }) do
		b:cylY("ReliefValve", 0.8, 0.4, { -0.6, yPl + 0.45, plZc + dz }, "#5d636b", "Metal")
		b:cylY("ReliefCap", 0.18, 0.55, { -0.6, yPl + 0.9, plZc + dz }, "#d42027")
	end
	b:cylZ("Gauge", 0.15, 0.55, { 0.8, yPl + 0.5, plZc - 1.3 }, "#f4f4ee")
	b:cylZ("GaugeRing", 0.12, 0.65, { 0.8, yPl + 0.5, plZc - 1.34 }, C.chrome, "Metal")
	b:P("GaugePost", "Block", { 0.12, 0.4, 0.12 }, { 0.8, yPl + 0.2, plZc - 1.25 }, "#5d636b", "Metal")
	-- side ladder (left) up to the platform: vertical part + steps over the shoulder
	local lz = plZc - 1.0
	local lx = -(TRd + 0.45)
	for _, dz in ipairs({ -0.5, 0.5 }) do
		b:cylY("LadderRail", yTc + 1.2 - 1.3, 0.15, { lx, (yTc + 1.2 + 1.3) / 2, lz + dz }, alu, "Metal")
	end
	for y = 1.7, yTc + 1.0, 0.65 do
		b:cylZ("LadderRung", 1.0, 0.12, { lx, y, lz }, alu, "Metal")
	end
	for _, y in ipairs({ 2.6, yTc - 1.0 }) do
		b:P("LadderStandoff", "Block", { TRd + 0.45 - math.sqrt(math.max(0, TRd * TRd - (y - yTc) ^ 2)) + 0.1, 0.12, 0.12 }, { lx + (TRd + 0.45 - math.sqrt(math.max(0, TRd * TRd - (y - yTc) ^ 2))) / 2, y, lz }, "#5d636b", "Metal")
	end
	-- steps from the ladder top over the tank shoulder to the platform
	local s0x, s0y = lx, yTc + 1.2
	local s1x, s1y = -plW / 2, yPl
	for i = 1, 3 do
		local t = i / 4
		local sxp, syp = s0x + (s1x - s0x) * t, s0y + (s1y - s0y) * t
		b:P("ShoulderStep", "Block", { 0.6, 0.1, 1.0 }, { sxp, syp, lz }, "#b3b9c1", "DiamondPlate")
		b:P("ShoulderStepLeg", "Block", { 0.1, syp - tankTopY(math.abs(sxp)) + 0.1, 0.1 }, { sxp, (syp + tankTopY(math.abs(sxp))) / 2, lz }, "#5d636b", "Metal")
	end
	local hdx, hdy = s1x - s0x, s1y - s0y
	local hLen = math.sqrt(hdx * hdx + hdy * hdy)
	local hAng = math.deg(math.atan(hdy / hdx))
	for _, dz in ipairs({ -0.5, 0.5 }) do
		b:P("LadderHandrail", "Block", { hLen + 0.3, 0.14, 0.14 }, { (s0x + s1x) / 2, (s0y + s1y) / 2 + 1.2, lz + dz }, railC, "Metal", { 0, 0, hAng })
		b:cylY("LadderHandPost", 1.25, 0.14, { s0x, s0y + 0.6, lz + dz }, railC, "Metal")
	end

	-- ----- coupler, glad hands, landing gear
	b:P("UpperCoupler", "Block", { 4.4, 0.25, 7.5 }, { 0, yFW + 0.12, zFW + 0.9 }, "#2c2e33")
	b:cylY("Kingpin", 0.35, 0.45, { 0, yFW - 0.12, zFW }, C.steel, "Metal")
	K.sym(function(sx)
		local sy0 = tankBottomY(2.1)
		b:P("CouplerSaddle", "Block", { 0.3, sy0 - yFW + 0.1, 7.5 }, { sx * 2.05, (sy0 + yFW) / 2, zFW + 0.9 }, "#2c2e33")
	end)
	b:P("GladHandBox", "Block", { 1.2, 0.6, 0.3 }, { 0, yFW + 1.4, zT0 - 2.35 }, "#2c2e33")
	b:P("AirLineRed", "Block", { 0.12, 0.12, 2.0 }, { -0.35, yFW + 1.0, zS1 + 1.2 }, "#c62828", nil, { -10, 0, 0 })
	b:P("AirLineBlue", "Block", { 0.12, 0.12, 2.0 }, { 0.0, yFW + 0.95, zS1 + 1.2 }, "#2a62c8", nil, { -10, 0, 0 })
	b:P("ElecLine", "Block", { 0.12, 0.12, 2.0 }, { 0.35, yFW + 1.0, zS1 + 1.2 }, "#e0b020", nil, { -10, 0, 0 })
	local legTop = tankBottomY(2.3)
	K.sym(function(sx)
		local lx2 = sx * 2.3
		b:P("LegUpper", "Block", { 0.55, legTop - 2.4, 0.55 }, { lx2, (legTop + 2.4) / 2, zLeg }, "#2c2e33")
		b:P("LegLower", "Block", { 0.4, 1.9, 0.4 }, { lx2, 1.55, zLeg }, "#3a3d44")
		b:P("LegFoot", "Block", { 0.9, 0.18, 0.9 }, { lx2, 0.6, zLeg }, "#2c2e33")
		b:P("LegBrace", "Block", { 0.18, 0.18, 2.6 }, { lx2, 3.8, zLeg - 1.0 }, "#2c2e33", nil, { -35, 0, 0 })
		b:P("LegPad", "Block", { 0.9, 0.3, 1.4 }, { lx2, legTop - 0.05, zLeg }, "#2c2e33")
	end)
	b:P("LegCross", "Block", { 4.6, 0.2, 0.2 }, { 0, 2.7, zLeg }, "#2c2e33")
	b:P("LegGearbox", "Block", { 0.4, 0.5, 0.5 }, { 2.75, 3.6, zLeg }, "#2c2e33")
	b:P("LegCrank", "Block", { 0.1, 0.9, 0.1 }, { 3.0, 3.2, zLeg }, C.steel, "Metal")

	-- ----- under-belly gear: valve cabinet, internal valves, piping, hose tubes, emergency shut-offs
	local bz0, bz1 = 5.0, 11.0
	local bY1 = tankBottomY(0) + 0.05
	b:P("BellyCabinet", "Block", { 4.6, 1.8, bz1 - bz0 }, { 0, bY1 - 0.9 - 0.1, (bz0 + bz1) / 2 }, alu, "Metal")
	K.sym(function(sx)
		b:P("BellyCabinetDoor", "Block", { 0.05, 1.5, (bz1 - bz0) / 2 - 0.2 }, { sx * 2.32, bY1 - 1.0, bz0 + (bz1 - bz0) / 4 }, K.shade(alu, 1.1), "Metal")
		b:P("BellyCabinetDoor", "Block", { 0.05, 1.5, (bz1 - bz0) / 2 - 0.2 }, { sx * 2.32, bY1 - 1.0, bz1 - (bz1 - bz0) / 4 }, K.shade(alu, 1.1), "Metal")
		b:P("BellyLatch", "Block", { 0.08, 0.3, 0.12 }, { sx * 2.36, bY1 - 1.0, (bz0 + bz1) / 2 }, C.black)
		b:P("BellySaddle", "Block", { 0.3, tankBottomY(2.1) - bY1 + 0.15, bz1 - bz0 }, { sx * 2.1, (tankBottomY(2.1) + bY1) / 2, (bz0 + bz1) / 2 }, "#5d636b", "Metal")
		-- hose tubes hung from the vessel
		local hx, hy = sx * 3.05, 3.5
		b:cylZ("HoseTube", 13.0, 0.62, { hx, hy, 6.6 }, alu, "Metal")
		b:cylZ("HoseTubeCap", 0.2, 0.72, { hx, hy, 0.1 }, C.black)
		b:cylZ("HoseTubeCap", 0.2, 0.72, { hx, hy, 13.1 }, C.black)
		for _, z in ipairs({ 1.5, 11.7 }) do
			local ty = tankBottomY(2.8)
			b:P("HoseHanger", "Block", { 0.15, ty - hy + 0.1, 0.25 }, { sx * 2.8, (ty + hy) / 2, z }, "#5d636b", "Metal")
		end
		-- emergency shut-off handle (red) at the front corner
		b:P("ShutoffBracket", "Block", { 0.15, 0.8, 0.15 }, { sx * 3.3, 4.6, zT0 + 0.8 }, "#5d636b", "Metal")
		b:P("ShutoffHandle", "Block", { 0.5, 0.12, 0.12 }, { sx * 3.45, 4.2, zT0 + 0.8 }, "#d42027")
	end)
	-- internal valve + liquid / vapour lines from the vessel bottom into the cabinet
	b:cylY("InternalValve", 0.5, 1.1, { 0, bY1 + 0.05, 4.0 }, "#5d636b", "Metal")
	b:cylZ("LiquidLine", 2.0, 0.45, { -0.7, bY1 - 0.5, 4.2 }, "#d42027")
	b:cylZ("VapourLine", 2.0, 0.35, { 0.7, bY1 - 0.4, 4.2 }, "#e0b020")
	b:cylZ("PumpLine", 3.0, 0.4, { 0.0, bY1 - 1.6, 12.4 }, alu, "Metal")
	b:P("Pump", "Block", { 1.0, 0.9, 1.2 }, { 0, bY1 - 1.7, 13.4 }, "#d42027")

	-- ----- running gear
	local zSub0, zSub1 = zTA[1] - 2.4, zBumper
	local ySub1 = tankBottomY(0) + 0.05
	K.sym(function(sx)
		b:P("SubframeRail", "Block", { 0.32, ySub1 - 3.3, zSub1 - zSub0 }, { sx * 1.3, (ySub1 + 3.3) / 2, (zSub0 + zSub1) / 2 }, "#2c2e33")
		b:P("SubframeSaddle", "Block", { 0.3, tankBottomY(2.0) - ySub1 + 0.2, zSub1 - zSub0 - 1.0 }, { sx * 2.0, (tankBottomY(2.0) + ySub1) / 2, (zSub0 + zSub1) / 2 }, "#2c2e33")
		for _, z in ipairs(zTA) do
			truckWheel(b, { x = sx * trackT, z = z, r = rT, w = wT, side = sx, dual = true, rim = "#e8eaee", name = "T" .. z })
			b:P("TrailerHanger", "Block", { 0.35, 3.3 - rT, 0.45 }, { sx * 1.3, (3.3 + rT) / 2, z - 0.7 }, C.black)
			b:cylY("TrailerAirBag", 0.8, 0.75, { sx * 1.3, rT + 1.0, z + 0.8 }, "#2a2b30")
		end
		-- black poly fenders over each axle (single arcs) + mud flaps
		for _, z in ipairs(zTA) do
			K.archLip(b, { x = sx * trackT, y = rT, z = z, R = rT + 0.28, width = 2.3, thick = 0.1, from = -60, to = 60, segments = 5, color = C.trim })
		end
		b:P("FenderBar", "Block", { 0.9, 0.12, zTA[3] - zTA[1] }, { sx * 1.8, 2 * rT + 0.35, zTA[2] }, "#2c2e33")
		b:P("TrailerMudFlap", "Block", { 2.3, 2.4, 0.08 }, { sx * trackT, 1.5, zTA[3] + rT + 0.45 }, C.black)
		b:P("FenderMarker", "Block", { 0.12, 0.16, 0.4 }, { sx * (trackT + wT + 0.1), 2 * rT + 0.3, zTA[1] }, C.amber, "Neon")
	end)
	for _, z in ipairs(zTA) do
		b:cylX("TrailerAxle", 2 * trackT - 2 * wT, 0.45, { 0, rT, z }, C.black)
	end

	-- ----- rear: light bar, underride bumper, placard, plate
	local zLB = zBumper - 0.35
	b:P("RearLightBar", "Block", { 7.6, 0.8, 0.3 }, { 0, 3.0, zLB }, "#1d1e22")
	K.sym(function(sx)
		for _, x in ipairs({ 3.25, 2.55 }) do
			b:cylZ("TailBezel", 0.12, 0.62, { sx * x, 3.0, zLB + 0.16 }, C.chrome, "Metal")
			b:cylZ("TailLamp", 0.12, 0.5, { sx * x, 3.0, zLB + 0.2 }, C.tail, "Neon")
		end
		b:cylZ("TurnBezel", 0.12, 0.62, { sx * 1.85, 3.0, zLB + 0.16 }, C.chrome, "Metal")
		b:cylZ("TurnLamp", 0.12, 0.5, { sx * 1.85, 3.0, zLB + 0.2 }, C.amber, "Neon")
		b:P("RearPost", "Block", { 0.3, 1.5, 0.3 }, { sx * 1.3, 1.95, zBumper - 0.25 }, "#2c2e33")
	end)
	for i = -1, 1 do
		b:P("RearIdLamp", "Block", { 0.22, 0.16, 0.1 }, { i * 0.4, 3.25, zLB + 0.18 }, C.tail, "Neon")
	end
	b:P("UnderrideBar", "Block", { 7.5, 0.55, 0.5 }, { 0, 1.0, zBumper - 0.15 }, "#2c2e33")
	for i = 0, 5 do
		local tw = 7.4 / 6
		b:P("BumperTape", "Block", { tw, 0.3, 0.04 }, { -3.7 + tw * (i + 0.5), 1.0, zBumper + 0.12 }, i % 2 == 0 and "#e0242c" or "#f4f4f4")
	end
	b:P("RearPlate", "Block", { 1.5, 0.42, 0.06 }, { 0, 2.35, zLB + 0.17 }, C.plate)
	b:P("RearPlateText", "Block", { 1.05, 0.14, 0.04 }, { 0, 2.35, zLB + 0.21 }, "#2a3a6a")
	-- placard on a holder hung under the rear head
	b:P("PlacardHolder", "Block", { 1.3, 1.3, 0.08 }, { 0, 4.25, zLB + 0.05 }, "#2c2e33")
	placard(b, "z", 1, 0, 4.25, zLB + 0.12, 1.25)
	-- rear head: red/white chevron tape ring + upper red ID lights
	K.sym(function(sx)
		b:P("RearHeadLamp", "Block", { 0.3, 0.16, 0.1 }, { sx * 1.2, yTop - 0.6, zT1 + headL / 2 * math.sqrt(1 - (1.2 / TRd) ^ 2 - (2.9 / TRd) ^ 2) }, C.tail, "Neon")
	end)

	return b:spec(p.id, G.info.name, {
		dims = K.dims({ r = r, w = wD, track = trackD, axles = { zSteer, zD1, zD2, zTA[1], zTA[2], zTA[3] }, length = zT1 + headL / 2 - zNose, width = W, height = railY }),
	})
end

G.samples = {
	{ id = "tanker_lpg", color = "#138a52", tank = "#f4f5f2" },
	{ id = "tanker_lpg_burgundy", color = "#8a1c2b", tank = "#f4f5f2" },
}

return G
