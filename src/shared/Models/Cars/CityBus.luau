--!nonstrict
-- "City Bus" — low-floor 12 m city bus (one-box). Front = -Z, ground y = 0, doors on our right (+X).
-- Hollow body: thin side walls with real wheel arches, huge black-framed windows, 3 double glass doors,
-- seats + yellow handrails visible inside, flat split windshield, orange destination display, roof pods,
-- rear engine grille + engine tower louvre (rear left).
local K = require(script.Parent.CarKit)
local G = {}
G.info = { name = "City Bus", category = "bus" }

function G.build(p)
	local col = p.color or "#e3262d"
	local roofC = p.roof or "#f3f3f1"
	local skirtC = p.skirt or "#26272c"
	local seatC = p.seat or "#2f4f9a"
	local b = K.new()
	local C = K.C
	local dark = K.shade(col, 0.82)
	local frame = "#17181c" -- black window frames
	local rail = "#f2c200" -- yellow handrails
	local floorC = "#4a4d55"

	-- ===== manifest (studs) =====
	local W, L = 8.4, 37.0
	local r, ww = 1.75, 1.2
	local zF, zRr = -12.0, 11.5 -- 6.5 from the front, 7.0 from the rear
	local track = W / 2 - ww / 2 + 0.05
	local zNose, zTail = -L / 2, L / 2
	local R = r + 0.25 -- arch radius
	local yB = 0.7 -- body bottom
	local yFloor = 1.45 -- low floor top
	local ySill = 4.0 -- window bottom (above the arches)
	local yWinTop = 8.75 -- window top
	local yRoof = 9.0 -- roof slab bottom
	local roofH = 0.75 -- roof slab (top = 9.75); pods take the bus to ~10.5
	local t = 0.3 -- wall thickness
	local xWall = W / 2 - t / 2
	-- door openings on the right side (z ranges)
	local doors = { { -17.75, -14.25 }, { -2.0, 1.5 }, { 5.3, 8.8 } }
	local arches = { { z = zF, y = r, R = R }, { z = zRr, y = r, R = R } }
	local zEngine = 14.0 -- engine tower (rear left) starts here

	-- ===== wheels =====
	K.wheels(b, track, r, ww, { { z = zF }, { z = zRr } }, { style = "steel", rim = "#cfd3d9", hubcap = "#e8ebef", hub = "#9aa1aa" })

	-- ===== thin side walls with arch cut-outs (sill to body bottom) =====
	local function wallBlock(sx, z0, z1, yb, y1, c)
		if z1 - z0 > 0.001 and y1 - yb > 0.001 then
			b:P("Wall", "Block", { t, y1 - yb, z1 - z0 }, { sx * xWall, (y1 + yb) / 2, (z0 + z1) / 2 }, c or col)
		end
	end
	local function wallRun(sx, z0, z1, y0, y1)
		local cursor = z0
		for _, a in ipairs(arches) do
			if a.z > z0 and a.z < z1 then
				wallBlock(sx, cursor, a.z - a.R, y0, y1)
				local n = 10
				for i = 0, n - 1 do
					local s0 = a.z - a.R + i * 2 * a.R / n
					local s1 = s0 + 2 * a.R / n
					local zi = math.min(math.abs(s0 - a.z), math.abs(s1 - a.z))
					local zm = (s0 < a.z and s1 > a.z) and 0 or zi
					local yb = math.max(y0, a.y + math.sqrt(math.max(0, a.R * a.R - zm * zm)))
					wallBlock(sx, s0, s1, math.min(yb, y1), y1)
				end
				cursor = a.z + a.R
			end
		end
		wallBlock(sx, cursor, z1, y0, y1)
	end
	local zW0, zW1 = zNose + 0.5, zTail - 0.5
	K.sym(function(sx)
		if sx < 0 then
			wallRun(sx, zW0, zW1, yB, ySill)
		else
			local c = zW0
			for _, d in ipairs(doors) do
				wallRun(sx, c, d[1], yB, ySill)
				c = d[2]
			end
			wallRun(sx, c, zW1, yB, ySill)
		end
		-- arch lips (black) + dark wheel wells + interior wheel housings
		for _, a in ipairs(arches) do
			K.archLip(b, { x = sx * (W / 2 - 0.1), y = r, z = a.z, R = R - 0.1, color = skirtC, width = 0.36, thick = 0.35, segments = 12, from = -90, to = 90 })
			b:P("WheelWell", "Block", { 1.4, r + R - yB, 2 * R - 0.1 }, { sx * (W / 2 - t - 0.7 + 0.02), (r + R + yB) / 2, a.z }, "#0d0d10")
			b:P("WheelHousing", "Block", { 2.1, 0.45, 2 * R + 0.2 }, { sx * (W / 2 - t - 1.05), r + R + 0.2, a.z }, "#5b5e66", nil, nil, nil, "interior")
		end
	end)

	-- ===== floor (centre slab + outer strips that skip the wheels) =====
	b:P("Floor", "Block", { 2 * (track - ww / 2 - 0.15), yFloor - yB, zW1 - zW0 }, { 0, (yFloor + yB) / 2, (zW0 + zW1) / 2 }, floorC)
	K.sym(function(sx)
		local x0 = track - ww / 2 - 0.15
		local x1 = W / 2 - t + 0.02
		local cuts = { zW0, zF - R, zF + R, zRr - R, zRr + R, zW1 }
		for i = 1, #cuts, 2 do
			b:P("FloorSide", "Block", { x1 - x0, yFloor - yB, cuts[i + 1] - cuts[i] }, { sx * (x0 + x1) / 2, (yFloor + yB) / 2, (cuts[i] + cuts[i + 1]) / 2 }, floorC)
		end
	end)
	-- interior floor covering + raised rear platform over the engine
	b:P("FloorTop", "Block", { W - 2 * t - 0.05, 0.05, zW1 - zW0 - 0.4 }, { 0, yFloor + 0.02, (zW0 + zW1) / 2 }, "#5d6068", nil, nil, nil, "interior")
	b:P("RearPlatform", "Block", { W - 2 * t - 0.05, 1.3, zW1 - (zRr + R) }, { 0, yFloor + 0.65, (zW1 + zRr + R) / 2 }, "#53565e", nil, nil, nil, "interior")

	-- ===== black skirt along the bottom of the sides =====
	K.sym(function(sx)
		local xs = sx * (W / 2 + 0.03)
		local spans = { { zW0 + 0.2, zF - R - 0.05 }, { zF + R + 0.05, zRr - R - 0.05 }, { zRr + R + 0.05, zW1 - 0.1 } }
		for _, s in ipairs(spans) do
			local zs0, zs1 = s[1], s[2]
			if sx > 0 then
				-- skip door openings
				for _, d in ipairs(doors) do
					if d[1] > zs0 and d[1] < zs1 then
						b:P("Skirt", "Block", { 0.08, 0.6, d[1] - zs0 }, { xs, yB + 0.3, (zs0 + d[1]) / 2 }, skirtC)
						zs0 = d[2]
					end
				end
			end
			if zs1 > zs0 then
				b:P("Skirt", "Block", { 0.08, 0.6, zs1 - zs0 }, { xs, yB + 0.3, (zs0 + zs1) / 2 }, skirtC)
			end
		end
		-- white pinstripe under the windows
		local ys = ySill - 0.35
		local zs0 = zW0 + 0.3
		if sx > 0 then
			for _, d in ipairs(doors) do
				b:P("Pinstripe", "Block", { 0.06, 0.14, d[1] - zs0 - 0.1 }, { xs, ys, (zs0 + d[1] - 0.1) / 2 }, p.accent or "#f4f4f4")
				zs0 = d[2] + 0.1
			end
		end
		b:P("Pinstripe", "Block", { 0.06, 0.14, zW1 - 0.3 - zs0 }, { xs, ys, (zs0 + zW1 - 0.3) / 2 }, p.accent or "#f4f4f4")
	end)

	-- ===== window band: glass, black pillars, frames =====
	local yWinMid = (ySill + yWinTop) / 2
	local hWin = yWinTop - ySill
	local function windowRun(sx, z0, z1, n)
		local xg = sx * (W / 2 - 0.12)
		K.glass(b, "SideWindow", { 0.08, hWin, z1 - z0 }, { xg, yWinMid, (z0 + z1) / 2 })
		-- pillars (n segments => n+1 pillars)
		for i = 0, n do
			local z = z0 + i * (z1 - z0) / n
			b:P("WinPillar", "Block", { 0.3, hWin, 0.32 }, { sx * (W / 2 - 0.1), yWinMid, z }, frame)
		end
		-- sliding top-lights (small openable panes) on every other window
		for i = 0, n - 1, 2 do
			local z = z0 + (i + 0.5) * (z1 - z0) / n
			b:P("TopLightFrame", "Block", { 0.06, 0.08, (z1 - z0) / n - 0.4 }, { sx * (W / 2 - 0.04), yWinTop - 1.1, z }, frame)
		end
	end
	K.sym(function(sx)
		local xs = sx * (W / 2 - 0.1)
		if sx < 0 then
			windowRun(sx, zW0 + 0.6, zF + R + 0.3, 3)
			windowRun(sx, zF + R + 0.3, zEngine, 6)
			-- engine tower louvre panel instead of the last window (rear left)
			b:P("EngineTower", "Block", { t, hWin, zW1 - zEngine }, { sx * xWall, yWinMid, (zEngine + zW1) / 2 }, col)
			b:P("EngineLouvreBg", "Block", { 0.06, hWin - 1.6, zW1 - zEngine - 1.2 }, { sx * (W / 2 + 0.02), yWinMid + 0.3, (zEngine + zW1) / 2 }, "#111216")
			for i = 0, 8 do
				b:P("EngineLouvre", "Block", { 0.12, 0.12, zW1 - zEngine - 1.3 }, { sx * (W / 2 + 0.05), ySill + 1.35 + i * 0.36, (zEngine + zW1) / 2 }, "#3b3d44", "Metal", { 25, 0, 0 })
			end
			b:P("EngineTowerTop", "Block", { t + 0.1, 0.16, zW1 - zEngine }, { sx * xWall, yWinTop, (zEngine + zW1) / 2 }, frame)
		else
			-- right side: windows between the doors
			windowRun(sx, doors[1][2], doors[2][1], 4)
			windowRun(sx, doors[2][2], doors[3][1], 1)
			windowRun(sx, doors[3][2], zW1 - 0.6, 3)
		end
		-- continuous frame strips top & bottom of the window band (gaps at the doors are covered by door headers)
		b:P("WinFrameTop", "Block", { 0.3, 0.3, zW1 - zW0 }, { xs, yWinTop + 0.1, (zW0 + zW1) / 2 }, frame)
		local zs0 = zW0
		if sx > 0 then
			for _, d in ipairs(doors) do
				b:P("WinFrameBot", "Block", { 0.3, 0.16, d[1] - zs0 }, { xs, ySill + 0.02, (zs0 + d[1]) / 2 }, frame)
				zs0 = d[2]
			end
		end
		b:P("WinFrameBot", "Block", { 0.3, 0.16, zW1 - zs0 }, { xs, ySill + 0.02, (zs0 + zW1) / 2 }, frame)
	end)
	-- front corner glass (left side, behind the driver) and front corner pillars
	K.sym(function(sx)
		b:P("FrontCornerPillar", "Block", { 0.34, hWin + 0.2, 0.7 }, { sx * (W / 2 - 0.17), yWinMid + 0.1, zW0 + 0.3 }, frame)
		b:P("RearCornerPillar", "Block", { 0.34, hWin + 0.2, 0.7 }, { sx * (W / 2 - 0.17), yWinMid + 0.1, zW1 - 0.3 }, frame)
	end)

	-- ===== doors (right side): double glass leaves + header + rubber edges =====
	local xD = W / 2 - 0.12
	for di, d in ipairs(doors) do
		local z0, z1 = d[1], d[2]
		local zm = (z0 + z1) / 2
		local yTop = yWinTop - 0.05
		local hD = yTop - (yFloor + 0.05)
		local yDm = (yTop + yFloor + 0.05) / 2
		b:P("DoorHeader", "Block", { 0.34, 0.4, z1 - z0 + 0.3 }, { W / 2 - 0.1, yWinTop + 0.15, zm }, frame)
		b:P("DoorJambF", "Block", { 0.36, yWinTop - yB, 0.22 }, { W / 2 - 0.12, (yWinTop + yB) / 2, z0 + 0.05 }, frame)
		b:P("DoorJambR", "Block", { 0.36, yWinTop - yB, 0.22 }, { W / 2 - 0.12, (yWinTop + yB) / 2, z1 - 0.05 }, frame)
		b:P("DoorStep", "Block", { 0.5, 0.12, z1 - z0 }, { W / 2 - 0.3, yFloor - 0.04, zm }, "#c9a200", "DiamondPlate")
		for _, side in ipairs({ -1, 1 }) do
			local lz = zm + side * (z1 - z0) / 4
			local lw = (z1 - z0) / 2 - 0.12
			K.glass(b, "DoorGlass", { 0.08, hD, lw }, { xD, yDm, lz })
			b:P("DoorFrameTop", "Block", { 0.16, 0.25, lw }, { xD + 0.02, yTop - 0.1, lz }, frame)
			b:P("DoorFrameBot", "Block", { 0.16, 0.55, lw }, { xD + 0.02, yFloor + 0.3, lz }, frame)
			b:P("DoorFrameMid", "Block", { 0.14, 0.14, lw }, { xD + 0.02, yDm - 0.5, lz }, frame)
			b:P("DoorEdge", "Block", { 0.18, hD, 0.14 }, { xD + 0.02, yDm, zm + side * 0.07 }, frame)
			b:P("DoorEdgeOuter", "Block", { 0.16, hD, 0.1 }, { xD + 0.02, yDm, zm + side * (lw + 0.07) }, frame)
		end
		-- door-open buttons (green) beside the doors + handrail poles at the door edges
		b:P("DoorButton", "Block", { 0.06, 0.22, 0.22 }, { W / 2 + 0.01, 4.6, z1 + 0.35 }, "#2bd65a", "Neon")
		for _, zz in ipairs({ z0 + 0.35, z1 - 0.35 }) do
			b:cylY("DoorPole", yRoof - yFloor, 0.14, { W / 2 - 0.75, (yRoof + yFloor) / 2, zz }, rail, "SmoothPlastic", "interior")
		end
	end

	-- ===== roof =====
	b:roundTopZ("Roof", { W, roofH, L - 0.9 }, { 0, yRoof + roofH / 2, 0 }, 0.45, roofC)
	b:P("RoofBelt", "Block", { W + 0.04, 0.3, L - 1.0 }, { 0, yRoof + 0.05, 0 }, col)
	-- roof front/rear rounded caps
	b:cylX("RoofCapF", W - 0.9, roofH * 2 - 0.2, { 0, yRoof + 0.1, zNose + 0.95 }, roofC)
	b:cylX("RoofCapR", W - 0.9, roofH * 2 - 0.2, { 0, yRoof + 0.1, zTail - 0.95 }, roofC)
	-- roof pods: battery/gas pod at the front half, AC unit at the rear
	local yRT = yRoof + roofH
	b:roundBoxZ("RoofPod", { 6.0, 0.7, 13.5 }, { 0, yRT + 0.33, -7.5 }, 0.3, roofC)
	b:P("RoofPodNose", "Wedge", { 6.0 - 0.6, 0.66, 1.2 }, { 0, yRT + 0.33, -7.5 - 6.75 - 0.58 }, roofC)
	for i = -2, 2 do
		b:P("PodSeam", "Block", { 6.04, 0.04, 0.08 }, { 0, yRT + 0.36, -7.5 + i * 2.6 }, K.shade(roofC, 0.8))
	end
	b:roundBoxZ("ACUnit", { 6.4, 0.75, 6.0 }, { 0, yRT + 0.36, 7.5 }, 0.3, K.shade(roofC, 0.93))
	for _, fz in ipairs({ 6.0, 9.0 }) do
		K.sym(function(sx)
			b:cylY("ACFan", 0.1, 1.6, { sx * 1.6, yRT + 0.74, fz }, "#2a2b31")
			b:cylY("ACFanHub", 0.14, 0.5, { sx * 1.6, yRT + 0.76, fz }, "#6a6d75", "Metal")
		end)
	end
	K.sym(function(sx)
		b:P("ACGrille", "Block", { 0.06, 0.45, 5.0 }, { sx * 3.22, yRT + 0.36, 7.5 }, "#2a2b31")
	end)
	b:P("Hatch", "Block", { 2.2, 0.16, 2.2 }, { 0, yRT + 0.08, 1.6 }, K.shade(roofC, 0.85))
	b:P("EngineIntake", "Block", { 3.0, 0.45, 2.4 }, { -1.6, yRT + 0.2, 15.6 }, K.shade(roofC, 0.88))
	b:P("EngineIntakeGrille", "Block", { 2.6, 0.06, 2.0 }, { -1.6, yRT + 0.44, 15.6 }, "#2a2b31")

	-- ===== front face =====
	local zFr = zNose
	local yWsB, yWsT = 2.75, 8.05
	-- rounded vertical front corners
	K.sym(function(sx)
		local x = sx * (W / 2 - 0.5)
		local yCapTop = yRoof + roofH - 0.45
		-- front corner: paint below the windshield, black wrap around the glass + display, roof colour cap
		b:cylY("FrontCorner", yWsB - yB, 1.0, { x, (yWsB + yB) / 2, zFr + 0.5 }, col)
		b:cylY("FrontCornerBlack", yRoof + 0.45 - yWsB, 1.0, { x, (yRoof + 0.45 + yWsB) / 2, zFr + 0.5 }, frame)
		b:cylY("FrontCornerCap", yCapTop - (yRoof + 0.45), 1.0, { x, (yCapTop + yRoof + 0.45) / 2, zFr + 0.5 }, roofC)
		b:P("FrontCornerBall", "Ball", { 1.0, 1.0, 1.0 }, { x, yCapTop, zFr + 0.5 }, roofC)
		-- rear corner: paint up to the rear window, black around it, roof colour cap
		b:cylY("RearCorner", 6.3 - yB, 1.0, { x, (6.3 + yB) / 2, zTail - 0.5 }, col)
		b:cylY("RearCornerBlack2", yWinTop + 0.25 - 6.3, 1.0, { x, (yWinTop + 0.25 + 6.3) / 2, zTail - 0.5 }, frame)
		b:cylY("RearCornerCap", yCapTop - (yWinTop + 0.25), 1.0, { x, (yCapTop + yWinTop + 0.25) / 2, zTail - 0.5 }, roofC)
		b:P("RearCornerBall", "Ball", { 1.0, 1.0, 1.0 }, { x, yCapTop, zTail - 0.5 }, roofC)
	end)
	b:P("FrontLower", "Block", { W - 1.0, yWsB - yB, 1.0 }, { 0, (yWsB + yB) / 2, zFr + 0.5 }, col)
	-- windshield: big flat pane split by a thin bar, slight rake
	local wsRake = 3
	K.glass(b, "Windshield", { W - 1.1, yWsT - yWsB, 0.1 }, { 0, (yWsT + yWsB) / 2, zFr + 0.3 }, { wsRake, 0, 0 })
	b:P("WsSplit", "Block", { 0.12, yWsT - yWsB, 0.14 }, { 0, (yWsT + yWsB) / 2, zFr + 0.26 }, frame, nil, { wsRake, 0, 0 })
	b:P("WsFrameBot", "Block", { W - 1.0, 0.2, 0.3 }, { 0, yWsB, zFr + 0.2 }, frame)
	-- destination display (black box with orange Neon "text" bars)
	local yDs0, yDs1 = yWsT, yRoof + 0.45
	b:P("DestBox", "Block", { W - 1.0, yDs1 - yDs0, 0.6 }, { 0, (yDs0 + yDs1) / 2, zFr + 0.45 }, frame)
	local yDm = (yDs0 + yDs1) / 2
	-- route number (left) + destination "words" (bars of varied length, two rows)
	b:P("DestNum", "Block", { 0.9, 0.62, 0.06 }, { -2.85, yDm, zFr + 0.12 }, "#ff8a12", "Neon")
	b:P("DestNumGap", "Block", { 0.1, 0.62, 0.08 }, { -2.85, yDm, zFr + 0.1 }, frame)
	local words = { { -1.75, 1.1 }, { -0.35, 1.4 }, { 1.05, 0.8 }, { 2.25, 1.2 } }
	for _, wd in ipairs(words) do
		b:P("DestText", "Block", { wd[2], 0.22, 0.06 }, { wd[1] + wd[2] / 2 - 0.4, yDm + 0.17, zFr + 0.12 }, "#ff9d2e", "Neon")
	end
	for _, wd in ipairs({ { -1.75, 2.0 }, { 0.55, 1.5 } }) do
		b:P("DestText2", "Block", { wd[2], 0.14, 0.06 }, { wd[1] + wd[2] / 2 - 0.4, yDm - 0.2, zFr + 0.12 }, "#ff9d2e", "Neon")
	end
	-- front cap above the display (roof colour)
	b:P("FrontCap", "Block", { W - 1.0, yRoof + roofH - yDs1, 1.0 }, { 0, (yRoof + roofH + yDs1) / 2, zFr + 0.5 }, roofC)
	-- bumper, lights, plate, wipers
	b:roundBoxX("FrontBumper", { W - 0.2, 0.95, 0.6 }, { 0, yB + 0.47, zFr + 0.25 }, 0.25, skirtC)
	b:P("FrontGrilleSlot", "Block", { 3.2, 0.35, 0.08 }, { 0, yB + 1.5, zFr - 0.03 }, frame)
	K.plate(b, yB + 0.5, zFr - 0.05, -1, 1.8)
	K.sym(function(sx)
		local hx = sx * 2.85
		b:P("HeadCluster", "Block", { 1.9, 0.75, 0.12 }, { hx, yB + 1.55, zFr - 0.03 }, frame)
		K.roundLamp(b, { name = "Headlight", x = hx - sx * 0.45, y = yB + 1.55, z = zFr - 0.06, d = 0.5, dir = -1, bezel = "#3a3c44" })
		K.roundLamp(b, { name = "HighBeam", x = hx + sx * 0.2, y = yB + 1.55, z = zFr - 0.06, d = 0.42, dir = -1, bezel = "#3a3c44" })
		b:P("FrontIndicator", "Block", { 0.3, 0.42, 0.1 }, { hx + sx * 0.72, yB + 1.55, zFr - 0.1 }, C.amber, "Neon")
		b:P("HeadDRL", "Block", { 1.7, 0.08, 0.08 }, { hx, yB + 1.12, zFr - 0.06 }, C.drl, "Neon")
		b:P("FrontMarker", "Block", { 0.3, 0.14, 0.1 }, { sx * 3.4, yRoof + 0.55, zFr - 0.02 }, C.amber, "Neon")
		-- wipers (long, parked low)
		b:P("Wiper", "Block", { 0.08, 2.8, 0.08 }, { sx * 1.6, yWsB + 1.5, zFr + 0.12 }, frame, nil, { 0, 0, sx * 76 })
		-- "rabbit ear" mirrors hanging forward from the top corners
		local mx = sx * (W / 2 + 0.15)
		b:P("MirrorArmTop", "Block", { 0.14, 0.14, 1.5 }, { mx, yRoof - 0.2, zFr - 0.45 }, frame)
		b:P("MirrorArmBase", "Block", { 0.3, 0.3, 0.3 }, { sx * (W / 2 - 0.05), yRoof - 0.2, zFr + 0.35 }, frame)
		b:P("MirrorArmDown", "Block", { 0.14, 1.3, 0.14 }, { mx, yRoof - 0.85, zFr - 1.15 }, frame)
		b:P("MirrorHead", "Block", { 0.3, 1.35, 0.75 }, { mx + sx * 0.05, yRoof - 2.1, zFr - 1.15 }, frame)
		b:P("MirrorGlass", "Block", { 0.24, 1.2, 0.04 }, { mx + sx * 0.05, yRoof - 2.1, zFr - 0.77 }, "#9fb4c8", "Glass")
	end)

	-- ===== rear face =====
	local zBk = zTail
	local yRw0, yRw1 = 6.3, yWinTop
	b:P("RearLower", "Block", { W - 1.0, yRw0 - yB, 1.0 }, { 0, (yRw0 + yB) / 2, zBk - 0.5 }, col)
	K.glass(b, "RearWindow", { W - 1.2, yRw1 - yRw0, 0.1 }, { 0, (yRw0 + yRw1) / 2, zBk - 0.35 })
	b:P("RearWinFrame", "Block", { W - 1.0, 0.22, 0.3 }, { 0, yRw0, zBk - 0.25 }, frame)
	b:P("RearTop", "Block", { W - 1.0, yRoof + roofH - yRw1, 1.0 }, { 0, (yRoof + roofH + yRw1) / 2, zBk - 0.5 }, roofC)
	b:P("RearRouteBox", "Block", { 1.6, 0.5, 0.08 }, { 0, yRw1 + 0.35, zBk + 0.02 }, frame)
	b:P("RearRoute", "Block", { 1.2, 0.32, 0.06 }, { 0, yRw1 + 0.35, zBk + 0.05 }, "#ff8a12", "Neon")
	-- engine compartment door with louvres
	local yE0, yE1 = 1.75, 5.2
	b:P("EngineDoor", "Block", { 5.0, yE1 - yE0, 0.08 }, { 0, (yE0 + yE1) / 2, zBk + 0.02 }, dark)
	b:P("EngineGrilleBg", "Block", { 4.2, 1.9, 0.06 }, { 0, yE0 + 1.25, zBk + 0.05 }, "#111216")
	for i = 0, 6 do
		b:P("EngineSlat", "Block", { 4.1, 0.1, 0.16 }, { 0, yE0 + 0.45 + i * 0.27, zBk + 0.1 }, "#3b3d44", "Metal", { -30, 0, 0 })
	end
	b:P("EngineDoorLine", "Block", { 5.0, 0.05, 0.04 }, { 0, yE1, zBk + 0.06 }, frame)
	K.plate(b, yE1 - 0.6, zBk + 0.06, 1, 1.8)
	K.sym(function(sx)
		local tx = sx * (W / 2 - 0.4)
		b:P("TailHousing", "Block", { 0.65, 4.0, 0.14 }, { tx, 3.6, zBk + 0.03 }, frame)
		b:P("Taillight", "Block", { 0.5, 1.4, 0.1 }, { tx, 4.6, zBk + 0.08 }, C.tail, "Neon")
		b:P("TailIndicator", "Block", { 0.5, 0.7, 0.1 }, { tx, 3.35, zBk + 0.08 }, C.amber, "Neon")
		b:P("TailReverse", "Block", { 0.5, 0.55, 0.1 }, { tx, 2.55, zBk + 0.08 }, C.reverse, "Neon")
		b:P("TailFog", "Block", { 0.5, 0.35, 0.1 }, { tx, 1.95, zBk + 0.08 }, "#c0131e", "Neon")
		b:P("RearMarker", "Block", { 0.3, 0.14, 0.1 }, { sx * 3.4, yRoof + 0.55, zBk + 0.02 }, C.tail, "Neon")
		b:P("SideMarker", "Block", { 0.05, 0.16, 0.36 }, { sx * (W / 2 + 0.06), yB + 0.95, 0 }, C.amber, "Neon")
		b:P("SideMarkerR", "Block", { 0.05, 0.16, 0.36 }, { sx * (W / 2 + 0.06), yB + 0.95, zTail - 2.2 }, C.amber, "Neon")
	end)
	b:roundBoxX("RearBumper", { W - 0.2, 0.95, 0.6 }, { 0, yB + 0.47, zBk - 0.25 }, 0.25, skirtC)
	b:P("BrakeLightHigh", "Block", { 2.4, 0.14, 0.08 }, { 0, yRoof + 0.2, zBk + 0.02 }, C.tail, "Neon")

	-- ===== side details: side destination display (right, behind the front door), rub strips =====
	b:P("SideDestBox", "Block", { 0.1, 0.6, 3.0 }, { W / 2 - 0.35, yWinTop - 0.45, doors[1][2] + 2.0 }, frame, nil, nil, nil, "interior")
	b:P("SideDestText", "Block", { 0.06, 0.2, 2.2 }, { W / 2 - 0.29, yWinTop - 0.4, doors[1][2] + 2.0 }, "#ff9d2e", "Neon", nil, nil, "interior")
	b:P("SideDestNum", "Block", { 0.06, 0.4, 0.5 }, { W / 2 - 0.29, yWinTop - 0.45, doors[1][2] + 0.75 }, "#ff8a12", "Neon", nil, nil, "interior")
	b:P("FuelFlap", "Block", { 0.06, 0.6, 0.7 }, { -W / 2 - 0.02, 2.3, zRr - R - 1.2 }, dark)
	b:P("ServiceFlap", "Block", { 0.06, 1.4, 2.6 }, { -W / 2 - 0.02, 2.4, -5.0 }, dark)
	b:P("ServiceFlapLine", "Block", { 0.06, 1.3, 2.5 }, { -W / 2 - 0.035, 2.4, -5.0 }, col)

	-- ===== interior =====
	-- driver: dash, seat, big flat steering wheel, cab partition
	b:P("DriverDash", "Block", { W - 1.2, 0.8, 1.4 }, { 0, yWsB + 0.2, zFr + 1.3 }, "#1f2026", nil, nil, nil, "interior")
	b:P("DriverDashTop", "Block", { W - 1.2, 0.12, 1.5 }, { 0, yWsB + 0.66, zFr + 1.25 }, C.black, nil, { -5, 0, 0 }, nil, "interior")
	b:P("TicketMachine", "Block", { 0.7, 1.0, 0.6 }, { 1.0, yWsB + 1.0, zFr + 2.4 }, "#3a3b44", nil, nil, nil, "interior")
	b:P("SeatPedestal", "Block", { 1.0, 1.0, 1.0 }, { -2.5, yFloor + 0.5, zFr + 3.8 }, C.black, nil, nil, nil, "interior")
	K.seat(b, -2.5, yFloor + 1.0, zFr + 3.8, "#33343c", 1.0)
	b:P("SteeringWheel", "Cylinder", { 0.12, 1.5, 1.5 }, { -2.5, yWsB + 1.0, zFr + 2.45 }, C.black, nil, { -55, 90, 0 }, nil, "interior")
	b:P("SteeringHub", "Cylinder", { 0.16, 0.5, 0.5 }, { -2.5, yWsB + 1.0, zFr + 2.48 }, "#3a3b42", nil, { -55, 90, 0 }, nil, "interior")
	b:P("SteeringColumn", "Block", { 0.22, 0.22, 1.2 }, { -2.5, yWsB + 0.6, zFr + 1.95 }, C.black, nil, { -35, 0, 0 }, nil, "interior")
	b:P("CabPartition", "Block", { 2.6, 2.4, 0.1 }, { -2.6, yFloor + 1.2, zFr + 5.1 }, "#5b5e66", nil, nil, nil, "interior")
	b:P("CabPartitionGlass", "Block", { 2.6, 3.2, 0.06 }, { -2.6, yFloor + 4.0, zFr + 5.1 }, "#9fb4c8", "Glass", nil, 0.5, "interior")
	b:P("Ceiling", "Block", { W - 2 * t - 0.05, 0.08, zW1 - zW0 - 0.2 }, { 0, yRoof - 0.03, (zW0 + zW1) / 2 }, "#e6e4df", nil, nil, nil, "interior")
	K.sym(function(sx)
		b:P("CeilingLight", "Block", { 0.4, 0.06, zW1 - zW0 - 4.0 }, { sx * 1.6, yRoof - 0.08, (zW0 + zW1) / 2 + 1.0 }, "#fffbe8", "Neon", nil, nil, "interior")
		-- overhead handrails running the length of the bus
		b:cylZ("CeilingRail", zW1 - zW0 - 7.0, 0.12, { sx * 1.25, yRoof - 0.9, (zW0 + zW1) / 2 + 1.8 }, rail, "SmoothPlastic", "interior")
	end)
	-- seat rows: pairs facing forward. Left side all along; right side between doors.
	local seatS = 0.8
	local function seatPair(side, z, yb)
		for _, xo in ipairs({ W / 2 - t - 0.62, W / 2 - t - 1.82 }) do
			local x = side * xo
			K.seat(b, x, yb, z, seatC, seatS)
		end
		b:P("SeatFrame", "Block", { 2.1, yb - yFloor, 0.25 }, { side * (W / 2 - t - 1.22), (yb + yFloor) / 2, z }, "#7a7d85", "Metal", nil, nil, "interior")
		-- grab pole on the aisle side of every row
		b:cylY("SeatPole", yRoof - 0.9 - yFloor, 0.1, { side * (W / 2 - t - 2.6), (yRoof - 0.9 + yFloor) / 2, z + 0.9 }, rail, "SmoothPlastic", "interior")
	end
	local yS = yFloor + 1.2
	local ySr = yFloor + 1.3 + 1.2 -- on the rear platform
	-- left side rows
	for _, z in ipairs({ -8.6, -6.2, -3.8, -1.4, 1.0, 3.4, 5.8, 8.2 }) do
		seatPair(-1, z, yS)
	end
	for _, z in ipairs({ 14.9 }) do
		seatPair(-1, z, ySr)
	end
	-- right side rows (between the doors / behind the rear axle)
	for _, z in ipairs({ -8.6, -6.2, -4.0, 3.4 }) do
		seatPair(1, z, yS)
	end
	for _, z in ipairs({ 14.9 }) do
		seatPair(1, z, ySr)
	end
	-- rear bench across the back
	b:P("RearBench", "Block", { W - 2 * t - 0.4, 0.45, 1.3 }, { 0, ySr + 0.2, zW1 - 0.9 }, seatC, "Fabric", nil, nil, "interior")
	b:P("RearBenchBack", "Block", { W - 2 * t - 0.4, 1.6, 0.35 }, { 0, ySr + 1.1, zW1 - 0.35 }, seatC, "Fabric", { 10, 0, 0 }, nil, "interior")

	return b:spec(p.id, G.info.name, { dims = K.dims({ r = r, w = ww, track = track, axles = { zF, zRr }, length = L, width = W, height = yRoof + roofH + 0.75 }) })
end

G.samples = {
	{ id = "bus_city", color = "#e3262d", roof = "#f3f3f1", seat = "#2f4f9a", accent = "#f4f4f4" },
	{ id = "bus_city_yellow", color = "#f2c21b", roof = "#f3f3f1", seat = "#3b3d46", accent = "#26272c", skirt = "#2e3036" },
}

return G
