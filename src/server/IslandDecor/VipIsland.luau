--!nonstrict
-- Billionaire Bay (VIP island) and the two piers of the flying yacht. Called by MapService.buildVip at
-- Y = 0; liftIslands moves the finished parts to the island height.
-- Island frame: offsets from the zone centre, the pier is in the south (-Z), the mansion in the north.
-- Three golden jackpot gifts can land on hard-to-reach spots: the mansion helipad, the diving tower and
-- the cash pile in the vault. Every step up there is lower than a normal jump (7.2 studs).
local Kit = require(script.Parent.LavaCloudKit)
local FerryPlan = require(game:GetService("ReplicatedStorage").Shared.VipFerryPlan)

local VipIsland = {}

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local WHITE = rgb(250, 248, 242)
local CREAM = rgb(240, 228, 206)
local GOLD = rgb(255, 196, 55)
local GOLD_L = rgb(255, 226, 130)
local RED = rgb(190, 25, 50)
local TEAL = rgb(64, 224, 208)
local WATER = rgb(70, 200, 235)
local PINK = rgb(255, 110, 180)
local DARK = rgb(36, 36, 48)
local GREEN = rgb(60, 180, 90)
local CASH = rgb(105, 190, 110)

local M = Enum.Material
local MARBLE = { mat = M.Marble, solid = true, shadow = true }
local GOLD_SOLID = { mat = M.Foil, solid = true, shadow = true }
local GOLD_SOFT = { mat = M.Foil }
local GLOW = { mat = M.Neon }
local GLASS = { mat = M.Glass, solid = true, alpha = 0.35 }
local SOLID = { solid = true, shadow = true }

