-- UnderburnDecor: everything that stands on The Underburn island. Reserve() builds the bomb run (forge, path with
-- fire jets, vault; geometry in Shared/BombRunPlan, played by BombRunService + UI/BombRun) and the hand-placed
-- landmarks, Build() scatters the small props on whatever ground is left.
-- Offsets are studs from the island centre; the bridge comes from -Z. Roads: avenue x = 0 / z < -60,
-- cross road z = -60, loop |x| = 365 / |z| = 265.
-- The game uses the parts BombForge, BombBoard, VaultBoard, FirePlate_<row>_<slot> and the model VaultDoor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.BombRunPlan)

local UnderburnDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local ROCK = rgb(74, 38, 58)
local ROCK_DARK = rgb(48, 26, 44)
local ROCK_LIGHT = rgb(120, 58, 78)
local OBSIDIAN = rgb(34, 22, 44)
local LAVA = rgb(255, 104, 24)
local HOT = rgb(255, 190, 60)
local MAGMA = rgb(255, 44, 84)
local CRYSTAL = rgb(255, 80, 190)
local GOLD = rgb(255, 200, 60)
local STEEL = rgb(96, 94, 110)
local STEEL_DARK = rgb(58, 56, 70)
local IMP = rgb(226, 58, 70)
local HORN = rgb(250, 226, 190)
local WHITE = rgb(252, 248, 244)
local BLACK = rgb(20, 16, 24)
local ASH = rgb(142, 122, 132)
local SOLID = { solid = true }

UnderburnDecor.Lanes = {}

-- pointed rock made of tapering blocks
local function spike(b, x: number, z: number, h: number, d: number, color: Color3, lean: number?)
	local l = lean or 0
	b.add("Cyl", { d, h * 0.4 }, { x, h * 0.2, z }, color, M.Basalt, { solid = true, r = { 0, 0, l } })
	b.add("Cyl", { d * 0.7, h * 0.34 }, { x - l * h * 0.006, h * 0.54, z }, color, M.Basalt, { r = { 0, 0, l }, solid = h > 20 })
	b.add("Cyl", { d * 0.38, h * 0.3 }, { x - l * h * 0.011, h * 0.84, z }, color, M.Basalt, { r = { 0, 0, l } })
end

local function flame(b, x: number, y: number, z: number, s: number)
	b.add("Ellipsoid", { 3 * s, 5.4 * s, 3 * s }, { x, y + 2 * s, z }, LAVA, M.Neon, { t = 0.15 })
	b.add("Ellipsoid", { 1.8 * s, 3.4 * s, 1.8 * s }, { x, y + 1.6 * s, z }, HOT, M.Neon)
end

local function torch(b, x: number, z: number, h: number, light: boolean?)
	b.add("Cyl", { 2, h }, { x, h / 2, z }, STEEL_DARK, M.Metal, SOLID)
	b.add("Cyl", { 5, 2 }, { x, h + 0.6, z }, STEEL, M.Metal)
	flame(b, x, h + 1.4, z, 1.2)
	if light then
		b.add("Ball", { 1 }, { x, h + 4, z }, HOT, M.Neon, { light = 34 })
	end
end

local function crystal(b, x: number, z: number, h: number, tilt: number, yaw: number, color: Color3)
	b.add("Block", { h * 0.24, h, h * 0.24 }, { x, h * 0.4, z }, color, M.Neon, { r = { tilt, yaw, tilt * 0.6 }, t = 0.12 })
end

-- cartoon bomb with a fuse
local function bomb(b, x: number, y: number, z: number, d: number, spark: boolean?)
	b.add("Ball", { d }, { x, y, z }, BLACK, nil, { reflect = 0.12 })
	b.add("Cyl", { d * 0.36, d * 0.22 }, { x, y + d * 0.52, z }, STEEL, M.Metal)
	b.bar({ x, y + d * 0.6, z }, { x + d * 0.22, y + d * 0.86, z }, d * 0.09, HORN)
	if spark then
		b.add("Ball", { d * 0.24 }, { x + d * 0.24, y + d * 0.9, z }, HOT, M.Neon)
	end
end

