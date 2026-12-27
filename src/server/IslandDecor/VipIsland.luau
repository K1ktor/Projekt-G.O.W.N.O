--!nonstrict
-- Billionaire Bay (VIP island) and the two piers of the flying yacht. Called by MapService.buildVip at
-- Y = 0; liftIslands moves the finished parts to the island height.
-- Island frame: offsets from the zone centre, the pier is in the south (-Z), the hotel in the north (VipHotel).
-- Attractions: IslandDecor/VipSpots, their buttons: VipResortService.
local Kit = require(script.Parent.LavaCloudKit)
local FerryPlan = require(game:GetService("ReplicatedStorage").Shared.VipFerryPlan)
local HotelPlan = require(game:GetService("ReplicatedStorage").Shared.HotelPlan)
local WorldText = require(game:GetService("ReplicatedStorage").Shared.WorldText)
local Hotel = require(script.Parent.VipHotel)
local Spots = require(script.Parent.VipSpots)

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
local SOLID = { solid = true, shadow = true }

local function sign(part: BasePart, face: Enum.NormalId, text: string, color: Color3, clock: boolean?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.Parent = part
	WorldText.Sign(sg, text, 2)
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
-- pool: the slide of the hotel splashes down in its middle (HotelPlan.Pool)
local function pool(cf: CFrame)
	local b = Kit.model("InfinityPool", cf)
	b:box(v3(66, 1, 46), cfn(0, 0.5, 0), WHITE, MARBLE)
	b:box(v3(58, 0.3, 38), cfn(0, 1.1, 0), WATER, { mat = M.Glass, alpha = 0.15 })
	b:box(v3(58, 0.2, 38), cfn(0, 1.02, 0), rgb(120, 235, 250), GLOW)
	for i, p in { { -18, -10, PINK }, { 14, -12, GOLD_L }, { -20, 11, TEAL }, { 16, 12, PINK } } do -- float rings
		for k = 0, 7 do
			local a = k * math.pi / 4
			b:ball(2.2, v3(p[1] + math.cos(a) * 3.2, 1.6, p[2] + math.sin(a) * 3.2), if (k + i) % 2 == 0 then p[3] else WHITE)
		end
	end
	-- giant golden duck
	b:egg(v3(12, 8, 9), cfn(-22, 4, 0), GOLD, GOLD_SOLID)
	b:ball(6, v3(-26, 9.6, 0), GOLD, GOLD_SOLID)
	b:box(v3(3, 1.1, 3), cfn(-29.6, 9.2, 0), rgb(255, 120, 40))
	for _, s in { -1, 1 } do
		b:ball(1, v3(-28.4, 10.8, s * 1.6), DARK)
	end
	-- giant pineapple
	b:egg(v3(7, 9, 7), cfn(20, 5, 0), rgb(255, 185, 60), SOLID)
	for k = 0, 5 do
		b:box(v3(1.3, 5, 0.5), cfn(20, 9, 0) * rot(0, k * 60, 0) * rot(24, 0, 0) * cfn(0, 2, 0), GREEN)
	end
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

local function placed(fn: any, ...: any): (CFrame) -> any
	local args = { ... }
	return function(cf: CFrame)
		return fn(cf, table.unpack(args))
	end
end

-- face = XZ offset the front looks at; the pool, the slide and the hotel must agree with Shared/HotelPlan
local LANDMARKS = {
	{ x = HotelPlan.Pool.X, z = HotelPlan.Pool.Z, face = { HotelPlan.Pool.X, -150 }, r = 40, build = pool },
	{ x = 112, z = -14, face = { 112, -150 }, r = 37, build = vault },
	{ x = 112, z = 82, face = { 40, -60 }, r = 23, build = Spots.Helipad },
	{ x = -112, z = 84, face = { -112, -150 }, r = 24, build = Spots.MiniGolf },
	{ x = 60, z = -92, face = { 60, -150 }, r = 23, build = Spots.Club },
	{ x = 112, z = -82, face = { 60, -150 }, r = 24, build = Spots.CarShow },
	{ x = -62, z = -98, face = { 0, -98 }, r = 15, build = Spots.HotTub },
	{ x = -112, z = -78, face = { 0, -120 }, r = 21, build = Spots.Sushi },
	{ x = 56, z = -2, face = { 0, -2 }, r = 14, build = Spots.Aquarium },
	{ x = -29, z = 28, face = { -29, -150 }, r = 8, build = Spots.Gong },
	{ x = 82, z = 40, face = { 82, -150 }, r = 11, build = Spots.CashShower },
	{ x = -88, z = 40, face = { -88, -150 }, r = 14, build = Spots.Toaster },
	{ x = 40, z = -46, face = { 0, -80 }, r = 10, build = Spots.Throne },
	{ x = -34, z = -72, face = { 0, -72 }, r = 9, build = placed(Spots.Trampoline, 5, 85) },
	{ x = 26, z = -122, face = { 0, -122 }, r = 11, build = placed(Spots.Trampoline, 7, 105) },
}

function VipIsland.Build(ctx: any)
	local c = ctx.Zone.Center
	local function at(x: number, y: number, z: number): Vector3
		return c + v3(x, y, z)
	end
	Kit.reserve(ctx, LANDMARKS)
	for x = -48, 48, 24 do -- the hotel is a block, not round
		for z = 56, 134, 26 do
			ctx.Block(at(x, 0, z), 22)
		end
	end
	ctx.Block(at(29, 0, 28), 9) -- front desk
	Kit.buildLandmarks(ctx, LANDMARKS)
	Hotel.Build(ctx)

	-- red carpet from the pier to the elevator, with a fountain square half way
	local b = Kit.model("RedCarpet", cfn(c))
	b:box(v3(14, 0.24, 192), cfn(0, 0.1, -54), RED, { mat = M.Fabric })
	for _, s in { -1, 1 } do
		b:box(v3(0.8, 0.3, 192), cfn(s * 7.4, 0.12, -54), GOLD, GOLD_SOFT)
	end
	b:cyl(0.3, 52, cfn(0, 0.1, -40), WHITE, { mat = M.Marble })
	b:cyl(2.4, 24, cfn(0, 1.2, -40), WHITE, MARBLE)
	b:cyl(2.5, 21, cfn(0, 1.3, -40), WATER, { mat = M.Glass })
	b:cyl(6, 9, cfn(0, 3, -40), WHITE, MARBLE)
	b:cyl(1, 11, cfn(0, 6, -40), GOLD, GOLD_SOLID)
	for k = 0, 7 do -- jets around the cat
		local a = k * math.pi / 4
		local from = v3(math.cos(a) * 9.4, 2.4, math.sin(a) * 9.4 - 40)
		b:bar(from, from + v3(-math.cos(a) * 1.6, 4, -math.sin(a) * 1.6), 0.6, rgb(190, 240, 255), { mat = M.Glass, alpha = 0.3 })
		b:ball(1.1, from, GOLD_L, GOLD_SOFT)
	end
	-- the button to pet the cat is on the rim, the statue is out of reach
	local plate = b:box(v3(5, 1.4, 1), cfn(0, 3, -52), GOLD_L, GOLD_SOFT)
	plate.Name = "ToyPet"
	plate:SetAttribute("Toy", "Pet")
	game:GetService("CollectionService"):AddTag(plate, "ResortToy")
	b:done(ctx.Parent)
	Hotel.Cat(CFrame.new(at(0, 6.4, -40)), 0.8, WHITE, { mat = M.Marble }):done(ctx.Parent)
	ctx.Block(at(0, 0, -40), 27)
	for z = -150, 40, 15 do
		ctx.Block(at(0, 0, z), 10)
	end

	for i, s in { -1, 1, -1, 1 } do -- cameras along the carpet ...
		local p = at(s * 12, 0, if i <= 2 then -112 else -86)
		Spots.Paparazzi(CFrame.lookAt(p, at(0, 0, p.Z - c.Z))):done(ctx.Parent)
	end
	for _, o in { { 26, -54 }, { 30, -61 } } do -- ... and in front of the throne
		local p = at(o[1], 0, o[2])
		Spots.Paparazzi(CFrame.lookAt(p, at(40, 0, -46))):done(ctx.Parent)
		ctx.Block(p, 3)
	end
	for i = 0, 3 do -- cat hedges in front of the hotel
		local p = at(if i % 2 == 0 then -17 else 17, 0, if i < 2 then 14 else -2)
		Spots.CatHedge(CFrame.lookAt(p, at(0, 0, p.Z - c.Z)), 1.3):done(ctx.Parent)
		ctx.Block(p, 4)
	end
	Kit.scatter(ctx, Random.new(20261225), {
		{ count = 26, radius = 3, build = palm, scale = { 0.85, 1.25 } },
		{ count = 10, radius = 6, build = lounger, breakable = false },
		{ count = 14, radius = 3, build = planter, scale = { 0.8, 1.1 } },
		{ count = 6, radius = 3.4, build = Spots.CatHedge, scale = { 0.8, 1.1 } },
	}, 12)
end

return VipIsland
