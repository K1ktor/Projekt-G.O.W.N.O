--!nonstrict
-- "Street Tuner" — drivable garage car (VehicleService SPECS "car": WheelR 1.4, WheelW 1.1, wheels x ±3.0,
-- z ±3.4). Aggressive wide-body fastback coupe: bolt-on over-fenders, fender humps around a low vented hood,
-- slim headlights over a honeycomb grille, carbon splitter + canards, side skirts, louvred fastback, ducktail
-- rear deck (two loot-crate slots) under a tall swan-neck-free GT wing, quad tail lights, cannon exhaust,
-- twin accent stripes, sport rims with accent calipers, bucket seats and a roll hoop.
-- Hollow cabin: head top y 5.45 vs roof underside 5.6. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Street Tuner", category = "garage" }

-- Block with round wheel-arch cut-outs, clamped to [z0, z1]. o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, mat, name, slices}
local function archBlock(b, o)
	local n = o.slices or 12
	local pts = { o.z0, o.z1 }
	for _, a in ipairs(o.arches) do
		for i = 0, n do
			local z = a.z - a.R + i * 2 * a.R / n
			if z > o.z0 + 0.001 and z < o.z1 - 0.001 then
				table.insert(pts, z)
			end
		end
	end
	table.sort(pts)
	local segs = {}
	for i = 1, #pts - 1 do
		local za, zb = pts[i], pts[i + 1]
		if zb - za > 0.001 then
			local yb = o.y0
			for _, a in ipairs(o.arches) do
				if za < a.z + a.R - 0.001 and zb > a.z - a.R + 0.001 then
					local d = (za < a.z and zb > a.z) and 0 or math.min(math.abs(za - a.z), math.abs(zb - a.z))
					yb = math.max(yb, a.y + math.sqrt(math.max(0, a.R * a.R - d * d)))
				end
			end
			yb = math.min(yb, o.y1)
			local last = segs[#segs]
			if last and math.abs(last.yb - yb) < 0.001 then
				last.zb = zb
			else
				table.insert(segs, { za = za, zb = zb, yb = yb })
			end
		end
	end
	for _, s in ipairs(segs) do
		if o.y1 - s.yb > 0.001 then
			b:P(o.name or "Body", "Block", { o.w, o.y1 - s.yb, s.zb - s.za }, { o.x or 0, (o.y1 + s.yb) / 2, (s.za + s.zb) / 2 }, o.color, o.mat)
		end
	end
end

function G.build(p)
	local col = p.color or "#2878ff"
	local acc = p.accent or "#ffd200"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.7)
	local carbon = "#1b1c20"
	-- ===== manifest (studs) =====
	local r, ww, wx = 1.4, 1.1, 3.0 -- physics wheels (fixed)
	local zF, zR = -3.4, 3.4
	local R = r + 0.6 -- arch radius (suspension travel ±0.6)
	local W = 6.6 -- core body width (doors)
	local hw = W / 2
	local flX0, flX1 = 3.1, 3.72 -- wide-body over-fenders (x range)
	local flTop = 3.72 -- over-fender top
	local yB, yFloor, yArchTop = 0.72, 1.92, 3.42
	local yBelt = 3.45 -- door sill / window line (= seatY + 2.0)
	local yCowl = 3.68
	local yRoof = 5.6 -- roof underside (head top 5.45)
	local roofT = 0.22
	local yDeck = 3.66 -- rear deck (crates sit on it)
	local zBodyF, zBodyR = -6.0, 6.2
	local zWsB, zWsT = -2.55, -0.3
	local zRoofEnd, zFbB = 1.7, 4.0 -- fastback glass top / base
	local zCabF, zCabR = -2.55, 3.35
	local skin = 0.6
	local gBelt, gTop = hw - 0.3, 2.55
	local tilt = math.deg(math.atan((gBelt - gTop) / (yRoof - yBelt)))
	local gx = (gBelt + gTop) / 2
	local seatX, seatY, seatZ = -0.95, 1.45, 0.3
	local arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } }
	local flF0, flF1, flR0, flR1 = zBodyF, zF + R + 0.25, zR - R - 0.25, zBodyR -- over-fender z ranges

	-- ===== wheels: sport rims, accent calipers =====
	K.wheels(b, wx, r, ww, { { z = zF }, { z = zR } }, { style = "sport", rim = p.rim or "#33363d", rimRatio = 0.74, caliper = acc })

	-- ===== core body (hollow cabin) =====
	archBlock(b, { name = "Base", w = W, y0 = yB, y1 = yFloor, z0 = zBodyF, z1 = zBodyR, arches = arches, color = col })
	archBlock(b, { name = "FrontFill", w = W, y0 = yFloor, y1 = yArchTop, z0 = zBodyF, z1 = zCabF, arches = arches, color = col })
	archBlock(b, { name = "RearFill", w = W, y0 = yFloor, y1 = yArchTop, z0 = zCabR, z1 = zBodyR, arches = arches, color = col })
	K.sym(function(sx)
		archBlock(b, { name = "SideWall", x = sx * (hw - skin / 2), w = skin, y0 = yFloor, y1 = yArchTop, z0 = zCabF, z1 = zCabR, arches = arches, color = col })
		b:roundTopZ("DoorTop", { skin, 0.25, flR0 - flF1 + 0.1 }, { sx * (hw - skin / 2), yBelt - 0.125, (flF1 + flR0) / 2 }, 0.2, col)
		for _, a in ipairs(arches) do
			b:P("ArchLiner", "Block", { 0.12, yArchTop + 0.02 - 0.9, 2 * R - 0.1 }, { sx * 2.28, (yArchTop + 0.92) / 2, a.z }, "#0d0d10")
			for _, e in ipairs({ -1, 1 }) do
				b:P("ArchEnd", "Block", { flX1 - 2.3, 1.0, 0.04 }, { sx * (2.3 + flX1) / 2, yB + 0.5, a.z + e * (R - 0.03) }, "#0d0d10")
			end
			b:P("ArchRoof", "Block", { flX1 - 2.3 - 0.05, 0.1, 2 * R - 0.1 }, { sx * (2.3 + flX1 - 0.05) / 2, yArchTop - 0.04, a.z }, "#0d0d10")
		end
		-- wide-body over-fenders
		for _, f in ipairs({ { flF0, flF1, "FlareF" }, { flR0, flR1, "FlareR" } }) do
			archBlock(b, { name = f[3], x = sx * (flX0 + flX1) / 2, w = flX1 - flX0, y0 = yB + 0.08, y1 = flTop - 0.2, z0 = f[1], z1 = f[2], arches = arches, color = col })
			for _, ez in ipairs({ f[1] == zBodyF and f[2] or f[1] }) do
				b:cylY(f[3] .. "End", flTop - 0.2 - (yB + 0.08), flX1 - flX0, { sx * (flX0 + flX1) / 2, (flTop - 0.2 + yB + 0.08) / 2, ez }, col)
			end
			b:roundTopZ(f[3] .. "Cap", { flX1 - flX0 + 0.3, 0.2, f[2] - f[1] }, { sx * ((flX0 + flX1) / 2 - 0.15), flTop - 0.1, (f[1] + f[2]) / 2 }, 0.18, col)
		end
		for _, a in ipairs(arches) do
			K.archLip(b, { x = sx * (flX1 - 0.12), y = r, z = a.z, R = R, color = dark, width = 0.3, thick = 0.16, from = -86, to = 86, segments = 12 })
		end
		-- side skirt (carbon) with accent pin stripe
		b:P("SideSkirt", "Block", { 0.4, 0.36, flR0 - flF1 + 1.6 }, { sx * (hw + 0.1), yB + 0.16, (flF1 + flR0) / 2 }, carbon)
		b:P("SkirtStripe", "Block", { 0.04, 0.06, flR0 - flF1 + 1.4 }, { sx * (hw + 0.31), yB + 0.28, (flF1 + flR0) / 2 }, acc, "Neon")
	end)

	-- ===== hood (low, rises to the cowl, between fender humps) =====
	local hoodZ0 = zBodyF + 0.3
	local hoodLen = zWsB - hoodZ0
	local hoodW = 2 * flX0
	b:P("Hood", "Wedge", { hoodW, yCowl - yArchTop, hoodLen }, { 0, (yCowl + yArchTop) / 2, (hoodZ0 + zWsB) / 2 }, col)
	b:cylX("NoseTop", hoodW, 0.6, { 0, yArchTop - 0.3 + 0.02, hoodZ0 }, col)
	local hoodAng = math.deg(math.atan((yCowl - yArchTop) / hoodLen))
	local function hoodY(z)
		return yArchTop + (yCowl - yArchTop) * (z - hoodZ0) / hoodLen
	end
	b:P("HoodVent", "Block", { 1.6, 0.08, 1.0 }, { 0, hoodY(-3.9) + 0.03, -3.9 }, carbon, nil, { -hoodAng, 0, 0 })
	for i = -2, 2 do
		b:P("HoodVentFin", "Block", { 1.5, 0.06, 0.06 }, { 0, hoodY(-3.9 + i * 0.18) + 0.08, -3.9 + i * 0.18 }, "#2e2f35", nil, { -hoodAng, 0, 0 })
	end
	K.sym(function(sx)
		b:P("HoodStripe", "Block", { 0.42, 0.04, hoodLen - 0.2 }, { sx * 0.5, hoodY((hoodZ0 + zWsB) / 2) + 0.025, (hoodZ0 + zWsB) / 2 }, acc, nil, { -hoodAng, 0, 0 })
		b:P("FenderHump", "Ball", { 0.62, 0.4, 0.62 }, { sx * (flX1 - 0.31), flTop - 0.2, flF0 + 0.31 }, col)
		b:cylY("FlareCornerF", flTop - 0.2 - 2.1, 0.62, { sx * (flX1 - 0.31), (flTop - 0.2 + 2.1) / 2, flF0 + 0.31 }, col)
		b:cylY("FlareCornerR", flTop - 0.2 - 2.1, 0.62, { sx * (flX1 - 0.31), (flTop - 0.2 + 2.1) / 2, flR1 - 0.31 }, col)
	end)
	b:P("Cowl", "Block", { hoodW - 0.6, 0.08, 0.32 }, { 0, yCowl + 0.02, zWsB - 0.1 }, carbon)

	-- ===== front face: slim lights, honeycomb grille, big intake, splitter =====
	local zf = zBodyF
	b:P("FacePanel", "Block", { 2 * flX1 - 0.6, 1.0, 0.06 }, { 0, 2.75, zf - 0.03 }, carbon)
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 2.55, y = 2.95, z = zf - 0.08, w = 1.45, h = 0.3, dir = -1, drl = true })
		b:P("IndicatorF", "Block", { 0.3, 0.12, 0.06 }, { sx * 3.35, 2.95, zf - 0.1 }, C.amber, "Neon")
	end)
	for i = -4, 4 do
		for j = 0, 1 do
			b:P("GrilleCell", "Block", { 0.22, 0.16, 0.05 }, { i * 0.3 + (j == 1 and 0.15 or 0), 2.55 + j * 0.24, zf - 0.08 }, "#2e3036")
		end
	end
	b:P("GrilleAccent", "Block", { 2.6, 0.06, 0.05 }, { 0, 2.3, zf - 0.08 }, acc, "Neon")
	local zBF = zf - 0.2
	b:roundBoxX("FrontBumper", { 2 * flX1 - 0.9, 1.3, 0.9 }, { 0, 1.4, zBF }, 0.3, col)
	K.sym(function(sx)
		b:cylY("FrontBumperCorner", 1.2, 0.9, { sx * (flX1 - 0.45), 1.4, zBF }, col)
		b:P("SideIntakeF", "Block", { 1.1, 0.6, 0.1 }, { sx * 2.5, 1.35, zBF - 0.44 }, carbon)
		b:P("Canard", "Wedge", { 0.7, 0.06, 0.5 }, { sx * 3.3, 1.75, zBF - 0.35 }, carbon, nil, { 0, 0, sx * 12 })
		b:P("Canard2", "Wedge", { 0.6, 0.06, 0.45 }, { sx * 3.35, 1.45, zBF - 0.33 }, carbon, nil, { 0, 0, sx * 12 })
	end)
	b:P("MainIntake", "Block", { 2.8, 0.7, 0.1 }, { 0, 1.35, zBF - 0.44 }, carbon)
	for i = -1, 1 do
		b:P("IntakeBar", "Block", { 2.7, 0.05, 0.06 }, { 0, 1.35 + i * 0.2, zBF - 0.49 }, "#34353c")
	end
	b:P("Splitter", "Block", { 2 * flX1 + 0.1, 0.1, 0.9 }, { 0, yB + 0.02, zBF - 0.25 }, carbon)
	b:P("SplitterLip", "Block", { 2 * flX1 - 0.2, 0.05, 0.06 }, { 0, yB + 0.08, zBF - 0.68 }, acc)
	b:P("TowHook", "Block", { 0.14, 0.4, 0.08 }, { 2.0, 0.98, zBF - 0.47 }, acc)
	K.plate(b, 1.95, zBF - 0.46, -1, 1.3)

	-- ===== glasshouse: raked windshield, short roof, fastback =====
	local hG = yRoof - yBelt
	local yMid = (yRoof + yBelt) / 2
	local hWs = yRoof - yCowl
	local wsLen = math.sqrt((zWsT - zWsB) ^ 2 + hWs ^ 2)
	local wsAng = math.deg(math.atan((zWsT - zWsB) / hWs))
	K.glass(b, "Windshield", { 2 * gx, wsLen, 0.1 }, { 0, (yRoof + yCowl) / 2, (zWsB + zWsT) / 2 }, { wsAng, 0, 0 })
	local hF = yRoof - yDeck
	local fbLen = math.sqrt((zFbB - zRoofEnd) ^ 2 + hF ^ 2)
	local fbAng = math.deg(math.atan((zFbB - zRoofEnd) / hF))
	K.glass(b, "Fastback", { 2 * gTop + 0.1, fbLen, 0.1 }, { 0, (yRoof + yDeck) / 2, (zRoofEnd + zFbB) / 2 }, { -fbAng, 0, 0 })
	for i = 1, 3 do -- rear-window louvres
		local t = i / 4
		b:P("Louvre", "Block", { 2 * gTop, 0.06, 0.14 }, { 0, yRoof - hF * t + 0.07, zRoofEnd + (zFbB - zRoofEnd) * t }, carbon, nil, { -fbAng, 0, 0 })
	end
	local gH = hG / math.cos(math.rad(tilt))
	K.sym(function(sx)
		local x = sx * gx
		K.glass(b, "SideGlassF", { 0.1, gH, zWsT - zWsB }, { x, yMid, (zWsB + zWsT) / 2 }, { 0, 0, sx * tilt }, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, gH, zRoofEnd - zWsT }, { x, yMid, (zWsT + zRoofEnd) / 2 }, { 0, 0, sx * tilt })
		local gHq = (yRoof - yDeck) / math.cos(math.rad(tilt))
		-- solid sail panel (body colour) along the fastback: reads as a coupe, not a cab + bed
		b:P("SailPanel", "Wedge", { 0.3, gHq, zFbB - zRoofEnd + 0.15 }, { sx * (gTop + (gBelt - gTop) / 2 + 0.02), (yRoof + yDeck) / 2, (zRoofEnd + zFbB) / 2 + 0.05 }, col, nil, { 0, 180, -sx * math.deg(math.atan((gBelt - gTop) / (yRoof - yDeck))) })
		b:P("SailVent", "Block", { 0.05, 0.12, 0.9 }, { sx * (gBelt - 0.2), yDeck + 0.55, zFbB - 0.45 }, carbon, nil, { 0, 0, sx * tilt })
		b:P("APillar", "Block", { 0.3, wsLen, 0.26 }, { sx * (gx + 0.03), (yRoof + yCowl) / 2, (zWsB + zWsT) / 2 }, carbon, nil, { wsAng, 0, sx * tilt })
		b:P("BPillar", "Block", { 0.2, gH, 0.3 }, { sx * (gx + 0.02), yMid, zRoofEnd - 0.1 }, carbon, nil, { 0, 0, sx * tilt })
		b:P("CPillar", "Block", { 0.34, fbLen, 0.55 }, { sx * (gTop + 0.05), (yRoof + yDeck) / 2, (zRoofEnd + zFbB) / 2 + 0.1 }, col, nil, { -fbAng, 0, 0 })
		b:P("QuarterSill", "Block", { 0.6, yDeck - yBelt + 0.02, zFbB - zRoofEnd + 0.2 }, { sx * (hw - 0.3), (yDeck + yBelt) / 2, (zRoofEnd + zFbB) / 2 }, col)
		b:P("WindowSeal", "Block", { 0.1, 0.07, zRoofEnd - zWsB }, { sx * (gBelt + 0.05), yBelt + 0.035, (zWsB + zRoofEnd) / 2 }, C.black)
		-- door, handle, mirror, fuel cap, side stripe
		local xs = sx * (hw + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yB - 0.5, 0.05 }, { xs, (yBelt + yB) / 2 + 0.2, flF1 + 0.12 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yB - 0.5, 0.05 }, { xs, (yBelt + yB) / 2 + 0.2, flR0 - 0.12 }, C.black)
		K.handle(b, xs, 3.1, flR0 - 0.55, sx)
		b:P("DoorStripe", "Block", { 0.04, 0.18, flR0 - flF1 + 1.7 }, { xs, 2.2, (flF1 + flR0) / 2 }, acc)
		b:P("DoorStripe2", "Block", { 0.04, 0.08, flR0 - flF1 + 1.7 }, { xs, 1.95, (flF1 + flR0) / 2 }, acc)
		b:P("MirrorStalk", "Block", { 0.4, 0.08, 0.12 }, { sx * (gBelt + 0.25), yBelt + 0.25, zWsB + 0.55 }, carbon)
		b:P("Mirror", "Block", { 0.3, 0.38, 0.62 }, { sx * (gBelt + 0.5), yBelt + 0.35, zWsB + 0.55 }, col)
		b:P("MirrorGlass", "Block", { 0.24, 0.3, 0.04 }, { sx * (gBelt + 0.5), yBelt + 0.35, zWsB + 0.87 }, "#9fb4c8", "Glass")
		b:cylX("FuelCap", 0.06, 0.45, { sx * (flX1 + 0.01), 3.2, 4.9 }, C.chrome, "Metal")
	end)
	b:roundTopZ("Roof", { 2 * gTop + 0.2, roofT, zRoofEnd - zWsT + 0.2 }, { 0, yRoof + roofT / 2, (zWsT + zRoofEnd) / 2 }, 0.18, col)
	local yRoofTop = yRoof + roofT
	K.sym(function(sx)
		b:P("RoofStripe", "Block", { 0.42, 0.03, zRoofEnd - zWsT }, { sx * 0.5, yRoofTop + 0.01, (zWsT + zRoofEnd) / 2 }, acc)
	end)
	b:P("RoofScoop", "Wedge", { 0.9, 0.22, 0.7 }, { 0, yRoofTop + 0.1, zWsT + 0.5 }, carbon)

	-- ===== rear deck (2 crate slots), ducktail, wing =====
	local deckZ0 = zFbB - 0.05
	b:P("Deck", "Block", { 2 * flX0, yDeck - yArchTop, zBodyR - 0.3 - deckZ0 }, { 0, (yDeck + yArchTop) / 2, (deckZ0 + zBodyR - 0.3) / 2 }, col)
	b:cylX("TailTop", 2 * flX0, 0.5, { 0, yDeck - 0.25, zBodyR - 0.3 }, col)
	b:P("Ducktail", "Wedge", { 2 * flX0 - 0.2, 0.3, 0.45 }, { 0, yDeck + 0.13, zBodyR - 0.02 }, col)
	local crateMounts = { { -1.0, yDeck, 4.95 }, { 1.0, yDeck, 4.95 } }
	local wingY, wingZ = 5.35, 5.95
	K.sym(function(sx)
		b:P("WingStrut", "Block", { 0.14, wingY - yDeck, 0.5 }, { sx * 2.45, (wingY + yDeck) / 2, wingZ - 0.05 }, carbon, nil, { -8, 0, 0 })
		b:P("WingEndplate", "Block", { 0.08, 0.75, 1.3 }, { sx * 3.35, wingY + 0.12, wingZ + 0.05 }, carbon)
		b:P("EndplateAccent", "Block", { 0.1, 0.1, 1.2 }, { sx * 3.35, wingY + 0.42, wingZ + 0.05 }, acc)
	end)
	b:P("Wing", "Block", { 6.7, 0.12, 1.2 }, { 0, wingY, wingZ }, carbon, nil, { -8, 0, 0 })
	b:P("Wing2", "Block", { 6.7, 0.08, 0.5 }, { 0, wingY + 0.3, wingZ + 0.45 }, carbon, nil, { -16, 0, 0 })
	b:P("WingGurney", "Block", { 6.7, 0.14, 0.05 }, { 0, wingY + 0.38, wingZ + 0.72 }, acc)

	-- ===== rear face: quad tail lights, diffuser, cannon exhaust =====
	local zb = zBodyR
	b:P("TailPanel", "Block", { 2 * flX1 - 0.6, 0.75, 0.06 }, { 0, 2.85, zb + 0.03 }, carbon)
	K.sym(function(sx)
		for k, x in ipairs({ 2.75, 1.85 }) do
			b:P("TailBezel", "Block", { 0.78, 0.55, 0.06 }, { sx * x, 2.85, zb + 0.06 }, C.black)
			b:P("Taillight", "Block", { 0.66, 0.42, 0.06 }, { sx * x, 2.85, zb + 0.09 }, k == 1 and C.tail or "#d01020", "Neon")
		end
		b:P("Reverse", "Block", { 0.4, 0.14, 0.06 }, { sx * 0.85, 2.85, zb + 0.08 }, C.reverse, "Neon")
		b:P("RearVent", "Block", { 0.9, 0.45, 0.08 }, { sx * 2.9, 1.5, zb + 0.55 }, carbon)
	end)
	b:P("ThirdBrake", "Block", { 1.6, 0.08, 0.05 }, { 0, wingY - 0.05, wingZ + 0.62 }, C.tail, "Neon", { -8, 0, 0 })
	local zBR = zb + 0.15
	b:roundBoxX("RearBumper", { 2 * flX1 - 0.9, 1.15, 0.8 }, { 0, 1.42, zBR }, 0.3, col)
	K.sym(function(sx)
		b:cylY("RearBumperCorner", 1.05, 0.8, { sx * (flX1 - 0.4), 1.42, zBR }, col)
	end)
	b:P("Diffuser", "Block", { 4.6, 0.45, 0.6 }, { 0, 0.95, zBR + 0.25 }, carbon, nil, { 12, 0, 0 })
	for i = -2, 2 do
		b:P("DiffuserFin", "Block", { 0.06, 0.55, 0.6 }, { i * 0.9, 0.98, zBR + 0.3 }, "#2c2d33", nil, { 12, 0, 0 })
	end
	b:cylZ("Exhaust", 0.6, 0.62, { 1.6, 1.12, zBR + 0.3 }, C.chrome, "Metal")
	b:cylZ("ExhaustIn", 0.62, 0.44, { 1.6, 1.12, zBR + 0.32 }, C.black)
	K.plate(b, 1.75, zBR + 0.41, 1, 1.3)

	-- ===== interior: bucket seats, roll hoop, gauges =====
	local inW = W - 2 * skin
	b:P("CabFloor", "Block", { inW + 0.02, 0.1, zCabR - zCabF }, { 0, yFloor + 0.03, (zCabF + zCabR) / 2 }, C.interior, nil, nil, nil, "interior")
	K.sym(function(sx)
		b:P("DoorCard", "Block", { 0.06, yBelt - yFloor - 0.1, 3.6 }, { sx * (inW / 2 - 0.02), (yBelt + yFloor) / 2, -0.6 }, "#2a2b31", nil, nil, nil, "interior")
		b:P("DoorCardAccent", "Block", { 0.08, 0.1, 3.6 }, { sx * (inW / 2 - 0.03), yBelt - 0.45, -0.6 }, acc, nil, nil, nil, "interior")
	end)
	local dashZ = zWsB + 0.5
	K.dash(b, inW, yCowl + 0.12, dashZ, carbon)
	b:P("Footwell", "Block", { inW, yCowl - 0.9 - yFloor, 0.4 }, { 0, (yCowl - 0.9 + yFloor) / 2, zCabF + 0.2 }, C.interior, nil, nil, nil, "interior")
	b:P("GaugePod", "Block", { 1.3, 0.3, 0.4 }, { seatX, yCowl + 0.3, dashZ + 0.3 }, carbon, nil, nil, nil, "interior")
	K.sym(function(sx)
		b:cylZ("Gauge", 0.05, 0.4, { seatX + sx * 0.3, yCowl + 0.3, dashZ + 0.51 }, "#ff7a1a", "Neon")
	end)
	b:P("Console", "Block", { 0.6, yCowl - 0.6 - yFloor, 2.0 }, { 0, (yCowl - 0.6 + yFloor) / 2, -0.9 }, carbon, nil, nil, nil, "interior")
	b:cylY("ShiftLever", 0.55, 0.08, { 0, yCowl - 0.35, -0.6 }, C.chrome, "Metal")
	b:P("ShiftKnob", "Ball", { 0.24, 0.24, 0.24 }, { 0, yCowl - 0.05, -0.6 }, acc)
	K.steering(b, seatX, 3.35, seatZ - 1.5, 0.9)
	local cushY = seatY + 0.5 - 0.45 -- buckets: cushion top a bit above the seat (player sinks in)
	for _, sx in ipairs({ -1, 1 }) do
		K.seat(b, sx * math.abs(seatX), cushY, seatZ, "#1e1f25", 0.95)
		b:P("SeatInsert", "Block", { 0.5, 1.5, 0.06 }, { sx * math.abs(seatX), cushY + 1.25, seatZ + 0.5 }, acc, "Fabric", { 12, 0, 0 }, nil, "interior")
		b:P("BucketWing", "Block", { 0.2, 1.4, 0.5 }, { sx * math.abs(seatX) - 0.72, cushY + 1.15, seatZ + 0.7 }, "#1e1f25", "Fabric", { 12, 0, 0 }, nil, "interior")
		b:P("BucketWing", "Block", { 0.2, 1.4, 0.5 }, { sx * math.abs(seatX) + 0.72, cushY + 1.15, seatZ + 0.7 }, "#1e1f25", "Fabric", { 12, 0, 0 }, nil, "interior")
	end
	-- roll hoop behind the seats
	local hoopZ = 1.6
	K.sym(function(sx)
		b:cylY("RollPost", yRoof - 0.15 - yFloor, 0.18, { sx * 2.1, (yRoof - 0.15 + yFloor) / 2, hoopZ }, "#2c2d33", "Metal")
		b:P("RollStay", "Block", { 0.16, 0.16, 1.8 }, { sx * 2.0, 4.4, hoopZ + 0.8 }, "#2c2d33", "Metal", { -40, 0, 0 })
	end)
	b:cylX("RollBar", 4.2, 0.18, { 0, yRoof - 0.15, hoopZ }, "#2c2d33", "Metal")
	b:cylX("RollBarLow", 4.2, 0.16, { 0, yBelt + 0.3, hoopZ }, "#2c2d33", "Metal")
	b:P("RearShelf", "Block", { inW, 0.08, zFbB - 1.9 }, { 0, yBelt + 0.1, (1.9 + zFbB) / 2 }, C.interior, nil, nil, nil, "interior")

	local meta = {
		wheelR = r,
		wheelX = wx,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = crateMounts,
		cargoSlots = {},
	}
	return b:spec(p.id, G.info.name, {
		meta = meta,
		dims = K.dims({ r = r, w = ww, track = wx, axles = { zF, zR }, length = (zBR + 0.4) - (zBF - 0.7), width = 2 * flX1, height = yRoofTop + 0.3 }),
	})
end

G.samples = {
	{ id = "drive_tuner", color = "#2878ff", accent = "#ffd200" },
}

return G
