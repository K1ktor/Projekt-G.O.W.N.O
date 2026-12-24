-- DinoJungleDecor: everything that stands on the Dino Jungle island. Reserve() builds the T-Rex den (geometry in
-- Shared/DinoNestPlan, played by DinoNestService + UI/DinoNest) and the hand-placed landmarks, Build() scatters
-- the small props on whatever ground is left.
-- Offsets are studs from the island centre; roads: avenue x = 0 / z > 60, cross road z = 60, loop |x| = 365 / |z| = 265.
-- The model "RexHead" is moved by clients (it wakes up), so nothing else may depend on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.DinoNestPlan)

local DinoJungleDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local BARK = rgb(112, 78, 50)
local BARK_DARK = rgb(82, 56, 38)
local LEAF = { rgb(48, 138, 58), rgb(66, 164, 62), rgb(94, 184, 66), rgb(36, 116, 66) }
local STONE = rgb(138, 142, 126)
local STONE_DARK = rgb(100, 106, 96)
local MOSS = rgb(96, 150, 62)
local BONE = rgb(243, 233, 208)
local WOOD = rgb(168, 118, 72)
local DARK = rgb(28, 28, 36)
local WHITE = rgb(246, 246, 250)
local AMBER = rgb(255, 170, 40)
local LIME = rgb(170, 255, 80)
local CYAN = rgb(70, 225, 255)
local WATER = rgb(60, 180, 225)
local RED = rgb(230, 60, 50)
local PINK = rgb(255, 80, 170)
local SOLID = { solid = true }

DinoJungleDecor.Lanes = {
	{ X0 = -245, X1 = -145, Z0 = 48, Z1 = 72 }, -- cross road kicker
}

