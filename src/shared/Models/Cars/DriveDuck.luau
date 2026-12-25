--!nonstrict
-- "Quackmobile": a giant bath duck in sunglasses. The driver rides on its back in a swim ring.
-- VehicleService SPECS "duck": wheel r 1.6, x ±3.1, z ±3.5. Open top.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Quackmobile", category = "garage" }

function G.build(p)
	local col = p.color or "#ffd628"
	local acc = p.accent or "#ff821e"
	local rim = p.rim or "#ffffff"
	local dark = K.shade(col, 0.86)
	local b = K.new()
	local r, wx, wz = 1.6, 3.1, 3.5
	K.wheels(b, wx, r, 1.2, { { z = -wz }, { z = wz } }, { style = "offroad", rim = rim })
	-- chassis tub, fenders
	b:roundBoxX("Tub", { 4.9, 1.1, 10.4 }, { 0, 1.9, 0 }, 0.5, "#2b2d35")
	K.sym(function(sx)
		for _, z in { -wz, wz } do
			K.archLip(b, { x = sx * wx, y = r, z = z, R = r + 0.5, color = acc, width = 1.5, thick = 0.2, from = -82, to = 82, segments = 10 })
		end
		b:cylZ("SideStep", 3.0, 0.45, { sx * 2.9, 1.5, 0 }, K.C.chrome, "Metal")
	end)
	-- body
	b:P("Body", "Ellipsoid", { 6.6, 5.4, 11.4 }, { 0, 4.1, 0.3 }, col)
	b:P("Chest", "Ellipsoid", { 5.6, 5.2, 5.2 }, { 0, 4.5, -3.2 }, col)
	b:P("TailBase", "Ellipsoid", { 4.4, 2.8, 4.4 }, { 0, 5.2, 5.4 }, col, nil, { -28, 0, 0 })
	b:P("TailTip", "Ellipsoid", { 1.9, 1.3, 3.2 }, { 0, 7.0, 7.5 }, col, nil, { -48, 0, 0 })
	K.sym(function(sx)
		b:P("Wing", "Ellipsoid", { 1.1, 2.9, 5.6 }, { sx * 3.25, 4.7, 0.9 }, dark, nil, { -8, 0, sx * 10 })
		b:P("WingTip", "Ellipsoid", { 0.8, 1.6, 2.8 }, { sx * 3.45, 5.3, 3.5 }, dark, nil, { -26, 0, sx * 10 })
		b:P("Feather", "Ellipsoid", { 0.7, 0.8, 3.4 }, { sx * 3.6, 4.3, 1.6 }, K.shade(col, 0.76), nil, { -10, 0, sx * 10 })
	end)
	-- neck and head
	b:cylY("Neck", 2.0, 3.4, { 0, 6.9, -4.0 }, col)
	b:P("Head", "Ball", { 4.8, 4.8, 4.8 }, { 0, 9.0, -4.3 }, col)
	b:P("Collar", "Ellipsoid", { 4.0, 0.7, 4.0 }, { 0, 6.9, -4.0 }, acc)
	b:P("BowTieKnot", "Ball", { 0.6, 0.6, 0.6 }, { 0, 6.75, -6.05 }, "#17181c")
	K.sym(function(sx)
		b:P("BowTie", "Ellipsoid", { 1.3, 0.95, 0.4 }, { sx * 0.85, 6.75, -5.95 }, "#17181c", nil, { 0, 0, sx * 12 })
	end)
	b:P("BeakTop", "Ellipsoid", { 2.7, 0.75, 2.7 }, { 0, 8.45, -7.0 }, acc, nil, { 8, 0, 0 })
	b:P("BeakLow", "Ellipsoid", { 2.2, 0.55, 2.0 }, { 0, 7.95, -6.7 }, K.shade(acc, 0.85), nil, { -10, 0, 0 })
	b:P("Tongue", "Ellipsoid", { 1.2, 0.2, 1.4 }, { 0, 8.18, -6.8 }, "#e0405a")
	K.sym(function(sx)
		b:P("Nostril", "Ellipsoid", { 0.2, 0.14, 0.32 }, { sx * 0.45, 8.8, -7.4 }, K.shade(acc, 0.6))
		-- sunglasses; the lenses' shine is the headlight
		b:roundBoxX("Lens", { 1.95, 1.2, 0.35 }, { sx * 1.12, 9.65, -6.45 }, 0.16, "#101116")
		b:P("LensShine", "Block", { 0.9, 0.16, 0.06 }, { sx * 1.2 - 0.1, 9.95, -6.65 }, "#8fa7ff", "SmoothPlastic", { 0, 0, 24 })
		b:P("GlassesArm", "Block", { 0.16, 0.3, 2.9 }, { sx * 2.22, 9.75, -5.0 }, "#101116")
		b:cylZ("HeadlightPod", 0.7, 1.05, { sx * 1.7, 2.6, -5.35 }, K.C.chrome, "Metal")
		b:cylZ("Headlight", 0.14, 0.86, { sx * 1.7, 2.6, -5.74 }, K.C.head, "Neon")
		b:P("Taillight", "Block", { 0.9, 0.35, 0.12 }, { sx * 1.6, 1.95, 5.22 }, K.C.tail, "Neon")
		b:cylZ("Exhaust", 1.2, 0.6, { sx * 0.8, 1.45, 5.2 }, K.C.chrome, "Metal")
		b:cylZ("ExhaustIn", 1.22, 0.42, { sx * 0.8, 1.45, 5.21 }, K.C.black)
	end)
	b:P("Bridge", "Block", { 0.5, 0.22, 0.3 }, { 0, 9.9, -6.5 }, "#101116")
	for i, t in { { -0.45, -14 }, { 0, 0 }, { 0.45, 14 } } do -- hair tuft
		b:P("Tuft" .. i, "Ellipsoid", { 0.42, 1.6, 0.6 }, { t[1], 11.7, -4.0 }, dark, nil, { 24, 0, -t[2] })
	end
	-- swim ring round the driver
	local n, ringR = 12, 1.75
	for i = 0, n - 1 do
		local a = math.rad(i * 360 / n)
		b:P("SwimRing", "Cylinder", { 2 * ringR * math.tan(math.pi / n) + 0.18, 0.8, 0.8 }, { math.sin(a) * ringR, 6.65, 0.1 + math.cos(a) * ringR }, i % 2 == 0 and "#ffffff" or acc, nil, { 0, i * 360 / n, 0 })
	end
	b:P("RideSeat", "Ellipsoid", { 2.6, 0.8, 2.6 }, { 0, 6.35, 0.1 }, "#2b2d35", "Fabric")
	K.sym(function(sx)
		b:P("Rein", "Block", { 0.12, 0.12, 3.0 }, { sx * 1.0, 7.8, -1.5 }, "#6a3f22", "Fabric", { 14, sx * 6, 0 })
	end)
	-- luggage deck above the tail
	local dy = 6.75
	b:P("Deck", "Block", { 4.6, 0.18, 4.4 }, { 0, dy, 4.0 }, "#a87443", "WoodPlanks")
	K.sym(function(sx)
		b:P("DeckRail", "Block", { 0.16, 0.5, 4.4 }, { sx * 2.3, dy + 0.25, 4.0 }, K.C.chrome, "Metal")
		b:P("DeckPost", "Block", { 0.22, 1.8, 0.22 }, { sx * 1.9, dy - 0.8, 5.7 }, K.C.chrome, "Metal")
		b:P("WingSeat", "Block", { 1.7, 0.16, 1.9 }, { sx * 3.4, 6.2, 0.6 }, "#a87443", "WoodPlanks")
		b:P("WingSeatTrim", "Block", { 1.8, 0.1, 2.0 }, { sx * 3.4, 6.1, 0.6 }, acc)
		b:P("WingSeatPost", "Block", { 0.25, 1.3, 0.25 }, { sx * 3.5, 5.5, 0.6 }, K.C.chrome, "Metal")
	end)
	local top = dy + 0.1
	return b:spec(p.id, G.info.name, {
		meta = {
			wheelR = r, wheelX = wx, seatX = 0, seatY = 6.5, seatZ = 0.1,
			crateMounts = {
				{ -1.1, top, 2.95 }, { 1.1, top, 2.95 }, { -1.1, top, 5.05 }, { 1.1, top, 5.05 },
				{ -1.1, top + 1.95, 4.0 }, { 1.1, top + 1.95, 4.0 },
			},
			cargoSlots = { { -3.4, 6.28, 0.6 }, { 3.4, 6.28, 0.6 } },
		},
		dims = K.dims({ r = r, w = 1.2, track = wx, axles = { -wz, wz }, length = 11.4, width = 7.4, height = 11.4 }),
	})
end

G.samples = { { id = "drive_duck", color = "#ffd628", accent = "#ff821e" } }
return G
