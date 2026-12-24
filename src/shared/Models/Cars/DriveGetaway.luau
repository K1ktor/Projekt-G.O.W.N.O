--!nonstrict
-- "Getaway Truck" (drivable, garage) — armoured heist semi: conventional day-cab tractor with a bull bar,
-- armour plates and cyan neon, pulling an armoured "heist cage" flatbed trailer.
-- G.build(p)        -> tractor only (VehicleService physics SPECS "pickup": WheelR 1.6, W 1.2, Base 10).
-- G.buildTrailer(p) -> trailer, centred at z = 0, ground y = 0 (one physical axle at meta.wheelZ).
-- Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Getaway Truck", category = "garage" }

local DEF_COLOR, DEF_ACCENT = "#464650", "#00e8ff"
local R_W, W_W, WX = 1.6, 1.2, 3.3 -- wheel radius / width / centre x (tractor and trailer)
local HITCH_Y, HITCH_Z = 4.1, 3.2 -- fifth-wheel top = kingpin point (tractor space)
local TRAILER_LEN = 17

local STEEL = "#2a2d34" -- dark armour steel
local GUN = "#6a717d" -- gunmetal trim
local RIM = "#4b515c"

-- one super-single truck wheel (+ cyan glow ring that spins with it)
local function wheel(b, x, z, sx, accent, rim)
	K.wheel(b, { x = x, z = z, r = R_W, w = W_W, side = sx, style = "truck", rim = rim or RIM, hub = accent })
	local face = x + sx * W_W / 2
	b:cylX("RimGlow", 0.06, 2.12, { face + sx * 0.04, R_W, z }, accent, "Neon", "wheel")
end

