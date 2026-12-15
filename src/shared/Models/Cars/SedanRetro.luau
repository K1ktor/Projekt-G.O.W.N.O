--!nonstrict
-- "Retro Cruiser" — 1970s-style big pillarless hardtop sedan. Long hood + long trunk deck, sharp creases,
-- stand-up chrome grille with hood ornament, quad round headlights, heavy chrome bumpers with rubber guards,
-- contrasting vinyl roof with opera windows, whitewall tyres on steel wheels with chrome hubcaps, bench seats.
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Retro Cruiser", category = "sedan" }

-- Strip from point A to point B: local Y runs along A->B, local X = thickness, local Z = width.
local function strip(b, n, shape, a, bb, thick, width, col, mat, tr, grp)
	local dx, dy, dz = bb[1] - a[1], bb[2] - a[2], bb[3] - a[3]
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local alpha = math.deg(math.atan2(dz, dy))
	local gamma = math.deg(-math.asin(dx / len))
	return b:P(n, shape or "Block", { thick, len, width }, { (a[1] + bb[1]) / 2, (a[2] + bb[2]) / 2, (a[3] + bb[3]) / 2 }, col, mat, { alpha, 0, gamma }, tr, grp)
end

-- whitewall ring on the outer tyre face (white band between the sidewall and the rim)
local function whitewall(b, x, y, z, r, sx, face)
	b:cylX("Whitewall", 0.03, 2 * r * 0.84, { x + sx * face + sx * 0.065, y, z }, "#f4f2ea", "SmoothPlastic", "wheel")
	b:cylX("WhitewallInner", 0.04, 2 * r * 0.71, { x + sx * face + sx * 0.07, y, z }, K.C.sidewall, "SmoothPlastic", "wheel")
end

