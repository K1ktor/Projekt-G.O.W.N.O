--!nonstrict
-- "Fuel Tank Truck" — rigid 3-axle fuel delivery truck: European-style cab-over day cab, flat-oval painted
-- tank body with a colour band, top walkway with fold-up rails, rear hose-reel cabinet with metering
-- equipment. Front = -Z, ground y = 0, right = +X. See docs/car-modeling.md.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Fuel Tank Truck", category = "tanker" }

----------------------------------------------------------------------------- local helpers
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

-- generic hazard placard (diamond, flammable "3") on a side (normal "x", s = -1/+1) or the rear ("z", s = +1)
local function placard(b, normal, s, cx, cy, cz, size)
	local function at(u, v, du)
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
	local t, hw, hh = size * 0.05, size * 0.1, size * 0.13
	local vy = -size * 0.2
	local ink = "#141414"
	local function seg(u, v, uw, vh)
		b:P("PlacardInk", "Block", sz3(uw, vh, 0.04), at(u, vy + v, 0.05), ink)
	end
	seg(0, hh, hw * 2, t)
	seg(0, 0, hw * 1.6, t)
	seg(0, -hh, hw * 2, t)
	seg(hw * (normal == "x" and -s or 1), 0, t, hh * 2 + t)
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
	local col = p.color or "#d62828" -- cab
	local tankC = p.tank or "#f3f4f2" -- painted tank
	local bandC = p.band or col -- colour band on the tank
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.75)
	local alu = "#c9ced5"

	-- ===== manifest (studs) =====
	local W = 8.2
	local cabW = 7.9
	local r, wF, wR = 1.75, 1.1, 1.1
	local zNose = -14.0
	local zF = -11.3 -- steer axle (under the cab)
	local zR1, zR2 = 4.1, 7.9 -- tandem drive
	local trackF = W / 2 - wF / 2
	local trackR = W / 2 - wR - 0.05
	local yFrame0, yFrame1 = 1.9, 3.0
	-- cab
	local zCab0, zCab1 = -13.65, -8.0
	local yCab0, yBelt, yRoof = 2.3, 6.9, 10.05
	local zWs0, zWs1 = -13.45, -12.4 -- windshield base / top (raked)
	local glassW = cabW - 0.3
	-- tank
	local TW, yT0, yT1, TR = 7.8, 3.95, 9.25, 2.1
	local TH, yTc = yT1 - yT0, (yT0 + yT1) / 2
	local zT0, zT1 = -6.4, 10.3
	local nComp = 3
	local compL = (zT1 - zT0) / nComp
	-- rear cabinet
	local zCb0, zCb1 = 10.95, 13.75
	local yCb0, yCb1 = 1.55, 8.4

	-- ===== wheels & axles =====
	K.sym(function(sx)
		K.wheel(b, { x = sx * trackF, z = zF, r = r, w = wF, side = sx, style = "truck", name = "Steer" .. sx })
		truckWheel(b, { x = sx * trackR, z = zR1, r = r, w = wR, side = sx, dual = true, holes = 5, name = "R1" .. sx })
		truckWheel(b, { x = sx * trackR, z = zR2, r = r, w = wR, side = sx, dual = true, holes = 5, name = "R2" .. sx })
	end)
	b:cylX("SteerAxle", 2 * trackF - wF, 0.4, { 0, r, zF }, C.black)
	for _, z in ipairs({ zR1, zR2 }) do
		b:cylX("DriveAxle", 2 * trackR - 2 * wR, 0.55, { 0, r, z }, C.black)
		b:P("DiffHousing", "Ball", { 1.3, 1.3, 1.3 }, { 0, r, z }, C.black)
	end

	-- ===== chassis =====
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, yFrame1 - yFrame0, zCb1 - zNose - 1.0 }, { sx * 1.55, (yFrame0 + yFrame1) / 2, (zCb1 + zNose + 1.0) / 2 }, "#26272c")
		for _, z in ipairs({ zR1, zR2 }) do
			b:P("SpringHanger", "Block", { 0.4, yFrame0 - r + 0.2, 0.5 }, { sx * 1.55, (yFrame0 + r) / 2, z - 0.9 }, C.black)
			b:cylY("AirBag", 0.9, 0.8, { sx * 1.55, yFrame0 - 0.2, z + 0.95 }, "#2a2b30")
		end
		-- tank cradle / subframe sill
		b:P("Subframe", "Block", { 0.5, yT0 - yFrame1 + 0.1, zT1 - zT0 - 0.6 }, { sx * 1.55, (yT0 + yFrame1) / 2, (zT0 + zT1) / 2 }, "#3a3d44")
		for i = 0, 3 do
			local z = zT0 + 1.0 + i * (zT1 - zT0 - 2.0) / 3
			b:P("Cradle", "Block", { 0.3, 0.75, 0.5 }, { sx * 2.15, yT0 - 0.2, z }, "#3a3d44", nil, { 0, 0, sx * -30 })
		end
		-- black mudguards over the tandem + mud flaps
		K.archLip(b, { x = sx * trackR, y = r, z = zR1, R = r + 0.22, width = 2.45, thick = 0.12, from = -85, to = 20, segments = 6, color = C.trim })
		K.archLip(b, { x = sx * trackR, y = r, z = zR2, R = r + 0.22, width = 2.45, thick = 0.12, from = -20, to = 85, segments = 6, color = C.trim })
		b:P("MudguardBridge", "Block", { 2.45, 0.12, zR2 - zR1 - 1.0 }, { sx * trackR, 2 * r + 0.25, (zR1 + zR2) / 2 }, C.trim)
		b:P("MudFlap", "Block", { 2.4, 1.9, 0.08 }, { sx * trackR, 1.35, zR2 + r + 0.45 }, C.black)
		-- side underrun guards between the axles (two aluminium rails)
		local gz0, gz1 = zF + r + 1.7, zR1 - r - 0.35
		for _, y in ipairs({ 1.25, 2.25 }) do
			b:P("SideGuard", "Block", { 0.1, 0.45, gz1 - gz0 }, { sx * 3.95, y, (gz0 + gz1) / 2 }, alu, "Metal")
		end
		for _, z in ipairs({ gz0 + 0.3, (gz0 + gz1) / 2, gz1 - 0.3 }) do
			b:P("SideGuardBracket", "Block", { 2.2, 0.2, 0.2 }, { sx * 2.85, 2.5, z }, "#2c2e33")
			b:P("SideGuardPost", "Block", { 0.15, 1.45, 0.2 }, { sx * 3.88, 1.75, z }, "#2c2e33")
		end
		-- reflective strip on the guards
		b:P("GuardReflector", "Block", { 0.04, 0.12, 0.4 }, { sx * 4.02, 2.25, gz0 + 0.6 }, C.amber, "Neon")
	end)
	-- fuel tank (left) and battery / AdBlue box (right) behind the cab steps
	b:roundBoxZ("FuelTankL", { 1.3, 1.6, 3.2 }, { -3.0, 2.3, -5.4 }, 0.45, alu, "Metal")
	b:cylY("FuelCap", 0.15, 0.45, { -3.0, 3.15, -6.3 }, C.black)
	b:P("BatteryBox", "Block", { 1.4, 1.5, 2.4 }, { 3.0, 2.3, -5.6 }, C.black)
	b:P("BatteryLid", "Block", { 0.05, 1.3, 2.2 }, { 3.72, 2.3, -5.6 }, C.trim)
	b:P("ExhaustBox", "Block", { 1.3, 1.2, 1.6 }, { 3.0, 2.2, -2.9 }, C.steel, "Metal")
	b:cylX("ExhaustTail", 0.9, 0.35, { 3.55, 1.5, -2.2 }, C.steel, "Metal")

	-- ===== cab-over cab =====
	-- lower cab with a real front wheel arch
	local zcF = zCab0 + 0.5 -- start of the full-width part (front corners rounded)
	K.lowerBody(b, { w = cabW, yBottom = yCab0, yTop = yBelt, zFront = zcF, zRear = zCab1, color = col, arches = { { z = zF, y = r, R = r + 0.25 } } })
	b:P("CabFront", "Block", { cabW - 1.0, yBelt - yCab0 - 0.6, 0.5 }, { 0, (yBelt + yCab0 + 0.6) / 2, zCab0 + 0.25 }, col)
	K.sym(function(sx)
		b:cylY("CabCorner", yBelt - yCab0 - 0.6, 1.0, { sx * (cabW / 2 - 0.5), (yBelt + yCab0 + 0.6) / 2, zcF }, col)
		K.archLip(b, { x = sx * (cabW / 2 - 0.1), y = r, z = zF, R = r + 0.25, width = 0.35, thick = 0.18, from = -90, to = 90, segments = 9, color = C.trim })
		-- door + handle + steps behind the arch
		local xs = sx * (cabW / 2 + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yRoof - 0.4 - 4.1, 0.05 }, { xs, (yRoof - 0.4 + 4.1) / 2, zWs1 + 0.25 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yRoof - 0.4 - yCab0 - 0.2, 0.05 }, { xs, (yRoof - 0.4 + yCab0 + 0.2) / 2, zCab1 - 0.45 }, C.black)
		b:P("DoorLineB", "Block", { 0.04, 0.05, zCab1 - zF - r - 0.7 }, { xs, yCab0 + 0.25, (zCab1 - 0.45 + zF + r + 0.25) / 2 }, C.black)
		K.handle(b, xs, 6.3, zCab1 - 0.95, sx)
		for _, y in ipairs({ 0.95, 1.75 }) do
			b:P("StepWell", "Block", { 0.9, 0.55, 1.3 }, { sx * (cabW / 2 - 0.4), y, zCab1 - 0.95 }, C.black)
			b:P("Step", "Block", { 0.85, 0.08, 1.2 }, { sx * (cabW / 2 - 0.38), y + 0.3, zCab1 - 0.95 }, "#a9afb7", "DiamondPlate")
		end
		b:P("GrabBar", "Block", { 0.1, 2.2, 0.12 }, { xs + sx * 0.08, 6.2, zCab1 - 0.2 }, C.chrome, "Metal")
		-- rear corner air deflector (dark) running up the cab's back edge
		b:P("CornerDeflectorR", "Block", { 0.14, yRoof - 3.2, 0.7 }, { sx * (cabW / 2 + 0.04), (yRoof + 3.2) / 2, zCab1 - 0.2 }, dark)
		-- side deflector panel with a black trim below the belt
		b:P("CabSideTrim", "Block", { 0.04, 0.3, zCab1 - zcF - 1.2 }, { xs, 4.6, (zCab1 + zcF) / 2 + 0.3 }, dark)
	end)
	-- grille, badge, headlights, bumper
	local zFace = zCab0 - 0.02
	b:P("Grille", "Block", { 5.4, 2.0, 0.1 }, { 0, 5.4, zFace }, C.trim)
	for i = 0, 4 do
		b:P("GrilleSlat", "Block", { 5.2, 0.12, 0.08 }, { 0, 4.6 + i * 0.4, zFace - 0.05 }, i == 2 and C.chrome or "#3a3b42", i == 2 and "Metal" or "SmoothPlastic")
	end
	b:P("GrilleFrame", "Block", { 5.6, 0.14, 0.12 }, { 0, 6.45, zFace - 0.02 }, C.chrome, "Metal")
	b:cylZ("Badge", 0.12, 0.7, { 0, 5.4, zFace - 0.1 }, C.chrome, "Metal")
	b:cylZ("BadgeInner", 0.1, 0.5, { 0, 5.4, zFace - 0.14 }, dark)
	b:P("LowerGrille", "Block", { 3.6, 0.9, 0.1 }, { 0, 3.55, zFace }, C.black)
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 2.85, y = 3.55, z = zFace - 0.02, w = 1.5, h = 0.6, dir = -1, drl = true })
		b:P("Indicator", "Block", { 0.35, 0.6, 0.1 }, { sx * 3.75, 3.55, zFace + 0.06 }, C.amber, "Neon")
		b:P("CornerDeflector", "Block", { 0.1, yBelt - 3.0, 0.8 }, { sx * (cabW / 2 + 0.02), (yBelt + 3.0) / 2 + 0.3, zcF + 0.2 }, dark)
	end)
	b:roundBoxX("Bumper", { cabW + 0.1, 1.3, 0.7 }, { 0, 2.05, zNose + 0.35 }, 0.3, "#3a3d44")
	b:P("BumperLip", "Block", { cabW - 1.0, 0.25, 0.6 }, { 0, 1.35, zNose + 0.45 }, C.black)
	K.sym(function(sx)
		K.lamp(b, { name = "Fog", x = sx * 3.0, y = 2.1, z = zNose - 0.02, w = 0.7, h = 0.3, dir = -1 })
	end)
	K.plate(b, 2.1, zNose - 0.01, -1, 1.7)

	-- glasshouse
	local hG = yRoof - yBelt
	local wsLen = math.sqrt((zWs1 - zWs0) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWs1 - zWs0) / hG))
	local yMid = (yRoof + yBelt) / 2
	b:P("BeltPanel", "Block", { cabW - 1.0, 0.3, 0.6 }, { 0, yBelt - 0.05, zCab0 + 0.3 }, col)
	K.glass(b, "Windshield", { glassW - 0.5, wsLen, 0.1 }, { 0, yMid, (zWs0 + zWs1) / 2 + 0.05 }, { wsAng, 0, 0 })
	local zDg0, zDg1 = zWs1 + 0.3, zCab1 - 1.7 -- door glass span
	b:P("CabUpperBack", "Block", { cabW, hG, zCab1 - zDg1 }, { 0, yMid, (zCab1 + zDg1) / 2 }, col)
	-- black windshield surround (cowl strip, header, side seals)
	b:P("WsCowl", "Block", { glassW - 0.2, 0.3, 0.2 }, { 0, yBelt + 0.1, zWs0 + 0.02 }, C.black)
	b:P("WsHeader", "Block", { glassW - 0.2, 0.25, 0.2 }, { 0, yRoof - 0.1, zWs1 + 0.03 }, C.black)
	K.sym(function(sx)
		b:P("WsSeal", "Block", { 0.18, wsLen, 0.16 }, { sx * (glassW / 2 - 0.3), yMid, (zWs0 + zWs1) / 2 + 0.06 }, C.black, nil, { wsAng, 0, 0 })
	end)
	b:P("Wiper", "Block", { 2.4, 0.08, 0.08 }, { -1.3, yBelt + 0.2, zWs0 - 0.02 }, C.black, nil, { 0, 0, 12 })
	b:P("Wiper", "Block", { 2.4, 0.08, 0.08 }, { 1.4, yBelt + 0.2, zWs0 - 0.02 }, C.black, nil, { 0, 0, 12 })
	K.sym(function(sx)
		local x = sx * (cabW / 2 - 0.15)
		b:P("APillar", "Block", { 0.45, wsLen, 0.45 }, { sx * (cabW / 2 - 0.35), yMid, (zWs0 + zWs1) / 2 + 0.1 }, col, nil, { wsAng, 0, 0 })
		b:cylY("APillarRound", hG, 0.6, { sx * (cabW / 2 - 0.5), yMid, (zWs0 + zWs1) / 2 + 0.5 }, col)
		K.glass(b, "DoorGlass", { 0.1, hG - 0.15, zDg1 - zDg0 }, { x, yMid - 0.02, (zDg0 + zDg1) / 2 })
		b:P("DoorGlassSeal", "Block", { 0.06, hG - 0.05, 0.12 }, { x + sx * 0.03, yMid, zDg1 }, C.black)
		b:P("DoorGlassSill", "Block", { 0.08, 0.1, zDg1 - zDg0 }, { x + sx * 0.08, yBelt + 0.02, (zDg0 + zDg1) / 2 }, C.black)
		-- European mirrors: arm from the roof corner, main + wide-angle heads
		b:P("MirrorArm", "Block", { 0.9, 0.12, 0.12 }, { sx * (cabW / 2 + 0.35), yRoof - 0.45, zWs1 + 0.3 }, C.trim)
		b:P("MirrorHead", "Block", { 0.3, 1.35, 0.65 }, { sx * (cabW / 2 + 0.8), yRoof - 1.2, zWs1 + 0.3 }, C.trim)
		b:P("MirrorGlass", "Block", { 0.24, 1.2, 0.04 }, { sx * (cabW / 2 + 0.8), yRoof - 1.2, zWs1 + 0.64 }, "#9fb4c8", "Glass")
		b:P("WideMirror", "Block", { 0.28, 0.6, 0.6 }, { sx * (cabW / 2 + 0.8), yRoof - 2.3, zWs1 + 0.3 }, C.trim)
		b:P("WideMirrorGlass", "Block", { 0.22, 0.5, 0.04 }, { sx * (cabW / 2 + 0.8), yRoof - 2.3, zWs1 + 0.62 }, "#9fb4c8", "Glass")
		-- front kerb mirror over the windshield corner
		b:P("KerbMirror", "Block", { 0.5, 0.35, 0.3 }, { sx * (cabW / 2 - 0.5), yRoof + 0.1, zWs1 - 0.35 }, C.trim)
	end)
	b:roundTopZ("CabRoof", { cabW, 0.45, zCab1 - zWs1 + 0.15 }, { 0, yRoof + 0.2, (zWs1 + zCab1) / 2 - 0.05 }, 0.4, col)
	b:cylX("RoofFront", cabW - 0.8, 0.45, { 0, yRoof + 0.2, zWs1 - 0.03 }, col)
	b:P("SunVisor", "Block", { glassW - 0.6, 0.12, 0.7 }, { 0, yRoof - 0.05, zWs1 - 0.35 }, C.trim, nil, { -10, 0, 0 })
	-- roof deflector (low) + beacon lamp
	b:P("RoofDeflector", "Wedge", { cabW - 0.8, 0.9, 3.0 }, { 0, yRoof + 0.85, zCab1 - 1.8 }, col)
	b:P("RoofDeflectorBack", "Block", { cabW - 0.8, 0.9, 0.3 }, { 0, yRoof + 0.85, zCab1 - 0.15 }, col)
	for i = -2, 2 do
		b:P("RoofMarker", "Block", { 0.3, 0.12, 0.12 }, { i * 0.9, yRoof + 0.45, zWs1 - 0.1 }, C.amber, "Neon")
	end
	b:cylY("BeaconBase", 0.15, 0.6, { 0, yRoof + 1.37, zCab1 - 0.6 }, C.black)
	b:cylY("Beacon", 0.4, 0.45, { 0, yRoof + 1.62, zCab1 - 0.6 }, C.amber, "Neon")
	-- interior
	K.dash(b, glassW - 0.6, yBelt + 0.35, zWs0 + 0.85)
	K.seat(b, -1.8, yBelt - 1.5, zCab1 - 1.9, C.seat, 1.15)
	K.seat(b, 1.8, yBelt - 1.5, zCab1 - 1.9, C.seat, 1.15)
	K.steering(b, -1.8, yBelt + 0.7, zWs0 + 1.65, 1.25)
	b:P("CabBackInner", "Block", { glassW - 0.2, hG - 0.2, 0.1 }, { 0, yMid, zCab1 - 0.55 }, C.interior, nil, nil, nil, "interior")
	-- rear wall of the cab
	b:P("CabRearWall", "Block", { cabW - 0.4, yRoof - yCab0, 0.25 }, { 0, (yRoof + yCab0) / 2, zCab1 - 0.12 }, dark)
	b:P("CabBackWindow", "Block", { 2.0, 0.8, 0.04 }, { 0, 8.7, zCab1 + 0.02 }, C.glass, "Glass")

	-- ===== tank body =====
	local tZc, tL = (zT0 + zT1) / 2, zT1 - zT0
	b:roundBoxZ("Tank", { TW, TH, tL }, { 0, yTc, tZc }, TR, tankC)
	for _, e in ipairs({ { z = zT0, s = -1 }, { z = zT1, s = 1 } }) do
		b:roundBoxZ("TankChime", { TW + 0.12, TH + 0.12, 0.35 }, { 0, yTc, e.z }, TR + 0.06, bandC)
		b:P("TankHead", "Ellipsoid", { TW - 0.4, TH - 0.35, 1.5 }, { 0, yTc, e.z }, tankC)
	end
	for i = 1, nComp - 1 do
		b:roundBoxZ("TankBand", { TW + 0.06, TH + 0.06, 0.16 }, { 0, yTc, zT0 + i * compL }, TR + 0.03, K.shade(tankC, 0.9))
	end
	-- colour band (wide stripe + pinstripe) on the flat side
	K.sym(function(sx)
		local xs = sx * (TW / 2 + 0.02)
		b:P("TankBand", "Block", { 0.04, 0.9, tL - 0.4 }, { xs, yTc - 0.05, tZc }, bandC)
		b:P("TankPinstripe", "Block", { 0.04, 0.12, tL - 0.4 }, { xs, yTc + 0.55, tZc }, K.shade(bandC, 0.7))
		b:P("TankPinstripe", "Block", { 0.04, 0.12, tL - 0.4 }, { xs, yTc - 0.65, tZc }, K.shade(bandC, 0.7))
		-- name panel (generic "FUEL" lettering blocks in white on the band)
		placard(b, "x", sx, sx * (TW / 2 + 0.06), yTc, zT1 - 1.3, 1.3)
		b:P("SideMarkerF", "Block", { 0.1, 0.2, 0.4 }, { sx * (TW / 2 - 0.25), yT0 + 0.55, zT0 + 0.5 }, C.amber, "Neon")
		b:P("SideMarkerM", "Block", { 0.1, 0.2, 0.4 }, { sx * (TW / 2 - 0.25), yT0 + 0.55, tZc }, C.amber, "Neon")
		-- red/white tape along the lower edge
		local z, i = zT0 + 0.6, 0
		while z + 1.2 < zT1 - 0.4 do
			b:P("Tape", "Block", { 0.04, 0.2, 1.2 }, { sx * (TW / 2 - 0.18), yT0 + 0.95, z + 0.6 }, i % 2 == 0 and "#e0242c" or "#f4f4f4", nil, { 0, 0, sx * 28 })
			z += 1.2
			i += 1
		end
	end)
	-- top: manhole domes, catwalk, fold-up walkway rails, vapour line
	for i = 1, nComp do
		local zc = zT0 + (i - 0.5) * compL
		b:cylY("DomeCollar", 0.45, 1.8, { 0.5, yT1 + 0.17, zc }, alu, "Metal")
		b:cylY("DomeLid", 0.16, 2.0, { 0.5, yT1 + 0.46, zc }, K.shade(alu, 1.15), "Metal")
		b:cylY("DomeVent", 0.3, 0.45, { 0.85, yT1 + 0.67, zc - 0.3 }, "#3a3d44", "Metal")
	end
	b:P("Catwalk", "Block", { 1.0, 0.1, tL - 1.0 }, { -1.1, yT1 + 0.06, tZc }, "#b3b9c1", "DiamondPlate")
	b:cylZ("VapourLine", tL - 1.0, 0.3, { 1.55, yT1 + 0.22, tZc }, alu, "Metal")
	local hrY = yT1 + 1.15
	K.sym(function(sx)
		b:P("RailBase", "Block", { 0.2, 0.3, tL - 0.6 }, { sx * 1.95, yT1 + 0.08, tZc }, alu, "Metal")
		for j = 0, 4 do
			local z = zT0 + 0.6 + j * (tL - 1.2) / 4
			b:cylY("WalkwayPost", hrY - yT1, 0.14, { sx * 1.95, (hrY + yT1) / 2, z }, "#f0c020", "Metal")
		end
		b:cylZ("WalkwayRail", tL - 1.1, 0.16, { sx * 1.95, hrY, tZc }, "#f0c020", "Metal")
		b:cylZ("WalkwayRailMid", tL - 1.1, 0.12, { sx * 1.95, (hrY + yT1) / 2 + 0.1, tZc }, "#f0c020", "Metal")
	end)
	-- access ladder at the front-left of the tank
	local lx, lz = -3.0, zT0 - 0.95
	for _, dx in ipairs({ -0.45, 0.45 }) do
		b:cylY("LadderRail", hrY - 1.2, 0.15, { lx + dx, (hrY + 1.2) / 2, lz }, alu, "Metal")
	end
	for y = 1.6, yT1, 0.7 do
		b:cylX("LadderRung", 0.9, 0.12, { lx, y, lz }, alu, "Metal")
	end
	b:P("LadderBracket", "Block", { 0.12, 0.12, 0.8 }, { lx, yT0 + 0.6, lz + 0.4 }, "#5d636b", "Metal")
	b:P("LadderBracket", "Block", { 0.12, 0.12, 0.8 }, { lx, yT1 - 0.6, lz + 0.4 }, "#5d636b", "Metal")
	-- belly: emergency valves + manifold to the rear cabinet
	for i = 1, nComp do
		local zc = zT0 + (i - 0.5) * compL
		b:cylY("DownPipe", 0.7, 0.5, { 0.6, yT0 - 0.3, zc }, alu, "Metal")
		b:P("EmergencyValve", "Block", { 0.65, 0.3, 0.65 }, { 0.6, yT0 - 0.15, zc }, "#5d636b", "Metal")
	end
	b:cylZ("Manifold", zCb0 - (zT0 + compL * 0.5) + 0.4, 0.45, { 0.6, yT0 - 0.6, (zCb0 + zT0 + compL * 0.5) / 2 + 0.2 }, alu, "Metal")
	-- toolbox between the axles (left) and hose tube (right)
	b:P("ToolBox", "Block", { 1.3, 1.2, 2.2 }, { -3.1, 2.75, -1.9 }, alu, "Metal")
	b:P("ToolBoxLid", "Block", { 0.05, 1.0, 2.0 }, { -3.77, 2.75, -1.9 }, K.shade(alu, 1.1), "Metal")
	b:cylZ("HoseTube", 5.0, 0.6, { 3.25, 3.3, -1.0 }, alu, "Metal")
	b:cylZ("HoseTubeCap", 0.2, 0.7, { 3.25, 3.3, -3.5 }, C.black)
	b:cylZ("HoseTubeCap", 0.2, 0.7, { 3.25, 3.3, 1.5 }, C.black)

	-- ===== rear hose-reel cabinet (open roller shutter) with metering equipment =====
	local cbZc, cbL = (zCb0 + zCb1) / 2, zCb1 - zCb0
	local cbW = TW
	local cabC = tankC
	K.sym(function(sx)
		b:P("CabinetSide", "Block", { 0.2, yCb1 - yCb0, cbL }, { sx * (cbW / 2 - 0.1), (yCb0 + yCb1) / 2, cbZc }, cabC)
		b:P("CabinetBand", "Block", { 0.04, 0.9, cbL }, { sx * (cbW / 2 + 0.01), yTc - 0.05, cbZc }, bandC)
		b:P("CabinetCorner", "Block", { 0.22, yCb1 - yCb0, 0.22 }, { sx * (cbW / 2 - 0.1), (yCb0 + yCb1) / 2, zCb1 - 0.1 }, alu, "Metal")
		b:P("CabinetSideDoor", "Block", { 0.04, 2.6, cbL - 0.6 }, { sx * (cbW / 2 + 0.01), yCb0 + 1.6, cbZc }, K.shade(cabC, 0.92))
		b:P("CabinetSideHandle", "Block", { 0.08, 0.12, 0.6 }, { sx * (cbW / 2 + 0.05), yCb0 + 2.6, cbZc }, C.chrome, "Metal")
	end)
	b:roundTopZ("CabinetRoof", { cbW, 0.4, cbL }, { 0, yCb1 + 0.2, cbZc }, 0.3, cabC)
	b:P("CabinetFloor", "Block", { cbW - 0.4, 0.2, cbL }, { 0, yCb0 + 0.1, cbZc }, "#b3b9c1", "DiamondPlate")
	b:P("CabinetBack", "Block", { cbW - 0.4, yCb1 - yCb0, 0.1 }, { 0, (yCb0 + yCb1) / 2, zCb0 + 0.05 }, "#3a3d44")
	b:P("CabinetShelf", "Block", { cbW - 0.4, 0.15, cbL - 0.2 }, { 0, 4.35, cbZc }, "#5d636b", "Metal")
	-- rolled-up shutter at the top
	b:cylX("ShutterRoll", cbW - 0.4, 0.65, { 0, yCb1 - 0.35, zCb1 - 0.4 }, alu, "Metal")
	b:P("ShutterLip", "Block", { cbW - 0.4, 0.15, 0.1 }, { 0, yCb1 - 0.75, zCb1 - 0.12 }, alu, "Metal")
	b:P("CabinetLight", "Block", { cbW - 1.0, 0.06, 0.15 }, { 0, yCb1 - 0.15, cbZc - 0.4 }, "#fff4d6", "Neon")
	-- hose reel (upper left): flanges + coiled hose + hub
	local reelY, reelX = 6.25, -1.6
	b:cylX("ReelFlange", 0.12, 3.0, { reelX - 1.3, reelY, cbZc }, "#d42027")
	b:cylX("ReelFlange", 0.12, 3.0, { reelX + 1.3, reelY, cbZc }, "#d42027")
	b:cylX("ReelHose", 2.5, 2.5, { reelX, reelY, cbZc }, "#1a1a1e")
	for i = 0, 4 do
		b:cylX("ReelHoseWrap", 0.08, 2.54, { reelX - 1.0 + i * 0.5, reelY, cbZc }, "#2b2b31")
	end
	b:cylX("ReelHub", 3.0, 0.4, { reelX, reelY, cbZc }, C.steel, "Metal")
	b:P("HoseDrop", "Block", { 0.3, 1.6, 0.3 }, { reelX + 0.4, reelY - 1.6, zCb1 - 0.35 }, "#1a1a1e")
	b:P("Nozzle", "Block", { 0.3, 0.25, 0.8 }, { reelX + 0.4, reelY - 2.45, zCb1 - 0.15 }, "#2a8a3a")
	-- meter + register (upper right)
	local mx = 2.1
	b:P("MeterBody", "Block", { 1.6, 1.4, 1.2 }, { mx, 5.8, cbZc + 0.1 }, "#5d636b", "Metal")
	b:cylZ("MeterDialRing", 0.12, 1.15, { mx, 6.0, cbZc + 0.75 }, C.chrome, "Metal")
	b:cylZ("MeterDial", 0.1, 0.95, { mx, 6.0, cbZc + 0.79 }, "#f4f4ee")
	b:P("MeterNeedle", "Block", { 0.06, 0.4, 0.04 }, { mx + 0.08, 6.12, cbZc + 0.85 }, "#d42027", nil, { 0, 0, -30 })
	b:P("Register", "Block", { 1.3, 0.8, 0.9 }, { mx, 7.15, cbZc + 0.2 }, "#2c2e33")
	b:P("RegisterScreen", "Block", { 0.9, 0.35, 0.04 }, { mx, 7.25, cbZc + 0.66 }, "#7fe0a0", "Neon")
	b:cylX("MeterPipe", 1.6, 0.4, { mx - 0.5, 5.0, cbZc }, alu, "Metal")
	b:cylY("MeterPipeUp", 1.2, 0.4, { mx - 1.3, 5.2, cbZc }, alu, "Metal")
	-- pump + valves on the lower level, API outlets
	b:cylZ("Pump", 1.0, 0.9, { -1.0, 4.0, cbZc - 0.4 }, "#d42027")
	-- closed lower panel (outlets come through it)
	b:P("RearKickPanel", "Block", { cbW - 0.4, 3.5 - yCb0, 0.12 }, { 0, (3.5 + yCb0) / 2, zCb1 - 0.15 }, K.shade(cabC, 0.95))
	b:P("RearKickPanelTrim", "Block", { cbW - 0.4, 0.1, 0.16 }, { 0, 3.5, zCb1 - 0.15 }, alu, "Metal")
	for i = 0, 2 do
		local x = 1.0 + i * 0.95
		b:cylZ("Outlet", 0.8, 0.5, { x, 2.55, zCb1 - 0.2 }, alu, "Metal")
		b:cylZ("OutletCap", 0.2, 0.6, { x, 2.55, zCb1 + 0.2 }, C.black)
		b:P("OutletHandle", "Block", { 0.1, 0.5, 0.1 }, { x + 0.3, 2.85, zCb1 }, "#d42027")
	end
	-- rear: light cluster, bumper, plate, placard, ladder steps on the bumper
	K.sym(function(sx)
		K.lamp(b, { name = "Taillight", x = sx * 2.9, y = 1.0, z = zCb1 + 0.22, w = 1.4, h = 0.45, dir = 1 })
		b:P("TailAmber", "Block", { 0.4, 0.45, 0.1 }, { sx * 2.0, 1.0, zCb1 + 0.26 }, C.amber, "Neon")
		b:P("RearMarker", "Block", { 0.3, 0.15, 0.1 }, { sx * (cbW / 2 - 0.3), yCb1 + 0.25, zCb1 + 0.02 }, C.tail, "Neon")
		b:P("RearCornerTape", "Block", { 0.25, yCb1 - yCb0 - 0.4, 0.04 }, { sx * (cbW / 2 - 0.1), (yCb0 + yCb1) / 2, zCb1 + 0.03 }, "#e0242c")
		b:P("UnderrunPost", "Block", { 0.25, 0.9, 0.25 }, { sx * 1.55, 1.0, zCb1 - 0.2 }, "#2c2e33")
	end)
	b:P("RearBumper", "Block", { cbW - 0.3, 0.55, 0.4 }, { 0, 1.0, zCb1 + 0.0 }, "#2c2e33")
	for i = 0, 5 do
		local tw = (cbW - 0.4) / 6
		if i ~= 2 and i ~= 3 then
			b:P("BumperTape", "Block", { tw, 0.3, 0.04 }, { -(cbW - 0.4) / 2 + tw * (i + 0.5), 1.0, zCb1 + 0.21 }, i % 2 == 0 and "#e0242c" or "#f4f4f4")
		end
	end
	b:P("RearPlate", "Block", { 1.5, 0.42, 0.06 }, { 0, 1.0, zCb1 + 0.22 }, C.plate)
	b:P("RearPlateText", "Block", { 1.05, 0.14, 0.04 }, { 0, 1.0, zCb1 + 0.26 }, "#2a3a6a")
	placard(b, "z", 1, -2.35, 2.5, zCb1 - 0.07, 1.25)

	return b:spec(p.id, G.info.name, {
		dims = K.dims({ r = r, w = wR, track = trackR, axles = { zF, zR1, zR2 }, length = zCb1 + 0.25 - zNose, width = W, height = hrY }),
	})
end

G.samples = {
	{ id = "tanker_truck", color = "#d62828", tank = "#f3f4f2", band = "#d62828" },
	{ id = "tanker_truck_green", color = "#1f8a4c", tank = "#f3f4f2", band = "#f2b705" },
}

return G
