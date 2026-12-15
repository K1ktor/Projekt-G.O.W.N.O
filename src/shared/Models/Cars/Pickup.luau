--!nonstrict
-- "Ranch Pickup" — full-size crew-cab pickup with an open bed. Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Ranch Pickup", category = "pickup" }

-- Side wall / block with round wheel-arch cut-outs at any x (like K.lowerBody, but offset + optional well).
-- o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, mat, name, slices, well={x,w,color}?}
local function archBlock(b, o)
	local slices = o.slices or 11
	local name = o.name or "ArchBlock"
	local function block(z0, z1, yb)
		if z1 - z0 > 0.001 and o.y1 - yb > 0.001 then
			b:P(name, "Block", { o.w, o.y1 - yb, z1 - z0 }, { o.x, (o.y1 + yb) / 2, (z0 + z1) / 2 }, o.color, o.mat)
		end
	end
	local cursor = o.z0
	for _, a in ipairs(o.arches) do
		local R = a.R
		block(cursor, a.z - R, o.y0)
		for i = 0, slices - 1 do
			local z0 = a.z - R + i * 2 * R / slices
			local z1 = z0 + 2 * R / slices
			local zi = math.min(math.abs(z0 - a.z), math.abs(z1 - a.z))
			local zm = (z0 < a.z and z1 > a.z) and 0 or zi
			local yb = math.max(a.y + math.sqrt(math.max(0, R * R - zm * zm)), o.y0)
			block(z0, z1, math.min(yb, o.y1))
		end
		if o.well then
			local top = math.min(a.y + R, o.y1) - 0.03
			local bot = a.y - 0.6
			b:P(name .. "Well", "Block", { o.well.w, top - bot, 2 * R - 0.06 }, { o.well.x, (top + bot) / 2, a.z }, o.well.color or "#0d0d10")
		end
		cursor = a.z + R
	end
	block(cursor, o.z1, o.y0)
end

