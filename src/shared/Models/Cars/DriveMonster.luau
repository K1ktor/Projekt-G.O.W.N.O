--!nonstrict
-- "Monster Truck" (garage id "monster") — drivable. Front = -Z, ground y = 0, right = +X.
-- Physics (VehicleService SPECS.monster, fixed): WheelR 2.8, WheelW 2.0, wheel x ±3.75, wheel z ±3.9,
-- chassis box x ±2.5 / y 2.2..3.4 / z ±5.5 (reads as the frame), suspension travel ±1.1.
-- Classic monster: single-cab pickup body perched on a tube frame, body narrower than the track so the huge
-- tyres sit fully outboard (they can never clip the body), fender flares 1.1+ above the tyres, visible coilover
-- shocks + trailing links, hood blower, roof light bar, bed sport bar, flame livery, roll cage in the cab.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Monster Truck", category = "garage" }

function G.build(p)
	local col = p.color or "#28a028"
	local flameA = p.accent or "#ff5a14" -- outer flame (orange-red)
	local flameB = p.accent and K.mix(p.accent, "#ffffff", 0.35) or "#ffa01e"
	local flameC = "#ffe14a"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.72)
	local tube = "#1b1c21"
	local liner = "#26272c"

	-- ===== manifest (studs) =====
	local r, ww = 2.8, 2.0
	local track, zF, zR = 3.75, -3.9, 3.9
	local W = 5.4 -- body width (tyre inner face at 2.75 -> body never touches the tyres)
	local hw = W / 2
	local Wg = 4.9 -- glasshouse width
	local hg = Wg / 2
	local y0 = 4.6 -- body bottom (rocker)
	local yHoodF = 6.95 -- hood front height
	local yBelt = 7.3 -- hood rear / window line / bed rail (<= seatY + 2)
	local yRoof = 9.55 -- roof underside (>= seatY + 4.1)
	local roofH = 0.35
	local yTop = yRoof + roofH
	local zFace, zTail = -6.8, 7.1
	local zWsBase, zWsTop = -3.2, -2.05
	local zCabBack = 0.15
	local zDash = -2.9
	local zBed0 = zCabBack + 0.12
	local yBedFloor = 6.0
	local wallT = 0.25
	local FR = r + 1.15 -- flare inner radius (>= r + 1.1 suspension travel)
	-- driver
	local seatX, seatY, seatZ = 0, 5.4, -1.05 -- central race seat (R15 shoulders + arms are ~4 studs wide)
	local yFloor = seatY - 0.15

	-- ===== wheels: huge offroad tyres, chrome beadlock rims =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = "offroad", rim = p.rim or "#c9ccd2", hub = "#2a2b30" })

	-- ===== frame: tube rails, crossmembers, skid plate around the physics chassis box =====
	K.sym(function(sx)
		b:cylZ("FrameRailLow", 11.4, 0.32, { sx * 2.35, 3.55, 0 }, tube, "Metal")
		b:cylZ("FrameRailHigh", 12.8, 0.32, { sx * 2.25, 4.45, 0.1 }, tube, "Metal")
		for _, seg in ipairs({ { -5.5, -2.2 }, { 2.2, 5.5 } }) do
			local zz0, zz1 = seg[1], seg[2]
			local len = math.sqrt((zz1 - zz0) ^ 2 + 0.9 ^ 2)
			local ang = math.deg(math.atan(0.9 / (zz1 - zz0)))
			b:P("FrameDiag", "Cylinder", { len, 0.22, 0.22 }, { sx * 2.3, 4.0, (zz0 + zz1) / 2 }, tube, "Metal", { 0, 90, -ang })
		end
	end)
	for _, z in ipairs({ -5.6, -2.2, 2.2, 5.6 }) do
		b:cylX("CrossMember", 4.6, 0.28, { 0, 4.45, z }, tube, "Metal")
	end
	b:P("SkidPlate", "Block", { 4.6, 0.12, 9.5 }, { 0, 2.1, 0 }, C.steel, "DiamondPlate")
	-- axle housings + diff pumpkins (sit in the chassis box, poke out to the tyres)
	for _, az in ipairs({ zF, zR }) do
		b:cylX("AxleTube", 5.5, 0.55, { 0, r, az }, "#3a3c43", "Metal")
		b:P("Diff", "Ball", { 1.3, 1.3, 1.1 }, { 0.5, r - 0.15, az + (az < 0 and 0.35 or -0.35) }, "#4a4c53", "Metal")
	end

	-- ===== suspension: trailing links + twin coilovers per wheel =====
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			local dir = az < 0 and 1 or -1 -- toward the middle of the truck
			-- trailing links (frame -> axle)
			for _, ly in ipairs({ 2.45, 3.25 }) do
				local zA, zB2 = az + dir * 2.4, az + dir * 0.1
				b:P("Link", "Block", { 0.22, 0.22, math.abs(zA - zB2) }, { sx * 2.6, ly, (zA + zB2) / 2 }, C.steel, "Metal")
			end
			-- two coilovers, leaning in toward the middle
			for i, dz in ipairs({ 0.45, 1.25 }) do
				local zb = az + dir * dz
				local zt = zb + dir * 0.7
				local yb, yt = r + 0.1, y0 - 0.05
				local len = math.sqrt((yt - yb) ^ 2 + (zt - zb) ^ 2)
				local tilt = math.deg(math.atan((zt - zb) / (yt - yb)))
				local cx, cy, cz = sx * (2.5 - i * 0.05), (yb + yt) / 2, (zb + zt) / 2
				b:P("ShockBody", "Cylinder", { len, 0.3, 0.3 }, { cx, cy, cz }, C.chrome, "Metal", { tilt, 0, 90 })
				b:P("ShockSpring", "Cylinder", { len * 0.5, 0.52, 0.52 }, { cx, cy + 0.2, cz + (zt - zb) / len * 0.2 }, "#ffcc00", "SmoothPlastic", { tilt, 0, 90 })
				b:P("ShockReservoir", "Cylinder", { 0.7, 0.2, 0.2 }, { cx + sx * 0.18, yt - 0.5, zt - dir * 0.05 }, "#d42a1f", "Metal", { tilt, 0, 90 })
			end
		end
	end)

	-- ===== body: lower tub (nose -> tail), rounded top edges =====
	b:P("Lower", "Block", { W, yHoodF - y0, zDash - zFace - 0.4 }, { 0, (yHoodF + y0) / 2, (zDash + zFace + 0.4) / 2 }, col) -- nose/engine bay
	b:roundBoxX("NoseCap", { W - 0.6, yHoodF - y0, 0.8 }, { 0, (yHoodF + y0) / 2, zFace + 0.4 }, 0.3, col)
	K.sym(function(sx)
		b:cylY("NoseCorner", yHoodF - y0 - 0.3, 0.6, { sx * (hw - 0.3), (yHoodF - 0.3 + y0) / 2, zFace + 0.4 }, col)
		b:P("NoseCornerTop", "Ball", { 0.6, 0.6, 0.6 }, { sx * (hw - 0.3), yHoodF - 0.3, zFace + 0.4 }, col)
		-- cab side walls (hollow cab) + bed side walls
		b:P("CabWall", "Block", { wallT, yBelt - y0, zCabBack - zDash + 0.05 }, { sx * (hw - wallT / 2), (yBelt + y0) / 2, (zDash + zCabBack) / 2 }, col)
		b:P("BedWall", "Block", { wallT, yBelt - y0, zTail - zBed0 - 0.3 }, { sx * (hw - wallT / 2), (yBelt + y0) / 2, (zBed0 + zTail - 0.3) / 2 }, col)
		b:cylY("TailCorner", yBelt - y0, 0.6, { sx * (hw - 0.3), (yBelt + y0) / 2, zTail - 0.3 }, col)
		-- engine-bay side between hood front height and belt (shoulder rising to the cab)
		b:P("Cheek", "Wedge", { wallT, yBelt - yHoodF, zDash - zFace - 0.4 }, { sx * (hw - wallT / 2), (yBelt + yHoodF) / 2, (zDash + zFace + 0.4) / 2 }, col)
		-- top-edge roll (shoulder) along the cab + bed rail
		b:cylZ("BeltRoll", zTail - 0.3 - zDash, 0.3, { sx * (hw - 0.15), yBelt, (zTail - 0.3 + zDash) / 2 }, col)
		b:P("BedRailCap", "Block", { 0.42, 0.14, zTail - 0.2 - zBed0 }, { sx * (hw - 0.17), yBelt + 0.18, (zTail - 0.2 + zBed0) / 2 }, C.black)
		-- rocker trim
		b:P("Rocker", "Block", { 0.1, 0.35, zTail - zFace - 0.6 }, { sx * (hw + 0.03), y0 + 0.17, (zTail + zFace) / 2 }, C.black)
	end)
	b:P("CabTub", "Block", { W - 2 * wallT, yFloor - y0, zCabBack - zDash }, { 0, (yFloor + y0) / 2, (zDash + zCabBack) / 2 }, dark)
	b:P("BedTub", "Block", { W - 2 * wallT, yBedFloor - 0.05 - y0, zTail - zBed0 }, { 0, (yBedFloor - 0.05 + y0) / 2, (zBed0 + zTail) / 2 }, liner)
	-- hood (wedge rising to the windshield) with a raised centre panel
	local hoodL = zWsBase + 0.1 - (zFace + 0.1)
	b:P("Hood", "Wedge", { W - 0.3, yBelt - yHoodF + 0.01, hoodL }, { 0, (yBelt + yHoodF) / 2, zFace + 0.1 + hoodL / 2 }, col)
	b:P("HoodFill", "Block", { W - 0.3, 0.1, zDash - zWsBase + 0.2 }, { 0, yBelt - 0.05, (zDash + zWsBase) / 2 }, col)
	K.sym(function(sx)
		b:P("HoodCrease", "Wedge", { 0.08, yBelt - yHoodF, hoodL - 0.4 }, { sx * 1.25, (yBelt + yHoodF) / 2 + 0.04, zFace + 0.3 + hoodL / 2 }, dark)
	end)
	-- flat flame tongues on the hood (arrow = two wedges lying in the XZ plane, tilted with the hood slope)
	local hoodSlope = math.deg(math.atan((yBelt - yHoodF) / hoodL))
	local function hoodTongue(xc, zs, len, hw2, c, lift)
		local zc = zs + len / 2
		local y = yHoodF + (zc - (zFace + 0.1)) / hoodL * (yBelt - yHoodF) + 0.04 + lift
		b:P("HoodFlame", "Wedge", { 0.04, hw2, len }, { xc + hw2 / 2, y, zc }, c, nil, { -hoodSlope, 180, 90 })
		b:P("HoodFlame", "Wedge", { 0.04, hw2, len }, { xc - hw2 / 2, y, zc }, c, nil, { -hoodSlope, 180, -90 })
	end
	local hz = zFace + 0.25
	b:P("HoodFlameBase", "Block", { W - 0.8, 0.04, 0.55 }, { 0, yHoodF + 0.05, hz + 0.25 }, flameA, nil, { -hoodSlope, 0, 0 })
	for i, t in ipairs({ { -1.85, 1.6, 0.7 }, { -1.0, 2.6, 0.85 }, { 0, 1.9, 0.8 }, { 1.0, 2.6, 0.85 }, { 1.85, 1.6, 0.7 } }) do
		hoodTongue(t[1], hz, t[2], t[3], flameA, 0)
		hoodTongue(t[1], hz, t[2] * 0.62, t[3] * 0.6, i % 2 == 0 and flameC or flameB, 0.02)
	end
	-- supercharger blower through the hood
	local bz = -4.9
	b:P("BlowerBase", "Block", { 1.6, 0.5, 1.9 }, { 0, yBelt + 0.05, bz }, C.chrome, "Metal")
	b:roundBoxX("Blower", { 1.3, 0.7, 1.6 }, { 0, yBelt + 0.6, bz }, 0.25, "#2c2d33", "Metal")
	for i = -2, 2 do
		b:P("BlowerRib", "Block", { 1.36, 0.6, 0.06 }, { 0, yBelt + 0.6, bz + i * 0.3 }, C.chrome, "Metal")
	end
	b:P("Scoop", "Block", { 1.2, 0.5, 0.9 }, { 0, yBelt + 1.2, bz - 0.2 }, C.chrome, "Metal")
	K.sym(function(sx)
		b:P("ScoopMouth", "Block", { 0.45, 0.32, 0.06 }, { sx * 0.28, yBelt + 1.22, bz - 0.66 }, C.black)
	end)
	b:P("ScoopLip", "Block", { 1.3, 0.1, 1.0 }, { 0, yBelt + 1.48, bz - 0.2 }, C.chrome, "Metal")

	-- ===== flame livery (both sides): layered arrow tongues sweeping back from the nose =====
	local function tongue(sx, zs, yc, len, hh, c, off)
		local x = sx * (hw + 0.04 + off)
		b:P("Flame", "Wedge", { 0.04, hh, len }, { x, yc + hh / 2, zs + len / 2 }, c, nil, { 0, 180, 0 })
		b:P("Flame", "Wedge", { 0.04, hh, len }, { x, yc - hh / 2, zs + len / 2 }, c, nil, { 180, 0, 0 })
	end
	K.sym(function(sx)
		local zs = zFace + 0.45
		-- base sheet behind the tongues at the nose
		b:P("FlameBase", "Block", { 0.04, 2.3, 1.1 }, { sx * (hw + 0.04), 6.0, zs + 0.5 }, flameA)
		local outer = { { 5.25, 5.2, 0.62 }, { 6.05, 6.6, 0.7 }, { 6.8, 4.2, 0.5 } }
		for _, t in ipairs(outer) do
			tongue(sx, zs, t[1], t[2], t[3], flameA, 0)
		end
		local mid = { { 5.25, 3.7, 0.42 }, { 6.05, 4.9, 0.48 }, { 6.8, 2.9, 0.32 } }
		for _, t in ipairs(mid) do
			tongue(sx, zs, t[1], t[2], t[3], flameB, 0.03)
		end
		local inner = { { 5.25, 2.1, 0.24 }, { 6.05, 3.0, 0.28 }, { 6.8, 1.6, 0.18 } }
		for _, t in ipairs(inner) do
			tongue(sx, zs, t[1], t[2], t[3], flameC, 0.06)
		end
		b:P("FlameBaseMid", "Block", { 0.04, 2.0, 0.6 }, { sx * (hw + 0.07), 6.0, zs + 0.3 }, flameB)
	end)

	-- ===== fender flares (inner radius r + 1.15) =====
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			local from, to = -46, 60
			if az > 0 then
				from, to = -60, 46
			end
			K.archLip(b, { x = sx * 3.22, y = r, z = az, R = FR, color = C.black, width = 1.3, thick = 0.26, segments = 11, from = from, to = to })
			-- flare brackets down to the body side
			for _, a in ipairs({ from + 12, to - 12 }) do
				local ar = math.rad(a)
				b:P("FlareBracket", "Block", { 0.7, 0.12, 0.2 }, { sx * 2.75, r + math.cos(ar) * (FR + 0.1), az + math.sin(ar) * (FR + 0.1) }, C.black, "Metal", { a, 0, 0 })
			end
		end
	end)

	-- ===== face: grille, quad round headlights, push bar =====
	local zf = zFace - 0.02
	b:P("GrilleBack", "Block", { 3.0, 1.35, 0.1 }, { 0, 6.0, zf }, C.black)
	for i = -4, 4 do
		b:P("GrilleBar", "Block", { 0.1, 1.2, 0.08 }, { i * 0.3, 6.0, zf - 0.07 }, C.chrome, "Metal")
	end
	b:P("GrilleFrameT", "Block", { 3.2, 0.14, 0.14 }, { 0, 6.72, zf - 0.04 }, C.chrome, "Metal")
	b:P("GrilleFrameB", "Block", { 3.2, 0.14, 0.14 }, { 0, 5.28, zf - 0.04 }, C.chrome, "Metal")
	b:cylZ("Badge", 0.1, 0.45, { 0, 6.0, zf - 0.14 }, flameB, "Neon")
	K.sym(function(sx)
		for _, hx in ipairs({ 1.85, 2.35 }) do
			K.roundLamp(b, { name = "Headlight", x = sx * hx, y = 6.1, z = zf - 0.02, d = 0.42, dir = -1 })
		end
		b:P("HeadHousing", "Block", { 1.15, 0.7, 0.08 }, { sx * 2.1, 6.1, zf + 0.02 }, C.black)
		b:P("Indicator", "Block", { 0.9, 0.18, 0.08 }, { sx * 2.1, 5.55, zf - 0.03 }, C.amber, "Neon")
	end)
	b:P("Valance", "Block", { W - 0.4, 0.45, 0.4 }, { 0, y0 + 0.2, zFace + 0.1 }, C.black)
	K.plate(b, 5.05, zf - 0.04, -1, 1.3)
	-- tubular push bar bolted to the frame
	local zPB = zFace - 0.55
	b:cylX("PushBarLow", W + 0.2, 0.34, { 0, 4.75, zPB }, tube, "Metal")
	b:cylX("PushBarHigh", W - 1.6, 0.3, { 0, 5.75, zPB - 0.05 }, tube, "Metal")
	K.sym(function(sx)
		b:cylY("PushBarPost", 1.0, 0.3, { sx * 1.95, 5.25, zPB }, tube, "Metal")
		b:P("PushBarArm", "Block", { 0.24, 0.24, 1.6 }, { sx * 2.2, 4.55, zPB + 0.75 }, tube, "Metal")
		b:P("TowHook", "Block", { 0.22, 0.35, 0.35 }, { sx * 1.2, 4.45, zPB - 0.15 }, "#d42a1f")
		K.roundLamp(b, { name = "BarLamp", x = sx * 1.0, y = 5.75, z = zPB - 0.25, d = 0.38, dir = -1 })
	end)

	-- ===== glasshouse =====
	local hG = yRoof - yBelt
	local yMid = (yRoof + yBelt) / 2
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	K.glass(b, "Windshield", { Wg - 0.3, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	K.glass(b, "RearGlass", { Wg - 0.9, hG - 0.55, 0.1 }, { 0, yMid + 0.05, zCabBack + 0.02 })
	b:P("RearWallTop", "Block", { Wg, 0.3, 0.2 }, { 0, yRoof - 0.12, zCabBack }, col)
	b:P("RearWallBot", "Block", { Wg, 0.3, 0.2 }, { 0, yBelt + 0.15, zCabBack }, col)
	b:P("Bulkhead", "Block", { W - 2 * wallT, yBelt - yBedFloor + 0.02, 0.25 }, { 0, (yBelt + yBedFloor) / 2, zBed0 }, col)
	K.sym(function(sx)
		b:P("RearPillar", "Block", { 0.45, hG, 0.2 }, { sx * (hg - 0.22), yMid, zCabBack }, col)
		local x = sx * (hg - 0.08)
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zWsBase }, { x, yMid, (zWsBase + zWsTop) / 2 }, nil, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, hG, zCabBack - zWsTop - 0.2 }, { x, yMid, (zWsTop + zCabBack - 0.2) / 2 })
		b:P("APillar", "Block", { 0.3, wsLen + 0.05, 0.3 }, { sx * (hg - 0.12), yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.22, hG, 0.35 }, { sx * (hg - 0.1), yMid, -0.75 }, C.black)
		b:P("DripRail", "Block", { 0.08, 0.08, zCabBack - zWsTop }, { sx * (hg + 0.01), yRoof - 0.03, (zWsTop + zCabBack) / 2 }, C.black)
		-- shoulder bevel from the body (W) in to the glasshouse (Wg)
		b:chamferZ("Shoulder", sx, zCabBack - zDash, hw - hg + 0.02, 0.18, { sx * hw, yBelt - 0.01, (zDash + zCabBack) / 2 }, col)
		-- door
		local xs = sx * (hw + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - y0 - 0.4, 0.05 }, { xs, (yBelt + y0 + 0.4) / 2, zDash + 0.1 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - y0 - 0.4, 0.05 }, { xs, (yBelt + y0 + 0.4) / 2, zCabBack - 0.05 }, C.black)
		K.handle(b, xs, yBelt - 0.45, zCabBack - 0.6, sx)
		K.mirror(b, sx * (hg + 0.05), yBelt + 0.4, zWsBase + 0.5, sx, C.black, 1.2)
		-- climbing step (between the tyres)
		b:P("StepTube", "Cylinder", { 1.4, 0.18, 0.18 }, { sx * (hw + 0.25), y0 - 0.35, -0.2 }, C.chrome, "Metal", { 0, 90, 0 })
		b:P("StepPlate", "Block", { 0.5, 0.08, 1.3 }, { sx * (hw + 0.2), y0 - 0.25, -0.2 }, "#3a3b40", "DiamondPlate")
		for _, sz in ipairs({ -0.75, 0.35 }) do
			b:P("StepHanger", "Block", { 0.1, 0.45, 0.1 }, { sx * (hw + 0.05), y0 - 0.1, sz }, C.black)
		end
	end)
	-- roof
	b:roundTopZ("Roof", { Wg + 0.1, roofH, zCabBack - zWsTop + 0.35 }, { 0, yRoof + roofH / 2, (zWsTop + zCabBack) / 2 - 0.05 }, 0.18, col)
	b:cylX("RoofFront", Wg - 0.25, roofH, { 0, yRoof + roofH / 2, zWsTop - 0.2 }, col)
	-- roof light bar (front) + roof basket for one crate
	local zLB = zWsTop - 0.05
	b:P("LightBar", "Block", { Wg - 0.2, 0.42, 0.42 }, { 0, yTop + 0.21, zLB }, C.black)
	for i = -3, 3 do
		b:P("LightBarLamp", "Block", { 0.5, 0.26, 0.06 }, { i * 0.62, yTop + 0.21, zLB - 0.23 }, C.head, "Neon")
	end
	local zBasket = -0.85
	local yBasket = yTop + 0.12
	b:P("BasketFloor", "Block", { 2.3, 0.08, 2.0 }, { 0, yBasket - 0.04, zBasket }, "#3a3c43", "DiamondPlate")
	K.sym(function(sx)
		b:cylZ("BasketRail", 2.0, 0.12, { sx * 1.15, yBasket + 0.25, zBasket }, C.black, "Metal")
		b:cylX("BasketRailX", 2.3, 0.12, { 0, yBasket + 0.25, zBasket + sx * 1.0 }, C.black, "Metal")
		for _, cz in ipairs({ -1, 1 }) do
			b:P("BasketPost", "Block", { 0.1, 0.3, 0.1 }, { sx * 1.15, yBasket + 0.1, zBasket + cz * 1.0 }, C.black, "Metal")
		end
	end)
	-- roof marker lights
	for i = -2, 2 do
		b:P("CabMarker", "Block", { 0.22, 0.08, 0.14 }, { i * 0.5, yTop - 0.01, zWsTop + 0.05 }, C.amber, "Neon")
	end

	-- ===== bed: floor, sport bar, tailgate, tail lights =====
	b:P("BedFloor", "Block", { W - 2 * wallT, 0.08, zTail - zBed0 - 0.3 }, { 0, yBedFloor - 0.02, (zBed0 + zTail - 0.3) / 2 }, liner, "DiamondPlate")
	local zBar, yBar = zBed0 + 0.35, 9.3
	K.sym(function(sx)
		b:cylY("SportBarLeg", yBar - yBelt, 0.3, { sx * (hw - 0.2), (yBar + yBelt) / 2, zBar }, tube, "Metal")
		b:P("SportBarCorner", "Ball", { 0.3, 0.3, 0.3 }, { sx * (hw - 0.2), yBar, zBar }, tube, "Metal")
		local blen = math.sqrt(1.6 ^ 2 + (yBar - yBelt - 0.3) ^ 2)
		local bang = math.deg(math.atan(1.6 / (yBar - yBelt - 0.3)))
		b:P("SportBarBrace", "Cylinder", { blen, 0.22, 0.22 }, { sx * (hw - 0.2), (yBar + yBelt + 0.3) / 2, zBar + 0.8 }, tube, "Metal", { -bang, 0, 90 })
		b:P("BarPod", "Cylinder", { 0.35, 0.6, 0.6 }, { sx * 1.2, yBar + 0.4, zBar - 0.05 }, C.black, nil, { 0, 90, 0 })
		b:P("BarPodLens", "Cylinder", { 0.06, 0.46, 0.46 }, { sx * 1.2, yBar + 0.4, zBar - 0.24 }, C.head, "Neon", { 0, 90, 0 })
	end)
	b:cylX("SportBarTop", W - 0.4, 0.3, { 0, yBar, zBar }, tube, "Metal")
	local zTg = zTail - 0.12
	b:P("Tailgate", "Block", { W - 0.6, yBelt - y0 + 0.1, 0.25 }, { 0, (yBelt + y0) / 2 + 0.05, zTg }, col)
	b:P("TailgateCap", "Block", { W - 0.6, 0.12, 0.35 }, { 0, yBelt + 0.15, zTg }, C.black)
	b:P("TailgateInset", "Block", { W - 1.8, 1.0, 0.05 }, { 0, 6.3, zTg + 0.14 }, dark)
	b:P("TailgateHandle", "Block", { 0.8, 0.2, 0.06 }, { 0, 6.95, zTg + 0.15 }, C.black)
	b:P("TailFlame", "Block", { W - 1.8, 0.14, 0.05 }, { 0, 5.55, zTg + 0.15 }, flameA)
	b:P("TailFlame2", "Block", { W - 2.4, 0.08, 0.05 }, { 0, 5.35, zTg + 0.15 }, flameC)
	K.sym(function(sx)
		local x = sx * (hw - 0.2)
		b:P("TailHousing", "Block", { 0.42, 1.8, 0.12 }, { x, 6.2, zTail + 0.02 }, C.black)
		b:P("Taillight", "Block", { 0.3, 0.95, 0.08 }, { x, 6.5, zTail + 0.07 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.3, 0.4, 0.08 }, { x, 5.65, zTail + 0.07 }, C.reverse, "Neon")
	end)
	b:P("RearValance", "Block", { W - 0.4, 0.4, 0.35 }, { 0, y0 + 0.2, zTail - 0.05 }, C.black)
	local zRB = zTail + 0.5
	b:cylX("RearBar", W + 0.2, 0.34, { 0, 4.7, zRB }, tube, "Metal")
	K.sym(function(sx)
		b:P("RearBarArm", "Block", { 0.24, 0.24, 1.3 }, { sx * 2.2, 4.55, zRB - 0.6 }, tube, "Metal")
		b:cylZ("Exhaust", 0.8, 0.34, { sx * 1.5, 4.15, zTail + 0.1 }, C.chrome, "Metal")
	end)
	K.plate(b, 5.05, zTg + 0.16, 1, 1.3)
	b:P("Hitch", "Block", { 0.4, 0.4, 0.8 }, { 0, 4.2, zRB + 0.1 }, C.black)
	b:P("HitchBall", "Ball", { 0.4, 0.4, 0.4 }, { 0, 4.5, zRB + 0.4 }, C.chrome, "Metal")

	-- ===== interior + roll cage =====
	b:P("CabFloor", "Block", { W - 2 * wallT, 0.1, zCabBack - zDash }, { 0, yFloor - 0.05, (zDash + zCabBack) / 2 }, C.interior, nil, nil, nil, "interior")
	K.dash(b, Wg - 0.3, yBelt + 0.4, zWsBase + 0.55)
	b:P("DashFascia", "Block", { Wg - 0.3, yBelt - yFloor, 0.3 }, { 0, (yBelt + yFloor) / 2, zDash + 0.15 }, C.interior, nil, nil, nil, "interior")
	K.seat(b, seatX, yFloor, seatZ, "#2a2b31", 1.0)
	K.sym(function(sx)
		b:P("SeatFlame", "Block", { 0.22, 1.5, 0.05 }, { seatX + sx * 0.4, yFloor + 1.3, seatZ + 0.55 }, flameA, "Fabric", { 12, 0, 0 }, nil, "interior")
		-- cage: hoop behind the seats + A-pillar bars + roof bars
		b:cylY("CageHoop", yRoof - yFloor - 0.1, 0.2, { sx * (hg - 0.3), (yRoof + yFloor) / 2, zCabBack - 0.25 }, "#e0262d", "Metal", "interior")
		b:P("CageA", "Cylinder", { wsLen, 0.2, 0.2 }, { sx * (hg - 0.3), yMid, (zWsBase + zWsTop) / 2 + 0.25 }, "#e0262d", "Metal", { wsAng, 0, 90 }, nil, "interior")
		b:cylZ("CageRoof", zCabBack - zWsTop - 0.2, 0.2, { sx * (hg - 0.3), yRoof - 0.15, (zWsTop + zCabBack - 0.2) / 2 }, "#e0262d", "Metal", "interior")
	end)
	b:cylX("CageHoopTop", Wg - 0.6, 0.2, { 0, yRoof - 0.15, zCabBack - 0.25 }, "#e0262d", "Metal", "interior")
	K.steering(b, seatX, yBelt + 0.3, zDash + 0.95)
	b:P("Shifter", "Block", { 0.14, 0.9, 0.14 }, { 1.3, yFloor + 0.45, seatZ - 0.6 }, C.chrome, "Metal", { -15, 0, 0 }, nil, "interior")
	b:P("ShifterKnob", "Ball", { 0.3, 0.3, 0.3 }, { 1.3, yFloor + 0.92, seatZ - 0.72 }, flameA, nil, nil, nil, "interior")
	b:P("CabCeiling", "Block", { Wg - 0.1, 0.08, zCabBack - zWsTop }, { 0, yRoof + 0.02, (zWsTop + zCabBack) / 2 }, "#5b5d64", nil, nil, nil, "interior")

	-- ===== drive meta =====
	local crates = {}
	for _, cz in ipairs({ 3.85, 5.85 }) do
		for _, cx in ipairs({ -1.0, 1.0 }) do
			table.insert(crates, { cx, yBedFloor, cz })
		end
	end
	table.insert(crates, { 0, yBasket, zBasket })
	local META = {
		wheelR = r,
		wheelX = track,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = crates,
		cargoSlots = { { -1.2, yBedFloor, 1.75 }, { 1.2, yBedFloor, 1.75 } },
	}
	return b:spec(p.id, G.info.name, {
		meta = META,
		dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = zRB - zPB, width = 2 * (track + ww / 2), height = yBar + 0.7 }),
	})
end

G.samples = {
	{ id = "drive_monster", color = "#28a028" },
}

return G
