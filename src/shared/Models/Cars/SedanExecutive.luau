--!nonstrict
-- "Executive Sedan" — long, low, premium RWD three-box saloon. Long hood / long dash-to-axle, short front
-- overhang, tumblehome glasshouse with chrome window surrounds, big vertical-bar grille, thin LED headlights,
-- full-width tail light bar. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Executive Sedan", category = "sedan" }

-- Strip from point A (bottom) to point B (top): local Y runs along A->B, local X = thickness, local Z = width.
-- Rotation = Rx(alpha) * Rz(gamma) so it can lean back (pillar rake) and inward (tumblehome) at once.
local function strip(b, n, shape, a, bb, thick, width, col, mat, tr, grp)
	local dx, dy, dz = bb[1] - a[1], bb[2] - a[2], bb[3] - a[3]
	local len = math.sqrt(dx * dx + dy * dy + dz * dz)
	local alpha = math.deg(math.atan2(dz, dy))
	local gamma = math.deg(-math.asin(dx / len))
	return b:P(n, shape or "Block", { thick, len, width }, { (a[1] + bb[1]) / 2, (a[2] + bb[2]) / 2, (a[3] + bb[3]) / 2 }, col, mat, { alpha, 0, gamma }, tr, grp)
end

function G.build(p)
	local col = p.color or "#1b2433"
	local b = K.new()
	local C = K.C
	local chrome = C.chrome
	-- ===== manifest (studs) =====
	local L, W = 17.8, 6.9 -- length / body width
	local r, ww = 1.45, 1.1 -- wheel radius / width
	local zF, zR = -5.75, 5.25 -- axles (wheelbase 11.0, short front overhang, long dash-to-axle)
	local track = W / 2 - ww / 2 + 0.05
	local zNose, zTail = -L / 2, L / 2
	local yB, yBelt, ySh = 0.7, 3.2, 3.6 -- sill bottom, top of lower body, shoulder / glass base
	local yRoof = 5.25 -- roof underside (roof top ~5.6)
	local R = r + 0.2 -- arch radius
	local tumble = 8 -- glasshouse inward lean, degrees
	local hG = yRoof - ySh
	local cab0 = 5.9 -- glasshouse width at the belt
	local inset = hG * math.tan(math.rad(tumble))
	local cab1 = cab0 - 2 * inset -- glasshouse width at the roof
	local zWsB, zWsT = -2.5, 0.0 -- windshield base / top
	local zRgT, zRgB = 3.9, 5.85 -- rear glass top / base
	local zB = 0.75 -- B pillar
	local dark = K.shade(col, 0.75)
	local lite = K.shade(col, 1.18)
	local yMid = (yRoof + ySh) / 2

	-- ===== wheels =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = p.wheel or "alloy5", rim = p.rim, caliper = p.caliper, spokeRot = 36 })

	-- ===== lower body with arches =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zNose + 0.35, zRear = zTail - 0.3, color = col, slices = 12, arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } } })
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			K.archLip(b, { x = sx * (W / 2 - 0.1), y = r, z = az, R = R, color = dark, width = 0.24, thick = 0.12, segments = 11, from = -80, to = 80 })
		end
	end)

	-- ===== shoulder (hood + deck) =====
	-- the hood drops 'drop' over 'slopeL' studs toward the nose (sleeker face, less slab-like)
	local shZ0, shZ1 = zNose + 0.35, zTail - 0.3
	local drop, slopeL, rad = 0.18, 3.0, 0.25
	local zHB = shZ0 + 1.0 -- front end of the hood slope
	local zHE = zHB + slopeL -- hood reaches full height here
	local yN = ySh - drop -- nose height
	b:roundTopZ("Shoulder", { W, ySh - yBelt, shZ1 - zHE }, { 0, (ySh + yBelt) / 2, (zHE + shZ1) / 2 }, rad, col)
	b:roundTopZ("ShoulderF", { W, yN - yBelt, zHE - shZ0 + 0.05 }, { 0, (yN + yBelt) / 2, (shZ0 + zHE) / 2 }, rad, col)
	b:P("HoodSlope", "Wedge", { W - 2 * rad, drop, slopeL }, { 0, yN + drop / 2, zHB + slopeL / 2 }, col)
	b:P("HoodSlopeSide", "Wedge", { W, drop, slopeL }, { 0, yN - rad + drop / 2, zHB + slopeL / 2 }, col)
	local tilt = math.deg(math.atan(drop / slopeL))
	b:cylX("HoodNose", W - 0.5, 0.4, { 0, yN - 0.2, shZ0 }, col)
	b:cylX("DeckTail", W - 0.5, 0.4, { 0, ySh - 0.2, shZ1 }, col)
	K.sym(function(sx)
		b:P("HoodSlopeEdge", "Cylinder", { math.sqrt(slopeL ^ 2 + drop ^ 2) + 0.02, 2 * rad, 2 * rad }, { sx * (W / 2 - rad), yN - rad + drop / 2, zHB + slopeL / 2 }, col, nil, { -tilt, 90, 0 })
		b:P("CornerF", "Ball", { 0.5, 0.5, 0.5 }, { sx * (W / 2 - 0.25), yN - 0.25, shZ0 }, col)
		b:P("CornerR", "Ball", { 0.5, 0.5, 0.5 }, { sx * (W / 2 - 0.25), ySh - 0.25, shZ1 }, col)
		-- hood power bulge edges + crisp shoulder character line along the whole side
		b:P("HoodCrease", "Block", { 0.06, 0.04, zWsB - zHE }, { sx * 1.35, ySh + 0.01, (zHE + zWsB) / 2 }, dark)
		b:P("LowerCrease", "Block", { 0.04, 0.05, zR - zF - 2 * R - 0.3 }, { sx * (W / 2 + 0.01), 1.6, (zF + zR) / 2 }, lite)
		b:P("CharLine", "Block", { 0.04, 0.05, L - 1.2 }, { sx * (W / 2 + 0.01), yBelt - 0.05, 0.1 }, lite)
	end)
	-- raised centre hood panel (premium bulge)
	b:P("HoodBulge", "Block", { 2.6, 0.06, zWsB - zHE }, { 0, ySh + 0.02, (zHE + zWsB) / 2 }, col)
	b:P("Cowl", "Block", { cab0 - 0.2, 0.08, 0.5 }, { 0, ySh + 0.03, zWsB - 0.15 }, C.black)

	-- ===== front bumper & face =====
	local zFace = zNose + 0.35 -- front face of the body above the bumper
	b:roundBoxX("FrontBumper", { W - 0.7, 1.35, 0.8 }, { 0, 1.4, zNose + 0.4 }, 0.3, col)
	K.sym(function(sx)
		b:cylY("FrontBumperCorner", 1.35, 0.8, { sx * (W / 2 - 0.4), 1.4, zNose + 0.4 }, col)
	end)
	b:P("FrontSplitter", "Block", { W - 1.2, 0.18, 0.7 }, { 0, 0.72, zNose + 0.45 }, C.trim)
	-- lower intake with chrome blade
	b:P("Intake", "Block", { 3.4, 0.45, 0.1 }, { 0, 1.15, zNose - 0.02 }, C.black)
	b:P("IntakeBlade", "Block", { 3.6, 0.07, 0.06 }, { 0, 1.42, zNose - 0.05 }, chrome, "Metal")
	-- big grille: chrome frame + vertical chrome bars
	local gW, gH, gY = 2.9, 0.85, 2.68
	local zG = zFace - 0.08
	b:P("Grille", "Block", { gW, gH, 0.12 }, { 0, gY, zG }, C.black)
	b:P("GrilleFrameT", "Block", { gW + 0.24, 0.12, 0.16 }, { 0, gY + gH / 2 + 0.06, zG - 0.03 }, chrome, "Metal")
	b:P("GrilleFrameB", "Block", { gW + 0.24, 0.12, 0.16 }, { 0, gY - gH / 2 - 0.06, zG - 0.03 }, chrome, "Metal")
	K.sym(function(sx)
		b:P("GrilleFrameS", "Block", { 0.12, gH + 0.24, 0.16 }, { sx * (gW / 2 + 0.06), gY, zG - 0.03 }, chrome, "Metal")
	end)
	local nb = 13
	for i = 1, nb do
		local x = -gW / 2 + i * gW / (nb + 1)
		b:P("GrilleBar", "Block", { 0.07, gH - 0.04, 0.08 }, { x, gY, zG - 0.04 }, chrome, "Metal")
	end
	b:P("Badge", "Cylinder", { 0.08, 0.36, 0.36 }, { 0, gY + gH / 2 + 0.06, zG - 0.13 }, chrome, "Metal", { 0, 90, 0 })
	-- thin LED headlights: dark housing + slim lens + DRL eyebrow, wrapping round the corner
	K.sym(function(sx)
		local hx = sx * 2.5
		b:P("HeadHousing", "Block", { 1.6, 0.42, 0.14 }, { hx, 2.95, zFace - 0.05 }, C.black)
		b:P("Headlight", "Block", { 1.4, 0.18, 0.1 }, { hx + sx * 0.04, 2.9, zFace - 0.1 }, C.head, "Neon")
		b:P("HeadDRL", "Block", { 1.5, 0.06, 0.1 }, { hx, 3.08, zFace - 0.1 }, C.drl, "Neon")
		b:P("HeadWrap", "Block", { 0.1, 0.36, 0.7 }, { sx * (W / 2 - 0.02), 2.95, zFace + 0.25 }, C.black)
		b:P("HeadWrapLens", "Block", { 0.06, 0.08, 0.55 }, { sx * (W / 2 + 0.01), 3.03, zFace + 0.25 }, C.amber, "Neon")
		-- vertical chrome fog blades in the bumper corners
		b:P("FogBlade", "Block", { 0.5, 0.5, 0.08 }, { sx * 2.55, 1.2, zNose + 0.02 }, C.black)
		b:P("FogBladeChrome", "Block", { 0.08, 0.5, 0.06 }, { sx * 2.4, 1.2, zNose - 0.02 }, chrome, "Metal")
		b:P("FogLamp", "Block", { 0.3, 0.1, 0.06 }, { sx * 2.62, 1.2, zNose - 0.02 }, C.drl, "Neon")
	end)
	K.plate(b, 1.12, zNose - 0.06, -1)

	-- ===== rear =====
	local zBack = shZ1 + 0.2
	b:roundBoxX("RearBumper", { W - 0.7, 1.4, 0.8 }, { 0, 1.45, zTail - 0.4 }, 0.3, col)
	K.sym(function(sx)
		b:cylY("RearBumperCorner", 1.4, 0.8, { sx * (W / 2 - 0.4), 1.45, zTail - 0.4 }, col)
	end)
	b:P("Diffuser", "Block", { W - 1.4, 0.4, 0.6 }, { 0, 0.85, zTail - 0.3 }, C.trim)
	b:P("RearReflectorBlade", "Block", { 4.2, 0.06, 0.05 }, { 0, 1.55, zTail + 0.03 }, chrome, "Metal")
	-- full-width tail light bar + corner clusters
	local yT = 2.95
	b:P("TailBarHousing", "Block", { W - 0.5, 0.42, 0.1 }, { 0, yT, zBack - 0.02 }, "#2a0c10")
	b:P("TailBar", "Block", { W - 0.7, 0.07, 0.06 }, { 0, yT + 0.06, zBack + 0.03 }, C.tail, "Neon")
	K.sym(function(sx)
		b:P("TailCluster", "Block", { 1.3, 0.3, 0.06 }, { sx * 2.55, yT - 0.02, zBack + 0.04 }, C.tail, "Neon")
		b:P("TailWrap", "Block", { 0.06, 0.32, 0.8 }, { sx * (W / 2 + 0.01), yT, zBack - 0.45 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.45, 0.1, 0.06 }, { sx * 1.55, yT - 0.11, zBack + 0.04 }, C.reverse, "Neon")
		-- integrated chrome exhaust outlets
		b:P("ExhaustSurround", "Block", { 0.9, 0.32, 0.08 }, { sx * 2.0, 0.92, zTail + 0.03 }, chrome, "Metal")
		b:P("ExhaustHole", "Block", { 0.75, 0.2, 0.06 }, { sx * 2.0, 0.92, zTail + 0.06 }, C.black)
	end)
	b:P("TrunkChrome", "Block", { 3.2, 0.1, 0.06 }, { 0, 2.45, zBack + 0.0 }, chrome, "Metal")
	b:P("TrunkLip", "Block", { W - 1.2, 0.08, 0.3 }, { 0, ySh + 0.04, shZ1 - 0.05 }, dark)
	K.plate(b, 1.95, zBack - 0.02, 1)

	-- ===== glasshouse (tumblehome) =====
	local wsLen = math.sqrt((zWsT - zWsB) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsT - zWsB) / hG))
	local rgLen = math.sqrt((zRgB - zRgT) ^ 2 + hG ^ 2)
	local rgAng = math.deg(math.atan((zRgB - zRgT) / hG))
	local cabM = (cab0 + cab1) / 2
	K.glass(b, "Windshield", { cabM - 0.2, wsLen, 0.1 }, { 0, yMid, (zWsB + zWsT) / 2 }, { wsAng, 0, 0 })
	K.glass(b, "RearGlass", { cabM - 0.2, rgLen, 0.1 }, { 0, yMid, (zRgB + zRgT) / 2 }, { -rgAng, 0, 0 })
	-- roof: rounded edges, rounded front/back
	local roofL = zRgT - zWsT + 0.2
	b:roundTopZ("Roof", { cab1 + 0.12, 0.34, roofL }, { 0, yRoof + 0.13, (zWsT + zRgT) / 2 }, 0.22, col)
	b:cylX("RoofFront", cab1 - 0.3, 0.34, { 0, yRoof + 0.13, zWsT - 0.1 }, col)
	b:cylX("RoofBack", cab1 - 0.3, 0.34, { 0, yRoof + 0.13, zRgT + 0.1 }, col)
	-- quarter window ends here; C pillar fills the rest (thick, formal)
	local zQ = zRgT + 0.05
	K.sym(function(sx)
		local xb, xt = sx * cab0 / 2, sx * cab1 / 2
		local xm = (xb + xt) / 2
		local rz = sx * tumble
		K.glass(b, "SideGlass", { 0.08, hG, zQ - zWsT }, { xm, yMid, (zWsT + zQ) / 2 }, { 0, 0, rz })
		K.glass(b, "SideGlassF", { 0.08, hG, zWsT - zWsB }, { xm, yMid, (zWsB + zWsT) / 2 }, { 0, 0, rz }, nil, "Wedge")
		-- A pillar (body colour) with chrome outer edge
		strip(b, "APillar", nil, { xb, ySh, zWsB + 0.1 }, { xt, yRoof + 0.05, zWsT + 0.05 }, 0.24, 0.34, col)
		-- B pillar: gloss black
		strip(b, "BPillar", nil, { xb, ySh, zB }, { xt, yRoof, zB }, 0.2, 0.42, C.black)
		-- C pillar: wide body-coloured sail (triangle under the rear glass slope), chrome edge on its front
		b:P("CPillar", "Wedge", { 0.26, hG + 0.05, zRgB - zRgT }, { xm, yMid + 0.02, (zRgT + zRgB) / 2 }, col, nil, { 0, 180, -rz })
		strip(b, "CPillarChrome", nil, { xb + sx * 0.12, ySh + 0.02, zQ }, { xt + sx * 0.12, yRoof - 0.02, zQ }, 0.04, 0.06, chrome, "Metal")
		-- chrome window surround: roof line + belt line
		b:P("RoofChrome", "Block", { 0.05, 0.07, zQ - zWsT + 0.2 }, { xt + sx * 0.1, yRoof - 0.04, (zWsT + zQ) / 2 }, chrome, "Metal")
		b:P("BeltChrome", "Block", { 0.06, 0.08, zQ - zWsB }, { xb + sx * 0.05, ySh + 0.03, (zWsB + zQ) / 2 }, chrome, "Metal")
		-- doors
		local xs = sx * (W / 2 + 0.01)
		for _, dz in ipairs({ -2.3, zB + 0.05 }) do
			b:P("DoorLine", "Block", { 0.04, ySh - yB - 0.35, 0.05 }, { xs, (ySh + yB) / 2 + 0.17, dz }, C.black)
		end
		b:P("DoorLineR", "Block", { 0.04, ySh - (r + R) - 0.02, 0.05 }, { xs, (ySh + r + R) / 2, 3.9 }, C.black)
		b:P("DoorLineRB", "Block", { 0.04, 0.05, 3.9 - (zR - R) + 0.2 }, { xs, r + R + 0.02, (3.9 + zR - R) / 2 }, C.black)
		K.handle(b, xs, 3.0, -0.35, sx)
		K.handle(b, xs, 3.0, 3.1, sx)
		-- chrome sill strip + black rocker
		b:P("Rocker", "Block", { 0.12, 0.35, zR - zF - 2 * R - 0.1 }, { xs, yB + 0.17, (zF + zR) / 2 }, C.trim)
		b:P("SillChrome", "Block", { 0.05, 0.07, zR - zF - 2 * R - 0.2 }, { xs + sx * 0.06, yB + 0.4, (zF + zR) / 2 }, chrome, "Metal")
		-- front fender vent with chrome
		b:P("FenderVent", "Block", { 0.04, 0.22, 0.75 }, { xs, 2.55, zF + R + 0.75 }, chrome, "Metal")
		-- mirror on the door, body colour cap
		K.mirror(b, sx * (cab0 / 2 + 0.15), ySh + 0.3, zWsB + 0.6, sx, col, 0.95)
	end)

	-- ===== interior =====
	local floorY = ySh - 1.15
	K.dash(b, cab0 - 0.5, ySh + 0.45, zWsB + 1.45, "#2a2b30")
	b:P("DashWood", "Block", { cab0 - 0.6, 0.12, 0.04 }, { 0, ySh + 0.2, zWsB + 2.07 }, "#6b4326", "Wood", nil, nil, "interior")
	b:P("Screen", "Block", { 1.6, 0.4, 0.06 }, { 0.4, ySh + 0.6, zWsB + 1.75 }, "#0e1420", "Glass", { -15, 0, 0 }, nil, "interior")
	b:P("Console", "Block", { 0.8, 0.7, 2.6 }, { 0, floorY + 0.35, 0.0 }, "#2a2b30", nil, nil, nil, "interior")
	local seatC = p.seat or "#c9b79c" -- cream leather
	K.seat(b, -1.3, floorY, 0.45, seatC, 1.02)
	K.seat(b, 1.3, floorY, 0.45, seatC, 1.02)
	K.seat(b, -1.25, floorY, 3.15, seatC, 1.0)
	K.seat(b, 1.25, floorY, 3.15, seatC, 1.0)
	b:P("RearArmrest", "Block", { 0.9, 0.7, 1.4 }, { 0, floorY + 0.55, 3.15 }, K.shade(seatC, 0.85), "Fabric", nil, nil, "interior")
	K.steering(b, -1.3, ySh + 0.62, zWsB + 2.3)
	b:P("Floor", "Block", { cab0 - 0.3, 0.1, zRgB - zWsB - 0.5 }, { 0, floorY - 0.05, (zWsB + zRgB) / 2 - 0.25 }, "#26272c", nil, nil, nil, "interior")
	b:P("ParcelShelf", "Block", { cab0 - 0.4, 0.08, 1.0 }, { 0, ySh + 0.05, zRgB - 0.8 }, "#26272c", nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = L, width = W, height = yRoof + 0.3 }) })
end

G.samples = {
	{ id = "sedan_exec", color = "#1b2433" },
	{ id = "sedan_exec_pearl", color = "#e8e6e1", wheel = "sport", rim = "#3b3e45", caliper = "#2d2f35", seat = "#2a2a2f" },
	{ id = "sedan_exec_bordeaux", color = "#3e0f1a", seat = "#d8c8ad" },
}

return G