function G.build(p)
	local col = p.color or "#c8102e"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.78)
	local liner = "#26272c" -- bed liner
	-- ===== manifest (studs) =====
	local W, L = 7.0, 18.5
	local r, ww = 1.65, 1.25
	local zF, zR = -5.6, 5.9 -- wheelbase 11.5
	local track = W / 2 - ww / 2 + 0.15 -- tyres flush with the fender flares
	local R = r + 0.3
	local yB, yBelt, yHood = 1.35, 3.7, 4.45 -- sill bottom / top of lower body / hood + window line
	local zNose, zFace = -9.25, -8.95 -- bumper front / body front face
	local zCabBack = 1.65
	local zBed0, zBed1 = 1.9, 9.05 -- bed walls (front, rear)
	local yFloor, yRail = 2.6, 4.25 -- bed floor top / top of bed walls (cap above)
	local wallW = 0.35
	local cabW, yRoof = 6.1, 6.35
	local zWsBase, zWsTop, zRgTop, zRgBase = -3.85, -2.3, 1.3, 1.45

	-- ===== wheels (offroad tyres, black rims) =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = "offroad", rim = "#2a2b30", hub = "#3a3c42" })

	-- ===== front half: lower body + shoulder/hood =====
	K.lowerBody(b, { w = W, yBottom = yB, yTop = yBelt, zFront = zFace, zRear = zCabBack, color = col, slices = 11, arches = { { z = zF, y = r, R = R } } })
	b:roundTopZ("Shoulder", { W, yHood - yBelt, zCabBack - zFace }, { 0, (yHood + yBelt) / 2, (zCabBack + zFace) / 2 }, 0.22, col)
	-- hood power dome + creases
	b:P("HoodDome", "Block", { 3.2, 0.14, 4.6 }, { 0, yHood + 0.07, -6.55 }, col)
	K.sym(function(sx)
		b:chamferZ("HoodDomeCh", sx, 4.6, 0.25, 0.14, { sx * 1.85, yHood, -6.55 }, col)
		b:P("HoodCrease", "Block", { 0.06, 0.03, 4.8 }, { sx * 2.55, yHood + 0.01, -6.4 }, dark)
	end)
	K.sym(function(sx)
		b:P("Wiper", "Block", { 2.0, 0.06, 0.08 }, { sx * 1.3 - 0.4, yHood + 0.12, zWsBase + 0.05 }, C.black, nil, { 0, 0, sx * 4 })
	end)

	-- ===== front face: big grille, headlights, bumper =====
	local yG, gW, gH = 3.3, 4.3, 1.85
	b:P("GrilleBack", "Block", { gW, gH, 0.12 }, { 0, yG, zFace - 0.04 }, C.black)
	for i = -2, 2 do
		b:P("GrilleBar", "Block", { gW - 0.2, 0.1, 0.08 }, { 0, yG + i * 0.34, zFace - 0.12 }, C.trim)
	end
	b:P("GrilleMidBar", "Block", { gW - 0.1, 0.32, 0.12 }, { 0, yG + 0.05, zFace - 0.17 }, C.chrome, "Metal")
	b:P("GrilleFrameT", "Block", { gW + 0.3, 0.18, 0.18 }, { 0, yG + gH / 2 + 0.05, zFace - 0.1 }, C.chrome, "Metal")
	b:P("GrilleFrameB", "Block", { gW + 0.3, 0.18, 0.18 }, { 0, yG - gH / 2 - 0.05, zFace - 0.1 }, C.chrome, "Metal")
	K.sym(function(sx)
		b:P("GrilleFrameS", "Block", { 0.18, gH + 0.28, 0.18 }, { sx * (gW / 2 + 0.06), yG, zFace - 0.1 }, C.chrome, "Metal")
	end)
	b:cylZ("Badge", 0.1, 0.55, { 0, yG + 0.05, zFace - 0.26 }, C.black)
	K.sym(function(sx)
		K.lamp(b, { name = "Headlight", x = sx * 2.92, y = 3.85, z = zFace - 0.04, w = 0.95, h = 0.62, dir = -1 })
		b:P("HeadlightSplit", "Block", { 0.1, 0.62, 0.06 }, { sx * 2.75, 3.85, zFace - 0.14 }, C.chrome, "Metal")
		b:P("Indicator", "Block", { 0.95, 0.2, 0.1 }, { sx * 2.92, 3.32, zFace - 0.07 }, C.amber, "Neon")
		b:P("IndicatorHousing", "Block", { 1.11, 0.32, 0.1 }, { sx * 2.92, 3.32, zFace - 0.03 }, C.black)
		b:P("FrontPanel", "Block", { 0.95, 0.75, 0.06 }, { sx * 2.92, 2.75, zFace - 0.03 }, dark)
	end)
	-- bumper: chrome upper bar + black lower valance, fogs, tow hooks
	b:roundBoxX("FrontBumper", { W - 0.2, 0.85, 0.6 }, { 0, 2.0, zNose + 0.3 }, 0.28, C.chrome, "Metal")
	K.sym(function(sx)
		b:P("FrontBumperWrap", "Block", { 0.4, 0.85, 1.0 }, { sx * (W / 2 - 0.3), 2.0, zNose + 0.75 }, C.chrome, "Metal")
		K.lamp(b, { name = "Fog", x = sx * 2.4, y = 1.4, z = zNose + 0.1, w = 0.6, h = 0.25, dir = -1 })
		b:P("TowHook", "Block", { 0.22, 0.3, 0.3 }, { sx * 1.6, 1.32, zNose + 0.15 }, "#d42a1f")
	end)
	b:P("FrontValance", "Block", { W - 0.6, 0.55, 0.6 }, { 0, 1.35, zNose + 0.45 }, C.trim)
	b:P("SkidPlate", "Block", { 3.6, 0.12, 1.6 }, { 0, 1.0, zNose + 1.1 }, C.steel, "Metal", { -8, 0, 0 })
	K.plate(b, 1.38, zNose + 0.13, -1)

	-- ===== glasshouse (crew cab) =====
	local hG = yRoof - yHood
	local yMid = (yRoof + yHood) / 2
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hG ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hG))
	local rgLen = math.sqrt((zRgBase - zRgTop) ^ 2 + hG ^ 2)
	local rgAng = math.deg(math.atan((zRgBase - zRgTop) / hG))
	K.glass(b, "Windshield", { cabW - 0.15, wsLen, 0.1 }, { 0, yMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	K.glass(b, "RearGlass", { cabW - 0.6, rgLen - 0.3, 0.1 }, { 0, yMid, (zRgBase + zRgTop) / 2 + 0.05 }, { -rgAng, 0, 0 })
	-- rear window frame (body colour) around the glass
	local zRw = (zRgBase + zRgTop) / 2 + 0.08
	K.sym(function(sx)
		b:P("RearFrameS", "Block", { 0.32, hG, 0.12 }, { sx * (cabW / 2 - 0.16), yMid, zRw }, col, nil, { -rgAng, 0, 0 })
	end)
	b:P("RearFrameB", "Block", { cabW, 0.2, 0.12 }, { 0, yHood + 0.1, zRgBase + 0.08 }, col)
	b:roundTopZ("Roof", { cabW + 0.1, 0.32, zRgTop - zWsTop + 0.35 }, { 0, yRoof + 0.13, (zWsTop + zRgTop) / 2 + 0.05 }, 0.25, col)
	K.sym(function(sx)
		local x = sx * (cabW / 2)
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zWsBase }, { x, yMid, (zWsBase + zWsTop) / 2 }, nil, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, hG, 1.05 - zWsTop }, { x, yMid, (zWsTop + 1.05) / 2 })
		b:P("APillar", "Block", { 0.28, wsLen, 0.32 }, { x, yMid, (zWsBase + zWsTop) / 2 }, col, nil, { wsAng, 0, 0 })
		b:P("BPillar", "Block", { 0.24, hG, 0.45 }, { x, yMid, -0.35 }, C.black)
		b:P("CPillar", "Block", { 0.3, hG, 0.5 }, { x, yMid, 1.3 }, col)
		b:P("DripRail", "Block", { 0.08, 0.08, zRgTop - zWsTop }, { x + sx * 0.02, yRoof - 0.02, (zWsTop + zRgTop) / 2 }, C.black)
		b:P("Beltline", "Block", { 0.06, 0.08, 1.4 - zWsBase }, { x + sx * 0.04, yHood + 0.04, (zWsBase + 1.4) / 2 }, C.black)
		-- doors
		local xs = sx * (W / 2 + 0.01)
		for _, dz in ipairs({ -3.5, -0.35, 1.5 }) do
			b:P("DoorLine", "Block", { 0.04, yHood - yB - 0.25, 0.05 }, { xs, (yHood + yB) / 2 + 0.12, dz }, C.black)
		end
		K.handle(b, xs, 4.0, -0.95, sx)
		K.handle(b, xs, 4.0, 1.0, sx)
		b:P("BodyCrease", "Block", { 0.05, 0.06, zCabBack - zFace - 0.2 }, { xs, 3.2, (zCabBack + zFace) / 2 }, dark)
		b:P("RockerTrim", "Block", { 0.08, 0.35, zR - R - (zF + R) - 0.1 }, { xs, yB + 0.17, (zF + R + zCabBack) / 2 }, C.trim)
		K.mirror(b, sx * (cabW / 2 + 0.12), yHood + 0.45, zWsBase + 0.55, sx, C.black, 1.35)
		-- side step (diamond plate) on two brackets
		b:P("SideStep", "Block", { 0.65, 0.14, 4.9 }, { sx * (W / 2 + 0.2), 1.05, -1.0 }, "#3a3b40", "DiamondPlate")
		for _, bz in ipairs({ -1.0 }) do
			b:P("StepBracket", "Block", { 0.8, 0.12, 3.6 }, { sx * (W / 2 - 0.15), 1.12, bz }, C.black)
		end
		-- cab marker lights on the roof front
	end)
	for i = -2, 2 do
		b:P("CabMarker", "Block", { 0.25, 0.1, 0.16 }, { i * 0.55, yRoof + 0.32, zWsTop + 0.05 }, C.amber, "Neon")
	end

	-- ===== bed: side walls with arches, bulkhead, floor, wheel tubs, tailgate =====
	K.sym(function(sx)
		local wx = sx * (W / 2 - wallW / 2)
		archBlock(b, {
			name = "BedSide", x = wx, w = wallW, y0 = yB + 0.1, y1 = yRail, z0 = zBed0, z1 = zBed1, color = col,
			arches = { { z = zR, y = r, R = R } },
			well = { x = sx * 2.58, w = 1.15 },
		})
		b:roundTopZ("BedRail", { wallW + 0.12, 0.2, zBed1 - zBed0 }, { sx * (W / 2 - wallW / 2), yRail + 0.1, (zBed0 + zBed1) / 2 }, 0.08, C.black)
		b:P("BedCrease", "Block", { 0.05, 0.06, zBed1 - zBed0 - 0.2 }, { sx * (W / 2 + 0.01), 3.2, (zBed0 + zBed1) / 2 }, dark)
		b:P("BedRocker", "Block", { 0.08, 0.35, zR - R - zBed0 - 0.1 }, { sx * (W / 2 + 0.01), yB + 0.27, (zBed0 + zR - R) / 2 }, C.trim)
		-- inner wheel tub (bed liner)
		b:roundTopZ("WheelTub", { 1.2, 1.3, 2 * R - 0.1 }, { sx * (W / 2 - wallW - 0.6), yFloor + 0.65, zR }, 0.35, liner)
		-- fender flares (front on the body, rear on the bed side)
		K.archLip(b, { x = sx * (W / 2 + 0.05), y = r, z = zF, R = R, color = C.black, width = 0.55, thick = 0.3, from = -96, to = 96, segments = 11 })
		K.archLip(b, { x = sx * (W / 2 + 0.05), y = r, z = zR, R = R, color = C.black, width = 0.55, thick = 0.3, from = -96, to = 96, segments = 11 })
	end)
	local inW = W - 2 * wallW
	b:P("Bulkhead", "Block", { inW + 0.02, yRail + 0.2 - yFloor, 0.25 }, { 0, (yRail + 0.2 + yFloor) / 2, zBed0 + 0.12 }, col)
	b:P("BulkheadCap", "Block", { W, 0.2, 0.35 }, { 0, yRail + 0.1, zBed0 + 0.12 }, C.black)
	b:P("BedFloor", "Block", { inW + 0.02, 0.3, zBed1 - zBed0 }, { 0, yFloor - 0.15, (zBed0 + zBed1) / 2 }, liner)
	for i = -1, 1 do
		b:P("FloorRib", "Block", { 0.22, 0.06, zBed1 - zBed0 - 0.5 }, { i * 1.6, yFloor + 0.03, (zBed0 + zBed1) / 2 + 0.05 }, "#33343a")
	end
	-- tailgate
	local zTg = zBed1 - 0.1
	b:P("Tailgate", "Block", { inW + 0.02, yRail + 0.2 - 1.55, 0.25 }, { 0, (yRail + 0.2 + 1.55) / 2, zTg }, col)
	b:P("TailgateInset", "Block", { inW - 0.8, 1.4, 0.05 }, { 0, 2.85, zTg + 0.14 }, dark)
	b:P("TailgateHandle", "Block", { 1.0, 0.25, 0.06 }, { 0, 3.95, zTg + 0.15 }, C.black)
	b:P("TailgateCap", "Block", { inW + 0.02, 0.12, 0.35 }, { 0, yRail + 0.26, zTg }, C.black)
	K.sym(function(sx)
		-- vertical tail lamps on the bed-side ends
		local x = sx * (W / 2 - 0.25)
		b:P("TailHousing", "Block", { 0.55, 1.75, 0.14 }, { x, 3.3, zBed1 + 0.06 }, C.black)
		b:P("Taillight", "Block", { 0.42, 1.05, 0.1 }, { x, 3.62, zBed1 + 0.11 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.42, 0.45, 0.1 }, { x, 2.75, zBed1 + 0.11 }, C.reverse, "Neon")
		b:cylZ("Exhaust", 0.5, 0.38, { sx * 2.3, 0.95, zBed1 + 0.05 }, C.chrome, "Metal")
	end)
	-- rear step bumper + tow hitch
	b:roundBoxX("RearBumper", { W - 0.2, 0.62, 0.6 }, { 0, 1.35, zBed1 + 0.25 }, 0.25, C.chrome, "Metal")
	b:P("BumperStep", "Block", { 1.6, 0.05, 0.4 }, { 0, 1.67, zBed1 + 0.3 }, C.black, "DiamondPlate")
	b:P("RearBumperLower", "Block", { W - 1.4, 0.2, 0.5 }, { 0, 0.98, zBed1 + 0.2 }, C.trim)
	K.plate(b, 1.38, zBed1 + 0.55, 1, 1.3)
	b:P("HitchReceiver", "Block", { 0.45, 0.45, 0.8 }, { 0, 0.82, zBed1 + 0.55 }, C.black)
	b:P("HitchBar", "Block", { 0.3, 0.2, 0.9 }, { 0, 0.82, zBed1 + 1.1 }, C.steel, "Metal")
	b:P("HitchBall", "Ball", { 0.4, 0.4, 0.4 }, { 0, 1.05, zBed1 + 1.4 }, C.chrome, "Metal")
	-- chassis rails
	K.sym(function(sx)
		b:P("FrameRail", "Block", { 0.35, 0.5, zBed1 - zFace - 1.0 }, { sx * 1.5, 1.05, (zBed1 + zFace) / 2 }, "#121215")
	end)

	-- ===== sport roll bar in the bed with two off-road lamps =====
	local zBar, yBar = zBed0 + 0.55, 6.15
	K.sym(function(sx)
		b:cylY("RollBarLeg", yBar - yRail, 0.32, { sx * 2.75, (yBar + yRail) / 2, zBar }, C.black)
		b:P("RollBarCorner", "Ball", { 0.32, 0.32, 0.32 }, { sx * 2.75, yBar, zBar }, C.black)
		b:P("BarLampHousing", "Cylinder", { 0.35, 0.65, 0.65 }, { sx * 1.1, yBar + 0.42, zBar - 0.05 }, C.black, nil, { 0, 90, 0 })
		b:P("BarLamp", "Cylinder", { 0.08, 0.5, 0.5 }, { sx * 1.1, yBar + 0.42, zBar - 0.24 }, C.head, "Neon", { 0, 90, 0 })
		b:P("BarLampMount", "Block", { 0.12, 0.25, 0.12 }, { sx * 1.1, yBar + 0.15, zBar }, C.black)
	end)
	b:cylX("RollBarTop", 5.5, 0.32, { 0, yBar, zBar }, C.black)
	b:cylX("RollBarMid", 5.5, 0.22, { 0, yRail + 0.85, zBar }, C.black)

	-- ===== interior =====
	local yFloorCab = yBelt - 1.55
	K.dash(b, cabW - 0.4, yHood + 0.45, zWsBase + 0.65)
	K.seat(b, -1.4, yFloorCab, -1.4, nil, 1.05)
	K.seat(b, 1.4, yFloorCab, -1.4, nil, 1.05)
	b:P("Console", "Block", { 0.8, 0.9, 2.0 }, { 0, yFloorCab + 0.9, -1.9 }, C.interior, nil, nil, nil, "interior")
	b:P("RearBench", "Block", { cabW - 0.5, 0.5, 1.5 }, { 0, yFloorCab + 0.3, 0.45 }, C.seat, "Fabric", nil, nil, "interior")
	b:P("RearBack", "Block", { cabW - 0.5, 1.9, 0.4 }, { 0, yFloorCab + 1.4, 1.05 }, C.seat, "Fabric", { 8, 0, 0 }, nil, "interior")
	K.steering(b, -1.4, yHood + 0.7, zWsBase + 1.55, 1.05)
	b:P("CabFloor", "Block", { cabW - 0.3, 0.1, zRgBase - zWsBase }, { 0, yHood + 0.02, (zWsBase + zRgBase) / 2 }, C.interior, nil, nil, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = L, width = W, height = yRoof + 0.3 }) })
end

G.samples = {
	{ id = "pickup_ranch", color = "#c8102e" },
	{ id = "pickup_ranch_green", color = "#2f5a3c" },
}

return G
