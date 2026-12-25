-- BooHollowDecor: everything that stands on the Boo Hollow island, an abandoned fair full of ghosts. Reserve()
-- builds the manor and its plaza (geometry in Shared/BooBashPlan, played by BooBashService + UI/BooBash) and the
-- hand-placed landmarks, Build() scatters the small props on whatever ground is left.
-- Offsets are studs from the island centre; the bridge comes from -Z. Roads: avenue x = 0 / z < -60,
-- cross road z = -60, loop |x| = 365 / |z| = 265.
-- The game uses the part BooBoard; the ghosts are drawn by the clients in front of the windows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.BooBashPlan)

local BooHollowDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local WALL = rgb(92, 78, 128)
local WALL_DARK = rgb(66, 54, 98)
local ROOF = rgb(44, 38, 62)
local TRIM = rgb(150, 128, 196)
local ORANGE = rgb(255, 140, 40)
local ORANGE_DARK = rgb(214, 100, 30)
local GLOW = rgb(255, 206, 90)
local SLIME = rgb(140, 255, 120)
local VIOLET = rgb(190, 110, 255)
local GHOST = rgb(240, 246, 255)
local BONE = rgb(238, 230, 208)
local BARK = rgb(58, 46, 62)
local LEAF = rgb(120, 66, 150)
local LEAF2 = rgb(222, 110, 40)
local STONE = rgb(128, 130, 150)
local STONE_DARK = rgb(92, 94, 114)
local RED = rgb(212, 54, 70)
local IRON = rgb(48, 46, 58)
local BLACK = rgb(18, 14, 24)
local WHITE = rgb(248, 246, 252)
local SOLID = { solid = true }

BooHollowDecor.Lanes = {}

local function pumpkin(b, x: number, y: number, z: number, d: number, face: boolean?)
	b.add("Ellipsoid", { d, d * 0.8, d }, { x, y + d * 0.36, z }, ORANGE, nil, if d > 6 then SOLID else nil)
	b.add("Ellipsoid", { d * 0.55, d * 0.84, d * 1.04 }, { x, y + d * 0.36, z }, ORANGE_DARK)
	b.add("Cyl", { d * 0.16, d * 0.3 }, { x, y + d * 0.84, z }, rgb(92, 130, 60), nil, { r = { 0, 0, 14 } })
	if face then
		for _, s in { -1, 1 } do
			b.add("Wedge", { d * 0.1, d * 0.2, d * 0.2 }, { x + s * d * 0.18, y + d * 0.48, z - d * 0.5 }, GLOW, M.Neon, { r = { 0, 90 * s, 0 } })
		end
		b.add("Block", { d * 0.46, d * 0.1, d * 0.1 }, { x, y + d * 0.24, z - d * 0.5 }, GLOW, M.Neon)
		b.add("Block", { d * 0.1, d * 0.12, d * 0.12 }, { x + d * 0.08, y + d * 0.28, z - d * 0.51 }, ORANGE)
	end
end

local function ghost(b, x: number, y: number, z: number, s: number, color: Color3?)
	local c = color or GHOST
	b.add("Ball", { 7 * s }, { x, y + 6 * s, z }, c, nil, { t = 0.12 })
	b.add("Cyl", { 7 * s, 5 * s }, { x, y + 3.6 * s, z }, c, nil, { t = 0.12 })
	for i = -1, 1 do
		b.add("Ball", { 2.5 * s }, { x + i * 2.2 * s, y + 1 * s, z }, c, nil, { t = 0.12 })
	end
	for _, k in { -1, 1 } do
		b.add("Ellipsoid", { 1.3 * s, 2 * s, 0.8 * s }, { x + k * 1.5 * s, y + 6.4 * s, z - 3.2 * s }, BLACK)
	end
	b.add("Ellipsoid", { 1.6 * s, 1.3 * s, 0.8 * s }, { x, y + 4.4 * s, z - 3.3 * s }, BLACK)
end

