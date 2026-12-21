-- ArenaProps: original decoration models for the PvP Arena island ("Battle Show Live", blue vs pink).
-- Same conventions as HubProps: prop front = local -Z, ground = y 0.
local Kit = require(script.Parent.DecorKit)

local A = {}

local BLUE, PINK, YELLOW, GOLD = "#1E9BFF", "#FF2E9A", "#FFE14A", "#FFC83D"
local WHITE, DARK, STEEL, INK = "#F6F6FB", "#1D2036", "#8D95A8", "#101426"
A.Blue, A.Pink = BLUE, PINK

local FANS = { "#FFD9B8", "#C98E62", "#8A5A3C", "#F1C27D" }

----------------------------------------------------------------------
-- Small details
----------------------------------------------------------------------
function A.Barrier(cf: CFrame, c: string)
	local b = Kit.new("CrowdBarrier", cf)
	b:B(0, 3.3, 0, 9, 0.4, 0.4, STEEL, "Metal")
	b:B(0, 1.9, 0, 9, 1.8, 0.2, c)
	for _, sx in { -1, 1 } do
		b:B(sx * 4.3, 1.7, 0, 0.4, 3.4, 1.8, STEEL, "Metal")
	end
	return b
end

function A.Flag(cf: CFrame, c: string)
	local b = Kit.new("TeamFlag", cf)
	b:C(0, 0.4, 0, 0.8, 3, DARK, "Metal")
	b:C(0, 9, 0, 18, 0.5, STEEL, "Metal")
	b:B(2.4, 12.4, 0, 4.6, 10, 0.2, c, "Fabric")
	b:B(2.4, 12.4, 0, 2, 2, 0.3, YELLOW, "Neon", { 0, 0, 45 })
	return b
end

function A.FlightCases(cf: CFrame, c: string)
	local b = Kit.new("FlightCases", cf, true)
	b:B(0, 1.7, 0, 6, 3.4, 4, DARK)
	b:B(0, 1.7, 0, 6.1, 0.4, 4.1, c)
	b:B(0.6, 4.7, 0.2, 4, 2.6, 3.4, "#2B2F4A", nil, { 0, 14, 0 })
	b:B(5, 1.2, 0.6, 3, 2.4, 3, "#2B2F4A", nil, { 0, -20, 0 })
	b:B(5, 2.5, 0.6, 3.1, 0.3, 3.1, STEEL, "Metal", { 0, -20, 0 })
	return b
end

function A.Speakers(cf: CFrame, c: string)
	local b = Kit.new("SpeakerStack", cf, true)
	for i = 0, 2 do
		b:B(0, 3 + i * 5.2, 0, 7 - i, 5, 5, if i % 2 == 0 then INK else DARK)
		b:D(0, 3 + i * 5.2, -2.6, 0.3, 4 - i * 0.6, STEEL)
		b:D(0, 3 + i * 5.2, -2.75, 0.3, 1.8, c, "Neon")
	end
	return b
end

function A.Cones(cf: CFrame)
	local b = Kit.new("TrafficCones", cf)
	for i = -1, 1 do
		b:C(i * 3.2, 1.1, (i % 2) * 0.8, 1.8, 1.2, "#FF7A2A")
		b:C(i * 3.2, 1.5, (i % 2) * 0.8, 0.5, 1.26, WHITE)
	end
	return b
end

function A.Tyres(cf: CFrame, c: string)
	local b = Kit.new("TyreWall", cf, true)
	for i = -1, 1 do
		b:C(i * 3.3, 0.9, 0, 1.8, 3.3, if i == 0 then WHITE else c)
	end
	b:C(-1.6, 2.7, 0, 1.8, 3.3, "#22232B")
	b:C(1.7, 2.7, 0, 1.8, 3.3, "#22232B")
	return b
end

