--!nonstrict
-- "Long Hauler" — American conventional semi tractor (no trailer): long hood, big chrome grille, sleeper,
-- roof fairing, chrome stacks, round air cleaners, saddle tanks, fifth wheel over tandem drive axles.
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Long Hauler", category = "truck" }

function G.build(p)
	local col = p.color or "#b3122a"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.72)
	local accent = p.accent or C.chrome
	-- ===== manifest (studs) =====
	local W = 8.2 -- overall width (tyre faces)
	local r, ww = 1.75, 1.1
	local zSteer, zDrive1, zDrive2 = -7.9, 4.7, 8.5
	local trackF = W / 2 - ww / 2 - 0.05
	local trackR = W / 2 - ww - 0.1 -- dual centre
	local zBumper, zNose = -12.15, -11.55
	local zCowl = -3.7 -- hood ends, cab starts
	local zCabBack, zSleeperBack = 1.4, 5.3
	local cabW = 7.7
	local yFrameB, yFrameT = 1.85, 2.85
	local railX = 1.45
	local yFenderB, yFenderT = 2.55, 4.6
	local fenderW = 8.0
	local hoodW, yHoodB, yHoodT = 5.3, 3.0, 7.05
	local yCabB, yBelt, yRoof = 3.85, 7.4, 9.65 -- cab bottom, window line, roof underside
	local ySleeperTop = 11.35
	local zWsBase, zWsTop = -3.45, -2.55
	local R = r + 0.3
	local frameZ0, frameZ1 = -10.7, 11.0

	-- ===== wheels =====
	K.wheels(b, trackF, r, ww, { { z = zSteer } }, { style = "truck", rim = p.rim })
	K.wheels(b, trackR, r, ww, { { z = zDrive1, dual = true }, { z = zDrive2, dual = true } }, { style = "truck", rim = p.rim })
	-- axles
	for _, z in ipairs({ zSteer, zDrive1, zDrive2 }) do
		b:cylX("Axle", W - 2.6, 0.45, { 0, r, z }, C.black)
	end
	-- differentials on drive axles
	for _, z in ipairs({ zDrive1, zDrive2 }) do
		b:P("Diff", "Ball", { 1.3, 1.1, 1.1 }, { 0, r, z }, "#2a2b30")
	end

	-- ===== chassis frame =====
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, yFrameT - yFrameB, frameZ1 - frameZ0 }, { sx * railX, (yFrameB + yFrameT) / 2, (frameZ0 + frameZ1) / 2 }, "#1e1f24")
		-- leaf springs + hangers
		for _, z in ipairs({ zSteer, zDrive1, zDrive2 }) do
			b:P("Spring", "Block", { 0.4, 0.35, 3.0 }, { sx * railX, r + 0.45, z }, "#2c2d33", "Metal")
		end
	end)
	for _, z in ipairs({ -9.5, -4.0, 2.5, 6.6, 10.7 }) do
		b:P("CrossMember", "Block", { 2 * railX, 0.5, 0.4 }, { 0, yFrameT - 0.3, z }, "#1e1f24")
	end
	-- deck plate behind the sleeper + fifth wheel
	b:P("Deck", "Block", { 2 * railX + 0.9, 0.18, frameZ1 - zSleeperBack - 0.4 }, { 0, yFrameT + 0.09, (zSleeperBack + 0.4 + frameZ1) / 2 }, "#5a5d63", "DiamondPlate")
	local zFifth = (zDrive1 + zDrive2) / 2 - 0.2
	K.sym(function(sx)
		b:P("FifthBracket", "Block", { 0.4, 0.7, 1.6 }, { sx * 1.2, yFrameT + 0.5, zFifth }, "#1e1f24")
		b:P("FifthRamp", "Wedge", { 0.9, 0.35, 1.4 }, { sx * 0.95, yFrameT + 1.05, zFifth + 2.0 }, "#26272c", nil, { 0, 180, 0 })
	end)
	b:cylY("FifthWheel", 0.3, 3.4, { 0, yFrameT + 1.0, zFifth }, "#26272c", "Metal")
	b:P("FifthSlot", "Block", { 0.5, 0.06, 1.8 }, { 0, yFrameT + 1.17, zFifth + 0.9 }, "#0c0c0e")
	b:P("FifthSlotV", "Wedge", { 1.6, 0.06, 1.0 }, { 0, yFrameT + 1.16, zFifth + 1.35 }, "#0c0c0e", nil, { 0, 180, 0 })
	b:P("FifthHandle", "Block", { 0.12, 0.12, 0.8 }, { 1.85, yFrameT + 0.95, zFifth - 0.2 }, C.amber)
	-- glad hands / air lines coiling from the back of the cab
	K.sym(function(sx)
		b:cylZ("AirLine", 1.8, 0.16, { sx * 0.4, yFrameT + 2.2, zSleeperBack + 0.95 }, sx < 0 and "#2060d0" or "#d02020")
	end)
	b:P("LineHanger", "Block", { 1.4, 0.15, 0.15 }, { 0, yFrameT + 2.7, zSleeperBack + 0.15 }, C.chrome, "Metal")

	-- ===== rear: quarter fenders, mud flaps, lights =====
	K.sym(function(sx)
		for _, z in ipairs({ zDrive1, zDrive2 }) do
			K.archLip(b, { x = sx * trackR, y = r, z = z, R = r + 0.25, width = 2 * ww + 0.4, thick = 0.14, from = -62, to = 62, segments = 7, color = p.fender or "#1b1c20", mat = "SmoothPlastic", name = "QuarterFender" })
		end
		b:P("MudFlap", "Block", { 2.3, 2.2, 0.08 }, { sx * trackR, 1.6, zDrive2 + r + 0.55 }, "#141418")
		b:P("FlapBar", "Block", { 2.4, 0.22, 0.22 }, { sx * trackR, 2.8, zDrive2 + r + 0.55 }, C.chrome, "Metal")
		b:P("FlapHanger", "Block", { 0.2, 0.2, 1.0 }, { sx * (railX + 0.3), 2.75, zDrive2 + r + 0.15 }, C.chrome, "Metal")
		b:P("FlapHangerX", "Block", { trackR - railX + 0.6, 0.2, 0.2 }, { sx * (railX + trackR) / 2, 2.8, zDrive2 + r + 0.55 }, C.chrome, "Metal")
		K.lamp(b, { name = "Taillight", x = sx * 1.05, y = 2.35, z = frameZ1 + 0.06, w = 0.55, h = 0.35, dir = 1 })
	end)
	b:P("RearCross", "Block", { 3.2, 0.6, 0.12 }, { 0, 2.35, frameZ1 }, "#1e1f24")
	K.plate(b, 1.6, frameZ1 - 0.02, 1, 1.4)

	-- ===== front fenders with arches =====
	K.lowerBody(b, { w = fenderW, yBottom = yFenderB, yTop = yFenderT, zFront = zNose + 0.1, zRear = zCowl + 0.2, color = col, arches = { { z = zSteer, y = r, R = R } }, slices = 12 })
	K.sym(function(sx)
		K.archLip(b, { x = sx * (fenderW / 2 - 0.1), y = r, z = zSteer, R = R, color = accent, mat = "Metal", width = 0.25, thick = 0.14, segments = 11 })
		-- rounded outer top edge of the fender
		b:cylZ("FenderEdge", zCowl - zNose - 0.3, 0.5, { sx * (fenderW / 2 - 0.25), yFenderT, (zNose + zCowl) / 2 + 0.05 }, col)
		b:P("FenderTop", "Block", { fenderW / 2 - hoodW / 2 - 0.2, 0.25, zCowl - zNose - 0.3 }, { sx * (hoodW / 2 + (fenderW / 2 - hoodW / 2 - 0.25) / 2), yFenderT + 0.12, (zNose + zCowl) / 2 + 0.05 }, col)
		-- front fender cheek rounding
		b:cylY("FenderNose", yFenderT - yFenderB, 0.6, { sx * (fenderW / 2 - 0.3), (yFenderB + yFenderT) / 2, zNose + 0.1 }, col)
		-- step behind the front wheel
		b:P("FenderStepFace", "Block", { 1.2, 0.12, 0.7 }, { sx * (fenderW / 2 - 0.55), yFenderB + 0.6, zCowl + 0.0 }, C.steel, "DiamondPlate")
	end)
	-- ===== hood (narrow, tall) =====
	b:roundTopZ("Hood", { hoodW, yHoodT - yHoodB, zCowl - zNose }, { 0, (yHoodT + yHoodB) / 2, (zNose + zCowl) / 2 }, 0.65, col)
	b:cylX("HoodNose", hoodW - 1.3, 0.6, { 0, yHoodT - 0.3, zNose + 0.05 }, col)
	b:P("HoodStripe", "Block", { 0.5, 0.04, zCowl - zNose - 0.5 }, { 0, yHoodT + 0.01, (zNose + zCowl) / 2 + 0.2 }, accent, accent == C.chrome and "Metal" or "SmoothPlastic")
	K.sym(function(sx)
		-- side vents / louvres on the hood
		for i = 0, 3 do
			b:P("HoodVent", "Block", { 0.06, 0.16, 1.6 }, { sx * (hoodW / 2 + 0.02), 5.4 + i * 0.32, -9.0 }, C.black)
		end
		b:P("HoodChrome", "Block", { 0.06, 0.12, zCowl - zNose - 0.6 }, { sx * (hoodW / 2 + 0.03), 4.95, (zNose + zCowl) / 2 + 0.2 }, C.chrome, "Metal")
		-- hood hinge / cowl grab
		b:P("HoodLatch", "Block", { 0.12, 0.4, 0.2 }, { sx * (hoodW / 2 + 0.05), 6.1, zNose + 0.4 }, C.chrome, "Metal")
	end)
	-- ===== grille =====
	local gW, gY0, gY1 = 4.3, 2.75, 6.75
	local zG = zNose - 0.08
	b:P("GrilleBack", "Block", { gW - 0.3, gY1 - gY0 - 0.3, 0.1 }, { 0, (gY0 + gY1) / 2, zG + 0.06 }, "#18191d")
	for i = -7, 7 do
		b:P("GrilleBar", "Block", { 0.1, gY1 - gY0 - 0.35, 0.14 }, { i * 0.26, (gY0 + gY1) / 2, zG }, C.chrome, "Metal")
	end
	b:P("GrilleTop", "Block", { gW, 0.3, 0.3 }, { 0, gY1, zG - 0.04 }, C.chrome, "Metal")
	b:P("GrilleBottom", "Block", { gW, 0.3, 0.3 }, { 0, gY0, zG - 0.04 }, C.chrome, "Metal")
	K.sym(function(sx)
		b:P("GrilleSide", "Block", { 0.3, gY1 - gY0 + 0.3, 0.3 }, { sx * gW / 2, (gY0 + gY1) / 2, zG - 0.04 }, C.chrome, "Metal")
	end)
	b:P("Badge", "Cylinder", { 0.1, 0.7, 0.7 }, { 0, gY1 + 0.0, zG - 0.22 }, accent, "Metal", { 0, 90, 0 })
	b:P("HoodOrnament", "Wedge", { 0.15, 0.4, 0.7 }, { 0, yHoodT + 0.2, zNose + 0.5 }, C.chrome, "Metal")
	-- headlights: twin round lamps on chrome pods on each fender front
	K.sym(function(sx)
		b:P("LampPod", "Block", { 1.7, 0.95, 0.3 }, { sx * 3.15, 3.65, zNose - 0.05 }, C.chrome, "Metal")
		K.roundLamp(b, { name = "Headlight", x = sx * 2.75, y = 3.65, z = zNose - 0.22, d = 0.62 })
		K.roundLamp(b, { name = "Headlight", x = sx * 3.55, y = 3.65, z = zNose - 0.22, d = 0.62 })
		b:P("Indicator", "Block", { 0.5, 0.2, 0.08 }, { sx * 3.4, 4.3, zNose - 0.06 }, C.amber, "Neon")
		b:P("FenderMarker", "Block", { 0.08, 0.2, 0.5 }, { sx * (fenderW / 2 + 0.02), 4.2, zNose + 0.6 }, C.amber, "Neon")
	end)
	-- ===== bumper =====
	b:roundBoxX("Bumper", { 8.4, 1.25, 0.7 }, { 0, 2.0, zBumper }, 0.3, C.chrome, "Metal")
	K.sym(function(sx)
		b:P("BumperWrap", "Block", { 0.5, 1.15, 1.0 }, { sx * 4.05, 2.0, zBumper + 0.55 }, C.chrome, "Metal", { 0, sx * -25, 0 })
		b:P("TowHook", "Block", { 0.3, 0.3, 0.3 }, { sx * 1.3, 1.25, zBumper - 0.2 }, "#d8a400")
	end)
	b:P("BumperStep", "Block", { 2.4, 0.08, 0.5 }, { 0, 2.65, zBumper }, C.steel, "DiamondPlate")
	K.plate(b, 1.95, zBumper - 0.37, -1, 1.5)

	-- ===== air cleaners (round chrome canisters on the fenders, at the cowl) =====
	K.sym(function(sx)
		local x, z = sx * 3.35, zCowl - 0.75
		b:cylY("AirCleaner", 2.4, 1.3, { x, yFenderT + 0.25 + 1.2, z }, C.chrome, "Metal")
		b:cylY("AirCleanerBand", 0.12, 1.36, { x, yFenderT + 0.25 + 0.5, z }, "#b8bdc4", "Metal")
		b:cylY("AirCleanerBand", 0.12, 1.36, { x, yFenderT + 0.25 + 1.9, z }, "#b8bdc4", "Metal")
		b:cylY("AirCleanerCap", 0.2, 1.1, { x, yFenderT + 0.25 + 2.5, z }, C.chrome, "Metal")
		b:P("AirCleanerDuct", "Block", { 0.5, 0.5, 0.6 }, { sx * (hoodW / 2 + 0.25), yFenderT + 1.3, z }, "#2a2b30")
	end)

	-- ===== cab =====
	local cabL = zCabBack - zCowl
	b:roundTopZ("Cab", { cabW, yBelt - yCabB, cabL }, { 0, (yBelt + yCabB) / 2, (zCowl + zCabBack) / 2 }, 0.2, col)
	b:P("Cowl", "Block", { cabW - 0.4, 0.45, 0.9 }, { 0, yBelt + 0.0, zWsBase + 0.25 }, col)
	-- sleeper box (taller, rounded top edges)
	local slL = zSleeperBack - zCabBack
	b:roundTopZ("Sleeper", { cabW, ySleeperTop - yCabB, slL }, { 0, (ySleeperTop + yCabB) / 2, (zCabBack + zSleeperBack) / 2 }, 0.55, col)
	b:cylX("SleeperBackTop", cabW - 1.1, 0.6, { 0, ySleeperTop - 0.3, zSleeperBack - 0.25 }, col)
	-- roof
	local zRoof0 = zWsTop
	b:roundTopZ("Roof", { cabW, 0.35, zCabBack - zRoof0 + 0.1 }, { 0, yRoof + 0.17, (zRoof0 + zCabBack) / 2 }, 0.2, col)
	-- roof fairing from cab roof up to the sleeper top
	local fairL = zCabBack - zRoof0 - 0.5
	b:P("Fairing", "Wedge", { cabW - 0.3, ySleeperTop - yRoof - 0.3, fairL }, { 0, (yRoof + 0.3 + ySleeperTop) / 2, zCabBack - fairL / 2 + 0.05 }, col)
	b:P("FairingTrim", "Wedge", { cabW - 0.1, 0.12, 0.6 }, { 0, yRoof + 0.36, zCabBack - fairL - 0.0 }, dark)
	-- sun visor over the windshield
	b:P("Visor", "Block", { cabW - 0.2, 0.12, 1.05 }, { 0, yRoof + 0.08, zWsTop - 0.5 }, accent == C.chrome and col or accent, nil, { 10, 0, 0 })
	b:P("VisorLip", "Block", { cabW - 0.2, 0.25, 0.08 }, { 0, yRoof - 0.07, zWsTop - 1.02 }, dark)
	-- amber roof marker lights (cab roof front edge)
	for i = -2, 2 do
		b:P("RoofMarker", "Block", { 0.4, 0.22, 0.28 }, { i * 0.9, yRoof + 0.44, zWsTop + 0.2 }, C.amber, "Neon")
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, xx in ipairs({ 1.2, 2.8 }) do
			b:P("SleeperMarker", "Block", { 0.35, 0.18, 0.12 }, { sx * xx, ySleeperTop - 0.35, zCabBack + 0.05 }, C.amber, "Neon")
		end
	end
	-- air horns on the roof
	K.sym(function(sx)
		b:cylZ("Horn", 1.4, 0.22, { sx * 3.0, yRoof + 0.5, zWsTop + 1.5 }, C.chrome, "Metal")
		b:cylZ("HornBell", 0.25, 0.42, { sx * 3.0, yRoof + 0.5, zWsTop + 0.75 }, C.chrome, "Metal")
	end)
	-- ===== glass =====
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local yMid = (yRoof + yBelt) / 2
	K.sym(function(sx)
		K.glass(b, "Windshield", { cabW / 2 - 0.35, wsLen, 0.1 }, { sx * (cabW / 4 - 0.05), yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	end)
	b:P("WsDivider", "Block", { 0.16, wsLen, 0.14 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, C.black, nil, { wsAng, 0, 0 })
	b:P("WsHeader", "Block", { cabW - 0.2, 0.22, 0.25 }, { 0, yRoof + 0.02, zWsTop }, col)
	-- wipers
	K.sym(function(sx)
		b:P("Wiper", "Block", { 1.6, 0.06, 0.06 }, { sx * 1.0, yBelt + 0.15, zWsBase - 0.1 }, C.black, nil, { 0, 0, sx * 18 })
	end)
	local doorZ0, doorZ1 = zWsBase + 0.25, zCabBack - 0.3
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		K.glass(b, "DoorGlass", { 0.1, hG - 0.1, doorZ1 - zWsTop - 0.3 }, { x, yMid, (zWsTop + 0.3 + doorZ1) / 2 })
		K.glass(b, "DoorGlassF", { 0.1, hG - 0.1, zWsTop - zWsBase + 0.3 }, { x, yMid, zWsBase + (zWsTop - zWsBase + 0.3) / 2 }, nil, nil, "Wedge")
		b:P("APillar", "Block", { 0.28, wsLen, 0.32 }, { x, yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.28, hG, 0.5 }, { x, yMid, zCabBack - 0.15 }, col)
		b:P("WindowFrame", "Block", { 0.08, 0.1, doorZ1 - zWsBase }, { x + sx * 0.02, yBelt + 0.04, (zWsBase + doorZ1) / 2 }, C.chrome, "Metal")
		-- sleeper bunk window
		K.glass(b, "BunkWindow", { 0.1, 0.9, 1.4 }, { sx * (cabW / 2 + 0.01), 8.3, zCabBack + 1.6 })
		b:P("BunkWindowFrame", "Block", { 0.06, 1.1, 1.6 }, { sx * (cabW / 2 - 0.01), 8.3, zCabBack + 1.6 }, C.black)
		-- door seams, handle, sleeper luggage door
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorSeamF", "Block", { 0.04, yBelt - yCabB - 0.2, 0.05 }, { xs, (yBelt + yCabB) / 2, doorZ0 }, C.black)
		b:P("DoorSeamR", "Block", { 0.04, yRoof - yCabB - 0.2, 0.05 }, { xs, (yRoof + yCabB) / 2, doorZ1 + 0.05 }, C.black)
		K.handle(b, xs, 6.9, doorZ1 - 0.5, sx)
		b:P("LuggageDoor", "Block", { 0.04, 1.5, 1.8 }, { xs, 5.0, zCabBack + 2.1 }, dark)
		b:P("LuggageHandle", "Block", { 0.06, 0.1, 0.4 }, { xs + sx * 0.03, 5.5, zCabBack + 2.1 }, C.chrome, "Metal")
		-- accent stripe along cab + sleeper
		b:P("CabStripe", "Block", { 0.05, 0.3, zSleeperBack - zCowl - 0.2 }, { xs, 5.6, (zCowl + zSleeperBack) / 2 }, accent == C.chrome and dark or accent)
		b:P("Sill", "Block", { 0.12, 0.3, zSleeperBack - zCowl }, { xs, yCabB + 0.15, (zCowl + zSleeperBack) / 2 }, C.chrome, "Metal")
		-- grab handles beside the door
		b:cylY("GrabHandle", 2.2, 0.12, { sx * (cabW / 2 + 0.18), 6.1, doorZ0 - 0.25 }, C.chrome, "Metal")
		b:cylY("GrabHandle", 2.2, 0.12, { sx * (cabW / 2 + 0.18), 6.1, doorZ1 + 0.3 }, C.chrome, "Metal")
		for _, gy in ipairs({ 5.0, 7.2 }) do
			b:P("GrabMount", "Block", { 0.2, 0.08, 0.08 }, { sx * (cabW / 2 + 0.09), gy, doorZ0 - 0.25 }, C.chrome, "Metal")
			b:P("GrabMount", "Block", { 0.2, 0.08, 0.08 }, { sx * (cabW / 2 + 0.09), gy, doorZ1 + 0.3 }, C.chrome, "Metal")
		end
		-- west-coast mirrors on chrome arms
		local mx = sx * (cabW / 2 + 0.95)
		b:P("MirrorArm", "Block", { 1.1, 0.1, 0.1 }, { sx * (cabW / 2 + 0.45), 8.9, zWsBase + 0.3 }, C.chrome, "Metal")
		b:P("MirrorArm", "Block", { 1.1, 0.1, 0.1 }, { sx * (cabW / 2 + 0.45), 6.9, zWsBase + 0.3 }, C.chrome, "Metal")
		b:P("Mirror", "Block", { 0.35, 1.9, 0.75 }, { mx, 7.9, zWsBase + 0.3 }, C.chrome, "Metal")
		b:P("MirrorGlass", "Block", { 0.28, 1.75, 0.04 }, { mx, 7.9, zWsBase + 0.69 }, "#9fb4c8", "Glass")
		b:P("SpotMirror", "Ball", { 0.5, 0.5, 0.25 }, { mx, 6.55, zWsBase + 0.3 }, C.chrome, "Metal")
	end)

	-- ===== saddle fuel tanks, steps, battery box =====
	local tankD, tankL = 1.9, 4.0
	local zTank = zDrive1 - r - 0.35 - tankL / 2
	K.sym(function(sx)
		local tx = sx * (W / 2 - tankD / 2 - 0.12)
		b:cylZ("FuelTank", tankL, tankD, { tx, 2.55, zTank }, C.chrome, "Metal")
		b:cylZ("FuelTankEnd", 0.12, tankD - 0.25, { tx, 2.55, zTank - tankL / 2 - 0.04 }, "#b8bdc4", "Metal")
		b:cylZ("FuelTankEnd", 0.12, tankD - 0.25, { tx, 2.55, zTank + tankL / 2 + 0.04 }, "#b8bdc4", "Metal")
		for _, dz in ipairs({ -1.3, 1.3 }) do
			b:cylZ("TankStrap", 0.18, tankD + 0.05, { tx, 2.55, zTank + dz }, "#222328", "SmoothPlastic")
		end
		b:cylY("FuelCap", 0.15, 0.4, { tx, 2.55 + tankD / 2, zTank - 0.5 }, "#b8bdc4", "Metal")
		b:P("TankBracket", "Block", { math.abs(tx) - railX, 0.3, 0.3 }, { sx * (railX + math.abs(tx)) / 2, 2.4, zTank }, "#1e1f24")
		-- door steps (two treads + chrome box) between the front wheel and the tank
		local zs0, zs1 = zSteer + R + 0.15, zTank - tankL / 2 - 0.15
		local sz = (zs0 + zs1) / 2
		b:P("StepBox", "Block", { 1.15, 2.2, zs1 - zs0 }, { sx * (W / 2 - 0.75), 2.35, sz }, C.chrome, "Metal")
		b:P("StepTread", "Block", { 1.2, 0.1, zs1 - zs0 - 0.1 }, { sx * (W / 2 - 0.72), 1.3, sz }, C.steel, "DiamondPlate")
		b:P("StepTread", "Block", { 1.2, 0.1, zs1 - zs0 - 0.1 }, { sx * (W / 2 - 0.72), 2.4, sz }, C.steel, "DiamondPlate")
		b:P("StepTread", "Block", { 1.2, 0.1, zs1 - zs0 - 0.1 }, { sx * (W / 2 - 0.72), 3.5, sz }, C.steel, "DiamondPlate")
		b:P("StepRecess", "Block", { 0.9, 0.85, zs1 - zs0 - 0.2 }, { sx * (W / 2 - 0.72), 1.85, sz }, "#1a1a1e")
		b:P("StepRecess", "Block", { 0.9, 0.85, zs1 - zs0 - 0.2 }, { sx * (W / 2 - 0.72), 2.95, sz }, "#1a1a1e")
	end)

	-- ===== exhaust stacks behind the sleeper =====
	K.sym(function(sx)
		local x, z = sx * 3.3, zSleeperBack + 0.55
		local yTop = 13.0
		b:cylY("Stack", yTop - 3.0, 0.55, { x, (yTop + 3.0) / 2, z }, C.chrome, "Metal")
		b:cylY("HeatShield", 3.2, 0.7, { x, 7.6, z }, "#c8ccd2", "Metal")
		for i = 0, 3 do
			b:cylY("ShieldSlot", 0.08, 0.72, { x, 6.4 + i * 0.8, z }, "#555a62", "Metal")
		end
		b:P("StackTip", "Wedge", { 0.56, 0.6, 0.56 }, { x, yTop + 0.3, z }, C.chrome, "Metal", { 0, 180, 0 })
		b:P("StackClamp", "Block", { 0.9, 0.15, 0.15 }, { sx * 3.6, 9.5, zSleeperBack + 0.25 }, C.chrome, "Metal")
		b:P("StackClamp", "Block", { 0.9, 0.15, 0.15 }, { sx * 3.6, 5.2, zSleeperBack + 0.25 }, C.chrome, "Metal")
		b:P("StackElbow", "Block", { 0.55, 0.55, 0.9 }, { x, 3.0, z - 0.2 }, C.chrome, "Metal")
		-- back of sleeper: tool box / cat walk step
	end)
	b:P("SleeperBackPanel", "Block", { cabW - 0.6, ySleeperTop - yCabB - 0.8, 0.05 }, { 0, (ySleeperTop + yCabB) / 2 - 0.3, zSleeperBack + 0.02 }, dark)
	b:P("CatwalkStep", "Block", { 2.6, 0.1, 0.9 }, { 0, yFrameT + 0.6, zSleeperBack + 0.5 }, C.steel, "DiamondPlate")

	-- ===== interior =====
	local yFloor = 5.4
	K.dash(b, cabW - 0.6, yBelt + 0.2, zWsBase + 0.8)
	K.seat(b, -1.7, yFloor, -0.4, nil, 1.2)
	K.seat(b, 1.7, yFloor, -0.4, nil, 1.2)
	K.steering(b, -1.7, yBelt + 0.3, zWsBase + 1.75, 1.25)
	b:P("CabFloor", "Block", { cabW - 0.4, 0.1, cabL - 0.4 }, { 0, yFloor, (zCowl + zCabBack) / 2 }, C.interior, nil, nil, nil, "interior")
	b:P("BunkCurtain", "Block", { cabW - 0.5, yRoof - yFloor, 0.08 }, { 0, (yRoof + yFloor) / 2, zCabBack + 0.2 }, "#3e3f48", "Fabric", nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = trackF, axles = { zSteer, zDrive1, zDrive2 }, length = 23.7, width = W, height = 13.3 }) })
end

G.samples = {
	{ id = "truck_semi", color = "#b3122a" },
	{ id = "truck_semi_midnight", color = "#1b2a4a", accent = "#d9a425" },
}

return G