----------------------------------------------------------------------------------------------- tractor
function G.build(p)
	p = p or {}
	local col = p.color or DEF_COLOR
	local acc = p.accent or DEF_ACCENT
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.72)
	local plate = K.shade(col, 0.84) -- armour plates
	local rivet = K.shade(col, 1.35)
	-- ===== manifest =====
	local r = R_W
	local zF, zR, zRd = -5, 5, 1.4 -- steer, drive (physical), front drive (decorative tandem)
	local W = 7.8 -- fender width = tyre outer faces
	local zNose = -9.05 -- body front face
	local zBumper = -9.45
	local yFenB, yFenT = 2.5, 4.5
	local Rf = 2.25 -- arch radius (>= r + 0.6)
	local hoodW, yHoodB, yHoodT = 5.2, 4.4, 6.15
	local zCowl, zBack = -4.4, -0.6
	local cabW, gW = 7.2, 6.9 -- lower cab width, glasshouse width
	local yCabB, yBelt, yRoof = 3.5, 6.3, 8.55 -- cab bottom, beltline, roof underside
	local yRoofT = 8.98
	local zWsBase, zWsTop = -4.25, -3.6
	local railX, yRailB, yRailT = 2.35, 1.0, 2.25
	local zFrameEnd = 8.15
	local seatX, seatY, seatZ = -1.6, 4.3, -1.9

	-- ===== wheels: steer + tandem drive (front drive axle is decorative) =====
	for _, z in ipairs({ zF, zRd, zR }) do
		K.sym(function(sx)
			wheel(b, sx * WX, z, sx, acc, p.rim)
		end)
	end
	-- hub carriers / diff (static, hidden behind the tyres)
	for _, z in ipairs({ zRd, zR }) do
		b:P("Diff", "Ball", { 1.2, 1.0, 1.0 }, { 0, r - 0.05, z }, "#24262b")
		b:cylX("AxleTube", 4.2, 0.42, { 0, r, z }, "#1d1e22")
	end

	-- ===== frame, rear deck, fifth wheel =====
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.42, yRailT - yRailB, zFrameEnd + 8.8 }, { sx * railX, (yRailB + yRailT) / 2, (zFrameEnd - 8.8) / 2 }, "#1b1c21")
		b:P("RailBolts", "Block", { 0.04, 0.08, zFrameEnd - 0.2 }, { sx * (railX + 0.2), yRailT - 0.25, zFrameEnd / 2 + 0.1 }, GUN, "Metal")
	end)
	b:P("RearDeck", "Block", { 2 * railX + 0.4, 0.16, zFrameEnd - zBack + 0.1 }, { 0, yRailT + 0.08, (zBack + zFrameEnd) / 2 }, "#5a5e66", "DiamondPlate")
	local fwTop = HITCH_Y - 0.02
	K.sym(function(sx)
		b:P("FifthBracket", "Block", { 0.45, fwTop - 0.33 - yRailT - 0.1, 1.8 }, { sx * 1.25, (yRailT + 0.1 + fwTop - 0.33) / 2, HITCH_Z }, "#1e1f24")
		b:P("FifthRamp", "Wedge", { 0.9, 0.4, 1.5 }, { sx * 1.0, fwTop - 0.45, HITCH_Z + 2.0 }, "#26272c", nil, { 0, 180, 0 })
		b:P("FifthPivot", "Block", { 0.3, 0.5, 0.5 }, { sx * 1.65, fwTop - 0.45, HITCH_Z }, "#1e1f24")
	end)
	b:cylY("FifthWheel", 0.33, 3.4, { 0, fwTop - 0.165, HITCH_Z }, "#25262b", "Metal")
	b:P("FifthSlot", "Block", { 0.5, 0.06, 1.75 }, { 0, fwTop + 0.01, HITCH_Z + 0.9 }, "#0b0b0d")
	b:P("FifthSlotV", "Wedge", { 1.6, 0.06, 1.0 }, { 0, fwTop + 0.0, HITCH_Z + 1.3 }, "#0b0b0d", nil, { 0, 180, 0 })
	b:P("FifthHandle", "Block", { 0.9, 0.12, 0.12 }, { 1.95, fwTop - 0.3, HITCH_Z - 0.4 }, C.amber)
	b:cylY("FifthGrease", 0.2, 0.5, { -1.2, fwTop + 0.05, HITCH_Z - 0.9 }, acc, "Neon")
	-- air lines (glad hands) hanging from the back of the cab
	b:P("LineHanger", "Block", { 1.6, 0.15, 0.6 }, { 0, 7.0, zBack + 0.3 }, GUN, "Metal")
	K.sym(function(sx)
		b:cylZ("AirLine", 1.6, 0.16, { sx * 0.45, 6.4, zBack + 1.0 }, sx < 0 and "#2a6ee0" or "#e02a2a")
		b:cylZ("AirLine", 1.4, 0.16, { sx * 0.45, 5.6, zBack + 1.2 }, sx < 0 and "#2a6ee0" or "#e02a2a")
		b:P("GladHand", "Block", { 0.3, 0.2, 0.3 }, { sx * 0.45, 5.6, zBack + 1.95 }, GUN, "Metal")
	end)
	b:P("Catwalk", "Block", { 2.8, 0.1, 1.2 }, { 0, yRailT + 0.6, zBack + 0.75 }, C.steel, "DiamondPlate")

	-- ===== rear: quarter fenders, mud flaps, light bar =====
	K.sym(function(sx)
		for _, z in ipairs({ zRd, zR }) do
			K.archLip(b, { x = sx * WX, y = r, z = z, R = r + 0.65, width = W_W + 0.45, thick = 0.14, from = -64, to = 64, segments = 8, color = STEEL, name = "QuarterFender" })
			K.archLip(b, { x = sx * (WX + W_W / 2 + 0.2), y = r, z = z, R = r + 0.79, width = 0.1, thick = 0.08, from = -60, to = 60, segments = 8, color = acc, mat = "Neon", name = "FenderGlow" })
		end
		local zf = zR + r + 0.55
		b:P("MudFlap", "Block", { 1.5, 2.3, 0.08 }, { sx * WX, 1.65, zf }, "#141418")
		b:P("FlapPlate", "Block", { 1.3, 0.35, 0.04 }, { sx * WX, 2.35, zf + 0.06 }, GUN, "Metal")
		b:P("FlapBar", "Block", { 1.7, 0.2, 0.2 }, { sx * WX, 2.85, zf }, STEEL, "Metal")
		b:P("FlapHanger", "Block", { WX - railX + 0.2, 0.2, 0.2 }, { sx * (WX + railX) / 2, 2.85, zf }, STEEL, "Metal")
		b:P("FlapStay", "Block", { 0.2, 0.2, zFrameEnd - zf }, { sx * (railX + 0.1), 2.1, (zf + zFrameEnd) / 2 }, STEEL, "Metal")
		K.lamp(b, { name = "Taillight", x = sx * 1.55, y = 1.75, z = zFrameEnd + 0.08, w = 0.75, h = 0.38, dir = 1 })
		b:P("Reverse", "Block", { 0.35, 0.3, 0.1 }, { sx * 0.75, 1.75, zFrameEnd + 0.12 }, C.reverse, "Neon")
		b:P("RearTape", "Block", { 0.5, 0.18, 0.04 }, { sx * 2.1, 1.25, zFrameEnd + 0.1 }, "#e8e8e8")
		b:P("RearTapeR", "Block", { 0.5, 0.18, 0.04 }, { sx * 1.55, 1.25, zFrameEnd + 0.1 }, "#d02030")
	end)
	b:P("RearCross", "Block", { 2 * railX + 0.5, 1.4, 0.14 }, { 0, 1.7, zFrameEnd + 0.02 }, "#1b1c21")
	K.plate(b, 1.15, zFrameEnd + 0.08, 1, 1.2)

	-- ===== front fenders (with arches), hood, grille =====
	K.lowerBody(b, { w = W, yBottom = yFenB, yTop = yFenT, zFront = zNose, zRear = -2.4, color = col, arches = { { z = zF, y = r, R = Rf } }, slices = 12, name = "Fender" })
	K.sym(function(sx)
		K.archLip(b, { x = sx * (W / 2 - 0.12), y = r, z = zF, R = Rf, color = STEEL, width = 0.3, thick = 0.18, segments = 12, from = -80, to = 80, name = "FenderFlare" })
		b:cylZ("FenderEdge", -2.4 - zNose - 0.3, 0.5, { sx * (W / 2 - 0.25), yFenT, (zNose - 2.4) / 2 + 0.15 }, col)
		b:P("FenderTop", "Block", { W / 2 - hoodW / 2 - 0.2, 0.25, -2.4 - zNose - 0.3 }, { sx * (hoodW / 2 + (W / 2 - hoodW / 2 - 0.25) / 2), yFenT + 0.12, (zNose - 2.4) / 2 + 0.15 }, col)
		b:cylY("FenderNose", yFenT - yFenB, 0.6, { sx * (W / 2 - 0.3), (yFenB + yFenT) / 2, zNose + 0.25 }, col)
		b:P("FenderGlowLine", "Block", { 0.05, 0.08, 1.6 }, { sx * (W / 2 + 0.01), 4.1, -8.1 }, acc, "Neon")
		b:P("FenderMarker", "Block", { 0.06, 0.2, 0.45 }, { sx * (W / 2 + 0.02), 3.6, zNose + 0.6 }, C.amber, "Neon")
	end)
	-- hood: tall armoured conventional hood with a rolled nose
	local hz0 = zNose + 0.35
	b:roundTopZ("Hood", { hoodW, yHoodT - yHoodB, zCowl - hz0 }, { 0, (yHoodT + yHoodB) / 2, (hz0 + zCowl) / 2 }, 0.5, col)
	b:cylX("HoodNose", hoodW - 1.0, 0.7, { 0, yHoodT - 0.35, hz0 }, col)
	b:P("HoodFace", "Block", { hoodW - 0.3, yHoodT - 0.35 - yHoodB, 0.35 }, { 0, (yHoodT - 0.35 + yHoodB) / 2, zNose + 0.175 }, col)
	b:P("HoodArmour", "Block", { 2.6, 0.12, 3.2 }, { 0, yHoodT + 0.05, -6.5 }, plate)
	b:P("HoodScoop", "Wedge", { 1.6, 0.45, 1.3 }, { 0, yHoodT + 0.32, -6.4 }, STEEL, "Metal")
	b:P("HoodScoopMouth", "Block", { 1.3, 0.3, 0.06 }, { 0, yHoodT + 0.33, -5.74 }, "#0c0c0e")
	K.sym(function(sx)
		for _, dz in ipairs({ -1.35, 1.35 }) do
			b:cylX("HoodRivet", 0.06, 0.14, { sx * 1.2, yHoodT + 0.12, -6.5 + dz }, rivet, "Metal")
		end
		b:P("HoodGlow", "Block", { 0.08, 0.05, 3.6 }, { sx * 1.35, yHoodT + 0.04, -6.5 }, acc, "Neon")
		for i = 0, 2 do
			b:P("HoodVent", "Block", { 0.06, 0.14, 1.4 }, { sx * (hoodW / 2 + 0.02), 5.0 + i * 0.27, -7.4 }, C.black)
		end
		b:P("HoodLatch", "Block", { 0.12, 0.35, 0.2 }, { sx * (hoodW / 2 + 0.05), 5.5, zNose + 0.6 }, GUN, "Metal")
	end)
	-- grille (armoured slats) + badge
	local gX, gY0, gY1 = 2.05, 2.65, 5.55
	local zG = zNose - 0.06
	b:P("GrilleBack", "Block", { 2 * gX - 0.2, gY1 - gY0 - 0.2, 0.08 }, { 0, (gY0 + gY1) / 2, zG + 0.02 }, "#0f1013")
	for i = 0, 8 do
		b:P("GrilleSlat", "Block", { 2 * gX - 0.3, 0.13, 0.16 }, { 0, gY0 + 0.32 + i * 0.32, zG - 0.05 }, GUN, "Metal", { -20, 0, 0 })
	end
	b:P("GrilleBar", "Block", { 0.22, gY1 - gY0, 0.2 }, { 0, (gY0 + gY1) / 2, zG - 0.1 }, STEEL, "Metal")
	b:P("GrilleTop", "Block", { 2 * gX + 0.2, 0.26, 0.26 }, { 0, gY1, zG - 0.06 }, STEEL, "Metal")
	b:P("GrilleBottom", "Block", { 2 * gX + 0.2, 0.26, 0.26 }, { 0, gY0, zG - 0.06 }, STEEL, "Metal")
	b:P("GrilleGlow", "Block", { 2 * gX - 0.4, 0.07, 0.06 }, { 0, gY1 - 0.18, zG - 0.2 }, acc, "Neon")
	K.sym(function(sx)
		b:P("GrilleSide", "Block", { 0.26, gY1 - gY0 + 0.26, 0.26 }, { sx * gX, (gY0 + gY1) / 2, zG - 0.06 }, STEEL, "Metal")
	end)
	b:cylZ("Badge", 0.1, 0.6, { 0, gY1 + 0.03, zG - 0.22 }, acc, "Neon")
	b:cylZ("BadgeRing", 0.08, 0.78, { 0, gY1 + 0.03, zG - 0.18 }, GUN, "Metal")
	-- headlights: LED blocks in the fender fronts with a cyan DRL strip + amber indicator
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 3.0, y = 3.85, z = zNose - 0.06, w = 1.15, h = 0.5, dir = -1 })
		b:P("HeadDRL", "Block", { 1.25, 0.09, 0.08 }, { sx * 3.0, 3.42, zNose - 0.08 }, acc, "Neon")
		b:P("Indicator", "Block", { 0.5, 0.22, 0.08 }, { sx * 3.25, 3.0, zNose - 0.06 }, C.amber, "Neon")
		b:P("LampBrow", "Block", { 1.4, 0.14, 0.3 }, { sx * 3.0, 4.2, zNose - 0.1 }, STEEL, "Metal")
	end)
	-- lower front valance (hides the physics chassis box)
	b:P("Valance", "Block", { 5.2, 1.3, 1.8 }, { 0, 1.85, zNose + 0.9 }, "#1b1c21")
	-- heavy bumper + bull bar
	b:roundBoxX("Bumper", { 8.0, 1.3, 0.8 }, { 0, 1.85, zBumper }, 0.3, STEEL, "Metal")
	b:P("BumperGlow", "Block", { 3.2, 0.08, 0.06 }, { 0, 2.32, zBumper - 0.42 }, acc, "Neon")
	b:P("SkidPlate", "Wedge", { 5.0, 0.35, 0.9 }, { 0, 1.05, zBumper + 0.2 }, "#1b1c21", "Metal", { 0, 180, 0 })
	K.plate(b, 1.75, zBumper - 0.42, -1, 1.4)
	local zBar = zBumper - 0.55
	K.sym(function(sx)
		b:P("TowHook", "Block", { 0.3, 0.3, 0.35 }, { sx * 2.4, 1.35, zBumper - 0.45 }, C.amber)
		for _, bx in ipairs({ 1.5, 3.05 }) do
			b:cylY("BullUpright", 2.9, 0.3, { sx * bx, 2.5 + 1.45, zBar }, "#1f2026", "Metal")
			b:P("BullCap", "Ball", { 0.34, 0.34, 0.34 }, { sx * bx, 5.4, zBar }, "#1f2026", "Metal")
		end
		b:P("BullBrace", "Block", { 0.2, 0.2, 0.7 }, { sx * 3.05, 4.9, zBar + 0.4 }, "#1f2026", "Metal")
		-- aux lamps on the top tube
		b:P("AuxLamp", "Block", { 0.55, 0.42, 0.3 }, { sx * 2.25, 5.72, zBar }, "#1f2026")
		b:P("AuxLens", "Block", { 0.45, 0.32, 0.06 }, { sx * 2.25, 5.72, zBar - 0.16 }, C.head, "Neon")
	end)
	b:cylX("BullTube", 6.1, 0.3, { 0, 5.4, zBar }, "#1f2026", "Metal")
	b:cylX("BullTube", 6.1, 0.3, { 0, 3.7, zBar }, "#1f2026", "Metal")
	b:P("BullGlow", "Block", { 2.6, 0.08, 0.06 }, { 0, 3.7, zBar - 0.16 }, acc, "Neon")

	-- ===== air cleaners on the fenders =====
	K.sym(function(sx)
		local x, z = sx * 3.3, zCowl - 0.65
		b:cylY("AirCleaner", 2.0, 1.05, { x, yFenT + 0.2 + 1.0, z }, GUN, "Metal")
		b:cylY("AirCleanerBand", 0.12, 1.1, { x, yFenT + 0.7, z }, STEEL, "Metal")
		b:cylY("AirCleanerBand", 0.12, 1.1, { x, yFenT + 1.75, z }, acc, "Neon")
		b:cylY("AirCleanerCap", 0.2, 0.85, { x, yFenT + 2.3, z }, STEEL, "Metal")
		b:P("AirCleanerDuct", "Block", { 0.55, 0.45, 0.5 }, { sx * (hoodW / 2 + 0.25), yFenT + 0.9, z }, "#25262b")
	end)

	-- ===== cab =====
	local cabL = zBack - zCowl
	b:P("CabLower", "Block", { cabW, yBelt - yCabB, cabL }, { 0, (yBelt + yCabB) / 2, (zCowl + zBack) / 2 }, col)
	b:P("Cowl", "Block", { gW, 0.18, zWsBase - zCowl + 0.1 }, { 0, yBelt + 0.09, (zCowl + zWsBase) / 2 }, dark)
	b:P("CabBackWall", "Block", { gW, yRoof - yBelt + 0.05, 0.16 }, { 0, (yRoof + yBelt) / 2, zBack - 0.08 }, col)
	K.glass(b, "RearWindow", { 2.6, 1.0, 0.06 }, { 0, 7.55, zBack + 0.02 })
	-- roof + armoured visor + light bar
	local roofZ0 = zWsTop - 0.12
	b:roundTopZ("Roof", { gW + 0.1, yRoofT - yRoof, zBack - roofZ0 + 0.02 }, { 0, (yRoof + yRoofT) / 2, (roofZ0 + zBack) / 2 }, 0.22, col)
	b:P("WsHeader", "Block", { gW, 0.24, 0.3 }, { 0, yRoof + 0.02, zWsTop }, col)
	b:P("Visor", "Block", { gW + 0.2, 0.16, 0.85 }, { 0, yRoof + 0.06, zWsTop - 0.45 }, plate, nil, { 6, 0, 0 })
	b:P("VisorGlow", "Block", { gW - 0.6, 0.08, 0.06 }, { 0, yRoof - 0.02, zWsTop - 0.88 }, acc, "Neon")
	b:P("LightBarBase", "Block", { 5.0, 0.32, 0.55 }, { 0, yRoofT + 0.2, -3.05 }, "#1b1c21")
	b:P("LightBar", "Block", { 4.6, 0.2, 0.06 }, { 0, yRoofT + 0.2, -3.34 }, acc, "Neon")
	K.sym(function(sx)
		b:P("LightBarFoot", "Block", { 0.25, 0.2, 0.4 }, { sx * 2.2, yRoofT + 0.02, -3.05 }, "#1b1c21")
		b:P("LightBarEnd", "Block", { 0.3, 0.26, 0.08 }, { sx * 2.65, yRoofT + 0.2, -3.33 }, C.amber, "Neon")
		b:cylZ("Horn", 1.2, 0.22, { sx * 2.9, yRoofT + 0.15, -1.6 }, GUN, "Metal")
		b:cylZ("HornBell", 0.22, 0.42, { sx * 2.9, yRoofT + 0.15, -2.25 }, GUN, "Metal")
	end)
	-- comms dome + antenna (heist radio)
	b:P("CommsDome", "Ellipsoid", { 1.3, 0.6, 1.3 }, { 1.3, yRoofT + 0.15, -1.25 }, GUN, "SmoothPlastic")
	b:cylY("CommsBase", 0.12, 1.4, { 1.3, yRoofT + 0.02, -1.25 }, "#1b1c21")
	b:cylY("Antenna", 1.8, 0.08, { -1.6, yRoofT + 0.9, -1.0 }, "#1b1c21")
	b:P("AntennaTip", "Ball", { 0.16, 0.16, 0.16 }, { -1.6, yRoofT + 1.82, -1.0 }, acc, "Neon")
	-- windshield
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local yMid = (yRoof + yBelt) / 2
	K.sym(function(sx)
		K.glass(b, "Windshield", { gW / 2 - 0.3, wsLen, 0.1 }, { sx * (gW / 4 - 0.05), yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
		b:P("Wiper", "Block", { 1.6, 0.06, 0.06 }, { sx * 1.0, yBelt + 0.22, zWsBase - 0.08 }, C.black, nil, { 0, 0, sx * 16 })
	end)
	b:P("WsDivider", "Block", { 0.16, wsLen, 0.14 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, C.black, nil, { wsAng, 0, 0 })
	-- sides: door glass, pillars, armour door plates, handles, mirrors, grab handles
	local doorZ0, doorZ1 = zWsBase + 0.05, zBack - 0.35
	K.sym(function(sx)
		local xg = sx * gW / 2
		local xs = sx * (cabW / 2 + 0.01)
		K.glass(b, "DoorGlass", { 0.1, hG - 0.1, doorZ1 - zWsTop - 0.25 }, { xg, yMid, (zWsTop + 0.25 + doorZ1) / 2 })
		K.glass(b, "DoorGlassF", { 0.1, hG - 0.1, zWsTop - zWsBase + 0.25 }, { xg, yMid, zWsBase + (zWsTop - zWsBase + 0.25) / 2 }, nil, nil, "Wedge")
		b:P("APillar", "Block", { 0.26, wsLen, 0.3 }, { xg, yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.26, hG + 0.05, zBack - doorZ1 + 0.05 }, { xg, yMid, (doorZ1 + zBack) / 2 }, col)
		b:P("WindowSill", "Block", { (cabW - gW) / 2 + 0.1, 0.1, cabL }, { sx * (gW / 2 + (cabW - gW) / 4), yBelt + 0.04, (zCowl + zBack) / 2 }, C.black)
		b:P("BeltGlow", "Block", { 0.05, 0.08, cabL - 0.3 }, { xs, yBelt - 0.18, (zCowl + zBack) / 2 }, acc, "Neon")
		-- armour plate on the door with rivets
		local pz0, pz1 = doorZ0 + 0.35, doorZ1 - 0.3
		b:P("DoorArmour", "Block", { 0.08, 1.9, pz1 - pz0 }, { sx * (cabW / 2 + 0.04), 4.85, (pz0 + pz1) / 2 }, plate)
		for _, ry in ipairs({ 4.05, 5.65 }) do
			for _, rz in ipairs({ pz0 + 0.2, pz1 - 0.2 }) do
				b:cylX("Rivet", 0.06, 0.14, { sx * (cabW / 2 + 0.1), ry, rz }, rivet, "Metal")
			end
		end
		b:P("DoorSeamF", "Block", { 0.04, yBelt - yCabB - 0.15, 0.05 }, { xs, (yBelt + yCabB) / 2, doorZ0 }, C.black)
		b:P("DoorSeamR", "Block", { 0.04, yBelt - yCabB - 0.15, 0.05 }, { xs, (yBelt + yCabB) / 2, doorZ1 + 0.02 }, C.black)
		b:P("DoorSeamB", "Block", { 0.04, 0.05, doorZ1 - doorZ0 }, { xs, yCabB + 0.12, (doorZ0 + doorZ1) / 2 }, C.black)
		K.handle(b, sx * (cabW / 2 + 0.08), 5.95, doorZ1 - 0.45, sx)
		b:P("CabSill", "Block", { 0.14, 0.26, cabL }, { sx * (cabW / 2 + 0.02), yCabB + 0.13, (zCowl + zBack) / 2 }, STEEL, "Metal")
		b:cylY("GrabHandle", 1.9, 0.12, { sx * (cabW / 2 + 0.18), 5.0, doorZ0 - 0.2 }, GUN, "Metal")
		for _, gy in ipairs({ 4.15, 5.85 }) do
			b:P("GrabMount", "Block", { 0.2, 0.08, 0.08 }, { sx * (cabW / 2 + 0.09), gy, doorZ0 - 0.2 }, GUN, "Metal")
		end
		-- west-coast mirrors
		local mx = sx * (cabW / 2 + 0.85)
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.4), 7.9, zWsBase + 0.35 }, STEEL, "Metal")
		b:P("MirrorArm", "Block", { 0.95, 0.1, 0.1 }, { sx * (cabW / 2 + 0.4), 6.5, zWsBase + 0.35 }, STEEL, "Metal")
		b:P("Mirror", "Block", { 0.3, 1.6, 0.6 }, { mx, 7.2, zWsBase + 0.35 }, STEEL)
		b:P("MirrorGlass", "Block", { 0.24, 1.45, 0.04 }, { mx, 7.2, zWsBase + 0.67 }, "#9fb4c8", "Glass")
		b:P("MirrorGlow", "Block", { 0.06, 1.45, 0.06 }, { mx + sx * 0.16, 7.2, zWsBase + 0.35 }, acc, "Neon")
	end)

	-- ===== side skirts with steps (cover the chassis between steer and drive wheels) =====
	K.sym(function(sx)
		local z0, z1 = -2.4, -0.75
		local sz = (z0 + z1) / 2
		local xo = sx * (W / 2 - 0.25)
		b:P("SideSkirt", "Block", { 0.3, yCabB - 1.2 + 0.05, z1 - z0 }, { xo, (yCabB + 1.2) / 2, sz }, col)
		b:P("SkirtArmour", "Block", { 0.06, 0.55, z1 - z0 - 0.1 }, { xo + sx * 0.17, 1.5, sz }, plate)
		b:P("SkirtGlow", "Block", { 0.05, 0.07, z1 - z0 - 0.1 }, { xo + sx * 0.17, 1.85, sz }, acc, "Neon")
		for _, ty in ipairs({ 2.2, 3.0 }) do
			b:P("StepRecess", "Block", { 0.24, 0.5, z1 - z0 - 0.35 }, { xo + sx * 0.05, ty + 0.25, sz }, "#111115")
			b:P("StepTread", "Block", { 0.55, 0.08, z1 - z0 - 0.35 }, { xo, ty, sz }, C.steel, "DiamondPlate")
		end
		b:cylX("FuelCap", 0.1, 0.42, { xo + sx * 0.18, 2.9, z1 - 0.15 }, GUN, "Metal")
	end)

	-- ===== exhaust stacks behind the cab =====
	K.sym(function(sx)
		local x, z = sx * 3.2, zBack + 0.38
		local yTop = 10.7
		b:cylY("Stack", yTop - 3.75, 0.48, { x, (yTop + 3.75) / 2, z }, GUN, "Metal")
		b:cylY("HeatShield", 2.6, 0.62, { x, 6.9, z }, "#8a919c", "Metal")
		for i = 0, 1 do
			b:cylY("ShieldSlot", 0.08, 0.64, { x, 6.2 + i * 1.3, z }, "#3d4148", "Metal")
		end
		b:cylY("StackTip", 0.35, 0.56, { x, yTop + 0.1, z }, acc, "Neon")
		b:P("StackClamp", "Block", { 0.2, 0.15, 0.5 }, { x, 8.6, zBack + 0.13 }, STEEL, "Metal")
		b:P("StackClamp", "Block", { 0.2, 0.15, 0.5 }, { x, 5.0, zBack + 0.13 }, STEEL, "Metal")
		b:P("StackElbow", "Block", { 0.5, 0.5, 0.7 }, { x, 3.85, z - 0.1 }, GUN, "Metal")
	end)

	-- ===== interior =====
	local yFloor = 3.7
	local s = 1.1
	local seatBase = seatY + 0.3 - 0.445 * s -- K.seat cushion top = base + 0.445*s = seat top
	b:P("CabFloor", "Block", { gW - 0.3, 0.12, cabL - 0.4 }, { 0, yFloor, (zCowl + zBack) / 2 }, C.interior, nil, nil, nil, "interior")
	K.dash(b, gW - 0.4, yBelt + 0.25, zWsBase + 0.75)
	b:P("DashScreen", "Block", { 0.9, 0.45, 0.06 }, { 0.4, yBelt + 0.55, zWsBase + 1.2 }, acc, "Neon", { -20, 0, 0 }, nil, "interior")
	for _, sx in ipairs({ seatX, -seatX }) do
		b:P("SeatBase", "Block", { 1.2, seatBase - yFloor, 1.2 }, { sx, (seatBase + yFloor) / 2, seatZ }, "#1b1c21", nil, nil, nil, "interior")
		K.seat(b, sx, seatBase, seatZ, "#33353d", s)
	end
	K.steering(b, seatX, yBelt + 0.15, seatZ - 1.5, 1.05)
	b:P("Shifter", "Block", { 0.15, 0.8, 0.15 }, { -0.2, yFloor + 0.4, seatZ - 0.6 }, C.black, nil, { -15, 0, 0 }, nil, "interior")

	local meta = {
		wheelR = r,
		wheelX = WX,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = {},
		cargoSlots = {},
		hitchY = HITCH_Y,
		hitchZ = HITCH_Z,
	}
	return b:spec(p.id, G.info.name, { meta = meta, dims = K.dims({ r = r, w = W_W, track = WX, axles = { zF, zRd, zR }, length = 19.6, width = W, height = 11.0 }) })