function G.build(p)
	local col = p.color or "#7fd1b9"
	local vinyl = p.roof or "#f1eee4"
	local b = K.new()
	local C = K.C
	local chrome = C.chrome
	-- ===== manifest (studs) =====
	local L, W = 18.0, 7.0
	local r, ww = 1.3, 1.05 -- smaller wheels, tall sidewalls (period-correct)
	local zF, zR = -5.0, 5.6 -- wheelbase 10.6, long overhangs both ends
	local track = W / 2 - ww / 2 + 0.02
	local zNose, zTail = -L / 2, L / 2
	local yB, yBelt, ySh = 0.8, 2.95, 3.35 -- sill bottom, top of lower body, hood/deck/belt height
	local yRoof = 4.95 -- roof underside (vinyl top ~5.25)
	local R = r + 0.32 -- generous 70s arch gap
	local tumble = 6
	local hG = yRoof - ySh
	local cab0 = 5.8
	local inset = hG * math.tan(math.rad(tumble))
	local cab1 = cab0 - 2 * inset
	local zWsB, zWsT = -2.2, -0.15 -- windshield
	local zRgT, zRgB = 3.45, 4.85 -- formal, fairly upright rear window
	local zDiv = 1.15 -- pillarless: front/rear door glass meet here
	local zCp = 2.55 -- C pillar (vinyl) starts here
	local dark = K.shade(col, 0.72)
	local lite = K.shade(col, 1.15)
	local yMid = (yRoof + ySh) / 2

	-- ===== wheels: body-colour steel wheels, chrome dog-dish hubcaps, whitewalls =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = "steel", rim = p.rim or K.shade(col, 0.9), hubcap = chrome, rimRatio = 0.6 })
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			whitewall(b, sx * track, r, az, r, sx, ww / 2)
		end
	end)

	-- ===== lower body + arches (chrome wheel-opening mouldings) =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zNose + 0.3, zRear = zTail - 0.3, color = col, slices = 12, arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } } })
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			K.archLip(b, { x = sx * (W / 2 + 0.0), y = r, z = az, R = R, color = chrome, mat = "Metal", width = 0.08, thick = 0.08, segments = 12, from = -84, to = 84 })
		end
	end)

	-- ===== upper body: sharp-edged slab (hood, belt, deck) with crisp crease lines =====
	local z0, z1 = zNose + 0.3, zTail - 0.3
	b:P("Upper", "Block", { W, ySh - yBelt, z1 - z0 }, { 0, (ySh + yBelt) / 2, (z0 + z1) / 2 }, col)
	K.sym(function(sx)
		-- fender-top ridge (sharp crease) along the hood and deck edges
		b:P("FenderRidge", "Block", { 0.16, 0.07, z1 - z0 }, { sx * (W / 2 - 0.08), ySh + 0.03, (z0 + z1) / 2 }, lite)
		-- beltline ledge: the body side kicks out slightly under the crease
		b:P("BeltLedge", "Block", { 0.06, 0.09, z1 - z0 }, { sx * (W / 2 + 0.03), ySh - 0.06, (z0 + z1) / 2 }, lite)
		-- mid-body sharp crease
		-- mid-body sharp crease (interrupted by the wheel openings)
		local yC = 2.55
		local hw = math.sqrt(R * R - (yC - r) ^ 2) + 0.08
		for _, seg in ipairs({ { z0 + 0.05, zF - hw }, { zF + hw, zR - hw }, { zR + hw, z1 - 0.05 } }) do
			b:P("BodyCrease", "Block", { 0.05, 0.07, seg[2] - seg[1] }, { sx * (W / 2 + 0.02), yC, (seg[1] + seg[2]) / 2 }, lite)
		end
		-- hood centre bulge sides
		b:P("HoodBulgeEdge", "Block", { 0.05, 0.08, zWsB - z0 - 0.3 }, { sx * 1.1, ySh + 0.04, (z0 + zWsB - 0.3) / 2 }, dark)
	end)
	b:P("HoodBulge", "Block", { 2.2, 0.08, zWsB - z0 - 0.3 }, { 0, ySh + 0.04, (z0 + zWsB - 0.3) / 2 }, col)
	b:P("Cowl", "Block", { cab0 - 0.2, 0.07, 0.35 }, { 0, ySh + 0.03, zWsB - 0.12 }, C.black)
	K.sym(function(sx)
		b:P("Wiper", "Block", { 1.6, 0.04, 0.05 }, { sx * 1.0 - 0.3, ySh + 0.09, zWsB - 0.05 }, C.black, nil, { 0, 0, sx * 4 })
	end)
	-- trunk deck: lid seam + chrome lock
	b:P("DeckSeam", "Block", { W - 0.9, 0.02, 0.04 }, { 0, ySh + 0.005, zRgB + 0.35 }, dark)
	K.sym(function(sx)
		b:P("DeckSeamS", "Block", { 0.04, 0.02, z1 - zRgB - 0.5 }, { sx * (W / 2 - 0.45), ySh + 0.005, (zRgB + 0.35 + z1) / 2 }, dark)
	end)

	-- ===== front: stand-up chrome grille, quad round headlights =====
	local zFace = z0 - 0.02
	local gW, gH, gY = 3.3, 1.0, 2.45
	local zG = zFace - 0.22
	b:P("GrilleBox", "Block", { gW + 0.2, gH + 0.2, 0.45 }, { 0, gY, zFace - 0.08 }, chrome, "Metal")
	b:P("Grille", "Block", { gW, gH, 0.1 }, { 0, gY, zG - 0.09 }, C.black)
	for i = 1, 9 do
		b:P("GrilleBarV", "Block", { 0.06, gH - 0.02, 0.06 }, { -gW / 2 + i * gW / 10, gY, zG - 0.12 }, chrome, "Metal")
	end
	for j = -1, 1 do
		b:P("GrilleBarH", "Block", { gW - 0.02, 0.05, 0.06 }, { 0, gY + j * 0.3, zG - 0.13 }, chrome, "Metal")
	end
	b:P("GrilleCap", "Block", { gW + 0.3, 0.14, 0.55 }, { 0, gY + gH / 2 + 0.17, zFace - 0.06 }, chrome, "Metal")
	b:P("HeaderChrome", "Block", { W - 0.1, 0.07, 0.06 }, { 0, ySh - 0.06, zFace - 0.02 }, chrome, "Metal")
	-- hood ornament
	b:cylY("OrnamentBase", 0.12, 0.26, { 0, ySh + 0.14, z0 + 0.3 }, chrome, "Metal")
	b:P("Ornament", "Wedge", { 0.06, 0.32, 0.3 }, { 0, ySh + 0.35, z0 + 0.3 }, chrome, "Metal", { 0, 180, 0 })
	K.sym(function(sx)
		-- headlight bay: black square housing with chrome surround and two round lamps
		local hx = sx * 2.6
		b:P("HeadBay", "Block", { 1.55, 0.85, 0.12 }, { hx, gY, zFace - 0.02 }, C.trim)
		b:P("HeadBayChromeT", "Block", { 1.65, 0.07, 0.16 }, { hx, gY + 0.46, zFace - 0.04 }, chrome, "Metal")
		b:P("HeadBayChromeB", "Block", { 1.65, 0.07, 0.16 }, { hx, gY - 0.46, zFace - 0.04 }, chrome, "Metal")
		K.roundLamp(b, { name = "HeadlightO", x = sx * 3.0, y = gY, z = zFace - 0.08, d = 0.58, dir = -1 })
		K.roundLamp(b, { name = "HeadlightI", x = sx * 2.22, y = gY, z = zFace - 0.08, d = 0.58, dir = -1 })
		-- wrap-around side marker
		b:P("SideMarkerF", "Block", { 0.05, 0.22, 0.6 }, { sx * (W / 2 + 0.02), 2.05, z0 + 0.5 }, C.amber, "Neon")
		b:P("SideMarkerFChrome", "Block", { 0.04, 0.3, 0.7 }, { sx * (W / 2 + 0.005), 2.05, z0 + 0.5 }, chrome, "Metal")
	end)
	-- heavy chrome front bumper with rubber strip, guards and parking lights
	local function bumper(zc, dir, yC)
		local bh = 0.62
		b:P("Bumper", "Block", { W + 0.12, bh, 0.5 }, { 0, yC, zc }, chrome, "Metal")
		b:P("BumperTop", "Block", { W + 0.04, 0.1, 0.62 }, { 0, yC + bh / 2 - 0.02, zc - dir * 0.02 }, chrome, "Metal")
		b:P("BumperRub", "Block", { W - 0.6, 0.1, 0.06 }, { 0, yC - 0.05, zc + dir * 0.27 }, C.black)
		K.sym(function(sx)
			b:P("BumperWrap", "Block", { 0.16, bh, 1.1 }, { sx * (W / 2 + 0.0), yC, zc - dir * 0.75 }, chrome, "Metal")
			b:P("BumperGuard", "Block", { 0.3, 0.85, 0.3 }, { sx * 1.35, yC - 0.02, zc + dir * 0.3 }, C.black)
		end)
		b:P("Valance", "Block", { W - 0.4, 0.45, 0.4 }, { 0, yB + 0.15, zc - dir * 0.15 }, col)
	end
	bumper(zNose + 0.22, -1, 1.45)
	K.sym(function(sx)
		b:P("ParkLight", "Block", { 0.6, 0.2, 0.06 }, { sx * 2.4, 1.5, zNose - 0.06 }, C.amber, "Neon")
	end)
	K.plate(b, 0.98, zNose + 0.02, -1)

	-- ===== rear: wide horizontal tail lamps in chrome frames, chrome bumper =====
	local zBack = z1 + 0.02
	bumper(zTail - 0.22, 1, 1.45)
	K.sym(function(sx)
		local tx = sx * 2.05
		b:P("TailFrame", "Block", { 2.5, 0.68, 0.08 }, { tx, 2.42, zBack }, chrome, "Metal")
		b:P("Taillight", "Block", { 2.36, 0.54, 0.08 }, { tx, 2.42, zBack + 0.03 }, C.tail, "Neon")
		for j = -1, 1, 2 do
			b:P("TailRib", "Block", { 2.36, 0.04, 0.05 }, { tx, 2.42 + j * 0.13, zBack + 0.07 }, chrome, "Metal")
		end
		b:P("Reverse", "Block", { 0.4, 0.5, 0.05 }, { sx * 1.05, 2.42, zBack + 0.07 }, C.reverse, "Neon")
		b:P("SideMarkerR", "Block", { 0.05, 0.22, 0.6 }, { sx * (W / 2 + 0.02), 2.05, z1 - 0.5 }, C.tail, "Neon")
		b:cylZ("Exhaust", 0.5, 0.3, { sx * 2.2, 0.75, zTail - 0.2 }, chrome, "Metal")
	end)
	b:P("TailCentre", "Block", { 1.6, 0.68, 0.06 }, { 0, 2.42, zBack }, dark)
	b:P("TrunkLock", "Cylinder", { 0.06, 0.22, 0.22 }, { 0, 2.42, zBack + 0.05 }, chrome, "Metal", { 0, 90, 0 })
	b:P("TrunkChrome", "Block", { W - 0.4, 0.06, 0.05 }, { 0, ySh - 0.08, zBack + 0.01 }, chrome, "Metal")
	K.plate(b, 1.05, zTail + 0.02, 1)

	-- ===== glasshouse (pillarless hardtop, vinyl roof + wide C pillars with opera windows) =====
	local wsLen = math.sqrt((zWsT - zWsB) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsT - zWsB) / hG))
	local rgLen = math.sqrt((zRgB - zRgT) ^ 2 + hG ^ 2)
	local rgAng = math.deg(math.atan((zRgB - zRgT) / hG))
	local cabM = (cab0 + cab1) / 2
	K.glass(b, "Windshield", { cabM - 0.2, wsLen, 0.1 }, { 0, yMid, (zWsB + zWsT) / 2 }, { wsAng, 0, 0 })
	K.glass(b, "RearGlass", { cabM - 0.4, rgLen, 0.1 }, { 0, yMid, (zRgB + zRgT) / 2 }, { -rgAng, 0, 0 })
	b:roundTopZ("VinylRoof", { cab1 + 0.16, 0.3, zRgT - zWsT + 0.12 }, { 0, yRoof + 0.13, (zWsT + zRgT) / 2 }, 0.12, vinyl, "Fabric")
	b:P("RoofSeam", "Block", { 0.04, 0.02, zRgT - zWsT - 0.3 }, { 0, yRoof + 0.285, (zWsT + zRgT) / 2 }, K.shade(vinyl, 0.85), "Fabric")
	b:P("WsHeader", "Block", { cab1 + 0.1, 0.16, 0.2 }, { 0, yRoof + 0.05, zWsT }, col)
	K.sym(function(sx)
		local xb, xt = sx * cab0 / 2, sx * cab1 / 2
		local xm = (xb + xt) / 2
		local rz = sx * tumble
		-- door glass (front with vent-free wedge, rear), thin chrome divider: pillarless look
		K.glass(b, "SideGlassF", { 0.08, hG, zWsT - zWsB }, { xm, yMid, (zWsB + zWsT) / 2 }, { 0, 0, rz }, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.08, hG, zCp - zWsT + 0.05 }, { xm, yMid, (zWsT + zCp) / 2 }, { 0, 0, rz })
		strip(b, "GlassDivider", nil, { xb + sx * 0.02, ySh, zDiv }, { xt + sx * 0.02, yRoof, zDiv }, 0.1, 0.06, chrome, "Metal")
		-- A pillar: body colour with chrome cap
		strip(b, "APillar", nil, { xb, ySh, zWsB + 0.12 }, { xt, yRoof + 0.05, zWsT + 0.05 }, 0.24, 0.3, col)
		strip(b, "APillarChrome", nil, { xb + sx * 0.06, ySh + 0.02, zWsB + 0.12 }, { xt + sx * 0.06, yRoof + 0.03, zWsT + 0.05 }, 0.14, 0.12, chrome, "Metal")
		-- wide vinyl C pillar: block from zCp to the rear-glass top + sail wedge under the rear glass
		b:P("CPillar", "Block", { 0.24, hG + 0.05, zRgT - zCp + 0.02 }, { xm, yMid + 0.02, (zCp + zRgT) / 2 }, vinyl, "Fabric", { 0, 0, rz })
		b:P("CPillarSail", "Wedge", { 0.24, hG + 0.05, zRgB - zRgT }, { xm, yMid + 0.02, (zRgT + zRgB) / 2 }, vinyl, "Fabric", { 0, 180, -rz })
		-- opera window (small upright glass in chrome frame) + chrome landau bar
		local oz = zCp + 0.5
		local ox = sx * (cab0 / 2 - inset * 0.45 + 0.1)
		b:P("OperaFrame", "Block", { 0.06, 0.62, 0.5 }, { ox, yMid + 0.12, oz }, chrome, "Metal", { 0, 0, rz })
		K.glass(b, "OperaWindow", { 0.06, 0.5, 0.38 }, { ox + sx * 0.02, yMid + 0.12, oz }, { 0, 0, rz })
		b:P("LandauBar", "Block", { 0.06, 0.08, 1.0 }, { sx * (cab0 / 2 - inset * 0.3 + 0.12), ySh + 0.55, zRgT + 0.05 }, chrome, "Metal", { -18, 0, rz })
		-- chrome: drip rail along the roof edge, belt moulding, vinyl edge trim
		b:P("DripRail", "Block", { 0.06, 0.07, zRgT - zWsT + 0.1 }, { xt + sx * 0.1, yRoof - 0.02, (zWsT + zRgT) / 2 }, chrome, "Metal")
		b:P("BeltChrome", "Block", { 0.07, 0.08, zRgB - zWsB + 0.1 }, { xb + sx * 0.04, ySh + 0.03, (zWsB + zRgB) / 2 }, chrome, "Metal")
		-- doors: long front door, rear door, sharp door gaps
		local xs = sx * (W / 2 + 0.01)
		for _, dz in ipairs({ -2.35, zDiv }) do
			b:P("DoorLine", "Block", { 0.04, ySh - yB - 0.4, 0.05 }, { xs, (ySh + yB) / 2 + 0.2, dz }, C.black)
		end
		b:P("DoorLineR", "Block", { 0.04, ySh - (r + R) - 0.05, 0.05 }, { xs, (ySh + r + R) / 2 - 0.02, zR - R + 0.15 }, C.black)
		K.handle(b, xs + sx * 0.03, ySh - 0.32, -0.15, sx)
		K.handle(b, xs + sx * 0.03, ySh - 0.32, 3.0, sx)
		-- chrome rocker moulding + bodyside rubber-insert moulding
		b:P("RockerChrome", "Block", { 0.06, 0.2, zR - zF - 2 * R - 0.1 }, { xs + sx * 0.02, yB + 0.12, (zF + zR) / 2 }, chrome, "Metal")
		for _, seg in ipairs({ { z0 + 0.25, zF - R - 0.12 }, { zF + R + 0.12, zR - R - 0.12 }, { zR + R + 0.12, z1 - 0.25 } }) do
			local zc, ln = (seg[1] + seg[2]) / 2, seg[2] - seg[1]
			b:P("SideMoulding", "Block", { 0.06, 0.14, ln }, { xs + sx * 0.03, 1.9, zc }, chrome, "Metal")
			b:P("SideMouldingRub", "Block", { 0.04, 0.07, ln - 0.05 }, { xs + sx * 0.06, 1.9, zc }, C.black)
		end
		-- chrome bullet mirror on the door
		b:P("MirrorBase", "Block", { 0.3, 0.1, 0.3 }, { sx * (cab0 / 2 + 0.15), ySh + 0.07, zWsB + 0.6 }, chrome, "Metal")
		b:cylY("MirrorStem", 0.3, 0.1, { sx * (cab0 / 2 + 0.25), ySh + 0.25, zWsB + 0.6 }, chrome, "Metal")
		b:P("Mirror", "Cylinder", { 0.22, 0.42, 0.42 }, { sx * (cab0 / 2 + 0.3), ySh + 0.5, zWsB + 0.6 }, chrome, "Metal", { 0, 90, 0 })
		b:P("MirrorGlass", "Cylinder", { 0.04, 0.34, 0.34 }, { sx * (cab0 / 2 + 0.3), ySh + 0.5, zWsB + 0.72 }, "#9fb4c8", "Glass", { 0, 90, 0 })
	end)

	-- ===== interior: bench seats, big thin steering wheel =====
	local seatC = p.seat or K.shade(vinyl, 0.95)
	local floorY = ySh - 1.2
	K.dash(b, cab0 - 0.4, ySh + 0.4, -0.95, p.dash or K.shade(col, 0.55))
	b:P("DashChrome", "Block", { cab0 - 0.5, 0.06, 0.04 }, { 0, ySh + 0.15, -0.33 }, chrome, "Metal", nil, nil, "interior")
	local function bench(z, w)
		b:P("BenchCushion", "Block", { w, 0.5, 1.6 }, { 0, floorY + 0.25, z }, seatC, "Fabric", nil, nil, "interior")
		b:P("BenchBack", "Block", { w, 1.75, 0.42 }, { 0, floorY + 1.2, z + 0.82 }, seatC, "Fabric", { 14, 0, 0 }, nil, "interior")
		b:P("BenchPiping", "Block", { w + 0.02, 0.06, 0.44 }, { 0, floorY + 1.6, z + 0.92 }, K.shade(seatC, 0.8), "Fabric", { 14, 0, 0 }, nil, "interior")
		b:P("BenchPipingC", "Block", { w + 0.02, 0.06, 1.62 }, { 0, floorY + 0.5, z }, K.shade(seatC, 0.8), "Fabric", nil, nil, "interior")
	end
	bench(0.8, cab0 - 0.6)
	bench(3.05, cab0 - 0.5)
	b:P("SteeringWheel", "Cylinder", { 0.08, 1.3, 1.3 }, { -1.3, ySh + 0.55, -0.05 }, "#2a2420", "SmoothPlastic", { -28, 90, 0 }, nil, "interior")
	b:P("SteeringHub", "Cylinder", { 0.14, 0.4, 0.4 }, { -1.3, ySh + 0.55, -0.02 }, chrome, "Metal", { -28, 90, 0 }, nil, "interior")
	b:P("SteeringColumn", "Block", { 0.18, 0.18, 0.9 }, { -1.3, ySh + 0.35, -0.45 }, "#2a2420", "SmoothPlastic", { -28, 0, 0 }, nil, "interior")
	b:P("Floor", "Block", { cab0 - 0.3, 0.1, zRgB - zWsB - 0.4 }, { 0, floorY - 0.05, (zWsB + zRgB) / 2 }, K.shade(seatC, 0.5), "Fabric", nil, nil, "interior")
	b:P("ParcelShelf", "Block", { cab0 - 0.4, 0.08, 0.9 }, { 0, ySh + 0.05, zRgB - 0.6 }, K.shade(col, 0.5), nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = L, width = W, height = yRoof + 0.3 }) })
end

G.samples = {
	{ id = "sedan_retro", color = "#7fd1b9", roof = "#f1eee4", seat = "#e9e4d6" },
	{ id = "sedan_retro_maroon", color = "#5e1824", roof = "#e6dcc4", seat = "#d9c9a8" },
	{ id = "sedan_retro_gold", color = "#b8892f", roof = "#4a3324", seat = "#6b4a33" },
}

return G