local function lamp(b, x: number, z: number, h: number, light: boolean?)
	b.add("Cyl", { 1, h }, { x, h / 2, z }, IRON, M.Metal, SOLID)
	b.add("Block", { 2.6, 3.4, 2.6 }, { x, h + 1.4, z }, GLOW, M.Neon, if light then { light = 26 } else nil)
	b.add("Block", { 3.4, 0.8, 3.4 }, { x, h + 3.4, z }, IRON, M.Metal)
end

local function grave(b, x: number, z: number, s: number, yaw: number, style: number)
	b.add("Block", { 5 * s, 0.8, 8 * s }, { x, 0.3, z - 2 * s }, rgb(84, 74, 84), M.Mud, { r = { 0, yaw, 0 } })
	if style % 3 == 0 then
		b.add("Block", { 1.4 * s, 8 * s, 1.2 * s }, { x, 4 * s, z + 2 * s }, STONE, M.Slate, { r = { 0, yaw, 4 } })
		b.add("Block", { 5 * s, 1.4 * s, 1.2 * s }, { x, 5.6 * s, z + 2 * s }, STONE, M.Slate, { r = { 0, yaw, 4 } })
	else
		b.add("Block", { 4.6 * s, 5 * s, 1.2 * s }, { x, 2.5 * s, z + 2 * s }, STONE, M.Slate, { r = { 0, yaw, style % 2 * 8 - 4 } })
		b.add("Cyl", { 4.6 * s, 1.2 * s }, { x, 5 * s, z + 2 * s }, STONE, M.Slate, { r = { 90, yaw, 0 } })
	end
end

