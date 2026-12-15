-- PvP Arena island generator — variant A "Influencer battle show"
-- Live-streamed battle show: trusses, stage lights, LED strips, camera cranes, blue side vs pink side.
local G = {}

local function hx(c) c = c:gsub("#","") return tonumber(c:sub(1,2),16), tonumber(c:sub(3,4),16), tonumber(c:sub(5,6),16) end
local function tohex(r,g,b)
	local function cl(v) return math.max(0, math.min(255, math.floor(v+0.5))) end
	return string.format("#%02X%02X%02X", cl(r), cl(g), cl(b))
end
local function mix(a, b, t) local r1,g1,b1 = hx(a) local r2,g2,b2 = hx(b) return tohex(r1+(r2-r1)*t, g1+(g2-g1)*t, b1+(b2-b1)*t) end
local function dark(c, t) return mix(c, "#000000", t) end

local BLUE, PINK, YEL = "#1E9BFF", "#FF2E9A", "#FFE14A"

local THEMES = {
	stadium = {
		turf = "#3E8E3A", rock = "#7A5A44", rock2 = "#5C4434", floor = "#23233A", floorM = "SmoothPlastic",
		line = "#FFFFFF", stand = "#2C2C40", seatA = "#3A4A8C", seatB = "#8C3A6A", truss = "#B8BCC8",
		trim = YEL, path = "#3A3A50", screen = "#0B0B12",
	},
	street = {
		turf = "#55606A", rock = "#6E6A66", rock2 = "#4E4A47", floor = "#2B2B2E", floorM = "Concrete",
		line = "#FFE14A", stand = "#3A3F45", seatA = "#2F6F9F", seatB = "#9F2F6F", truss = "#F2A93B",
		trim = "#7CFF4A", path = "#3B3B3F", screen = "#0B0B12",
	},
}

