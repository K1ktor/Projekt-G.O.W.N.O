-- ArenaDecor: fills the PvP Arena island with "Battle Show Live" props (blue corner vs pink corner).
-- Called once by MapService.buildWorld while the island is still at Y = 0 (liftIslands moves it later).
-- Offsets below are relative to the island centre; the bridge arrives from +Z.
-- Kept free on purpose: the battle floor and pads, the entrance path, the loop road and its kickers.
local Kit = require(script.Parent.DecorKit)
local A = require(script.Parent.ArenaProps)
local H = require(script.Parent.HubProps)

local ArenaDecor = {}

local HALF, CORNER = 300, 90
local BLUE, PINK = A.Blue, A.Pink
local DISC = 0.35 -- top of the show floor around the stage

local function team(x: number): string -- same sides as the stage: blue at +X
	return if x < 0 then PINK else BLUE
end

function ArenaDecor.Build(ctx: Kit.Ctx, center: Vector3)
	local cx, cz = center.X, center.Z
	local pl = Kit.Placer(ctx, 5150, function(p, m)
		local ax, az = math.abs(p.X - cx), math.abs(p.Z - cz)
		if ax > HALF - 6 - m or az > HALF - 6 - m then
			return false
		end
		local dx, dz = ax - (HALF - CORNER), az - (HALF - CORNER)
		return dx <= 0 or dz <= 0 or math.sqrt(dx * dx + dz * dz) < CORNER - 6 - m
	end)
	local function put(make: (CFrame) -> any, x: number, z: number, yaw: number, r: number, opts: any?)
		return pl:Put(make, cx + x, cz + z, yaw, r, opts)
	end
	-- on the show floor (inside the arena's own blocker)
	local function show(make: (CFrame) -> any, x: number, z: number, yaw: number, r: number)
		return put(make, x, z, yaw, r, { Force = true, Y = DISC })
	end
	local function faceCenter(x: number, z: number): number
		return math.deg(math.atan2(x, z))
	end
	local function tint(make: (CFrame, string) -> any, c: string): (CFrame) -> any
		return function(cf)
			return make(cf, c)
		end
	end

	-- show floor: covers the glowing yellow disc, only its rim stays visible
	local floor = Kit.new("ShowFloor", CFrame.new(cx, 0, cz))
	floor:C(0, 0.14, 0, 0.24, 257, "#3A3C5C", "Concrete")
	floor:C(0, 0.2, 0, 0.3, 196, "#4B4E78", "Concrete")
	-- team plazas in the four corners inside the loop + a walk between them (paint only)
	for _, sx in { -1, 1 } do
		local paint = if sx < 0 then "#B8608F" else "#5B86B8"
		for _, sz in { -1, 1 } do
			floor:C(sx * 172, 0.03, sz * 172, 0.3, 104, paint, "Concrete")
			floor:C(sx * 172, 0.08, sz * 172, 0.3, 74, "#C9C6D6", "Concrete")
		end
		floor:B(sx * 188, 0.02, 0, 40, 0.2, 260, paint, "Concrete")
		floor:B(sx * 188, 0.07, 0, 28, 0.2, 250, "#C9C6D6", "Concrete")
	end
	floor:Done(ctx.Parent)
	pl:Reserve(cx, cz, 60) -- stage
	for z = 60, 140, 10 do
		pl:Reserve(cx, cz + z, 9) -- entrance path
	end

	for _, sx in { -1, 1 } do
		pl:Reserve(cx + sx * 36, cz + 278, 10) -- signs next to the bridge head
	end

	-- stands full of fans on both sides, facing the stage
	for _, sx in { -1, 1 } do
		local c = team(sx)
		show(function(cf)
			return A.FanStand(cf, 60, c, if sx < 0 then "TEAM PINK" else "TEAM BLUE")
		end, sx * 98, 0, sx * 90, 26)
		for _, sz in { -1, 1 } do
			show(tint(A.Speakers, c), sx * 78, sz * 66, faceCenter(-sx * 78, -sz * 66), 5)
			show(tint(A.PunchingBag, c), sx * 92, sz * 52, sx * 90, 3)
			show(tint(A.FlightCases, c), sx * 66, sz * 84, sx * 30, 6)
		end
		show(tint(A.FanLounge, c), sx * 52, 100, faceCenter(sx * 52, 100), 13)
		show(function(cf)
			return A.SnackTent(cf, c, if sx < 0 then "NACHOS" else "SODA POP")
		end, sx * 36, -100, 180, 9)
		show(tint(A.TubeMan, c), sx * 72, -100, 180, 5)
		for i = 0, 4 do -- crowd barriers along the entrance path
			put(tint(A.Barrier, c), sx * 14, 74 + i * 11, 90, 1, { Force = true, Y = DISC, Air = true })
		end
	end
	-- team flags around the rim
	for deg = 0, 340, 20 do
		local a = math.rad(deg)
		local x, z = math.cos(a) * 122, math.sin(a) * 122
		if math.abs(deg - 90) > 12 then
			show(tint(A.Flag, if math.abs(x) < 1 then BLUE else team(x)), x, z, faceCenter(x, z), 2.5)
		end
	end

	-- landmarks
	for _, sx in { -1, 1 } do
		local c = team(sx)
		put(function(cf)
			return A.Titan(cf, c, "#FFE14A")
		end, sx * 60, 158, 180, 15, { Force = true })
		put(tint(A.TubeMan, c), sx * 38, 206, 180, 5)
		put(tint(A.GloveStatue, c), sx * 128, 138, 180, 8)
		put(function(cf)
			return A.ScorePylon(cf, BLUE, PINK, if sx < 0 then "ROUND 1" else "FIGHT!")
		end, sx * 96, -142, 180, 7)
		put(function(cf)
			return A.SnackTent(cf, c, if sx < 0 then "POPCORN" else "HOT DOGS")
		end, sx * 134, 200, 180, 9)
		put(tint(A.FanLounge, c), sx * 198, 118, sx * 90, 13)
		put(tint(A.Speakers, c), sx * 206, -128, sx * 90, 5)
		put(tint(A.TubeMan, c), sx * 140, -196, 180, 5)
		put(tint(A.FlightCases, c), sx * 208, -62, sx * 40, 6)
	end
	put(A.ChampionTrophy, 0, -186, 180, 24)
	put(A.VersusSign, -196, -16, -90, 22)
	put(A.SparringRing, 196, -16, 90, 19)
	pl:Put(A.Blimp, cx - 60, cz - 150, 200, 0, { Air = true, Y = 92 })

	-- the paddock outside the loop: tyre walls, flags, planters
	local n = 0
	for t = -170, 170, 34 do
		for _, e in { { t, -282, 180 }, { t, 282, 0 }, { -282, t, -90 }, { 282, t, 90 } } do
			n += 1
			local c = team(if e[1] == 0 then n % 2 - 0.5 else e[1])
			if n % 3 == 0 then
				put(tint(A.Flag, c), e[1], e[2], e[3], 2.5)
			elseif n % 3 == 1 then
				put(tint(A.Tyres, c), e[1], e[2], e[3], 4)
			else
				put(tint(A.Planter, c), e[1], e[2], e[3], 4)
			end
		end
	end

	-- small stuff in the gaps
	local function either(make: (CFrame, string) -> any): (CFrame, number) -> any
		return function(cf, i)
			return make(cf, team(cf.Position.X - cx))
		end
	end
	pl:Scatter({
		{ Make = either(A.Planter), R = 5, W = 16 },
		{ Make = H.Tree, R = 6, W = 20, Break = true },
		{ Make = H.Bush, R = 4, W = 18 },
		{ Make = function(cf)
			return A.Cones(cf)
		end, R = 4, W = 10 },
		{ Make = either(A.Tyres), R = 5, W = 9 },
		{ Make = either(A.FlightCases), R = 6, W = 8 },
		{ Make = either(A.PunchingBag), R = 3.5, W = 8 },
		{ Make = either(A.Barrier), R = 5, W = 8 },
		{ Make = H.ParasolTable, R = 5, W = 8, Break = true },
	}, cx - 292, cx + 292, cz - 292, cz + 292, 90)
	return pl
end

return ArenaDecor