----------------------------------------------------------------------
-- The manor
----------------------------------------------------------------------
local function manor(ctx)
	local b = Kit.new("BooManor", CFrame.new(ctx.Zone.Center + Vector3.new(0, 0, Plan.Front)))
	local w, h, d = 98, 50, 34
	b.add("Block", { w, h, d }, { 0, h / 2, d / 2 + 1 }, WALL, M.WoodPlanks, SOLID)
	b.add("Block", { w + 4, 2.4, d + 4 }, { 0, 1.2, d / 2 + 1 }, STONE_DARK, M.Slate, SOLID)
	b.add("Block", { w + 3, 2, d + 3 }, { 0, h + 0.6, d / 2 + 1 }, TRIM)
	for _, y in { 18.5, 33.5 } do
		b.add("Block", { w + 1, 1.2, 1.4 }, { 0, y, 0.6 }, TRIM)
	end
	for _, at in Plan.Windows do
		local s = Plan.WindowSize
		local x, y = at.X, at.Y
		b.add("Block", { s.X, s.Y, 0.8 }, { x, y, 0.8 }, BLACK)
		b.add("Cyl", { s.X, 0.8 }, { x, y + s.Y / 2, 0.8 }, BLACK, nil, { r = { 90, 0, 0 } })
		b.add("Block", { s.X + 2, 1.2, 2.4 }, { x, y - s.Y / 2 - 0.4, 0 }, TRIM)
		for _, k in { -1, 1 } do
			b.add("Block", { 1, s.Y, 1.2 }, { x + k * (s.X / 2 + 0.4), y, 0.4 }, TRIM)
			-- crooked shutters
			b.add("Block", { 3.4, s.Y, 0.6 }, { x + k * (s.X / 2 + 2.6), y, 0.2 }, WALL_DARK, M.WoodPlanks, { r = { 0, 0, k * (3 + y % 3) } })
		end
	end
	-- roofs and towers
	for i = 0, 4 do
		b.add("Block", { w * (0.72 - i * 0.13), 5, d * (0.9 - i * 0.14) }, { 0, h + 4 + i * 5, d / 2 + 1 }, if i % 2 == 0 then ROOF else rgb(54, 46, 76), M.Slate)
	end
	for _, k in { -1, 1 } do
		b.add("Cyl", { 22, 66 }, { k * 56, 33, 12 }, WALL_DARK, M.WoodPlanks, SOLID)
		b.add("Cyl", { 24, 2 }, { k * 56, 50, 12 }, TRIM)
		for i = 0, 4 do -- pointed hat, a bit bent
			b.add("Cyl", { 27 - i * 5.4, 7 }, { k * (56 + i * i * 0.4), 69 + i * 6.6, 12 }, if i % 2 == 0 then ROOF else VIOLET, M.Slate)
		end
		b.add("Ball", { 3 }, { k * 63, 102, 12 }, GLOW, M.Neon, { light = 30 })
		for _, y in { 20, 38, 58 } do
			b.add("Ellipsoid", { 6, 9, 1.6 }, { k * 56, y, 1 }, GLOW, M.Neon)
			b.add("Block", { 0.8, 9, 1.8 }, { k * 56, y, 0.9 }, IRON)
		end
		pumpkin(b, k * 50, 2, -9, 11, true)
	end
	b.add("Block", { 60, 15, 1.6 }, { 0, 62, -1 }, WALL_DARK, M.WoodPlanks)
	b.add("Block", { 56, 12.4, 2.4 }, { 0, 62, -1 }, BLACK, nil, { name = "BooBoard" })
	ghost(b, 0, 73, 3, 1.5)
	Kit.place(ctx, b, 60)
	for _, k in { -1, 1 } do
		ctx.Block(ctx.Zone.Center + Vector3.new(k * 50, 0, Plan.Front + 12), 24)
	end

	-- plaza: this is where you play
	local p = Kit.new("BooPlaza", CFrame.new(ctx.Zone.Center + Plan.Plaza))
	local r = Plan.PlazaRadius
	p.add("Cyl", { r * 2 + 5, 0.4 }, { 0, 0.2, 0 }, VIOLET, M.Neon)
	p.add("Cyl", { r * 2, 0.5 }, { 0, 0.3, 0 }, STONE_DARK, M.Slate)
	p.add("Cyl", { r * 1.4, 0.5 }, { 0, 0.36, 0 }, STONE, M.Slate)
	p.add("Cyl", { 12, 0.5 }, { 0, 0.42, 0 }, ORANGE, M.Neon)
	p.add("Cyl", { 9.6, 0.5 }, { 0, 0.46, 0 }, STONE_DARK, M.Slate)
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		if math.sin(a) < 0.5 then -- nothing between the players and the windows
			lamp(p, math.cos(a) * (r + 3), math.sin(a) * (r + 3), 9, i % 2 == 0)
		end
	end
	Kit.place(ctx, p, r + 8)
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
local function ferrisWheel(ctx, cf: CFrame)
	local b = Kit.new("GhostWheel", cf)
	local cy, r = 48, 38
	b.add("Block", { 60, 1.6, 30 }, { 0, 0.8, 0 }, STONE_DARK, M.Slate, SOLID)
	for _, z in { -7, 7 } do
		for _, k in { -1, 1 } do
			b.bar({ k * 24, 0, z * 1.5 }, { 0, cy, z }, 3, IRON, M.Metal, SOLID)
		end
		for i = 0, 11 do
			local a, n = math.rad(i * 30), math.rad(i * 30 + 30)
			b.bar({ math.cos(a) * r, cy + math.sin(a) * r, z * 0.6 }, { math.cos(n) * r, cy + math.sin(n) * r, z * 0.6 }, 1.5, VIOLET, M.Neon)
			if i % 2 == 0 then
				b.bar({ 0, cy, z * 0.6 }, { math.cos(a) * r, cy + math.sin(a) * r, z * 0.6 }, 0.9, TRIM, M.Metal)
			end
		end
	end
	b.add("Cyl", { 9, 18 }, { 0, cy, 0 }, ORANGE, M.Metal, { r = { 90, 0, 0 } })
	for i = 0, 11 do
		local a = math.rad(i * 30)
		local x, y = math.cos(a) * r, cy + math.sin(a) * r
		b.add("Block", { 9, 5, 7 }, { x, y - 6, 0 }, if i % 3 == 0 then ORANGE elseif i % 3 == 1 then LEAF else SLIME)
		b.add("Block", { 10, 0.9, 8 }, { x, y + 1.4, 0 }, ROOF)
		if i % 2 == 0 then
			ghost(b, x, y - 5, 0, 0.7)
		end
	end
	Kit.place(ctx, b, 34)
end