-- the locals: round, one horn, sunglasses, on holiday
local function imp(b, x: number, y: number, z: number, s: number, color: Color3)
	b.add("Ellipsoid", { 8 * s, 9 * s, 7.4 * s }, { x, y + 6 * s, z }, color, nil, if s >= 1 then SOLID else nil)
	b.bar({ x, y + 9.4 * s, z }, { x + 0.8 * s, y + 13.4 * s, z - 0.6 * s }, 1.7 * s, HORN)
	b.add("Block", { 7 * s, 2 * s, 1 * s }, { x, y + 7.6 * s, z - 3.4 * s }, BLACK, nil, { reflect = 0.25 })
	b.add("Ellipsoid", { 4 * s, 1.2 * s, 1 * s }, { x, y + 4.4 * s, z - 3.3 * s }, WHITE)
	for _, k in { -1, 1 } do
		b.add("Ellipsoid", { 2.4 * s, 2 * s, 3.4 * s }, { x + k * 2 * s, y + 1 * s, z - 0.6 * s }, color)
		b.bar({ x + k * 3.4 * s, y + 6 * s, z }, { x + k * 6 * s, y + 8.6 * s, z - 1 * s }, 1.4 * s, color)
	end
	b.bar({ x, y + 3 * s, z + 3 * s }, { x + 1.6 * s, y + 5 * s, z + 7 * s }, 0.7 * s, color)
	b.add("Wedge", { 0.6 * s, 2 * s, 2 * s }, { x + 1.6 * s, y + 5.6 * s, z + 7.4 * s }, color)
end

----------------------------------------------------------------------
-- The bomb run
----------------------------------------------------------------------
local function forge(ctx)
	local b = Kit.new("Forge", CFrame.new(ctx.Zone.Center + Plan.Forge))
	b.add("Cyl", { 34, 0.4 }, { 0, 0.2, 0 }, OBSIDIAN, M.Slate)
	b.add("Cyl", { 30, 0.3 }, { 0, 0.32, 0 }, LAVA, M.Neon)
	b.add("Cyl", { 27, 0.4 }, { 0, 0.36, 0 }, OBSIDIAN, M.Slate)
	-- the crate of bombs everybody takes from
	b.add("Block", { 12, 4, 9 }, { 0, 2, 0 }, STEEL_DARK, M.DiamondPlate, { solid = true, name = "BombForge" })
	b.add("Block", { 12.6, 0.8, 9.6 }, { 0, 4, 0 }, GOLD, M.Metal)
	for i, p in { { -3.4, -2 }, { 0.4, -2.2 }, { 3.8, -1.6 }, { -2, 1.8 }, { 2.2, 1.8 } } do
		bomb(b, p[1], 5.6, p[2], 3.6, i % 2 == 1)
	end
	bomb(b, 0, 9, 0, 4.2, true)
	-- ovens left and right
	for _, s in { -1, 1 } do
		b.add("Cyl", { 13, 14 }, { s * 26, 7, 3 }, ROCK_DARK, M.Basalt, SOLID)
		b.add("Cyl", { 9, 16 }, { s * 26, 20, 3 }, ROCK, M.Basalt, SOLID)
		b.add("Cyl", { 11, 2 }, { s * 26, 28, 3 }, STEEL_DARK, M.Metal)
		b.add("Ellipsoid", { 7, 8, 3 }, { s * 26, 6, -3 }, HOT, M.Neon, { light = 26 })
		b.add("Block", { 9, 1.4, 5 }, { s * 26, 1.6, -5 }, STEEL, M.Metal)
		flame(b, s * 26, 28.4, 3, 2)
		b.bar({ s * 20, 14, 3 }, { s * 26, 14, 3 }, 1.6, GOLD, M.Metal)
	end
	Kit.place(ctx, b, 34)

	-- the board over the start says what to do; text by BombRunService
	local s = Kit.new("BombBoardStand", CFrame.new(ctx.Zone.Center + Vector3.new(0, 0, Plan.PathFrom)))
	for _, k in { -1, 1 } do
		s.add("Cyl", { 5, 44 }, { k * (Plan.HalfWidth + 3), 22, 0 }, OBSIDIAN, M.Basalt, SOLID)
		s.add("Cyl", { 6, 1.6 }, { k * (Plan.HalfWidth + 3), 12, 0 }, MAGMA, M.Neon)
		flame(s, k * (Plan.HalfWidth + 3), 44, 0, 2)
	end
	s.add("Block", { Plan.HalfWidth * 2 + 6, 15, 1.6 }, { 0, 34, 0 }, STEEL_DARK, M.DiamondPlate)
	s.add("Block", { Plan.HalfWidth * 2 - 2, 12.4, 2.4 }, { 0, 34, 0 }, BLACK, nil, { name = "BombBoard" })
	s.Model.Parent = ctx.Folder
end

