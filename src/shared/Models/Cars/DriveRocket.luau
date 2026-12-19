--!nonstrict
-- "Viral Rocket Car" (garage car, id "rocket", gamepass) — drivable body for VehicleService.
-- Futuristic rocket-propelled hypercar: knife-edge nose with a cyan light blade, angular fender pods,
-- a faceted fighter-style glass cockpit (central driver), and two big rocket engines riding on the rear
-- haunches, pitched up 7 degrees, with bell nozzles past the tail. A 2x2 crate deck sits between the engines.
-- Physics (VehicleService SPECS "rocket", do not change): WheelR 1.4, WheelW 1.15, wheel x ±3.0, z ±3.4,
-- chassis box x ±2.2, y 0.95..1.85, z ±5 (hidden inside the body). Front = -Z, ground y = 0, right = +X.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Viral Rocket Car", category = "garage" }

local sqrt, rad, deg, cos, sin = math.sqrt, math.rad, math.deg, math.cos, math.sin

-- Block with round wheel-arch cut-outs at any x. o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, name, slices}
local function archBlock(b, o)
	local slices = o.slices or 10
	local name = o.name or "ArchBlock"
	local function block(z0, z1, yb)
		if z1 - z0 > 0.001 and o.y1 - yb > 0.001 then
			b:P(name, "Block", { o.w, o.y1 - yb, z1 - z0 }, { o.x, (o.y1 + yb) / 2, (z0 + z1) / 2 }, o.color, o.mat)
		end
	end
	local cursor = o.z0
	for _, a in ipairs(o.arches) do
		local R = a.R
		block(cursor, math.max(cursor, a.z - R), o.y0)
		for i = 0, slices - 1 do
			local z0 = a.z - R + i * 2 * R / slices
			local z1 = z0 + 2 * R / slices
			local zi = math.min(math.abs(z0 - a.z), math.abs(z1 - a.z))
			local zm = (z0 < a.z and z1 > a.z) and 0 or zi
			local yb = math.max(a.y + sqrt(math.max(0, R * R - zm * zm)), o.y0)
			z0, z1 = math.max(z0, o.z0), math.min(z1, o.z1)
			block(z0, z1, math.min(yb, o.y1))
		end
		cursor = a.z + R
	end
	block(cursor, o.z1, o.y0)
end

