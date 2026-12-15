--!nonstrict
-- "Trail SUV" — boxy two-box off-roader: upright glass, flat roof with rack + cargo, spare on the rear door,
-- wide fender flares, round headlights, steel bumpers, snorkel. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Trail SUV", category = "suv" }

-- Spare wheel standing on the rear door (axis along Z), facing +Z.
local function spareWheel(b, x, y, z, r, w, rimC)
	local C = K.C
	b:cylZ("SpareTyre", w, 2 * r, { x, y, z }, C.tyre)
	b:cylZ("SpareShoulder", w + 0.08, 2 * r * 0.93, { x, y, z }, K.shade(C.tyre, 1.06))
	b:cylZ("SpareSidewall", 0.06, 2 * r * 0.88, { x, y, z + w / 2 + 0.03 }, C.sidewall)
	local rimD = 2 * r * 0.56
	b:cylZ("SpareRimLip", 0.1, rimD, { x, y, z + w / 2 + 0.05 }, rimC, "Metal")
	b:cylZ("SpareRimDish", 0.08, rimD * 0.84, { x, y, z + w / 2 + 0.08 }, K.shade(rimC, 0.32), "Metal")
	for i = 0, 5 do
		local a = i * 60
		local ar = math.rad(a)
		local len = rimD * 0.45
		b:P("SpareSpoke", "Block", { rimD * 0.2, len, 0.1 }, { x - math.sin(ar) * len / 2, y + math.cos(ar) * len / 2, z + w / 2 + 0.13 }, rimC, "Metal", { 0, 0, a })
	end
	b:cylZ("SpareHub", 0.16, rimD * 0.3, { x, y, z + w / 2 + 0.17 }, K.shade(rimC, 0.85), "Metal")
end