local function path(ctx)
	local b = Kit.new("BombPath", CFrame.new(ctx.Zone.Center))
	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- clients look the plates up once, so it must arrive whole
	local from, to, half = Plan.PathFrom, Plan.PathTo, Plan.HalfWidth
	local mid, len = (from + to) / 2, to - from
	b.add("Block", { half * 2, 0.3, len }, { 0, 0.15, mid }, rgb(62, 40, 56), M.Slate)
	for _, s in { -1, 1 } do
		b.add("Block", { 4, 5, len }, { s * (half + 2), 2.5, mid }, OBSIDIAN, M.Basalt, SOLID)
		b.add("Block", { 4.4, 0.7, len + 0.4 }, { s * (half + 2), 5.2, mid }, MAGMA, M.Neon)
		for z = from + 10, to - 6, 30 do
			b.add("Cyl", { 6, 10 }, { s * (half + 3), 5, z }, ROCK, M.Basalt, SOLID)
			b.add("Cyl", { 3.4, 5 }, { s * (half + 3), 12, z }, HORN, nil)
			b.add("Ball", { 3 }, { s * (half + 3), 15.4, z }, HOT, M.Neon)
		end
	end
	for row, z in Plan.Rows do
		b.add("Block", { half * 2, 0.5, Plan.RowDepth + 2 }, { 0, 0.3, z }, STEEL_DARK, M.DiamondPlate)
		for slot = 1, Plan.Slots do
			local x = (slot - 0.5) * Plan.SlotWidth - half
			local plate = b.add("Block", { Plan.SlotWidth - 1.4, 0.4, Plan.RowDepth }, { x, 0.5, z }, rgb(60, 220, 110), M.Neon, { name = ("FirePlate_%d_%d"):format(row, slot) })
			plate.CastShadow = false
			for k = -1, 1 do
				b.add("Cyl", { 3, 0.5 }, { x + k * 5.6, 0.75, z }, BLACK, M.Metal)
			end
		end
	end
	-- arrows on the ground
	for _, z in { 10, 40, 70, 100, 130 } do
		for _, s in { -1, 1 } do
			b.add("Block", { 9, 0.14, 2 }, { s * 2.7, 0.36, z }, GOLD, M.Neon, { r = { 0, s * 40, 0 } })
		end
	end
	b.Model.Parent = ctx.Folder
	for z = from, to, 20 do
		ctx.Block(ctx.Zone.Center + Vector3.new(0, 0, z), half + 9)
	end
end

local function vault(ctx)
	local cf = CFrame.new(ctx.Zone.Center + Plan.Vault)
	local b = Kit.new("Vault", cf)
	b.add("Cyl", { 74, 0.5 }, { 0, 0.25, -4 }, OBSIDIAN, M.Slate)
	b.add("Block", { 58, 40, 24 }, { 0, 20, 12 }, OBSIDIAN, M.Basalt, SOLID)
	b.add("Block", { 64, 5, 29 }, { 0, 41, 12 }, STEEL_DARK, M.DiamondPlate, SOLID)
	b.add("Block", { 64, 3, 29 }, { 0, 1.5, 12 }, STEEL_DARK, M.DiamondPlate, SOLID)
	for _, s in { -1, 1 } do
		b.add("Block", { 6, 38, 29 }, { s * 28, 20, 12 }, ROCK, M.Basalt, SOLID)
		for y = 0, 3 do
			b.add("Cyl", { 3, 1.6 }, { s * 28, 7 + y * 9, -3 }, GOLD, M.Metal, { r = { 90, 0, 0 } })
		end
		b.bar({ s * 24, 42, 6 }, { s * 33, 58, 2 }, 6, HORN)
		b.bar({ s * 33, 58, 2 }, { s * 29, 69, -2 }, 3.6, HORN)
		torch(b, s * 40, -8, 15, true)
	end
	-- treasure inside, seen when the door is open
	b.add("Cyl", { 30, 1 }, { 0, 19, -0.4 }, BLACK, nil, { r = { 90, 0, 0 } })
	b.add("Ellipsoid", { 25, 13, 3 }, { 0, 10.6, -0.4 }, GOLD, M.Foil)
	for i = 0, 7 do
		b.add("Ball", { 2.4 + i % 3 }, { -9 + i * 2.6, 14 + (i * 5) % 6, -1.4 }, if i % 3 == 0 then CRYSTAL elseif i % 3 == 1 then GOLD else rgb(90, 220, 255), M.Neon)
	end
	b.add("Block", { 54, 11.6, 2 }, { 0, 52, 4 }, STEEL_DARK, M.DiamondPlate)
	b.add("Block", { 50, 9.4, 2.8 }, { 0, 52, 4 }, BLACK, nil, { name = "VaultBoard" })
	Kit.place(ctx, b, 40)

	local d = Kit.new("VaultDoor", cf * CFrame.new(0, 19, -2.6))
	local hub = d.add("Cyl", { 33, 3 }, { 0, 0, 0 }, STEEL, M.Metal, { r = { 90, 0, 0 } })
	d.Model.PrimaryPart = hub
	d.add("Cyl", { 27, 3.6 }, { 0, 0, 0 }, STEEL_DARK, M.DiamondPlate, { r = { 90, 0, 0 } })
	d.add("Cyl", { 12, 4.6 }, { 0, 0, 0 }, GOLD, M.Metal, { r = { 90, 0, 0 } })
	for i = 0, 3 do
		d.add("Block", { 21, 1.6, 1.4 }, { 0, 0, -3 }, GOLD, M.Metal, { r = { 0, 0, i * 45 } })
	end
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22)
		d.add("Cyl", { 2.8, 4 }, { math.cos(a) * 15, math.sin(a) * 15, 0 }, GOLD, M.Metal, { r = { 90, 0, 0 } })
	end
	d.Model.Parent = ctx.Folder
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
-- three small volcanoes that spit fire all the time
local function boomers(ctx, cf: CFrame)
	local b = Kit.new("Boomers", cf)
	b.add("Cyl", { 74, 0.4 }, { 0, 0.2, 0 }, ROCK_DARK, M.Basalt)
	for i, p in { { -4, 10, 46, 38 }, { -22, -14, 27, 25 }, { 19, -13, 32, 28 } } do
		local x, z, h, d = p[1], p[2], p[3], p[4]
		for k = 0, 4 do
			b.add("Cyl", { d * (1 - k * 0.16), h / 5 + 0.2 }, { x, h * (k + 0.5) / 5, z }, if k % 2 == 0 then ROCK else ROCK_DARK, M.Basalt, SOLID)
		end
		b.add("Cyl", { d * 0.28, 0.8 }, { x, h + 0.2, z }, HOT, M.Neon)
		for k = 0, 2 do -- lava down the side
			local a = k * 2.1 + i
			b.bar({ x + math.cos(a) * d * 0.19, h + 0.4, z + math.sin(a) * d * 0.19 }, { x + math.cos(a) * d * 0.56, 0.6, z + math.sin(a) * d * 0.56 }, 2.4, if k == 1 then MAGMA else LAVA, M.Neon)
		end
		local mouth = b.add("Block", { d * 0.2, 0.6, d * 0.2 }, { x, h + 1, z }, HOT, M.Neon, { light = if i == 1 then 50 else nil })
		local e = Instance.new("ParticleEmitter") -- glowing lumps fly out and fall back
		e.Name = "Lumps"
		e.Rate = 7
		e.Lifetime = NumberRange.new(1.6, 2.4)
		e.Speed = NumberRange.new(34, 52)
		e.SpreadAngle = Vector2.new(20, 20)
		e.Acceleration = Vector3.new(0, -45, 0)
		e.LightEmission = 0.8
		e.Color = ColorSequence.new(HOT, LAVA)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = mouth
		Kit.smoke(mouth, rgb(80, 50, 66), 15, 3)
	end
	Kit.place(ctx, b, 39)