end

----------------------------------------------------------------------------------------------- trailer
-- Armoured heist-cage flatbed. Centred at z = 0, ground y = 0, front -Z.
function G.buildTrailer(p)
	p = p or {}
	local col = p.color or DEF_COLOR
	local acc = p.accent or DEF_ACCENT
	local b = K.new()
	local C = K.C
	local plate = K.shade(col, 0.84)
	local rivet = K.shade(col, 1.35)
	-- ===== manifest =====
	local L = TRAILER_LEN
	local hl = L / 2
	local deckW, deckH, deckY = 7.6, 0.5, HITCH_Y + 0.25 -- deck centre (bottom = hitch height)
	local deckB, deckT = deckY - deckH / 2, deckY + deckH / 2
	local kingpinZ = -hl + 1.2
	local zAxle, zAxleD = hl - 2.2, hl - 5.7 -- physical axle, decorative front axle of the tandem
	local beamX = 1.15
	local yBeamB = 2.95
	local zBeamF = -3.6 -- full-depth beams start here (gooseneck in front of it)
	local zLeg = -1.4
	local cageX = deckW / 2 - 0.18 -- post centre line
	local yCageT = deckT + 3.75 -- top rail centre
	local yArmT = deckT + 1.3 -- armour wall top
	local zCage0 = -hl + 1.9 -- cage front (behind the gear locker)
	local zCage1 = hl - 0.16

	-- ===== physics deck (the game builds this block itself, same size/material) =====
	b:P("TrailerDeck", "Block", { deckW, deckH, L }, { 0, deckY, 0 }, K.shade(col, 0.7), "DiamondPlate")
	K.sym(function(sx)
		b:P("RubRail", "Block", { 0.14, 0.42, L - 0.02 }, { sx * (deckW / 2 + 0.05), deckY - 0.02, 0 }, "#1b1c21", "Metal")
		-- red/white conspicuity tape along the rub rail
		for i = 0, 7 do
			local z = -hl + 1.3 + i * (L - 2.6) / 7
			b:P("Tape", "Block", { 0.04, 0.16, 0.9 }, { sx * (deckW / 2 + 0.13), deckY - 0.02, z }, i % 2 == 0 and "#e8e8e8" or "#d02030")
		end
		for _, z in ipairs({ -hl + 0.6, -1.0, 3.2 }) do
			b:P("SideMarker", "Block", { 0.06, 0.18, 0.35 }, { sx * (deckW / 2 + 0.14), deckY + 0.12, z }, C.amber, "Neon")
		end
		b:P("SideMarkerR", "Block", { 0.06, 0.18, 0.35 }, { sx * (deckW / 2 + 0.14), deckY + 0.12, hl - 0.5 }, C.tail, "Neon")
	end)

	-- ===== underframe: main beams with gooseneck taper, upper coupler, kingpin =====
	K.sym(function(sx)
		local x = sx * beamX
		b:P("MainBeam", "Block", { 0.16, deckB - yBeamB, hl - zBeamF - 0.2 }, { x, (deckB + yBeamB) / 2, (zBeamF + hl - 0.2) / 2 }, "#1b1c21")
		b:P("BeamFlange", "Block", { 0.6, 0.12, hl - zBeamF - 0.2 }, { x, yBeamB + 0.06, (zBeamF + hl - 0.2) / 2 }, "#1b1c21")
		b:P("BeamTaper", "Wedge", { 0.16, deckB - yBeamB, 1.6 }, { x, (deckB + yBeamB) / 2, zBeamF - 0.8 }, "#1b1c21", nil, { 0, 0, 180 })
		b:P("CouplerRail", "Block", { 0.2, 0.3, zBeamF - kingpinZ + 1.0 }, { x, deckB - 0.15, (zBeamF + kingpinZ - 1.0) / 2 }, "#1b1c21")
	end)
	b:P("UpperCoupler", "Block", { 3.6, 0.1, 3.4 }, { 0, deckB - 0.05, kingpinZ }, "#2b2c31", "Metal")
	b:cylY("Kingpin", 0.5, 0.36, { 0, deckB - 0.25, kingpinZ }, GUN, "Metal")
	for _, z in ipairs({ -2.6, -0.2, 2.2, 4.4, 7.4 }) do
		b:P("Outrigger", "Wedge", { 0.18, 0.5, deckW / 2 - beamX - 0.1 }, { -(deckW / 2 + beamX) / 2, deckB - 0.25, z }, "#1b1c21", nil, { 180, 90, 0 })
		b:P("Outrigger", "Wedge", { 0.18, 0.5, deckW / 2 - beamX - 0.1 }, { (deckW / 2 + beamX) / 2, deckB - 0.25, z }, "#1b1c21", nil, { 180, -90, 0 })
	end
	-- glad hands at the trailer front
	K.sym(function(sx)
		b:P("TrailerGladHand", "Block", { 0.3, 0.25, 0.2 }, { sx * 0.5, deckY, -hl - 0.1 }, sx < 0 and "#2a6ee0" or "#e02a2a")
	end)

	-- ===== landing gear =====
	K.sym(function(sx)
		local x = sx * 1.9
		b:P("LegOuter", "Block", { 0.42, deckB - 1.7, 0.42 }, { x, (deckB + 1.7) / 2, zLeg }, STEEL, "Metal")
		b:P("LegInner", "Block", { 0.3, 1.0, 0.3 }, { x, 1.25, zLeg }, GUN, "Metal")
		b:P("SandShoe", "Block", { 0.8, 0.14, 0.8 }, { x, 0.72, zLeg }, STEEL, "Metal")
		b:P("LegStripe", "Block", { 0.44, 0.12, 0.44 }, { x, 3.2, zLeg }, acc, "Neon")
		b:P("LegBrace", "Block", { 0.14, 0.14, 1.7 }, { x, 3.2, zLeg + 0.75 }, STEEL, "Metal", { -40, 0, 0 })
	end)
	b:P("LegCross", "Block", { 3.4, 0.14, 0.14 }, { 0, 2.6, zLeg }, STEEL, "Metal", { 0, 0, 30 })
	b:P("LegCross", "Block", { 3.4, 0.14, 0.14 }, { 0, 2.6, zLeg }, STEEL, "Metal", { 0, 0, -30 })
	b:P("LegGearbox", "Block", { 0.4, 0.5, 0.5 }, { -2.3, 3.3, zLeg }, "#1b1c21")
	b:P("LegCrank", "Block", { 0.5, 0.1, 0.1 }, { -2.7, 3.3, zLeg }, GUN, "Metal")
	b:P("LegCrankArm", "Block", { 0.1, 0.6, 0.1 }, { -2.95, 3.05, zLeg }, GUN, "Metal")

	-- ===== tool boxes (between landing gear and tandem) =====
	K.sym(function(sx)
		local x = sx * (deckW / 2 - 0.75)
		local z0, z1 = zLeg + 0.55, zAxleD - R_W - 0.4
		b:P("ToolBox", "Block", { 1.3, 1.15, z1 - z0 }, { x, deckB - 0.575, (z0 + z1) / 2 }, plate)
		b:P("ToolBoxLid", "Block", { 0.06, 0.95, z1 - z0 - 0.2 }, { x + sx * 0.66, deckB - 0.6, (z0 + z1) / 2 }, K.shade(col, 0.95))
		b:P("ToolBoxLatch", "Block", { 0.06, 0.12, 0.3 }, { x + sx * 0.7, deckB - 0.35, (z0 + z1) / 2 }, acc, "Neon")
	end)

	-- ===== tandem axle: physical rear axle + decorative front axle =====
	for _, z in ipairs({ zAxleD, zAxle }) do
		K.sym(function(sx)
			wheel(b, sx * WX, z, sx, acc, p.rim)
			b:P("SpringHanger", "Block", { 0.25, deckB - 2.15, 0.3 }, { sx * beamX, (deckB + 2.15) / 2, z - 1.2 }, "#1b1c21")
			b:P("Spring", "Block", { 0.35, 0.3, 2.6 }, { sx * beamX, 2.05, z }, "#2c2d33", "Metal")
			b:P("AirBag", "Block", { 0.5, 0.9, 0.5 }, { sx * beamX, 2.4, z + 1.1 }, "#141418")
		end)
		b:cylX("TrailerAxle", 2 * WX - 1.2, 0.4, { 0, R_W, z }, "#1d1e22")
	end
	-- tandem mud flaps + rear underride guard + light bar
	local zFlap = zAxle + R_W + 0.4
	K.sym(function(sx)
		b:P("MudFlap", "Block", { 1.5, 2.2, 0.08 }, { sx * WX, 1.75, zFlap }, "#141418")
		b:P("FlapPlate", "Block", { 1.3, 0.35, 0.04 }, { sx * WX, 2.45, zFlap + 0.06 }, GUN, "Metal")
		b:P("FlapHanger", "Block", { 0.2, deckB - 2.85, 0.2 }, { sx * WX, (deckB + 2.85) / 2, zFlap }, STEEL, "Metal")
		b:P("GuardPost", "Block", { 0.3, deckB - 1.55, 0.3 }, { sx * 1.6, (deckB + 1.55) / 2, hl - 0.25 }, STEEL, "Metal")
		b:P("GuardTape", "Block", { 0.7, 0.18, 0.04 }, { sx * 2.4, 1.6, hl - 0.03 }, "#e8e8e8")
		b:P("GuardTapeR", "Block", { 0.7, 0.18, 0.04 }, { sx * 1.0, 1.6, hl - 0.03 }, "#d02030")
		K.roundLamp(b, { name = "Taillight", x = sx * 2.9, y = deckY - 0.75, z = hl + 0.02, d = 0.45, dir = 1 })
		K.roundLamp(b, { name = "Taillight", x = sx * 2.25, y = deckY - 0.75, z = hl + 0.02, d = 0.45, dir = 1 })
		b:P("TurnLamp", "Block", { 0.4, 0.3, 0.08 }, { sx * 1.6, deckY - 0.75, hl + 0.04 }, C.amber, "Neon")
	end)
	b:P("Underride", "Block", { 6.6, 0.4, 0.3 }, { 0, 1.6, hl - 0.2 }, STEEL, "Metal")
	b:P("LightPanel", "Block", { deckW - 0.2, 0.75, 0.12 }, { 0, deckY - 0.7, hl - 0.04 }, "#1b1c21")
	b:P("RearGlow", "Block", { 1.6, 0.08, 0.06 }, { 0, deckY - 0.9, hl + 0.04 }, acc, "Neon")
	K.plate(b, deckY - 0.75, hl + 0.0, 1, 1.2)

	-- ===== front: gear locker + armoured headboard =====
	local lz0, lz1 = -hl + 0.15, zCage0
	local yLock = deckT + 2.0
	b:P("Locker", "Block", { deckW - 0.3, yLock - deckT, lz1 - lz0 }, { 0, (deckT + yLock) / 2, (lz0 + lz1) / 2 }, col)
	b:P("LockerTop", "Block", { deckW - 0.2, 0.12, lz1 - lz0 + 0.1 }, { 0, yLock + 0.06, (lz0 + lz1) / 2 }, "#5a5e66", "DiamondPlate")
	K.sym(function(sx)
		local xs = sx * (deckW / 2 - 0.14)
		b:P("LockerDoor", "Block", { 0.06, 1.6, lz1 - lz0 - 0.3 }, { xs, deckT + 1.0, (lz0 + lz1) / 2 }, plate)
		b:P("LockerHandle", "Block", { 0.08, 0.1, 0.5 }, { xs + sx * 0.05, deckT + 1.2, (lz0 + lz1) / 2 }, GUN, "Metal")
		b:P("LockerGlow", "Block", { 0.05, 0.07, lz1 - lz0 - 0.3 }, { xs + sx * 0.03, deckT + 1.75, (lz0 + lz1) / 2 }, acc, "Neon")
	end)
	local yHead = yCageT + 0.45
	b:P("Headboard", "Block", { deckW - 0.2, yHead - deckT, 0.22 }, { 0, (yHead + deckT) / 2, lz1 }, plate)
	for _, x in ipairs({ -2.4, -0.8, 0.8, 2.4 }) do
		b:P("HeadRib", "Block", { 0.22, yHead - yLock - 0.2, 0.16 }, { x, (yHead + yLock) / 2 - 0.1, lz1 - 0.18 }, STEEL, "Metal")
	end
	b:P("HeadCap", "Block", { deckW, 0.3, 0.5 }, { 0, yHead, lz1 }, STEEL, "Metal")
	b:P("HeadGlow", "Block", { deckW - 1.0, 0.08, 0.06 }, { 0, yHead - 0.3, lz1 - 0.15 }, acc, "Neon")
	-- vault emblem on the inside face (visible through the cage) and the front face
	for _, dz in ipairs({ -0.14, 0.14 }) do
		b:cylZ("VaultRing", 0.06, 1.5, { 0, yCageT - 1.4, lz1 + dz }, acc, "Neon")
		b:cylZ("VaultDisc", 0.07, 1.25, { 0, yCageT - 1.4, lz1 + dz * 1.2 }, STEEL, "Metal")
	end
	b:P("VaultBolt", "Block", { 0.9, 0.16, 0.38 }, { 0, yCageT - 1.4, lz1 }, acc, "Neon")

	-- ===== heist cage: armour walls, posts, bars, top grid =====
	local nb = 6 -- bays per side
	local bayL = (zCage1 - zCage0) / nb
	K.sym(function(sx)
		local x = sx * cageX
		b:P("ArmourWall", "Block", { 0.16, yArmT - deckT, zCage1 - zCage0 }, { sx * (cageX + 0.02), (deckT + yArmT) / 2, (zCage0 + zCage1) / 2 }, col)
		b:P("ArmourGlow", "Block", { 0.05, 0.08, zCage1 - zCage0 - 0.4 }, { sx * (cageX + 0.12), yArmT - 0.18, (zCage0 + zCage1) / 2 }, acc, "Neon")
		b:P("ArmourCap", "Block", { 0.3, 0.12, zCage1 - zCage0 }, { sx * (cageX + 0.02), yArmT + 0.06, (zCage0 + zCage1) / 2 }, STEEL, "Metal")
		b:P("TopRail", "Block", { 0.34, 0.34, zCage1 - zCage0 + 0.3 }, { x, yCageT, (zCage0 + zCage1) / 2 }, STEEL, "Metal")
		b:P("TopGlow", "Block", { 0.05, 0.1, zCage1 - zCage0 }, { sx * (cageX + 0.19), yCageT, (zCage0 + zCage1) / 2 }, acc, "Neon")
		b:cylZ("MidRail", zCage1 - zCage0, 0.16, { x, yArmT + 1.25, (zCage0 + zCage1) / 2 }, STEEL, "Metal")
		for i = 0, nb do
			local z = zCage0 + i * bayL
			b:P("CagePost", "Block", { 0.34, yCageT - deckT, 0.34 }, { x, (yCageT + deckT) / 2, z }, STEEL, "Metal")
			if i < nb then
				for j = 1, 3 do
					local bz = z + j * bayL / 4
					b:cylY("CageBar", yCageT - yArmT, 0.13, { x, (yCageT + yArmT) / 2, bz }, GUN, "Metal")
				end
				-- rivet pair on the armour wall per bay
				b:cylX("WallRivet", 0.06, 0.14, { sx * (cageX + 0.12), deckT + 0.35, z + bayL / 2 }, rivet, "Metal")
			end
		end
	end)
	-- top grid
	for i = 0, nb do
		local z = zCage0 + i * bayL
		b:P("RoofBeam", "Block", { 2 * cageX, 0.26, 0.26 }, { 0, yCageT + 0.04, z }, STEEL, "Metal")
	end
	for _, x in ipairs({ -1.2, 1.2 }) do
		b:cylZ("RoofBar", zCage1 - zCage0, 0.16, { x, yCageT + 0.1, (zCage0 + zCage1) / 2 }, GUN, "Metal")
	end
	-- roof spot lamps (cyan) on the first and last beam
	K.sym(function(sx)
		b:P("CageLamp", "Block", { 0.45, 0.3, 0.4 }, { sx * 2.4, yCageT + 0.3, zCage1 - 0.1 }, "#1b1c21")
		b:P("CageLampLens", "Block", { 0.35, 0.2, 0.06 }, { sx * 2.4, yCageT + 0.3, zCage1 + 0.12 }, acc, "Neon")
	end)

	-- ===== rear double gate (barred) with a vault lock =====
	local gz = zCage1 + 0.02
	K.sym(function(sx)
		local x0, x1 = sx * 0.06, sx * (cageX - 0.2)
		local gxc = (x0 + x1) / 2
		local gw = math.abs(x1 - x0)
		b:P("GateFrameT", "Block", { gw, 0.22, 0.2 }, { gxc, yCageT - 0.3, gz }, STEEL, "Metal")
		b:P("GatePanel", "Block", { gw, yArmT - deckT - 0.1, 0.14 }, { gxc, (deckT + yArmT) / 2, gz }, col)
		b:P("GatePanelGlow", "Block", { gw - 0.4, 0.08, 0.05 }, { gxc, yArmT - 0.25, gz + 0.09 }, acc, "Neon")
		b:P("GateStile", "Block", { 0.2, yCageT - deckT - 0.3, 0.2 }, { x0 + sx * 0.1, (yCageT - 0.3 + deckT) / 2, gz }, STEEL, "Metal")
		for j = 1, 4 do
			local bx = x0 + sx * (0.2 + j * (gw - 0.2) / 5)
			b:cylY("GateBar", yCageT - 0.4 - yArmT, 0.13, { bx, (yCageT - 0.4 + yArmT) / 2, gz }, GUN, "Metal")
		end
		for _, hy in ipairs({ deckT + 0.6, yCageT - 0.6 }) do
			b:P("GateHinge", "Block", { 0.3, 0.3, 0.3 }, { sx * (cageX - 0.05), hy, gz + 0.1 }, GUN, "Metal")
		end
		b:cylY("LockRod", yCageT - deckT - 0.4, 0.12, { sx * 0.45, (yCageT + deckT) / 2 - 0.1, gz + 0.16 }, GUN, "Metal")
	end)
	b:P("GateLockBox", "Block", { 0.9, 0.7, 0.3 }, { 0, deckT + 2.1, gz + 0.12 }, STEEL, "Metal")
	b:P("GateLockGlow", "Block", { 0.5, 0.2, 0.06 }, { 0, deckT + 2.15, gz + 0.29 }, acc, "Neon")
	b:P("GateLockBar", "Block", { 2.4, 0.16, 0.12 }, { 0, deckT + 2.1, gz + 0.18 }, acc, "Neon")

	local meta = {
		deckTopY = deckT,
		deckW = deckW,
		trailerLen = L,
		wheelR = R_W,
		wheelX = WX,
		wheelZ = zAxle,
		kingpinZ = kingpinZ,
		kingpinY = HITCH_Y,
	}
	return b:spec(p.id, "Getaway Trailer", { meta = meta, dims = K.dims({ r = R_W, w = W_W, track = WX, axles = { zAxleD, zAxle }, length = L, width = deckW, height = yHead + 0.15 }) })
end

G.samples = {
	{ id = "drive_getaway", color = DEF_COLOR, accent = DEF_ACCENT },
}

return G