----------------------------------------------------------------------
-- The den
----------------------------------------------------------------------
local function rex(ctx, cf: CFrame)
	local skin, belly, stripe = rgb(92, 140, 62), rgb(206, 196, 130), rgb(52, 92, 44)
	-- body at the hips, +Z = where it looks (the kit's -Z, so turn around)
	local b = Kit.new("SleepingRex", cf * CFrame.Angles(0, math.pi, 0))
	b.add("Ellipsoid", { 24, 20, 34 }, { 0, 9, 2 }, skin, nil, SOLID)
	b.add("Ellipsoid", { 21, 14, 30 }, { 0, 6, -1 }, belly)
	b.add("Ellipsoid", { 18, 17, 18 }, { 0, 10, -13 }, skin, nil, SOLID)
	for i = 0, 4 do
		b.add("Ellipsoid", { 21 - math.abs(i - 2) * 2.6, 3, 3 }, { 0, 17.6 - math.abs(i - 2) * 0.9, -9 + i * 6 }, stripe)
		b.add("Wedge", { 1.2, 3.2, 4 }, { 0, 20 - math.abs(i - 2) * 0.9, -9 + i * 6 }, AMBER)
	end
	-- folded legs and tiny arms
	for _, s in { -1, 1 } do
		b.add("Ellipsoid", { 9, 14, 17 }, { s * 11.5, 7, 6 }, skin, nil, SOLID)
		b.add("Ellipsoid", { 7, 5, 15 }, { s * 13, 2.5, -2 }, skin, nil, SOLID)
		for k = -1, 1 do
			b.add("Wedge", { 1.4, 1.6, 3.4 }, { s * 13 + k * 2.2, 1.2, -10 }, BONE)
		end
		b.bar({ s * 8, 6, -17 }, { s * 10.5, 2.4, -21 }, 2.2, skin)
		b.add("Wedge", { 1, 1, 2 }, { s * 10.7, 1.6, -22.4 }, BONE)
	end
	-- tail curls around the back of the nest
	local last = { 0, 8, 16 }
	for i = 1, 7 do
		local a = i * 0.24
		local p = { math.sin(a) * i * 4.6, math.max(1.6, 8 - i * 1.1), 16 + math.cos(a) * i * 3.6 }
		b.bar(last, p, 11 - i * 1.4, if i % 2 == 0 then stripe else skin, nil, SOLID)
		b.add("Ball", { 11 - i * 1.4 }, p, skin)
		last = p
	end
	b.Model.Parent = ctx.Folder

	-- head and neck: a model of its own, clients swing it around its pivot (the shoulders)
	local h = Kit.new("RexHead", cf * CFrame.new(0, 10, 18) * CFrame.Angles(0, math.pi, 0))
	h.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- moved by clients, so it must arrive whole
	local pivot = h.add("Block", { 1, 1, 1 }, { 0, 0, 0 }, skin, nil, { t = 1, name = "Pivot" })
	h.Model.PrimaryPart = pivot
	h.add("Ellipsoid", { 13, 13, 16 }, { 0, -1, -4 }, skin)
	h.add("Ellipsoid", { 12, 11, 14 }, { 0, -2.6, -11 }, skin)
	h.add("Block", { 11, 7, 13 }, { 0, -2, -19 }, skin)
	h.add("Block", { 9, 5, 9 }, { 0, -2.6, -28 }, skin)
	h.add("Wedge", { 9, 3, 6 }, { 0, 1, -26.6 }, skin)
	h.add("Block", { 9.4, 2.4, 19 }, { 0, -6.6, -22 }, belly, nil, { name = "Jaw" })
	for _, s in { -1, 1 } do
		h.add("Block", { 2.2, 1.6, 6 }, { s * 4.4, 2.2, -17 }, stripe, nil, { r = { 0, 0, s * -14 } })
		h.add("Ball", { 3 }, { s * 5.1, 0, -18 }, rgb(255, 215, 60), M.Neon, { name = "Eye" })
		h.add("Block", { 0.5, 2.4, 0.7 }, { s * 6.5, 0, -18.4 }, DARK, nil, { name = "Pupil" })
		h.add("Ball", { 3.5 }, { s * 5, 0, -18 }, skin, nil, { name = "Lid" })
		h.add("Ball", { 1.2 }, { s * 2, 0, -32.2 }, DARK)
		for k = 0, 5 do
			h.add("Wedge", { 0.9, 1.9, 1.3 }, { s * 4.3, -5.6, -14.5 - k * 3.1 }, WHITE, nil, { r = { 180, 0, 0 } })
		end
	end
	for k = 0, 2 do
		h.add("Wedge", { 1, 2.6, 3 }, { 0, 5.4 - k * 0.6, -2 - k * 5 }, AMBER)
	end
	h.Model.Parent = ctx.Folder
end

local function den(ctx)
	local center = ctx.Zone.Center
	local mid = CFrame.new(center + Plan.Den)
	local b = Kit.new("RexDen", mid)
	b.add("Cyl", { Plan.Radius * 2 - 6, 0.24 }, { 0, 0.12, 0 }, rgb(134, 104, 70), M.Ground)
	b.add("Cyl", { Plan.Radius * 2, 0.16 }, { 0, 0.08, 0 }, rgb(190, 60, 40), M.Neon) -- the danger line
	-- rocks all around; the front keeps gaps of about 8 studs: people get through, cars don't
	for i = 0, 29 do
		local deg = i * 12
		local a = math.rad(deg)
		local r = Plan.Radius + 5
		local x, z = math.cos(a) * r, math.sin(a) * r
		if deg > 48 and deg < 132 then
			continue
		end
		local h = 15 + (i * 7 % 5) * 3.4
		b.add("Block", { 14, h, 18.6 }, { x, h / 2 - 1, z }, if i % 2 == 0 then STONE else STONE_DARK, M.Slate, { r = { 0, -deg, (i % 3 - 1) * 4 }, solid = true })
		b.add("Block", { 14.6, 1.6, 17 }, { x, h - 1.4, z }, MOSS, M.Grass, { r = { 0, -deg + 6, (i % 3 - 1) * 4 } })
	end
	-- front: giant claws with torches between them
	for i = 0, 6 do
		local a = math.rad(51 + i * 13)
		local r = Plan.Radius + 4
		local x, z = math.cos(a) * r, math.sin(a) * r
		b.add("Cyl", { 7, 3 }, { x, 1.5, z }, STONE_DARK, M.Slate, SOLID)
		b.bar({ x, 2, z }, { x * 1.02, 11, z * 1.02 }, 4.4, BONE, nil, SOLID)
		b.bar({ x * 1.02, 10.6, z * 1.02 }, { x * 0.96, 18, z * 0.96 }, 2.8, BONE)
		b.bar({ x * 0.96, 17.6, z * 0.96 }, { x * 0.88, 22, z * 0.88 }, 1.3, BONE)
	end
	local sign = b.add("Block", { 40, 8, 1.4 }, { 0, 30, Plan.Radius + 5 }, BARK_DARK, M.WoodPlanks)
	Kit.sign(sign, Enum.NormalId.Back, "🦖 SHHH! T-REX NEST", AMBER)
	Kit.sign(sign, Enum.NormalId.Front, "RUN!", RED)
	for _, s in { -1, 1 } do
		b.bar({ s * 19, 0, Plan.Radius + 7 }, { s * 19, 33, Plan.Radius + 7 }, 2, BARK, M.Wood, SOLID)
		b.bar({ s * 26, 0, Plan.Radius + 7 }, { s * 26, 8, Plan.Radius + 7 }, 0.9, BARK, M.Wood, SOLID)
		local bowl = b.add("Cyl", { 3.2, 1.4 }, { s * 26, 8.6, Plan.Radius + 7 }, DARK, M.Metal, { light = 26 })
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 5, 7
		fire.Parent = bowl
	end
	-- the nest
	local nest = Kit.new("RexNest", CFrame.new(center + Plan.Nest))
	nest.add("Cyl", { Plan.NestRadius * 2, Plan.NestHeight }, { 0, Plan.NestHeight / 2, 0 }, rgb(176, 138, 80), M.Grass, SOLID)
	for i = 0, 17 do
		local a = math.rad(i * 20)
		local r = Plan.NestRadius
		nest.add("Block", { 9, 1.5, 1.6 }, { math.cos(a) * r, 1.6 + i % 3 * 0.7, math.sin(a) * r }, if i % 2 == 0 then BARK else WOOD, M.Wood, { r = { i % 3 * 8 - 8, -i * 20 + 90, i % 2 * 14 - 7 } })
	end
	nest.Model.Parent = b.Model
	-- leftovers of the last visitors
	for i, p in { { -44, 10 }, { 40, 24 }, { 52, -18 }, { -54, -24 }, { -22, 40 }, { 24, 52 } } do
		b.bar({ p[1] - 3, 0.8, p[2] }, { p[1] + 3, 0.8, p[2] + i % 3 }, 1.1, BONE)
		b.add("Ball", { 2 }, { p[1] - 3.4, 0.9, p[2] }, BONE)
		b.add("Ball", { 2 }, { p[1] + 3.4, 0.9, p[2] + i % 3 }, BONE)
	end
	Kit.place(ctx, b, Plan.Radius + 15)
	rex(ctx, CFrame.new(center + Plan.Rex))
	ctx.Block(center + Vector3.new(0, 0, 14), 26) -- free view and way in
end

----------------------------------------------------------------------
-- Dinosaurs
----------------------------------------------------------------------
-- long-neck; you can walk under its belly
local function longneck(ctx, cf: CFrame)
	local b = Kit.new("Longneck", cf)
	local skin, belly, spot = rgb(92, 150, 190), rgb(196, 216, 210), rgb(60, 108, 156)
	b.add("Ellipsoid", { 24, 22, 40 }, { 0, 27, 0 }, skin, nil, SOLID)
	b.add("Ellipsoid", { 20, 14, 34 }, { 0, 22.6, 0 }, belly)
	for _, sx in { -1, 1 } do
		for _, z in { -12, 12 } do
			b.bar({ sx * 7.5, 24, z }, { sx * 8.5, 0, z }, 7, skin, nil, SOLID)
			b.add("Cyl", { 8.4, 2 }, { sx * 8.5, 1, z }, spot, nil, SOLID)
		end
		for i, p in { { 34, -10 }, { 30, 0 }, { 35, 9 }, { 28, -14 } } do
			b.add("Ellipsoid", { 1.6, 5 - i % 2, 5 }, { sx * (11.2 - math.abs(p[1] - 29) * 0.4), p[1], p[2] }, spot)
		end
	end
	local neck = { { 0, 31, -16 }, { 0, 42, -26 }, { 0, 55, -32 }, { 0, 67, -34 }, { 0, 76, -38 } }
	for i = 1, #neck - 1 do
		b.bar(neck[i], neck[i + 1], 11 - i * 1.5, skin)
		b.add("Ball", { 10.4 - i * 1.5 }, neck[i + 1], skin)
		b.add("Ball", { 2.6 }, { 0, neck[i + 1][2] + 1, neck[i + 1][3] + 4.4 - i * 0.5 }, spot)
	end
	b.add("Ellipsoid", { 7, 6, 11 }, { 0, 77, -42 }, skin)
	b.add("Ellipsoid", { 6, 3, 7 }, { 0, 75.4, -45 }, belly)
	for _, sx in { -1, 1 } do
		b.add("Ball", { 1.8 }, { sx * 3, 78.6, -42.6 }, DARK)
		b.add("Ball", { 0.7 }, { sx * 3.6, 79, -43.2 }, WHITE, M.Neon)
	end
	b.add("Block", { 9, 0.4, 3 }, { 0, 74.6, -48.6 }, LEAF[3], M.Grass, { r = { 0, 20, 8 } }) -- lunch
	local tail = { { 0, 27, 17 }, { 1, 22, 29 }, { 4, 15, 40 }, { 9, 8, 49 }, { 16, 3, 56 } }
	for i = 1, #tail - 1 do
		b.bar(tail[i], tail[i + 1], 11.5 - i * 2.3, skin)
		b.add("Ball", { 11.5 - i * 2.3 }, tail[i + 1], skin)
	end
	Kit.place(ctx, b, 34)
	ctx.Block((cf * CFrame.new(0, 0, 42)).Position, 18)
end

local function triceratops(ctx, cf: CFrame, scale: number, skin: Color3)
	local b = Kit.new("Triceratops", cf, scale)
	local dark = skin:Lerp(DARK, 0.3)
	b.add("Ellipsoid", { 18, 16, 28 }, { 0, 12, 2 }, skin, nil, SOLID)
	b.add("Ellipsoid", { 15, 9, 24 }, { 0, 8.4, 2 }, skin:Lerp(WHITE, 0.4))
	for _, s in { -1, 1 } do
		for _, z in { -6, 10 } do
			b.bar({ s * 6, 10, z }, { s * 6.6, 0, z }, 5.4, skin, nil, SOLID)
			b.add("Cyl", { 6.4, 1.4 }, { s * 6.6, 0.7, z }, dark)
		end
	end
	-- frill, head, horns
	b.add("Cyl", { 21, 2 }, { 0, 17, -12.4 }, skin, nil, { r = { 72, 0, 0 }, solid = true })
	b.add("Cyl", { 17, 2.4 }, { 0, 17, -12.8 }, AMBER, nil, { r = { 72, 0, 0 } })
	for i = 0, 8 do
		local a = math.rad(-10 + i * 25)
		b.add("Ball", { 3 }, { math.cos(a) * 10.6, 17 + math.sin(a) * 10, -12 + math.sin(a) * 3.2 }, BONE)
	end
	b.add("Ellipsoid", { 11, 10, 15 }, { 0, 13, -18 }, skin, nil, SOLID)
	b.add("Wedge", { 5, 5, 6 }, { 0, 10.6, -26 }, dark)
	b.bar({ 0, 15, -24 }, { 0, 19.4, -26.4 }, 2.2, BONE)
	for _, s in { -1, 1 } do
		b.bar({ s * 3.4, 17, -18 }, { s * 4.8, 22, -25 }, 2.4, BONE)
		b.bar({ s * 4.8, 22, -25 }, { s * 5, 24.6, -31 }, 1.4, BONE)
		b.add("Ball", { 2 }, { s * 4.9, 14.6, -20.6 }, DARK)
		b.add("Ball", { 0.8 }, { s * 5.6, 15, -21.2 }, WHITE, M.Neon)
	end
	b.bar({ 0, 12, 14 }, { 0, 6, 25 }, 6, skin)
	b.bar({ 0, 6, 25 }, { 3, 2.6, 33 }, 3, skin)
	Kit.place(ctx, b, 26 * scale)
end

local function stegosaurus(ctx, cf: CFrame)
	local b = Kit.new("Stegosaurus", cf)
	local skin = rgb(216, 126, 60)
	b.add("Ellipsoid", { 15, 17, 32 }, { 0, 13, 0 }, skin, nil, SOLID)
	b.add("Ellipsoid", { 12, 9, 26 }, { 0, 9, 0 }, rgb(244, 206, 140))
	for i = 0, 7 do
		local k = 1 - math.abs(i - 3.4) / 5
		b.add("Block", { 1.4, 9 * k + 1.5, 9 * k + 1.5 }, { if i % 2 == 0 then 1.6 else -1.6, 18.6 + k * 4.4, -15 + i * 4.8 }, if i % 2 == 0 then rgb(80, 180, 150) else LIME, nil, { r = { 45, 0, 0 } })
	end
	for _, s in { -1, 1 } do
		b.bar({ s * 5, 10, -9 }, { s * 5.4, 0, -9.6 }, 4.4, skin, nil, SOLID)
		b.bar({ s * 5, 13, 9 }, { s * 5.6, 0, 9 }, 5.4, skin, nil, SOLID)
		b.add("Ball", { 1.4 }, { s * 2.6, 8.8, -25.6 }, DARK)
	end
	b.bar({ 0, 11, -13 }, { 0, 7.6, -22 }, 6, skin)
	b.add("Ellipsoid", { 5.6, 5, 9 }, { 0, 7.4, -25.4 }, skin)
	b.bar({ 0, 12, 14 }, { 0, 8, 26 }, 6, skin)
	b.bar({ 0, 8, 26 }, { 0, 7, 36 }, 3.6, skin)
	for _, s in { -1, 1 } do
		b.bar({ 0, 7, 33 }, { s * 5, 11, 36 }, 1.2, BONE)
		b.bar({ 0, 7, 36 }, { s * 4.6, 11, 40 }, 1.2, BONE)
	end
	Kit.place(ctx, b, 28)
end

local function pterodactyl(ctx, cf: CFrame, skin: Color3)
	local b = Kit.new("Pterodactyl", cf)
	b.add("Ellipsoid", { 5, 4.6, 13 }, { 0, 0, 0 }, skin)
	b.bar({ 0, 0.6, -5 }, { 0, 3, -10 }, 2.2, skin)
	b.add("Ellipsoid", { 3, 3.2, 5 }, { 0, 3.4, -11.6 }, skin)
	b.add("Wedge", { 1.4, 1.8, 7 }, { 0, 2.8, -17 }, AMBER)
	b.add("Wedge", { 1, 2.4, 6 }, { 0, 5.2, -8.4 }, RED, nil, { r = { 0, 180, 0 } })
	for _, s in { -1, 1 } do
		b.add("Block", { 14, 0.6, 9 }, { s * 8, 1.8, 0 }, skin:Lerp(WHITE, 0.2), nil, { r = { 0, 0, s * 14 } })
		b.add("Wedge", { 0.6, 14, 8 }, { s * 21, 1.8, 0.6 }, skin, nil, { r = { 0, 0, s * 82 } })
		b.add("Ball", { 0.9 }, { s * 1.4, 4, -13 }, DARK)
		b.bar({ s * 1.2, -1.4, 5 }, { s * 1.6, -2.4, 9 }, 0.7, AMBER)
	end
	b.Model.Parent = ctx.Folder -- in the air, nothing to block
end

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
local function canopy(b, x: number, y: number, z: number, d: number, tint: number)
	b.add("Ellipsoid", { d, d * 0.42, d }, { x, y, z }, LEAF[tint], M.Grass)
	b.add("Ellipsoid", { d * 0.66, d * 0.36, d * 0.66 }, { x + d * 0.1, y + d * 0.2, z - d * 0.08 }, LEAF[tint % 4 + 1], M.Grass)
end

-- step pyramid with a waterfall down its front into a pool
local function temple(ctx, cf: CFrame)
	local b = Kit.new("WaterfallTemple", cf)
	local y = 0
	for i = 0, 4 do
		local w = 56 - i * 9.5
		b.add("Block", { w, 7, w * 0.8 }, { 0, y + 3.5, 8 }, if i % 2 == 0 then STONE else STONE_DARK, M.Slate, SOLID)
		b.add("Block", { w + 0.8, 0.9, w * 0.8 + 0.8 }, { 0, y + 6.8, 8 }, MOSS, M.Grass)
		for _, s in { -1, 1 } do
			b.add("Block", { 1.2, 4 + i % 2 * 3, 0.6 }, { s * (w / 2 - 4), y + 5, 8 - w * 0.4 - 0.5 }, LEAF[i % 4 + 1], M.Grass)
		end
		y += 7
	end
	b.add("Block", { 15, 11, 12 }, { 0, y + 5.5, 8 }, STONE, M.Slate, SOLID)
	b.add("Block", { 19, 2.4, 16 }, { 0, y + 12, 8 }, STONE_DARK, M.Slate)
	b.add("Block", { 6, 7, 0.6 }, { 0, y + 4, 1.8 }, DARK)
	local gem = b.add("Block", { 5, 5, 5 }, { 0, y + 19, 8 }, LIME, M.Neon, { r = { 45, 0, 35 }, light = 40 })
	gem.Name = "TempleGem"
	-- water runs down the steps
	for i = 0, 4 do
		local w = 56 - i * 9.5
		b.add("Block", { 9, 7.4, 0.7 }, { 0, i * 7 + 3.6, 8 - w * 0.4 - 0.4 }, WATER, M.Glass, { t = 0.25 })
		b.add("Block", { 9, 0.5, 4.4 }, { 0, i * 7 + 7.4, 8 - w * 0.4 + 1.8 }, CYAN, M.Neon, { t = 0.35 })
	end
	b.add("Cyl", { 34, 0.7 }, { 0, 0.3, -22 }, STONE_DARK, M.Slate)
	b.add("Cyl", { 30, 0.4 }, { 0, 0.6, -22 }, WATER, M.Glass, { t = 0.2 })
	local foam = b.add("Block", { 11, 1, 3 }, { 0, 0.9, -15.6 }, WHITE, M.Neon, { t = 0.3 })
	Kit.smoke(foam, rgb(225, 245, 255), 7, 4)
	for _, s in { -1, 1 } do -- stone dino heads guard the pool
		b.add("Block", { 7, 9, 8 }, { s * 21, 4.5, -22 }, STONE, M.Slate, SOLID)
		b.add("Block", { 6, 5, 9 }, { s * 21, 11, -24 }, STONE, M.Slate, SOLID)
		b.add("Block", { 5, 2, 7 }, { s * 21, 8.4, -26 }, STONE_DARK, M.Slate)
		for _, e in { -1, 1 } do
			b.add("Ball", { 1.7 }, { s * 21 + e * 2.7, 12.4, -26 }, LIME, M.Neon)
		end
	end
	Kit.place(ctx, b, 42)
end

-- three giant trees with huts and rope bridges
local function treeVillage(ctx, cf: CFrame)
	local b = Kit.new("TreeVillage", cf)
	local trees = { { -22, 14, 20 }, { 20, 16, 25 }, { 0, -20, 22 } }
	for i, t in trees do
		local x, z, h = t[1], t[2], t[3]
		b.add("Cyl", { 8, h + 24 }, { x, (h + 24) / 2, z }, BARK, M.Wood, SOLID)
		for k = 0, 4 do
			local a = math.rad(k * 72 + i * 20)
			b.bar({ x + math.cos(a) * 3, 5, z + math.sin(a) * 3 }, { x + math.cos(a) * 8, -0.6, z + math.sin(a) * 8 }, 2.6, BARK_DARK, M.Wood)
		end
		b.add("Cyl", { 22, 1.2 }, { x, h, z }, WOOD, M.WoodPlanks, SOLID)
		for k = 0, 9 do
			local a = math.rad(k * 36)
			b.add("Block", { 0.6, 3.4, 0.6 }, { x + math.cos(a) * 10.4, h + 2, z + math.sin(a) * 10.4 }, BARK_DARK, M.Wood)
		end
		b.add("Cyl", { 14, 8 }, { x, h + 4.6, z }, WOOD:Lerp(BARK, 0.4), M.WoodPlanks)
		b.add("Cyl", { 18, 1.6 }, { x, h + 9, z }, rgb(196, 162, 84), M.Grass)
		b.add("Cyl", { 12, 2 }, { x, h + 10.6, z }, rgb(178, 142, 70), M.Grass)
		b.add("Block", { 3.4, 5.4, 0.6 }, { x, h + 3.4, z - 7 }, DARK)
		b.add("Ball", { 1.8 }, { x + 3.6, h + 6, z - 7.4 }, AMBER, M.Neon)
		canopy(b, x, h + 26, z, 32, i)
	end
	for i = 1, 3 do
		local p, q = trees[i], trees[i % 3 + 1]
		local dx, dz = q[1] - p[1], q[2] - p[2]
		local len = math.sqrt(dx * dx + dz * dz)
		local ux, uz = dx / len, dz / len
		for k = 0, 6 do
			local d = 11 + (len - 22) * k / 6
			local y = p[3] + (q[3] - p[3]) * k / 6 - math.sin(k / 6 * math.pi) * 1.6
			b.add("Block", { 5, 0.5, (len - 22) / 6 * 0.8 }, { p[1] + ux * d, y + 0.4, p[2] + uz * d }, if k % 2 == 0 then WOOD else BARK, M.WoodPlanks, { r = { 0, math.deg(math.atan2(ux, uz)), 0 } })
		end
	end
	-- camp below
	b.add("Cyl", { 9, 0.6 }, { 0, 0.3, 4 }, STONE_DARK, M.Slate)
	local fire = b.add("Ball", { 2.4 }, { 0, 1.4, 4 }, AMBER, M.Neon, { light = 24 })
	local flame = Instance.new("Fire")
	flame.Size, flame.Heat = 5, 8
	flame.Parent = fire
	Kit.place(ctx, b, 42)
end

-- researchers' camp: tent, jeep, cage, crates
local function camp(ctx, cf: CFrame)
	local b = Kit.new("DinoCamp", cf)
	local canvas = rgb(212, 190, 140)
	for _, s in { -1, 1 } do
		b.add("Block", { 20, 0.7, 13 }, { -13, 6.2, 9 + s * 4.6 }, canvas, M.Fabric, { r = { s * 48, 0, 0 }, solid = true })
		b.bar({ -13 + s * 10, 0, 9 }, { -13 + s * 10, 10.6, 9 }, 0.8, BARK, M.Wood, SOLID)
	end
	b.add("Block", { 14, 1.4, 5 }, { -13, 1.2, 9 }, rgb(70, 120, 90), M.Fabric)
	-- jeep
	local j = Kit.new("Jeep", cf * CFrame.new(16, 0, 8) * CFrame.Angles(0, math.rad(35), 0))
	j.add("Block", { 8, 3, 17 }, { 0, 3.6, 0 }, RED, M.Metal, SOLID)
	j.add("Block", { 7.6, 1.6, 5 }, { 0, 5.8, -5.6 }, WHITE, M.Metal)
	j.add("Block", { 7.4, 3.4, 0.5 }, { 0, 7, -2.6 }, CYAN, M.Glass, { t = 0.4, r = { 14, 0, 0 } })
	j.add("Block", { 7.6, 0.6, 10 }, { 0, 10, 3 }, DARK, M.Metal)
	for _, s in { -1, 1 } do
		for _, z in { -5.6, 5.6 } do
			j.add("Cyl", { 4.6, 1.8 }, { s * 4.2, 2.3, z }, DARK, nil, { r = { 0, 0, 90 } })
		end
		j.bar({ s * 3.5, 5, 7.4 }, { s * 3.5, 10, 7.4 }, 0.5, DARK, M.Metal)
		j.bar({ s * 3.5, 5, -2 }, { s * 3.5, 10, -1.6 }, 0.5, DARK, M.Metal)
		j.add("Ball", { 1.5 }, { s * 2.8, 4.2, -8.6 }, rgb(255, 240, 170), M.Neon)
		j.add("Wedge", { 1, 3, 1.4 }, { s * 1.4, 4.6, 8.8 }, DARK, nil, { r = { 180, 0, 0 } }) -- bite marks
	end
	j.Model.Parent = b.Model
	-- broken cage
	for i = 0, 9 do
		if i ~= 7 and i ~= 8 then
			local a = math.rad(i * 36)
			b.bar({ 10 + math.cos(a) * 7, 0, -17 + math.sin(a) * 7 }, { 10 + math.cos(a) * 7, 11, -17 + math.sin(a) * 7 }, 0.8, rgb(120, 128, 146), M.Metal, SOLID)
		end
	end
	b.add("Cyl", { 16, 1 }, { 10, 11.4, -17 }, rgb(90, 96, 112), M.Metal)
	b.add("Cyl", { 16, 0.5 }, { 10, 0.25, -17 }, rgb(90, 96, 112), M.DiamondPlate)
	local warn = b.add("Block", { 9, 3.4, 0.5 }, { 10, 7, -24.6 }, AMBER, M.Metal, { r = { 0, 0, 9 } })
	Kit.sign(warn, Enum.NormalId.Front, "DO NOT FEED", DARK)
	for i, p in { { -20, -8, 5 }, { -15, -11, 4 }, { -19, -13, 3.4 }, { -8, -20, 4 } } do
		b.add("Block", { p[3], p[3], p[3] }, { p[1], p[3] / 2, p[2] }, if i % 2 == 0 then WOOD else rgb(90, 130, 90), M.WoodPlanks, { r = { 0, i * 24, 0 }, solid = true })
	end
	b.bar({ -26, 0, -14 }, { -26, 20, -14 }, 0.8, rgb(120, 128, 146), M.Metal, SOLID) -- radio mast
	b.add("Cyl", { 5, 0.6 }, { -26, 19, -15 }, WHITE, M.Metal, { r = { 60, 0, 0 } })
	b.add("Ball", { 1.4 }, { -26, 20.6, -14 }, RED, M.Neon)
	Kit.place(ctx, b, 31)
end

-- dig site with a half buried skeleton
local function digSite(ctx, cf: CFrame)
	local b = Kit.new("FossilDig", cf)
	b.add("Cyl", { 56, 0.3 }, { 0, 0.15, 0 }, rgb(196, 160, 104), M.Sand)
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		b.add("Block", { 9.4, 2.4, 4 }, { math.cos(a) * 28, 0.9, math.sin(a) * 28 }, if i % 2 == 0 then rgb(170, 132, 84) else rgb(150, 112, 70), M.Ground, { r = { 0, -i * 22.5 + 90, 10 }, solid = i % 4 ~= 0 })
	end
	for i = 0, 7 do
		local z = -8 + i * 3.6
		local k = 1 - math.abs(i - 3) * 0.12
		b.add("Block", { 2.4, 2, 2.6 }, { 0, 1.4, z }, BONE)
		if i < 7 then
			for _, s in { -1, 1 } do
				b.bar({ s * 1, 2, z }, { s * 7 * k, 6 * k, z }, 1.1, BONE)
				b.bar({ s * 7 * k, 6 * k, z }, { s * 10 * k, -0.4, z }, 1, BONE)
			end
		end
	end
	b.add("Block", { 8, 5, 9 }, { 0, 2.4, -15 }, BONE, nil, SOLID)
	b.add("Wedge", { 7, 4, 7 }, { 0, 1.8, -22.6 }, BONE, nil, SOLID)
	for _, s in { -1, 1 } do
		b.add("Ball", { 2.4 }, { s * 3.2, 3.6, -16.6 }, DARK)
		b.bar({ s * 3, 5, -13 }, { s * 5.4, 9.6, -17 }, 1.3, BONE)
	end
	for _, p in { { -17, -10 }, { 17, 8 }, { -15, 14 } } do -- lamps on tripods
		for k = 0, 2 do
			local a = math.rad(k * 120)
			b.bar({ p[1] + math.cos(a) * 2, 0, p[2] + math.sin(a) * 2 }, { p[1], 8, p[2] }, 0.4, DARK, M.Metal)
		end
		b.add("Block", { 3.4, 2, 1 }, { p[1], 8.6, p[2] }, rgb(255, 240, 180), M.Neon)
	end
	b.add("Block", { 6, 3, 4 }, { 18, 1.6, -13 }, AMBER, M.Metal, { r = { 0, 30, 0 }, solid = true })
	Kit.place(ctx, b, 32)
end

local function pond(ctx, cf: CFrame)
	local b = Kit.new("LilyPond", cf)
	b.add("Cyl", { 66, 0.5 }, { 0, 0.15, 0 }, rgb(120, 96, 64), M.Ground)
	b.add("Cyl", { 58, 0.4 }, { 0, 0.32, 0 }, WATER, M.Glass, { t = 0.12, reflect = 0.1 })
	for i = 0, 8 do
		local a = i * 2.4
		local r = 6 + i * 2.3
		local x, z = math.cos(a) * r, math.sin(a) * r
		b.add("Cyl", { 5 + i % 3 * 1.6, 0.3 }, { x, 0.7, z }, LEAF[i % 4 + 1], M.Grass)
		if i % 2 == 0 then
			b.add("Ball", { 1.9 }, { x + 0.6, 1.4, z }, PINK)
			b.add("Ball", { 0.9 }, { x + 0.6, 2.2, z }, AMBER, M.Neon)
		end
	end
	for i = 0, 11 do
		local a = math.rad(i * 30 + 6)
		if i % 3 == 0 then
			b.add("Block", { 6, 4, 5 }, { math.cos(a) * 32, 1.2, math.sin(a) * 32 }, STONE, M.Slate, { r = { 8, i * 40, 6 }, solid = true })
		else
			for k = -1, 1 do
				b.bar({ math.cos(a + k * 0.05) * 31, 0, math.sin(a + k * 0.05) * 31 }, { math.cos(a + k * 0.07) * 32, 7 + k, math.sin(a + k * 0.07) * 32 }, 0.5, LEAF[1])
				b.add("Cyl", { 1, 2 }, { math.cos(a + k * 0.07) * 32, 7.4 + k, math.sin(a + k * 0.07) * 32 }, BARK_DARK)
			end
		end
	end
	-- a swimming plesiosaur says hi
	local s = rgb(70, 130, 150)
	b.add("Ellipsoid", { 10, 5, 16 }, { 4, 0.8, 4 }, s)
	b.bar({ 4, 2, -2 }, { 4, 9, -8 }, 3, s)
	b.bar({ 4, 9, -8 }, { 4, 15, -9 }, 2.4, s)
	b.add("Ellipsoid", { 3.4, 3, 6 }, { 4, 16, -11 }, s)
	for _, k in { -1, 1 } do
		b.add("Ball", { 0.9 }, { 4 + k * 1.4, 16.8, -12.4 }, DARK)
	end
	Kit.place(ctx, b, 37)
end

-- giant egg; a baby dino looks out
local function hatching(ctx, cf: CFrame)
	local b = Kit.new("HatchingEgg", cf)
	local shell, spot = rgb(250, 240, 214), rgb(90, 200, 150)
	b.add("Ellipsoid", { 19, 22, 19 }, { 0, 7, 0 }, shell, nil, SOLID)
	for i = 0, 8 do
		local a = math.rad(i * 40)
		b.add("Wedge", { 1, 5, 6 }, { math.cos(a) * 9, 15, math.sin(a) * 9 }, shell, nil, { r = { 0, -i * 40, 0 } })
		b.add("Ellipsoid", { 2.4, 4, 4 }, { math.cos(a + 0.3) * 8.7, 6 + i % 3 * 3.4, math.sin(a + 0.3) * 8.7 }, spot, nil, { r = { 0, -i * 40 - 17, 0 } })
	end
	b.add("Ellipsoid", { 12, 12, 12 }, { 0, 20, 0 }, LEAF[3])
	b.add("Ellipsoid", { 8, 5, 8 }, { 0, 18.4, -5 }, LEAF[3]:Lerp(WHITE, 0.35))
	b.add("Ellipsoid", { 12, 4, 12 }, { 0, 26, 0.6 }, shell, nil, { r = { 8, 0, 12 } })
	for _, s in { -1, 1 } do
		b.add("Ball", { 3.6 }, { s * 3.2, 21.6, -4.6 }, WHITE)
		b.add("Ball", { 2.2 }, { s * 3.2, 21.6, -5.8 }, DARK)
		b.add("Ball", { 0.8 }, { s * 3.2 + 0.5, 22.3, -6.8 }, WHITE, M.Neon)
	end
	b.add("Cyl", { 26, 2.4 }, { 0, 1, 0 }, rgb(176, 138, 80), M.Grass, SOLID)
	Kit.place(ctx, b, 17)
end

-- amber boulder with a mosquito in it
local function amber(ctx, cf: CFrame)
	local b = Kit.new("AmberFossil", cf)
	b.add("Cyl", { 20, 2.4 }, { 0, 1.2, 0 }, STONE_DARK, M.Slate, SOLID)
	b.add("Ellipsoid", { 15, 22, 13 }, { 0, 13, 0 }, AMBER, M.Glass, { t = 0.35, solid = true })
	b.add("Ellipsoid", { 1.8, 7, 1.8 }, { 0, 12, 0 }, DARK, nil, { r = { 0, 0, 14 } })
	b.add("Ball", { 2.4 }, { -1, 16.4, 0 }, DARK)
	b.bar({ -1, 16.6, 0 }, { -3, 19.4, 0 }, 0.3, DARK)
	for _, s in { -1, 1 } do
		b.add("Ellipsoid", { 5, 1.6, 0.3 }, { s * 3, 14.6, 0.4 }, WHITE, M.Glass, { t = 0.4, r = { 0, 0, s * 28 } })
		for k = 0, 2 do
			b.bar({ 0, 12.6 - k * 1.4, 0 }, { s * 3.6, 9.6 - k * 1.6, 0 }, 0.25, DARK)
		end
	end
	b.add("Cyl", { 17, 0.6 }, { 0, 2.6, 0 }, AMBER, M.Neon, { light = 34 })
	Kit.place(ctx, b, 14)
end

local function flytraps(ctx, cf: CFrame)
	local b = Kit.new("SnapperPlants", cf)
	for i, p in { { -9, 3, 1 }, { 8, 7, 1.25 }, { 1, -9, 0.85 }, { -5, 14, 0.7 }, { 14, -6, 0.75 } } do
		local k = p[3]
		local y = 14 * k
		b.bar({ p[1], 0, p[2] }, { p[1] + 1.5, y * 0.6, p[2] + 1.5 }, 2 * k, LEAF[2], nil, SOLID)
		b.bar({ p[1] + 1.5, y * 0.6, p[2] + 1.5 }, { p[1], y, p[2] - 1 }, 1.8 * k, LEAF[2])
		b.add("Ellipsoid", { 11 * k, 4 * k, 11 * k }, { p[1], y, p[2] - 3 * k }, LEAF[3], nil, { r = { 16, 0, 0 } })
		b.add("Ellipsoid", { 9.6 * k, 1.4 * k, 9.6 * k }, { p[1], y + 1.5 * k, p[2] - 3.4 * k }, PINK, nil, { r = { 16, 0, 0 } })
		b.add("Ellipsoid", { 11 * k, 4 * k, 11 * k }, { p[1], y + 7 * k, p[2] - 1 * k }, LEAF[3], nil, { r = { -26, 0, 0 } })
		for t = -2, 2 do
			b.add("Wedge", { 0.8 * k, 2.4 * k, 0.8 * k }, { p[1] + t * 1.9 * k, y + 2.4 * k, p[2] - (8 - math.abs(t) * 0.9) * k }, WHITE)
		end
		for a = 0, 3 do
			b.add("Ellipsoid", { 3 * k, 0.6, 8 * k }, { p[1] + math.sin(a * 1.57 + i) * 4 * k, 0.6, p[2] + math.cos(a * 1.57 + i) * 4 * k }, LEAF[1], M.Grass, { r = { 10, math.deg(a * 1.57 + i), 0 } })
		end
	end
	Kit.place(ctx, b, 22)
end

-- bone arch over the avenue
local function gate(ctx, cf: CFrame)
	local b = Kit.new("JungleGate", cf)
	for _, s in { -1, 1 } do
		b.add("Block", { 9, 6, 9 }, { s * 27, 3, 0 }, STONE_DARK, M.Slate, SOLID)
		b.bar({ s * 27, 4, 0 }, { s * 29, 20, 0 }, 5, BONE, nil, SOLID)
		b.bar({ s * 29, 19, 0 }, { s * 22, 34, 0 }, 4, BONE)
		b.bar({ s * 22, 33.4, 0 }, { s * 8, 42, 0 }, 3, BONE)
		local bowl = b.add("Cyl", { 4, 1.6 }, { s * 27, 7, -6 }, DARK, M.Metal, { light = 24 })
		local fire = Instance.new("Fire")
		fire.Size, fire.Heat = 5, 7
		fire.Parent = bowl
	end
	local sign = b.add("Block", { 42, 9, 1.6 }, { 0, 30, 0 }, BARK_DARK, M.WoodPlanks)
	Kit.sign(sign, Enum.NormalId.Front, "🦖 DINO JUNGLE", LIME)
	Kit.sign(sign, Enum.NormalId.Back, "🦖 DINO JUNGLE", AMBER)
	for i = -2, 2 do
		b.add("Block", { 1, 5 + i % 2 * 3, 0.6 }, { i * 9 + 2, 23, 0 }, LEAF[(i + 2) % 4 + 1], M.Grass)
	end
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 28, 0, 0)).Position, 8)
	end
