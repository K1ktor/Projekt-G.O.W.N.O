--!nonstrict
-- "Dump Truck" — 3-axle construction tipper (steer + tandem drive duals), short-hood conventional day cab,
-- tall ribbed steel dump body with a cab-protector canopy, front telescopic hydraulic ram, roof beacons.
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Dump Truck", category = "truck" }

-- chunky off-road tread lugs around a tyre (alternating chevron halves), group "wheel"
local function tread(b, x, y, z, r, w, col)
	local n = 16
	for i = 0, n - 1 do
		local a = i * 360 / n
		local ar = math.rad(a)
		local off = (i % 2 == 0) and -1 or 1
		b:P("TreadLug", "Block", { w * 0.6, 0.2, 2 * r * 0.17 }, { x + off * w * 0.2, y + math.cos(ar) * (r - 0.03), z + math.sin(ar) * (r - 0.03) }, K.C.tyre, "SmoothPlastic", { a, 0, 0 }, nil, "wheel")
	end
end

function G.build(p)
	local col = p.color or "#f2b705"
	local bed = p.bed or "#3c3f45"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.75)
	local bedDark = K.shade(bed, 0.75)
	local steelBlack = "#1d1e22"
	-- ===== manifest (studs) =====
	local W = 8.4
	local r, ww = 1.8, 1.2
	local zSteer, zD1, zD2 = -9.2, 5.9, 9.8
	local trackF = W / 2 - ww / 2
	local trackR = W / 2 - ww - 0.05
	local zBumper, zNose, zCowl, zCabBack = -12.3, -11.85, -6.8, -2.0
	local hoodW, yHoodB, yHoodT = 5.6, 3.3, 6.7
	local cabW, yCabB, yBelt, yRoof = 7.9, 3.5, 7.05, 9.2
	local zWsBase, zWsTop = -6.55, -5.9
	local railX = 1.5
	local yFrameB, yFrameT = 2.2, 3.25
	local zBed0, zBed1 = -0.9, 12.35
	local yBedFloor, yBedTop, yWallTop = 4.25, 9.35, 10.05
	local bedW = W
	local R = r + 0.35

	-- ===== wheels (truck rims + chunky tread) =====
	K.wheels(b, trackF, r, ww, { { z = zSteer } }, { style = "truck", rim = p.rim or "#c9ccd1", rimRatio = 0.58 })
	K.wheels(b, trackR, r, ww, { { z = zD1, dual = true }, { z = zD2, dual = true } }, { style = "truck", rim = p.rim or "#c9ccd1", rimRatio = 0.58 })
	K.sym(function(sx)
		tread(b, sx * trackF, r, zSteer, r, ww)
		for _, z in ipairs({ zD1, zD2 }) do
			for _, d in ipairs({ -1, 1 }) do
				tread(b, sx * trackR + d * (ww / 2 + 0.05), r, z, r, ww)
			end
		end
	end)
	for _, z in ipairs({ zSteer, zD1, zD2 }) do
		b:cylX("Axle", W - 2.8, 0.5, { 0, r, z }, C.black)
	end
	for _, z in ipairs({ zD1, zD2 }) do
		b:P("Diff", "Ball", { 1.4, 1.2, 1.2 }, { 0, r, z }, "#2a2b30")
	end

	-- ===== chassis =====
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.4, yFrameT - yFrameB, zBed1 - zNose - 0.6 }, { sx * railX, (yFrameB + yFrameT) / 2, (zNose + 0.3 + zBed1 - 0.3) / 2 }, steelBlack)
		b:P("Spring", "Block", { 0.45, 0.4, 3.2 }, { sx * railX, r + 0.5, zSteer }, "#2c2d33", "Metal")
		b:P("BogieSpring", "Block", { 0.45, 0.45, zD2 - zD1 + 1.0 }, { sx * railX, r + 0.55, (zD1 + zD2) / 2 }, "#2c2d33", "Metal")
		b:P("BogieHanger", "Block", { 0.5, 1.0, 0.8 }, { sx * railX, r + 1.1, (zD1 + zD2) / 2 }, steelBlack)
		-- bed subframe
		b:P("BedRunner", "Block", { 0.5, yBedFloor - yFrameT, zBed1 - zBed0 - 0.3 }, { sx * railX, (yBedFloor + yFrameT) / 2, (zBed0 + zBed1) / 2 }, bedDark)
	end)
	b:P("RearCross", "Block", { 2 * railX + 0.4, 0.8, 0.3 }, { 0, yFrameT - 0.4, zBed1 - 0.25 }, steelBlack)
	-- tipping hinge at the rear
	b:cylX("TipHinge", 2 * railX + 1.2, 0.5, { 0, yBedFloor - 0.35, zBed1 - 0.6 }, "#2c2d33", "Metal")

	-- ===== front: steer fenders (black flares), hood, grille, bumper =====
	K.sym(function(sx)
		K.archLip(b, { x = sx * trackF, y = r, z = zSteer, R = R, width = ww + 0.45, thick = 0.18, from = -85, to = 75, segments = 10, color = steelBlack, name = "SteerFender" })
		b:P("FenderMount", "Block", { trackF - hoodW / 2 + 0.2, 0.25, 1.2 }, { sx * (hoodW / 2 + (trackF - hoodW / 2) / 2), r + R - 0.05, zSteer }, steelBlack)
		b:P("FrontFlap", "Block", { ww + 0.3, 1.4, 0.08 }, { sx * trackF, 1.3, zSteer + R + 0.1 }, "#141418")
	end)
	local hoodL = zCowl - zNose
	b:roundTopZ("Hood", { hoodW, yHoodT - yHoodB, hoodL }, { 0, (yHoodT + yHoodB) / 2, (zNose + zCowl) / 2 }, 0.5, col)
	b:cylX("HoodNose", hoodW - 1.0, 0.9, { 0, yHoodT - 0.45, zNose + 0.1 }, col)
	K.sym(function(sx)
		b:P("HoodNoseCorner", "Ball", { 1.0, 0.9, 0.9 }, { sx * (hoodW / 2 - 0.5), yHoodT - 0.45, zNose + 0.1 }, col)
		-- hood side vents + a black lower panel
		for i = 0, 4 do
			b:P("HoodVent", "Block", { 0.06, 0.14, 1.8 }, { sx * (hoodW / 2 + 0.02), 4.9 + i * 0.28, -9.0 }, C.black)
		end
		b:P("HoodLowerPanel", "Block", { 0.06, 0.5, hoodL - 0.2 }, { sx * (hoodW / 2 + 0.02), yHoodB + 0.25, (zNose + zCowl) / 2 }, steelBlack)
		-- square headlights in the hood corners
		K.lamp(b, { name = "Headlight", x = sx * 2.15, y = 4.25, z = zNose - 0.07, w = 0.95, h = 0.7, dir = -1 })
		b:P("Indicator", "Block", { 0.95, 0.22, 0.1 }, { sx * 2.15, 3.68, zNose - 0.06 }, C.amber, "Neon")
		-- hood raised centre bulge edges
		b:P("HoodBulge", "Block", { 0.12, 0.25, hoodL - 1.0 }, { sx * 1.2, yHoodT + 0.1, (zNose + zCowl) / 2 + 0.4 }, dark)
	end)
	b:P("HoodBulgeTop", "Block", { 2.3, 0.22, hoodL - 1.0 }, { 0, yHoodT + 0.09, (zNose + zCowl) / 2 + 0.4 }, col)
	-- grille: heavy black mesh with vertical bars
	b:P("GrilleBack", "Block", { 3.1, 2.6, 0.1 }, { 0, 4.95, zNose - 0.02 }, "#101114")
	for i = -4, 4 do
		b:P("GrilleBar", "Block", { 0.14, 2.5, 0.14 }, { i * 0.34, 4.95, zNose - 0.08 }, "#2e3036")
	end
	for _, gy in ipairs({ 3.75, 6.15 }) do
		b:P("GrilleFrame", "Block", { 3.3, 0.18, 0.2 }, { 0, gy, zNose - 0.1 }, dark)
	end
	K.sym(function(sx)
		b:P("GrilleFrameV", "Block", { 0.18, 2.6, 0.2 }, { sx * 1.6, 4.95, zNose - 0.1 }, dark)
	end)
	b:P("Badge", "Cylinder", { 0.08, 0.5, 0.5 }, { 0, 5.85, zNose - 0.2 }, C.chrome, "Metal", { 0, 90, 0 })
	-- heavy steel bumper with tow eyes
	b:P("Bumper", "Block", { W + 0.1, 1.3, 0.8 }, { 0, 2.35, zBumper }, steelBlack)
	b:P("BumperTop", "Wedge", { W + 0.1, 0.3, 0.8 }, { 0, 3.15, zBumper }, steelBlack)
	K.sym(function(sx)
		b:P("TowEye", "Block", { 0.35, 0.5, 0.5 }, { sx * 1.6, 2.2, zBumper - 0.5 }, "#d22a22")
		K.lamp(b, { name = "Fog", x = sx * 3.2, y = 2.45, z = zBumper - 0.42, w = 0.55, h = 0.35, dir = -1 })
		b:P("HazardStripe", "Block", { 0.4, 0.9, 0.04 }, { sx * 2.4, 2.35, zBumper - 0.41 }, col, nil, { 0, 0, 40 })
		b:P("HazardStripe", "Block", { 0.4, 0.9, 0.04 }, { sx * 3.95, 2.35, zBumper - 0.41 }, col, nil, { 0, 0, 40 })
	end)
	K.plate(b, 2.3, zBumper - 0.42, -1, 1.4)
	-- bumper-to-frame horns
	K.sym(function(sx)
		b:P("BumperBracket", "Block", { 0.45, 0.6, zNose - zBumper + 0.6 }, { sx * railX, 2.5, (zBumper + zNose) / 2 + 0.3 }, steelBlack)
	end)

	-- ===== cab (day cab) =====
	local cabL = zCabBack - zCowl
	b:roundTopZ("Cab", { cabW, yBelt - yCabB, cabL }, { 0, (yBelt + yCabB) / 2, (zCowl + zCabBack) / 2 }, 0.25, col)
	b:P("Cowl", "Block", { cabW - 0.5, 0.4, zWsBase - zCowl + 0.4 }, { 0, yBelt + 0.05, (zCowl + zWsBase) / 2 + 0.1 }, col)
	b:roundTopZ("Roof", { cabW, 0.4, zCabBack - zWsTop + 0.05 }, { 0, yRoof + 0.2, (zWsTop + zCabBack) / 2 }, 0.3, col)
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local yMid = (yRoof + yBelt) / 2
	K.glass(b, "Windshield", { cabW - 0.5, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	b:P("WsHeader", "Block", { cabW - 0.2, 0.25, 0.3 }, { 0, yRoof + 0.02, zWsTop }, col)
	K.glass(b, "RearWindow", { cabW - 2.0, hG - 0.6, 0.1 }, { 0, yMid + 0.1, zCabBack + 0.0 })
	b:P("CabBackWall", "Block", { cabW - 0.1, hG + 0.1, 0.1 }, { 0, yMid, zCabBack - 0.06 }, col)
	b:P("Visor", "Block", { cabW - 0.3, 0.1, 0.7 }, { 0, yRoof + 0.3, zWsTop - 0.35 }, steelBlack, nil, { -10, 0, 0 })
	K.sym(function(sx)
		b:P("Wiper", "Block", { 1.8, 0.07, 0.07 }, { sx * 1.2, yBelt + 0.15, zWsBase - 0.08 }, C.black, nil, { 0, 0, sx * 15 })
	end)
	local doorZ0, doorZ1 = zWsBase + 0.2, zCabBack - 0.45
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		K.glass(b, "DoorGlass", { 0.1, hG - 0.15, doorZ1 - zWsTop - 0.25 }, { x, yMid - 0.05, (zWsTop + 0.25 + doorZ1) / 2 })
		K.glass(b, "DoorGlassF", { 0.1, hG - 0.15, zWsTop - zWsBase + 0.25 }, { x, yMid - 0.05, zWsBase + (zWsTop - zWsBase + 0.25) / 2 }, nil, nil, "Wedge")
		b:P("APillar", "Block", { 0.3, wsLen, 0.32 }, { x, yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.3, hG, 0.5 }, { x, yMid, zCabBack - 0.2 }, col)
		b:P("WinFrame", "Block", { 0.08, 0.1, doorZ1 - zWsBase }, { x + sx * 0.02, yBelt + 0.04, (zWsBase + doorZ1) / 2 }, C.black)
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorSeamF", "Block", { 0.04, yBelt - yCabB - 0.2, 0.05 }, { xs, (yBelt + yCabB) / 2, doorZ0 }, C.black)
		b:P("DoorSeamR", "Block", { 0.04, yRoof - yCabB - 0.2, 0.05 }, { xs, (yRoof + yCabB) / 2, doorZ1 + 0.05 }, C.black)
		K.handle(b, xs, 6.6, doorZ1 - 0.45, sx)
		b:P("CabRubStrip", "Block", { 0.06, 0.4, cabL - 0.2 }, { xs, 4.4, (zCowl + zCabBack) / 2 }, steelBlack)
		b:cylY("GrabHandle", 2.0, 0.12, { sx * (cabW / 2 + 0.17), 5.6, doorZ1 + 0.3 }, C.chrome, "Metal")
		b:P("GrabMount", "Block", { 0.2, 0.08, 0.08 }, { sx * (cabW / 2 + 0.09), 4.7, doorZ1 + 0.3 }, C.chrome, "Metal")
		b:P("GrabMount", "Block", { 0.2, 0.08, 0.08 }, { sx * (cabW / 2 + 0.09), 6.5, doorZ1 + 0.3 }, C.chrome, "Metal")
		-- mirrors on tubular arms
		local mx = sx * (cabW / 2 + 0.9)
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.42), 8.7, zWsBase + 0.25 }, C.black)
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.42), 6.75, zWsBase + 0.25 }, C.black)
		b:P("Mirror", "Block", { 0.3, 1.6, 0.7 }, { mx, 7.75, zWsBase + 0.25 }, steelBlack)
		b:P("MirrorGlass", "Block", { 0.22, 1.45, 0.04 }, { mx, 7.75, zWsBase + 0.62 }, "#9fb4c8", "Glass")
		b:P("SpotMirror", "Ball", { 0.5, 0.5, 0.25 }, { mx, 6.6, zWsBase + 0.25 }, steelBlack)
		-- steps under the door
		local zs0, zs1 = zSteer + R + 0.1, doorZ0 + 1.6
		local szc = (zs0 + zs1) / 2
		b:P("StepHanger", "Block", { 1.1, 2.2, zs1 - zs0 }, { sx * (W / 2 - 0.65), 2.4, szc }, steelBlack)
		for _, sy in ipairs({ 1.35, 2.5 }) do
			b:P("StepTread", "Block", { 1.15, 0.12, zs1 - zs0 - 0.1 }, { sx * (W / 2 - 0.63), sy, szc }, C.steel, "DiamondPlate")
		end
		-- roof beacons (front corners of the cab roof)
		local bx, bz = sx * (cabW / 2 - 0.7), zWsTop + 0.55
		b:cylY("BeaconBase", 0.2, 0.7, { bx, yRoof + 0.5, bz }, C.black)
		b:cylY("Beacon", 0.42, 0.55, { bx, yRoof + 0.81, bz }, C.amber, "Neon")
		b:P("BeaconDome", "Ball", { 0.55, 0.3, 0.55 }, { bx, yRoof + 1.02, bz }, C.amber, "Neon")
		-- amber roof markers between the beacons
	end)
	for i = -1, 1 do
		b:P("RoofMarker", "Block", { 0.35, 0.18, 0.22 }, { i * 0.8, yRoof + 0.47, zWsTop - 0.05 }, C.amber, "Neon")
	end

	-- ===== intake + exhaust behind the cab =====
	b:cylY("AirIntake", 3.4, 1.1, { -(cabW / 2 - 0.4), 5.6, zCabBack + 0.6 }, steelBlack)
	b:cylY("AirIntakeCap", 0.4, 1.25, { -(cabW / 2 - 0.4), 7.5, zCabBack + 0.6 }, "#2c2e34")
	b:P("IntakePipe", "Block", { 0.6, 0.6, 0.9 }, { -(cabW / 2 - 0.9), 7.2, zCabBack + 0.2 }, steelBlack)
	b:cylY("ExhaustStack", 6.0, 0.5, { cabW / 2 - 0.45, 6.6, zCabBack + 0.55 }, C.chrome, "Metal")
	b:cylY("ExhaustShield", 2.4, 0.66, { cabW / 2 - 0.45, 6.3, zCabBack + 0.55 }, "#b9bec5", "Metal")
	b:P("ExhaustTip", "Wedge", { 0.5, 0.5, 0.5 }, { cabW / 2 - 0.45, 9.85, zCabBack + 0.55 }, C.chrome, "Metal", { 0, 180, 0 })

	-- ===== front telescopic tipping ram (between cab and body) =====
	local ramZ = zBed0 - 0.45
	b:P("RamBase", "Block", { 1.4, 0.6, 0.9 }, { 0, yFrameT + 0.3, ramZ }, steelBlack)
	local stages = { { d = 0.95, y0 = yFrameT + 0.5, y1 = 5.8 }, { d = 0.78, y0 = 5.7, y1 = 7.3 }, { d = 0.62, y0 = 7.2, y1 = 8.7 } }
	for i, s in ipairs(stages) do
		b:cylY("RamStage" .. i, s.y1 - s.y0, s.d, { 0, (s.y0 + s.y1) / 2, ramZ }, i == 1 and "#2b2d33" or C.chrome, "Metal")
	end
	b:P("RamTopBracket", "Block", { 1.2, 0.5, 0.7 }, { 0, 8.85, ramZ + 0.15 }, bedDark)
	b:cylZ("HydraulicHose", 0.15, 0.14, { 0.55, 4.3, ramZ }, C.black)
	b:P("HydraulicHoseV", "Block", { 0.12, 1.6, 0.12 }, { 0.55, 4.9, ramZ }, C.black)
	b:P("HydraulicTank", "Block", { 1.2, 1.3, 1.6 }, { W / 2 - 1.0, 2.6, -0.2 }, steelBlack)

	-- ===== dump body =====
	local bedL = zBed1 - zBed0
	local bz = (zBed0 + zBed1) / 2
	b:P("BedFloor", "Block", { bedW - 0.2, 0.35, bedL }, { 0, yBedFloor + 0.17, bz }, bed)
	-- longitudinal sills + cross ribs under the floor
	K.sym(function(sx)
		b:P("BedSill", "Block", { 0.35, 0.55, bedL }, { sx * (bedW / 2 - 0.3), yBedFloor - 0.27, bz }, bedDark)
	end)
	for i = 0, 8 do
		local z = zBed0 + 0.5 + i * (bedL - 1.0) / 8
		b:P("FloorRib", "Block", { bedW - 0.6, 0.45, 0.22 }, { 0, yBedFloor - 0.22, z }, bedDark)
	end
	-- side walls with vertical ribs and a heavy top rail
	local wallH = yBedTop - yBedFloor
	K.sym(function(sx)
		local x = sx * (bedW / 2 - 0.12)
		b:P("SideWall", "Block", { 0.24, wallH, bedL }, { x, (yBedFloor + yBedTop) / 2, bz }, bed)
		b:P("TopRail", "Block", { 0.5, 0.45, bedL + 0.1 }, { sx * (bedW / 2 - 0.15), yBedTop - 0.05, bz }, bedDark)
		b:P("BottomRail", "Block", { 0.4, 0.5, bedL }, { sx * (bedW / 2 - 0.05), yBedFloor + 0.2, bz }, bedDark)
		local nRib = 7
		for i = 0, nRib do
			local z = zBed0 + 0.35 + i * (bedL - 0.7) / nRib
			b:P("SideRib", "Block", { 0.22, wallH - 0.55, 0.32 }, { sx * (bedW / 2 + 0.06), (yBedFloor + yBedTop) / 2 - 0.05, z }, bedDark)
		end
		-- horizontal stiffener band
		b:P("SideBand", "Block", { 0.14, 0.3, bedL - 0.2 }, { sx * (bedW / 2 + 0.02), 6.4, bz }, bedDark)
		-- hazard chevrons at the rear corner of the body
		for i = 0, 2 do
			b:P("RearChevron", "Block", { 0.05, 0.28, 0.9 }, { sx * (bedW / 2 + 0.18), yBedFloor + 0.6 + i * 0.55, zBed1 - 0.75 }, i % 2 == 0 and col or C.black)
		end
		b:P("BodyMarker", "Block", { 0.06, 0.18, 0.4 }, { sx * (bedW / 2 + 0.06), yBedFloor + 0.2, bz }, C.amber, "Neon")
	end)
	-- tall front wall rising into the cab-protector canopy
	b:P("FrontWall", "Block", { bedW, yWallTop - yBedFloor, 0.3 }, { 0, (yBedFloor + yWallTop) / 2, zBed0 + 0.15 }, bed)
	for i = -2, 2 do
		b:P("FrontWallRib", "Block", { 0.3, yWallTop - yBedFloor - 0.4, 0.22 }, { i * 1.7, (yBedFloor + yWallTop) / 2, zBed0 - 0.1 }, bedDark)
	end
	local zCan0 = zWsTop + 1.25
	local canL = zBed0 - zCan0
	b:P("Canopy", "Block", { bedW - 0.6, 0.25, canL + 0.3 }, { 0, yWallTop + 0.05, zCan0 + canL / 2 + 0.15 }, bed)
	b:P("CanopyLip", "Block", { bedW - 0.6, 0.35, 0.2 }, { 0, yWallTop - 0.05, zCan0 }, bedDark)
	for i = -1, 1 do
		b:P("CanopyRib", "Block", { 0.2, 0.25, canL }, { i * 2.6, yWallTop + 0.3, zCan0 + canL / 2 }, bedDark)
	end
	K.sym(function(sx)
		b:P("CanopyGusset", "Wedge", { 0.2, 0.9, canL }, { sx * (bedW / 2 - 0.4), yWallTop - 0.5, zCan0 + canL / 2 }, bedDark)
		b:P("CanopyEdge", "Block", { 0.25, 0.3, canL + 0.3 }, { sx * (bedW / 2 - 0.3), yWallTop + 0.1, zCan0 + canL / 2 + 0.15 }, bedDark)
	end)
	b:P("CanopyLightBar", "Block", { 2.4, 0.25, 0.3 }, { 0, yWallTop - 0.3, zCan0 - 0.1 }, C.black)
	for i = -1, 1 do
		b:P("CanopyLamp", "Block", { 0.55, 0.16, 0.06 }, { i * 0.75, yWallTop - 0.3, zCan0 - 0.27 }, i == 0 and C.amber or C.head, "Neon")
	end
	-- tailgate (top-hinged) with ribs, hinges, latch arms
	local tgZ = zBed1 - 0.1
	b:P("Tailgate", "Block", { bedW - 0.3, wallH + 0.2, 0.3 }, { 0, (yBedFloor + yBedTop) / 2 + 0.05, tgZ }, bed)
	for i = -2, 2 do
		b:P("TailgateRib", "Block", { 0.32, wallH - 0.4, 0.2 }, { i * 1.6, (yBedFloor + yBedTop) / 2, tgZ + 0.22 }, bedDark)
	end
	b:P("TailgateBand", "Block", { bedW - 0.5, 0.3, 0.15 }, { 0, yBedTop - 0.2, tgZ + 0.22 }, bedDark)
	K.sym(function(sx)
		b:cylX("TailgateHinge", 0.5, 0.4, { sx * (bedW / 2 - 0.3), yBedTop + 0.1, tgZ + 0.2 }, "#2c2d33", "Metal")
		b:P("LatchArm", "Block", { 0.2, 2.2, 0.2 }, { sx * (bedW / 2 - 0.15), yBedFloor + 1.0, tgZ + 0.3 }, "#2c2d33", "Metal", { 15, 0, 0 })
		b:P("LatchHook", "Block", { 0.3, 0.4, 0.4 }, { sx * (bedW / 2 - 0.15), yBedFloor + 0.15, tgZ + 0.15 }, "#2c2d33", "Metal")
	end)

	-- ===== rear: fenders, mud flaps, underride, lights =====
	K.sym(function(sx)
		for _, z in ipairs({ zD1, zD2 }) do
			K.archLip(b, { x = sx * trackR, y = r, z = z, R = r + 0.25, width = 2 * ww + 0.45, thick = 0.16, from = -70, to = 70, segments = 8, color = steelBlack, name = "RearFender" })
		end
		b:P("FenderLink", "Block", { 2 * ww + 0.45, 0.16, zD2 - zD1 - 2 * (r + 0.25) * math.sin(math.rad(70)) + 0.4 }, { sx * trackR, r + (r + 0.33) * math.cos(math.rad(70)), (zD1 + zD2) / 2 }, steelBlack)
		b:P("MudFlap", "Block", { 2.4, 2.0, 0.08 }, { sx * trackR, 1.5, zD2 + r + 0.5 }, "#141418")
		b:P("FlapHanger", "Block", { 2.4, 0.2, 0.2 }, { sx * trackR, 2.55, zD2 + r + 0.5 }, steelBlack)
		K.lamp(b, { name = "Taillight", x = sx * 2.55, y = 1.75, z = zBed1 + 0.22, w = 1.2, h = 0.45, dir = 1 })
		b:P("Reverse", "Block", { 0.35, 0.3, 0.1 }, { sx * 1.6, 1.75, zBed1 + 0.24 }, C.reverse, "Neon")
		b:P("UnderrideLeg", "Block", { 0.3, yFrameB - 1.1, 0.3 }, { sx * (railX + 0.1), (yFrameB + 1.1) / 2 + 0.2, zBed1 - 0.1 }, steelBlack)
	end)
	b:P("Underride", "Block", { W - 1.4, 0.55, 0.35 }, { 0, 1.75, zBed1 + 0.05 }, steelBlack)
	b:P("UnderrideStripe", "Block", { 1.0, 0.4, 0.04 }, { 0, 1.75, zBed1 + 0.24 }, col)
	K.plate(b, 1.0, zBed1 + 0.05, 1, 1.3)

	-- ===== fuel tank (left), toolbox + air tanks (right) =====
	local tz0, tz1 = zSteer + R + 2.1, zD1 - R - 0.25
	b:roundBoxZ("FuelTank", { 1.5, 1.6, tz1 - tz0 }, { -(W / 2 - 1.0), 2.55, (tz0 + tz1) / 2 }, 0.45, "#b9bec5", "Metal")
	for _, dz in ipairs({ -1.0, 1.0 }) do
		b:P("TankStrap", "Block", { 1.6, 1.7, 0.15 }, { -(W / 2 - 1.0), 2.55, (tz0 + tz1) / 2 + dz }, steelBlack)
	end
	b:P("ToolBox", "Block", { 1.4, 1.5, tz1 - tz0 - 0.6 }, { W / 2 - 0.95, 2.55, (tz0 + tz1) / 2 + 0.3 }, steelBlack)
	b:P("ToolBoxLid", "Block", { 0.06, 1.2, tz1 - tz0 - 1.0 }, { W / 2 - 0.23, 2.55, (tz0 + tz1) / 2 + 0.3 }, "#2c2e34")
	b:P("ToolBoxHandle", "Block", { 0.08, 0.1, 0.6 }, { W / 2 - 0.18, 2.9, (tz0 + tz1) / 2 + 0.3 }, C.chrome, "Metal")
	b:cylZ("AirTank", 2.6, 0.7, { W / 2 - 1.2, 1.5, (tz0 + tz1) / 2 + 0.3 }, steelBlack)

	-- ===== interior =====
	local yFloor = 5.0
	K.dash(b, cabW - 0.6, yBelt + 0.2, zWsBase + 0.75)
	K.seat(b, -1.7, yFloor, -3.6, nil, 1.2)
	K.seat(b, 1.7, yFloor, -3.6, nil, 1.2)
	K.steering(b, -1.7, yBelt + 0.3, zWsBase + 1.7, 1.25)
	b:P("CabFloor", "Block", { cabW - 0.4, 0.1, cabL - 0.4 }, { 0, yFloor, (zCowl + zCabBack) / 2 }, C.interior, nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = trackF, axles = { zSteer, zD1, zD2 }, length = zBed1 - zBumper + 0.4, width = W, height = yWallTop + 0.5 }) })
end

G.samples = {
	{ id = "truck_dump", color = "#f2b705", bed = "#3c3f45" },
	{ id = "truck_dump_quarry", color = "#e8e6df", bed = "#b5471f" },
}

return G