local function circusTent(ctx, cf: CFrame)
	local b = Kit.new("CreepyTent", cf)
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		local col = if i % 2 == 0 then LEAF else ORANGE
		local yaw = -i * 22.5 + 90
		if i ~= 12 then -- the way in
			b.add("Block", { 14.6, 18, 1.6 }, { math.cos(a) * 35, 9, math.sin(a) * 35 }, col, M.Fabric, { r = { 0, yaw, 0 }, solid = true })
		end
		b.bar({ math.cos(a) * 35, 18, math.sin(a) * 35 }, { math.cos(a) * 3, 47, math.sin(a) * 3 }, 9, col, M.Fabric)
		b.add("Ball", { 2.4 }, { math.cos(a) * 36.6, 18.6, math.sin(a) * 36.6 }, if i % 2 == 0 then GLOW else SLIME, M.Neon)
	end
	b.bar({ 0, 40, 0 }, { 0, 62, 0 }, 1.4, IRON, M.Metal)
	b.add("Wedge", { 0.8, 6, 12 }, { 0, 58, 6 }, RED, nil, { r = { 0, 0, 0 } })
	b.add("Cyl", { 60, 0.5 }, { 0, 0.3, 0 }, rgb(104, 82, 92), M.Sand)
	ghost(b, 0, 2, 4, 1.8)
	b.add("Cyl", { 9, 12 }, { 0, 21, 4 }, BLACK) -- top hat
	b.add("Cyl", { 15, 1.2 }, { 0, 15.6, 4 }, BLACK)
	b.add("Cyl", { 9.3, 2 }, { 0, 17.4, 4 }, RED)
	Kit.sign(b.add("Block", { 22, 6, 1 }, { 0, 23, -37 }, BLACK), Enum.NormalId.Front, "SHOW AT 13:00", ORANGE)
	Kit.place(ctx, b, 40)
end

-- a carousel nobody dares to ride; the horses are skeletons of hobby horses
local function carousel(ctx, cf: CFrame)
	local b = Kit.new("GhostCarousel", cf)
	b.add("Cyl", { 58, 2.4 }, { 0, 1.2, 0 }, WALL_DARK, M.WoodPlanks, SOLID)
	b.add("Cyl", { 59, 0.8 }, { 0, 2.2, 0 }, SLIME, M.Neon)
	b.add("Cyl", { 12, 24 }, { 0, 13, 0 }, TRIM, nil, SOLID)
	b.add("Cyl", { 62, 3 }, { 0, 26, 0 }, WALL_DARK)
	for i, d in { 56, 40, 24, 9 } do
		b.add("Cyl", { d, 4 }, { 0, 25.6 + i * 4, 0 }, if i % 2 == 0 then WHITE else LEAF)
	end
	b.add("Ball", { 6 }, { 0, 46, 0 }, GLOW, M.Neon, { light = 36 })
	for i = 0, 7 do
		local a = math.rad(i * 45)
		local h = Kit.new("Horse", cf * CFrame.Angles(0, a, 0) * CFrame.new(21, 5 + i % 2 * 4, 0))
		h.add("Cyl", { 0.9, 26 }, { 0, 7 - i % 2 * 4, 0 }, GLOW, M.Metal)
		h.add("Ellipsoid", { 4, 4.4, 9 }, { 0, 3, 0 }, BONE)
		h.add("Block", { 2.4, 6, 2.4 }, { 0, 6.4, -4.4 }, BONE, nil, { r = { -26, 0, 0 } })
		h.add("Ellipsoid", { 2.8, 2.8, 5 }, { 0, 9, -6.4 }, BONE)
		h.add("Block", { 3, 0.8, 0.8 }, { 0, 9.6, -7.4 }, SLIME, M.Neon)
		h.add("Block", { 4.4, 1, 4 }, { 0, 5.2, 0.6 }, if i % 2 == 0 then RED else VIOLET)
		for _, c in h.Model:GetChildren() do
			c.Parent = b.Model
		end
		b.add("Ball", { 2.4 }, { math.cos(a + 0.4) * 30, 26, math.sin(a + 0.4) * 30 }, if i % 2 == 0 then ORANGE else SLIME, M.Neon)
	end
	Kit.place(ctx, b, 32)
end

