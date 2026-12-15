--!nonstrict
-- "Fuel Tanker" — conventional long-hood sleeper tractor + MC-306 style flat-oval aluminium fuel tank
-- semi-trailer, built as ONE model. Front = -Z, ground y = 0, right = +X. Trailer kingpin sits on the
-- tractor's fifth wheel. See docs/car-modeling.md (section 5 anatomy notes).
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Fuel Tanker", category = "tanker" }

----------------------------------------------------------------------------- local helpers
-- box with its 4 vertical edges rounded (plan view rounded rectangle): cabs, sleepers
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

-- lighter truck wheel (keeps the rig inside the part budget). dual = two tyres side by side.
-- x = centre between the two tyres (dual) or tyre centre; side = -1/+1. holes = polished disc hand-holes.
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

-- generic hazard placard (diamond) on a plane. normal = "x" (side, sx = -1/+1) or "z" (rear, +1).
-- digit "3" (flammable liquid) or "2" (flammable gas) built from segments.
local function placard(b, normal, s, cx, cy, cz, size, digit)
	local function at(u, v, du) -- u = horizontal along the surface, v = vertical, du = depth offset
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
	-- digit, lower half of the diamond
	local t, hw, hh = size * 0.05, size * 0.1, size * 0.13
	local vy = -size * 0.2
	local ink = "#141414"
	local function seg(u, v, uw, vh)
		b:P("PlacardInk", "Block", sz3(uw, vh, 0.04), at(u, vy + v, 0.05), ink)
	end
	if digit == "2" then
		seg(0, hh, hw * 2, t)
		seg(hw - t / 2 * (normal == "x" and s or 1), hh / 2, t, hh)
		seg(0, 0, hw * 2, t)
		seg(-hw + t / 2 * (normal == "x" and s or 1), -hh / 2, t, hh)
		seg(0, -hh, hw * 2, t)
	else
		seg(0, hh, hw * 2, t)
		seg(0, 0, hw * 1.6, t)
		seg(0, -hh, hw * 2, t)
		seg(hw * (normal == "x" and -s or 1), 0, t, hh * 2 + t)
	end
	-- flame symbol (top half): stacked ellipsoids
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
	local col = p.color or "#ff7a1a"
	local tankC = p.tank or "#e2e7ec"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.78)

	-- ===== manifest (studs) =====
	-- tractor
	local W = 8.2 -- tractor overall width (fenders / tyres)
	local cabW = 8.0 -- cab & sleeper width
	local rS, wS = 1.75, 1.1 -- steer wheel
	local rD, wD = 1.75, 1.1 -- drive duals
	local zNose = -31.0 -- bumper front face
	local zSteer = -27.1
	local zDrive1, zDrive2 = -11.1, -7.3
	local zFW = -9.3 -- fifth wheel / kingpin
	local zTractorEnd = -5.0
	local trackS = W / 2 - wS / 2 -- steer tyre flush with fender edge
	local trackD = W / 2 - wD - 0.05 -- dual centre so the outer tyre is flush
	local yFrame0, yFrame1 = 2.2, 3.4 -- frame rails
	local yFW = 4.25 -- fifth wheel top = trailer coupler bottom
	local hoodW, zHood0, zHood1 = 5.6, -30.25, -22.9 -- hood width, grille face, cowl
	local yHood0, yHood1 = 2.75, 7.1
	local zCab0, zCab1 = -22.9, -18.3 -- cab
	local yCab0, yBelt, yRoof = 2.9, 7.5, 10.6
	local glassW = 7.5
	local zWs0, zWs1 = -22.7, -21.6 -- windshield base / top z
	local zSl0, zSl1 = -18.3, -13.7 -- sleeper
	local ySlRoof = 12.1
	-- trailer (tank)
	local TW, yT0, yT1 = 7.8, 4.5, 9.5 -- tank width / bottom / top
	local TH = yT1 - yT0
	local TR = 2.3 -- edge radius of the flat-oval section
	local yTc = (yT0 + yT1) / 2
	local zT0, zT1 = -10.6, 28.6 -- barrel ends (heads bulge 0.8 beyond)
	local nComp = 5
	local compL = (zT1 - zT0) / nComp
	local rT, wT = 1.6, 1.0 -- trailer duals
	local zTA = { 19.6, 23.0, 26.4 } -- trailer axles
	local trackT = TW / 2 + 0.1 - wT - 0.05
	local zLeg = -3.0 -- landing gear
	local zRearEnd = 30.25

	-- ======================================================================= TRACTOR
	-- ----- wheels
	K.sym(function(sx)
		K.wheel(b, { x = sx * trackS, z = zSteer, r = rS, w = wS, side = sx, style = "truck", name = "Steer" .. sx })
		truckWheel(b, { x = sx * trackD, z = zDrive1, r = rD, w = wD, side = sx, dual = true, holes = 5, name = "D1" .. sx })
		truckWheel(b, { x = sx * trackD, z = zDrive2, r = rD, w = wD, side = sx, dual = true, holes = 5, name = "D2" .. sx })
	end)
	-- axles
	b:cylX("SteerAxle", 2 * trackS - wS, 0.4, { 0, rS, zSteer }, C.black)
	b:cylX("DriveAxle", 2 * trackD - 2 * wD, 0.55, { 0, rD, zDrive1 }, C.black)
	b:cylX("DriveAxle", 2 * trackD - 2 * wD, 0.55, { 0, rD, zDrive2 }, C.black)
	b:P("DiffHousing", "Ball", { 1.3, 1.3, 1.3 }, { 0, rD, zDrive1 }, C.black)
	b:P("DiffHousing", "Ball", { 1.3, 1.3, 1.3 }, { 0, rD, zDrive2 }, C.black)

	-- ----- frame
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, yFrame1 - yFrame0, zTractorEnd - (zNose + 0.9) }, { sx * 1.55, (yFrame0 + yFrame1) / 2, (zTractorEnd + zNose + 0.9) / 2 }, "#26272c")
		-- drive axle springs / air bags
		for _, z in ipairs({ zDrive1, zDrive2 }) do
			b:P("SpringHanger", "Block", { 0.4, yFrame0 - rD + 0.2, 0.5 }, { sx * 1.55, (yFrame0 + rD) / 2, z }, C.black)
			b:cylY("AirBag", 0.9, 0.8, { sx * 1.55, yFrame0 - 0.2, z + 1.0 }, "#2a2b30")
		end
	end)
	b:P("FrameEnd", "Block", { 3.6, 0.8, 0.3 }, { 0, 2.7, zTractorEnd - 0.15 }, "#26272c")
	K.sym(function(sx)
		b:cylZ("TractorTail", 0.12, 0.42, { sx * 1.0, 2.7, zTractorEnd + 0.02 }, C.tail, "Neon")
	end)
	-- deck plate & fifth wheel
	b:P("DeckPlate", "Block", { 3.4, 0.1, 2.4 }, { 0, yFrame1 + 0.05, zSl1 + 1.25 }, "#8a9099", "DiamondPlate")
	b:P("FifthWheelMount", "Block", { 2.6, yFW - 0.3 - yFrame1, 1.4 }, { 0, (yFW - 0.3 + yFrame1) / 2, zFW }, "#2a2b30")
	b:cylY("FifthWheel", 0.3, 3.3, { 0, yFW - 0.15, zFW }, "#1f2024")
	b:P("FifthWheelSlot", "Block", { 0.5, 0.06, 1.7 }, { 0, yFW - 0.02, zFW + 0.85 }, "#0c0c0e")
	K.sym(function(sx)
		b:P("FifthWheelRamp", "Wedge", { 0.8, 0.3, 1.2 }, { sx * 1.1, yFW - 0.15, zFW + 2.1 }, "#1f2024", nil, { 0, 180, 0 })
	end)
	-- quarter fenders + mud flaps (drive axles)
	K.sym(function(sx)
		K.archLip(b, { x = sx * trackD, y = rD, z = zDrive1, R = rD + 0.2, width = 2.5, thick = 0.12, from = -80, to = 5, segments = 6, color = C.black })
		K.archLip(b, { x = sx * trackD, y = rD, z = zDrive2, R = rD + 0.2, width = 2.5, thick = 0.12, from = -5, to = 80, segments = 6, color = C.black })
		b:P("MudFlap", "Block", { 2.4, 2.0, 0.08 }, { sx * trackD, 1.4, zDrive2 + rD + 0.35 }, C.black)
		b:P("MudFlapWeight", "Block", { 2.4, 0.18, 0.12 }, { sx * trackD, 0.5, zDrive2 + rD + 0.35 }, C.chrome, "Metal")
		b:P("MudFlapBar", "Block", { 2.0, 0.15, 0.15 }, { sx * 2.4, 2.45, zDrive2 + rD + 0.3 }, C.chrome, "Metal")
	end)

	-- ----- front bumper
	b:roundBoxX("FrontBumper", { 8.3, 1.3, 0.8 }, { 0, 1.95, zNose + 0.4 }, 0.3, C.chrome, "Metal")
	K.sym(function(sx)
		b:cylY("BumperEnd", 1.3, 0.8, { sx * 3.75, 1.95, zNose + 0.6 }, C.chrome, "Metal")
		b:P("BumperEndCap", "Block", { 0.8, 1.3, 0.4 }, { sx * 3.75, 1.95, zNose + 0.8 }, C.chrome, "Metal")
		K.lamp(b, { name = "Fog", x = sx * 2.9, y = 1.75, z = zNose - 0.02, w = 0.7, h = 0.28, dir = -1 })
		b:P("TowHook", "Block", { 0.25, 0.4, 0.3 }, { sx * 1.0, 1.3, zNose + 0.05 }, "#c62828")
	end)
	b:P("BumperValance", "Block", { 5.4, 0.35, 0.5 }, { 0, 2.75, zNose + 0.95 }, C.black)
	K.plate(b, 1.95, zNose - 0.01, -1, 1.7)

	-- ----- hood (long nose), grille, headlights
	b:roundTopZ("Hood", { hoodW, yHood1 - yHood0, zHood1 - zHood0 }, { 0, (yHood0 + yHood1) / 2, (zHood0 + zHood1) / 2 }, 0.95, col)
	b:cylX("HoodNose", hoodW - 1.9, 0.6, { 0, yHood1 - 0.3, zHood0 + 0.05 }, col)
	-- slight crown along the centre & side creases
	b:P("HoodCrown", "Block", { 1.6, 0.06, zHood1 - zHood0 - 0.6 }, { 0, yHood1 + 0.01, (zHood0 + zHood1) / 2 + 0.3 }, dark)
	K.sym(function(sx)
		b:P("HoodSideLine", "Block", { 0.04, 0.08, zHood1 - zHood0 - 1.2 }, { sx * (hoodW / 2 + 0.01), yHood1 - 1.45, (zHood0 + zHood1) / 2 + 0.3 }, dark)
		-- side vents
		for i = 0, 3 do
			b:P("HoodVent", "Block", { 0.04, 0.1, 1.6 }, { sx * (hoodW / 2 + 0.02), 5.2 - i * 0.28, -24.6 }, C.black)
		end
	end)
	-- grille: chrome surround + dark mesh + horizontal bars
	local gW, gY0, gY1 = 3.9, 3.0, 6.8
	b:P("GrilleSurround", "Block", { gW + 0.4, gY1 - gY0 + 0.3, 0.3 }, { 0, (gY0 + gY1) / 2, zHood0 - 0.08 }, C.chrome, "Metal")
	b:P("Grille", "Block", { gW, gY1 - gY0, 0.1 }, { 0, (gY0 + gY1) / 2, zHood0 - 0.2 }, "#18191d")
	for i = 0, 10 do
		b:P("GrilleBar", "Block", { gW - 0.05, 0.1, 0.08 }, { 0, gY0 + 0.2 + i * (gY1 - gY0 - 0.4) / 10, zHood0 - 0.25 }, C.chrome, "Metal")
	end
	b:P("GrilleCrown", "Block", { gW + 0.6, 0.3, 0.45 }, { 0, gY1 + 0.2, zHood0 - 0.05 }, C.chrome, "Metal")
	b:cylZ("Badge", 0.1, 0.55, { 0, gY1 + 0.55, zHood0 - 0.02 }, C.chrome, "Metal")
	b:cylZ("BadgeInner", 0.1, 0.38, { 0, gY1 + 0.55, zHood0 - 0.06 }, dark)
	K.sym(function(sx)
		-- round headlight pods on brackets at the fender / hood junction (classic long-nose look)
		local px, py, pz = sx * 3.4, 4.05, zSteer - 1.75
		b:P("HeadlightBracket", "Block", { 0.7, 0.18, 0.4 }, { sx * 2.95, py - 0.25, pz + 0.35 }, C.chrome, "Metal")
		b:cylZ("HeadlightPod", 0.75, 1.05, { px, py, pz + 0.25 }, C.chrome, "Metal")
		b:P("HeadlightPodBack", "Ellipsoid", { 1.05, 1.05, 0.6 }, { px, py, pz + 0.62 }, C.chrome, "Metal")
		b:cylZ("Headlight", 0.1, 0.82, { px, py, pz - 0.14 }, C.head, "Neon")
		b:cylZ("HeadlightInner", 0.1, 0.3, { px, py, pz - 0.17 }, C.drl, "Neon")
		b:P("FenderTurn", "Block", { 0.5, 0.22, 0.3 }, { sx * 3.75, py - 0.75, pz + 0.05 }, C.amber, "Neon")
		b:P("Indicator", "Block", { 0.06, 0.25, 0.8 }, { sx * (hoodW / 2 + 0.02), 4.6, zHood0 + 0.6 }, C.amber, "Neon")
		-- grille-side headlamp strips on the hood face corners
		b:P("FaceLamp", "Block", { 0.42, 0.3, 0.1 }, { sx * (gW / 2 + 0.47), 4.3, zHood0 - 0.04 }, C.head, "Neon")
		b:P("FaceLampHousing", "Block", { 0.56, 0.44, 0.08 }, { sx * (gW / 2 + 0.47), 4.3, zHood0 - 0.01 }, C.chrome, "Metal")
	end)

	-- ----- steer fenders (swept, attached to the hood side)
	K.sym(function(sx)
		local fx = sx * (trackS + 0.05)
		K.archLip(b, { x = fx, y = rS, z = zSteer, R = rS + 0.22, width = 1.45, thick = 0.24, from = -100, to = 80, segments = 11, color = col })
		K.archLip(b, { x = fx + sx * 0.7, y = rS, z = zSteer, R = rS + 0.24, width = 0.12, thick = 0.3, from = -100, to = 80, segments = 11, color = dark })
		-- fender skirt down to the bumper and back to the cab step
		b:P("FenderRearPanel", "Block", { 1.45, 0.35, 0.9 }, { fx, 2.05, zSteer + rS + 0.6 }, col)
		-- dark inner wheel housing (no see-through)
		b:P("WheelHouse", "Block", { 0.3, 3.2, 4.2 }, { sx * 2.65, 2.6, zSteer }, "#0d0d10")
		-- air cleaner canister on the cowl
		b:cylY("AirCleaner", 2.6, 1.15, { sx * 3.45, 5.7, zCab0 - 0.75 }, C.chrome, "Metal")
		b:cylY("AirCleanerCap", 0.25, 1.25, { sx * 3.45, 7.1, zCab0 - 0.75 }, C.chrome, "Metal")
		b:P("AirCleanerPipe", "Block", { 0.6, 0.5, 0.5 }, { sx * 3.0, 6.6, zCab0 - 0.75 }, C.black)
		b:P("AirCleanerStrap", "Block", { 1.2, 0.12, 1.2 }, { sx * 3.45, 5.0, zCab0 - 0.75 }, C.black)
	end)
	b:P("EngineBay", "Block", { hoodW - 0.2, 1.2, zHood1 - zHood0 - 1.0 }, { 0, 2.2, (zHood0 + zHood1) / 2 }, "#121215")

	-- ----- cab (lower body, glasshouse, roof)
	local cabZc, cabL = (zCab0 + zCab1) / 2, zCab1 - zCab0
	roundBoxY(b, "CabLower", { cabW, yBelt - yCab0, cabL }, { 0, (yBelt + yCab0) / 2, cabZc }, 0.5, col)
	b:P("Cowl", "Block", { hoodW + 0.6, 0.4, 0.8 }, { 0, yBelt - 0.2, zCab0 - 0.1 }, col)
	b:P("CowlGrille", "Block", { hoodW - 0.4, 0.06, 0.5 }, { 0, yBelt + 0.01, zCab0 + 0.1 }, C.black)
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWs1 - zWs0) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWs1 - zWs0) / hG))
	local yMid = (yRoof + yBelt) / 2
	-- split windshield with centre post
	K.sym(function(sx)
		K.glass(b, "Windshield", { glassW / 2 - 0.2, wsLen, 0.1 }, { sx * (glassW / 4 + 0.05), yMid, (zWs0 + zWs1) / 2 }, { wsAng, 0, 0 })
	end)
	b:P("WsCentrePost", "Block", { 0.22, wsLen, 0.16 }, { 0, yMid, (zWs0 + zWs1) / 2 }, col, nil, { wsAng, 0, 0 })
	b:P("WsHeader", "Block", { glassW, 0.3, 0.3 }, { 0, yRoof - 0.1, zWs1 }, col)
	-- cab upper behind windshield: back wall up to roof
	b:P("CabBackWall", "Block", { glassW, hG, 0.3 }, { 0, yMid, zCab1 - 0.15 }, col)
	b:roundTopZ("CabRoof", { glassW + 0.2, 0.5, zCab1 - zWs1 + 0.2 }, { 0, yRoof + 0.25, (zWs1 + zCab1) / 2 - 0.1 }, 0.35, col)
	-- roof fairing up to the sleeper roof
	b:P("RoofFairing", "Wedge", { glassW + 0.2, ySlRoof - yRoof - 0.5, zSl0 - zWs1 - 0.5 }, { 0, (ySlRoof + yRoof + 0.5) / 2, (zWs1 + 0.5 + zSl0) / 2 }, col)
	-- sun visor + roof marker lamps
	b:P("SunVisor", "Block", { glassW + 0.1, 0.15, 0.9 }, { 0, yRoof + 0.05, zWs1 - 0.35 }, dark, nil, { -8, 0, 0 })
	for i = -2, 2 do
		b:P("RoofMarker", "Block", { 0.32, 0.14, 0.14 }, { i * 1.3, yRoof - 0.02, zWs1 - 0.82 }, C.amber, "Neon")
	end
	K.sym(function(sx)
		local x = sx * (glassW / 2)
		-- A-pillar, door glass, front quarter wedge glass
		b:P("APillar", "Block", { 0.3, wsLen, 0.35 }, { x, yMid, (zWs0 + zWs1) / 2 }, col, nil, { wsAng, 0, 0 })
		K.glass(b, "SideGlassF", { 0.1, hG - 0.1, zWs1 - zWs0 }, { x, yMid, (zWs0 + zWs1) / 2 }, nil, nil, "Wedge")
		K.glass(b, "DoorGlass", { 0.1, hG - 0.1, zCab1 - zWs1 - 0.5 }, { x, yMid, (zWs1 + zCab1 - 0.5) / 2 })
		b:P("BPillar", "Block", { 0.3, hG, 0.5 }, { x, yMid, zCab1 - 0.25 }, col)
		b:P("Ledge", "Block", { (cabW - glassW) / 2 + 0.05, 0.12, cabL }, { sx * (cabW / 2 - (cabW - glassW) / 4), yBelt + 0.04, cabZc }, dark)
		b:P("DripRail", "Block", { 0.08, 0.08, zCab1 - zWs1 }, { x + sx * 0.06, yRoof - 0.02, (zWs1 + zCab1) / 2 }, C.chrome, "Metal")
		-- door
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yCab0 - 0.3, 0.05 }, { xs, (yBelt + yCab0) / 2 + 0.1, zCab0 + 0.9 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yCab0 - 0.3, 0.05 }, { xs, (yBelt + yCab0) / 2 + 0.1, zCab1 - 0.3 }, C.black)
		K.handle(b, xs, 6.8, zCab1 - 0.9, sx)
		b:P("GrabHandle", "Block", { 0.1, 2.6, 0.12 }, { xs + sx * 0.08, 5.5, zCab0 + 0.6 }, C.chrome, "Metal")
		b:P("CabStripe", "Block", { 0.04, 0.35, cabL + (zSl1 - zSl0) - 0.6 }, { xs, 4.0, (zCab0 + zSl1) / 2 }, dark)
		-- west-coast mirror
		b:P("MirrorArmTop", "Block", { 0.9, 0.1, 0.1 }, { sx * (cabW / 2 + 0.4), 9.3, zWs0 + 0.5 }, C.chrome, "Metal")
		b:P("MirrorArmLow", "Block", { 0.9, 0.1, 0.1 }, { sx * (cabW / 2 + 0.4), 7.9, zWs0 + 0.5 }, C.chrome, "Metal")
		b:P("MirrorHead", "Block", { 0.3, 1.6, 0.6 }, { sx * (cabW / 2 + 0.85), 8.6, zWs0 + 0.5 }, C.chrome, "Metal")
		b:P("MirrorGlass", "Block", { 0.22, 1.45, 0.04 }, { sx * (cabW / 2 + 0.85), 8.6, zWs0 + 0.82 }, "#9fb4c8", "Glass")
		b:cylZ("MirrorConvex", 0.25, 0.55, { sx * (cabW / 2 + 0.85), 7.45, zWs0 + 0.55 }, C.chrome, "Metal")
		-- hood mirror on the fender
		b:P("HoodMirrorArm", "Block", { 0.08, 0.6, 0.08 }, { sx * 2.6, yHood1 + 0.3, zHood0 + 1.6 }, C.black)
		b:P("HoodMirror", "Block", { 0.35, 0.3, 0.12 }, { sx * 2.6, yHood1 + 0.65, zHood0 + 1.6 }, C.black)
	end)

	-- ----- sleeper
	local slZc, slL = (zSl0 + zSl1) / 2, zSl1 - zSl0
	roundBoxY(b, "Sleeper", { cabW, ySlRoof - 0.6 - yCab0, slL }, { 0, (ySlRoof - 0.6 + yCab0) / 2, slZc }, 0.5, col)
	b:roundTopZ("SleeperRoof", { cabW, 0.6, slL }, { 0, ySlRoof - 0.3, slZc }, 0.45, col)
	K.sym(function(sx)
		local xs = sx * (cabW / 2 + 0.01)
		b:P("SleeperWindowFrame", "Block", { 0.04, 0.9, 1.5 }, { xs, 8.6, slZc + 0.3 }, C.black)
		K.glass(b, "SleeperWindow", { 0.06, 0.7, 1.3 }, { xs + sx * 0.02, 8.6, slZc + 0.3 })
		b:P("SleeperDoor", "Block", { 0.04, 1.6, 1.6 }, { xs, 4.4, slZc + 0.6 }, dark)
		b:P("SleeperSeam", "Block", { 0.04, ySlRoof - yCab0 - 0.6, 0.05 }, { xs, (ySlRoof + yCab0) / 2 - 0.3, zSl0 + 0.02 }, dark)
		-- cab side extender (aero) behind the sleeper
		b:P("SideExtender", "Block", { 0.12, ySlRoof - 4.0, 0.9 }, { sx * (cabW / 2 - 0.06), (ySlRoof + 3.4) / 2, zSl1 + 0.4 }, col)
		-- roof horn
		b:cylZ("AirHorn", 1.4, 0.3, { sx * 1.2, ySlRoof + 0.2, zSl0 + 1.5 }, C.chrome, "Metal")
		b:P("AirHornBell", "Ellipsoid", { 0.5, 0.5, 0.3 }, { sx * 1.2, ySlRoof + 0.2, zSl0 + 0.8 }, C.chrome, "Metal")
	end)
	-- rear clearance lamps on the sleeper roof
	for i = -1, 1 do
		b:P("RoofMarkerR", "Block", { 0.3, 0.12, 0.12 }, { i * 1.0, ySlRoof - 0.1, zSl1 + 0.03 }, C.tail, "Neon")
	end

	-- ----- steps, fuel tanks, battery box, exhaust stacks
	K.sym(function(sx)
		-- cab entry steps
		for i, y in ipairs({ 1.45, 2.35 }) do
			b:P("StepBox", "Block", { 1.3, 0.75, 1.1 }, { sx * 3.4, y - 0.25, zCab0 + 0.6 }, C.black)
			b:P("Step", "Block", { 1.25, 0.1, 0.95 }, { sx * 3.45, y + 0.15, zCab0 + 0.6 }, "#a9afb7", "DiamondPlate")
		end
		-- saddle fuel tank (chrome)
		local tz0, tz1 = zCab0 + 1.25, zSl0 + 1.4
		b:cylZ("FuelTank", tz1 - tz0, 1.95, { sx * 3.15, 1.85, (tz0 + tz1) / 2 }, C.chrome, "Metal")
		b:P("FuelTankCapF", "Ellipsoid", { 1.95, 1.95, 0.4 }, { sx * 3.15, 1.85, tz0 }, C.chrome, "Metal")
		b:P("FuelTankCapR", "Ellipsoid", { 1.95, 1.95, 0.4 }, { sx * 3.15, 1.85, tz1 }, C.chrome, "Metal")
		for _, z in ipairs({ tz0 + 0.8, tz1 - 0.8 }) do
			b:cylZ("TankStrap", 0.18, 2.03, { sx * 3.15, 1.85, z }, C.black)
		end
		b:cylY("FuelCap", 0.15, 0.4, { sx * 3.3, 2.85, tz0 + 1.6 }, C.chrome, "Metal")
		b:P("TankBracket", "Block", { 1.2, 0.6, 2.4 }, { sx * 2.0, 2.4, (tz0 + tz1) / 2 }, C.black)
		-- battery / tool box under the sleeper
		b:P("BatteryBox", "Block", { 1.5, 1.4, 1.8 }, { sx * 3.2, 2.0, zSl1 - 1.2 }, C.black)
		b:P("BatteryCover", "Block", { 0.05, 1.2, 1.6 }, { sx * 3.96, 2.05, zSl1 - 1.2 }, C.chrome, "Metal")
		-- vertical exhaust stack behind the sleeper
		local ex, ez = sx * 3.55, zSl1 + 0.55
		b:cylY("ExhaustStack", 10.4, 0.55, { ex, 3.4 + 5.2, ez }, C.chrome, "Metal")
		b:cylY("HeatShield", 3.2, 0.72, { ex, 6.8, ez }, K.shade(C.chrome, 0.85), "Metal")
		b:P("StackTip", "Block", { 0.58, 0.12, 0.6 }, { ex, 13.65, ez }, C.chrome, "Metal", { 25, 0, 0 })
		b:P("StackBracket", "Block", { 0.15, 0.25, 0.5 }, { ex, 10.4, ez - 0.4 }, C.black)
		b:P("StackBracket", "Block", { 0.15, 0.25, 0.5 }, { ex, 4.6, ez - 0.4 }, C.black)
		b:P("ExhaustPipe", "Block", { 1.5, 0.35, 0.35 }, { sx * 2.8, 3.2, ez }, C.steel, "Metal")
	end)

	-- ----- interior (seen through glass)
	K.dash(b, glassW - 0.4, yBelt + 0.4, zWs0 + 0.75)
	K.seat(b, -1.85, yBelt - 1.55, zCab1 - 1.6, C.seat, 1.15)
	K.seat(b, 1.85, yBelt - 1.55, zCab1 - 1.6, C.seat, 1.15)
	K.steering(b, -1.85, yBelt + 0.75, zWs0 + 1.55, 1.25)
	b:P("BunkCurtain", "Block", { glassW - 0.4, hG, 0.1 }, { 0, yMid, zCab1 - 0.32 }, "#3c3528", "Fabric", nil, nil, "interior")

	-- ======================================================================= TRAILER
	local tZc, tL = (zT0 + zT1) / 2, zT1 - zT0
	local chromeT = K.shade(tankC, 1.15)
	local bandC = K.shade(tankC, 0.86)
	-- ----- tank barrel (flat-oval), heads, compartment bands
	b:roundBoxZ("Tank", { TW, TH, tL }, { 0, yTc, tZc }, TR, tankC, "Metal")
	for _, e in ipairs({ { z = zT0, s = -1 }, { z = zT1, s = 1 } }) do
		b:roundBoxZ("TankChime", { TW + 0.14, TH + 0.14, 0.4 }, { 0, yTc, e.z }, TR + 0.07, chromeT, "Metal")
		b:P("TankHead", "Ellipsoid", { TW - 0.45, TH - 0.4, 1.8 }, { 0, yTc, e.z }, tankC, "Metal")
		b:P("TankHeadCap", "Ellipsoid", { 1.6, 1.1, 0.4 }, { 0, yTc, e.z + e.s * 0.86 }, chromeT, "Metal")
	end
	for i = 1, nComp - 1 do
		b:roundBoxZ("TankBand", { TW + 0.08, TH + 0.08, 0.22 }, { 0, yTc, zT0 + i * compL }, TR + 0.04, bandC, "Metal")
	end

	-- ----- top: overturn rails, manhole domes, catwalk, vapour line, handrail
	local yTopRail = yT1 + 0.75
	K.sym(function(sx)
		b:P("OverturnRail", "Block", { 0.22, 0.85, tL - 0.4 }, { sx * 2.0, yT1 + 0.32, tZc }, bandC, "Metal")
		b:P("OverturnRailCap", "Block", { 0.34, 0.1, tL - 0.4 }, { sx * 2.0, yT1 + 0.78, tZc }, chromeT, "Metal")
		-- drain spouts down the tank side at both ends
		for _, z in ipairs({ zT0 + 0.6, zT1 - 0.6 }) do
			b:P("DrainSpout", "Block", { 0.2, 0.2, 0.2 }, { sx * 2.2, yT1 + 0.05, z }, bandC, "Metal")
		end
	end)
	for _, z in ipairs({ zT0 + 0.3, zT1 - 0.3 }) do
		b:P("OverturnEnd", "Block", { 4.2, 0.85, 0.22 }, { 0, yT1 + 0.32, z }, bandC, "Metal")
	end
	for i = 1, nComp do
		local zc = zT0 + (i - 0.5) * compL
		b:cylY("DomeCollar", 0.5, 1.9, { 0.55, yT1 + 0.2, zc }, bandC, "Metal")
		b:cylY("DomeLid", 0.18, 2.1, { 0.55, yT1 + 0.52, zc }, chromeT, "Metal")
		b:cylY("DomeVent", 0.35, 0.5, { 0.95, yT1 + 0.75, zc - 0.3 }, "#3a3d44", "Metal")
		b:P("DomeHinge", "Block", { 0.5, 0.2, 0.3 }, { 0.55, yT1 + 0.55, zc + 1.1 }, "#3a3d44", "Metal")
	end
	b:P("Catwalk", "Block", { 1.0, 0.1, tL - 1.2 }, { -1.15, yT1 + 0.08, tZc }, "#b3b9c1", "DiamondPlate")
	b:cylZ("VapourLine", tL - 1.2, 0.32, { 1.6, yT1 + 0.25, tZc }, chromeT, "Metal")
	-- raised fold-up handrail over the catwalk (left)
	local hrY = yTopRail + 0.8
	local posts = 6
	for i = 0, posts - 1 do
		local z = zT0 + 1.2 + i * (tL - 2.4) / (posts - 1)
		b:cylY("HandrailPost", hrY - yTopRail, 0.14, { -2.0, (hrY + yTopRail) / 2, z }, "#e0b020", "Metal")
	end
	b:cylZ("Handrail", tL - 2.3, 0.16, { -2.0, hrY, tZc }, "#e0b020", "Metal")

	-- ----- reflective tape (red/white) along both sides at the widest line + side placards + markers
	K.sym(function(sx)
		local z, i = zT0 + 3.0, 0
		while z + 1.3 < zT1 - 0.3 do
			b:P("Tape", "Block", { 0.04, 0.26, 1.3 }, { sx * (TW / 2 + 0.03), yTc, z + 0.65 }, i % 2 == 0 and "#e0242c" or "#f4f4f4")
			z += 1.3
			i += 1
		end
		placard(b, "x", sx, sx * (TW / 2 + 0.05), yTc, zT0 + 1.6, 1.4, "3")
		for _, z2 in ipairs({ zT0 + 0.6, tZc }) do
			b:P("SideMarker", "Block", { 0.1, 0.18, 0.4 }, { sx * (TW / 2 - 0.15), yT0 + 0.55, z2 }, C.amber, "Neon")
		end
		b:P("SideMarkerR", "Block", { 0.1, 0.18, 0.4 }, { sx * (TW / 2 - 0.15), yT0 + 0.55, zT1 - 0.6 }, C.tail, "Neon")
	end)

	-- ----- front: upper coupler + kingpin
	b:P("UpperCoupler", "Block", { 4.4, 0.3, 7.6 }, { 0, yFW + 0.15, zFW + 0.8 }, "#2c2e33")
	b:cylY("Kingpin", 0.35, 0.45, { 0, yFW - 0.12, zFW }, C.steel, "Metal")
	K.sym(function(sx)
		b:P("CouplerSkirt", "Block", { 0.15, 0.5, 7.6 }, { sx * 2.2, yFW + 0.3, zFW + 0.8 }, "#2c2e33")
	end)
	-- air / electric lines from the sleeper back to the trailer head
	b:P("GladHandBox", "Block", { 1.2, 0.6, 0.3 }, { 0, yT0 + 1.0, zT0 - 0.75 }, "#2c2e33")
	b:P("AirLineRed", "Block", { 0.12, 0.12, 2.5 }, { -0.35, yT0 + 0.5, zSl1 + 1.5 }, "#c62828", nil, { -8, 0, 0 })
	b:P("AirLineBlue", "Block", { 0.12, 0.12, 2.5 }, { 0.0, yT0 + 0.45, zSl1 + 1.5 }, "#2a62c8", nil, { -8, 0, 0 })
	b:P("ElecLine", "Block", { 0.12, 0.12, 2.5 }, { 0.35, yT0 + 0.5, zSl1 + 1.5 }, "#e0b020", nil, { -8, 0, 0 })

	-- ----- landing gear
	K.sym(function(sx)
		local lx = sx * 2.3
		b:P("LegUpper", "Block", { 0.55, 2.3, 0.55 }, { lx, 3.55, zLeg }, "#2c2e33")
		b:P("LegLower", "Block", { 0.4, 1.9, 0.4 }, { lx, 1.55, zLeg }, "#3a3d44")
		b:P("LegFoot", "Block", { 0.9, 0.18, 0.9 }, { lx, 0.6, zLeg }, "#2c2e33")
		b:P("LegBrace", "Block", { 0.18, 0.18, 2.4 }, { lx, 3.6, zLeg - 0.95 }, "#2c2e33", nil, { -35, 0, 0 })
	end)
	b:P("LegCross", "Block", { 4.6, 0.2, 0.2 }, { 0, 2.7, zLeg }, "#2c2e33")
	b:P("LegMount", "Block", { 5.4, 0.25, 1.2 }, { 0, yT0 + 0.05, zLeg }, "#2c2e33")
	b:P("LegGearbox", "Block", { 0.4, 0.5, 0.5 }, { 2.75, 3.6, zLeg }, "#2c2e33")
	b:P("LegCrank", "Block", { 0.1, 0.9, 0.1 }, { 3.0, 3.2, zLeg }, C.steel, "Metal")

	-- ----- belly: emergency valves, manifold, outlets (right), valve cabinet, hose tubes
	local yMan = yT0 - 0.6
	b:cylZ("Manifold", (nComp - 0.5) * compL - compL * 0.5, 0.5, { 0.6, yMan, zT0 + compL * (nComp / 2) - 0.25 * compL }, "#9aa1aa", "Metal")
	for i = 1, nComp do
		local zc = zT0 + (i - 0.5) * compL
		b:cylY("DownPipe", 0.75, 0.55, { 0.6, yT0 - 0.3, zc }, "#9aa1aa", "Metal")
		b:P("EmergencyValve", "Block", { 0.75, 0.35, 0.75 }, { 0.6, yT0 - 0.15, zc }, "#5d636b", "Metal")
	end
	for i = 0, 4 do
		local z = 1.2 + i * 1.05
		b:cylX("OutletPipe", 2.8, 0.42, { 2.0, yMan, z }, "#9aa1aa", "Metal")
		b:P("OutletValve", "Block", { 0.4, 0.55, 0.55 }, { 3.2, yMan, z }, "#5d636b", "Metal")
		b:P("ValveHandle", "Block", { 0.1, 0.1, 0.7 }, { 3.25, yMan + 0.38, z }, "#d42027")
		b:cylX("OutletCap", 0.35, 0.6, { 3.55, yMan, z }, C.black)
	end
	-- cabinet (meters / controls) right side, behind the outlets
	local cz0, cz1 = 6.6, 11.6
	b:P("ValveCabinet", "Block", { 1.3, 2.0, cz1 - cz0 }, { 3.2, yT0 - 0.85, (cz0 + cz1) / 2 }, tankC, "Metal")
	b:P("CabinetDoor", "Block", { 0.05, 1.7, (cz1 - cz0) / 2 - 0.15 }, { 3.87, yT0 - 0.85, cz0 + (cz1 - cz0) / 4 }, chromeT, "Metal")
	b:P("CabinetDoor", "Block", { 0.05, 1.7, (cz1 - cz0) / 2 - 0.15 }, { 3.87, yT0 - 0.85, cz1 - (cz1 - cz0) / 4 }, chromeT, "Metal")
	b:P("CabinetLatch", "Block", { 0.08, 0.35, 0.12 }, { 3.92, yT0 - 0.85, (cz0 + cz1) / 2 - 0.3 }, C.black)
	b:P("CabinetLatch", "Block", { 0.08, 0.35, 0.12 }, { 3.92, yT0 - 0.85, (cz0 + cz1) / 2 + 0.3 }, C.black)
	b:P("CabinetHanger", "Block", { 1.6, 0.4, cz1 - cz0 }, { 2.5, yT0 + 0.15, (cz0 + cz1) / 2 }, "#5d636b", "Metal")
	-- hose tubes (left: two stacked, right: one below the outlets)
	local function hoseTube(x, y, z0, z1)
		b:cylZ("HoseTube", z1 - z0, 0.62, { x, y, (z0 + z1) / 2 }, chromeT, "Metal")
		b:cylZ("HoseTubeCap", 0.2, 0.72, { x, y, z0 }, C.black)
		b:cylZ("HoseTubeCap", 0.2, 0.72, { x, y, z1 }, C.black)
		for _, z in ipairs({ z0 + 1.5, z1 - 1.5 }) do
			b:P("HoseTubeHanger", "Block", { 0.15, yT0 - y + 0.2, 0.25 }, { x - (x > 0 and 0.2 or -0.2), (yT0 + y) / 2 + 0.05, z }, "#5d636b", "Metal")
		end
	end
	hoseTube(-3.3, 3.55, -1.0, 15.5)
	hoseTube(-3.3, 2.85, -1.0, 15.5)
	hoseTube(3.3, 2.75, -1.2, 5.9)
	-- spill rail / bottom rub rail along both lower sides
	K.sym(function(sx)
		b:P("BellyStrap", "Block", { 0.2, 0.25, 15.8 }, { sx * 2.4, yT0 + 0.08, 7.3 }, "#5d636b", "Metal")
	end)

	-- ----- rear running gear: subframe, suspension, axles, fenders, mud flaps
	local zSub0, zSub1 = zTA[1] - 2.6, zRearEnd - 0.5
	K.sym(function(sx)
		b:P("SubframeRail", "Block", { 0.32, 1.2, zSub1 - zSub0 }, { sx * 1.3, yT0 - 0.6, (zSub0 + zSub1) / 2 }, "#2c2e33")
		for _, z in ipairs(zTA) do
			truckWheel(b, { x = sx * trackT, z = z, r = rT, w = wT, side = sx, dual = true, rim = "#c9ced5", name = "T" .. z })
			b:P("TrailerHanger", "Block", { 0.35, yT0 - 0.6 - rT, 0.45 }, { sx * 1.3, (yT0 - 0.6 + rT) / 2, z - 0.7 }, C.black)
			b:cylY("TrailerAirBag", 0.8, 0.75, { sx * 1.3, rT + 1.0, z + 0.8 }, "#2a2b30")
		end
		-- stainless fenders over the tandem (flat top + rolled ends)
		local fx, fz0, fz1 = sx * trackT, zTA[1], zTA[#zTA]
		b:P("TrailerFender", "Block", { 2.35, 0.12, fz1 - fz0 }, { fx, 2 * rT + 0.36, (fz0 + fz1) / 2 }, chromeT, "Metal")
		K.archLip(b, { x = fx, y = rT, z = zTA[1], R = rT + 0.3, width = 2.35, thick = 0.12, from = -70, to = 0, segments = 4, color = chromeT, mat = "Metal" })
		K.archLip(b, { x = fx, y = rT, z = zTA[#zTA], R = rT + 0.3, width = 2.35, thick = 0.12, from = 0, to = 70, segments = 4, color = chromeT, mat = "Metal" })
		b:P("TrailerFenderSupport", "Block", { 0.9, 0.12, 0.3 }, { sx * 1.75, 2 * rT + 0.3, (fz0 + fz1) / 2 }, "#2c2e33")
		b:P("TrailerMudFlap", "Block", { 2.35, 2.4, 0.08 }, { fx, 1.5, fz1 + rT + 0.45 }, C.black)
		b:P("FenderMarker", "Block", { 0.12, 0.16, 0.4 }, { sx * (trackT + wT + 0.1), 2 * rT + 0.3, fz0 }, C.amber, "Neon")
	end)
	for _, z in ipairs(zTA) do
		b:cylX("TrailerAxle", 2 * trackT - 2 * wT, 0.45, { 0, rT, z }, C.black)
	end
	for _, z in ipairs({ zSub0 + 0.2, zSub1 - 0.2 }) do
		b:P("SubframeCross", "Block", { 2.9, 0.5, 0.3 }, { 0, yT0 - 0.4, z }, "#2c2e33")
	end

	-- ----- rear: light bar, underride bumper, ladder, placard, plate
	local zLB = zRearEnd - 0.4
	b:P("RearLightBar", "Block", { TW - 0.2, 0.8, 0.3 }, { 0, 3.0, zLB }, "#1d1e22")
	K.sym(function(sx)
		for i, x in ipairs({ 3.25, 2.55 }) do
			b:cylZ("TailBezel", 0.12, 0.62, { sx * x, 3.0, zLB + 0.16 }, C.chrome, "Metal")
			b:cylZ("TailLamp", 0.12, 0.5, { sx * x, 3.0, zLB + 0.2 }, C.tail, "Neon")
		end
		b:cylZ("TurnBezel", 0.12, 0.62, { sx * 1.85, 3.0, zLB + 0.16 }, C.chrome, "Metal")
		b:cylZ("TurnLamp", 0.12, 0.5, { sx * 1.85, 3.0, zLB + 0.2 }, C.amber, "Neon")
		b:P("RearPost", "Block", { 0.3, 1.5, 0.3 }, { sx * 1.3, 1.95, zRearEnd - 0.3 }, "#2c2e33")
	end)
	for i = -1, 1 do
		b:P("RearIdLamp", "Block", { 0.22, 0.16, 0.1 }, { i * 0.4, 3.25, zLB + 0.18 }, C.tail, "Neon")
	end
	b:P("RearReverse", "Block", { 0.5, 0.18, 0.1 }, { 0, 2.8, zLB + 0.18 }, C.reverse, "Neon")
	-- underride bumper with red/white tape
	b:P("UnderrideBar", "Block", { TW - 0.3, 0.55, 0.5 }, { 0, 1.0, zRearEnd - 0.2 }, "#2c2e33")
	for i = 0, 5 do
		local tw = (TW - 0.4) / 6
		b:P("BumperTape", "Block", { tw, 0.3, 0.04 }, { -(TW - 0.4) / 2 + tw * (i + 0.5), 1.0, zRearEnd + 0.07 }, i % 2 == 0 and "#e0242c" or "#f4f4f4")
	end
	K.plate(b, 2.3, zLB + 0.1, 1, 1.5)
	-- ladder up the rear head
	local lz = zT1 + 1.15
	K.sym(function(sx)
		b:cylY("LadderRail", yT1 + 1.0 - 3.4, 0.16, { sx * 0.55, (yT1 + 1.0 + 3.4) / 2, lz }, chromeT, "Metal")
		b:cylZ("LadderTop", 1.6, 0.16, { sx * 0.55, yT1 + 1.0, lz - 0.8 }, chromeT, "Metal")
		for _, y in ipairs({ 4.4, 8.4 }) do
			b:P("LadderStandoff", "Block", { 0.12, 0.12, 0.9 }, { sx * 0.55, y, lz - 0.45 }, "#5d636b", "Metal")
		end
	end)
	for y = 3.9, yT1 + 0.6, 0.65 do
		b:cylX("LadderRung", 1.1, 0.12, { 0, y, lz }, chromeT, "Metal")
	end
	placard(b, "z", 1, 2.35, 4.3, zLB + 0.18, 1.3, "3")

	return b:spec(p.id, G.info.name, {
		dims = K.dims({
			r = rD,
			w = wD,
			track = trackD,
			axles = { zSteer, zDrive1, zDrive2, zTA[1], zTA[2], zTA[3] },
			length = zRearEnd - zNose,
			width = W,
			height = ySlRoof,
		}),
	})
end

G.samples = {
	{ id = "tanker_fuel_rig", color = "#ff7a1a", tank = "#e2e7ec" },
	{ id = "tanker_fuel_rig_blue", color = "#1f5fd0", tank = "#e2e7ec" },
}

return G
