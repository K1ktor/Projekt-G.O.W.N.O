--!nonstrict
-- "Delivery Van" — modern high-roof panel van (one-box). Front = -Z, ground y = 0, our right = +X.
-- Short sloped hood, big raked windshield, cab with 2 seats + bulkhead, sliding side door on the right,
-- twin rear doors, tall vertical tail lights, black lower cladding, steel wheels with hubcaps.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Delivery Van", category = "van" }

function G.build(p)
	local col = p.color or "#f4f4f4"
	local stripe = p.stripe or "#ff6a13"
	local stripe2 = p.stripe2 or K.shade(stripe, 0.75)
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.86)
	local clad = "#26272c" -- black lower plastic cladding

	-- ===== manifest (studs) =====
	local W, L = 7.0, 17.5
	local r, ww = 1.45, 1.1
	local zF, zRr = -5.55, 5.45 -- wheelbase 11.0
	local track = W / 2 - ww / 2 + 0.05
	local zNose, zTail = -L / 2, L / 2
	local yB = 0.75 -- sill bottom (ground clearance)
	local yBelt = 3.55 -- top of lower body / bottom of upper body panels
	local yHoodF, yHoodR = 3.95, 4.75 -- hood height at nose / at windshield base
	local yWin = 4.85 -- cab side-window bottom (belt line)
	local yRoof = 7.95 -- roof underside (top of windshield / side panels)
	local roofH = 0.55
	local zWsBase, zWsTop = -6.3, -3.95 -- windshield base / top
	local zBulk = -1.95 -- bulkhead = front face of cargo box, B-pillar
	local zHood = zNose + 0.35 -- front edge of the hood
	local R = r + 0.28 -- arch radius
	local yFloor = 3.4 -- cab floor

	-- ===== wheels =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zRr } }, { style = "steel", rim = "#3b3d44", hubcap = "#c7ccd3" })

	-- ===== lower body with arches + black cladding =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zNose + 0.55, zRear = zTail - 0.35, color = col, arches = { { z = zF, y = r, R = R }, { z = zRr, y = r, R = R } } })
	K.sym(function(sx)
		local xs = sx * (W / 2 + 0.04)
		-- chunky black arch flares
		for _, az in ipairs({ zF, zRr }) do
			K.archLip(b, { x = sx * (W / 2 - 0.08), y = r, z = az, R = R - 0.12, color = clad, width = 0.4, thick = 0.45, segments = 12, from = -90, to = 90 })
		end
		-- side cladding strip along the sill (between the arches and at the ends)
		b:P("SideCladding", "Block", { 0.1, 0.75, (zRr - R) - (zF + R) - 0.1 }, { xs, yB + 0.37, (zF + zRr) / 2 }, clad)
		b:P("SideCladdingF", "Block", { 0.1, 0.75, (zF - R) - (zNose + 0.9) }, { xs, yB + 0.37, ((zF - R) + (zNose + 0.9)) / 2 }, clad)
		b:P("SideCladdingR", "Block", { 0.1, 0.75, (zTail - 0.6) - (zRr + R) }, { xs, yB + 0.37, ((zTail - 0.6) + (zRr + R)) / 2 }, clad)
		-- side rub strip (protective moulding) at mid height
		b:P("RubStrip", "Block", { 0.12, 0.3, (zRr - R) - (zF + R) - 0.3 }, { sx * (W / 2 + 0.05), 2.35, (zF + zRr) / 2 }, clad)
	end)

	-- ===== upper body: cargo box (solid) =====
	local boxL = zTail - 0.3 - zBulk
	b:P("CargoBox", "Block", { W, yRoof - yBelt, boxL }, { 0, (yRoof + yBelt) / 2, zBulk + boxL / 2 }, col)
	-- slightly rounded rear vertical corners
	K.sym(function(sx)
		b:cylY("RearCorner", yRoof - yB, 0.5, { sx * (W / 2 - 0.25), (yRoof + yB) / 2, zTail - 0.3 }, col)
	end)
	b:P("RearFace", "Block", { W - 0.5, yRoof - yB, 0.25 }, { 0, (yRoof + yB) / 2, zTail - 0.18 }, col)

	-- ===== roof (one piece over cab + box, rounded side edges, ribs) =====
	local roofZ0, roofZ1 = zWsTop - 0.25, zTail - 0.05
	b:roundTopZ("Roof", { W, roofH, roofZ1 - roofZ0 }, { 0, yRoof + roofH / 2, (roofZ0 + roofZ1) / 2 }, 0.4, col)
	b:cylX("RoofFront", W - 0.8, roofH * 2, { 0, yRoof + roofH - roofH, roofZ0 + roofH }, col)
	K.sym(function(sx)
		b:P("RoofFrontCorner", "Ball", { 0.8, 0.8, 0.8 }, { sx * (W / 2 - 0.4), yRoof + roofH - 0.4, roofZ0 + 0.4 }, col)
		b:P("RoofRearCorner", "Ball", { 0.8, 0.8, 0.8 }, { sx * (W / 2 - 0.4), yRoof + 0.15, roofZ1 - 0.4 }, col)
	end)
	for i = 0, 4 do
		b:P("RoofRib", "Block", { W - 1.4, 0.1, 0.35 }, { 0, yRoof + roofH + 0.04, -1.4 + i * 2.2 }, dark)
	end
	-- roof marker lights: amber at the front, red at the rear corners
	K.sym(function(sx)
		b:P("MarkerF", "Block", { 0.45, 0.16, 0.2 }, { sx * 2.4, yRoof + roofH - 0.02, roofZ0 + 0.05 }, C.amber, "Neon")
		b:P("MarkerR", "Block", { 0.22, 0.45, 0.1 }, { sx * (W / 2 - 0.35), yRoof + roofH * 0.2, zTail + 0.0 }, C.tail, "Neon")
	end)
	b:P("BrakeLight3", "Block", { 1.6, 0.18, 0.1 }, { 0, yRoof - 0.1, zTail + 0.0 }, C.tail, "Neon")

	-- ===== hood + nose =====
	local hoodL = zWsBase + 0.1 - zHood
	b:P("HoodBase", "Block", { W - 0.3, yHoodF - yBelt, hoodL }, { 0, (yHoodF + yBelt) / 2, zHood + hoodL / 2 }, col)
	b:P("HoodSlope", "Wedge", { W - 0.3, yHoodR - yHoodF, hoodL }, { 0, (yHoodR + yHoodF) / 2, zHood + hoodL / 2 }, col)
	b:cylX("HoodNose", W - 0.9, 0.7, { 0, yHoodF - 0.35, zHood }, col)
	K.sym(function(sx)
		-- rounded hood side edges
		b:P("HoodEdge", "Wedge", { 0.15, yHoodR - yHoodF + 0.01, hoodL }, { sx * (W / 2 - 0.08), (yHoodR + yHoodF) / 2, zHood + hoodL / 2 }, dark)
		b:P("NoseCorner", "Ball", { 0.7, 0.7, 0.7 }, { sx * (W / 2 - 0.45), yHoodF - 0.35, zHood }, col)
		b:cylY("NoseCornerV", yHoodF - 0.35 - yB - 1.0, 0.7, { sx * (W / 2 - 0.45), (yHoodF - 0.35 + yB + 1.0) / 2, zHood }, col)
	end)
	b:P("FrontPanel", "Block", { W - 0.9, yHoodF - 0.35 - yB - 1.0, 0.7 }, { 0, (yHoodF - 0.35 + yB + 1.0) / 2, zHood }, col)
	-- hood crease + cowl / wipers
	K.sym(function(sx)
		b:P("HoodCrease", "Wedge", { 0.1, yHoodR - yHoodF, hoodL - 0.4 }, { sx * 1.6, (yHoodR + yHoodF) / 2 + 0.03, zHood + hoodL / 2 + 0.2 }, dark)
		b:P("Wiper", "Block", { 2.2, 0.08, 0.1 }, { sx * 1.3, yHoodR + 0.07, zWsBase + 0.25 }, C.black, nil, { 25, sx * 8, 0 })
	end)
	b:P("Cowl", "Block", { W - 0.7, 0.12, 0.45 }, { 0, yHoodR + 0.02, zWsBase + 0.1 }, C.trim)

	-- ===== front face =====
	local zFace = zNose
	-- bumper (black, wraps around the corners)
	b:roundBoxX("FrontBumper", { W - 0.5, 1.4, 1.0 }, { 0, yB + 0.75, zNose + 0.5 }, 0.35, clad)
	K.sym(function(sx)
		b:cylY("FrontBumperCorner", 1.4, 1.0, { sx * (W / 2 - 0.5), yB + 0.75, zNose + 0.5 }, clad)
		K.lamp(b, { name = "Fog", x = sx * 2.5, y = yB + 0.55, z = zFace + 0.03, w = 0.55, h = 0.22, dir = -1 })
	end)
	b:P("BumperIntake", "Block", { 3.4, 0.4, 0.1 }, { 0, yB + 0.55, zFace - 0.01 }, C.black)
	b:P("BumperStep", "Block", { W - 1.4, 0.1, 0.5 }, { 0, yB + 1.47, zNose + 0.55 }, "#3a3b42", "DiamondPlate")
	K.plate(b, yB + 0.95, zFace - 0.02, -1)
	-- grille: wide black with 3 slats + body-colour bar on top
	local gy = yB + 2.05
	b:P("Grille", "Block", { 3.6, 1.0, 0.1 }, { 0, gy, zFace - 0.02 }, C.black)
	for i = -1, 1 do
		b:P("GrilleSlat", "Block", { 3.5, 0.1, 0.08 }, { 0, gy + i * 0.28, zFace - 0.08 }, "#3c3e46", "Metal")
	end
	b:P("GrilleFrame", "Block", { 3.8, 0.14, 0.12 }, { 0, gy + 0.55, zFace - 0.05 }, C.chrome, "Metal")
	b:P("Badge", "Cylinder", { 0.08, 0.42, 0.42 }, { 0, gy + 0.05, zFace - 0.12 }, C.chrome, "Metal", { 0, 90, 0 })
	-- headlights: big housings swept into the corners
	K.sym(function(sx)
		local hx = sx * 2.65
		b:P("HeadHousing", "Block", { 1.7, 1.05, 0.2 }, { hx, gy + 0.3, zFace - 0.04 }, C.black)
		b:P("Headlight", "Block", { 0.75, 0.65, 0.12 }, { hx - sx * 0.35, gy + 0.33, zFace - 0.1 }, C.head, "Neon")
		b:P("HeadlightInner", "Block", { 0.6, 0.55, 0.12 }, { hx + sx * 0.38, gy + 0.36, zFace - 0.1 }, "#dfe8f2", "Glass")
		b:P("HeadDRL", "Block", { 1.5, 0.09, 0.1 }, { hx, gy - 0.1, zFace - 0.11 }, C.drl, "Neon")
		-- wrap-around indicator on the corner
		b:P("Indicator", "Block", { 0.12, 0.4, 0.45 }, { sx * (W / 2 - 0.1), gy + 0.2, zFace + 0.4 }, C.amber, "Neon")
		-- side repeater
		b:P("Repeater", "Block", { 0.06, 0.12, 0.35 }, { sx * (W / 2 + 0.04), 3.2, zF - R - 0.45 }, C.amber, "Neon")
	end)

	-- ===== cab: pillars, glass, doors =====
	local hWs = yRoof - yHoodR
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hWs ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hWs))
	local yWsMid = (yRoof + yHoodR) / 2
	local cabW = W - 0.2
	K.glass(b, "Windshield", { cabW - 0.5, wsLen, 0.1 }, { 0, yWsMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	b:P("WsFrameTop", "Block", { cabW - 0.4, 0.22, 0.2 }, { 0, yRoof - 0.06, zWsTop + 0.02 }, C.black)
	b:P("Visor", "Block", { 1.2, 0.08, 0.6 }, { -1.5, yRoof - 0.5, zWsTop + 0.5 }, C.interior, nil, nil, nil, "interior")
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		local xs = sx * (W / 2 + 0.01)
		-- A pillar (black, follows the windshield rake)
		b:P("APillar", "Block", { 0.45, wsLen + 0.05, 0.35 }, { sx * (cabW / 2 - 0.05), yWsMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("APillarTrim", "Block", { 0.47, wsLen, 0.12 }, { sx * (cabW / 2 - 0.05), yWsMid, (zWsBase + zWsTop) / 2 - 0.15 }, C.black, nil, { wsAng, 0, 0 })
		-- door panel below the window (cab is hollow above the floor)
		b:P("CabDoor", "Block", { 0.25, yWin - yBelt, zBulk - zWsBase + 0.05 }, { sx * (W / 2 - 0.125), (yWin + yBelt) / 2, (zWsBase + zBulk) / 2 }, col)
		-- side glass: rectangle + front wedge following the A pillar
		local hG = yRoof - yWin
		K.glass(b, "SideGlass", { 0.1, hG, zBulk - zWsTop - 0.3 }, { sx * (W / 2 - 0.12), (yRoof + yWin) / 2, (zWsTop + zBulk - 0.3) / 2 })
		local zA = zWsBase + (yWin - yHoodR) * math.tan(math.rad(wsAng)) -- A pillar z at the belt line
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zA }, { sx * (W / 2 - 0.12), (yRoof + yWin) / 2, (zA + zWsTop) / 2 }, nil, nil, "Wedge")
		-- triangle filler under the A pillar between hood and belt
		b:P("CabCheek", "Block", { 0.25, yWin - yHoodR + 0.05, zA - zWsBase + 0.1 }, { sx * (W / 2 - 0.125), (yWin + yHoodR) / 2, (zA + zWsBase) / 2 }, col)
		-- B pillar (black, glass frame)
		b:P("BPillar", "Block", { 0.3, hG, 0.5 }, { sx * (W / 2 - 0.1), (yRoof + yWin) / 2, zBulk - 0.15 }, C.black)
		b:P("WinFrameBot", "Block", { 0.16, 0.12, zBulk - zA }, { sx * (W / 2 - 0.02), yWin + 0.02, (zA + zBulk) / 2 }, C.black)
		b:P("DripRail", "Block", { 0.1, 0.1, zBulk - zWsTop + 0.2 }, { sx * (W / 2 - 0.02), yRoof - 0.04, (zWsTop + zBulk) / 2 }, C.black)
		-- cab door lines + handle
		b:P("DoorLineF", "Block", { 0.04, yWin - yB - 0.9, 0.05 }, { xs, (yWin + yB + 0.9) / 2, zWsBase + 0.25 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yRoof - yB - 0.9, 0.05 }, { xs, (yRoof + yB + 0.9) / 2, zBulk + 0.12 }, C.black)
		b:P("DoorHandleBase", "Block", { 0.06, 0.22, 0.7 }, { xs, yWin - 0.45, zBulk - 0.75 }, C.black)
		K.handle(b, xs + sx * 0.02, yWin - 0.45, zBulk - 0.75, sx)
		-- big van mirrors
		b:P("MirrorArm", "Block", { 0.55, 0.14, 0.2 }, { sx * (W / 2 + 0.2), yWin + 0.15, zA + 0.35 }, C.black)
		b:P("Mirror", "Block", { 0.32, 1.05, 0.55 }, { sx * (W / 2 + 0.55), yWin + 0.35, zA + 0.4 }, C.black)
		b:P("MirrorCap", "Block", { 0.34, 0.5, 0.57 }, { sx * (W / 2 + 0.55), yWin + 0.62, zA + 0.38 }, col)
		b:P("MirrorGlass", "Block", { 0.26, 0.9, 0.04 }, { sx * (W / 2 + 0.55), yWin + 0.35, zA + 0.69 }, "#9fb4c8", "Glass")
	end)

	-- ===== side details on the cargo box =====
	local yStripe = yBelt + 0.15
	K.sym(function(sx)
		local xs = sx * (W / 2 + 0.01)
		-- colour stripes along the whole side (cab doors included)
		b:P("Stripe", "Block", { 0.04, 0.5, zTail - 0.6 - (zWsBase + 0.2) }, { xs + sx * 0.01, yStripe, (zTail - 0.6 + zWsBase + 0.2) / 2 }, stripe)
		b:P("Stripe2", "Block", { 0.04, 0.1, zTail - 0.6 - (zBulk + 0.6) }, { xs + sx * 0.01, yStripe + 0.42, (zTail - 0.6 + zBulk + 0.6) / 2 }, stripe2)
		-- shoulder crease along the cargo box at the window line
		b:P("BoxCrease", "Block", { 0.06, 0.08, zTail - 0.7 - zBulk }, { xs + sx * 0.01, yWin + 0.02, (zTail - 0.7 + zBulk) / 2 }, dark)
		b:P("BoxCreaseLow", "Block", { 0.06, 0.06, zTail - 0.7 - zBulk }, { xs + sx * 0.01, yWin - 0.08, (zTail - 0.7 + zBulk) / 2 }, K.shade(col, 1.08))
		-- rear pillar line (rear doors start)
		b:P("RearDoorEdge", "Block", { 0.04, yRoof - yB - 0.9, 0.05 }, { xs, (yRoof + yB + 0.9) / 2, zTail - 0.75 }, C.black)
	end)
	-- right side (+X): sliding door outline + rail
	local xR = W / 2 + 0.015
	local sd0, sd1 = zBulk + 0.35, zBulk + 4.9
	local ySdTop = yRoof - 0.55
	b:P("SlideDoorFront", "Block", { 0.04, ySdTop - yB - 0.9, 0.05 }, { xR, (ySdTop + yB + 0.9) / 2, sd0 }, C.black)
	b:P("SlideDoorRear", "Block", { 0.04, ySdTop - yB - 0.9, 0.05 }, { xR, (ySdTop + yB + 0.9) / 2, sd1 }, C.black)
	b:P("SlideDoorTop", "Block", { 0.04, 0.05, sd1 - sd0 }, { xR, ySdTop, (sd0 + sd1) / 2 }, C.black)
	b:P("SlideDoorWin", "Block", { 0.05, 1.8, 2.6 }, { xR + 0.005, ySdTop - 1.35, sd0 + 1.55 }, "#1a222c", "Glass")
	local railL = zTail - 1.0 - sd1
	b:P("SlideRail", "Block", { 0.1, 0.16, railL + 0.4 }, { xR + 0.03, yRoof - 2.45, sd1 + railL / 2 - 0.2 }, C.black)
	b:P("SlideRailCover", "Block", { 0.06, 0.05, railL }, { xR + 0.07, yRoof - 2.33, sd1 + railL / 2 }, C.steel, "Metal")
	b:P("SlideHandleBase", "Block", { 0.06, 0.22, 0.75 }, { xR, yWin - 0.45, sd1 - 0.6 }, C.black)
	K.handle(b, xR + 0.02, yWin - 0.45, sd1 - 0.6, 1)
	-- left side (-X): fuel flap
	b:P("FuelFlap", "Block", { 0.05, 0.55, 0.5 }, { -W / 2 - 0.02, 2.75, zRr - R - 0.8 }, dark)

	-- ===== rear: twin doors, windows, tall tail lights, bumper with step =====
	local zBack = zTail + 0.0
	local doorW = W - 1.2
	b:P("DoorSplit", "Block", { 0.06, yRoof - yB - 1.1, 0.05 }, { 0, (yRoof + yB + 1.1) / 2 - 0.1, zBack + 0.02 }, C.black)
	b:P("DoorTopLine", "Block", { doorW, 0.05, 0.05 }, { 0, yRoof - 0.2, zBack + 0.02 }, C.black)
	K.sym(function(sx)
		b:P("DoorSideLine", "Block", { 0.05, yRoof - yB - 1.1, 0.05 }, { sx * doorW / 2, (yRoof + yB + 1.1) / 2 - 0.1, zBack + 0.02 }, C.black)
		-- small rear windows (dark backing so we can't see the solid box)
		b:P("RearWinFrame", "Block", { 2.1, 1.75, 0.06 }, { sx * 1.4, yRoof - 1.35, zBack + 0.02 }, C.black)
		K.glass(b, "RearWin", { 1.85, 1.5, 0.06 }, { sx * 1.4, yRoof - 1.35, zBack + 0.05 }, nil, "#0e141b")
		-- tall vertical tail lights on the rear pillars
		local tx = sx * (W / 2 - 0.32)
		b:P("TailHousing", "Block", { 0.62, 2.9, 0.14 }, { tx, 3.25, zBack + 0.03 }, C.black)
		b:P("Taillight", "Block", { 0.48, 1.35, 0.1 }, { tx, 3.95, zBack + 0.07 }, C.tail, "Neon")
		b:P("TailIndicator", "Block", { 0.48, 0.55, 0.1 }, { tx, 2.85, zBack + 0.07 }, C.amber, "Neon")
		b:P("TailReverse", "Block", { 0.48, 0.45, 0.1 }, { tx, 2.25, zBack + 0.07 }, C.reverse, "Neon")
		-- hinges + handles
		for _, hy in ipairs({ 2.0, 4.6, 6.9 }) do
			b:P("Hinge", "Block", { 0.3, 0.22, 0.1 }, { sx * (doorW / 2 + 0.08), hy, zBack + 0.05 }, C.black)
		end
		b:P("RearHandle", "Block", { 0.16, 0.6, 0.08 }, { sx * 0.35, 3.9, zBack + 0.05 }, C.black)
		b:P("RearReflector", "Block", { 0.5, 0.16, 0.08 }, { sx * 2.6, yB + 0.95, zBack + 0.55 }, "#c0131e", "Neon")
	end)
	b:roundBoxX("RearBumper", { W - 0.5, 1.1, 0.9 }, { 0, yB + 0.55, zTail - 0.05 }, 0.3, clad)
	K.sym(function(sx)
		b:cylY("RearBumperCorner", 1.1, 0.9, { sx * (W / 2 - 0.45), yB + 0.55, zTail - 0.05 }, clad)
	end)
	b:P("RearStep", "Block", { 3.0, 0.12, 0.7 }, { 0, yB + 1.12, zTail + 0.1 }, "#4a4c53", "DiamondPlate")
	K.plate(b, 2.25, zBack + 0.03, 1)
	b:cylZ("Exhaust", 0.5, 0.3, { -2.1, yB + 0.05, zTail + 0.25 }, C.steel, "Metal")

	-- ===== interior: floor, 2 seats, dash, steering, bulkhead =====
	b:P("CabFloor", "Block", { W - 0.5, 0.1, zBulk - zWsBase }, { 0, yBelt + 0.03, (zWsBase + zBulk) / 2 }, C.interior, nil, nil, nil, "interior")
	K.dash(b, W - 0.6, yHoodR + 0.55, zWsBase + 0.75)
	b:P("DashScreen", "Block", { 0.9, 0.55, 0.08 }, { 0, yHoodR + 0.5, zWsBase + 1.33 }, "#0f1824", "Glass", { -15, 0, 0 }, nil, "interior")
	K.seat(b, -1.6, yBelt + 0.4, zBulk - 1.4, C.seat, 1.0)
	K.seat(b, 1.6, yBelt + 0.4, zBulk - 1.4, C.seat, 1.0)
	K.sym(function(sx)
		b:P("SeatBase", "Block", { 1.3, 0.4, 1.2 }, { sx * 1.6, yBelt + 0.22, zBulk - 1.4 }, C.black, nil, nil, nil, "interior")
	end)
	K.steering(b, -1.6, yHoodR + 0.85, zWsBase + 1.7)
	b:P("Bulkhead", "Block", { W - 0.5, yRoof - yBelt - 0.1, 0.1 }, { 0, (yRoof + yBelt) / 2, zBulk - 0.05 }, "#55575f", nil, nil, nil, "interior")
	b:P("BulkheadWin", "Block", { 1.6, 0.9, 0.06 }, { 0, yRoof - 1.4, zBulk - 0.1 }, "#101820", "Glass", nil, nil, "interior")
	b:P("CabCeiling", "Block", { W - 0.5, 0.1, zBulk - zWsTop }, { 0, yRoof - 0.02, (zWsTop + zBulk) / 2 }, "#6b6d74", nil, nil, nil, "interior")
	b:P("GearStick", "Block", { 0.12, 0.6, 0.12 }, { 0, yHoodR + 0.2, zWsBase + 1.6 }, C.black, nil, { -20, 0, 0 }, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zRr }, length = L, width = W, height = yRoof + roofH }) })
end

G.samples = {
	{ id = "van_delivery", color = "#f4f4f4", stripe = "#ff6a13", stripe2 = "#1f6fd6" },
	{ id = "van_delivery_blue", color = "#1f4f9e", stripe = "#ffc21a", stripe2 = "#f4f4f4" },
}

return G