function G.build(p)
	local size = p.size or 140
	local th = THEMES[p.theme] or THEMES.stadium
	local street = p.theme == "street"
	local k = size / 140
	local R = size / 2
	local parts = {}
	local function add(t) parts[#parts+1] = t return t end
	local function blk(n, sx, sy, sz, x, y, z, c, m, extra)
		local t = { n = n, size = {sx, sy, sz}, p = {x, y, z}, c = c, m = m or "SmoothPlastic" }
		if extra then for a, b in pairs(extra) do t[a] = b end end
		return add(t)
	end
	local function cylY(n, d, h, x, y, z, c, m, extra) -- upright disc / pole
		local t = { n = n, s = "Cylinder", size = {h, d, d}, p = {x, y, z}, r = {0, 0, 90}, c = c, m = m or "SmoothPlastic" }
		if extra then for a, b in pairs(extra) do t[a] = b end end
		return add(t)
	end
	local function team(x) return x < 0 and BLUE or PINK end

	-------------------------------------------------- ISLAND (top surface y = 0)
	cylY("IslandTop", size, 4, 0, -2, 0, th.turf, street and "Concrete" or "Grass")
	cylY("IslandRim", size + 1.2, 1.2, 0, -0.9, 0, th.trim, "Neon")
	local layers = { {0.97, 5, -6}, {0.86, 7, -11}, {0.72, 8, -18}, {0.56, 9, -25.5}, {0.40, 9, -33.5}, {0.25, 8, -41}, {0.12, 6, -47} }
	for i, L in ipairs(layers) do
		cylY("Underside" .. i, size * L[1], L[2] * k + 0.01, 0, L[3] * k, 0, i % 2 == 0 and th.rock2 or th.rock, "Slate")
	end
	cylY("SoilBand", size * 0.995, 1.5 * k, 0, -4.6, 0, dark(th.turf, 0.45), "Slate")
	local seed = (p.seed or 7)
	local function rand() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
	-- hanging rock stalactites for a jagged Skyblock silhouette
	for i = 1, 10 do
		local a = (i / 10) * math.pi * 2 + rand() * 0.4
		local rr = R * (0.45 + rand() * 0.35)
		local w = (7 + rand() * 6) * k
		local h = (18 + rand() * 14) * k * (1.1 - rr / R)
		local topY = -5 * k - h
		add({ n = "Stalactite" .. i, s = "Ellipsoid", size = {w, h * 2, w}, p = {math.cos(a) * rr * 0.9, topY, math.sin(a) * rr * 0.9}, c = (i % 2 == 0) and th.rock or th.rock2, m = "Slate" })
	end
	-- floating mini rocks
	for i = 1, (street and 0 or 3) do
		local a = rand() * math.pi * 2
		local w = (3 + rand() * 3) * k
		add({ n = "FloatRock" .. i, s = "Ellipsoid", size = {w * 1.4, w, w * 1.2}, p = {math.cos(a) * (R + 8 * k), -14 * k - rand() * 14 * k, math.sin(a) * (R + 8 * k)}, c = th.rock, m = "Slate" })
	end

	-------------------------------------------------- BATTLE FLOOR
	local F = math.floor(40 * k + 0.5)       -- floor side
	local FH = 0.8
	local fy = FH / 2
	blk("FloorBase", F + 4, FH, F + 4, 0, fy - 0.01, 0, dark(th.floor, 0.3), "Metal")
	blk("BattleFloor", F, FH, F, 0, fy + 0.02, 0, th.floor, th.floorM)
	local top = FH + 0.03
	-- team halves tint
	blk("HalfBlue", F / 2 - 1.5, 0.05, F - 3, -F / 4 - 0.25, top, 0, dark(BLUE, 0.55), "SmoothPlastic")
	blk("HalfPink", F / 2 - 1.5, 0.05, F - 3, F / 4 + 0.25, top, 0, dark(PINK, 0.55), "SmoothPlastic")
	-- LED border around floor (blue / pink)
	for _, sx in ipairs({-1, 1}) do
		local c = team(sx)
		blk("FloorEdgeX" .. sx, 0.8, 0.3, F + 4, sx * (F / 2 + 1.6), FH + 0.1, 0, c, "Neon")
		blk("FloorEdgeZa" .. sx, F / 2 + 2, 0.3, 0.8, sx * (F / 4 + 1), FH + 0.1, F / 2 + 1.6, c, "Neon")
		blk("FloorEdgeZb" .. sx, F / 2 + 2, 0.3, 0.8, sx * (F / 4 + 1), FH + 0.1, -(F / 2 + 1.6), c, "Neon")
	end
	-- markings
	blk("CenterLine", 0.6, 0.06, F - 3, 0, top + 0.02, 0, th.line, "Neon")
	cylY("CenterCircleOuter", 12 * k, 0.06, 0, top + 0.01, 0, th.line, "Neon")
	cylY("CenterCircleInner", 12 * k - 1.2, 0.08, 0, top + 0.02, 0, th.floor, th.floorM)
	cylY("CenterDot", 3 * k, 0.1, 0, top + 0.04, 0, YEL, "Neon")
	-- "VS" lightning bolt in the middle
	blk("VSBoltA", 1.0, 0.12, 4 * k, -0.6, top + 0.06, 0.9 * k, YEL, "Neon", { r = {0, 25, 0} })
	blk("VSBoltB", 1.0, 0.12, 4 * k, 0.6, top + 0.06, -0.9 * k, YEL, "Neon", { r = {0, 25, 0} })
	-- corner chevrons
	for _, sx in ipairs({-1, 1}) do for _, sz in ipairs({-1, 1}) do
		local cx, cz = sx * (F / 2 - 2.5), sz * (F / 2 - 2.5)
		blk("CornerMarkA", 4, 0.06, 0.6, cx - sx * 1.7, top + 0.02, cz, th.line, "Neon")
		blk("CornerMarkB", 0.6, 0.06, 4, cx, top + 0.02, cz - sz * 1.7, th.line, "Neon")
	end end

	-------------------------------------------------- SUMMON PADS + TRAINER PLATFORMS
	local padX = F / 2 - 6 * k
	local trX = F / 2 + 7 * k
	for _, sx in ipairs({-1, 1}) do
		local c = team(sx)
		local side = sx < 0 and "Blue" or "Pink"
		local px = sx * padX
		cylY("SummonPadRing" .. side, 9 * k, 0.3, px, top + 0.1, 0, c, "Neon", { g = "pad" })
		cylY("SummonPadInner" .. side, 9 * k - 1.4, 0.34, px, top + 0.12, 0, dark(c, 0.7), "Glass", { g = "pad" })
		cylY("SummonPadCore" .. side, 3 * k, 0.4, px, top + 0.15, 0, "#FFFFFF", "Neon", { g = "pad" })
		for i = 1, 4 do -- floating emitter pylons around pad
			local a = (i / 4) * math.pi * 2 + math.pi / 4
			local rr = 9 * k / 2 + 0.6
			cylY("PadPylon" .. side .. i, 0.8, 2.4, px + math.cos(a) * rr, top + 1.2, math.sin(a) * rr, dark(c, 0.4), "Metal", { g = "pad" })
			add({ n = "PadPylonTip" .. side .. i, s = "Ball", size = {0.9, 0.9, 0.9}, p = {px + math.cos(a) * rr, top + 2.6, math.sin(a) * rr}, c = c, m = "Neon", g = "pad" })
		end
		-- trainer platform (stands outside the floor, front faces floor centre)
		local tx = sx * trX
		local PH = 4
		blk("TrainerBase" .. side, 9, PH, 10, tx, PH / 2, 0, dark(c, 0.55), "Metal")
		blk("TrainerTop" .. side, 9.4, 0.4, 10.4, tx, PH + 0.2, 0, "#E8E8F0", "SmoothPlastic")
		blk("TrainerSpot" .. side, 4, 0.1, 4, tx + sx * 0.8, PH + 0.45, 0, c, "Neon")
		blk("TrainerFrontLED" .. side, 0.3, 0.6, 10.4, tx - sx * 4.62, PH - 0.5, 0, c, "Neon")
		blk("TrainerFrontLED2" .. side, 0.3, 0.6, 10.4, tx - sx * 4.62, PH - 2, 0, c, "Neon")
		-- steps down to the floor (front)
		for s = 1, 3 do
			blk("TrainerStep" .. side .. s, 1.6, PH - s * 1.0, 6, tx - sx * (4.5 + s * 1.6 - 0.8), (PH - s * 1.0) / 2, 0, dark(c, 0.35), "Metal")
		end
		-- console / lectern at the front
		blk("Console" .. side, 1.2, 2.6, 4, tx - sx * 3.2, PH + 1.7, 0, "#1A1A24", "Metal")
		blk("ConsoleTop" .. side, 2.2, 0.3, 4.4, tx - sx * 3.2, PH + 3.1, 0, c, "Neon", { r = {0, 0, sx * 20} })
		-- back wall with team colour + arch
		blk("TrainerBackWall" .. side, 1, 9, 12, tx + sx * 4.6, PH + 4.5, 0, dark(c, 0.35), "SmoothPlastic")
		blk("TrainerBackLED" .. side, 0.3, 7, 0.6, tx + sx * 4.0, PH + 4.5, 0, c, "Neon")
		blk("TrainerArchTop" .. side, 1.2, 1.2, 13, tx + sx * 4.6, PH + 9.4, 0, c, "Neon")
		for _, sz in ipairs({-1, 1}) do
			blk("TrainerPillar" .. side .. sz, 1.2, 10, 1.2, tx + sx * 4.6, PH + 4.5, sz * 6.2, "#E8E8F0", "Metal")
			-- side rails
			blk("TrainerRail" .. side .. sz, 8, 0.3, 0.3, tx, PH + 1.6, sz * 5, c, "Neon")
			blk("TrainerRailPost" .. side .. sz, 0.3, 1.6, 0.3, tx - sx * 3.8, PH + 0.8, sz * 5, "#E8E8F0", "Metal")
		end
		-- team emblem disc on back wall (blue = lightning, pink = heart-ish)
		add({ n = "TeamEmblem" .. side, s = "Cylinder", size = {0.4, 6, 6}, p = {tx + sx * 4.0, PH + 5, 0}, c = c, m = "Neon" })
		add({ n = "TeamEmblemInner" .. side, s = "Cylinder", size = {0.5, 4.6, 4.6}, p = {tx + sx * 3.95, PH + 5, 0}, c = "#FFFFFF", m = "SmoothPlastic" })
		if sx < 0 then
			blk("EmblemBolt1", 0.6, 3, 0.8, tx + sx * 3.7, PH + 5.6, 0.3, BLUE, "Neon", { r = {25, 0, 0} })
			blk("EmblemBolt2", 0.6, 3, 0.8, tx + sx * 3.7, PH + 4.4, -0.3, BLUE, "Neon", { r = {25, 0, 0} })
		else
			add({ n = "EmblemHeartL", s = "Ball", size = {2, 2, 2}, p = {tx + sx * 3.6, PH + 5.5, 0.7}, c = PINK, m = "Neon" })
			add({ n = "EmblemHeartR", s = "Ball", size = {2, 2, 2}, p = {tx + sx * 3.6, PH + 5.5, -0.7}, c = PINK, m = "Neon" })
			blk("EmblemHeartB", 0.6, 1.8, 1.8, tx + sx * 3.6, PH + 4.6, 0, PINK, "Neon", { r = {45, 0, 0} })
		end
	end

	-------------------------------------------------- SPECTATOR STANDS (±Z sides)
	local standZ0 = F / 2 + 5
	local tiers = street and 3 or 5
	local standLen = math.floor((2 * trX + 4) + 0.5)
	local gap = 14 -- entrance corridor at -Z
	for _, sz in ipairs({-1, 1}) do
		local segs
		if sz < 0 then
			local half = (standLen - gap) / 2
			segs = { {-(gap / 2 + half / 2), half}, {gap / 2 + half / 2, half} }
		else
			segs = { {0, standLen} }
		end
		for si, sg in ipairs(segs) do
			local cx, len = sg[1], sg[2]
			for t = 1, tiers do
				local h = t * 1.6
				local z = sz * (standZ0 + (t - 0.5) * 3)
				local seatC = (t % 2 == 0) and th.seatA or th.seatB
				blk("Tier" .. sz .. si .. t, len, h, 3, cx, h / 2, z, th.stand, street and "Concrete" or "SmoothPlastic")
				-- seats: colour split blue/pink across the centre
				if sz > 0 then
					blk("SeatsBlue" .. t, len / 2 - 0.2, 0.5, 1.4, -len / 4, h + 0.25, z + sz * 0.4, t % 2 == 0 and BLUE or dark(BLUE, 0.35))
					blk("SeatsPink" .. t, len / 2 - 0.2, 0.5, 1.4, len / 4, h + 0.25, z + sz * 0.4, t % 2 == 0 and PINK or dark(PINK, 0.35))
				else
					local c = cx < 0 and BLUE or PINK
					blk("Seats" .. si .. t, len - 0.4, 0.5, 1.4, cx, h + 0.25, z + sz * 0.4, t % 2 == 0 and c or dark(c, 0.35))
				end
				if t == 1 or t == tiers then
					blk("TierLED" .. sz .. si .. t, len, 0.3, 0.2, cx, h - 0.25, z - sz * 1.55, t == 1 and th.trim or (cx == 0 and YEL or (cx < 0 and BLUE or PINK)), "Neon")
				end
			end
			-- back wall
			local bz = sz * (standZ0 + tiers * 3 + 0.5)
			local bh = tiers * 1.6 + (sz > 0 and 3 or 1.2)
			blk("StandBack" .. sz .. si, len, bh, 1, cx, bh / 2, bz, dark(th.stand, 0.3))
			blk("StandBackLED" .. sz .. si, len, 0.5, 0.3, cx, bh, bz - sz * 0.6, sz > 0 and YEL or (cx < 0 and BLUE or PINK), "Neon")
		end
	end
	-- entrance corridor floor + gate (bridge lands at z = -R)
	local corrLen = R - standZ0 + 2
	blk("EntrancePath", gap - 2, 0.3, corrLen, 0, 0.15, -(standZ0 + corrLen / 2 - 2), th.path, "SmoothPlastic")
	blk("EntranceStripeL", 0.4, 0.34, corrLen, -(gap / 2 - 1.5), 0.17, -(standZ0 + corrLen / 2 - 2), BLUE, "Neon")
	blk("EntranceStripeR", 0.4, 0.34, corrLen, (gap / 2 - 1.5), 0.17, -(standZ0 + corrLen / 2 - 2), PINK, "Neon")
	local gz = -(R - 3)
	local gw = 16
	for _, sx in ipairs({-1, 1}) do
		blk("GatePost" .. sx, 2, 14, 2, sx * gw / 2, 7, gz, "#1A1A24", "Metal")
		blk("GatePostLED" .. sx, 0.3, 12, 0.6, sx * gw / 2 - sx * 1.1, 7, gz, team(sx), "Neon")
	end
	blk("GateBeam", gw + 4, 3, 2, 0, 15, gz, "#1A1A24", "Metal")
	blk("GateSign", gw - 1, 2, 0.3, 0, 15, gz - 1.1, YEL, "Neon")
	blk("GateSignL", (gw - 1) / 2 - 0.5, 1.2, 0.35, -(gw / 4), 15, gz - 1.15, BLUE, "Neon")
	blk("GateSignR", (gw - 1) / 2 - 0.5, 1.2, 0.35, (gw / 4), 15, gz - 1.15, PINK, "Neon")
	blk("LiveDot", 1.4, 1.4, 0.4, gw / 2 + 1.6, 15, gz - 1.1, "#FF2020", "Neon")

	-------------------------------------------------- BIG SCREEN (above +Z stands, facing the floor)
	local SW, SH = math.floor(34 * k + 0.5), math.floor(12 * k + 0.5)
	local sy = tiers * 1.6 + 6 + SH / 2
	local szp = standZ0 + tiers * 3 + 1.5
	blk("ScreenFrame", SW + 2, SH + 2, 1.4, 0, sy, szp, "#15151E", "Metal")
	blk("Screen", SW, SH, 0.3, 0, sy, szp - 0.75, th.screen, "SmoothPlastic", { g = "screen" })
	blk("ScreenLEDTop", SW + 2.4, 0.5, 0.5, 0, sy + SH / 2 + 1.2, szp - 0.6, YEL, "Neon")
	blk("ScreenLEDBotL", SW / 2 + 1.2, 0.5, 0.5, -(SW / 4 + 0.6), sy - SH / 2 - 1.2, szp - 0.6, BLUE, "Neon")
	blk("ScreenLEDBotR", SW / 2 + 1.2, 0.5, 0.5, (SW / 4 + 0.6), sy - SH / 2 - 1.2, szp - 0.6, PINK, "Neon")
	for _, sx in ipairs({-1, 1}) do
		blk("ScreenLeg" .. sx, 1.4, sy, 1.4, sx * (SW / 2 - 2), sy / 2, szp + 1.2, th.truss, "Metal")
	end

	-------------------------------------------------- TRUSS RIG + STAGE LIGHTS
	local TX = trX + 6
	local TZ = standZ0 - 1
	local TH = street and 18 or 26
	local function truss(n, x1, z1, x2, z2, y)
		local dx, dz = x2 - x1, z2 - z1
		local L = math.sqrt(dx * dx + dz * dz)
		local ry = math.deg(math.atan2(-dz, dx))
		blk(n .. "A", L, 0.5, 0.5, (x1 + x2) / 2, y + 0.8, (z1 + z2) / 2, th.truss, "Metal", { r = {0, ry, 0} })
		blk(n .. "B", L, 0.5, 0.5, (x1 + x2) / 2, y - 0.8, (z1 + z2) / 2, th.truss, "Metal", { r = {0, ry, 0} })
		local nZig = math.floor(L / 4)
		for i = 0, nZig - 1 do
			local f = (i + 0.5) / nZig
			blk(n .. "Z" .. i, 0.3, 2.0, 0.3, x1 + dx * f, y, z1 + dz * f, th.truss, "Metal", { r = {0, ry, (i % 2 == 0) and 40 or -40} })
		end
	end
	local corners = { {-TX, -TZ}, {TX, -TZ}, {TX, TZ}, {-TX, TZ} }
	for i, c in ipairs(corners) do
		blk("TrussTower" .. i, 1.6, TH, 1.6, c[1], TH / 2, c[2], th.truss, "Metal")
		blk("TrussTowerFoot" .. i, 3, 0.6, 3, c[1], 0.3, c[2], "#1A1A24", "Metal")
		blk("TrussTowerLED" .. i, 0.3, TH - 2, 0.3, c[1] - (c[1] > 0 and 1 or -1) * 0.95, TH / 2, c[2], team(c[1]), "Neon")
	end
	truss("TrussN", -TX, TZ, TX, TZ, TH)
	truss("TrussS", -TX, -TZ, TX, -TZ, TH)
	if not street then
		truss("TrussW", -TX, -TZ, -TX, TZ, TH)
		truss("TrussE", TX, -TZ, TX, TZ, TH)
	end
	-- stage lights hanging from front/back trusses, aimed at the floor
	local nL = street and 3 or 5
	for _, sz in ipairs({-1, 1}) do
		for i = 1, nL do
			local x = -TX + (2 * TX) * (i / (nL + 1))
			local c = (i == (nL + 1) / 2) and YEL or team(x)
			local tilt = sz * 35
			add({ n = "StageLight" .. sz .. i, s = "Cylinder", size = {2.4, 1.8, 1.8}, p = {x, TH - 2.2, sz * TZ}, r = {0, 90, 90 + tilt}, c = "#202028", m = "Metal" })
			add({ n = "StageLightLens" .. sz .. i, s = "Cylinder", size = {0.3, 1.5, 1.5}, p = {x, TH - 2.2 - 1.15 * math.cos(math.rad(tilt)), sz * TZ - 1.15 * math.sin(math.rad(tilt))}, r = {0, 90, 90 + tilt}, c = c, m = "Neon" })
		end
	end
	if not street then
		-- side lights on W/E trusses
		for _, sx in ipairs({-1, 1}) do for i = -1, 1, 2 do
			local tilt = sx * 35
			add({ n = "SideLight" .. sx .. i, s = "Cylinder", size = {2.4, 1.8, 1.8}, p = {sx * TX, TH - 2.2, i * TZ * 0.5}, r = {0, 0, -90 - tilt}, c = "#202028", m = "Metal" })
			add({ n = "SideLightLens" .. sx .. i, s = "Cylinder", size = {0.3, 1.5, 1.5}, p = {sx * TX - 1.15 * math.sin(math.rad(tilt)), TH - 2.2 - 1.15 * math.cos(math.rad(tilt)), i * TZ * 0.5}, r = {0, 0, -90 - tilt}, c = team(sx), m = "Neon" })
		end end
		-- light beam cones (faint)
		for _, sx in ipairs({-1, 1}) do
			blk("Beam" .. sx, 3, TH - 4, 3, sx * padX, (TH - 4) / 2 + 1, 0, team(sx), "Neon", { t = 0.85 })
		end
	end

	-------------------------------------------------- CAMERA CRANES
	local function crane(n, bx, bz, yaw, armL)
		local ca, sa = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
		blk(n .. "Base", 4, 1, 4, bx, 0.5, bz, "#1A1A24", "Metal")
		cylY(n .. "Post", 1.6, 9, bx, 5.5, bz, "#2A2A34", "Metal")
		blk(n .. "Pivot", 2.4, 2, 2.4, bx, 10.5, bz, YEL, "SmoothPlastic")
		-- arm: tilted up toward the floor
		local pitch = 18
		local cp = math.cos(math.rad(pitch))
		local hx2 = ca * armL * 0.35 * cp
		local hz2 = sa * armL * 0.35 * cp
		blk(n .. "Arm", armL, 0.8, 0.8, bx + hx2, 10.5 + armL * 0.35 * math.sin(math.rad(pitch)), bz + hz2, "#2A2A34", "Metal", { r = {0, -yaw, pitch} })
		local ex = bx + ca * armL * 0.85 * cp
		local ez = bz + sa * armL * 0.85 * cp
		local ey = 10.5 + armL * 0.85 * math.sin(math.rad(pitch))
		blk(n .. "Counterweight", 2.2, 2.2, 2.2, bx - ca * armL * 0.15 * cp, 10.5 - armL * 0.15 * math.sin(math.rad(pitch)), bz - sa * armL * 0.15 * cp, YEL, "SmoothPlastic")
		blk(n .. "CamBody", 2.4, 1.8, 1.6, ex, ey - 1.6, ez, "#111118", "Metal", { r = {0, -yaw, 0} })
		add({ n = n .. "CamLens", s = "Cylinder", size = {1.4, 1.2, 1.2}, p = {ex + ca * 1.8, ey - 1.6, ez + sa * 1.8}, r = {0, -yaw, 0}, c = "#3A3A4A", m = "Glass" })
		add({ n = n .. "CamTally", s = "Ball", size = {0.6, 0.6, 0.6}, p = {ex, ey - 0.5, ez}, c = "#FF2020", m = "Neon" })
	end
	if street then
		crane("CraneA", -(TX + 6), -(TZ + 4), 35, 16)
	else
		crane("CraneA", -(TX + 6), -(TZ + 4), 35, 30)
		crane("CraneB", TX + 6, TZ + 4, 215, 30)
	end

	-------------------------------------------------- THEME DRESSING
	if street then
		-- graffiti panels + shipping containers on the ends, cones, street lamps
		for _, sx in ipairs({-1, 1}) do
			local cx = sx * (R - 8)
			blk("Container" .. sx, 7, 7, 18, cx, 3.5, 6, sx < 0 and "#2F6F9F" or "#9F2F6F", "Metal")
			for i = -2, 2 do blk("ContainerRib" .. sx .. i, 7.2, 6.4, 0.3, cx, 3.5, 6 + i * 3.2, dark(sx < 0 and "#2F6F9F" or "#9F2F6F", 0.25), "Metal") end
			blk("Graffiti" .. sx, 0.2, 3, 10, cx - sx * 3.6, 3.8, 6, sx < 0 and "#7CFF4A" or YEL, "Neon", { r = {8, 0, 0} })
			blk("GraffitiB" .. sx, 0.2, 1.4, 6, cx - sx * 3.62, 4.6, 3, sx < 0 and PINK or BLUE, "Neon", { r = {-12, 0, 0} })
			cylY("StreetLampPole" .. sx, 0.8, 14, sx * (R - 14), 7, -(R - 14), "#2A2A30", "Metal")
			blk("StreetLampArm" .. sx, 4, 0.5, 0.5, sx * (R - 14) - sx * 2, 14, -(R - 14), "#2A2A30", "Metal")
			blk("StreetLampHead" .. sx, 2, 0.6, 1.2, sx * (R - 14) - sx * 4, 13.7, -(R - 14), "#FFF2B0", "Neon")
			add({ n = "Cone" .. sx, s = "Cylinder", size = {1.6, 1.0, 1.0}, p = {sx * (F / 2 + 3), 0.8, -(F / 2 + 1)}, r = {0, 0, 90}, c = "#FF7A1A" })
		end
	else
		-- pyro towers / flame cannons at the 4 floor corners
		for _, sx in ipairs({-1, 1}) do for _, sz in ipairs({-1, 1}) do
			local x, z = sx * (F / 2 + 3.5), sz * (F / 2 + 2.6)
			cylY("PyroBase" .. sx .. sz, 2.2, 2.4, x, 1.2, z, "#1A1A24", "Metal")
			cylY("PyroRing" .. sx .. sz, 2.4, 0.4, x, 2.2, z, team(sx), "Neon")
			add({ n = "PyroFlame" .. sx .. sz, s = "Ellipsoid", size = {1.6, 3.2, 1.6}, p = {x, 4, z}, c = "#FF8A1A", m = "Neon", t = 0.15 })
		end end
		-- plaza ring and sky searchlights
		cylY("Plaza", 2 * (TX + 14), 0.1, 0, 0.05, 0, "#34344A", "SmoothPlastic")
		cylY("PlazaLED", 2 * (TX + 14) + 1.2, 0.06, 0, 0.03, 0, YEL, "Neon")
		for i = 1, 4 do
			local a = math.rad(45 + 90 * (i - 1))
			local x, z = math.cos(a) * (TX + 10), math.sin(a) * (TX + 10)
			local c = x < 0 and BLUE or PINK
			cylY("SearchBase" .. i, 3, 2, x, 1, z, "#1A1A24", "Metal")
			add({ n = "SearchHead" .. i, s = "Cylinder", size = {2.2, 2.6, 2.6}, p = {x, 2.6, z}, r = {0, 0, 90}, c = c, m = "Neon" })
			blk("SkyBeam" .. i, 2.4, 70, 2.4, x + math.cos(a) * 8, 37, z + math.sin(a) * 8, c, "Neon", { t = 0.8, r = {-math.sin(a) * 13, 0, math.cos(a) * 13} })
		end
		-- big balloons/inflatables behind trainer spots
		for _, sx in ipairs({-1, 1}) do
			add({ n = "Inflatable" .. sx, s = "Ball", size = {7, 7, 7}, p = {sx * (R - 9), 10, -(R * 0.45)}, c = team(sx), m = "SmoothPlastic" })
			cylY("InflatableTether" .. sx, 0.3, 6.5, sx * (R - 9), 3.25, -(R * 0.45), "#DDDDDD")
		end
	end

	-- preview only: p.lift=true raises the island so its underside tip sits at y ~ 0; in game the top is y=0
	local lift = p.lift and 50 * k or 0
	for _, pt in ipairs(parts) do pt.p[2] = pt.p[2] + lift end
	return { id = p.id, title = street and "Street Battle Arena" or "Battle Show Arena", parts = parts }
end

G.samples = {
	{ id = "arena_main", theme = "stadium", size = 140, seed = 3, lift = true },
	{ id = "arena_small", theme = "street", size = 90, seed = 9, lift = true },
}

return G