function G.build(p)
	local col = p.color or "#ff00b4"
	local acc = p.accent or "#00f0ff"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.6)
	local carbon = "#17171c"
	local metal = "#3a3d46"
	local well = "#0d0d10"

	-- ===== manifest (studs) — wheel/chassis numbers are fixed by the physics =====
	local r, ww, wx = 1.4, 1.15, 3.0
	local zF, zR = -3.4, 3.4
	local R = r + 0.6 -- arch radius (suspension travel ±0.6)
	local yB, yLow, yBelt, yPod = 0.7, 1.95, 2.9, 3.5
	local zNose, zTail = -6.9, 6.9
	local XO = 3.45 -- pod / haunch outer face (tyre face 3.575)
	local xDoor = 3.2
	local xIn = 2.2 -- cockpit / deck inner edge
	-- glasshouse
	local gB, gT = 2.25, 1.5 -- half width at the beltline / at the roof
	local zWs0, zWs1 = -3.3, -0.9 -- windshield base / top
	local yRoof = 5.4 -- roof underside
	local zRf1 = 1.2 -- roof rear edge
	local zRg1, yRg1 = 2.75, 3.25 -- rear glass base
	local yDeck = 3.25
	-- driver
	local seatX, seatY, seatZ = 0, 1.25, -0.3
	-- rocket engines (exit point, axis pitched up toward the rear)
	local pitch = 7
	local eX, eY, eZ = 2.75, 4.35, 7.45
	local dY, dZ = sin(rad(pitch)), cos(rad(pitch))
	local function onAxis(d, x)
		return { x, eY - d * dY, eZ - d * dZ }
	end

	-- ===== wheels =====
	K.wheels(b, wx, r, ww, { { z = zF }, { z = zR } }, { style = "sport", rim = p.rim or "#1f2027", rimRatio = 0.76, caliper = acc })

	-- ===== lower band + wheel tunnels =====
	local lowC = K.mix(col, carbon, 0.72) -- two-tone: dark lower body makes the car read lower
	archBlock(b, { name = "Lower", x = 0, w = 2 * 3.3, y0 = yB, y1 = yLow, z0 = zNose + 0.9, z1 = zTail - 0.3, color = lowC,
		arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } } })
	K.sym(function(sx)
		for _, az in ipairs({ zF, zR }) do
			b:P("WheelTunnel", "Block", { 0.12, r + R - yB, 2 * R }, { sx * 2.28, yB + (r + R - yB) / 2, az }, well)
			K.archLip(b, { name = "ArchLiner", x = sx * 2.85, y = r, z = az, R = R - 0.14, width = 1.2, thick = 0.12, color = well, from = -90, to = 90, segments = 5 })
		end
	end)
	b:P("BellyPan", "Block", { 4.4, 0.12, 2 * (zR - R) - 0.1 }, { 0, yB + 0.05, 0 }, carbon)

	-- ===== knife-edge nose =====
	local zN0 = zNose + 0.9
	b:P("NoseWedge", "Wedge", { 2 * 3.2, yLow - 1.0, 0.9 }, { 0, (yLow + 1.0) / 2, zNose + 0.45 }, col)
	b:P("NoseChin", "Block", { 2 * 3.2, 1.0 - yB + 0.02, 0.9 }, { 0, (1.0 + yB) / 2, zNose + 0.45 }, lowC)
	b:P("Splitter", "Block", { 2 * 3.35, 0.1, 1.1 }, { 0, yB + 0.02, zNose + 0.4 }, carbon)
	b:P("SplitterBlade", "Block", { 2 * 3.3, 0.06, 0.06 }, { 0, yB + 0.08, zNose - 0.13 }, acc, "Neon")
	-- light blade across the nose tip (cyan) + two white driving lights (game spotlights)
	b:P("NoseBlade", "Block", { 2 * 3.0, 0.1, 0.08 }, { 0, 1.02, zNose - 0.02 }, acc, "Neon")
	K.sym(function(sx)
		b:P("Headlight", "Block", { 0.8, 0.12, 0.06 }, { sx * 1.9, 0.86, zNose - 0.01 }, C.head, "Neon")
		b:P("NoseIntake", "Block", { 1.6, 0.18, 0.06 }, { sx * 1.0, 0.86, zNose + 0.0 }, "#26262e")
	end)

	-- ===== angular front fender pods =====
	local podX, podW = (2.25 + XO) / 2, XO - 2.25
	local zP0, zP1 = zF - R, -1.4
	local capH = 0.2
	local noseLen = zP0 - zN0 + 0.9
	K.sym(function(sx)
		archBlock(b, { name = "FenderPod", x = sx * podX, w = podW, y0 = yLow, y1 = yPod, z0 = zP0, z1 = zP1, color = col,
			arches = { { z = zF, y = r, R = R } } })
		b:P("FenderPodInner", "Block", { 0.12, yPod - yLow, zP1 - zP0 }, { sx * 2.31, (yPod + yLow) / 2, (zP0 + zP1) / 2 }, col)
		b:P("FenderCap", "Block", { podW - 0.35, capH, zP1 - zP0 }, { sx * (podX - 0.175), yPod + capH / 2, (zP0 + zP1) / 2 }, col)
		b:chamferZ("FenderChamfer", sx, zP1 - zP0, 0.35, capH, { sx * XO, yPod, (zP0 + zP1) / 2 }, col)
		b:P("FenderNose", "Wedge", { podW, yPod + capH - yLow, noseLen }, { sx * podX, (yPod + capH + yLow) / 2, zP0 - noseLen / 2 }, col)
		b:P("FenderRamp", "Wedge", { podW - 0.1, yPod + capH - yBelt, 1.0 }, { sx * (podX - 0.05), (yPod + capH + yBelt) / 2, zP1 + 0.5 }, col, nil, { 0, 180, 0 })
		K.archLip(b, { x = sx * (XO + 0.03), y = r, z = zF, R = R, color = carbon, width = 0.24, thick = 0.13, from = -84, to = 86, segments = 8 })
		-- cyan accent line along the pod shoulder
		b:P("PodBlade", "Block", { 0.05, 0.07, zP1 - zP0 - 0.3 }, { sx * (XO + 0.02), yPod - 0.1, (zP0 + zP1) / 2 }, acc, "Neon")
		-- fender vent behind the wheel (top)
		for i = 0, 2 do
			b:P("FenderVent", "Block", { 0.75, 0.04, 0.12 }, { sx * (podX - 0.15), yPod + capH + 0.01, -2.35 + i * 0.3 }, carbon)
		end
	end)
	-- slim eyes on the sloped pod fronts
	local noseH = yPod + capH - yLow
	local nAng = deg(math.atan(noseLen / noseH))
	local sl = sqrt(noseLen ^ 2 + noseH ^ 2)
	local uy, uz = noseH / sl, noseLen / sl
	local ny, nz = noseLen / sl, -noseH / sl
	local function onSlope(t, up, out)
		local z0 = zP0 - noseLen
		return yLow + t * noseH + up * uy + out * ny, z0 + t * noseLen + up * uz + out * nz
	end
	K.sym(function(sx)
		local y1, z1 = onSlope(0.55, 0, 0.03)
		b:P("EyeHousing", "Block", { podW - 0.1, 0.42, 0.06 }, { sx * podX, y1, z1 }, C.black, nil, { nAng, 0, 0 })
		local y2, z2 = onSlope(0.55, 0.06, 0.07)
		b:P("EyeLens", "Block", { podW - 0.3, 0.1, 0.06 }, { sx * podX, y2, z2 }, C.head, "Neon", { nAng, 0, 0 })
		local y3, z3 = onSlope(0.55, -0.1, 0.07)
		b:P("EyeBlade", "Block", { podW - 0.3, 0.05, 0.06 }, { sx * podX, y3, z3 }, acc, "Neon", { nAng, 0, 0 })
	end)

	-- ===== hood between the pods =====
	local zH0, zH1 = zN0 - 0.9, zWs0
	local hoodLen = zH1 - zH0
	local hoodAng = deg(math.atan((yBelt - yLow) / hoodLen))
	local function hoodY(z)
		return yLow + (yBelt - yLow) * (z - zH0) / hoodLen
	end
	b:P("Hood", "Wedge", { 2 * 2.25 + 0.04, yBelt - yLow, hoodLen }, { 0, (yBelt + yLow) / 2, (zH0 + zH1) / 2 }, col)
	b:P("HoodScoop", "Block", { 1.6, 0.05, 1.2 }, { 0, hoodY(-4.6) + 0.02, -4.6 }, carbon, nil, { -hoodAng, 0, 0 })
	K.sym(function(sx)
		b:P("HoodBlade", "Block", { 0.1, 0.04, hoodLen - 0.6 }, { sx * 1.3, hoodY((zH0 + zH1) / 2) + 0.02, (zH0 + zH1) / 2 + 0.1 }, acc, "Neon", { -hoodAng, 0, 0 })
	end)
	b:cylY("HoodBadge", 0.06, 0.4, { 0, hoodY(-6.0) + 0.03, -6.0 }, C.chrome, "Metal")

	-- ===== doors / sills =====
	K.sym(function(sx)
		local xc = sx * (xIn + xDoor) / 2
		b:P("Door", "Block", { xDoor - xIn + 0.04, yBelt - yLow, 1.6 - zH1 }, { xc, (yBelt + yLow) / 2, (zH1 + 1.6) / 2 }, col)
		b:chamferZ("DoorChamfer", sx, 1.6 + 1.4, 0.3, 0.22, { sx * xDoor, yBelt - 0.22, 0.1 }, col)
		local xs = sx * (xDoor + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yB - 0.45, 0.05 }, { xs, (yBelt + yB) / 2, -1.25 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yB - 0.45, 0.05 }, { xs, (yBelt + yB) / 2, 1.3 }, C.black)
		-- big angular side intake feeding the rocket (two-tone: dark lower door)
		b:P("LowerBlade", "Block", { 0.05, 0.06, 2 * (zR - R) - 0.4 }, { sx * 3.32, yLow - 0.04, 0 }, acc, "Neon")
		b:P("SideIntake", "Wedge", { 0.08, 0.9, 1.0 }, { sx * (xDoor + 0.03), 2.25, 0.85 }, carbon)
		b:P("SideIntakeLow", "Block", { 0.08, 0.55, 1.0 }, { sx * 3.33, 1.55, 0.85 }, carbon)
		b:P("IntakeGlow", "Block", { 0.06, 0.05, 0.9 }, { sx * 3.38, 1.45, 0.85 }, acc, "Neon")
		-- side skirt + underglow
		local skL = 2 * (zR - R) - 0.1
		b:P("SideSkirt", "Block", { 0.14, 0.4, skL }, { sx * (xDoor + 0.08), yB + 0.18, 0 }, carbon)
		b:P("Underglow", "Block", { 0.06, 0.06, skL - 0.2 }, { sx * (xDoor + 0.16), yB + 0.08, 0 }, acc, "Neon")
		b:P("DoorBlade", "Block", { 0.05, 0.06, 2.6 }, { sx * (xDoor + 0.05), 2.02, -0.1 }, acc, "Neon")
		K.handle(b, sx * xDoor, 2.45, 0.5, sx)
		K.mirror(b, sx * (xDoor - 0.1), yBelt + 0.15, -2.6, sx, col, 0.8)
	end)

	-- ===== cockpit tub + interior =====
	b:P("CockpitFloor", "Block", { 2 * xIn, 0.08, 1.6 - zWs0 }, { 0, 1.89, (zWs0 + 1.6) / 2 }, C.interior, nil, nil, nil, "interior")
	K.sym(function(sx)
		b:P("CockpitWall", "Block", { 0.1, yBelt - 1.9, 1.6 - zWs0 }, { sx * (xIn - 0.04), (yBelt + 1.9) / 2, (zWs0 + 1.6) / 2 }, C.interior, nil, nil, nil, "interior")
		b:P("WallGlow", "Block", { 0.04, 0.05, 3.0 }, { sx * (xIn - 0.1), 2.6, -0.6 }, acc, "Neon", nil, nil, "interior")
	end)
	b:P("Bulkhead", "Block", { 2 * xIn, yBelt - 1.88, 0.14 }, { 0, (yBelt + 1.88) / 2, 1.6 }, carbon, nil, nil, nil, "interior")
	K.seat(b, seatX, 1.45, seatZ, p.seat or "#1c1c22", 1.0)
	K.sym(function(sx)
		b:P("SeatBolster", "Block", { 0.25, 1.5, 1.4 }, { seatX + sx * 0.82, 2.3, seatZ + 0.45 }, col, "Fabric", { 12, 0, 0 }, nil, "interior")
		b:P("SeatGlow", "Block", { 0.06, 1.3, 0.05 }, { seatX + sx * 0.5, 2.95, seatZ + 0.98 }, acc, "Neon", { 12, 0, 0 }, nil, "interior")
	end)
	K.steering(b, seatX, 2.95, seatZ - 1.65, 0.9)
	b:P("Dash", "Block", { 3.6, 0.6, 0.9 }, { 0, 2.65, -2.75 }, carbon, nil, nil, nil, "interior")
	b:P("DashHUD", "Block", { 2.2, 0.05, 0.45 }, { 0, 2.98, -2.8 }, acc, "Neon", nil, nil, "interior")
	b:P("Pedals", "Block", { 1.6, 0.5, 0.6 }, { 0, 2.15, -3.05 }, metal, "Metal", nil, nil, "interior")

	-- ===== faceted glass cockpit =====
	local hG = yRoof - yBelt
	local tilt = deg(math.atan((gB - gT) / hG))
	local wsLen = sqrt((zWs1 - zWs0) ^ 2 + hG ^ 2)
	local wsAng = deg(math.atan((zWs1 - zWs0) / hG))
	local yMid = (yRoof + yBelt) / 2
	local gxMid = (gB + gT) / 2
	K.glass(b, "Windshield", { 2 * gxMid + 0.1, wsLen, 0.1 }, { 0, yMid, (zWs0 + zWs1) / 2 }, { wsAng, 0, 0 })
	local rgLen = sqrt((zRg1 - zRf1) ^ 2 + (yRoof - yRg1) ^ 2)
	local rgAng = deg(math.atan((zRg1 - zRf1) / (yRoof - yRg1)))
	local yRgMid = (yRoof + yRg1) / 2
	local hwRg = gT + (gB - gT) * (yRoof - yRgMid) / hG
	K.glass(b, "RearGlass", { 2 * hwRg, rgLen, 0.1 }, { 0, yRgMid, (zRf1 + zRg1) / 2 }, { -rgAng, 0, 0 })
	-- roof: body-coloured panel with a cyan spine
	b:P("Roof", "Block", { 2 * gT + 0.3, 0.2, zRf1 - zWs1 + 0.2 }, { 0, yRoof + 0.1, (zWs1 + zRf1) / 2 }, col)
	b:P("RoofSpine", "Block", { 0.3, 0.06, zRf1 - zWs1 + 0.1 }, { 0, yRoof + 0.22, (zWs1 + zRf1) / 2 }, acc, "Neon")
	b:P("RoofFin", "Wedge", { 0.1, 0.35, 1.2 }, { 0, yRoof + 0.37, zRf1 - 0.5 }, carbon)
	K.sym(function(sx)
		local x = sx * gxMid
		local gh = hG / cos(rad(tilt))
		K.glass(b, "SideGlassF", { 0.1, gh, zWs1 - zWs0 }, { x, yMid, (zWs0 + zWs1) / 2 }, { 0, 0, sx * tilt }, nil, "Wedge")
		K.glass(b, "SideGlass", { 0.1, gh, zRf1 - zWs1 }, { x, yMid, (zWs1 + zRf1) / 2 }, { 0, 0, sx * tilt })
		-- rear quarter glass (triangle, tall face toward the front)
		local qh = yRoof - yRg1
		local qx = sx * (gT + (gB - gT) * (yRoof - (yRoof + yRg1) / 2) / hG)
		K.glass(b, "QuarterGlass", { 0.1, qh / cos(rad(tilt)), zRg1 - zRf1 }, { qx, (yRoof + yRg1) / 2, (zRf1 + zRg1) / 2 }, { 0, 180, -sx * tilt }, nil, "Wedge")
		-- lower quarter between beltline and deck behind the bulkhead
		b:P("QuarterPanel", "Block", { 0.2, yRg1 - yBelt + 0.02, zRg1 - 1.6 }, { sx * (gB - 0.05), (yRg1 + yBelt) / 2, (zRg1 + 1.6) / 2 }, col)
		-- pillars
		b:P("APillar", "Block", { 0.22, wsLen, 0.22 }, { sx * (gxMid + 0.02), yMid, (zWs0 + zWs1) / 2 }, carbon, nil, { wsAng, 0, sx * tilt })
		b:P("BPillar", "Block", { 0.22, gh, 0.25 }, { sx * (gxMid + 0.02), yMid, zRf1 }, carbon, nil, { 0, 0, sx * tilt })
		b:P("CPillar", "Block", { 0.22, rgLen, 0.22 }, { sx * (gT + (gB - gT) * (yRoof - yRgMid) / hG + 0.02), yRgMid, (zRf1 + zRg1) / 2 }, carbon, nil, { -rgAng, 0, sx * tilt })
		b:P("WindowSill", "Block", { 0.14, 0.08, zRg1 - zWs0 }, { sx * (gB + 0.02), yBelt + 0.04, (zWs0 + zRg1) / 2 }, carbon)
	end)
	b:P("RoofEdgeF", "Block", { 2 * gT + 0.3, 0.12, 0.2 }, { 0, yRoof + 0.06, zWs1 }, carbon)
	-- reactor core visible under the rear glass
	b:P("CoreBay", "Block", { 2 * xIn, yBelt - yLow + 0.02, zRg1 - 1.6 + 0.1 }, { 0, (yBelt + yLow) / 2, (zRg1 + 1.6) / 2 }, carbon)
	b:cylX("ReactorCore", 2.6, 0.7, { 0, yBelt + 0.35, 2.15 }, acc, "Neon")
	K.sym(function(sx)
		b:cylX("CoreCap", 0.3, 0.9, { sx * 1.45, yBelt + 0.35, 2.15 }, C.chrome, "Metal")
	end)

	-- ===== rear haunches =====
	local hauX, hauW = (2.2 + XO) / 2, XO - 2.2
	local zA = zR - R
	K.sym(function(sx)
		archBlock(b, { name = "Haunch", x = sx * hauX, w = hauW, y0 = yLow, y1 = yPod, z0 = zA, z1 = zTail - 0.2, color = col,
			arches = { { z = zR, y = r, R = R } } })
		b:P("HaunchInner", "Block", { 0.12, yPod - yLow, zTail - 0.2 - zA }, { sx * 2.26, (yPod + yLow) / 2, (zTail - 0.2 + zA) / 2 }, col)
		b:P("HaunchCap", "Block", { hauW - 0.35, capH, zTail - 0.2 - zA }, { sx * (hauX - 0.175), yPod + capH / 2, (zTail - 0.2 + zA) / 2 }, col)
		b:chamferZ("HaunchChamfer", sx, zTail - 0.2 - zA, 0.35, capH, { sx * XO, yPod, (zTail - 0.2 + zA) / 2 }, col)
		b:P("HaunchRamp", "Wedge", { hauW - 0.1, yPod + capH - yBelt, 1.0 }, { sx * (hauX - 0.05), (yPod + capH + yBelt) / 2, zA - 0.5 }, col)
		K.archLip(b, { x = sx * (XO + 0.03), y = r, z = zR, R = R, color = carbon, width = 0.24, thick = 0.13, from = -86, to = 84, segments = 8 })
		b:P("HaunchBlade", "Block", { 0.05, 0.07, zTail - 0.6 - zA }, { sx * (XO + 0.02), yPod - 0.1, (zTail - 0.4 + zA) / 2 }, acc, "Neon")
		b:P("RearVent", "Block", { 0.05, 1.0, 0.9 }, { sx * (XO + 0.02), 1.55, 6.25 }, carbon)
		for i = 0, 2 do
			b:P("RearVentBar", "Block", { 0.07, 0.06, 0.85 }, { sx * (XO + 0.04), 1.2 + i * 0.32, 6.25 }, dark)
		end
	end)

	-- ===== crate deck between the engines =====
	local zD0 = zRg1 - 0.05
	b:P("Deck", "Block", { 2 * 2.22, yDeck - yLow, zTail - 0.2 - zD0 }, { 0, (yDeck + yLow) / 2, (zD0 + zTail - 0.2) / 2 }, col)
	b:P("DeckPlate", "Block", { 2 * 2.0, 0.03, zTail - 0.5 - zD0 }, { 0, yDeck + 0.005, (zD0 + zTail - 0.4) / 2 }, carbon)
	b:P("DeckDivider", "Block", { 4.0, 0.02, 0.08 }, { 0, yDeck + 0.02, 4.75 }, acc, "Neon")
	b:P("DeckSpine", "Block", { 0.08, 0.02, zTail - 0.7 - zD0 }, { 0, yDeck + 0.02, (zD0 + zTail - 0.5) / 2 }, acc, "Neon")
	b:P("DuckTail", "Wedge", { 2 * 2.2, 0.3, 0.45 }, { 0, yDeck + 0.15, zTail - 0.3 }, carbon)

	-- ===== rocket engines on the haunches =====
	local casingD, casingL = 1.3, 3.7
	local function engPart(n, shape, size, d, x, c, m)
		-- cylinder whose axis runs along the pitched engine axis
		return b:P(n, shape, size, onAxis(d, x), c, m, { -pitch, 90, 0 })
	end
	K.sym(function(sx)
		local x = sx * eX
		engPart("EngineCasing", "Cylinder", { casingL, casingD, casingD }, 0.75 + casingL / 2, x, metal, "Metal")
		engPart("EngineFairing", "Cylinder", { casingL * 0.55, casingD + 0.06, casingD + 0.06 }, 0.75 + casingL * 0.62, x, col)
		b:P("EngineNose", "Ellipsoid", { casingD + 0.06, casingD + 0.06, 1.6 }, onAxis(0.75 + casingL, x), col, nil, { -pitch, 0, 0 })
		for _, d in ipairs({ 1.05, 2.1 }) do
			engPart("EngineRing", "Cylinder", { 0.12, casingD + 0.1, casingD + 0.1 }, d, x, acc, "Neon")
		end
		engPart("EngineBand", "Cylinder", { 0.3, casingD + 0.08, casingD + 0.08 }, 1.55, x, carbon)
		-- bell nozzle: outer bell, dark inner, glowing throat
		engPart("NozzleBell", "Cylinder", { 0.85, 1.6, 1.6 }, 0.42, x, C.steel, "Metal")
		engPart("NozzleCollar", "Cylinder", { 0.2, 1.45, 1.45 }, 0.95, x, C.chrome, "Metal")
		engPart("NozzleInner", "Cylinder", { 0.87, 1.3, 1.3 }, 0.43, x, "#121216")
		engPart("NozzleThroat", "Cylinder", { 0.1, 0.8, 0.8 }, 0.55, x, "#ff7a2a", "Neon")
		-- pylons tying the engine to the haunch top
		for _, d in ipairs({ 1.3, 3.2 }) do
			local q = onAxis(d, x)
			local h = q[2] - casingD / 2 - (yPod + capH) + 0.3
			b:P("EnginePylon", "Block", { 0.35, h, 0.6 }, { x, yPod + capH + h / 2 - 0.15, q[3] }, carbon)
		end
	end)

	-- ===== rear face =====
	local zb = zTail
	b:P("TailPanel", "Block", { 2 * 3.35, yPod + capH - yLow, 0.3 }, { 0, (yPod + capH + yLow) / 2, zTail - 0.15 }, col)
	b:P("TailPanelLow", "Block", { 2 * 3.35, yLow - yB, 0.3 }, { 0, (yLow + yB) / 2, zTail - 0.15 }, lowC)
	b:P("TailBarHousing", "Block", { 2 * 3.3, 0.34, 0.08 }, { 0, 2.95, zb + 0.02 }, C.black)
	b:P("TailBar", "Block", { 2 * 3.1, 0.07, 0.08 }, { 0, 2.95, zb + 0.05 }, C.tail, "Neon")
	K.sym(function(sx)
		b:P("Taillight", "Block", { 0.9, 0.2, 0.08 }, { sx * 2.75, 2.7, zb + 0.06 }, C.tail, "Neon")
		b:P("Reverse", "Block", { 0.35, 0.14, 0.06 }, { sx * 1.6, 2.7, zb + 0.05 }, C.reverse, "Neon")
		b:P("TailGlow", "Block", { 0.06, 1.0, 0.06 }, { sx * 3.3, 1.75, zb + 0.05 }, acc, "Neon")
	end)
	b:P("Diffuser", "Block", { 5.0, 0.5, 0.9 }, { 0, 0.92, zTail - 0.2 }, carbon, nil, { -12, 0, 0 })
	for i = -2, 2 do
		b:P("DiffuserFin", "Block", { 0.06, 0.55, 0.95 }, { i * 0.95, 0.9, zTail - 0.15 }, "#2a2a32", nil, { -12, 0, 0 })
	end
	b:P("DiffuserGlow", "Block", { 4.6, 0.05, 0.05 }, { 0, 1.2, zb + 0.08 }, acc, "Neon")
	K.sym(function(sx)
		b:cylZ("BoostPort", 0.3, 0.55, { sx * 0.8, 1.75, zb + 0.1 }, C.chrome, "Metal")
		b:cylZ("BoostPortInner", 0.32, 0.38, { sx * 0.8, 1.75, zb + 0.12 }, "#ff7a2a", "Neon")
	end)
	K.plate(b, 2.25, zb + 0.02, 1, 1.3)

	local nozzleY = eY - 0.0
	local meta = {
		wheelR = r,
		wheelX = wx,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = { { -1.0, yDeck, 3.75 }, { 1.0, yDeck, 3.75 }, { -1.0, yDeck, 5.75 }, { 1.0, yDeck, 5.75 } },
		cargoSlots = {},
		nozzles = { { -eX, nozzleY, eZ, pitch }, { eX, nozzleY, eZ, pitch } },
	}
	return b:spec(p.id, G.info.name, {
		meta = meta,
		dims = K.dims({ r = r, w = ww, track = wx, axles = { zF, zR }, length = eZ - zNose, width = 2 * 3.6, height = yRoof + 0.6 }),
	})
end

G.samples = {
	{ id = "drive_rocket", color = "#ff00b4", accent = "#00f0ff" },
	{ id = "drive_rocket_toxic", color = "#2b2d36", accent = "#7dff2a" },
}

return G