local function graveyard(ctx, cf: CFrame)
	local b = Kit.new("Graveyard", cf)
	b.add("Block", { 76, 0.5, 56 }, { 0, 0.25, 0 }, rgb(72, 70, 80), M.Ground)
	for row = 0, 2 do
		for col = 0, 4 do
			if not (row == 1 and col == 2) then
				grave(b, -28 + col * 14, -16 + row * 16, 0.9 + (row + col) % 2 * 0.2, (col - 2) * 4, row * 5 + col)
			end
		end
	end
	ghost(b, 0, 4, 10, 1.1) -- behind the coffin of the hidden room (HiddenRoomDoors)
	ghost(b, 22, 5, 9, 0.7, SLIME)
	for x = -36, 36, 6 do -- iron fence with a gap in front
		for _, z in { -28, 28 } do
			if z > 0 or math.abs(x) > 8 then
				b.add("Block", { 1, 8, 1 }, { x, 4, z }, IRON, M.Metal, SOLID)
				b.add("Block", { 6, 0.7, 0.6 }, { x, 6, z }, IRON, M.Metal)
			end
		end
	end
	for z = -22, 22, 11 do
		for _, x in { -38, 38 } do
			b.add("Block", { 0.6, 0.7, 11 }, { x, 6, z }, IRON, M.Metal)
			b.add("Block", { 1, 8, 1 }, { x, 4, z }, IRON, M.Metal, SOLID)
		end
	end
	Kit.sign(b.add("Block", { 17, 5, 1 }, { 0, 13, -28 }, IRON), Enum.NormalId.Front, "DEAD CHANNELS", SLIME)
	for _, k in { -1, 1 } do
		b.add("Block", { 3, 15, 3 }, { k * 9, 7.5, -28 }, STONE, M.Slate, SOLID)
		pumpkin(b, k * 9, 15, -28, 4, true)
	end
	Kit.place(ctx, b, 44)
end

local function pumpkinHouse(ctx, cf: CFrame)
	local b = Kit.new("PumpkinHouse", cf)
	b.add("Ellipsoid", { 56, 44, 52 }, { 0, 19, 0 }, ORANGE, nil, SOLID)
	for i = 0, 3 do
		b.add("Ellipsoid", { 20, 45.6, 54 }, { 0, 19, 0 }, ORANGE_DARK, nil, { r = { 0, i * 45, 0 } })
	end
	b.bar({ 0, 38, 0 }, { 5, 53, 3 }, 6, rgb(92, 130, 60), nil, SOLID)
	b.bar({ 5, 53, 3 }, { 15, 57, 4 }, 4.6, rgb(92, 130, 60))
	b.add("Ellipsoid", { 18, 2, 12 }, { -8, 42, -4 }, rgb(92, 130, 60), nil, { r = { 0, 30, 14 } })
	b.add("Block", { 10, 14, 6 }, { 0, 7, -25 }, BARK, M.Wood)
	b.add("Cyl", { 10, 6 }, { 0, 14, -25 }, BARK, M.Wood, { r = { 90, 0, 0 } })
	b.add("Ball", { 1.8 }, { 3, 7, -28.4 }, GLOW, M.Neon)
	for _, k in { -1, 1 } do
		b.add("Ellipsoid", { 9, 9, 4 }, { k * 14, 25, -22 }, GLOW, M.Neon, { light = if k == 1 then 30 else nil })
		b.add("Block", { 1, 9, 4.6 }, { k * 14, 25, -22.4 }, BARK)
		b.add("Block", { 9, 1, 4.6 }, { k * 14, 25, -22.4 }, BARK)
		pumpkin(b, k * 12, 0, -31, 6, true)
	end
	Kit.place(ctx, b, 33)
end

