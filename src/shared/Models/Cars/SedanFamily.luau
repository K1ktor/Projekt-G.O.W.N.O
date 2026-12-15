--!nonstrict
-- "Family Sedan" — reference model for the CarKit (three-box sedan, 4 doors). Front = -Z, ground y = 0.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Family Sedan", category = "sedan" }

function G.build(p)
	local col = p.color or "#2f6fd6"
	local b = K.new()
	local C = K.C
	-- ===== manifest (studs) =====
	local W, L = 6.6, 15.6 -- body width / length
	local r, ww = 1.3, 1.0 -- wheel radius / width
	local zF, zRr = -4.8, 4.4 -- axles (wheelbase 9.2)
	local track = W / 2 - ww / 2 + 0.05
	local yB, yBelt, yShoulder = 0.75, 3.0, 3.5 -- sill bottom, top of lower body, hood/deck height
	local R = r + 0.22 -- arch radius
	local zNose, zTail = -L / 2, L / 2
	local cabW, yRoof = 5.4, 5.4 -- glasshouse width at the window line, roof underside
	local zWsBase, zWsTop, zRgTop, zRgBase = -2.0, 0.4, 4.2, 6.0 -- windshield / rear glass
	local dark = K.shade(col, 0.82)

	-- ===== wheels =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zRr } }, { style = p.wheel or "alloy5", rim = p.rim })

	-- ===== lower body with wheel arches =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zNose + 0.5, zRear = zTail - 0.4, color = col, arches = { { z = zF, y = r, R = R }, { z = zRr, y = r, R = R } } })
	K.sym(function(sx)
		K.archLip(b, { x = sx * (W / 2 - 0.12), y = r, z = zF, R = R, color = dark, width = 0.3, thick = 0.16 })
		K.archLip(b, { x = sx * (W / 2 - 0.12), y = r, z = zRr, R = R, color = dark, width = 0.3, thick = 0.16 })
	end)

	-- ===== shoulder (hood + deck), rounded side edges, rounded nose & tail =====
	local shL = L - 1.2
	b:roundTopZ("Shoulder", { W, yShoulder - yBelt, shL }, { 0, (yShoulder + yBelt) / 2, 0.15 }, 0.3, col)
	b:cylX("HoodNose", W - 0.6, 0.5, { 0, yShoulder - 0.25, 0.15 - shL / 2 }, col)
	b:cylX("DeckTail", W - 0.6, 0.5, { 0, yShoulder - 0.25, 0.15 + shL / 2 }, col)
	K.sym(function(sx)
		b:P("CornerF", "Ball", { 0.6, 0.6, 0.6 }, { sx * (W / 2 - 0.3), yShoulder - 0.3, 0.15 - shL / 2 }, col)
		b:P("CornerR", "Ball", { 0.6, 0.6, 0.6 }, { sx * (W / 2 - 0.3), yShoulder - 0.3, 0.15 + shL / 2 }, col)
	end)
	-- hood crease lines
	K.sym(function(sx)
		b:P("HoodCrease", "Block", { 0.08, 0.04, 4.6 }, { sx * 1.5, yShoulder + 0.01, -4.6 }, dark)
	end)

	-- ===== bumpers (rounded top/bottom + rounded plan corners) =====
	for _, e in ipairs({ { z = zNose + 0.45, n = "FrontBumper" }, { z = zTail - 0.35, n = "RearBumper" } }) do
		b:roundBoxX(e.n, { W - 0.8, 1.5, 0.9 }, { 0, 1.5, e.z }, 0.35, col)
		K.sym(function(sx)
			b:cylY(e.n .. "Corner", 1.5 - 0.0, 0.9, { sx * (W / 2 - 0.45), 1.5, e.z }, col)
		end)
		b:P(e.n .. "Lower", "Block", { W - 1.2, 0.35, 0.95 }, { 0, 0.85, e.z }, C.trim)
	end

	-- ===== front face =====
	local zFace = zNose - 0.02
	b:P("Grille", "Block", { 3.0, 0.75, 0.1 }, { 0, 2.45, zFace + 0.05 }, C.trim)
	for i = -1, 1 do
		b:P("GrilleBar", "Block", { 2.9, 0.07, 0.06 }, { 0, 2.45 + i * 0.22, zFace + 0.01 }, C.chrome, "Metal")
	end
	b:P("Badge", "Cylinder", { 0.08, 0.38, 0.38 }, { 0, 2.45, zFace - 0.02 }, C.chrome, "Metal", { 0, 90, 0 })
	b:P("LowerIntake", "Block", { 3.6, 0.42, 0.1 }, { 0, 1.15, zFace - 0.03 }, C.black)
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 2.3, y = 2.55, z = zFace + 0.05, w = 1.5, h = 0.5, dir = -1, drl = true })
		K.lamp(b, { name = "Fog", x = sx * 2.3, y = 1.15, z = zFace - 0.02, w = 0.5, h = 0.2, dir = -1 })
		b:P("Indicator", "Block", { 0.3, 0.18, 0.1 }, { sx * 3.05, 2.55, zFace + 0.1 }, C.amber, "Neon")
	end)
	K.plate(b, 1.6, zNose - 0.02, -1)

	-- ===== rear face =====
	local zBack = zTail + 0.02
	K.sym(function(sx)
		K.lamp(b, { name = "Taillight", x = sx * 2.35, y = 2.75, z = zBack - 0.05, w = 1.4, h = 0.5, dir = 1 })
		b:P("Reverse", "Block", { 0.35, 0.18, 0.1 }, { sx * 1.5, 2.6, zBack - 0.02 }, C.reverse, "Neon")
		b:cylZ("Exhaust", 0.4, 0.32, { sx * 2.1, 0.8, zTail - 0.1 }, C.chrome, "Metal")
	end)
	b:P("TrunkTrim", "Block", { 3.0, 0.12, 0.06 }, { 0, 2.95, zBack }, C.chrome, "Metal")
	K.plate(b, 1.85, zBack - 0.02, 1)

	-- ===== glasshouse =====
	local hG = yRoof - yShoulder
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local rgLen = math.sqrt((zRgBase - zRgTop) ^ 2 + hG ^ 2)
	local rgAng = math.deg(math.atan((zRgBase - zRgTop) / hG))
	local yMid = (yRoof + yShoulder) / 2
	K.glass(b, "Windshield", { cabW - 0.1, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	K.glass(b, "RearGlass", { cabW - 0.1, rgLen, 0.1 }, { 0, yMid, (zRgBase + zRgTop) / 2 }, { -rgAng, 0, 0 })
	b:roundTopZ("Roof", { cabW + 0.1, 0.35, zRgTop - zWsTop + 0.3 }, { 0, yRoof + 0.12, (zWsTop + zRgTop) / 2 }, 0.3, col)
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		-- side windows: middle block + front/back wedges following the pillars
		K.glass(b, "SideGlass", { 0.1, hG, zRgTop - zWsTop }, { x, yMid, (zWsTop + zRgTop) / 2 })
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zWsBase }, { x, yMid, (zWsBase + zWsTop) / 2 }, nil, nil, "Wedge")
		K.glass(b, "SideGlassR", { 0.1, hG, zRgBase - zRgTop }, { x, yMid, (zRgTop + zRgBase) / 2 }, { 0, 180, 0 }, nil, "Wedge")
		-- pillars
		b:P("APillar", "Block", { 0.26, wsLen, 0.3 }, { x, yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.24, hG, 0.4 }, { x, yMid, 1.8 }, C.black)
		b:P("CPillar", "Block", { 0.26, rgLen, 0.7 }, { x, yMid, (zRgTop + zRgBase) / 2 - 0.15 }, col, nil, { -rgAng, 0, 0 })
		b:P("DripRail", "Block", { 0.08, 0.08, zRgTop - zWsTop }, { x + sx * 0.02, yRoof - 0.02, (zWsTop + zRgTop) / 2 }, C.chrome, "Metal")
		-- window-line chrome + shoulder ledge between glass and body side
		b:P("BeltChrome", "Block", { 0.06, 0.08, zRgBase - zWsBase }, { x + sx * 0.04, yShoulder + 0.04, (zWsBase + zRgBase) / 2 }, C.chrome, "Metal")
		-- doors
		local xs = sx * (W / 2 + 0.01)
		for _, dz in ipairs({ -2.2, 1.7 }) do
			b:P("DoorLine", "Block", { 0.04, yShoulder - yB - 0.5, 0.05 }, { xs, (yShoulder + yB) / 2 + 0.2, dz }, C.black)
		end
		b:P("DoorLineR", "Block", { 0.04, yShoulder - 2.95, 0.05 }, { xs, (yShoulder + 2.95) / 2, 4.75 }, C.black)
		K.handle(b, xs, 3.05, -0.4, sx)
		K.handle(b, xs, 3.05, 3.4, sx)
		b:P("Sill", "Block", { 0.1, 0.3, 6.0 }, { xs, yB + 0.18, (zF + zRr) / 2 }, C.trim)
		b:P("SideCrease", "Block", { 0.05, 0.06, 13.4 }, { xs, 2.2, 0.0 }, dark)
		K.mirror(b, sx * (cabW / 2 + 0.1), yShoulder + 0.35, zWsBase + 0.55, sx, col)
	end)

	-- ===== interior (visible through glass) =====
	K.dash(b, cabW - 0.4, yShoulder + 0.45, zWsBase + 0.6)
	K.seat(b, -1.25, yShoulder - 1.1, 0.55)
	K.seat(b, 1.25, yShoulder - 1.1, 0.55)
	K.seat(b, 0, yShoulder - 1.1, 3.3, nil, 1.0)
	b:P("RearBench", "Block", { 4.4, 0.45, 1.5 }, { 0, yShoulder - 0.88, 3.3 }, C.seat, "Fabric", nil, nil, "interior")
	b:P("RearBack", "Block", { 4.4, 1.9, 0.4 }, { 0, yShoulder + 0.15, 4.05 }, C.seat, "Fabric", { 12, 0, 0 }, nil, "interior")
	K.steering(b, -1.25, yShoulder + 0.65, zWsBase + 1.45)
	b:P("Cabin", "Block", { cabW - 0.3, 0.1, zRgBase - zWsBase }, { 0, yShoulder + 0.03, (zWsBase + zRgBase) / 2 }, C.interior, nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zRr }, length = L, width = W, height = yRoof + 0.35 }) })
end

G.samples = {
	{ id = "sedan_family", color = "#2f6fd6" },
}

return G
