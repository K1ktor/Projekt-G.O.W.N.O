--!nonstrict
-- "Bouncy Lowrider": a long 50s style convertible with tail fins, whitewalls, chrome and hydraulic pumps in the boot.
-- VehicleService SPECS "lowrider": wheel r 1.4, x ±2.95, z ±4.3. Open top.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Bouncy Lowrider", category = "garage" }

function G.build(p)
	local col = p.color or "#ff5aaa"
	local acc = p.accent or "#5ae6f0"
	local rim = p.rim or "#ffd23c"
	local cream = "#fff6e6"
	local chrome = K.C.chrome
	local b = K.new()
	local r, wx, wz = 1.4, 2.95, 4.3
	local zF, zR = -7.6, 7.8
	local R = r + 0.42
	local W = 6.9
	local yB, yT = 0.95, 3.0
	K.wheels(b, wx, r, 1.0, { { z = -wz }, { z = wz } }, { style = "sport", rim = rim, rimRatio = 0.62, caliper = acc })
	K.sym(function(sx)
		for _, z in { -wz, wz } do
			b:cylX("Whitewall", 0.05, 2 * r * 0.84, { sx * (wx + 0.53), r, z }, "#ffffff", nil, "wheel")
		end
	end)
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yT, zFront = zF + 0.4, zRear = zR - 0.3, color = col, arches = { { z = -wz, y = r, R = R }, { z = wz, y = r, R = R } } })
	-- rounded shoulders, hood, boot
	b:roundTopZ("Hood", { 5.4, 0.55, 4.9 }, { 0, yT + 0.2, -5.0 }, 0.4, col)
	b:roundTopZ("Boot", { 4.7, 0.5, 4.3 }, { 0, yT + 0.18, 5.35 }, 0.4, col)
	b:P("HoodSpear", "Block", { 0.22, 0.12, 4.2 }, { 0, yT + 0.5, -5.1 }, chrome, "Metal")
	b:P("HoodBall", "Ball", { 0.55, 0.55, 0.55 }, { 0, yT + 0.75, -7.1 }, acc)
	K.sym(function(sx)
		local xs = sx * W / 2
		b:cylZ("Shoulder", zR - zF - 1.2, 0.7, { sx * (W / 2 - 0.35), yT, 0 }, col)
		b:P("FenderNose", "Ball", { 0.75, 0.75, 0.75 }, { sx * (W / 2 - 0.37), yT, zF + 0.6 }, col)
		-- two-tone flash with chrome spear
		b:P("Flash", "Wedge", { 0.08, 1.05, 6.2 }, { xs, 2.25, 4.2 - 2.0 }, acc, nil, nil)
		b:P("Spear", "Block", { 0.1, 0.13, zR - zF - 1.6 }, { xs + sx * 0.02, 2.82, 0 }, chrome, "Metal")
		b:P("Sill", "Block", { 0.14, 0.22, 2 * (wz - R) - 0.1 }, { xs, yB + 0.12, 0 }, chrome, "Metal")
		for _, z in { -wz, wz } do
			K.archLip(b, { x = xs - sx * 0.05, y = r, z = z, R = R - 0.02, color = chrome, width = 0.2, thick = 0.1, segments = 11, mat = "Metal" })
		end
		-- tail fins with rocket lamps
		b:P("Fin", "Wedge", { 0.45, 1.6, 4.6 }, { sx * (W / 2 - 0.4), yT + 1.05, zR - 2.6 }, col)
		b:P("FinEdge", "Block", { 0.16, 0.12, 4.85 }, { sx * (W / 2 - 0.4), yT + 1.1, zR - 2.62 }, chrome, "Metal", { -19, 0, 0 })
		b:cylZ("FinPod", 1.1, 0.75, { sx * (W / 2 - 0.4), yT + 0.85, zR - 0.2 }, chrome, "Metal")
		b:cylZ("Taillight", 0.5, 0.56, { sx * (W / 2 - 0.4), yT + 0.85, zR + 0.45 }, K.C.tail, "Neon")
		b:cylZ("LowerTail", 0.12, 0.6, { sx * 2.2, 2.1, zR - 0.28 }, "#ff7a1a", "Neon")
		-- door
		b:P("DoorLine", "Block", { 0.05, 1.7, 0.06 }, { xs + sx * 0.02, 2.1, -1.7 }, K.shade(col, 0.55))
		b:P("DoorLine", "Block", { 0.05, 1.7, 0.06 }, { xs + sx * 0.02, 2.1, 1.7 }, K.shade(col, 0.55))
		K.handle(b, xs + sx * 0.03, 2.62, 1.2, sx)
		K.mirror(b, sx * 3.0, yT + 0.5, -2.0, sx, chrome)
		-- quad headlights
		for i, x in { 2.75, 1.95 } do
			K.roundLamp(b, { name = "Headlight" .. i, x = sx * x, y = 2.5, z = zF + 0.34, d = 0.62 })
		end
		b:P("BumperBullet", "Ellipsoid", { 0.8, 0.8, 1.2 }, { sx * 1.5, 1.35, zF - 0.1 }, chrome, "Metal")
		b:cylZ("Exhaust", 1.0, 0.42, { sx * 1.9, 0.95, zR }, chrome, "Metal")
		b:cylZ("ExhaustIn", 1.02, 0.28, { sx * 1.9, 0.95, zR + 0.01 }, K.C.black)
		-- fluffy dice
		b:P("Dice", "Block", { 0.42, 0.42, 0.42 }, { sx * 0.3, yT + 0.95 - sx * 0.12, -2.0 }, sx < 0 and "#ffffff" or acc, "Fabric", { 12, sx * 25, 10 })
	end)
	-- grille + bumpers
	b:P("GrilleBack", "Block", { 5.9, 0.9, 0.1 }, { 0, 1.85, zF + 0.37 }, K.C.black)
	for i = -7, 7 do
		b:P("GrilleTooth", "Block", { 0.13, 0.75, 0.1 }, { i * 0.36, 1.8, zF + 0.3 }, chrome, "Metal")
	end
	b:roundBoxX("BumperF", { 7.2, 0.5, 0.55 }, { 0, 1.2, zF + 0.1 }, 0.24, chrome, "Metal")
	b:roundBoxX("BumperR", { 7.2, 0.5, 0.55 }, { 0, 1.3, zR - 0.05 }, 0.24, chrome, "Metal")
	b:P("RearPanel", "Block", { 4.9, 0.75, 0.08 }, { 0, 2.35, zR - 0.28 }, acc)
	K.plate(b, 2.3, zR - 0.22, 1, 1.5)
	-- open cabin on top of the body: floor, door tops, cream bench seats
	b:P("CabinFloor", "Block", { 6.0, 0.06, 5.6 }, { 0, yT + 0.03, 0.3 }, "#3b2030", "Fabric", nil, nil, "interior")
	K.sym(function(sx)
		b:roundBoxZ("DoorTop", { 0.5, 0.75, 5.6 }, { sx * 3.05, yT + 0.3, 0.3 }, 0.22, col)
		b:P("DoorCard", "Block", { 0.08, 0.6, 5.2 }, { sx * 2.78, yT + 0.3, 0.3 }, acc, "Fabric", nil, nil, "interior")
	end)
	b:roundBoxX("BenchF", { 5.3, 0.55, 1.7 }, { 0, yT + 0.25, 0.35 }, 0.22, cream, "Fabric")
	b:roundBoxX("BackF", { 5.3, 1.7, 0.5 }, { 0, yT + 1.15, 1.35 }, 0.22, cream, "Fabric")
	b:roundBoxX("BenchR", { 5.3, 0.55, 1.3 }, { 0, yT + 0.25, 2.3 }, 0.22, cream, "Fabric")
	for i = -4, 4 do
		b:P("Piping", "Block", { 0.06, 1.55, 0.06 }, { i * 0.58, yT + 1.15, 1.09 }, acc, "Fabric", nil, nil, "interior")
	end
	b:roundBoxX("Dash", { 5.7, 0.7, 0.8 }, { 0, yT + 0.45, -2.35 }, 0.3, acc)
	b:cylX("DashTrim", 5.5, 0.12, { 0, yT + 0.5, -1.93 }, chrome, "Metal")
	K.steering(b, -1.3, yT + 1.05, -1.35, 1.05)
	-- wraparound windshield
	K.glass(b, "Windshield", { 5.7, 1.55, 0.1 }, { 0, yT + 1.35, -2.35 }, { 22, 0, 0 }, "#7fd0e8")
	b:P("WindshieldTop", "Block", { 5.9, 0.14, 0.16 }, { 0, yT + 2.08, -2.05 }, chrome, "Metal", { 22, 0, 0 })
	K.sym(function(sx)
		b:P("WindshieldPost", "Block", { 0.14, 1.65, 0.16 }, { sx * 2.88, yT + 1.35, -2.35 }, chrome, "Metal", { 22, 0, 0 })
	end)
	-- hydraulic pumps glowing behind the seats, crates on the boot
	K.sym(function(sx)
		b:cylX("Pump", 1.4, 0.6, { sx * 1.7, yT + 0.6, 3.3 }, chrome, "Metal")
		b:cylX("PumpGlow", 0.16, 0.66, { sx * 1.7, yT + 0.6, 3.3 }, acc, "Neon")
	end)
	local deck = yT + 0.43
	return b:spec(p.id, G.info.name, {
		meta = {
			wheelR = r, wheelX = wx, seatX = -1.3, seatY = yT + 0.45, seatZ = 0.35, cargoSlots = {},
			crateMounts = { { -1.05, deck, 4.7 }, { 1.05, deck, 4.7 }, { -1.05, deck, 6.75 }, { 1.05, deck, 6.75 } },
		},
		dims = K.dims({ r = r, w = 1.0, track = wx, axles = { -wz, wz }, length = zR - zF, width = W, height = yT + 2.2 }),
	})
end

G.samples = { { id = "drive_lowrider", color = "#ff5aaa", accent = "#5ae6f0" } }
return G
