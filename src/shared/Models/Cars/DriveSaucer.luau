--!nonstrict
-- "Totally Not A UFO": a flying saucer with a fake number plate and a "just a car" bumper sticker. Its physical wheels
-- (VehicleService SPECS "saucer": r 1.5, x ±2.9, z ±3.2) are invisible: meta.hover.
-- Glass dome: inside top y 8.6, seated head top about 7.6.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Totally Not A UFO", category = "garage" }

function G.build(p)
	local col = p.color or "#afb9cd"
	local acc = p.accent or "#5aff8c"
	local rim = p.rim or "#ff5ad2"
	local dark = "#23262f"
	local b = K.new()
	local y = 3.0 -- rim of the disc
	local function disc(n, d, h, cy, c, m, t)
		b:P(n, "Ellipsoid", { d, h, d }, { 0, cy, 0 }, c, m, nil, t)
	end
	disc("HullTop", 11.6, 2.4, y, col, "Metal")
	disc("HullLow", 10.4, 3.0, y - 0.35, K.shade(col, 0.55), "Metal")
	b:cylY("RimBand", 0.5, 11.7, { 0, y, 0 }, dark, "Metal")
	b:cylY("RimGlow", 0.16, 11.82, { 0, y, 0 }, acc, "Neon")
	b:cylY("Deck", 0.2, 9.4, { 0, y + 0.85, 0 }, K.shade(col, 0.8), "DiamondPlate")
	b:cylY("DeckEdge", 0.26, 9.6, { 0, y + 0.75, 0 }, dark, "Metal")
	-- running lights around the rim
	for i = 0, 15 do
		local a = math.rad(i * 22.5 + 11.25)
		b:P("RimLight", "Ball", { 0.55, 0.55, 0.55 }, { math.sin(a) * 5.75, y - 0.32, math.cos(a) * 5.75 }, i % 2 == 0 and rim or "#ffffff", "Neon")
	end
	for i = 0, 7 do -- hull panels
		local a = i * 45 + 22.5
		local ar = math.rad(a)
		b:P("Panel", "Block", { 0.1, 0.1, 1.9 }, { math.sin(ar) * 4.1, y - 1.2, math.cos(ar) * 4.1 }, dark, "Metal", { 0, a, 0 })
	end
	-- hover engine
	b:cylY("EngineRing", 0.4, 5.4, { 0, y - 1.75, 0 }, dark, "Metal")
	b:cylY("EngineGlow", 0.42, 4.5, { 0, y - 1.8, 0 }, acc, "Neon")
	b:cylY("EngineCore", 0.44, 2.2, { 0, y - 1.85, 0 }, "#ffffff", "Neon")
	b:cylY("Haze", 0.85, 5.0, { 0, y - 2.45, 0 }, acc, "Neon").t = 0.82
	-- cockpit
	b:cylY("DomeCollar", 0.5, 6.0, { 0, y + 1.1, 0 }, dark, "Metal")
	b:cylY("DomeCollarGlow", 0.12, 6.1, { 0, y + 1.25, 0 }, rim, "Neon")
	b:P("Dome", "Ellipsoid", { 5.8, 8.6, 5.8 }, { 0, y + 1.3, 0 }, "#a8f0ff", "Glass", nil, 0.62, "glass")
	b:cylY("CabinFloor", 0.1, 5.6, { 0, y + 1.38, 0 }, "#30343f", "Fabric", "interior")
	K.seat(b, 0, y + 1.1, 0.3, K.shade(acc, 0.5), 1.05)
	b:roundBoxX("Console", { 3.2, 0.9, 0.7 }, { 0, y + 1.8, -1.9 }, 0.25, col, "SmoothPlastic", "interior")
	for i = -2, 2 do
		b:P("Button", "Ball", { 0.3, 0.3, 0.3 }, { i * 0.55, y + 2.3, -1.85 }, ({ rim, "#ffd23c", acc, "#5ab4ff", rim })[i + 3], "Neon")
	end
	b:cylY("Antenna", 1.2, 0.12, { 0, y + 6.1, 0 }, K.C.chrome, "Metal")
	b:P("AntennaBall", "Ball", { 0.6, 0.6, 0.6 }, { 0, y + 6.9, 0 }, rim, "Neon")
	-- disguise: car headlights, plate, wing mirrors, bumper sticker
	K.sym(function(sx)
		b:cylZ("HeadlightPod", 0.9, 0.95, { sx * 2.2, y, -5.35 }, K.C.chrome, "Metal")
		b:cylZ("Headlight", 0.14, 0.78, { sx * 2.2, y, -5.84 }, K.C.head, "Neon")
		b:P("Taillight", "Block", { 1.0, 0.34, 0.2 }, { sx * 2.2, y, 5.45 }, K.C.tail, "Neon")
		K.mirror(b, sx * 5.0, y + 0.9, -2.2, sx, col)
	end)
	b:P("PlateArm", "Block", { 1.0, 0.2, 0.5 }, { 0, y, -5.9 }, dark, "Metal")
	K.plate(b, y, -6.12, -1, 1.9)
	K.plate(b, y, 5.92, 1, 1.9)
	b:P("Sticker", "Block", { 1.5, 0.05, 0.6 }, { 3.0, y + 0.97, 2.6 }, "#ffffff", nil, { 0, 49, 0 })
	-- crates and passengers sit around the dome
	local spots = {}
	for i = 0, 9 do
		local a = math.rad(i * 36 + 18)
		table.insert(spots, { math.sin(a) * 4.15, y + 0.95, math.cos(a) * 4.15 })
	end
	-- the 3 spots behind the driver are for stolen influencers
	local crates = { spots[9], spots[3], spots[8], spots[4], spots[7], spots[5], spots[6] }
	return b:spec(p.id, G.info.name, {
		meta = { hover = true, wheelR = 1.5, wheelX = 2.9, seatX = 0, seatY = y + 1.4, seatZ = 0.3, crateMounts = crates, cargoSlots = { spots[1], spots[10], spots[2] } },
		dims = K.dims({ r = 1.5, w = 1.2, track = 2.9, axles = { -3.2, 3.2 }, length = 10.5, width = 10.5, height = 9 }),
	})
end

G.samples = { { id = "drive_saucer", color = "#afb9cd", accent = "#5aff8c" } }
return G
