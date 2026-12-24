--!nonstrict
-- "Content House Van" (garage id "van") — drivable creator camper van. Front = -Z, ground y = 0, right = +X.
-- Physics (VehicleService SPECS.van, fixed): WheelR 1.7, WheelW 1.3, wheel x ±3.5, wheel z ±4.3, chassis box
-- x ±2.6 / y 1.1..2.3 / z ±6 (hidden inside the lower body). Cab-forward one-box van: short hood, raked
-- windshield, hollow cab (driver sits low inside, head well under the roof), camper box behind with side
-- windows, sliding door on the right, awning on the left, neon pink + cyan livery, roof rack carrying the loot
-- (3 influencer figures in a row + 4 crates 2x2 behind them), rear ladder to the rack.
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "Content House Van", category = "garage" }

-- Block with round wheel-arch cut-outs, clipped to [z0, z1]. o = {x, w, y0, y1, z0, z1, arches={{z,y,R}}, color, mat, name}
local function archBlock(b, o)
	local n = o.slices or 12
	local function block(za, zb, yb)
		za, zb = math.max(za, o.z0), math.min(zb, o.z1)
		if zb - za > 0.001 and o.y1 - yb > 0.001 then
			b:P(o.name, "Block", { o.w, o.y1 - yb, zb - za }, { o.x, (o.y1 + yb) / 2, (za + zb) / 2 }, o.color, o.mat)
		end
	end
	local cursor = o.z0
	for _, a in ipairs(o.arches) do
		if a.z + a.R > o.z0 and a.z - a.R < o.z1 then
			block(cursor, a.z - a.R, o.y0)
			for i = 0, n - 1 do
				local s0 = a.z - a.R + i * 2 * a.R / n
				local s1 = s0 + 2 * a.R / n
				local zm = (s0 < a.z and s1 > a.z) and 0 or math.min(math.abs(s0 - a.z), math.abs(s1 - a.z))
				local yb = math.max(a.y + math.sqrt(math.max(0, a.R * a.R - zm * zm)), o.y0)
				block(s0, s1, math.min(yb, o.y1))
			end
			cursor = a.z + a.R
		end
	end
	block(cursor, o.z1, o.y0)
end

