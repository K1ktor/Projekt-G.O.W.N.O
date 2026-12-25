--!nonstrict
-- "Golden Throne": a toilet on a tiled bathroom floor with wheels. Open top, the driver sits on it.
-- VehicleService SPECS "throne": wheel r 1.3, x ±2.55, z ±2.6.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Golden Throne", category = "garage" }

function G.build(p)
	local col = p.color or "#ffc428"
	local acc = p.accent or "#963cdc"
	local rim = p.rim or "#ffd76a"
	local white = "#f6f6f2"
	local b = K.new()
	local r, wx, wz = 1.3, 2.55, 2.6
	K.wheels(b, wx, r, 1.0, { { z = -wz }, { z = wz } }, { style = "alloy5", rim = rim, rimRatio = 0.72 })
	-- bathroom floor: gold tray with checker tiles
	local zf, zr = -4.6, 4.8
	b:roundBoxX("Tray", { 3.9, 0.9, zr - zf }, { 0, 1.5, (zf + zr) / 2 }, 0.4, col, "SmoothPlastic")
	K.sym(function(sx)
		for _, z in { -wz, wz } do -- mudguards
			K.archLip(b, { x = sx * wx, y = r, z = z, R = r + 0.35, color = col, width = 1.25, thick = 0.16, from = -80, to = 80, segments = 9 })
			b:P("AxleArm", "Block", { 0.8, 0.3, 0.5 }, { sx * 1.95, r + 0.1, z }, K.C.steel, "Metal")
		end
		b:P("TrayTrim", "Block", { 0.1, 0.18, zr - zf - 0.8 }, { sx * 1.97, 1.72, (zf + zr) / 2 }, acc)
	end)
	local n = 8
	local step = (zr - zf - 0.9) / n
	for i = 0, n - 1 do
		for j = -1, 1 do
			b:P("Tile", "Block", { 1.2, 0.06, step - 0.04 }, { j * 1.24, 1.97, zf + 0.45 + (i + 0.5) * step }, (i + j) % 2 == 0 and white or "#2b2d35", "SmoothPlastic")
		end
	end
	-- royal rug around the foot of the bowl
	b:P("Rug", "Ellipsoid", { 3.6, 0.22, 4.4 }, { 0, 2.02, -0.6 }, acc, "Fabric")
	b:P("RugRing", "Ellipsoid", { 3.0, 0.26, 3.6 }, { 0, 2.03, -0.6 }, K.shade(acc, 1.35), "Fabric")
	-- bowl
	b:cylY("Foot", 0.5, 2.0, { 0, 2.3, 0.4 }, col)
	b:cylY("Neck", 1.2, 1.5, { 0, 2.8, 0.4 }, col)
	b:P("Bowl", "Ellipsoid", { 2.9, 2.4, 3.7 }, { 0, 3.45, 0 }, col)
	b:P("BowlRim", "Ellipsoid", { 3.1, 0.5, 3.9 }, { 0, 4.1, 0 }, white)
	b:P("Water", "Ellipsoid", { 1.9, 0.2, 2.5 }, { 0, 4.28, -0.1 }, "#4fc3ff", "Glass")
	b:P("SeatRing", "Ellipsoid", { 3.0, 0.34, 3.8 }, { 0, 4.22, 0 }, acc)
	b:P("Lid", "Ellipsoid", { 2.7, 3.4, 0.35 }, { 0, 5.85, 1.62 }, col, nil, { 9, 0, 0 })
	b:P("LidPad", "Ellipsoid", { 2.0, 2.6, 0.3 }, { 0, 5.85, 1.5 }, acc, "Fabric", { 9, 0, 0 })
	-- tank with flush handle and crown
	b:roundBoxZ("Tank", { 3.5, 3.0, 1.3 }, { 0, 5.0, 2.55 }, 0.3, col)
	b:roundBoxZ("TankLid", { 3.8, 0.4, 1.6 }, { 0, 6.65, 2.55 }, 0.18, white)
	b:P("TankLegs", "Block", { 2.0, 1.8, 0.9 }, { 0, 2.8, 2.5 }, K.shade(col, 0.8))
	b:cylX("FlushAxle", 0.4, 0.3, { 1.9, 6.0, 2.2 }, K.C.chrome, "Metal")
	b:P("FlushHandle", "Block", { 0.16, 0.2, 1.1 }, { 2.05, 5.9, 1.75 }, K.C.chrome, "Metal", { 10, 0, 0 })
	b:P("FlushKnob", "Ball", { 0.4, 0.4, 0.4 }, { 2.05, 5.8, 1.25 }, acc)
	b:P("Badge", "Ellipsoid", { 1.3, 1.3, 0.15 }, { 0, 5.0, 3.22 }, white)
	b:P("BadgeHeart", "Ellipsoid", { 0.8, 0.8, 0.18 }, { 0, 5.0, 3.25 }, acc)
	-- front: giant paper roll as a bumper, gold taps as headlight stalks
	b:cylX("PaperRoll", 3.0, 1.5, { 0, 1.75, zf - 0.75 }, white, "Fabric")
	b:cylX("PaperCore", 3.06, 0.6, { 0, 1.75, zf - 0.75 }, "#b98a55")
	b:P("PaperSheet", "Block", { 2.9, 1.1, 0.06 }, { 0, 1.35, zf - 1.5 }, white, "Fabric")
	K.sym(function(sx)
		b:P("RollArm", "Block", { 0.2, 0.4, 1.4 }, { sx * 1.68, 1.75, zf - 0.35 }, col, "Metal")
		b:cylY("TapPost", 1.4, 0.3, { sx * 1.45, 2.6, zf + 0.5 }, col, "Metal")
		b:P("TapHead", "Ball", { 0.8, 0.8, 0.8 }, { sx * 1.45, 3.3, zf + 0.45 }, col, "Metal")
		b:cylZ("Headlight", 0.14, 0.66, { sx * 1.45, 3.3, zf + 0.05 }, K.C.head, "Neon")
		b:P("Taillight", "Block", { 0.7, 0.3, 0.1 }, { sx * 1.35, 1.55, zr + 0.03 }, K.C.tail, "Neon")
		b:P("ArmRest", "Block", { 0.4, 0.25, 1.9 }, { sx * 1.75, 5.2, 0.7 }, col)
		b:P("ArmPost", "Block", { 0.3, 3.1, 0.3 }, { sx * 1.75, 3.55, 1.3 }, col)
		b:P("ArmBall", "Ball", { 0.55, 0.55, 0.55 }, { sx * 1.75, 5.25, -0.3 }, acc)
	end)
	-- steering: a plunger
	b:cylY("PlungerStick", 2.3, 0.18, { 0, 3.2, -2.6 }, "#c89b5a", "Wood")
	b:P("PlungerCup", "Ellipsoid", { 1.5, 0.9, 1.5 }, { 0, 4.45, -2.6 }, "#d23a2e")
	-- toilet brush as an antenna
	b:cylY("BrushStick", 3.2, 0.12, { -2.0, 3.6, 2.6 }, K.C.chrome, "Metal")
	b:P("BrushHead", "Ellipsoid", { 0.7, 1.2, 0.7 }, { -2.0, 5.4, 2.6 }, white, "Fabric")
	K.plate(b, 1.55, zr + 0.02, 1, 1.4)
	return b:spec(p.id, G.info.name, {
		meta = {
			wheelR = r, wheelX = wx, seatX = 0, seatY = 4.1, seatZ = 0.2, cargoSlots = {},
			crateMounts = { { 0.97, 2.0, 4.15 }, { -0.97, 2.0, 4.15 }, { 0, 6.85, 2.55 } },
		},
		dims = K.dims({ r = r, w = 1.0, track = wx, axles = { -wz, wz }, length = 10.2, width = 6.1, height = 7 }),
	})
end

G.samples = { { id = "drive_throne", color = "#ffc428", accent = "#963cdc" } }
return G