end

-- hot tub with a rubber duck, the residents relax
local function lavaSpa(ctx, cf: CFrame)
	local b = Kit.new("LavaSpa", cf)
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		b.add("Block", { 14, 5 + i % 2, 6 }, { math.cos(a) * 33, 2.4, math.sin(a) * 33 }, if i % 2 == 0 then ROCK else ROCK_LIGHT, M.Slate, { r = { 0, -i * 22.5 + 90, 0 }, solid = true })
	end
	b.add("Cyl", { 63, 3 }, { 0, 1.6, 0 }, LAVA, M.Neon)
	for i = 0, 8 do
		local a = i * 2.4
		b.add("Cyl", { 5 + i % 3 * 2, 3.3 }, { math.cos(a) * (6 + i * 2.6), 1.6, math.sin(a) * (6 + i * 2.6) }, if i % 2 == 0 then HOT else MAGMA, M.Neon)
	end
	-- duck
	local duck = rgb(255, 216, 60)
	b.add("Ellipsoid", { 18, 12, 23 }, { 4, 7, 4 }, duck)
	b.add("Ball", { 12 }, { 4, 17, -3 }, duck)
	b.add("Wedge", { 6, 2.4, 5 }, { 4, 16, -10.6 }, LAVA, nil, { r = { 0, 0, 0 } })
	b.add("Ellipsoid", { 9, 8, 6 }, { 4, 11, 16 }, duck, nil, { r = { 40, 0, 0 } })
	b.add("Block", { 10, 2.6, 1.4 }, { 4, 19, -8.4 }, BLACK, nil, { reflect = 0.25 })
	for _, s in { -1, 1 } do
		b.bar({ 4 + s * 3.6, 21.4, -3 }, { 4 + s * 6, 27, -4 }, 2, MAGMA)
	end
	imp(b, -17, 0, -8, 1, IMP)
	imp(b, 0, 0, -21, 0.8, rgb(190, 70, 200))
	imp(b, 21, 0, -9, 0.9, rgb(250, 130, 50))
	-- parasol and sign
	b.bar({ -30, 0, 18 }, { -28, 26, 16 }, 1.2, WHITE, nil, SOLID)
	b.add("Ellipsoid", { 24, 7, 24 }, { -28, 26, 16 }, MAGMA)
	b.add("Ellipsoid", { 13, 7.6, 13 }, { -28, 26.2, 16 }, WHITE)
	b.bar({ 26, 0, -31 }, { 26, 15, -31 }, 1.2, STEEL, M.Metal, SOLID)
	Kit.sign(b.add("Block", { 20, 6, 1 }, { 26, 16, -32 }, BLACK), Enum.NormalId.Front, "SPA 1200°", HOT)
	Kit.place(ctx, b, 40)