function G.build(p)
	local col = p.color or "#ffffff"
	local pink = p.accent or "#ff46a0"
	local cyan = "#50c8ff"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.84)
	local clad = "#2a2b31" -- rugged dark-grey cladding (bumpers, flares, sills)
	local rackC = "#5a5d66"

	-- ===== manifest (studs) =====
	local r, ww = 1.7, 1.3 -- physics wheel
	local track, zF, zR = 3.5, -4.3, 4.3 -- physics wheel centres (base 8.6)
	local W = 8.2 -- lower body width (tyre outer face at 4.15 = flush)
	local hw = W / 2
	local Wu = 7.6 -- upper body / glasshouse width (tumblehome)
	local hu = Wu / 2
	local zNose, zFace = -7.6, -7.25 -- bumper front / body front face
	local zBack = 7.2 -- body rear face (bumper sticks out behind)
	local yB = 0.85 -- sill bottom (>= WheelR*0.45)
	local yBelt = 4.35 -- top of the lower body
	local yWin = 4.6 -- window line (<= seatY + 2.0)
	local yRoof = 7.1 -- roof underside (>= seatY + 4.1)
	local roofH = 0.5
	local yTop = yRoof + roofH
	local zHood = -7.0 -- front edge of the hood
	local zWsBase, zWsTop = -5.3, -3.5
	local zDash = -4.3 -- solid nose ends here, cab well starts
	local zB = -0.5 -- B pillar / bulkhead
	local R = r + 0.65 -- arch radius (>= r + 0.6 suspension travel)
	local arches = { { z = zF, y = r, R = R }, { z = zR, y = r, R = R } }
	-- driver
	local seatX, seatY, seatZ = -1.6, 2.75, -1.9 -- R15 arms reach seatX-1.95: stays inside the glass
	local yFloor = seatY - 0.15 -- seat footprint floor (cushion top = seatY + 0.3)
	-- roof rack
	local yDeck = yTop + 0.35 -- rack deck top (loot stands here)
	local zRack0, zRack1 = -3.95, 7.05

	-- ===== wheels (steel wheels, white-painted rims for the camper look) =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zR } }, { style = "alloy5", rim = p.rim or "#e9edf2", hub = "#9aa1aa" })

	-- ===== lower body: solid nose, hollow cab well, solid camper box =====
	archBlock(b, { name = "LowerNose", x = 0, w = W, y0 = yB, y1 = yBelt, z0 = zFace + 0.4, z1 = zDash, arches = arches, color = col })
	archBlock(b, { name = "LowerBox", x = 0, w = W, y0 = yB, y1 = yBelt, z0 = zB, z1 = zBack - 0.3, arches = arches, color = col })
	K.sym(function(sx)
		archBlock(b, { name = "CabWall", x = sx * (hw - 0.15), w = 0.3, y0 = yB, y1 = yBelt, z0 = zDash, z1 = zB, arches = arches, color = col })
		-- inner wheel houses inside the cab well (dark), the solid parts get full-width wells
		local tTop = r + R - 0.03
		b:P("WheelHouse", "Block", { 1.45, tTop - yB, (zF + R) - zDash - 0.02 }, { sx * (hw - 0.3 - 0.72), (tTop + yB) / 2, (zDash + zF + R) / 2 }, "#0d0d10")
	end)
	for _, a in ipairs(arches) do
		local top = a.y + R - 0.03
		-- dark wells (recessed 0.15 per side) clipped to the solid segments
		local z0, z1 = a.z - R + 0.03, a.z + R - 0.03
		if a.z < 0 then
			z1 = zDash
		else
			z0 = math.max(z0, zB)
		end
		b:P("Well", "Block", { W - 0.3, top - yB, z1 - z0 }, { 0, (top + yB) / 2, (z0 + z1) / 2 }, "#0d0d10")
	end
	-- under-floor filler between the wheel houses (hides the physics chassis)
	b:P("CabUnder", "Block", { 5.3, yFloor - 0.1 - yB, zB - zDash }, { 0, (yFloor - 0.1 + yB) / 2, (zB + zDash) / 2 }, "#18191d")
	-- rounded nose: front cap + vertical corner rolls
	b:roundBoxX("NoseCap", { W - 0.7, yBelt - yB, 0.8 }, { 0, (yBelt + yB) / 2, zFace + 0.4 }, 0.35, col)
	K.sym(function(sx)
		b:cylY("NoseCorner", yBelt - yB - 0.35, 0.7, { sx * (hw - 0.35), (yBelt - 0.35 + yB) / 2, zFace + 0.4 }, col)
		b:P("NoseCornerTop", "Ball", { 0.7, 0.7, 0.7 }, { sx * (hw - 0.35), yBelt - 0.35, zFace + 0.4 }, col)
	end)
	-- rounded tail: rear cap + corner rolls (lower)
	b:P("TailCapLow", "Block", { W - 0.6, yBelt - yB, 0.32 }, { 0, (yBelt + yB) / 2, zBack - 0.16 }, col)
	K.sym(function(sx)
		b:cylY("TailCorner", yBelt - yB, 0.6, { sx * (hw - 0.3), (yBelt + yB) / 2, zBack - 0.3 }, col)
	end)

	-- shoulder: bevel from the lower body (W) to the narrower glasshouse (Wu)
	K.sym(function(sx)
		b:chamferZ("Shoulder", sx, zBack - 0.3 - (zFace + 0.4), hw - hu + 0.02, 0.28, { sx * hw, yBelt - 0.01, (zBack - 0.3 + zFace + 0.4) / 2 }, col)
	end)

	-- ===== arch flares, sills, cladding =====
	K.sym(function(sx)
		for _, a in ipairs(arches) do
			K.archLip(b, { x = sx * (hw - 0.02), y = a.y, z = a.z, R = R, color = clad, width = 0.42, thick = 0.32, segments = 12, from = -90, to = 90 })
		end
		local xs = sx * (hw + 0.04)
		local sillZ0, sillZ1 = zF + R + 0.05, zR - R - 0.05
		b:P("Sill", "Block", { 0.12, 0.6, sillZ1 - sillZ0 }, { xs, yB + 0.3, (sillZ0 + sillZ1) / 2 }, clad)
		b:P("SillF", "Block", { 0.12, 0.6, (zF - R - 0.05) - (zFace + 0.6) }, { xs, yB + 0.3, ((zF - R - 0.05) + (zFace + 0.6)) / 2 }, clad)
		b:P("SillR", "Block", { 0.12, 0.6, (zBack - 0.5) - (zR + R + 0.05) }, { xs, yB + 0.3, ((zBack - 0.5) + (zR + R + 0.05)) / 2 }, clad)
		-- mud flaps behind each wheel
		for _, a in ipairs(arches) do
			b:P("MudFlap", "Block", { 0.9, 0.8, 0.06 }, { sx * track, yB + 0.1, a.z + R - 0.12 }, C.black)
		end
	end)

	-- ===== livery: pink + cyan speed stripes, swoosh up the camper box =====
	K.sym(function(sx)
		local xs = sx * (hw + 0.02)
		-- lower stripes run between the arches and on to the tail
		local s0, s1 = zF + R + 0.1, zR - R - 0.1
		b:P("StripePink", "Block", { 0.04, 0.42, s1 - s0 }, { xs, 2.65, (s0 + s1) / 2 }, pink)
		b:P("StripeCyan", "Block", { 0.04, 0.16, s1 - s0 }, { xs, 3.12, (s0 + s1) / 2 }, cyan, "Neon")
		-- the stripes continue above the arches as a belt band (front door -> tail)
		local bz0, bz1 = zFace + 0.9, zBack - 0.45
		b:P("BeltPink", "Block", { 0.04, 0.26, bz1 - bz0 }, { xs, yBelt - 0.2, (bz0 + bz1) / 2 }, pink)
		-- window-line band on the camper box + rear-quarter kick rising to the roof
		local xu = sx * (hu + 0.02)
		b:P("WinBandPink", "Block", { 0.04, 0.2, zBack - 0.5 - zB }, { xu, 4.8, (zBack - 0.5 + zB) / 2 }, pink)
		b:P("KickPink", "Wedge", { 0.04, 1.6, 0.9 }, { xu, 4.7 + 0.8, zBack - 0.95 }, pink)
		b:P("KickCyan", "Wedge", { 0.04, 1.2, 0.6 }, { xu + sx * 0.01, 4.72 + 0.6, zBack - 0.8 }, cyan, "Neon")
	end)

	-- ===== camper box (upper body behind the B pillar) =====
	local boxL = zBack - 0.3 - zB
	b:P("BoxUpper", "Block", { Wu, yRoof - yBelt + 0.02, boxL }, { 0, (yRoof + yBelt) / 2, zB + boxL / 2 }, col)
	b:P("TailCapUp", "Block", { Wu - 0.6, yRoof - yBelt + 0.02, 0.32 }, { 0, (yRoof + yBelt) / 2, zBack - 0.16 }, col)
	K.sym(function(sx)
		b:cylY("TailCornerUp", yRoof - yBelt, 0.6, { sx * (hu - 0.3), (yRoof + yBelt) / 2, zBack - 0.3 }, col)
	end)

	-- ===== roof (one piece, rounded edges, front roll) =====
	local rz0, rz1 = zWsTop - 0.2, zBack - 0.05
	b:roundTopZ("Roof", { Wu, roofH, rz1 - rz0 - 0.5 }, { 0, yRoof + roofH / 2, (rz0 + rz1) / 2 }, 0.3, col)
	b:cylX("RoofFront", Wu - 0.6, roofH, { 0, yRoof + roofH / 2, rz0 + 0.25 }, col)
	b:cylX("RoofRear", Wu - 0.6, roofH, { 0, yRoof + roofH / 2, rz1 - 0.25 }, col)
	K.sym(function(sx)
		b:P("RoofCornerF", "Ball", { 0.6, roofH, 0.5 }, { sx * (hu - 0.3), yRoof + roofH / 2, rz0 + 0.25 }, col)
		b:P("RoofCornerR", "Ball", { 0.6, roofH, 0.5 }, { sx * (hu - 0.3), yRoof + roofH / 2, rz1 - 0.25 }, col)
	end)
	b:P("RoofUnder", "Block", { Wu - 0.1, 0.1, rz1 - rz0 - 0.3 }, { 0, yRoof + 0.05, (rz0 + rz1) / 2 }, col)

	-- ===== hood + face =====
	local yHoodR = yWin
	local hoodL = zWsBase + 0.15 - zHood
	b:P("Hood", "Wedge", { Wu - 0.1, yHoodR - yBelt + 0.02, hoodL }, { 0, (yHoodR + yBelt) / 2, zHood + hoodL / 2 }, col)
	b:P("HoodBase", "Block", { W - 0.7, 0.04, hoodL + 0.3 }, { 0, yBelt - 0.01, zHood + hoodL / 2 - 0.15 }, col)
	b:P("Cowl", "Block", { Wu - 0.5, 0.12, 0.55 }, { 0, yHoodR + 0.03, zWsBase + 0.05 }, C.trim)
	K.sym(function(sx)
		b:P("Wiper", "Block", { 2.4, 0.07, 0.1 }, { sx * 1.5, yHoodR + 0.1, zWsBase + 0.25 }, C.black, nil, { 22, sx * 6, 0 })
		b:P("HoodCrease", "Wedge", { 0.08, yHoodR - yBelt, hoodL - 0.3 }, { sx * 2.2, (yHoodR + yBelt) / 2 + 0.03, zHood + hoodL / 2 + 0.15 }, dark)
	end)
	-- face: light bar across, headlights in black housings, two-tone pink V, grille, bumper
	local yL = 3.45
	b:P("FaceBand", "Block", { W - 1.0, 0.9, 0.08 }, { 0, yL, zFace - 0.02 }, C.black)
	b:P("FaceDRL", "Block", { W - 2.8, 0.1, 0.06 }, { 0, yL + 0.3, zFace - 0.08 }, cyan, "Neon")
	K.sym(function(sx)
		local hx = sx * 2.85
		b:P("HeadHousing", "Block", { 1.75, 0.95, 0.14 }, { hx, yL, zFace - 0.05 }, "#101014")
		b:cylZ("HeadLens", 0.12, 0.72, { hx - sx * 0.35, yL, zFace - 0.1 }, C.head, "Neon")
		b:cylZ("HeadBezel", 0.1, 0.9, { hx - sx * 0.35, yL, zFace - 0.07 }, C.chrome, "Metal")
		b:P("HeadLensIn", "Block", { 0.55, 0.45, 0.08 }, { hx + sx * 0.45, yL + 0.05, zFace - 0.1 }, "#dfe8f2", "Glass")
		b:P("Indicator", "Block", { 0.5, 0.18, 0.08 }, { hx + sx * 0.45, yL - 0.3, zFace - 0.1 }, C.amber, "Neon")
		b:P("CornerIndicator", "Block", { 0.1, 0.35, 0.45 }, { sx * (hw - 0.05), yL, zFace + 0.45 }, C.amber, "Neon")
		K.lamp(b, { name = "Fog", x = sx * 2.75, y = yB + 0.5, z = zNose + 0.02, w = 0.6, h = 0.22, dir = -1 })
		b:P("Repeater", "Block", { 0.05, 0.12, 0.35 }, { sx * (hw + 0.04), 3.75, zF - R - 0.35 }, C.amber, "Neon")
	end)
	b:P("Grille", "Block", { 2.6, 0.55, 0.1 }, { 0, 2.0, zFace - 0.03 }, C.black)
	for i = 0, 2 do
		b:P("GrilleSlat", "Block", { 2.45, 0.07, 0.06 }, { 0, 1.84 + i * 0.16, zFace - 0.09 }, "#3a3c44", "Metal")
	end
	b:cylZ("Badge", 0.08, 0.5, { 0, 2.95, zFace - 0.05 }, cyan, "Neon")
	b:cylZ("BadgeRing", 0.06, 0.66, { 0, 2.95, zFace - 0.03 }, C.chrome, "Metal")
	-- bumper
	b:roundBoxX("FrontBumper", { W - 0.4, 1.1, 0.9 }, { 0, yB + 0.5, zNose + 0.45 }, 0.32, clad)
	K.sym(function(sx)
		b:cylY("FrontBumperCorner", 1.1, 0.9, { sx * (hw - 0.2), yB + 0.5, zNose + 0.45 }, clad)
		b:P("TowEye", "Block", { 0.25, 0.22, 0.2 }, { sx * 1.9, yB + 0.15, zNose - 0.02 }, "#d42a1f")
	end)
	b:P("BumperIntake", "Block", { 3.6, 0.35, 0.08 }, { 0, yB + 0.55, zNose - 0.02 }, C.black)
	b:P("SkidPlate", "Block", { 3.6, 0.1, 1.0 }, { 0, yB - 0.05, zNose + 0.6 }, C.steel, "Metal", { -6, 0, 0 })
	K.plate(b, yB + 0.95, zNose + 0.02, -1)

	-- ===== cab glasshouse =====
	local hWs = yRoof - yHoodR
	local wsLen = math.sqrt((zWsTop - zWsBase) ^ 2 + hWs ^ 2)
	local wsAng = math.deg(math.atan((zWsTop - zWsBase) / hWs))
	local yWsMid = (yRoof + yHoodR) / 2
	K.glass(b, "Windshield", { Wu - 0.45, wsLen, 0.1 }, { 0, yWsMid, (zWsBase + zWsTop) / 2 }, { wsAng, 0, 0 })
	b:P("WsHeader", "Block", { Wu - 0.3, 0.22, 0.22 }, { 0, yRoof - 0.05, zWsTop + 0.03 }, C.black)
	local zA = zWsBase + (yWin - yHoodR) * math.tan(math.rad(wsAng))
	K.sym(function(sx)
		local x = sx * (hu - 0.1)
		local hG = yRoof - yWin
		b:P("APillar", "Block", { 0.32, wsLen + 0.05, 0.32 }, { sx * (hu - 0.16), yWsMid, (zWsBase + zWsTop) / 2 }, C.black, nil, { wsAng, 0, 0 })
		-- door strip between the shoulder and the window line
		b:P("DoorTop", "Block", { 0.26, yWin - yBelt + 0.02, zB - zA }, { sx * (hu - 0.13), (yWin + yBelt) / 2, (zA + zB) / 2 }, col)
		K.glass(b, "SideGlass", { 0.1, hG, zB - zWsTop - 0.3 }, { x, (yRoof + yWin) / 2, (zWsTop + zB - 0.3) / 2 })
		K.glass(b, "SideGlassF", { 0.1, hG, zWsTop - zA }, { x, (yRoof + yWin) / 2, (zA + zWsTop) / 2 }, nil, nil, "Wedge")
		b:P("BPillar", "Block", { 0.3, hG + 0.02, 0.55 }, { sx * (hu - 0.12), (yRoof + yWin) / 2, zB - 0.15 }, C.black)
		b:P("WinSeal", "Block", { 0.14, 0.1, zB - zA }, { sx * (hu - 0.02), yWin + 0.03, (zA + zB) / 2 }, C.black)
		b:P("DripRail", "Block", { 0.1, 0.1, zB - zWsTop + 0.2 }, { sx * (hu - 0.02), yRoof - 0.04, (zWsTop + zB) / 2 }, C.black)
		-- door shut lines + handle (front door)
		local xs = sx * (hw + 0.01)
		b:P("DoorLineF", "Block", { 0.04, yBelt - yB - 0.7, 0.05 }, { xs, (yBelt + yB + 0.7) / 2, zDash + 0.05 }, C.black)
		b:P("DoorLineR", "Block", { 0.04, yBelt - yB - 0.7, 0.05 }, { xs, (yBelt + yB + 0.7) / 2, zB - 0.02 }, C.black)
		b:P("HandleBase", "Block", { 0.05, 0.2, 0.7 }, { xs, yBelt - 0.55, zB - 0.75 }, C.black)
		K.handle(b, xs + sx * 0.02, yBelt - 0.55, zB - 0.75, sx)
		-- big van mirrors on the door corner
		b:P("MirrorArm", "Block", { 0.55, 0.14, 0.22 }, { sx * (hu + 0.25), yWin + 0.2, zA + 0.4 }, C.black)
		b:P("Mirror", "Block", { 0.3, 1.0, 0.55 }, { sx * (hu + 0.6), yWin + 0.45, zA + 0.42 }, C.black)
		b:P("MirrorCap", "Block", { 0.32, 0.45, 0.57 }, { sx * (hu + 0.6), yWin + 0.72, zA + 0.4 }, pink)
		b:P("MirrorGlass", "Block", { 0.24, 0.85, 0.04 }, { sx * (hu + 0.6), yWin + 0.45, zA + 0.71 }, "#9fb4c8", "Glass")
	end)

	-- ===== camper box: windows, sliding door (right), awning + fuel flap (left) =====
	local function sideWin(name, sx, z0, z1, y0, y1)
		local xs = sx * (hu + 0.01)
		b:P(name .. "Frame", "Block", { 0.06, y1 - y0 + 0.22, z1 - z0 + 0.22 }, { xs, (y0 + y1) / 2, (z0 + z1) / 2 }, C.black)
		b:P(name, "Block", { 0.06, y1 - y0, z1 - z0 }, { xs + sx * 0.025, (y0 + y1) / 2, (z0 + z1) / 2 }, "#16202b", "Glass", nil, 0.1, "glass")
		b:P(name .. "Shine", "Block", { 0.04, 0.08, z1 - z0 - 0.3 }, { xs + sx * 0.05, y1 - 0.25, (z0 + z1) / 2 }, "#6f8ca8", "Glass", nil, 0.3, "glass")
	end
	-- left side: long panoramic camper window + awning cassette + fuel flap
	sideWin("CamperWinL", -1, 0.4, 3.6, 5.05, 6.55)
	sideWin("CamperWinL2", -1, 4.4, 6.2, 5.05, 6.15)
	b:P("Awning", "Block", { 0.35, 0.4, 6.4 }, { -(hu + 0.2), yRoof - 0.12, 3.0 }, "#c9ccd2", "Metal")
	b:P("AwningStripe", "Block", { 0.05, 0.12, 6.4 }, { -(hu + 0.38), yRoof - 0.12, 3.0 }, pink)
	K.sym(function(sx)
		b:P("AwningCap", "Block", { 0.4, 0.45, 0.12 }, { -(hu + 0.2), yRoof - 0.12, 3.0 + sx * 3.22 }, C.black)
	end)
	b:P("FuelFlap", "Block", { 0.05, 0.55, 0.55 }, { -hw - 0.02, 3.55, zR - R - 0.7 }, dark)
	-- right side: sliding door with window, rail, handle; window over the rear arch
	local xR = hu + 0.01
	local sd0, sd1 = zB + 0.15, 2.0
	b:P("SlideDoorF", "Block", { 0.04, yRoof - 0.3 - yB - 0.6, 0.05 }, { hw + 0.01, (yRoof - 0.3 + yB + 0.6) / 2 - 0.0, sd0 }, C.black)
	b:P("SlideDoorR", "Block", { 0.04, yBelt - yB - 0.6, 0.05 }, { hw + 0.01, (yBelt + yB + 0.6) / 2, sd1 }, C.black)
	b:P("SlideDoorRU", "Block", { 0.04, yRoof - 0.3 - yBelt, 0.05 }, { xR, (yRoof - 0.3 + yBelt) / 2, sd1 }, C.black)
	b:P("SlideDoorTop", "Block", { 0.04, 0.05, sd1 - sd0 }, { xR, yRoof - 0.3, (sd0 + sd1) / 2 }, C.black)
	sideWin("SlideWin", 1, sd0 + 0.3, sd1 - 0.3, 5.05, 6.45)
	b:P("SlideRail", "Block", { 0.1, 0.14, zBack - 0.8 - sd1 }, { xR + 0.04, 6.75, (zBack - 0.8 + sd1) / 2 }, C.black)
	b:P("SlideHandleBase", "Block", { 0.05, 0.2, 0.7 }, { hw + 0.01, yBelt - 0.55, sd1 - 0.55 }, C.black)
	K.handle(b, hw + 0.03, yBelt - 0.55, sd1 - 0.55, 1)
	sideWin("CamperWinR", 1, 3.0, 6.2, 5.05, 6.15)
	-- creator badge on both sides of the box: camera icon + REC dot
	K.sym(function(sx)
		local xs = sx * (hu + 0.03)
		local bz = sx < 0 and 5.3 or 1.0
		local by = 4.55
		if sx > 0 then
			bz, by = 4.6, 4.55
		end
		b:P("CamIcon", "Block", { 0.04, 0.42, 0.7 }, { xs, by + 0.02, bz }, cyan, "Neon")
		b:P("CamIconLens", "Cylinder", { 0.05, 0.3, 0.3 }, { xs + sx * 0.02, by + 0.02, bz }, pink, "Neon")
		b:P("CamIconTab", "Wedge", { 0.04, 0.24, 0.3 }, { xs, by + 0.02, bz + sx * 0.0 + 0.48 }, cyan, "Neon", { 0, 180, 0 })
	end)

	-- ===== rear: twin doors with windows, tall tail lights, bumper, ladder, spare =====
	local zR0 = zBack + 0.01
	b:P("RearDoorSplit", "Block", { 0.06, yRoof - yB - 1.1, 0.05 }, { 0, (yRoof + yB + 1.1) / 2 - 0.1, zR0 }, C.black)
	K.sym(function(sx)
		b:P("RearWinFrame", "Block", { 2.35, 1.6, 0.06 }, { sx * 1.5, 5.85, zR0 }, C.black)
		b:P("RearWin", "Block", { 2.1, 1.35, 0.06 }, { sx * 1.5, 5.85, zR0 + 0.03 }, "#16202b", "Glass", nil, 0.1, "glass")
		local tx = sx * (hw - 0.4)
		b:P("TailHousing", "Block", { 0.66, 2.8, 0.12 }, { tx, 3.25, zR0 + 0.01 }, C.black)
		b:P("Taillight", "Block", { 0.5, 1.3, 0.1 }, { tx, 3.95, zR0 + 0.05 }, C.tail, "Neon")
		b:P("TailIndicator", "Block", { 0.5, 0.5, 0.1 }, { tx, 2.85, zR0 + 0.05 }, C.amber, "Neon")
		b:P("TailReverse", "Block", { 0.5, 0.4, 0.1 }, { tx, 2.3, zR0 + 0.05 }, C.reverse, "Neon")
		b:P("RearHandle", "Block", { 0.14, 0.55, 0.08 }, { sx * 0.35, 3.8, zR0 + 0.03 }, C.black)
		for _, hy in ipairs({ 2.0, 4.0, 6.3 }) do
			b:P("Hinge", "Block", { 0.3, 0.2, 0.1 }, { sx * (hu - 0.55), hy, zR0 + 0.03 }, C.black)
		end
		b:P("RearReflector", "Block", { 0.5, 0.15, 0.08 }, { sx * 2.9, yB + 0.75, zBack + 0.86 }, "#c0131e", "Neon")
	end)
	-- livery band across the rear doors
	b:P("RearStripePink", "Block", { W - 1.6, 0.42, 0.05 }, { 0, 2.65, zR0 + 0.02 }, pink)
	b:P("RearStripeCyan", "Block", { W - 1.6, 0.16, 0.05 }, { 0, 3.12, zR0 + 0.02 }, cyan, "Neon")
	b:P("BrakeLight3", "Block", { 1.6, 0.16, 0.1 }, { 0, yRoof - 0.2, zR0 + 0.03 }, C.tail, "Neon")
	b:roundBoxX("RearBumper", { W - 0.4, 1.0, 0.9 }, { 0, yB + 0.45, zBack + 0.35 }, 0.3, clad)
	K.sym(function(sx)
		b:cylY("RearBumperCorner", 1.0, 0.9, { sx * (hw - 0.2), yB + 0.45, zBack + 0.35 }, clad)
	end)
	b:P("RearStep", "Block", { 2.6, 0.1, 0.6 }, { 0, yB + 0.98, zBack + 0.45 }, "#4a4c53", "DiamondPlate")
	K.plate(b, 2.0, zR0 + 0.03, 1)
	b:cylZ("Exhaust", 0.6, 0.3, { -2.4, yB - 0.05, zBack + 0.55 }, C.steel, "Metal")
	-- ladder to the roof rack (right rear door)
	local lx0, lx1 = 2.05, 2.95
	K.sym(function(sx)
		local lx = sx < 0 and lx0 or lx1
		b:P("LadderRail", "Block", { 0.12, yDeck + 0.5 - 1.9, 0.12 }, { lx, (yDeck + 0.5 + 1.9) / 2, zBack + 0.22 }, C.chrome, "Metal")
	end)
	for i = 0, 7 do
		b:P("LadderRung", "Block", { lx1 - lx0, 0.08, 0.1 }, { (lx0 + lx1) / 2, 2.2 + i * 0.75, zBack + 0.22 }, C.chrome, "Metal")
	end
	for _, ly in ipairs({ 2.4, 6.6 }) do
		K.sym(function(sx)
			local lx = sx < 0 and lx0 or lx1
			b:P("LadderMount", "Block", { 0.1, 0.1, 0.22 }, { lx, ly, zBack + 0.1 }, C.black)
		end)
	end

	-- ===== roof rack (loot carrier) =====
	local rackW = Wu - 0.5
	b:P("RackDeck", "Block", { rackW - 0.3, 0.12, zRack1 - zRack0 }, { 0, yDeck - 0.06, (zRack0 + zRack1) / 2 }, rackC, "DiamondPlate")
	local nBars = 8
	for i = 0, nBars do
		local z = zRack0 + 0.1 + i * (zRack1 - zRack0 - 0.2) / nBars
		b:P("RackBar", "Block", { rackW, 0.14, 0.18 }, { 0, yDeck - 0.17, z }, C.black, "Metal")
	end
	K.sym(function(sx)
		local x = sx * (rackW / 2)
		b:cylZ("RackRail", zRack1 - zRack0, 0.16, { x, yDeck + 0.42, (zRack0 + zRack1) / 2 }, C.black, "Metal")
		b:cylZ("RackRailLow", zRack1 - zRack0, 0.12, { x, yDeck + 0.02, (zRack0 + zRack1) / 2 }, C.black, "Metal")
		for i = 0, 5 do
			local z = zRack0 + 0.1 + i * (zRack1 - zRack0 - 0.2) / 5
			b:P("RackPost", "Block", { 0.1, 0.45, 0.1 }, { x, yDeck + 0.2, z }, C.black, "Metal")
		end
		for _, fz in ipairs({ zRack0 + 0.4, (zRack0 + zRack1) / 2, zRack1 - 0.4 }) do
			b:P("RackFoot", "Block", { 0.3, yDeck - 0.2 - yTop + 0.04, 0.4 }, { x, (yDeck - 0.2 + yTop) / 2, fz }, "#3a3c43", "Metal")
		end
	end)
	-- front wind fairing with a pink LED bar
	b:P("RackFairing", "Wedge", { rackW, 0.45, 0.6 }, { 0, yDeck + 0.12, zRack0 - 0.2 }, rackC)
	b:P("RackLED", "Block", { rackW - 0.8, 0.12, 0.08 }, { 0, yDeck + 0.18, zRack0 - 0.38 }, pink, "Neon", { 37, 0, 0 })
	-- vlog rig: mast with a ring light + phone at the rear-right rack corner
	local mx, mz = rackW / 2 - 0.5, zRack1 - 0.35
	b:cylY("Mast", 1.6, 0.14, { mx, yDeck + 0.8, mz }, C.black, "Metal")
	local ringY, ringD = yDeck + 2.1, 1.4
	for i = 0, 11 do
		local a = math.rad(i * 30)
		b:P("RingLight", "Block", { 0.12, 0.14, ringD * 0.27 }, { mx, ringY + math.cos(a) * ringD / 2, mz + math.sin(a) * ringD / 2 }, "#fff2fa", "Neon", { i * 30, 0, 0 })
	end
	b:P("Phone", "Block", { 0.08, 0.55, 0.3 }, { mx, ringY, mz }, C.black)
	b:P("PhoneScreen", "Block", { 0.04, 0.45, 0.24 }, { mx - 0.05, ringY, mz }, cyan, "Neon")
	-- LIVE beacon at the rear-left rack corner
	b:P("LiveBox", "Block", { 0.6, 0.35, 0.35 }, { -(rackW / 2 - 0.45), yDeck + 0.65, zRack1 - 0.3 }, "#ff2a3d", "Neon")
	b:cylY("LivePost", 0.45, 0.12, { -(rackW / 2 - 0.45), yDeck + 0.25, zRack1 - 0.3 }, C.black)
	-- roof marker lights (front amber)
	for i = -1, 1 do
		b:P("Marker", "Block", { 0.3, 0.1, 0.16 }, { i * 0.6, yTop - 0.02, rz0 + 0.12 }, C.amber, "Neon")
	end

	-- ===== interior =====
	b:P("CabFloor", "Block", { Wu - 0.5, 0.12, zB - zDash }, { 0, yFloor - 0.06, (zB + zDash) / 2 }, C.interior, nil, nil, nil, "interior")
	K.dash(b, Wu - 0.5, yWin + 0.6, zWsBase + 0.75)
	b:P("DashFascia", "Block", { Wu - 0.6, yWin + 0.15 - yFloor, 0.3 }, { 0, (yWin + 0.15 + yFloor) / 2, zDash + 0.15 }, C.interior, nil, nil, nil, "interior")
	b:P("DashScreen", "Block", { 1.1, 0.6, 0.08 }, { 0.2, yWin + 0.62, zWsBase + 1.38 }, "#0f1824", "Glass", { -12, 0, 0 }, nil, "interior")
	b:P("DashScreenGlow", "Block", { 0.9, 0.45, 0.04 }, { 0.2, yWin + 0.62, zWsBase + 1.43 }, cyan, "Neon", { -12, 0, 0 }, nil, "interior")
	b:P("AmbientLED", "Block", { Wu - 0.8, 0.06, 0.06 }, { 0, yWin + 0.08, zWsBase + 1.36 }, pink, "Neon", nil, nil, "interior")
	K.seat(b, seatX, yFloor, seatZ, C.seat, 1.0)
	K.seat(b, -seatX, yFloor, seatZ, C.seat, 1.0)
	K.sym(function(sx)
		b:P("SeatStripe", "Block", { 0.3, 1.5, 0.05 }, { sx * 1.6, yFloor + 1.3, seatZ + 0.55 }, pink, "Fabric", { 12, 0, 0 }, nil, "interior")
	end)
	b:P("Console", "Block", { 1.0, 0.8, 1.8 }, { 0, yFloor + 0.4, seatZ - 0.4 }, C.interior, nil, nil, nil, "interior")
	b:P("GearStick", "Block", { 0.12, 0.6, 0.12 }, { 0, yFloor + 1.05, seatZ - 0.9 }, C.black, nil, { -20, 0, 0 }, nil, "interior")
	K.steering(b, seatX, yWin + 0.45, zDash + 1.0)
	b:P("Bulkhead", "Block", { Wu - 0.3, yRoof - yFloor, 0.12 }, { 0, (yRoof + yFloor) / 2, zB - 0.02 }, "#55575f", nil, nil, nil, "interior")
	b:P("BulkheadLED", "Block", { Wu - 0.8, 0.06, 0.05 }, { 0, yRoof - 0.35, zB - 0.1 }, pink, "Neon", nil, nil, "interior")
	b:P("CabCeiling", "Block", { Wu - 0.3, 0.1, zB - zWsTop + 0.2 }, { 0, yRoof - 0.02, (zWsTop + zB) / 2 }, "#6b6d74", nil, nil, nil, "interior")
	b:P("Visor", "Block", { 1.4, 0.08, 0.6 }, { seatX, yRoof - 0.12, zWsTop + 0.45 }, C.interior, nil, nil, nil, "interior")

	-- ===== drive meta =====
	local crates = {}
	for _, cz in ipairs({ 4.05, 6.05 }) do
		for _, cx in ipairs({ -1.0, 1.0 }) do
			table.insert(crates, { cx, yDeck, cz })
		end
	end
	local META = {
		wheelR = r,
		wheelX = track,
		seatX = seatX,
		seatY = seatY,
		seatZ = seatZ,
		crateMounts = crates,
		cargoSlots = { { 0, yDeck, -2.55 }, { 0, yDeck, -0.3 }, { 0, yDeck, 1.95 } },
	}
	return b:spec(p.id, G.info.name, {
		meta = META,
		dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zR }, length = zBack + 0.8 - zNose, width = W, height = yDeck + 0.5 }),
	})
end

G.samples = {
	{ id = "drive_van", color = "#ffffff" },
}

return G