-- a very friendly spider between two dead trees
local function spiderWeb(ctx, cf: CFrame)
	local b = Kit.new("SpiderWeb", cf)
	for _, k in { -1, 1 } do
		b.bar({ k * 27, 0, 0 }, { k * 24, 44, 0 }, 5, BARK, M.Wood, SOLID)
		b.bar({ k * 25, 32, 0 }, { k * 38, 48, 5 }, 2.6, BARK, M.Wood)
		b.bar({ k * 24, 42, 0 }, { k * 15, 56, -3 }, 2.6, BARK, M.Wood)
		b.bar({ k * 27, 2, 0 }, { k * 34, 0, 6 }, 3, BARK, M.Wood)
	end
	local cy = 26
	for i = 0, 7 do
		local a = math.rad(i * 45)
		b.bar({ 0, cy, 0 }, { math.cos(a) * 24, cy + math.sin(a) * 19, 0 }, 0.5, WHITE)
		local n = math.rad(i * 45 + 45)
		for _, r in { 7, 13, 19 } do
			b.bar({ math.cos(a) * r * 1.2, cy + math.sin(a) * r * 0.95, 0 }, { math.cos(n) * r * 1.2, cy + math.sin(n) * r * 0.95, 0 }, 0.4, WHITE)
		end
	end
	b.add("Ellipsoid", { 13, 13, 12 }, { 3, 29, -5 }, BLACK)
	b.add("Ball", { 8.4 }, { 2, 21, -7 }, rgb(50, 40, 64))
	for _, k in { -1, 1 } do
		b.add("Ball", { 2.8 }, { 2 + k * 1.8, 22, -10.6 }, WHITE)
		b.add("Ball", { 1.4 }, { 2 + k * 1.7, 22, -11.8 }, BLACK)
		for i = 0, 3 do
			local y = 25 - i * 2.4
			b.bar({ 2 + k * 4, y, -6 }, { 2 + k * 11, y + 6 - i * 3, -9 }, 0.9, BLACK)
			b.bar({ 2 + k * 11, y + 6 - i * 3, -9 }, { 2 + k * 14, y - 3 - i * 2, -3 }, 0.8, BLACK)
		end
	end
	b.add("Cyl", { 6, 4 }, { 1, 27, -8 }, RED, nil, { r = { 24, 0, 8 } }) -- party hat
	b.add("Ball", { 2 }, { 1, 29.6, -9 }, GLOW, M.Neon)
	Kit.place(ctx, b, 32)
end

local function snackStand(ctx, cf: CFrame)
	local b = Kit.new("ScreamCorn", cf)
	b.add("Block", { 28, 9, 16 }, { 0, 4.5, 0 }, RED, M.WoodPlanks, SOLID)
	for i = -3, 3 do
		b.add("Block", { 2, 9.2, 16.4 }, { i * 4, 4.5, 0 }, WHITE)
		b.add("Block", { 4, 1.4, 22 }, { i * 4, 21, 0 }, if i % 2 == 0 then ORANGE else BLACK, M.Fabric, { r = { -8, 0, 0 } })
	end
	for _, x in { -13, 13 } do
		b.add("Block", { 1.4, 12, 1.4 }, { x, 15, -7 }, IRON, M.Metal)
		b.add("Block", { 1.4, 12, 1.4 }, { x, 15, 7 }, IRON, M.Metal)
	end
	b.add("Block", { 15, 14, 13 }, { 0, 29, 0 }, WHITE, nil, { solid = true }) -- the bucket
	b.add("Block", { 15.4, 4, 13.4 }, { 0, 29, 0 }, RED)
	for i = 0, 10 do
		local a = i * 2.4
		b.add("Ball", { 5 }, { math.cos(a) * i * 0.6, 37 + i % 3, math.sin(a) * i * 0.5 }, if i % 3 == 0 then GLOW else rgb(255, 244, 208))
	end
	for _, k in { -1, 1 } do
		b.add("Ball", { 3.4 }, { k * 3, 32.5, -7 }, WHITE)
		b.add("Ball", { 1.7 }, { k * 3, 32.5, -8.6 }, BLACK)
	end
	Kit.sign(b.add("Block", { 22, 4, 0.8 }, { 0, 17.4, -9.6 }, BLACK), Enum.NormalId.Front, "SCREAM CORN", GLOW)
	ghost(b, 7, 8, 1, 0.8)
	Kit.place(ctx, b, 22)
end