function A.PunchingBag(cf: CFrame, c: string)
	local b = Kit.new("PunchingBag", cf)
	b:B(0, 0.3, 0, 5, 0.6, 5, DARK, "Metal")
	b:B(0, 5.4, 2, 0.7, 10.6, 0.7, STEEL, "Metal")
	b:B(0, 10.6, 0.4, 0.7, 0.7, 4, STEEL, "Metal")
	b:C(0, 9.4, -1, 2, 0.15, STEEL)
	b:C(0, 5.8, -1, 5.4, 2.4, c, "Fabric")
	b:C(0, 6.6, -1, 0.8, 2.5, WHITE)
	return b
end

function A.Planter(cf: CFrame, c: string)
	local b = Kit.new("ArenaPlanter", cf, true)
	b:B(0, 1, 0, 8, 2, 3, DARK)
	b:B(0, 1.4, 0, 8.2, 0.35, 3.2, c, "Neon")
	for i = -1, 1 do
		b:S(i * 2.5, 2.7, 0, 3, if i == 0 then "#55C46A" else "#3FA85A", "Grass")
	end
	return b
end

function A.Fan(b: any, x: number, y: number, z: number, i: number, shirt: string)
	b:B(x, y + 1.3, z, 1.9, 2.6, 1.3, shirt)
	b:B(x, y + 3.4, z, 1.4, 1.4, 1.4, FANS[i % #FANS + 1])
	if i % 4 == 0 then -- arms up
		b:B(x - 1.2, y + 3.4, z, 0.6, 2.8, 0.6, shirt, nil, { 0, 0, 14 })
		b:B(x + 1.2, y + 3.4, z, 0.6, 2.8, 0.6, shirt, nil, { 0, 0, -14 })
	end
end

----------------------------------------------------------------------
-- Medium props
----------------------------------------------------------------------
-- fan stand facing the ring; w = width, crowd in team colours
function A.FanStand(cf: CFrame, w: number, c: string, text: string)
	local b = Kit.new("FanStand", cf, true)
	for row = 0, 2 do
		b:B(0, 1.2 + row * 1.2, row * 4.4, w, 2.4 + row * 2.4, 4.4, if row % 2 == 0 then DARK else "#2B2F4A")
		b:B(0, 2.5 + row * 2.4, -2.3 + row * 4.4, w, 0.3, 0.3, c, "Neon")
	end
	local n = math.floor(w / 5)
	for row = 0, 2 do
		for i = 0, n - 1 do
			if (i * 7 + row * 5) % 4 ~= 0 then
				local shirt = if (i + row) % 5 == 0 then YELLOW elseif (i + row) % 3 == 0 then WHITE else c
				A.Fan(b, (i - (n - 1) / 2) * 5 + row, 2.4 + row * 2.4, row * 4.4, i + row * 2, shirt)
			end
		end
	end
	for _, sx in { -1, 1 } do
		b:B(sx * (w / 2 - 0.6), 8.5, 12, 1.2, 17, 1.2, STEEL, "Metal")
	end
	b:B(0, 17, 7, w + 2, 0.8, 13, c, nil, { -7, 0, 0 })
	b:T(0, 13.6, 11.4, w * 0.7, 4, text, WHITE, c)
	return b
end

function A.SparringRing(cf: CFrame)
	local b = Kit.new("SparringRing", cf, true)
	b:B(0, 1.2, 0, 26, 2.4, 26, DARK)
	b:B(0, 2.45, 0, 24, 0.2, 24, "#E9ECF7", "Fabric")
	b:C(0, 2.5, 0, 0.2, 9, YELLOW)
	for _, s in { -1, 1 } do
		for h = 0, 2 do
			local hy = 4.2 + h * 1.5
			local rope = if h == 1 then WHITE elseif s < 0 then BLUE else PINK
			b:B(0, hy, s * 12, 24, 0.3, 0.3, rope)
			b:B(s * 12, hy, 0, 0.3, 0.3, 24, rope)
		end
		b:B(s * 12, 5, -s * 12, 1.3, 5.4, 1.3, if s < 0 then BLUE else PINK)
		b:B(s * 12, 5, s * 12, 1.3, 5.4, 1.3, WHITE)
	end
	-- two training dummies squaring up
	for _, s in { -1, 1 } do
		local c = if s < 0 then BLUE else PINK
		b:C(s * 4, 3.2, 0, 1.4, 2.6, STEEL, "Metal")
		b:C(s * 4, 5.8, 0, 4, 2.4, c, "Fabric")
		b:S(s * 4, 9, 0, 2.4, "#FFD9B8")
		b:B(s * 4, 9.7, 0, 2.6, 0.6, 2.6, c)
		b:S(s * 2.2, 6.8, -1.2, 1.7, "#E33B3B")
		b:S(s * 2.2, 6.4, 1.2, 1.7, "#E33B3B")
	end
	return b
end

function A.TubeMan(cf: CFrame, c: string)
	local b = Kit.new("WackyTubeMan", cf)
	b:C(0, 1, 0, 2, 4, DARK, "Metal")
	b:C(0.3, 5, 0, 6.4, 2.6, c, nil, { 0, 0, -6 })
	b:C(0.2, 10.6, 0, 6.2, 2.5, c, nil, { 0, 0, 9 })
	b:C(-0.9, 15.6, 0, 5, 2.4, c, nil, { 0, 0, 12 })
	b:C(-4, 14.4, 0, 6.4, 1, c, nil, { 0, 0, 48 })
	b:C(3, 14.8, 0, 6.4, 1, c, nil, { 0, 0, -62 })
	b:S(-1.7, 16.4, -1, 0.7, INK)
	b:S(-0.4, 16.7, -1, 0.7, INK)
	b:B(-0.8, 15.1, -1.15, 1.5, 0.5, 0.3, INK)
	b:C(-1.8, 19, 0, 2, 0.5, YELLOW, nil, { 0, 0, 30 })
	return b
end

function A.SnackTent(cf: CFrame, c: string, text: string)
	local b = Kit.new("SnackTent", cf, true)
	b:B(0, 1.8, -3, 13, 3.6, 2, DARK)
	b:B(0, 3.8, -3, 13.6, 0.4, 2.8, WHITE)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:B(sx * 6.4, 5, sz * 4.4, 0.6, 10, 0.6, STEEL, "Metal")
		end
	end
	for i = 0, 4 do
		b:B(-5.6 + i * 2.8, 10.3, 0, 2.8, 0.7, 11, if i % 2 == 0 then c else WHITE)
	end
	b:B(0, 11.4, 0, 9, 1.6, 6, c)
	b:T(0, 8.6, -5, 12, 2.4, text, WHITE, c)
	b:C(-4, 4.9, -3, 1.8, 1.4, "#E33B3B")
	b:C(-1.6, 4.9, -3, 1.8, 1.4, YELLOW)
	b:B(3, 4.8, -3, 3.4, 1.6, 1.6, "#FFE9B0", "Neon")
	return b
end

function A.FanLounge(cf: CFrame, c: string)
	local b = Kit.new("FanLounge", cf, true)
	b:B(0, 0.2, 0, 22, 0.4, 16, "#2B2F4A", "Fabric")
	b:B(0, 0.14, 0, 22.6, 0.28, 16.6, c, "Neon")
	b:B(0, 1.5, 5, 14, 2, 4, c, "Fabric")
	b:B(0, 3.4, 7, 14, 3.4, 1.4, c, "Fabric")
	for _, sx in { -1, 1 } do
		b:B(sx * 8.4, 1.5, 0, 4, 2, 6, WHITE, "Fabric")
		b:B(sx * 10, 3, 0, 1.2, 3, 6, WHITE, "Fabric")
	end
	b:C(0, 1.4, -0.6, 0.4, 5, INK)
	b:C(0, 0.9, -0.6, 1, 1.4, STEEL, "Metal")
	b:C(-0.9, 2.2, -0.8, 1.2, 0.7, YELLOW)
	b:C(1, 2.2, 0, 1.2, 0.7, PINK)
	return b
end

function A.ScorePylon(cf: CFrame, c1: string, c2: string, text: string)
	local b = Kit.new("ScorePylon", cf, true)
	b:B(0, 1, 0, 8, 2, 8, DARK, "Metal")
	b:B(0, 14, 0, 5, 26, 5, INK)
	for i = 0, 5 do
		b:B(0, 5 + i * 3.4, -2.6, 3.6, 2, 0.3, if i % 2 == 0 then c1 else c2, "Neon")
		b:B(0, 5 + i * 3.4, 2.6, 3.6, 2, 0.3, if i % 2 == 0 then c2 else c1, "Neon")
	end
	b:B(0, 27.6, 0, 7, 1.2, 7, YELLOW, "Neon")
	b:T(0, 30.6, -1, 15, 4.6, text, YELLOW, INK)
	return b
end

function A.GloveStatue(cf: CFrame, c: string)
	local b = Kit.new("GiantGlove", cf, true)
	b:C(0, 1, 0, 2, 14, DARK, "Marble")
	b:C(0, 1.5, 0, 0.5, 14.4, c, "Neon")
	b:C(0, 6.2, 0, 8, 7, WHITE)
	b:C(0, 9.6, 0, 1.4, 7.6, c)
	b:B(0, 14.6, 0, 9, 9, 8, c)
	b:S(0, 18.6, -0.6, 10.4, c)
	b:S(5, 15, -1.6, 5, c)
	b:B(0, 6.2, -3.6, 4, 2.6, 0.4, YELLOW)
	return b
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
function A.ChampionTrophy(cf: CFrame)
	local b = Kit.new("ChampionTrophy", cf, true)
	for i, s in { { 46, 1.6 }, { 36, 1.6 }, { 26, 3 } } do
		b:C(0, (i - 1) * 1.6 + s[2] / 2, 0, s[2], s[1], if i % 2 == 1 then DARK else "#2B2F4A", "Marble")
	end
	b:C(0, 1.2, 0, 0.4, 46.4, BLUE, "Neon")
	b:C(0, 2.8, 0, 0.4, 36.4, PINK, "Neon")
	b:B(0, 9, 0, 14, 6, 14, INK, "Marble")
	b:T(0, 9, -7.2, 13, 4, "WHO'S NEXT?", GOLD, INK)
	b:C(0, 13, 0, 2, 11, GOLD, "Metal")
	b:C(0, 18, 0, 9, 3.4, GOLD, "Metal")
	b:S(0, 20, 0, 5.4, GOLD, "Metal")
	for i = 0, 4 do -- the cup widens in rings
		b:C(0, 24.4 + i * 3, 0, 3.1, 9 + i * 2.4 - (if i == 4 then 0.6 else 0), GOLD, "Metal")
	end
	b:C(0, 38.4, 0, 1, 20.4, "#FFE08A", "Metal")
	b:C(0, 38.8, 0, 0.4, 17, "#B8860B")
	for _, sx in { -1, 1 } do -- handles
		b:B(sx * 13, 35, 0, 8, 1.8, 1.8, GOLD, "Metal")
		b:B(sx * 16.4, 30.6, 0, 1.8, 9, 1.8, GOLD, "Metal")
		b:B(sx * 12.4, 26.6, 0, 9, 1.8, 1.8, GOLD, "Metal", { 0, 0, sx * 18 })
	end
	b:B(0, 31, -9.2, 5.4, 5.4, 1, "#FFF3C4", "Neon", { 0, 0, 45 })
	b:B(0, 31, -9.2, 5.4, 5.4, 1, "#FFF3C4", "Neon")
	b:S(0, 44, 0, 5, YELLOW, "Neon")
	return b
end

-- 40 stud tall blocky show robot, fists up
function A.Titan(cf: CFrame, c: string, visor: string)
	local b = Kit.new("ShowTitan", cf, true)
	b:B(0, 1.2, 0, 26, 2.4, 18, DARK, "Metal")
	b:B(0, 1.8, 0, 26.4, 0.5, 18.4, c, "Neon")
	for _, sx in { -1, 1 } do
		b:B(sx * 5, 4, -1, 6.6, 3.4, 9, INK, "Metal")
		b:B(sx * 5, 10, 0.4, 5, 9, 5.4, "#C9CFDD", "Metal")
		b:B(sx * 5, 10.4, -2.6, 3.6, 3.4, 1.4, c)
		b:S(sx * 11.4, 27, 0, 8.4, c)
		b:B(sx * 13.6, 21.4, -1.4, 4.4, 8, 4.6, "#C9CFDD", "Metal", { -16, 0, sx * 8 })
		b:B(sx * 12, 20.4, -7.6, 5, 5, 9, INK, "Metal", { 24, sx * 16, 0 })
		b:B(sx * 10.2, 23.4, -13, 6.6, 6.6, 6.6, c, nil, { 24, sx * 16, 0 })
	end
	b:B(0, 15.6, 0, 11, 4, 7, INK, "Metal")
	b:B(0, 23.4, 0, 16, 12, 9.4, c)
	b:B(0, 24.6, -4.9, 9.6, 6.4, 0.8, INK)
	b:B(0, 24.6, -5.3, 4, 4, 0.6, visor, "Neon", { 0, 0, 45 })
	b:B(0, 34.4, -0.4, 9, 8, 8, "#C9CFDD", "Metal")
	b:B(0, 35, -4.6, 7.4, 2.4, 0.8, visor, "Neon")
	b:B(0, 39, 0.6, 2, 3, 9, c)
	for _, sx in { -1, 1 } do
		b:B(sx * 5.2, 35, 0, 1.6, 4, 4, c)
		b:B(sx * 5.6, 38.6, 0, 0.5, 5, 0.5, STEEL, "Metal")
	end
	return b
end

function A.VersusSign(cf: CFrame)
	local b = Kit.new("VersusSign", cf, true)
	b:B(0, 1.2, 0, 46, 2.4, 12, DARK, "Metal")
	b:B(0, 1.8, 0, 46.4, 0.5, 12.4, YELLOW, "Neon")
	-- read from the front, local +X is on the viewer's left. V: two bars meeting at the bottom
	b:B(15, 14, 0, 5, 24, 5, BLUE, nil, { 0, 0, -17 })
	b:B(8, 14, 0, 5, 24, 5, BLUE, nil, { 0, 0, 17 })
	-- S built from five bars
	for i = 0, 2 do
		b:B(-11, 4.8 + i * 9.35, 0, 16, 4.6, 5, PINK)
	end
	b:B(-5.3, 18.8, 0, 4.6, 6, 4.9, PINK)
	b:B(-16.7, 9.4, 0, 4.6, 6, 4.9, PINK)
	return b
end

function A.Blimp(cf: CFrame)
	local b = Kit.new("ShowBlimp", cf)
	-- hull along X from overlapping balls and drums
	b:C(0, 0, 0, 30, 22, WHITE, nil, { 0, 0, 90 })
	b:C(0, 0, 0, 10, 22.6, YELLOW, nil, { 0, 0, 90 })
	b:C(-18.6, 0, 0, 8, 19, BLUE, nil, { 0, 0, 90 })
	b:C(18.6, 0, 0, 8, 19, PINK, nil, { 0, 0, 90 })
	b:S(-22, 0, 0, 18, BLUE)
	b:S(22, 0, 0, 18, PINK)
	b:B(27, 7, 0, 9, 9, 0.8, YELLOW, nil, { 0, 0, -20 })
	b:B(27, 0, 7, 9, 0.8, 9, YELLOW)
	b:B(27, 0, -7, 9, 0.8, 9, YELLOW)
	b:B(0, -12.6, 0, 14, 4, 6, DARK)
	b:B(0, -12.2, 0, 14.2, 1.4, 6.2, "#BFEFFF", "Neon")
	b:T(0, 0.4, -11.4, 27, 6.4, "BATTLE SHOW", YELLOW, INK)
	local back = b:T(0, 0.4, 11.4, 27, 6.4, "BATTLE SHOW", YELLOW, INK)
	back.CFrame = back.CFrame * CFrame.Angles(0, math.pi, 0)
	return b
end

return A