end

-- a rock that wants to fly away, held by four chains
local function chainedMeteor(ctx, cf: CFrame)
	local b = Kit.new("ChainedMeteor", cf)
	b.add("Cyl", { 60, 0.5 }, { 0, 0.25, 0 }, ROCK_DARK, M.Basalt)
	b.add("Cyl", { 34, 0.4 }, { 0, 0.4, 0 }, MAGMA, M.Neon, { t = 0.2 })
	b.add("Ball", { 30 }, { 0, 44, 0 }, OBSIDIAN, M.Basalt)
	for i = 0, 6 do
		local a, e = i * 0.95, math.sin(i * 2.3) * 0.8
		b.add("Ellipsoid", { 13, 11, 12 }, { math.cos(a) * math.cos(e) * 12, 44 + math.sin(e) * 12, math.sin(a) * math.cos(e) * 12 }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Basalt)
		b.add("Ellipsoid", { 5, 5, 5 }, { math.cos(a + 0.5) * 14, 44 + math.sin(i * 1.7) * 6, math.sin(a + 0.5) * 14 }, LAVA, M.Neon)
	end
	b.add("Ball", { 2 }, { 0, 27, 0 }, HOT, M.Neon, { light = 44 })
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local gx, gz = math.cos(a) * 28, math.sin(a) * 28
		local tx, tz = math.cos(a) * 12, math.sin(a) * 12
		b.add("Block", { 7, 5, 7 }, { gx, 2.4, gz }, STEEL_DARK, M.DiamondPlate, { solid = true, r = { 0, k * 90 + 45, 0 } })
		for i = 0, 8 do -- links
			local t = (i + 0.5) / 9
			b.add("Block", { 2.6, 5, 0.9 }, { gx + (tx - gx) * t, 5 + 33 * t, gz + (tz - gz) * t }, STEEL, M.Metal, { r = { 0, i * 90 + k * 45, 24 } })
		end
	end
	Kit.place(ctx, b, 33)
end

-- the biggest grill in the world
local function megaGrill(ctx, cf: CFrame)
	local b = Kit.new("MegaGrill", cf)
	for _, x in { -20, 20 } do
		for _, z in { -10, 10 } do
			b.bar({ x * 1.1, 0, z * 1.2 }, { x, 13, z }, 2.4, STEEL_DARK, M.Metal, SOLID)
		end
	end
	b.add("Block", { 50, 8, 28 }, { 0, 16, 0 }, IMP, M.SmoothPlastic, SOLID)
	b.add("Block", { 47, 1, 25 }, { 0, 20.4, 0 }, LAVA, M.Neon)
	for i = -8, 8 do
		b.add("Block", { 0.9, 0.9, 28 }, { i * 2.9, 21.6, 0 }, STEEL, M.Metal)
	end
	for i, p in { { -15, -5 }, { -15, 6 }, { -3, 0 } } do -- burgers
		b.add("Cyl", { 9, 2.6 }, { p[1], 23.4, p[2] }, rgb(110, 58, 40))
		if i == 3 then
			b.add("Block", { 8.4, 0.6, 8.4 }, { p[1], 25, p[2] }, GOLD)
		end
	end
	for k = 0, 3 do -- sausages
		b.add("Cyl", { 3, 15 }, { 8 + k * 4, 23.4, 0 }, rgb(196, 84, 58), nil, { r = { 90, 0, 0 } })
	end
	b.add("Block", { 50, 3, 28 }, { 0, 34, 20 }, IMP, nil, { r = { -62, 0, 0 } }) -- the lid
	b.bar({ -10, 38, 11 }, { 10, 38, 11 }, 1.6, STEEL, M.Metal)
	Kit.smoke(b.add("Block", { 20, 1, 10 }, { 0, 25, 0 }, LAVA, M.Neon, { t = 1 }), rgb(210, 190, 190), 14, 4)
	imp(b, -30, 0, -8, 1.3, rgb(250, 130, 50))
	b.add("Cyl", { 6, 3 }, { -30, 19, -8 }, WHITE) -- chef's hat
	b.add("Ellipsoid", { 8, 5, 8 }, { -30, 22, -8 }, WHITE)
	Kit.sign(b.add("Block", { 26, 5, 0.6 }, { 0, 16, -14.4 }, BLACK), Enum.NormalId.Front, "GRILL OF DOOM", HOT)
	Kit.place(ctx, b, 36)