local function sign(part: BasePart, face: Enum.NormalId, text: string, color: Color3, clock: boolean?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.MaxDistance = 400
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Name = if clock then "FerryClock" else "Text"
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.Parent = sg
	if clock then
		game:GetService("CollectionService"):AddTag(tl, "FerryClock") -- UI/VipFerry writes the countdown
	end
end

----------------------------------------------------------------------
-- Pier: `edge` = middle of the island edge, `out` = direction away from the island
----------------------------------------------------------------------
function VipIsland.Pier(parent: Instance, edge: Vector3, out: Vector3, isHub: boolean)
	-- local -Z = out over the void
	local b = Kit.model(if isHub then "FerryPierHub" else "FerryPierVip", CFrame.lookAt(edge, edge + out))
	local W, D = FerryPlan.PierHalfWidth, FerryPlan.PierDepth
	b:box(v3(W * 2, 3, D + 4), cfn(0, -1.4, -(D - 4) / 2), WHITE, MARBLE)
	b:box(v3(W * 2 + 1.5, 1.2, D + 5), cfn(0, -3.4, -(D - 4) / 2), GOLD, GOLD_SOFT)
	b:box(v3(14, 0.12, D + 4), cfn(0, 0.16, -(D - 4) / 2), RED, { mat = M.Fabric })
	for _, s in { -1, 1 } do
		b:box(v3(0.7, 0.16, D + 4), cfn(s * 7.3, 0.18, -(D - 4) / 2), GOLD, GOLD_SOFT)
		-- railings: both sides and the front, open in the middle where the yacht is boarded
		b:box(v3(1, 3.4, D), cfn(s * (W - 0.6), 1.7, -D / 2), WHITE, MARBLE)
		b:box(v3(1.2, 0.4, D), cfn(s * (W - 0.6), 3.6, -D / 2), TEAL, GLOW)
		b:box(v3(W - 8, 3.4, 1), cfn(s * (W + 8) / 2, 1.7, -D + 0.5), WHITE, MARBLE)
		b:box(v3(W - 8, 0.4, 1.2), cfn(s * (W + 8) / 2, 3.6, -D + 0.5), TEAL, GLOW)
		b:cyl(17, 2.4, cfn(s * 11, 8.5, -D + 3), WHITE, MARBLE)
		b:light(b:ball(3.4, v3(s * 11, 18.4, -D + 3), GOLD_L, GLOW), GOLD_L, 26, 1.3)
		for k = 1, 3 do -- rope posts along the carpet
			b:cyl(3.4, 0.7, cfn(s * 9, 1.7, -k * 8 + 2), GOLD, GOLD_SOFT)
			b:ball(1.1, v3(s * 9, 3.6, -k * 8 + 2), GOLD_L, GOLD_SOFT)
			if k < 3 then
				b:bar(v3(s * 9, 2.9, -k * 8 + 2), v3(s * 9, 2.9, -k * 8 - 6), 0.35, RED, { mat = M.Fabric })
			end
		end
		-- waiting benches
		b:box(v3(3.2, 1.5, 12), cfn(s * 22, 0.9, -15), CREAM, MARBLE)
		b:box(v3(0.9, 3, 12), cfn(s * 23.6, 2.4, -15), GOLD, GOLD_SOLID)
	end
	-- gate board: name + live countdown, readable from both sides
	local board = b:box(v3(24, 7, 1.2), cfn(0, 14.4, -D + 3), DARK, { solid = true, shadow = true })
	b:box(v3(25.2, 0.8, 1.6), cfn(0, 18.2, -D + 3), GOLD, GOLD_SOFT)
	b:box(v3(25.2, 0.8, 1.6), cfn(0, 10.6, -D + 3), GOLD, GOLD_SOFT)
	for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
		sign(board, face, if isHub then "🛥️ BILLIONAIRE BAY" else "🛥️ CREATOR ISLAND", GOLD_L, true)
	end
	if isHub then
		-- tall sign that can be seen from the ring road
		for _, s in { -1, 1 } do
			b:cyl(26, 2, cfn(s * 20, 13, 3), WHITE, MARBLE)
		end
		local top = b:box(v3(44, 8, 1.6), cfn(0, 27, 3), RED, { shadow = true })
		b:box(v3(46, 0.9, 2), cfn(0, 31.4, 3), GOLD, GLOW)
		b:box(v3(46, 0.9, 2), cfn(0, 22.6, 3), GOLD, GLOW)
		sign(top, Enum.NormalId.Back, "VIP YACHT TERMINAL", WHITE)
		sign(top, Enum.NormalId.Front, "WELCOME BACK, STAR!", WHITE)
	end
	b:done(parent)
end

----------------------------------------------------------------------
-- Island
----------------------------------------------------------------------
-- walkable ramp from a to b (centre line of its top surface)
local function ramp(b: any, from: Vector3, to: Vector3, width: number)
	local mid = CFrame.lookAt((from + to) / 2, to)
	local len = (to - from).Magnitude
	b:box(v3(width, 1, len + 0.6), mid * cfn(0, -0.5, 0), CREAM, MARBLE)
	for _, s in { -1, 1 } do
		b:box(v3(0.5, 0.5, len), mid * cfn(s * (width / 2 - 0.25), 0.1, 0), GOLD, GOLD_SOFT)
	end
end

-- two floors + helipad; front = -Z (towards the pier). Terrace 1 at y = 14, helipad at y = 27.
local function mansion(cf: CFrame)
	local b = Kit.model("Mansion", cf)
	b:box(v3(96, 13, 44), cfn(0, 6.5, 0), WHITE, MARBLE)
	b:box(v3(98, 1, 46), cfn(0, 13.5, 0), GOLD, GOLD_SOLID)
	b:box(v3(56, 12, 28), cfn(0, 20, 6), WHITE, MARBLE)
	b:box(v3(58, 1, 30), cfn(0, 26.5, 6), GOLD, GOLD_SOLID)
	for x = -40, 40, 16 do
		if math.abs(x) > 10 then
			b:box(v3(11, 8, 0.6), cfn(x, 6, -22.1), rgb(120, 210, 240), { mat = M.Glass, alpha = 0.2 })
			b:box(v3(11.8, 0.6, 0.9), cfn(x, 10.4, -22.2), GOLD, GOLD_SOFT)
		end
	end
	for x = -20, 20, 10 do
		b:box(v3(7.6, 8, 0.6), cfn(x, 20, -8.1), rgb(120, 210, 240), { mat = M.Glass, alpha = 0.2 })
	end
	-- entrance
	b:box(v3(12, 10, 0.8), cfn(0, 5, -22.2), DARK, { mat = M.Metal })
	b:box(v3(13.6, 1, 1.4), cfn(0, 10.4, -22.4), GOLD, GLOW)
	for _, s in { -1, 1 } do
		b:cyl(13, 2.6, cfn(s * 10, 6.5, -25), WHITE, MARBLE)
		b:cyl(1, 3.6, cfn(s * 10, 0.5, -25), GOLD, GOLD_SOLID)
	end
	b:box(v3(26, 1.2, 8), cfn(0, 13.4, -25), WHITE, MARBLE)
	b:star(4, cfn(0, 18, -28) , GOLD, GLOW)
	-- glass rail of the terrace, open at the ramp in the west
	b:box(v3(94, 3, 0.5), cfn(0, 15.5, -22), rgb(200, 240, 250), GLASS)
	b:box(v3(0.5, 3, 44), cfn(48, 15.5, 0), rgb(200, 240, 250), GLASS)
	-- ramps: ground -> terrace on the west side, terrace -> helipad on the east side of the 2nd floor
	ramp(b, v3(-54, 0.2, -30), v3(-54, 14, 2), 9)
	b:box(v3(11, 1, 12), cfn(-53.5, 13.5, 8), CREAM, MARBLE)
	ramp(b, v3(36, 14, -16), v3(36, 27, 10), 8)
	b:box(v3(12, 1, 10), cfn(34, 26.5, 15), CREAM, MARBLE)
	-- helipad
	b:cyl(0.6, 26, cfn(0, 27.2, 6), DARK, { mat = M.Concrete, solid = true })
	b:cyl(0.7, 20, cfn(0, 27.22, 6), GOLD, GLOW)
	b:cyl(0.8, 18, cfn(0, 27.24, 6), DARK, { mat = M.Concrete })
	for _, s in { -1, 1 } do
		b:box(v3(1.8, 0.2, 10), cfn(s * 3.4, 27.7, 6), WHITE)
		b:light(b:ball(1.4, v3(s * 26, 27.8, 19), TEAL, GLOW), TEAL, 20, 1)
	end
	b:box(v3(6, 0.2, 1.8), cfn(0, 27.7, 6), WHITE)
	return b
end

-- pool with a diving tower: 5 jump platforms up to y = 20
local function pool(cf: CFrame)
	local b = Kit.model("InfinityPool", cf)
	b:box(v3(66, 1, 46), cfn(0, 0.5, 0), WHITE, MARBLE)
	b:box(v3(58, 0.3, 38), cfn(0, 1.1, 0), WATER, { mat = M.Glass, alpha = 0.15 })
	b:box(v3(58, 0.2, 38), cfn(0, 1.02, 0), rgb(120, 235, 250), GLOW)
	for i, p in { { -18, -10, PINK }, { 12, -12, GOLD_L }, { -20, 11, TEAL } } do -- float rings
		for k = 0, 7 do
			local a = k * math.pi / 4
			b:ball(2.2, v3(p[1] + math.cos(a) * 3.2, 1.6, p[2] + math.sin(a) * 3.2), if (k + i) % 2 == 0 then p[3] else WHITE)
		end
	end
	-- giant golden duck
	b:egg(v3(12, 8, 9), cfn(-2, 4, -2), GOLD, GOLD_SOLID)
	b:ball(6, v3(-6, 9.6, -2), GOLD, GOLD_SOLID)
	b:box(v3(3, 1.1, 3), cfn(-9.6, 9.2, -2), rgb(255, 120, 40))
	for _, s in { -1, 1 } do
		b:ball(1, v3(-8.4, 10.8, -2 + s * 1.6), DARK)
	end
	-- diving tower at the back corner, steps wind around the column
	b:cyl(20, 4, cfn(22, 10, 9), WHITE, MARBLE)
	for i, o in { { 10, 4.6, 9 }, { 13, 8.8, 18 }, { 22, 13, 20 }, { 34, 16.6, 15 } } do
		b:box(v3(8, 1, 8), cfn(o[1], o[2] - 0.5, o[3]), if i % 2 == 0 then TEAL else PINK, SOLID)
		b:bar(v3(o[1], o[2] - 1.4, o[3]), v3(22, o[2] - 1.4, 9), 0.9, GOLD, GOLD_SOFT)
	end
	b:cyl(1, 14, cfn(22, 20, 9), GOLD, GOLD_SOLID)
	b:box(v3(4, 0.6, 12), cfn(22, 20.2, -2), TEAL, SOLID)
	return b
end

-- open vault with a cash pile to climb (steps of 4 studs), golden top at y = 20
local function vault(cf: CFrame)
	local b = Kit.model("Vault", cf)
	b:box(v3(54, 1, 48), cfn(0, 0.3, 0), DARK, { mat = M.DiamondPlate, solid = true })
	b:box(v3(54, 26, 3), cfn(0, 13, 24), rgb(90, 95, 115), { mat = M.Metal, solid = true, shadow = true })
	for _, s in { -1, 1 } do
		b:box(v3(3, 26, 24), cfn(s * 27, 13, 13.5), rgb(90, 95, 115), { mat = M.Metal, solid = true, shadow = true })
		b:box(v3(3.4, 1, 24.4), cfn(s * 27, 26.2, 13.5), GOLD, GLOW)
	end
	b:box(v3(57, 1, 3.4), cfn(0, 26.2, 24), GOLD, GLOW)
	-- the round door, swung open
	local door = cfn(-34, 14, -4) * rot(0, 60, 0)
	b:cyl(3, 26, door * rot(90, 0, 0), rgb(150, 155, 175), { mat = M.Metal, solid = true, shadow = true })
	b:cyl(3.6, 18, door * rot(90, 0, 0), GOLD, GOLD_SOFT)
	for k = 0, 2 do
		b:box(v3(16, 1.4, 5), door * rot(0, 0, k * 60), GOLD_L, GOLD_SOFT)
	end
	-- cash pile
	for i, s in { { 40, 4.6, 34, 0, 4 }, { 31, 4, 26, 2, 7 }, { 22, 4, 19, 4, 9.5 }, { 14, 4, 12, 5, 12 } } do
		local y = 0.8 + (i - 1) * 4
		b:box(v3(s[1], s[2], s[3]), cfn(s[4], y + s[2] / 2 - (if i == 1 then 0.6 else 0), s[5]), if i % 2 == 0 then rgb(130, 210, 130) else CASH, SOLID)
		b:box(v3(s[1] * 0.18, s[2] * 0.98, s[3] + 0.4), cfn(s[4], y + s[2] / 2 - (if i == 1 then 0.6 else 0), s[5]), WHITE)
	end
	b:cyl(3.4, 9, cfn(5, 18.5, 12), GOLD, GOLD_SOLID)
	for i, o in { { -17, -14 }, { -12, -19 }, { 14, -17 }, { 19, -12 }, { 20, -19 } } do
		b:cyl(1.4 + i % 3, 4, cfn(o[1], 1.2, o[2]), GOLD, GOLD_SOFT)
	end
	return b
end

local function palm(cf: CFrame, s: number)
	local b = Kit.model("GoldPalm", cf, s)
	local top = v3(2.6, 15, 0)
	b:bar(v3(0, 0, 0), v3(0.8, 7.6, 0), 1.5, rgb(200, 150, 80), SOLID)
	b:bar(v3(0.8, 7.2, 0), top, 1.2, rgb(215, 165, 90), { shadow = true })
	for k = 0, 6 do
		local a = k * math.pi * 2 / 7
		local out = v3(math.cos(a), 0, math.sin(a))
		b:bar(top, top + out * 5 + v3(0, 1, 0), 1.7, GREEN, { shadow = true }, 0.35)
		b:bar(top + out * 4.8 + v3(0, 1, 0), top + out * 8.6 - v3(0, 1.6, 0), 1.4, rgb(90, 205, 110), nil, 0.35)
	end
	for k = 0, 2 do
		b:ball(1.3, top + v3(math.cos(k * 2.1) * 1.1, -0.7, math.sin(k * 2.1) * 1.1), GOLD, GOLD_SOFT)
	end
	return b
end

local function lounger(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("SunLounger", cf, s)
	local c = ({ PINK, TEAL, GOLD_L, rgb(150, 120, 255) })[rng:NextInteger(1, 4)]
	for _, x in { -3, 3 } do
		b:box(v3(3, 0.6, 6), cfn(x, 1.2, 0), WHITE)
		b:box(v3(3, 0.6, 3.6), cfn(x, 2.3, 4) * rot(-40, 0, 0), c)
		b:box(v3(2.4, 0.8, 5), cfn(x, 0.5, 0.4), GOLD, GOLD_SOFT)
	end
	b:cyl(8, 0.4, cfn(0, 4, 2.6), GOLD, GOLD_SOFT)
	b:cyl(0.5, 10, cfn(0, 7.6, 2.6), c)
	b:cyl(0.6, 6, cfn(0, 8.1, 2.6), WHITE)
	b:ball(0.9, v3(0, 8.7, 2.6), GOLD, GOLD_SOFT)
	return b
end

local function planter(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("Planter", cf, s)
	b:box(v3(4, 2, 4), cfn(0, 1, 0), WHITE, { mat = M.Marble })
	b:box(v3(4.4, 0.4, 4.4), cfn(0, 2, 0), GOLD, GOLD_SOFT)
	b:ball(4, v3(0, 3.6, 0), GREEN)
	for _ = 1, 4 do
		b:ball(0.9, v3(rng:NextNumber(-1.5, 1.5), 5, rng:NextNumber(-1.5, 1.5)), PINK)
	end
	return b
end

local function paparazzi(cf: CFrame)
	local b = Kit.model("PaparazziCamera", cf)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3
		b:bar(v3(math.cos(a) * 1.8, 0, math.sin(a) * 1.8), v3(0, 4.6, 0), 0.35, DARK)
	end
	b:box(v3(2.6, 2, 2), cfn(0, 5.4, 0), DARK)
	b:cyl(1.8, 1.5, cfn(0, 5.4, -1.8) * rot(90, 0, 0), rgb(70, 70, 85))
	b:cyl(0.2, 1.2, cfn(0, 5.4, -2.75) * rot(90, 0, 0), TEAL, GLOW)
	b:box(v3(1.2, 0.7, 0.8), cfn(0, 6.8, 0), WHITE, GLOW)
	return b
end

local LANDMARKS = {
	{ x = 0, z = 88, face = { 0, -150 }, r = 0, build = mansion },
	{ x = -102, z = -18, face = { -102, -150 }, r = 42, build = pool },
	{ x = 106, z = -22, face = { 106, -150 }, r = 38, build = vault },
}

-- ground points for gifts: rows of candidates, kept when nothing stands there
local function giftSpots(ctx: any): { Vector3 }
	local out = {}
	for x = -140, 140, 28 do
		for z = -120, 120, 26 do
			local p = ctx.Zone.Center + v3(x + (z // 26 % 2) * 9, 0, z)
			if Kit.free(ctx, p, 4, 1) then
				table.insert(out, p)
			end
		end
	end
	return out
end

-- returns gift points and jackpot points (ground positions, still at island height 0)
function VipIsland.Build(ctx: any): ({ Vector3 }, { Vector3 })
	local c = ctx.Zone.Center
	local function at(x: number, y: number, z: number): Vector3
		return c + v3(x, y, z)
	end
	Kit.reserve(ctx, { LANDMARKS[2], LANDMARKS[3] })
	for _, p in { { -36, 88, 32 }, { 0, 88, 32 }, { 36, 88, 32 }, { -54, 70, 18 } } do -- the mansion is long, not round
		ctx.Block(at(p[1], 0, p[2]), p[3])
	end
	Kit.buildLandmarks(ctx, LANDMARKS)

	-- red carpet from the pier to the front door, with a fountain square half way
	local b = Kit.model("RedCarpet", cfn(c))
	b:box(v3(14, 0.24, 212), cfn(0, 0.1, -44), RED, { mat = M.Fabric })
	for _, s in { -1, 1 } do
		b:box(v3(0.8, 0.3, 212), cfn(s * 7.4, 0.12, -44), GOLD, GOLD_SOFT)
	end
	b:cyl(0.3, 52, cfn(0, 0.1, -40), WHITE, { mat = M.Marble })
	b:cyl(2.4, 24, cfn(0, 1.2, -40), WHITE, MARBLE)
	b:cyl(2.5, 21, cfn(0, 1.3, -40), WATER, { mat = M.Glass })
	b:cyl(9, 4, cfn(0, 5, -40), WHITE, MARBLE)
	b:cyl(1, 11, cfn(0, 9.4, -40), GOLD, GOLD_SOLID)
	-- a giant diamond on top
	local gem = b:box(v3(8, 8, 8), cfn(0, 18, -40) * rot(45, 0, 35.26), rgb(150, 235, 255), { mat = M.Glass, alpha = 0.15 })
	b:light(gem, rgb(150, 235, 255), 40, 1.6)
	b:particles(gem, WHITE, TEAL, 8, 5, 0.8, 2)
	b:done(ctx.Parent)
	ctx.Block(at(0, 0, -40), 27)
	for z = -150, 60, 15 do
		ctx.Block(at(0, 0, z), 10)
	end

	-- free gift points first, then props around them
	local gifts = giftSpots(ctx)
	for _, p in gifts do
		ctx.Block(p, 5)
	end
	for i, s in { -1, 1, -1, 1 } do -- cameras along the carpet
		local p = at(s * 12, 0, if i <= 2 then -112 else -86)
		paparazzi(CFrame.lookAt(p, at(0, 0, p.Z - c.Z))):done(ctx.Parent)
	end
	Kit.scatter(ctx, Random.new(20261222), {
		{ count = 18, radius = 3, build = palm, scale = { 0.85, 1.25 } },
		{ count = 9, radius = 6, build = lounger, breakable = false },
		{ count = 14, radius = 3, build = planter, scale = { 0.8, 1.1 } },
	}, 12)
	-- helipad, top of the diving tower, top of the cash pile
	return gifts, { at(0, 27.6, 94), at(-80, 20.5, -9), at(111, 20.2, -10) }
end

return VipIsland