end

function DinoJungleDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 51201, DinoJungleDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	den(ctx)
	gate(ctx, at(0, 196, 180))
	temple(ctx, at(-262, 165, -25))
	longneck(ctx, at(262, 158, 150))
	camp(ctx, at(116, 158, 20))
	hatching(ctx, at(-92, 122, 200))
	flytraps(ctx, at(-130, 205, 170))
	triceratops(ctx, at(-270, -10, 160), 1.15, rgb(196, 110, 90))
	triceratops(ctx, at(-222, -58, 215), 0.6, rgb(222, 150, 110))
	pond(ctx, at(-250, -165))
	treeVillage(ctx, at(255, -40, 10))
	digSite(ctx, at(172, -200, 20))
	stegosaurus(ctx, at(290, -165, 60))
	amber(ctx, at(150, 12))
	amber(ctx, at(-142, -4))
	flytraps(ctx, at(-140, -205, 30))
	pterodactyl(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(-120, 86, 60)) * CFrame.Angles(0, 0.7, 0.18), rgb(210, 110, 70))
	pterodactyl(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(180, 104, -80)) * CFrame.Angles(0, 2.6, -0.2), rgb(120, 100, 190))
	pterodactyl(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(40, 96, 240)) * CFrame.Angles(0, 4.2, 0.1), rgb(70, 160, 150))
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function DinoJungleDecor.Build(hooks)
	local ctx = Kit.context(hooks, 51202, DinoJungleDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function jungleTree(cf: CFrame, i: number)
		local b = Kit.new("JungleTree", cf, n(0.9, 1.5))
		b.bar({ 0, -0.5, 0 }, { 1, 18, 0 }, 2.6, BARK, M.Wood, SOLID)
		b.bar({ 1, 14, 0 }, { 6, 19, 2 }, 1.3, BARK, M.Wood)
		canopy(b, 0, 20, 0, 17, i % 4 + 1)
		b.add("Ellipsoid", { 9, 4, 9 }, { 6.4, 20, 2 }, LEAF[(i + 1) % 4 + 1], M.Grass)
		b.add("Block", { 0.4, 8, 0.4 }, { -5, 15, 2 }, LEAF[1], M.Grass)
		return b
	end

	-- wall of trees along the edge
	Kit.along(ctx, Kit.rim(ctx, 40), 8, 8, function(cf, i)
		if i % 3 == 0 then
			local b = Kit.new("RimRock", cf)
			local h = n(9, 20)
			b.add("Block", { n(11, 15), h, n(10, 13) }, { 0, h / 2 - 1, 0 }, if i % 2 == 0 then STONE else STONE_DARK, M.Slate, SOLID)
			b.add("Block", { 13, 1.4, 11 }, { 0, h - 0.8, 0 }, MOSS, M.Grass)
			return b
		end
		return jungleTree(cf, i)
	end)
	scatter(ctx, { count = 26, per = { 2, 3 }, spread = 20, margin = 7, solid = true, block = 6, breakable = true }, jungleTree)
	scatter(ctx, { count = 18, per = { 1, 3 }, spread = 13, margin = 5, block = 4, breakable = true }, function(cf)
		local b = Kit.new("JunglePalm", cf, n(0.9, 1.4))
		b.bar({ 0, -0.5, 0 }, { 1.6, 8, 0 }, 1.5, WOOD, M.Wood, SOLID)
		b.bar({ 1.6, 7.6, 0 }, { 2.4, 15, 0 }, 1.2, WOOD, M.Wood)
		for k = 0, 4 do
			local a = math.rad(k * 72)
			b.add("Block", { 2, 0.4, 9 }, { 2.4 + math.sin(a) * 4, 14.6, math.cos(a) * 4 }, LEAF[k % 2 + 2], M.Grass, { r = { 20, k * 72, 0 } })
		end
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 2 }, spread = 14, margin = 6, solid = true, block = 6 }, function(cf, i)
		local b = Kit.new("MossyRock", cf, n(0.8, 1.6))
		b.add("Block", { 8, 6, 7 }, { 0, 2, 0 }, if i % 2 == 0 then STONE else STONE_DARK, M.Slate, { r = { 8, 0, 7 }, solid = true })
		b.add("Block", { 7, 1.2, 6 }, { -0.3, 5, 0 }, MOSS, M.Grass, { r = { 8, 0, 7 } })
		b.add("Block", { 4, 3, 4 }, { 5, 1, -2 }, STONE, M.Slate, { r = { 12, 50, 10 } })
		return b
	end)
	scatter(ctx, { count = 10, margin = 5, block = 4 }, function(cf, i)
		local b = Kit.new("GlowShrooms", cf, n(0.9, 1.7))
		local col = if i % 3 == 0 then PINK elseif i % 3 == 1 then CYAN else LIME
		for _, p in { { 0, 0, 1 }, { 3, 1.4, 0.6 }, { -2.4, 2, 0.7 } } do
			b.bar({ p[1], 0, p[2] }, { p[1], 5 * p[3], p[2] }, 1.2 * p[3], WHITE)
			b.add("Ellipsoid", { 6 * p[3], 3.4 * p[3], 6 * p[3] }, { p[1], 5.4 * p[3], p[2] }, col, M.Neon)
		end
		return b
	end)
	scatter(ctx, { count = 9, margin = 4, block = 3, breakable = true }, function(cf)
		local b = Kit.new("TikiTorch", cf)
		b.add("Block", { 2.4, 5, 2.2 }, { 0, 2.5, 0 }, WOOD, M.Wood, SOLID)
		b.add("Block", { 2.2, 0.8, 0.3 }, { 0, 1.6, -1.2 }, DARK)
		for _, s in { -1, 1 } do
			b.add("Block", { 0.7, 0.9, 0.3 }, { s * 0.6, 3.4, -1.2 }, AMBER, M.Neon)
		end
		b.add("Cyl", { 2.8, 0.8 }, { 0, 5.4, 0 }, BARK_DARK, M.Wood)
		b.add("Ellipsoid", { 1.8, 3, 1.8 }, { 0, 7, 0 }, AMBER, M.Neon)
		return b
	end)
	scatter(ctx, { count = 12, per = { 1, 3 }, spread = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("WildEgg", cf, n(0.8, 1.6))
		local col = if i % 3 == 0 then rgb(150, 210, 255) elseif i % 3 == 1 then rgb(255, 214, 150) else rgb(190, 240, 170)
		b.add("Ellipsoid", { 3, 4, 3 }, { 0, 1.7, 0 }, col, nil, { r = { 0, 0, 8 }, solid = true })
		b.add("Ball", { 0.9 }, { 1.1, 2.4, -0.7 }, col:Lerp(DARK, 0.35))
		b.add("Ball", { 0.8 }, { -0.8, 1.6, -1.1 }, col:Lerp(DARK, 0.35))
		return b
	end)
	scatter(ctx, { count = 10, margin = 5, block = 4, breakable = true }, function(cf)
		local b = Kit.new("FallenLog", cf, n(0.8, 1.3))
		b.add("Cyl", { 3, 13 }, { 0, 1.3, 0 }, BARK, M.Wood, { r = { 0, 0, 90 }, solid = true })
		b.add("Cyl", { 2.4, 13.2 }, { 0, 1.3, 0 }, WOOD, M.Wood, { r = { 0, 0, 90 } })
		b.add("Block", { 7, 0.6, 2.4 }, { 1, 2.8, 0 }, MOSS, M.Grass)
		return b
	end)
	local signs = { "NO RUNNING", "T-REX >", "DINO NAP", "BEWARE EGGS", "< EXIT" }
	scatter(ctx, { count = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("ParkSign", cf)
		b.add("Block", { 0.8, 7, 0.8 }, { 0, 3.5, 0 }, BARK_DARK, M.Wood, SOLID)
		Kit.sign(b.add("Block", { 7.6, 3, 0.5 }, { 0, 6.8, -0.5 }, if i % 2 == 0 then AMBER else WOOD, M.WoodPlanks, { r = { 0, 0, 4 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], DARK)
		return b
	end)
	scatter(ctx, { count = 44, per = { 2, 4 }, spread = 9, margin = 2.5 }, function(cf, i)
		local b = Kit.new("Fern", cf, n(0.8, 1.6))
		for k = 0, 3 do
			b.add("Wedge", { 1.6, 0.4, 4 }, { math.sin(k * 1.57) * 1.8, 1.2, math.cos(k * 1.57) * 1.8 }, LEAF[(i + k) % 4 + 1], M.Grass, { r = { -28, k * 90, 0 } })
		end
		return b
	end)
	scatter(ctx, { count = 26, per = { 1, 3 }, spread = 7, margin = 3 }, function(cf, i)
		local b = Kit.new("JungleBush", cf, n(0.8, 1.5))
		b.add("Ellipsoid", { 5, 3.6, 4.6 }, { 0, 1.2, 0 }, LEAF[i % 4 + 1], M.Grass)
		b.add("Ball", { 1 }, { 1.4, 2.6, -1 }, if i % 2 == 0 then PINK else AMBER, M.Neon)
		return b
	end)
	-- ground details: dino footprints, soft hills, grass
	scatter(ctx, { count = 24, per = { 2, 4 }, spread = 16, margin = 5 }, function(cf)
		local b = Kit.new("Footprint", cf, n(0.8, 1.2))
		local mud = rgb(104, 82, 52)
		b.add("Cyl", { 5, 0.12 }, { 0, 0.08, 0 }, mud, M.Ground)
		for k = -1, 1 do
			b.add("Block", { 1.5, 0.12, 4 }, { k * 1.9, 0.08, -3.4 + math.abs(k) * 0.6 }, mud, M.Ground, { r = { 0, -k * 20, 0 } })
		end
		return b
	end)
	scatter(ctx, { count = 42, margin = 15 }, function(cf, i)
		local b = Kit.new("Hummock", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 3.6), n(12, 20) }, { 0, 0, 0 }, if i % 2 == 0 then rgb(100, 176, 72) else rgb(70, 142, 60), M.Grass)
		return b
	end)
	scatter(ctx, { count = 34, per = { 2, 4 }, spread = 8, margin = 2 }, function(cf, i)
		local b = Kit.new("TallGrass", cf, n(0.8, 1.5))
		b.add("Wedge", { 0.3, 3, 1.6 }, { 0, 1.5, 0 }, LEAF[i % 4 + 1], M.Grass, { r = { 6, 0, 6 } })
		b.add("Wedge", { 0.3, 2.4, 1.4 }, { 0.6, 1.2, 0.4 }, LEAF[(i + 1) % 4 + 1], M.Grass, { r = { -4, 80, -8 } })
		return b
	end)
end

return DinoJungleDecor