local function gate(ctx, cf: CFrame)
	local b = Kit.new("BooGate", cf)
	for _, s in { -1, 1 } do
		b.add("Block", { 11, 32, 11 }, { s * 28, 16, 0 }, WALL_DARK, M.Brick, SOLID)
		b.add("Block", { 13, 2, 13 }, { s * 28, 32, 0 }, TRIM)
		pumpkin(b, s * 28, 33, 0, 14, true)
		b.bar({ s * 24, 26, -6 }, { s * 17, 30, -6 }, 1, IRON, M.Metal)
		b.add("Block", { 3, 4, 3 }, { s * 17, 27, -6 }, GLOW, M.Neon, if s > 0 then { light = 30 } else nil)
	end
	local sign = b.add("Block", { 42, 9, 5 }, { 0, 38, 0 }, BLACK)
	b.add("Block", { 45, 11.4, 4 }, { 0, 38, 0 }, VIOLET, M.Neon)
	Kit.sign(sign, Enum.NormalId.Front, "👻 BOO HOLLOW", ORANGE)
	Kit.sign(sign, Enum.NormalId.Back, "👻 COME BACK... OR ELSE", SLIME)
	ghost(b, -9, 44, 0, 0.9)
	ghost(b, 10, 44, 0, 0.7, SLIME)
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 29, 0, 0)).Position, 11)
	end
end

function BooHollowDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 91601, BooHollowDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	manor(ctx)
	gate(ctx, at(0, -205))
	ferrisWheel(ctx, at(-272, 60, 30))
	circusTent(ctx, at(272, 62, -20))
	graveyard(ctx, at(-266, 185, 0))
	pumpkinHouse(ctx, at(266, 188, -25))
	carousel(ctx, at(-275, -168))
	spiderWeb(ctx, at(-150, 120, 20))
	spiderWeb(ctx, at(270, -178, -30))
	snackStand(ctx, at(140, 60, -15))
	snackStand(ctx, at(-66, -175, 25))
	graveyard(ctx, at(120, -172, 0))
	pumpkinHouse(ctx, at(130, 195, 0))
	carousel(ctx, at(-140, 200))
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function BooHollowDecor.Build(hooks)
	local ctx = Kit.context(hooks, 91602, BooHollowDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function spookTree(cf: CFrame, i: number)
		local b = Kit.new("SpookTree", cf, n(0.85, 1.4))
		b.bar({ 0, -1, 0 }, { 0.8, 11, 0 }, 2.2, BARK, M.Wood, SOLID)
		for k = 0, 2 do
			local a = k * 2.1 + i
			b.bar({ 0.6, 8 + k, 0 }, { math.cos(a) * 6.5, 15 + k * 1.6, math.sin(a) * 6.5 }, 1, BARK, M.Wood)
			if i % 3 ~= 0 then
				b.add("Ellipsoid", { 8, 5, 8 }, { math.cos(a) * 5.4, 16 + k * 1.6, math.sin(a) * 5.4 }, if i % 3 == 1 then LEAF else LEAF2, M.Grass)
			end
		end
		if i % 4 == 0 then
			b.add("Ball", { 1.4 }, { 0.2, 7.4, -1.2 }, SLIME, M.Neon)
			b.add("Ball", { 1.4 }, { 1.4, 7.2, -1.2 }, SLIME, M.Neon)
		end
		return b
	end

	Kit.along(ctx, Kit.rim(ctx, 38), 8, 8, function(cf, i)
		if i % 4 == 0 then
			local b = Kit.new("RimPumpkin", cf, n(0.9, 1.5))
			pumpkin(b, 0, 0, 0, 10, true)
			pumpkin(b, 7, 0, 3, 5)
			return b
		elseif i % 4 == 2 then
			local b = Kit.new("RimLamp", cf)
			lamp(b, 0, 0, 14, i % 8 == 2)
			return b
		end
		return spookTree(cf, i)
	end)
	scatter(ctx, { count = 22, per = { 1, 3 }, spread = 18, margin = 6, block = 5, breakable = true }, spookTree)
	scatter(ctx, { count = 24, per = { 1, 3 }, spread = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("Pumpkin", cf, n(0.7, 1.4))
		pumpkin(b, 0, 0, 0, 5.4, i % 2 == 0)
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 3 }, spread = 10, margin = 5, block = 4, breakable = true }, function(cf, i)
		local b = Kit.new("LostGrave", cf)
		grave(b, 0, 0, n(0.8, 1.1), 0, i)
		return b
	end)
	scatter(ctx, { count = 15, margin = 5, block = 4 }, function(cf, i)
		local b = Kit.new("ShyGhost", cf, n(0.7, 1.1))
		ghost(b, 0, n(0.4, 4), 0, 0.7, if i % 4 == 0 then SLIME elseif i % 4 == 2 then rgb(255, 200, 235) else nil)
		return b
	end)
	scatter(ctx, { count = 10, per = { 1, 2 }, spread = 8, margin = 4, block = 3, breakable = true }, function(cf)
		local b = Kit.new("BoneStack", cf, n(0.8, 1.3))
		b.bar({ -3, 0.8, 0 }, { 3, 0.8, 1 }, 1, BONE)
		b.bar({ -2, 1.6, 2 }, { 2, 1.8, -2 }, 1, BONE)
		b.add("Ball", { 3.6 }, { 0, 3.4, 0 }, BONE)
		b.add("Ball", { 1 }, { -0.8, 3.6, -1.6 }, BLACK)
		b.add("Ball", { 1 }, { 0.8, 3.6, -1.6 }, BLACK)
		return b
	end)
	local signs = { "TAP THE GHOSTS >", "NO SCREAMING", "BOO!", "WRONG WAY", "FREE HUGS (COLD)", "NOT HAUNTED" }
	scatter(ctx, { count = 10, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("CrookedSign", cf)
		b.add("Cyl", { 0.9, 7 }, { 0, 3.5, 0 }, BARK, M.Wood, SOLID)
		Kit.sign(b.add("Block", { 9, 3.4, 0.6 }, { 0, 6.6, -0.5 }, TRIM, M.Wood, { r = { 0, 0, if i % 2 == 0 then 8 else -7 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], BLACK)
		return b
	end)
	scatter(ctx, { count = 10, margin = 5, block = 4, breakable = true }, function(cf, i)
		local b = Kit.new("TicketBooth", cf, n(0.9, 1.1))
		b.add("Block", { 6, 9, 6 }, { 0, 4.5, 0 }, if i % 2 == 0 then LEAF else RED, M.WoodPlanks, SOLID)
		b.add("Block", { 4, 3.4, 0.6 }, { 0, 6, -3 }, GLOW, M.Neon)
		b.add("Cyl", { 9, 1.4 }, { 0, 9.6, 0 }, WHITE)
		b.add("Cyl", { 5, 2 }, { 0, 11, 0 }, ORANGE)
		return b
	end)
	-- small and flat things
	scatter(ctx, { count = 46, margin = 13 }, function(cf, i)
		local b = Kit.new("GloomHill", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 3.8), n(12, 22) }, { 0, 0, 0 }, if i % 3 == 0 then rgb(84, 88, 110) elseif i % 3 == 1 then rgb(92, 76, 116) else rgb(74, 66, 84), M.Grass)
		return b
	end)
	scatter(ctx, { count = 40, per = { 2, 4 }, spread = 7, margin = 2.5 }, function(cf, i)
		local b = Kit.new("LeafPile", cf, n(0.8, 1.6))
		b.add("Ellipsoid", { 4, 1.2, 3.4 }, { 0, 0.2, 0 }, if i % 2 == 0 then LEAF2 else LEAF, M.Grass)
		return b
	end)
	scatter(ctx, { count = 26, per = { 2, 3 }, spread = 6, margin = 2.5 }, function(cf)
		local b = Kit.new("Candle", cf, n(0.8, 1.5))
		b.add("Cyl", { 1, 2 }, { 0, 1, 0 }, WHITE)
		b.add("Ellipsoid", { 0.7, 1.3, 0.7 }, { 0, 2.6, 0 }, GLOW, M.Neon)
		return b
	end)
	scatter(ctx, { count = 22, per = { 2, 3 }, spread = 12, margin = 3 }, function(cf)
		local b = Kit.new("Wisp", cf)
		b.add("Ball", { 0.9 }, { 0, n(4, 14), 0 }, if n(0, 1) < 0.5 then SLIME else VIOLET, M.Neon)
		return b
	end)
end

return BooHollowDecor
