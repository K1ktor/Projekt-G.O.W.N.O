--!nonstrict
-- "Runaway Cart": a supermarket trolley. The driver sits in the wire basket, one crate in front of them, one on the
-- rack behind, two fire extinguishers as engines. VehicleService SPECS "cart": wheel r 1, x ±1.55, z ±2.3.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Runaway Cart", category = "garage" }

function G.build(p)
	local col = p.color or "#e63c3c"
	local acc = p.accent or "#ffd23c"
	local rim = p.rim or "#aab2be"
	local wire = "#c9d0d8"
	local b = K.new()
	local r, wx, wz = 1, 1.55, 2.3
	K.wheels(b, wx, r, 0.5, { { z = -wz }, { z = wz } }, { style = "steel", rim = rim, hubcap = rim })
	K.sym(function(sx)
		for _, z in { -wz, wz } do -- caster forks
			b:P("Fork", "Block", { 0.12, 1.5, 0.4 }, { sx * 1.2, 1.5, z }, wire, "Metal", { z < 0 and -14 or 14, 0, 0 })
			b:P("ForkCap", "Block", { 0.7, 0.2, 0.7 }, { sx * 1.35, 2.22, z }, col)
		end
		b:cylZ("LowerRail", 6.4, 0.24, { sx * 1.25, 1.35, 0 }, wire, "Metal")
		b:cylZ("FloorRail", 6.6, 0.26, { sx * 1.6, 2.2, -0.2 }, wire, "Metal")
	end)
	for i = -2, 2 do
		b:cylX("ShelfBar", 2.5, 0.12, { 0, 1.35, i * 1.2 }, wire, "Metal")
	end
	-- basket: sides lean outwards
	local y0, y1, zf, zr = 2.3, 4.3, -3.5, 2.7
	b:P("Floor", "Block", { 3.2, 0.1, zr - zf }, { 0, y0, (zf + zr) / 2 }, "#8d959e", "DiamondPlate")
	local lean = 9
	K.sym(function(sx)
		for k = 0, 4 do
			local t = k / 4
			b:cylZ("SideWire", zr - zf + 0.3, k == 4 and 0.24 or 0.1, { sx * (1.65 + 0.32 * t), y0 + (y1 - y0) * t, (zf + zr) / 2 }, wire, "Metal")
		end
		for i = 0, 10 do
			b:P("SideRib", "Block", { 0.09, y1 - y0 + 0.05, 0.09 }, { sx * 1.81, (y0 + y1) / 2, zf + (zr - zf) * i / 10 }, wire, "Metal", { 0, 0, -sx * lean })
		end
		-- plastic corner bumpers
		b:P("Bumper", "Ball", { 0.75, 0.75, 0.75 }, { sx * 1.85, y0 + 0.1, zf - 0.05 }, col)
		b:P("CornerCap", "Ball", { 0.5, 0.5, 0.5 }, { sx * 1.97, y1, zf - 0.1 }, col)
		b:P("CornerCap", "Ball", { 0.5, 0.5, 0.5 }, { sx * 1.97, y1, zr + 0.1 }, col)
	end)
	for _, z in { zf, zr } do
		for k = 0, 4 do
			b:cylX("EndWire", 3.3 + 0.64 * k / 4, k == 4 and 0.24 or 0.1, { 0, y0 + (y1 - y0) * k / 4, z }, wire, "Metal")
		end
		for i = -3, 3 do
			b:P("EndRib", "Block", { 0.09, y1 - y0, 0.09 }, { i * 0.52, (y0 + y1) / 2, z }, wire, "Metal", { 0, 0, -i * 2.6 })
		end
	end
	-- shop sign on the nose, tape-on headlights
	b:roundBoxX("Sign", { 2.7, 1.1, 0.3 }, { 0, 3.4, zf - 0.2 }, 0.14, col)
	b:P("SignFace", "Block", { 2.4, 0.8, 0.06 }, { 0, 3.4, zf - 0.36 }, "#ffffff")
	b:P("SignText", "Block", { 1.7, 0.22, 0.05 }, { 0, 3.53, zf - 0.39 }, col)
	b:P("SignText2", "Block", { 1.2, 0.16, 0.05 }, { 0, 3.2, zf - 0.39 }, acc)
	K.sym(function(sx)
		b:cylZ("TorchBody", 0.9, 0.42, { sx * 1.25, 2.55, zf - 0.4 }, K.C.black)
		b:cylZ("Headlight", 0.12, 0.56, { sx * 1.25, 2.55, zf - 0.86 }, K.C.head, "Neon")
		b:P("Tape", "Block", { 0.5, 0.5, 0.2 }, { sx * 1.25, 2.55, zf - 0.3 }, "#b4b8bd")
	end)
	-- push handle behind the driver
	K.sym(function(sx)
		b:P("HandleArm", "Block", { 0.16, 0.16, 1.4 }, { sx * 1.7, 4.65, zr + 0.55 }, wire, "Metal", { -30, 0, 0 })
	end)
	b:cylX("Handle", 3.5, 0.36, { 0, 5.0, zr + 1.15 }, acc)
	K.sym(function(sx)
		b:cylX("HandleGrip", 0.5, 0.44, { sx * 1.55, 5.0, zr + 1.15 }, col)
	end)
	-- flag on a mop stick
	b:cylY("MopStick", 5.2, 0.12, { -1.7, 6.4, zr + 0.1 }, "#c89b5a", "Wood")
	b:P("Flag", "Wedge", { 0.06, 1.0, 1.7 }, { -1.7, 8.4, zr + 1.0 }, acc, nil, { 0, 180, 0 })
	-- crate rack and the two extinguishers
	b:P("Rack", "Block", { 2.4, 0.12, 2.1 }, { 0, 2.55, zr + 1.3 }, "#8d959e", "DiamondPlate")
	b:P("RackBrace", "Block", { 2.2, 0.12, 2.0 }, { 0, 2.0, zr + 1.0 }, wire, "Metal", { -32, 0, 0 })
	local puffs = {}
	K.sym(function(sx)
		local x, y, z = sx * 1.75, 2.3, zr + 1.0
		b:cylZ("Extinguisher", 2.0, 0.95, { x, y, z }, "#d8202c")
		b:P("ExtDome", "Ball", { 0.95, 0.95, 0.95 }, { x, y, z - 1.0 }, "#d8202c")
		b:cylZ("ExtLabel", 0.7, 0.98, { x, y, z - 0.1 }, "#f5f5f5")
		b:cylZ("ExtNeck", 0.4, 0.5, { x, y, z + 1.15 }, K.C.black, "Metal")
		b:cylZ("ExtHorn", 0.6, 0.72, { x, y, z + 1.6 }, "#26272d")
		b:cylZ("ExtHornIn", 0.62, 0.54, { x, y, z + 1.62 }, "#0d0d10")
		b:P("ExtStrap", "Block", { 1.02, 1.02, 0.16 }, { x, y, z + 0.6 }, "#5c6068", "Metal")
		b:P("Taillight", "Block", { 0.34, 0.24, 0.1 }, { sx * 1.0, 2.75, zr + 2.38 }, K.C.tail, "Neon")
		table.insert(puffs, { x, y, z + 2 })
	end)
	-- cushion made of the shop's own bags
	b:P("Cushion", "Ellipsoid", { 2.4, 0.9, 2.2 }, { 0, 2.55, 1.0 }, acc, "Fabric")
	return b:spec(p.id, G.info.name, {
		meta = {
			wheelR = r, wheelX = wx, seatX = 0, seatY = 2.6, seatZ = 1.0, puffs = puffs, cargoSlots = {},
			crateMounts = { { 0, y0 + 0.06, -2.2 }, { 0, 2.62, zr + 1.3 } },
		},
		dims = K.dims({ r = r, w = 0.5, track = wx, axles = { -wz, wz }, length = 8.6, width = 4.2, height = 5.2 }),
	})
end

G.samples = { { id = "drive_cart", color = "#e63c3c" } }
return G
