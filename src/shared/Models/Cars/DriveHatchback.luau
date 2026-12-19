--!nonstrict
-- "Vlog Hatchback" — drivable garage car (VehicleService SPECS "car": WheelR 1.4, WheelW 1.1, wheels x ±3.0,
-- z ±3.4). Cute retro-modern city hatch (3-door, two-box): round "eyes" on a black gloss face panel,
-- floating white roof on black pillars, roof rack with two loot-crate slots and a roof-mounted vlog camera
-- (red REC dot), phone + ring light on the dash. Hollow cabin (floor at y 2.0) so the seated player sits
-- inside: head top y 5.75 vs roof underside 5.9. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Vlog Hatchback", category = "garage" }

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
	local col = p.color or "#e63c3c"
	local roofC = p.accent or "#f3f1ec" -- two-tone floating roof, mirror caps
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.72)
	local gloss = "#121317" -- black gloss face / pillars
	local seatC = "#e4dccb" -- cream fabric
	-- ===== manifest (studs) =====
	local r, ww, wx = 1.4, 1.1, 3.0 -- physics wheels (fixed)
	local zF, zR = -3.4, 3.4
	local R = r + 0.6 -- arch radius (suspension travel ±0.6)
	local W = 7.0 -- body width
	local hw = W / 2
	local yB, yFloor, yArchTop = 0.72, 2.0, 3.42 -- sill bottom, cabin floor, top of the arch layer
	local yBelt = 3.75 -- shoulder / window sill
	local yCowl = 3.97 -- windshield base (hood rises to it)
	local yRoof = 5.9 -- roof underside (head top 5.75)
	local roofT = 0.3
	local zBodyF, zBodyR = -5.85, 5.75
	local zWsB, zWsT = -2.4, -0.6 -- windshield base / top
	local zRoofEnd, zRgB = 4.5, 5.3 -- tailgate glass top / base
	local zCabF, zCabR = -2.4, 4.6 -- hollow cabin extents
	local skin = 0.6 -- side wall thickness around the cabin
	local gBelt, gTop = hw - 0.28, 2.85 -- side glass x at the sill / at the roof
	local tilt = math.deg(math.atan((gBelt - gTop) / (yRoof - yBelt)))
	local gx = (gBelt + gTop) / 2
	local seatX, seatY, seatZ = -0.95, 1.75, 0.6
	local arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } }

	-- ===== wheels (exactly on the physics wheels) =====
	K.wheels(b, wx, r, ww, { { z = zF }, { z = zR } }, { style = "alloy5", rim = p.rim or "#eef0f2", rimRatio = 0.7, spokeRot = 36 })

	-- ===== lower body: full-width base under the cabin floor, side walls, front/rear fills =====
	archBlock(b, { name = "Base", w = W, y0 = yB, y1 = yFloor, z0 = zBodyF, z1 = zBodyR, arches = arches, color = col })
	K.sym(function(sx)
		archBlock(b, { name = "SideWall", x = sx * (hw - skin / 2), w = skin, y0 = yFloor, y1 = yArchTop, z0 = zCabF, z1 = zCabR, arches = arches, color = col })
		-- wheel-tub liners (dark): close the arches toward the cabin / engine bay
		for _, a in ipairs(arches) do
			b:P("ArchLiner", "Block", { 0.12, yArchTop + 0.02 - 0.9, 2 * R - 0.1 }, { sx * 2.28, (yArchTop + 0.92) / 2, a.z }, "#0d0d10")
			for _, e in ipairs({ -1, 1 }) do
				b:P("ArchEnd", "Block", { hw - 2.3, 1.0, 0.04 }, { sx * (2.3 + hw) / 2, yB + 0.5, a.z + e * (R - 0.03) }, "#0d0d10")
			end
			b:P("ArchRoof", "Block", { hw - 2.3, 0.1, 2 * R - 0.1 }, { sx * (2.3 + hw) / 2 - sx * 0.02, yArchTop - 0.04, a.z }, "#0d0d10")
		end
	end)
	archBlock(b, { name = "FrontFill", w = W, y0 = yFloor, y1 = yArchTop, z0 = zBodyF, z1 = zCabF, arches = arches, color = col })
	archBlock(b, { name = "RearFill", w = W, y0 = yFloor, y1 = yArchTop, z0 = zCabR, z1 = zBodyR, arches = arches, color = col })
	-- shoulder layer (rounded outer edges)
	local shH = yBelt - yArchTop
	b:roundTopZ("ShoulderF", { W, shH, zCabF - (zBodyF + 0.25) }, { 0, (yBelt + yArchTop) / 2, (zBodyF + 0.25 + zCabF) / 2 }, 0.28, col)
	b:roundTopZ("ShoulderR", { W, shH, zBodyR - 0.25 - zCabR }, { 0, (yBelt + yArchTop) / 2, (zCabR + zBodyR - 0.25) / 2 }, 0.28, col)
	K.sym(function(sx)
		b:roundTopZ("ShoulderSide", { skin, shH, zCabR - zCabF }, { sx * (hw - skin / 2), (yBelt + yArchTop) / 2, (zCabF + zCabR) / 2 }, 0.25, col)
		b:P("CornerF", "Ball", { 0.56, 0.56, 0.56 }, { sx * (hw - 0.28), yBelt - 0.28, zBodyF + 0.25 }, col)
		b:P("CornerR", "Ball", { 0.56, 0.56, 0.56 }, { sx * (hw - 0.28), yBelt - 0.28, zBodyR - 0.25 }, col)
		-- vertical rounded corners of the body (plan view)
		b:cylY("CornerFV", yBelt - 0.28 - 1.95, 0.56, { sx * (hw - 0.28), (yBelt - 0.28 + 1.95) / 2, zBodyF + 0.25 }, col)
		b:cylY("CornerRV", yBelt - 0.28 - 1.95, 0.56, { sx * (hw - 0.28), (yBelt - 0.28 + 1.95) / 2, zBodyR - 0.25 }, col)
	end)
	b:cylX("NoseTop", W - 0.56, 0.56, { 0, yBelt - 0.28, zBodyF + 0.25 }, col)
	b:cylX("TailTop", W - 0.56, 0.56, { 0, yBelt - 0.28, zBodyR - 0.25 }, col)
	-- arch flares (darker), side sills
	K.sym(function(sx)
		for _, a in ipairs(arches) do
			-- black arch cladding (cute crossover touch; also visually tightens the suspension gap)
			K.archLip(b, { x = sx * (hw - 0.08), y = r, z = a.z, R = R, color = C.trim, width = 0.36, thick = 0.26, from = -86, to = 86, segments = 12 })
		end
		b:P("Rocker", "Block", { 0.1, 0.5, (zR - R) - (zF + R) + 0.3 }, { sx * (hw + 0.03), yB + 0.25, 0 }, C.trim)
		b:P("RockerChrome", "Block", { 0.06, 0.05, (zR - R) - (zF + R) - 0.2 }, { sx * (hw + 0.08), yB + 0.5, 0 }, C.chrome, "Metal")
	end)

	-- ===== hood (rises to the cowl) =====
	local hoodLen = zWsB - (zBodyF + 0.25)
	b:P("Hood", "Wedge", { W - 0.7, yCowl - yBelt, hoodLen }, { 0, (yCowl + yBelt) / 2, (zBodyF + 0.25 + zWsB) / 2 }, col)
	local hoodAng = math.deg(math.atan((yCowl - yBelt) / hoodLen))
	K.sym(function(sx)
		b:P("HoodCrease", "Block", { 0.06, 0.03, hoodLen - 0.4 }, { sx * 1.6, (yCowl + yBelt) / 2 + 0.02 + 0.0, (zBodyF + 0.25 + zWsB) / 2 + 0.1 }, dark, nil, { -hoodAng, 0, 0 })
	end)
	b:P("Cowl", "Block", { W - 1.0, 0.08, 0.35 }, { 0, yCowl + 0.02, zWsB - 0.12 }, gloss)
	K.sym(function(sx)
		b:P("Wiper", "Block", { 2.0, 0.06, 0.08 }, { sx * 1.1 - 0.2, yCowl + 0.1, zWsB + 0.05 }, C.black, nil, { 0, sx * 8, 0 })
	end)

	-- ===== front face: black gloss panel with round "eyes", bumper =====
	local zf = zBodyF
	b:P("FacePanel", "Block", { W - 1.0, 1.25, 0.06 }, { 0, 2.72, zf - 0.03 }, gloss)
	K.sym(function(sx)
		local x, y = sx * 2.3, 2.72
		b:cylZ("HeadRing", 0.08, 1.2, { x, y, zf - 0.06 }, C.drl, "Neon")
		b:cylZ("HeadBezel", 0.1, 1.0, { x, y, zf - 0.09 }, gloss)
		b:cylZ("HeadLens", 0.1, 0.72, { x, y, zf - 0.13 }, C.head, "Neon")
		b:cylZ("HeadCore", 0.1, 0.28, { x, y, zf - 0.16 }, C.chrome, "Metal")
		b:P("IndicatorF", "Block", { 0.34, 0.14, 0.06 }, { sx * 3.05, 2.2, zf - 0.04 }, C.amber, "Neon")
		b:P("SideRepeater", "Block", { 0.05, 0.12, 0.3 }, { sx * (hw + 0.01), 3.05, -1.0 }, C.amber, "Neon")
	end)
	b:P("Badge", "Cylinder", { 0.08, 0.42, 0.42 }, { 0, 2.95, zf - 0.08 }, C.chrome, "Metal", { 0, 90, 0 })
	b:P("Smile", "Block", { 2.4, 0.08, 0.05 }, { 0, 2.35, zf - 0.07 }, C.chrome, "Metal")
	-- bumper (rounded top/bottom and plan corners)
	local zBF = zf - 0.15
	b:roundBoxX("FrontBumper", { W - 0.9, 1.25, 0.9 }, { 0, 1.35, zBF }, 0.32, col)
	K.sym(function(sx)
		b:cylY("FrontBumperCorner", 1.25 - 0.1, 0.9, { sx * (hw - 0.45), 1.35, zBF }, col)
		K.roundLamp(b, { name = "Fog", x = sx * 2.35, y = 1.18, z = zBF - 0.46, d = 0.32, dir = -1, bezel = C.trim })
	end)
	b:P("Intake", "Block", { 3.3, 0.48, 0.1 }, { 0, 1.15, zBF - 0.43 }, C.trim)
	for i = -1, 1 do
		b:P("IntakeBar", "Block", { 3.2, 0.05, 0.06 }, { 0, 1.15 + i * 0.14, zBF - 0.48 }, "#34353c")
	end
	b:P("SkidLip", "Block", { W - 1.6, 0.12, 0.5 }, { 0, 0.78, zBF - 0.15 }, "#c8ccd2", "Metal")
	K.plate(b, 1.72, zBF - 0.45, -1, 1.5)

	-- ===== rear face: black gloss tailgate panel, round tail lights, bumper =====
	local zb = zBodyR
	b:P("TailPanel", "Block", { W - 1.0, 1.05, 0.06 }, { 0, 2.78, zb + 0.03 }, gloss)
	K.sym(function(sx)
		local x, y = sx * 2.35, 2.78
		b:cylZ("TailRing", 0.08, 0.95, { x, y, zb + 0.06 }, C.tail, "Neon")
		b:cylZ("TailBezel", 0.1, 0.75, { x, y, zb + 0.09 }, gloss)
		b:cylZ("TailLens", 0.1, 0.5, { x, y, zb + 0.13 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.4, 0.14, 0.06 }, { sx * 1.25, 2.5, zb + 0.07 }, C.reverse, "Neon")
		b:P("IndicatorR", "Block", { 0.3, 0.12, 0.06 }, { sx * 1.25, 3.05, zb + 0.07 }, C.amber, "Neon")
	end)
	b:P("TailgateHandle", "Block", { 1.0, 0.1, 0.06 }, { 0, 2.35, zb + 0.07 }, C.chrome, "Metal")
	local zBR = zb + 0.12
	b:roundBoxX("RearBumper", { W - 0.9, 1.2, 0.8 }, { 0, 1.35, zBR }, 0.3, col)
	K.sym(function(sx)
		b:cylY("RearBumperCorner", 1.1, 0.8, { sx * (hw - 0.4), 1.35, zBR }, col)
		b:P("RearReflector", "Block", { 0.5, 0.1, 0.05 }, { sx * 2.4, 1.45, zBR + 0.41 }, "#a0141c", "Neon")
	end)
	b:P("Diffuser", "Block", { 4.2, 0.4, 0.1 }, { 0, 0.98, zBR + 0.38 }, C.trim)
	b:cylZ("Exhaust", 0.4, 0.3, { 1.5, 0.95, zBR + 0.35 }, C.chrome, "Metal")
	b:cylZ("ExhaustIn", 0.42, 0.2, { 1.5, 0.95, zBR + 0.36 }, C.black)
	K.plate(b, 1.55, zBR + 0.38, 1, 1.5)

	-- ===== glasshouse =====
	local hG = yRoof - yBelt
	local yMid = (yRoof + yBelt) / 2
	local hWs = yRoof - yCowl
	local wsLen = math.sqrt((zWsT - zWsB) ^ 2 + hWs ^ 2)
	local wsAng = math.deg(math.atan((zWsT - zWsB) / hWs))
	K.glass(b, "Windshield", { 2 * gx - 0.05, wsLen, 0.1 }, { 0, (yRoof + yCowl) / 2, (zWsB + zWsT) / 2 }, { wsAng, 0, 0 })
	local rgLen = math.sqrt((zRgB - zRoofEnd) ^ 2 + hG ^ 2)
	local rgAng = math.deg(math.atan((zRgB - zRoofEnd) / hG))
	K.glass(b, "RearGlass", { 2 * gx - 0.3, rgLen, 0.1 }, { 0, yMid, (zRoofEnd + zRgB) / 2 }, { -rgAng, 0, 0 })
	b:P("RearWiper", "Block", { 1.4, 0.05, 0.06 }, { 0.3, yBelt + 0.45, zRgB - 0.12 }, C.black, nil, { -rgAng, 0, 15 })
	local gH = hG / math.cos(math.rad(tilt))
	K.sym(function(sx)
		local x = sx * gx
		-- side glass (tilted inward = tumblehome)
		K.glass(b, "SideGlassF", { 0.1, gH, zWsT - zWsB }, { x, yMid, (zWsB + zWsT) / 2 }, { 0, 0, sx * tilt }, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, gH, zRoofEnd - zWsT }, { x, yMid, (zWsT + zRoofEnd) / 2 }, { 0, 0, sx * tilt })
		-- black gloss pillars (floating-roof look)
		b:P("APillar", "Block", { 0.3, wsLen, 0.28 }, { sx * (gx + 0.03), (yRoof + yCowl) / 2, (zWsB + zWsT) / 2 }, gloss, nil, { wsAng, 0, sx * tilt })
		b:P("BPillar", "Block", { 0.22, gH, 0.42 }, { sx * (gx + 0.03), yMid, 1.75 }, gloss, nil, { 0, 0, sx * tilt })
		b:P("CPillar", "Block", { 0.22, gH, 0.75 }, { sx * (gx + 0.03), yMid, zRoofEnd - 0.3 }, gloss, nil, { 0, 0, sx * tilt })
		b:P("DPillar", "Wedge", { 0.26, gH, zRgB - zRoofEnd }, { sx * (gx + 0.02), yMid, (zRoofEnd + zRgB) / 2 }, gloss, nil, { 0, 180, -sx * tilt })
		b:P("WindowSeal", "Block", { 0.1, 0.08, zRgB - zWsB }, { sx * (gBelt + 0.05), yBelt + 0.04, (zWsB + zRgB) / 2 }, C.trim)
		-- doors (3-door), handles, mirrors
		local xs = sx * (hw + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yB - 0.45, 0.05 }, { xs, (yBelt + yB) / 2 + 0.15, -2.3 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yB - 0.45, 0.05 }, { xs, (yBelt + yB) / 2 + 0.15, 1.2 }, C.black)
		b:P("DoorLineTop", "Block", { 0.04, 0.05, 3.5 }, { xs, yBelt - 0.12, -0.55 }, C.black)
		K.handle(b, xs, 3.3, 0.7, sx)
		b:P("SideCrease", "Block", { 0.05, 0.06, zBodyR - zBodyF - 1.0 }, { xs, 2.55, 0 }, dark)
		K.mirror(b, sx * (gBelt + 0.05), yBelt + 0.35, zWsB + 0.45, sx, roofC, 0.95)
	end)
	-- roof (accent colour) + roof spoiler with third brake light
	b:roundTopZ("Roof", { 2 * gTop + 0.25, roofT, zRoofEnd - zWsT + 0.25 }, { 0, yRoof + roofT / 2, (zWsT + zRoofEnd) / 2 + 0.05 }, 0.28, roofC)
	local yRoofTop = yRoof + roofT
	b:P("Spoiler", "Wedge", { 2 * gTop - 0.2, 0.22, 0.55 }, { 0, yRoofTop - 0.05, zRoofEnd + 0.42 }, gloss, nil, { 0, 180, 0 })
	b:P("ThirdBrake", "Block", { 1.0, 0.07, 0.05 }, { 0, yRoofTop - 0.08, zRoofEnd + 0.7 }, C.tail, "Neon")

	-- ===== roof rack (2 crate slots) =====
	local rackY = yRoofTop + 0.12
	K.sym(function(sx)
		b:cylZ("RackRail", 4.4, 0.14, { sx * 2.35, rackY + 0.1, 2.0 }, "#2a2b31", "Metal")
		for _, z in ipairs({ 0.05, 3.95 }) do
			b:P("RackFoot", "Block", { 0.2, 0.24, 0.3 }, { sx * 2.35, yRoofTop + 0.08, z }, C.black)
		end
	end)
	local barTop = rackY + 0.27
	for _, z in ipairs({ 1.6, 3.0 }) do
		b:P("RackBar", "Block", { 5.0, 0.12, 0.18 }, { 0, barTop - 0.06, z }, "#2a2b31", "Metal")
	end
	local crateMounts = { { -1.0, barTop, 2.3 }, { 1.0, barTop, 2.3 } }

	-- ===== vlog camera on the front of the roof (REC dot) =====
	local camZ = -0.15
	b:P("CamBase", "Block", { 0.7, 0.08, 0.7 }, { 0, yRoofTop + 0.04, camZ }, C.black)
	b:cylY("CamStalk", 0.4, 0.14, { 0, yRoofTop + 0.28, camZ }, "#3a3b42", "Metal")
	b:P("CamGimbal", "Block", { 0.9, 0.08, 0.12 }, { 0, yRoofTop + 0.5, camZ }, "#3a3b42", "Metal")
	local camY = yRoofTop + 0.86
	b:P("CamBody", "Block", { 0.8, 0.6, 0.95 }, { 0, camY, camZ }, "#1d1e23")
	b:P("CamGrip", "Block", { 0.22, 0.56, 0.5 }, { 0.5, camY - 0.01, camZ - 0.15 }, "#2c2d33", "Fabric")
	b:cylZ("CamLens", 0.45, 0.5, { -0.05, camY, camZ - 0.68 }, "#2c2d33")
	b:cylZ("CamLensRing", 0.08, 0.56, { -0.05, camY, camZ - 0.88 }, C.chrome, "Metal")
	b:cylZ("CamGlass", 0.06, 0.38, { -0.05, camY, camZ - 0.92 }, "#3d5a80", "Glass")
	b:P("RecDot", "Ball", { 0.2, 0.2, 0.2 }, { 0.22, camY + 0.33, camZ - 0.3 }, "#ff1a1a", "Neon")
	b:P("CamScreen", "Block", { 0.06, 0.42, 0.55 }, { -0.44, camY, camZ + 0.1 }, "#58c4ff", "Neon")
	b:P("MicFluff", "Ball", { 0.3, 0.3, 0.55 }, { -0.15, camY + 0.45, camZ - 0.15 }, "#6b6b70", "Fabric")

	-- ===== interior (hollow cabin, visible through the glass) =====
	local inW = W - 2 * skin
	b:P("CabFloor", "Block", { inW + 0.02, 0.1, zCabR - zCabF }, { 0, yFloor + 0.03, (zCabF + zCabR) / 2 }, C.interior, nil, nil, nil, "interior")
	K.sym(function(sx)
		b:P("DoorCard", "Block", { 0.06, yBelt - yFloor - 0.1, 3.9 }, { sx * (inW / 2 - 0.02), (yBelt + yFloor) / 2, -0.25 }, "#3a3b44", "SmoothPlastic", nil, nil, "interior")
		b:P("DoorCardTrim", "Block", { 0.08, 0.14, 3.9 }, { sx * (inW / 2 - 0.03), yBelt - 0.5, -0.25 }, col, nil, nil, nil, "interior")
	end)
	-- dash + footwell wall
	local dashZ = zWsB + 0.45
	K.dash(b, inW, yCowl + 0.15, dashZ, "#2f3036")
	b:P("DashTrim", "Block", { inW - 0.2, 0.16, 0.05 }, { 0, yCowl - 0.25, dashZ + 0.61 }, col, nil, nil, nil, "interior")
	b:P("Footwell", "Block", { inW, yCowl - 0.9 - yFloor, 0.4 }, { 0, (yCowl - 0.9 + yFloor) / 2, zCabF + 0.2 }, C.interior, nil, nil, nil, "interior")
	b:P("Screen", "Block", { 1.6, 0.5, 0.06 }, { 0.3, yCowl + 0.05, dashZ + 0.62 }, "#9fd8ff", "Neon", { -15, 0, 0 }, nil, "interior")
	b:P("Console", "Block", { 0.6, yCowl - 0.6 - yFloor, 2.0 }, { 0, (yCowl - 0.6 + yFloor) / 2, -0.9 }, "#2f3036", nil, nil, nil, "interior")
	K.steering(b, seatX, 3.6, seatZ - 1.55)
	-- phone on a ring light (vlog setup) on the dash
	local rlX, rlY, rlZ = 0.25, yCowl + 0.75, dashZ + 0.35
	b:cylY("RingStalk", 0.6, 0.08, { rlX, yCowl + 0.38, rlZ }, C.black)
	b:cylZ("RingLight", 0.06, 0.78, { rlX, rlY, rlZ }, "#fffaf0", "Neon")
	b:cylZ("RingHole", 0.08, 0.56, { rlX, rlY, rlZ }, "#18181c")
	b:P("Phone", "Block", { 0.32, 0.56, 0.06 }, { rlX, rlY, rlZ + 0.06 }, "#18181c")
	b:P("PhoneScreen", "Block", { 0.26, 0.48, 0.04 }, { rlX, rlY, rlZ + 0.09 }, "#ff5a7a", "Neon")
	-- seats (cushion top at seatY + 0.3)
	local cushY = seatY + 0.3 - 0.45
	K.seat(b, seatX, cushY, seatZ, seatC)
	K.seat(b, -seatX, cushY, seatZ, seatC)
	b:P("RearBench", "Block", { 4.1, 0.45, 1.3 }, { 0, yFloor + 0.35, 3.15 }, seatC, "Fabric", nil, nil, "interior")
	b:P("RearBack", "Block", { 4.1, 1.7, 0.4 }, { 0, yFloor + 1.35, 3.85 }, seatC, "Fabric", { 10, 0, 0 }, nil, "interior")
	K.sym(function(sx)
		b:P("RearHeadrest", "Block", { 0.8, 0.42, 0.3 }, { sx * 1.2, yFloor + 2.4, 4.05 }, K.shade(seatC, 0.85), "Fabric", { 10, 0, 0 }, nil, "interior")
	end)
	b:P("ParcelShelf", "Block", { inW, 0.08, zCabR - 4.1 }, { 0, yBelt - 0.05, (4.1 + zCabR) / 2 }, C.interior, nil, nil, nil, "interior")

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
		dims = K.dims({ r = r, w = ww, track = wx, axles = { zF, zR }, length = (zBR + 0.4) - (zBF - 0.45), width = W + 0.1, height = camY + 0.6 }),
	})
end

G.samples = {
	{ id = "drive_hatchback", color = "#e63c3c" },
}

return G