end

local function trident(ctx, cf: CFrame, scale: number)
	local b = Kit.new("GiantTrident", cf, scale)
	b.add("Ellipsoid", { 34, 16, 32 }, { 0, 0, 0 }, ROCK, M.Basalt, SOLID)
	b.add("Cyl", { 14, 0.8 }, { 0, 8, 0 }, LAVA, M.Neon)
	b.bar({ 0, 0, 0 }, { 0, 48, 0 }, 3.4, GOLD, M.Metal, SOLID)
	b.add("Block", { 27, 4, 4 }, { 0, 48, 0 }, GOLD, M.Metal)
	for x = -1, 1 do
		b.add("Block", { 3.4, 20, 3.4 }, { x * 12, 59, 0 }, GOLD, M.Metal)
		b.add("Wedge", { 3.4, 7, 3.6 }, { x * 12, 72, 1.8 }, GOLD, M.Metal, { r = { 0, 180, 0 } })
		b.add("Wedge", { 3.4, 7, 3.6 }, { x * 12, 72, -1.8 }, GOLD, M.Metal)
	end
	b.add("Ball", { 7 }, { 0, 48, 0 }, MAGMA, M.Neon, { light = 30 })
	for i = 0, 5 do
		local a = math.rad(i * 60)
		flame(b, math.cos(a) * 18, 1, math.sin(a) * 18, 1.5)
	end
	Kit.place(ctx, b, 20 * scale)
end

local function crystalCave(ctx, cf: CFrame)
	local b = Kit.new("CrystalNest", cf)
	b.add("Ellipsoid", { 58, 8, 54 }, { 0, 0, 0 }, ROCK_DARK, M.Basalt, SOLID)
	for i = 0, 15 do
		local a = i * 2.4
		local r = 3 + i * 1.5
		crystal(b, math.cos(a) * r, math.sin(a) * r, 32 - i * 1.4, math.sin(a) * (6 + i * 1.8), -math.deg(a), if i % 3 == 0 then CRYSTAL elseif i % 3 == 1 then MAGMA else rgb(190, 90, 255))
	end
	for i = 0, 5 do
		local a = math.rad(i * 60 + 20)
		spike(b, math.cos(a) * 27, math.sin(a) * 25, 14 + i % 3 * 5, 8, ROCK, math.cos(a) * -9)
	end
	b.add("Ball", { 2 }, { 0, 18, -14 }, CRYSTAL, M.Neon, { light = 46 })
	Kit.place(ctx, b, 31)
end

-- lava pours out of a cliff into a pool
local function lavaFalls(ctx, cf: CFrame)
	local b = Kit.new("LavaFalls", cf)
	for i, p in { { -20, 8, 46, 20 }, { -5, 13, 60, 24 }, { 13, 11, 52, 22 }, { 27, 6, 36, 18 }, { -31, 3, 28, 16 } } do
		b.add("Block", { p[4], p[3], 20 }, { p[1], p[3] / 2, p[2] }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Basalt, { solid = true, r = { 0, i * 17, 0 } })
		b.add("Block", { p[4] * 0.7, 4, 14 }, { p[1], p[3] + 1.6, p[2] }, ROCK_LIGHT, M.Slate, { r = { 0, i * 17, 0 } })
	end
	for i, p in { { -12, 48, 7 }, { 4, 55, 9 }, { 19, 40, 6 } } do
		b.add("Block", { p[3], p[2], 2 }, { p[1], p[2] / 2, -4 + i % 2 }, LAVA, M.Neon)
		b.add("Block", { p[3] * 0.45, p[2], 2.4 }, { p[1] + 0.8, p[2] / 2, -4 + i % 2 }, HOT, M.Neon)
		b.add("Ellipsoid", { p[3] * 1.8, 5, 7 }, { p[1], 1.4, -6 }, HOT, M.Neon, { t = 0.2 })
	end
	b.add("Ellipsoid", { 62, 2.4, 34 }, { 2, 0, -14 }, LAVA, M.Neon)
	for i = 0, 8 do
		local a = math.rad(180 + i * 22.5)
		b.add("Ellipsoid", { 11, 6, 8 }, { 2 + math.cos(a) * 32, 0.6, -14 + math.sin(a) * 18 }, ROCK, M.Basalt, { solid = true, r = { 0, i * 30, 0 } })
	end
	b.add("Ball", { 2 }, { 2, 10, -14 }, HOT, M.Neon, { light = 46 })
	Kit.place(ctx, b, 37)
end

