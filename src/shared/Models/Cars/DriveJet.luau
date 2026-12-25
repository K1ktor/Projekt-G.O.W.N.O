--!nonstrict
-- "Grounded Jet": a private jet that lost its licence. Clipped wings held together with duct tape, open cockpit,
-- crates on the wings. VehicleService SPECS "jet": wheel r 1.5, x ±2.7, z ±5.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Grounded Jet", category = "garage" }

function G.build(p)
	local col = p.color or "#f5f5fa"
	local acc = p.accent or "#dc283c"
	local rim = p.rim or "#aab2be"
	local tape = "#a9adb3"
	local glass = "#1d2a38"
	local b = K.new()
	local r, wx, wz = 1.5, 2.7, 5
	K.wheels(b, wx, r, 1.0, { { z = -wz }, { z = wz } }, { style = "alloy5", rim = rim })
	K.sym(function(sx)
		for _, z in { -wz, wz } do
			b:P("GearLeg", "Block", { 0.35, 1.7, 0.6 }, { sx * 1.95, 2.2, z }, K.C.steel, "Metal", { 0, 0, -sx * 16 })
			K.archLip(b, { x = sx * wx, y = r, z = z, R = r + 0.4, color = col, width = 1.2, thick = 0.16, from = -70, to = 70, segments = 8 })
		end
	end)
	-- fuselage along Z: nose, tube, tapered tail
	local cy, d = 4.0, 4.6
	b:cylZ("Tube", 11.4, d, { 0, cy, 0.4 }, col)
	b:P("Nose", "Ellipsoid", { d, d, 6.4 }, { 0, cy, -5.3 }, col)
	b:P("NoseTip", "Ellipsoid", { 1.7, 1.7, 1.5 }, { 0, cy, -8.0 }, acc)
	b:P("Tail", "Ellipsoid", { d, d, 8.4 }, { 0, cy, 6.1 }, col)
	b:cylZ("Belly", 11.0, 2.8, { 0, cy - 1.25, 0.3 }, K.shade(col, 0.72))
	K.sym(function(sx)
		local x = sx * (d / 2 + 0.01)
		b:P("Stripe", "Block", { 0.08, 0.34, 11.2 }, { x - sx * 0.05, cy - 0.35, 0.4 }, acc)
		b:P("Stripe2", "Block", { 0.08, 0.1, 11.2 }, { x - sx * 0.07, cy - 0.68, 0.4 }, "#e6b93c", "Metal")
		for i = 0, 6 do
			b:P("WindowFrame", "Ellipsoid", { 0.14, 1.0, 0.8 }, { sx * (d / 2 - 0.09), cy + 0.62, -1.9 + i * 1.15 }, "#c9ced6", "Metal")
			b:P("Window", "Ellipsoid", { 0.18, 0.78, 0.58 }, { sx * (d / 2 - 0.08), cy + 0.62, -1.9 + i * 1.15 }, glass, "Glass")
		end
		b:P("DoorLine", "Block", { 0.06, 2.4, 0.06 }, { x, cy + 0.1, -2.6 }, K.shade(col, 0.6))
		-- landing lights in the nose
		b:cylZ("HeadlightPod", 0.8, 0.8, { sx * 1.3, cy - 1.55, -6.9 }, K.C.chrome, "Metal")
		b:cylZ("Headlight", 0.14, 0.64, { sx * 1.3, cy - 1.55, -7.34 }, K.C.head, "Neon")
	end)
	-- googly eyes and a shark smile on the surface of the nose
	local function noseZ(x, y)
		return -5.3 - 3.2 * math.sqrt(math.max(0, 1 - (x * x + y * y) / (d * d / 4)))
	end
	K.sym(function(sx)
		b:P("Eye", "Ball", { 1.2, 1.2, 1.2 }, { sx * 0.85, cy + 1.3, noseZ(0.85, 1.3) }, "#ffffff")
		b:P("Pupil", "Ball", { 0.62, 0.62, 0.62 }, { sx * 0.8, cy + 1.3 + sx * 0.12, noseZ(0.85, 1.3) - 0.36 }, "#101116")
		for i = 0, 5 do
			local x = 0.18 + i * 0.34
			local y = -0.95 + i * 0.11
			local yaw = -sx * math.deg(math.atan(x / 2.3 * 1.5))
			b:P("Mouth", "Block", { 0.44, 0.5, 0.2 }, { sx * x, cy + y, noseZ(x, y) }, "#7a1420", nil, { 0, yaw, 0 })
			b:P("Tooth", "Block", { 0.24, 0.24, 0.2 }, { sx * x, cy + y + 0.16, noseZ(x, y) - 0.06 }, "#ffffff", nil, { 0, yaw, 45 })
		end
	end)
	-- open cockpit
	local top = cy + d / 2
	b:P("CockpitRim", "Ellipsoid", { 3.3, 0.5, 4.2 }, { 0, top - 0.12, -2.9 }, acc)
	b:P("Cockpit", "Ellipsoid", { 2.8, 0.54, 3.6 }, { 0, top - 0.08, -2.9 }, "#1c1d23", "Fabric")
	K.glass(b, "Windshield", { 2.5, 1.5, 0.1 }, { 0, top + 0.65, -4.75 }, { 32, 0, 0 }, "#7fd0e8")
	K.sym(function(sx)
		b:P("WindshieldPost", "Block", { 0.14, 1.6, 0.16 }, { sx * 1.27, top + 0.65, -4.75 }, K.C.chrome, "Metal", { 32, 0, 0 })
	end)
	b:P("SeatBack", "Block", { 1.7, 2.1, 0.45 }, { 0, top + 0.9, -1.75 }, "#7a4a2a", "Fabric", { 10, 0, 0 })
	b:P("Yoke", "Block", { 1.3, 0.16, 0.16 }, { 0, top + 0.75, -4.0 }, K.C.black)
	-- clipped wings: a straight slab, the missing tips closed with duct tape
	local wy = 3.3
	K.sym(function(sx)
		b:P("Wing", "Block", { 4.9, 0.34, 4.6 }, { sx * 4.4, wy, 1.4 }, col)
		b:cylX("WingFront", 4.9, 0.44, { sx * 4.4, wy, -0.9 }, acc)
		b:P("WingFlap", "Block", { 4.6, 0.2, 0.7 }, { sx * 4.4, wy - 0.06, 3.95 }, K.shade(col, 0.72), nil, { 10, 0, 0 })
		b:P("WingRoot", "Ellipsoid", { 2.4, 1.3, 5.6 }, { sx * 2.2, wy, 1.4 }, col)
		for i = 0, 3 do
			b:P("Tape", "Block", { 0.5, 0.42, 1.05 }, { sx * (6.72 + (i % 2) * 0.12), wy, -0.25 + i * 1.12 }, i % 2 == 0 and tape or K.shade(tape, 0.85), "Fabric", { 0, sx * (i * 9 - 12), 0 })
		end
		b:P("NavLight", "Ball", { 0.45, 0.45, 0.45 }, { sx * 6.85, wy + 0.25, -0.75 }, sx < 0 and "#ff2233" or "#28e65a", "Neon")
		b:P("TapeCross", "Block", { 0.45, 0.05, 2.2 }, { sx * 5.0, wy + 0.19, 1.6 }, tape, "Fabric", { 0, 38, 0 })
		b:P("TapeCross", "Block", { 0.45, 0.05, 2.2 }, { sx * 5.0, wy + 0.2, 1.6 }, tape, "Fabric", { 0, -38, 0 })
	end)
	-- engines on the tail
	local nozzles = {}
	K.sym(function(sx)
		local x, y, z = sx * 3.1, 4.9, 6.0
		b:P("Pylon", "Block", { 1.6, 0.35, 2.0 }, { sx * 2.0, y - 0.1, z }, col)
		b:cylZ("Engine", 3.4, 1.9, { x, y, z }, col)
		b:cylZ("EngineLip", 0.4, 2.0, { x, y, z - 1.7 }, K.C.chrome, "Metal")
		b:cylZ("EngineIn", 0.42, 1.6, { x, y, z - 1.72 }, "#15161b")
		for i = 0, 5 do
			b:P("Fan", "Block", { 0.16, 1.5, 0.05 }, { x, y, z - 1.95 }, K.C.steel, "Metal", { 0, 0, i * 30 })
		end
		b:cylZ("EngineBand", 0.5, 1.96, { x, y, z + 0.4 }, acc)
		b:cylZ("EngineNozzle", 0.8, 1.45, { x, y, z + 1.9 }, "#4a4d56", "Metal")
		table.insert(nozzles, { x, y, z + 2.3 })
	end)
	-- fin and tailplane
	b:P("Fin", "Wedge", { 0.4, 4.0, 3.6 }, { 0, 7.7, 7.3 }, acc)
	b:P("FinBlock", "Block", { 0.4, 4.0, 1.2 }, { 0, 7.7, 9.7 }, acc)
	b:P("FinMark", "Ellipsoid", { 0.5, 1.5, 1.5 }, { 0, 8.3, 9.2 }, "#ffffff")
	b:P("FinNo", "Block", { 0.54, 0.26, 1.2 }, { 0, 8.3, 9.2 }, acc, nil, { 45, 0, 0 })
	b:P("Tailplane", "Block", { 7.0, 0.26, 1.7 }, { 0, 9.8, 9.5 }, col)
	b:cylX("TailplaneFront", 7.0, 0.34, { 0, 9.8, 8.65 }, acc)
	K.sym(function(sx)
		b:P("Taillight", "Block", { 0.7, 0.24, 0.12 }, { sx * 3.0, 9.8, 10.4 }, K.C.tail, "Neon")
	end)
	local wt = wy + 0.18
	local crates = {}
	for _, z in { 0.25, 2.5 } do
		for _, x in { 3.75, 5.85 } do
			table.insert(crates, { -x, wt, z })
			table.insert(crates, { x, wt, z })
		end
	end
	table.insert(crates, { -3.1, 5.9, 5.6 })
	table.insert(crates, { 3.1, 5.9, 5.6 })
	return b:spec(p.id, G.info.name, {
		meta = {
			wheelR = r, wheelX = wx, seatX = 0, seatY = top - 0.35, seatZ = -2.7, nozzles = nozzles, crateMounts = crates,
			cargoSlots = { { 0, top, -0.4 }, { 0, top, 1.4 }, { 0, top, 3.2 }, { 0, top - 0.1, 5.0 } },
		},
		dims = K.dims({ r = r, w = 1.0, track = wx, axles = { -wz, wz }, length = 17, width = 6.4, height = 10 }),
	})
end

G.samples = { { id = "drive_jet", color = "#f5f5fa", accent = "#dc283c" } }
return G