function G.build(p)
	local col = p.color or "#c2a878"
	local roofC = p.roof or col
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.8)
	-- ===== manifest (studs) =====
	local W = 6.6 -- body width (flares add ~0.4 per side)
	local r, ww = 1.65, 1.25
	local zF, zR = -4.85, 4.75 -- wheelbase 9.6
	local track = W / 2 - ww / 2 + 0.25
	local R = r + 0.3
	local yB, yBelt, yWin = 1.35, 3.75, 4.3 -- sill bottom / lower body top / hood + window line
	local zFace, zBack = -7.85, 7.5 -- body faces (bumpers and spare stick out)
	local cabW, yRoof = 6.3, 6.75
	local zWsBase, zWsTop = -3.95, -3.6 -- nearly upright windshield
	local hG = yRoof - yWin
	local yMid = (yRoof + yWin) / 2

	-- ===== wheels =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = "offroad", rim = "#2b2c31", hub = "#3c3e44" })

	-- ===== lower body + boxy shoulder =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zFace, zRear = zBack, color = col, slices = 11, arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } } })
	b:roundTopZ("Shoulder", { W, yWin - yBelt, zBack - zFace }, { 0, (yWin + yBelt) / 2, (zFace + zBack) / 2 }, 0.14, col)
	-- flat hood with a raised centre panel
	b:P("HoodPanel", "Block", { 3.6, 0.1, zWsBase - zFace - 0.6 }, { 0, yWin + 0.05, (zFace + zWsBase) / 2 - 0.1 }, col)
	b:P("HoodVent", "Block", { 2.2, 0.06, 0.6 }, { 0, yWin + 0.12, zWsBase - 0.9 }, C.trim)
	K.sym(function(sx)
		b:P("HoodEdge", "Block", { 0.06, 0.04, zWsBase - zFace - 0.4 }, { sx * 1.85, yWin + 0.02, (zFace + zWsBase) / 2 }, dark)
		b:P("Wiper", "Block", { 1.8, 0.06, 0.08 }, { sx * 1.2 - 0.3, yWin + 0.1, zWsBase - 0.08 }, C.black, nil, { 0, 0, sx * 3 })
	end)

	-- fender flares: wide black radial lips + flat fender-top extension
	K.sym(function(sx)
		for _, z in ipairs({ zF, zR }) do
			K.archLip(b, { x = sx * (W / 2 + 0.12), y = r, z = z, R = R, color = C.trim, width = 0.65, thick = 0.38, from = -100, to = 100, segments = 11 })
		end
		b:P("FlareBolt", "Block", { 0.06, 0.12, 0.12 }, { sx * (W / 2 + 0.46), r + R + 0.18, zF - 1.0 }, C.steel, "Metal")
		b:P("FlareBolt", "Block", { 0.06, 0.12, 0.12 }, { sx * (W / 2 + 0.46), r + R + 0.18, zF + 1.0 }, C.steel, "Metal")
	end)

	-- ===== face: flat front, slatted grille, round headlights, steel bumper, winch =====
	local zf = zFace - 0.02
	b:P("GrilleBack", "Block", { 3.2, 1.25, 0.1 }, { 0, 3.35, zf }, C.black)
	for i = -3, 3 do
		b:P("GrilleSlat", "Block", { 0.16, 1.15, 0.1 }, { i * 0.42, 3.35, zf - 0.06 }, i == 0 and col or C.trim)
	end
	b:P("GrilleFrame", "Block", { 3.4, 0.14, 0.14 }, { 0, 4.02, zf - 0.04 }, col)
	b:P("GrilleFrame", "Block", { 3.4, 0.14, 0.14 }, { 0, 2.68, zf - 0.04 }, col)
	K.sym(function(sx)
		b:P("LampPod", "Block", { 1.35, 1.35, 0.1 }, { sx * 2.4, 3.35, zf }, C.black)
		K.roundLamp(b, { name = "Headlight", x = sx * 2.4, y = 3.35, z = zf - 0.06, d = 0.95, dir = -1 })
		b:cylZ("HeadlightCore", 0.1, 0.4, { sx * 2.4, 3.35, zf - 0.16 }, "#ffffff", "Neon")
		b:P("Indicator", "Block", { 0.3, 0.3, 0.1 }, { sx * 3.15, 3.35, zf - 0.03 }, C.amber, "Neon")
		b:P("SideMarker", "Block", { 0.06, 0.18, 0.45 }, { sx * (W / 2 + 0.01), 3.35, zFace + 0.4 }, C.amber, "Neon")
	end)
	-- bumper (black steel, chunky, with end caps angled back)
	local yBmp = 1.85
	b:P("FrontBumper", "Block", { W - 0.6, 0.9, 0.85 }, { 0, yBmp, zFace - 0.4 }, "#26272b", "Metal")
	K.sym(function(sx)
		b:P("FrontBumperEnd", "Block", { 0.7, 0.9, 0.85 }, { sx * (W / 2 - 0.05), yBmp, zFace - 0.2 }, "#26272b", "Metal", { 0, sx * 25, 0 })
		b:P("TowHook", "Block", { 0.18, 0.45, 0.45 }, { sx * 1.9, yBmp - 0.05, zFace - 0.9 }, "#d42a1f")
		K.lamp(b, { name = "Fog", x = sx * 2.55, y = yBmp + 0.05, z = zFace - 0.84, w = 0.45, h = 0.3, dir = -1, housing = "#18181b" })
	end)
	b:P("WinchBox", "Block", { 1.6, 0.5, 0.45 }, { 0, yBmp + 0.05, zFace - 0.95 }, C.black)
	b:cylX("WinchDrum", 1.2, 0.4, { 0, yBmp + 0.05, zFace - 1.15 }, C.steel, "Metal")
	b:P("WinchHook", "Block", { 0.14, 0.3, 0.2 }, { 0, yBmp - 0.3, zFace - 1.2 }, "#d42a1f")
	b:P("SkidPlate", "Block", { 4.4, 0.12, 2.0 }, { 0, 1.15, zFace + 0.4 }, C.steel, "Metal", { -10, 0, 0 })
	K.plate(b, 2.47, zFace - 0.03, -1, 1.2)

	-- ===== glasshouse: tall box, near-vertical glass, black B pillar, wide body-colour D pillar =====
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	K.glass(b, "Windshield", { cabW - 0.3, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	b:P("WsFrameTop", "Block", { cabW, 0.22, 0.25 }, { 0, yRoof - 0.05, zWsTop }, roofC)
	b:roundTopZ("Roof", { cabW + 0.14, 0.32, zBack - zWsTop + 0.15 }, { 0, yRoof + 0.14, (zWsTop + zBack) / 2 - 0.05 }, 0.12, roofC)
	-- rear: body-colour panel with a framed window, spare wheel on the door
	b:P("RearPanel", "Block", { cabW, hG + 0.05, 0.14 }, { 0, yMid, zBack - 0.07 }, col)
	K.glass(b, "RearGlass", { 4.2, 1.6, 0.1 }, { 0, yMid + 0.1, zBack - 0.01 })
	b:P("RearDoorLine", "Block", { 0.05, yRoof - yB - 0.3, 0.04 }, { -2.7, (yRoof + yB) / 2, zBack + 0.01 }, C.black)
	spareWheel(b, 0.35, 3.75, zBack + 0.6, 1.55, 0.95, "#2b2c31")
	b:P("SpareBracket", "Block", { 0.9, 0.9, 0.12 }, { 0.35, 3.75, zBack + 0.06 }, C.black)
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zWsBase }, { x, yMid, (zWsBase + zWsTop) / 2 }, nil, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, hG - 0.1, 6.6 - zWsTop }, { x, yMid - 0.03, (zWsTop + 6.6) / 2 })
		b:P("APillar", "Block", { 0.24, wsLen, 0.32 }, { x, yMid, (zWsBase + zWsTop) / 2 }, roofC, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.22, hG, 0.4 }, { x, yMid, -0.45 }, C.black)
		b:P("CPillar", "Block", { 0.22, hG, 0.45 }, { x, yMid, 2.85 }, roofC)
		b:P("DPillar", "Block", { 0.24, hG, zBack - 6.55 }, { x, yMid, (6.55 + zBack) / 2 }, roofC)
		b:P("Gutter", "Block", { 0.1, 0.1, zBack - zWsTop }, { x + sx * 0.06, yRoof - 0.03, (zWsTop + zBack) / 2 }, C.black)
		-- shoulder ledge between body side and glass (boxy tumblehome step)
		b:P("Beltline", "Block", { 0.08, 0.08, zBack - zWsBase }, { x + sx * 0.06, yWin + 0.04, (zWsBase + zBack) / 2 }, C.black)
		-- body side details
		local xs = sx * (W / 2 + 0.01)
		for _, dz in ipairs({ -3.0, -0.45, 2.6 }) do
			b:P("DoorLine", "Block", { 0.04, yWin - yB - 0.3, 0.05 }, { xs, (yWin + yB) / 2 + 0.15, dz }, C.black)
		end
		for _, hz in ipairs({ -2.85, -0.3 }) do
			b:P("Hinge", "Block", { 0.1, 0.3, 0.22 }, { xs + sx * 0.04, 3.95, hz }, C.black)
			b:P("Hinge", "Block", { 0.1, 0.3, 0.22 }, { xs + sx * 0.04, 2.2, hz }, C.black)
		end
		K.handle(b, xs, 3.85, -1.0, sx)
		K.handle(b, xs, 3.85, 2.1, sx)
		b:P("SideVent", "Block", { 0.06, 0.35, 0.7 }, { xs, 3.55, -6.3 }, C.trim)
		b:cylZ("RockSlider", zR - R - (zF + R) + 0.3, 0.32, { sx * (W / 2 + 0.12), yB + 0.08, (zF + zR) / 2 }, C.black)
		b:P("SliderMount", "Block", { 0.4, 0.2, 0.3 }, { sx * (W / 2 - 0.05), yB + 0.08, -1.5 }, C.black)
		b:P("SliderMount", "Block", { 0.4, 0.2, 0.3 }, { sx * (W / 2 - 0.05), yB + 0.08, 1.5 }, C.black)
		b:P("SideCrease", "Block", { 0.05, 0.06, zBack - zFace - 0.4 }, { xs, 3.15, (zFace + zBack) / 2 }, dark)
		K.mirror(b, sx * (W / 2), yWin + 0.4, zWsBase + 0.6, sx, C.black, 1.15)
		-- rear lights (vertical, on the body corners) + rear bumper corners
		b:P("TailHousing", "Block", { 0.6, 1.4, 0.1 }, { sx * 2.85, 3.2, zBack + 0.02 }, C.black)
		b:P("Taillight", "Block", { 0.46, 0.7, 0.1 }, { sx * 2.85, 3.5, zBack + 0.06 }, C.tail, "Neon")
		b:P("RearIndicator", "Block", { 0.46, 0.25, 0.1 }, { sx * 2.85, 2.95, zBack + 0.06 }, C.amber, "Neon")
		b:P("Reverse", "Block", { 0.46, 0.22, 0.1 }, { sx * 2.85, 2.65, zBack + 0.06 }, C.reverse, "Neon")
		b:P("RearBumperEnd", "Block", { 0.7, 0.8, 0.8 }, { sx * (W / 2 - 0.05), 1.85, zBack + 0.18 }, "#26272b", "Metal", { 0, -sx * 25, 0 })
	end)
	b:P("RearBumper", "Block", { W - 0.6, 0.8, 0.8 }, { 0, 1.85, zBack + 0.35 }, "#26272b", "Metal")
	b:P("RearStep", "Block", { 1.4, 0.08, 0.5 }, { 0, 2.28, zBack + 0.4 }, C.black, "DiamondPlate")
	b:P("RearHandle", "Block", { 0.6, 0.15, 0.08 }, { 1.9, 3.95, zBack + 0.05 }, C.chrome, "Metal")
	K.plate(b, 1.85, zBack + 0.76, 1, 1.2)
	b:cylZ("Exhaust", 0.5, 0.34, { 2.4, 1.15, zBack + 0.15 }, C.chrome, "Metal")

	-- ===== snorkel on the right A-pillar =====
	local sxS = W / 2 + 0.12
	b:P("SnorkelBody", "Block", { 0.45, 0.9, 0.7 }, { sxS + 0.05, 3.85, zWsBase + 0.35 }, C.black)
	b:P("Snorkel", "Cylinder", { 3.0, 0.48, 0.48 }, { sxS + 0.05, 5.65, zWsBase + 0.4 + 0.2 }, C.black, nil, { 6, 0, 90 })
	b:P("SnorkelElbow", "Ball", { 0.55, 0.55, 0.55 }, { sxS + 0.05, 7.15, zWsBase + 0.75 }, C.black)
	b:cylZ("SnorkelHead", 0.8, 0.62, { sxS + 0.05, 7.15, zWsBase + 0.4 }, C.black)
	b:cylZ("SnorkelCap", 0.1, 0.5, { sxS + 0.05, 7.15, zWsBase - 0.02 }, "#3a3b40")

	-- ===== roof rack + cargo =====
	local yRack = yRoof + 0.62
	local rz0, rz1 = zWsTop + 0.35, zBack - 0.3
	local rw = cabW - 0.5
	K.sym(function(sx)
		b:P("RackRail", "Block", { 0.16, 0.16, rz1 - rz0 }, { sx * rw / 2, yRack, (rz0 + rz1) / 2 }, C.black)
		for _, lz in ipairs({ rz0 + 0.2, (rz0 + rz1) / 2, rz1 - 0.2 }) do
			b:P("RackLeg", "Block", { 0.16, 0.42, 0.16 }, { sx * rw / 2, yRoof + 0.45, lz }, C.black)
		end
	end)
	for i = 0, 5 do
		b:P("RackBar", "Block", { rw, 0.12, 0.14 }, { 0, yRack - 0.02, rz0 + 0.05 + i * (rz1 - rz0 - 0.1) / 5 }, C.black)
	end
	-- light bar at the front of the rack
	b:P("LightBar", "Block", { rw - 0.4, 0.32, 0.25 }, { 0, yRack + 0.2, rz0 }, C.black)
	for i = -3, 3 do
		b:P("LightBarLed", "Block", { 0.45, 0.18, 0.06 }, { i * 0.68, yRack + 0.2, rz0 - 0.13 }, C.head, "Neon")
	end
	-- cargo: spare tyre lying flat, jerry cans, rolled tarp, a crate
	b:cylY("CargoTyre", 0.85, 2.7, { -0.9, yRack + 0.5, 0.7 }, C.tyre)
	b:cylY("CargoTyreRim", 0.87, 1.5, { -0.9, yRack + 0.5, 0.7 }, "#2b2c31", "Metal")
	b:cylY("CargoTyreHub", 0.89, 0.5, { -0.9, yRack + 0.5, 0.7 }, "#3c3e44", "Metal")
	for i = 0, 1 do
		local cz = 5.2 + i * 0.75
		b:P("JerryCan", "Block", { 1.45, 1.0, 0.6 }, { 1.6, yRack + 0.56, cz }, i == 0 and "#b3261e" or "#4b5a2a")
		b:P("JerryHandle", "Block", { 0.35, 0.18, 0.4 }, { 1.0, yRack + 1.12, cz }, C.black)
	end
	b:cylX("TarpRoll", 2.6, 0.8, { -0.6, yRack + 0.46, 4.4 }, "#6b6150", "Fabric")
	b:P("TarpStrap", "Block", { 0.1, 0.84, 0.84 }, { -1.3, yRack + 0.46, 4.4 }, C.black)
	b:P("TarpStrap", "Block", { 0.1, 0.84, 0.84 }, { 0.1, yRack + 0.46, 4.4 }, C.black)
	b:P("Crate", "Block", { 1.7, 0.9, 1.4 }, { 1.4, yRack + 0.51, 2.6 }, "#4a4b50")
	b:P("CrateLid", "Block", { 1.75, 0.08, 1.45 }, { 1.4, yRack + 0.99, 2.6 }, "#5c5d63")

	-- ===== interior =====
	local yFl = yBelt - 1.55
	K.dash(b, cabW - 0.4, yWin + 0.45, zWsBase + 0.65)
	b:P("GrabBar", "Block", { 1.4, 0.12, 0.12 }, { 1.0, yWin + 0.95, zWsBase + 0.6 }, C.black, nil, nil, nil, "interior")
	K.seat(b, -1.35, yFl, -1.6, nil, 1.05)
	K.seat(b, 1.35, yFl, -1.6, nil, 1.05)
	b:P("RearBench", "Block", { cabW - 0.5, 0.5, 1.5 }, { 0, yFl + 0.3, 1.4 }, C.seat, "Fabric", nil, nil, "interior")
	b:P("RearBack", "Block", { cabW - 0.5, 1.9, 0.4 }, { 0, yFl + 1.4, 2.1 }, C.seat, "Fabric", { 10, 0, 0 }, nil, "interior")
	K.steering(b, -1.35, yWin + 0.7, zWsBase + 1.5, 1.05)
	b:P("CabFloor", "Block", { cabW - 0.3, 0.1, zBack - zWsBase - 0.3 }, { 0, yWin + 0.02, (zWsBase + zBack) / 2 }, C.interior, nil, nil, nil, "interior")
	b:P("CargoBox", "Block", { 2.0, 0.8, 1.2 }, { 1.5, yWin + 0.45, 5.4 }, "#3f4046", nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = zBack + 1.2 - (zFace - 1.2), width = W + 0.9, height = yRack + 0.3 }) })
end

G.samples = {
	{ id = "suv_trail", color = "#c2a878", roof = "#ece6d6" },
	{ id = "suv_trail_olive", color = "#5b6b3a", roof = "#1f2023" },
}

return G