-- horned gate over the avenue
local function gate(ctx, cf: CFrame)
	local b = Kit.new("UnderburnGate", cf)
	for _, s in { -1, 1 } do
		b.add("Block", { 12, 34, 11 }, { s * 28, 17, 0 }, OBSIDIAN, M.Basalt, SOLID)
		b.add("Block", { 13.4, 2.4, 12.4 }, { s * 28, 9, 0 }, MAGMA, M.Neon)
		b.add("Block", { 13.4, 2.4, 12.4 }, { s * 28, 26, 0 }, MAGMA, M.Neon)
		b.add("Ellipsoid", { 4.6, 6, 2 }, { s * 28, 18, -6 }, HOT, M.Neon, { r = { 0, 0, s * 24 } })
		b.bar({ s * 28, 33, 0 }, { s * 42, 45, 0 }, 8, HORN)
		b.bar({ s * 42, 45, 0 }, { s * 44, 60, 0 }, 5.4, HORN)
		b.bar({ s * 44, 60, 0 }, { s * 38, 71, 0 }, 3, HORN)
		flame(b, s * 20, 45, 0, 1.8)
		flame(b, s * 7, 45, 0, 1.5)
	end
	local sign = b.add("Block", { 45, 10, 6 }, { 0, 39, 0 }, BLACK)
	b.add("Block", { 48, 12, 5 }, { 0, 39, 0 }, ROCK_LIGHT, M.Basalt)
	Kit.sign(sign, Enum.NormalId.Front, "🔥 THE UNDERBURN", HOT)
	Kit.sign(sign, Enum.NormalId.Back, "🔥 STAY WARM", MAGMA)
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 29, 0, 0)).Position, 11)
	end
end

function UnderburnDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 81501, UnderburnDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	forge(ctx)
	path(ctx)
	vault(ctx)
	gate(ctx, at(0, -205))
	boomers(ctx, at(-275, 180))
	megaGrill(ctx, at(275, 185, 30))
	lavaSpa(ctx, at(-275, 48, 60))
	chainedMeteor(ctx, at(276, 48))
	trident(ctx, at(-120, 195, 20), 0.9)
	crystalCave(ctx, at(130, 195))
	lavaFalls(ctx, at(-150, 75, 60))
	lavaFalls(ctx, at(155, 78, -60))
	boomers(ctx, at(276, -168))
	crystalCave(ctx, at(-280, -170))
	trident(ctx, at(-120, -180, -20), 0.7)
	chainedMeteor(ctx, at(125, -180))
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function UnderburnDecor.Build(hooks)
	local ctx = Kit.context(hooks, 81502, UnderburnDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function burntTree(cf: CFrame, i: number)
		local b = Kit.new("EmberTree", cf, n(0.85, 1.4))
		b.bar({ 0, -1, 0 }, { 0.6, 12, 0 }, 2, BLACK, M.Wood, SOLID)
		for k = 0, 3 do
			local a = k * 1.57 + i
			local p = { 0.6 + math.cos(a) * 6, 15 + k % 2 * 3, math.sin(a) * 6 }
			b.bar({ 0.5, 8 + k, 0 }, p, 0.9, BLACK, M.Wood)
			b.add("Ellipsoid", { 4.6, 4, 4.6 }, p, if (k + i) % 3 == 0 then HOT elseif (k + i) % 3 == 1 then LAVA else MAGMA, M.Neon, { t = 0.1 })
		end
		return b
	end

	Kit.along(ctx, Kit.rim(ctx, 38), 8, 8, function(cf, i)
		if i % 5 == 0 then
			local b = Kit.new("RimTorch", cf)
			torch(b, 0, 0, 13, i % 10 == 0)
			return b
		elseif i % 5 == 3 then
			return burntTree(cf, i)
		end
		local b = Kit.new("RimSpikes", cf, n(0.9, 1.4))
		spike(b, 0, 0, 24, 9, ROCK, n(-8, 8))
		spike(b, 6, 3, 14, 6, ROCK_DARK, -10)
		spike(b, -5, 3, 10, 5, ROCK_LIGHT, 12)
		return b
	end)
	scatter(ctx, { count = 18, per = { 1, 3 }, spread = 18, margin = 6, block = 5, breakable = true }, burntTree)
	scatter(ctx, { count = 18, per = { 1, 2 }, spread = 14, margin = 6, solid = true, block = 6 }, function(cf, i)
		local b = Kit.new("RockSpike", cf, n(0.8, 1.6))
		spike(b, 0, 0, 17, 8, if i % 2 == 0 then ROCK else ROCK_DARK, n(-10, 10))
		spike(b, 5, -2, 9, 5, ROCK_LIGHT, -14)
		return b
	end)
	scatter(ctx, { count = 16, margin = 11, block = 9 }, function(cf, i)
		local b = Kit.new("LavaCrack", cf, n(0.9, 1.6))
		b.add("Cyl", { 17, 0.2 }, { 0, 0.1, 0 }, ROCK_DARK, M.Basalt)
		b.add("Cyl", { 11, 0.26 }, { 0, 0.14, 0 }, if i % 2 == 0 then LAVA else MAGMA, M.Neon)
		b.add("Cyl", { 6, 0.26 }, { 6, 0.13, 2 }, LAVA, M.Neon)
		b.add("Cyl", { 4, 0.3 }, { -1, 0.18, 1 }, HOT, M.Neon)
		b.add("Ellipsoid", { 5, 2.6, 4 }, { -6.6, 0.4, -4 }, ROCK, M.Basalt)
		return b
	end)
	scatter(ctx, { count = 17, per = { 1, 3 }, spread = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("CrystalBunch", cf, n(0.8, 1.4))
		local col = if i % 2 == 0 then CRYSTAL else rgb(190, 90, 255)
		crystal(b, 0, 0, 9, 6, 20, col)
		crystal(b, 2.4, 1, 6, 24, 60, col:Lerp(WHITE, 0.2))
		crystal(b, -2, 1.4, 5, -26, 10, col)
		return b
	end)
	scatter(ctx, { count = 11, margin = 5, block = 5 }, function(cf, i)
		local b = Kit.new("Imp", cf, n(0.8, 1.2))
		imp(b, 0, 0, 0, 0.7, if i % 3 == 0 then IMP elseif i % 3 == 1 then rgb(190, 70, 200) else rgb(250, 130, 50))
		return b
	end)
	scatter(ctx, { count = 13, per = { 1, 3 }, spread = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("BombPile", cf, n(0.8, 1.3))
		bomb(b, 0, 2, 0, 4.4, i % 2 == 0)
		bomb(b, 3.8, 1.4, 1.4, 3, false)
		return b
	end)
	scatter(ctx, { count = 11, per = { 1, 2 }, spread = 8, margin = 4, block = 4, breakable = true }, function(cf, i)
		local b = Kit.new("FireBarrel", cf, n(0.9, 1.2))
		b.add("Cyl", { 5, 6.4 }, { 0, 3.2, 0 }, if i % 2 == 0 then IMP else STEEL_DARK, M.CorrodedMetal, SOLID)
		b.add("Cyl", { 5.3, 0.6 }, { 0, 2, 0 }, STEEL, M.Metal)
		b.add("Cyl", { 5.3, 0.6 }, { 0, 4.6, 0 }, STEEL, M.Metal)
		flame(b, 0, 6, 0, 1.1)
		return b
	end)
	local signs = { "HOT!", "VERY HOT!", "BOMBS >", "NO SNOWMEN", "FREE SAUNA", "MIND THE FIRE" }
	scatter(ctx, { count = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("HotSign", cf)
		b.add("Cyl", { 0.9, 7 }, { 0, 3.5, 0 }, STEEL_DARK, M.Metal, SOLID)
		Kit.sign(b.add("Block", { 9, 3.4, 0.6 }, { 0, 6.6, -0.5 }, BLACK, nil, { r = { 0, 0, if i % 2 == 0 then 6 else -5 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], HOT)
		return b
	end)
	-- small and flat things
	scatter(ctx, { count = 46, margin = 13 }, function(cf, i)
		local b = Kit.new("AshHill", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 3.8), n(12, 22) }, { 0, 0, 0 }, if i % 3 == 0 then ROCK elseif i % 3 == 1 then ROCK_LIGHT else ASH, if i % 3 == 2 then M.Sand else M.Slate)
		return b
	end)
	scatter(ctx, { count = 40, per = { 2, 4 }, spread = 7, margin = 2.5 }, function(cf, i)
		local b = Kit.new("LavaRock", cf, n(0.7, 1.7))
		b.add("Ellipsoid", { 3, 2.2, 2.6 }, { 0, 0.5, 0 }, if i % 2 == 0 then ROCK_DARK else ROCK_LIGHT, M.Basalt)
		if i % 3 == 0 then
			b.add("Ball", { 1 }, { 0.6, 1.5, 0 }, LAVA, M.Neon)
		end
		return b
	end)
	scatter(ctx, { count = 26, per = { 2, 3 }, spread = 6, margin = 2.5 }, function(cf)
		local b = Kit.new("LittleFlame", cf, n(0.6, 1.1))
		flame(b, 0, 0, 0, 0.8)
		return b
	end)
	scatter(ctx, { count = 24, per = { 2, 3 }, spread = 12, margin = 3 }, function(cf)
		local b = Kit.new("Ember", cf)
		b.add("Ball", { 0.8 }, { 0, n(4, 16), 0 }, HOT, M.Neon)
		return b
	end)
end

return UnderburnDecor
