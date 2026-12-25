-- CheeseMoonDecor: everything that stands on the Cheese Moon island, a moon that is half rock, half cheese, where
-- mice in space suits live. Reserve() builds the star hop crater (geometry in Shared/StarHopPlan, played by
-- StarHopService + UI/StarHop) and the hand-placed landmarks, Build() scatters the small props on the ground left.
-- Offsets are studs from the island centre; the bridge comes from -Z. Roads: avenue x = 0 / z < -60,
-- cross road z = -60, loop |x| = 365 / |z| = 265.
-- The game uses the part HopBoard and the models HopPad_1..7 (parts Mat, Ring); the stars are drawn by the clients.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.StarHopPlan)

local CheeseMoonDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local DUST = rgb(204, 204, 218)
local ROCK = rgb(150, 150, 170)
local ROCK_DARK = rgb(108, 108, 130)
local CHEESE = rgb(255, 206, 74)
local CHEESE_DARK = rgb(226, 164, 44)
local RIND = rgb(255, 150, 60)
local WHITE = rgb(248, 250, 255)
local STEEL = rgb(170, 178, 198)
local STEEL_DARK = rgb(86, 92, 114)
local NAVY = rgb(44, 52, 96)
local CYAN = rgb(90, 230, 255)
local PINK = rgb(255, 110, 190)
local RED = rgb(236, 74, 74)
local GREEN = rgb(120, 240, 130)
local GOLD = rgb(255, 214, 80)
local MOUSE = rgb(178, 170, 184)
local EAR = rgb(255, 178, 200)
local BLACK = rgb(20, 20, 32)
local SOLID = { solid = true }

CheeseMoonDecor.Lanes = {}

local function crater(b, x: number, z: number, d: number)
	b.add("Cyl", { d, 0.3 }, { x, 0.15, z }, ROCK, M.Sandstone)
	b.add("Cyl", { d * 0.76, 0.3 }, { x, 0.22, z }, ROCK_DARK, M.Sandstone)
	for i = 0, 7 do
		local a = math.rad(i * 45 + d)
		b.add("Ellipsoid", { d * 0.36, d * (0.09 + i % 3 * 0.02), d * 0.2 }, { x + math.cos(a) * d * 0.5, 0, z + math.sin(a) * d * 0.5 }, DUST, M.Sandstone, { r = { 0, -math.deg(a) + 90, 0 } })
	end
end

-- mouse in a space suit
local function mouse(b, x: number, y: number, z: number, s: number, suit: Color3)
	b.add("Ellipsoid", { 7 * s, 8 * s, 6 * s }, { x, y + 5.4 * s, z }, suit, nil, if s >= 1 then SOLID else nil)
	b.add("Block", { 4 * s, 3 * s, 1 * s }, { x, y + 5.6 * s, z - 2.8 * s }, STEEL)
	b.add("Ball", { 1 * s }, { x + 1 * s, y + 5.8 * s, z - 3.4 * s }, RED, M.Neon)
	b.add("Block", { 5 * s, 6 * s, 2.4 * s }, { x, y + 6 * s, z + 3.4 * s }, STEEL)
	b.add("Ball", { 7.4 * s }, { x, y + 12 * s, z }, MOUSE)
	b.add("Ellipsoid", { 2.6 * s, 2.2 * s, 3.4 * s }, { x, y + 11 * s, z - 3.8 * s }, rgb(214, 206, 218))
	b.add("Ball", { 1.1 * s }, { x, y + 11.4 * s, z - 5.6 * s }, EAR)
	b.add("Ball", { 9.6 * s }, { x, y + 12 * s, z - 0.6 * s }, CYAN, M.Glass, { t = 0.72 })
	for _, k in { -1, 1 } do
		b.add("Ball", { 1.2 * s }, { x + k * 1.6 * s, y + 13 * s, z - 3.2 * s }, BLACK)
		b.add("Cyl", { 5 * s, 1 * s }, { x + k * 4.4 * s, y + 16.4 * s, z }, MOUSE, nil, { r = { 90, 0, 0 } })
		b.add("Cyl", { 3.2 * s, 1.2 * s }, { x + k * 4.4 * s, y + 16.4 * s, z }, EAR, nil, { r = { 90, 0, 0 } })
		b.add("Ellipsoid", { 3 * s, 2.4 * s, 4.4 * s }, { x + k * 2.2 * s, y + 1.2 * s, z - 0.8 * s }, STEEL)
		b.bar({ x + k * 3 * s, y + 7 * s, z }, { x + k * 6 * s, y + (if k == 1 then 10 else 4.6) * s, z - 1.4 * s }, 2 * s, suit)
	end
	b.bar({ x, y + 2 * s, z + 3 * s }, { x + 3 * s, y + 3.4 * s, z + 8 * s }, 0.7 * s, EAR)
end

local function cheeseBlock(b, x: number, y: number, z: number, w: number, h: number, d: number, yaw: number)
	b.add("Block", { w, h, d }, { x, y + h / 2, z }, CHEESE, nil, { solid = true, r = { 0, yaw, 0 } })
	b.add("Block", { w + 0.6, h * 0.12, d + 0.6 }, { x, y + h * 0.06, z }, RIND, nil, { r = { 0, yaw, 0 } })
	local c, s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
	for i = 0, 3 do -- holes on the front
		local u, r = (i - 1.5) * w * 0.22, h * (0.2 + i % 2 * 0.1)
		local lx, lz = u, -d / 2
		b.add("Cyl", { r, 0.8 }, { x + lx * c + lz * s, y + h * (0.36 + i % 3 * 0.2), z - lx * s + lz * c }, CHEESE_DARK, nil, { r = { 90, yaw, 0 } })
	end
end

----------------------------------------------------------------------
-- The star hop crater
----------------------------------------------------------------------
local function hopCrater(ctx)
	local origin = CFrame.new(ctx.Zone.Center)
	local b = Kit.new("HopCrater", origin)
	local mid = Plan.Middle
	b.add("Cyl", { Plan.Area * 2 - 6, 0.3 }, { mid.X, 0.15, mid.Z }, ROCK, M.Sandstone)
	b.add("Cyl", { Plan.Area * 2 - 30, 0.3 }, { mid.X, 0.24, mid.Z }, ROCK_DARK, M.Sandstone)
	for i = 0, 23 do -- the rim, open at the start
		local a = math.rad(i * 15 + 7.5 - 90)
		local r = Plan.Area - 6
		if i > 1 and i < 22 then
			b.add("Ellipsoid", { 25, 9 + i % 4 * 2, 14 }, { mid.X + math.cos(a) * r, 0, mid.Z + math.sin(a) * r }, if i % 5 == 0 then CHEESE else DUST, M.Sandstone, { r = { 0, -math.deg(a) + 90, 0 } })
		end
	end
	-- dashes on the ground lead from pad to pad
	for k = 1, 6 do
		local p, q = Plan.Pads[k], Plan.Pads[k % 6 + 1]
		for _, part in { 0.28, 0.5, 0.72 } do
			local at = p:Lerp(q, part)
			b.add("Cyl", { 2.4, 0.3 }, { at.X, 0.4, at.Z }, CYAN, M.Neon)
		end
	end
	-- the start
	local s = Plan.Start
	b.add("Cyl", { Plan.StartRadius * 2 + 3, 0.6 }, { s.X, 0.3, s.Z }, STEEL_DARK, M.DiamondPlate)
	b.add("Cyl", { Plan.StartRadius * 2, 0.6 }, { s.X, 0.4, s.Z }, GREEN, M.Neon)
	b.add("Cyl", { Plan.StartRadius * 2 - 3, 0.6 }, { s.X, 0.46, s.Z }, NAVY)
	for i = 0, 4 do -- star on it
		b.add("Block", { 1.8, 0.7, 5.4 }, { s.X + math.cos(math.rad(i * 72)) * 2.4, 0.5, s.Z + math.sin(math.rad(i * 72)) * 2.4 }, GOLD, M.Neon, { r = { 0, -i * 72 + 90, 0 } })
	end
	for _, k in { -1, 1 } do
		b.add("Cyl", { 2, 15 }, { s.X + k * 13, 7.5, s.Z }, STEEL, M.Metal, SOLID)
		b.add("Ball", { 4 }, { s.X + k * 13, 16.6, s.Z }, GOLD, M.Neon, { light = 24 })
	end
	b.bar({ s.X - 13, 14, s.Z }, { s.X + 13, 14, s.Z }, 1.2, STEEL, M.Metal)
	Kit.sign(b.add("Block", { 20, 6, 1.4 }, { s.X, 17, s.Z }, NAVY), Enum.NormalId.Front, "⭐ START", GOLD)
	b.Model.Parent = ctx.Folder
	ctx.Block(ctx.Zone.Center + mid, Plan.Area + 4)
	ctx.Block(ctx.Zone.Center + s, 18)

	for i, at in Plan.Pads do
		local p = Kit.new("HopPad_" .. i, origin * CFrame.new(at))
		local r = Plan.PadRadius
		p.add("Cyl", { r * 2 + 4, 1 }, { 0, 0.5, 0 }, STEEL_DARK, M.DiamondPlate, SOLID)
		p.add("Cyl", { r * 2 + 1, 1.3 }, { 0, 0.65, 0 }, if i == 7 then GOLD else CYAN, M.Neon, { name = "Ring" })
		p.add("Cyl", { r * 2 - 1.4, Plan.PadTop }, { 0, Plan.PadTop / 2, 0 }, NAVY, M.Fabric, { solid = true, name = "Mat" })
		for k = 0, 2 do -- arrow up
			p.add("Block", { 1.4, 0.2, 4.4 - k }, { 0, Plan.PadTop + 0.1, 0 }, WHITE, M.Neon, { r = { 0, k * 60, 0 } })
		end
		p.Model.Parent = ctx.Folder
	end

	-- the board behind the crater; text by StarHopService
	local h = Kit.new("HopBoardStand", origin * CFrame.new(0, 0, mid.Z + Plan.Area + 14))
	for _, k in { -1, 1 } do
		h.bar({ k * 34, 0, 4 }, { k * 30, 58, 0 }, 3.4, STEEL, M.Metal, SOLID)
		h.add("Ball", { 6 }, { k * 30, 60, 0 }, GOLD, M.Neon)
	end
	h.add("Block", { 68, 22, 1.6 }, { 0, 46, 0 }, STEEL_DARK, M.DiamondPlate)
	h.add("Block", { 64, 19, 2.4 }, { 0, 46, 0 }, BLACK, nil, { name = "HopBoard" })
	Kit.place(ctx, h, 14)
	for _, k in { -1, 1 } do
		ctx.Block(ctx.Zone.Center + Vector3.new(k * 32, 0, mid.Z + Plan.Area + 16), 10)
	end
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
local function rocket(ctx, cf: CFrame)
	local b = Kit.new("MouseRocket", cf)
	b.add("Cyl", { 58, 2 }, { 0, 1, 0 }, STEEL_DARK, M.DiamondPlate, SOLID)
	b.add("Cyl", { 50, 0.6 }, { 0, 2, 0 }, GOLD, M.Neon)
	b.add("Cyl", { 47, 0.7 }, { 0, 2.1, 0 }, STEEL_DARK, M.DiamondPlate)
	b.add("Cyl", { 12, 7 }, { 0, 8, 0 }, STEEL_DARK, M.Metal, SOLID)
	b.add("Cyl", { 21, 42 }, { 0, 32, 0 }, WHITE, nil, SOLID)
	b.add("Cyl", { 21.6, 4 }, { 0, 16, 0 }, RED)
	b.add("Cyl", { 21.6, 4 }, { 0, 49, 0 }, RED)
	for i, d in { 20, 16.6, 12, 6.6 } do
		b.add("Cyl", { d, 5 }, { 0, 50.5 + i * 5, 0 }, if i % 2 == 1 then CHEESE else RIND)
	end
	b.bar({ 0, 72, 0 }, { 0, 82, 0 }, 1, STEEL, M.Metal)
	b.add("Ball", { 3 }, { 0, 83, 0 }, RED, M.Neon, { light = 30 })
	for _, y in { 27, 40 } do
		b.add("Cyl", { 9, 1.4 }, { 0, y, -10.4 }, STEEL, M.Metal, { r = { 90, 0, 0 } })
		b.add("Cyl", { 6.6, 1.8 }, { 0, y, -10.4 }, CYAN, M.Neon, { r = { 90, 0, 0 } })
	end
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local x, z = math.cos(a), math.sin(a)
		b.add("Block", { 14, 18, 2.4 }, { x * 14, 13, z * 14 }, RED, nil, { r = { 0, -k * 90 - 45, 0 }, solid = true })
		b.add("Block", { 7, 9, 2.6 }, { x * 17, 5, z * 17 }, RIND, nil, { r = { 0, -k * 90 - 45, 0 } })
	end
	-- tower
	for _, x in { 19, 27 } do
		for _, z in { -4, 4 } do
			b.add("Block", { 1.4, 58, 1.4 }, { x, 30, z }, RIND, M.Metal, SOLID)
		end
	end
	for i = 0, 6 do
		b.add("Block", { 9, 1, 9 }, { 23, 6 + i * 8.6, 0 }, STEEL, M.DiamondPlate)
		b.bar({ 19, 6 + i * 8.6, -4 }, { 27, 13 + i * 8, -4 }, 0.7, RIND, M.Metal)
	end
	b.add("Block", { 10, 1.4, 4 }, { 15, 40, 0 }, STEEL, M.DiamondPlate)
	Kit.sign(b.add("Block", { 14, 5, 1 }, { 0, 6, -26 }, NAVY), Enum.NormalId.Front, "SQUEAK-1", GOLD)
	Kit.place(ctx, b, 38)
end

local function cheeseHill(ctx, cf: CFrame)
	local b = Kit.new("CheeseQuarry", cf)
	b.add("Cyl", { 74, 0.4 }, { 0, 0.2, 0 }, CHEESE_DARK)
	cheeseBlock(b, 4, 0, 10, 46, 20, 32, 8)
	cheeseBlock(b, 8, 20, 14, 32, 15, 22, -10)
	cheeseBlock(b, 10, 35, 15, 18, 11, 14, 14)
	cheeseBlock(b, -23, 0, -8, 15, 9, 14, 24)
	cheeseBlock(b, 21, 0, -16, 13, 10, 12, -18)
	b.bar({ -30, 0, -16 }, { -14, 30, 2 }, 1.2, STEEL, M.Metal) -- crane
	b.bar({ -14, 30, 2 }, { 0, 42, 6 }, 1.2, STEEL, M.Metal)
	b.bar({ 0, 42, 6 }, { 0, 34, 0 }, 0.5, BLACK)
	mouse(b, -8, 0, -19, 0.8, RIND)
	mouse(b, 10, 46, 13, 0.7, PINK)
	for i = 0, 4 do -- rails with a cart
		b.add("Block", { 9, 0.5, 1.6 }, { -4 + i * 0.1, 0.5, -26 - i * 3 }, STEEL_DARK)
	end
	b.add("Block", { 8, 5, 8 }, { -4, 4, -31 }, STEEL_DARK, M.Metal, SOLID)
	b.add("Ellipsoid", { 7, 4, 7 }, { -4, 7, -31 }, CHEESE)
	Kit.sign(b.add("Block", { 16, 5, 1 }, { -26, 14, -13 }, NAVY), Enum.NormalId.Front, "NO NIBBLING", CHEESE)
	Kit.place(ctx, b, 38)
end

local function ufo(ctx, cf: CFrame)
	local b = Kit.new("CheeseThief", cf)
	crater(b, 0, 0, 46)
	b.add("Cyl", { 27, 44 }, { 0, 22, 0 }, GREEN, M.Neon, { t = 0.78 })
	b.add("Cyl", { 15, 44 }, { 0, 22, 0 }, WHITE, M.Neon, { t = 0.82 })
	b.add("Ellipsoid", { 62, 13, 62 }, { 0, 47, 0 }, STEEL, M.Metal)
	b.add("Ellipsoid", { 45, 9, 45 }, { 0, 42.6, 0 }, STEEL_DARK, M.Metal)
	b.add("Cyl", { 27, 2 }, { 0, 39.6, 0 }, GREEN, M.Neon, { light = 50 })
	b.add("Ball", { 27 }, { 0, 52, 0 }, CYAN, M.Glass, { t = 0.5 })
	for i = 0, 11 do
		local a = math.rad(i * 30)
		b.add("Ball", { 3.6 }, { math.cos(a) * 29, 47, math.sin(a) * 29 }, if i % 3 == 0 then PINK elseif i % 3 == 1 then GOLD else CYAN, M.Neon)
	end
	b.add("Ellipsoid", { 9, 9, 8 }, { 0, 57, 0 }, GREEN) -- the thief
	for _, k in { -1, 1 } do
		b.add("Ball", { 3 }, { k * 2.4, 58, -3.4 }, WHITE)
		b.add("Ball", { 1.5 }, { k * 2.3, 58, -4.8 }, BLACK)
		b.bar({ k * 2, 61, 0 }, { k * 3.4, 64, 0 }, 0.6, GREEN)
	end
	cheeseBlock(b, 0, 17, 0, 11, 7, 9, 24)
	mouse(b, 15, 0, -13, 0.8, RED)
	Kit.place(ctx, b, 27)
end

local function dome(ctx, cf: CFrame)
	local b = Kit.new("MouseDome", cf)
	b.add("Cyl", { 58, 4 }, { 0, 2, 0 }, STEEL, M.Metal, SOLID)
	b.add("Cyl", { 59, 1.2 }, { 0, 3.4, 0 }, CYAN, M.Neon)
	b.add("Ball", { 54 }, { 0, 4, 0 }, CYAN, M.Glass, { t = 0.7, solid = true })
	for i = 0, 3 do
		local a = math.rad(i * 45)
		for j = 0, 5 do
			local e, f = math.rad(j * 30), math.rad(j * 30 + 30)
			b.bar({ math.cos(a) * math.cos(e) * 27.2, 4 + math.sin(e) * 27.2, math.sin(a) * math.cos(e) * 27.2 }, { math.cos(a) * math.cos(f) * 27.2, 4 + math.sin(f) * 27.2, math.sin(a) * math.cos(f) * 27.2 }, 1, WHITE)
		end
	end
	-- garden inside
	b.add("Cyl", { 50, 1 }, { 0, 4.2, 0 }, GREEN:Lerp(NAVY, 0.3), M.Grass)
	b.bar({ 0, 4, 4 }, { 0, 14, 4 }, 2, rgb(130, 92, 60), M.Wood)
	b.add("Ball", { 13 }, { 0, 18, 4 }, rgb(86, 190, 90), M.Grass)
	for i = 0, 5 do
		local a = i * 1.05
		b.add("Ball", { 2.4 }, { math.cos(a) * 6, 17 + i % 3 * 2, 4 + math.sin(a) * 6 }, CHEESE)
	end
	mouse(b, -11, 4.4, -7, 0.6, CYAN)
	mouse(b, 10, 4.4, -8, 0.6, PINK)
	b.add("Block", { 13, 12, 13 }, { 0, 6, -30 }, STEEL, M.Metal, SOLID)
	b.add("Cyl", { 9, 1 }, { 0, 6.6, -36.6 }, NAVY, nil, { r = { 90, 0, 0 } })
	b.add("Cyl", { 5, 1.4 }, { 0, 6.6, -36.6 }, GOLD, M.Neon, { r = { 90, 0, 0 } })
	Kit.place(ctx, b, 42)
end

local function bigDish(ctx, cf: CFrame)
	local b = Kit.new("BigDish", cf)
	b.add("Cyl", { 32, 4 }, { 0, 2, 0 }, STEEL_DARK, M.DiamondPlate, SOLID)
	b.add("Cyl", { 10, 26 }, { 0, 15, 0 }, STEEL, M.Metal, SOLID)
	b.add("Ball", { 12 }, { 0, 29, 0 }, STEEL_DARK, M.Metal)
	local d = Kit.new("Dish", cf * CFrame.new(0, 34, -3) * CFrame.Angles(math.rad(-48), 0, 0))
	for i, r in { 14, 26, 36, 44 } do
		d.add("Cyl", { r, 2 }, { 0, i * 2.2, 0 }, if i % 2 == 0 then DUST else WHITE)
	end
	d.add("Cyl", { 45.4, 1 }, { 0, 10, 0 }, RED, M.Neon)
	for k = 0, 2 do
		local a = math.rad(k * 120)
		d.bar({ math.cos(a) * 20, 10, math.sin(a) * 20 }, { 0, 28, 0 }, 0.9, STEEL, M.Metal)
	end
	d.add("Ball", { 5 }, { 0, 28, 0 }, GOLD, M.Neon)
	d.Model.Parent = ctx.Folder
	b.add("Block", { 14, 9, 11 }, { 14, 4.6, 13 }, NAVY, M.Metal, SOLID)
	Kit.sign(b.add("Block", { 13, 4, 0.8 }, { 0, 9, -8 }, BLACK), Enum.NormalId.Front, "1 BAR OF WI-FI", GREEN)
	mouse(b, -12, 0, -14, 0.8, GOLD)
	Kit.place(ctx, b, 25)
end

local function rover(ctx, cf: CFrame)
	local b = Kit.new("CheeseRover", cf)
	b.add("Block", { 20, 4, 32 }, { 0, 7, 0 }, WHITE, M.Metal, SOLID)
	b.add("Block", { 20.6, 1.2, 32.6 }, { 0, 6, 0 }, RIND, M.Neon)
	for _, k in { -1, 1 } do
		for _, z in { -12, 0, 12 } do
			b.add("Cyl", { 9, 5 }, { k * 12, 4.5, z }, BLACK, nil, { r = { 0, 0, 90 }, solid = true })
			b.add("Cyl", { 5, 5.4 }, { k * 12, 4.5, z }, GOLD, M.Metal, { r = { 0, 0, 90 } })
		end
		b.add("Ball", { 3 }, { k * 7, 8, -16.6 }, GOLD, M.Neon, if k == 1 then { light = 26 } else nil)
	end
	b.add("Ball", { 15 }, { 0, 13, -6 }, CYAN, M.Glass, { t = 0.5 })
	mouse(b, 0, 8.4, -6, 0.55, RED)
	cheeseBlock(b, 0, 9, 9, 15, 9, 11, 0)
	b.bar({ 8, 9, 14 }, { 8, 30, 14 }, 0.8, STEEL, M.Metal)
	b.add("Block", { 0.6, 7, 11 }, { 8, 26, 8 }, PINK)
	Kit.place(ctx, b, 20)
end

-- the statue of the first mouse on the moon
local function firstMouse(ctx, cf: CFrame)
	local b = Kit.new("FirstMouse", cf)
	b.add("Cyl", { 40, 3 }, { 0, 1.5, 0 }, ROCK, M.Slate, SOLID)
	b.add("Cyl", { 32, 6 }, { 0, 4, 0 }, ROCK_DARK, M.Slate, SOLID)
	mouse(b, -3, 7, 0, 2.1, WHITE)
	b.bar({ 14, 7, 0 }, { 14, 52, 0 }, 1.2, STEEL, M.Metal, SOLID)
	b.add("Block", { 1, 15, 24 }, { 14, 44, 12 }, CHEESE)
	for i, p in { { 40, 7 }, { 47, 13 }, { 41, 18 } } do
		b.add("Cyl", { 4 - i * 0.5, 1.4 }, { 14, p[1], p[2] }, CHEESE_DARK, nil, { r = { 0, 0, 90 } })
	end
	Kit.sign(b.add("Block", { 24, 4, 1 }, { 0, 4.4, -16.4 }, BLACK), Enum.NormalId.Front, "ONE SMALL SNACK", GOLD)
	Kit.place(ctx, b, 29)
end

local function ringPlanet(ctx, at: CFrame, d: number, color: Color3, ring: Color3)
	local b = Kit.new("RingPlanet", at * CFrame.Angles(math.rad(18), 0, math.rad(16)))
	b.add("Ball", { d }, { 0, 0, 0 }, color)
	b.add("Cyl", { d * 0.98, d * 0.12 }, { 0, d * 0.12, 0 }, color:Lerp(WHITE, 0.35))
	b.add("Cyl", { d * 0.86, d * 0.1 }, { 0, -d * 0.27, 0 }, color:Lerp(NAVY, 0.3))
	b.add("Cyl", { d * 1.9, d * 0.03 }, { 0, 0, 0 }, ring, M.Neon, { t = 0.35 })
	b.add("Cyl", { d * 1.5, d * 0.036 }, { 0, 0, 0 }, WHITE, M.Neon, { t = 0.5 })
	b.Model.Parent = ctx.Folder
end

local function gate(ctx, cf: CFrame)
	local b = Kit.new("MoonGate", cf)
	for _, s in { -1, 1 } do
		b.add("Cyl", { 15, 8 }, { s * 29, 4, 0 }, STEEL_DARK, M.DiamondPlate, SOLID)
		b.add("Cyl", { 9, 30 }, { s * 29, 22, 0 }, WHITE, nil, SOLID)
		b.add("Cyl", { 9.6, 2 }, { s * 29, 14, 0 }, CYAN, M.Neon)
		b.add("Cyl", { 9.6, 2 }, { s * 29, 30, 0 }, CYAN, M.Neon)
		b.add("Ball", { 13 }, { s * 29, 41, 0 }, CHEESE)
		b.add("Cyl", { 4, 1 }, { s * 29 - 3, 43, -5.4 }, CHEESE_DARK, nil, { r = { 80, 0, 0 } })
	end
	local sign = b.add("Block", { 44, 10, 5 }, { 0, 38, 0 }, NAVY)
	b.add("Block", { 47, 12.4, 4 }, { 0, 38, 0 }, GOLD, M.Neon)
	Kit.sign(sign, Enum.NormalId.Front, "🧀 CHEESE MOON", GOLD)
	Kit.sign(sign, Enum.NormalId.Back, "🌍 BACK TO GRAVITY", CYAN)
	mouse(b, 0, 44, 0, 0.8, RED)
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 29, 0, 0)).Position, 11)
	end
end

function CheeseMoonDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 10701, CheeseMoonDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	hopCrater(ctx)
	gate(ctx, at(0, -205))
	rocket(ctx, at(-275, 55, 30))
	ufo(ctx, at(275, 55))
	cheeseHill(ctx, at(-265, 185, 40))
	dome(ctx, at(265, 185, -35))
	bigDish(ctx, at(150, 85, -30))
	firstMouse(ctx, at(-150, 90, 30))
	cheeseHill(ctx, at(270, -172, -40))
	dome(ctx, at(-272, -170, 200))
	rover(ctx, at(-120, -175, 50))
	bigDish(ctx, at(120, -178, 20))
	rover(ctx, at(150, 200, -60))
	ufo(ctx, at(-135, 200))
	local c = ctx.Zone.Center
	ringPlanet(ctx, CFrame.new(c + Vector3.new(-250, 170, 330)), 74, rgb(236, 120, 150), GOLD)
	ringPlanet(ctx, CFrame.new(c + Vector3.new(280, 210, 280)), 46, rgb(100, 170, 255), CYAN)
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function CheeseMoonDecor.Build(hooks)
	local ctx = Kit.context(hooks, 10702, CheeseMoonDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function boulder(cf: CFrame, i: number)
		local b = Kit.new("MoonRock", cf, n(0.8, 1.7))
		b.add("Ellipsoid", { 10, 8, 9 }, { 0, 2.4, 0 }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Slate, SOLID)
		b.add("Ellipsoid", { 5, 4, 5 }, { 5, 1, 2 }, DUST, M.Slate)
		b.add("Cyl", { 2.4, 0.6 }, { 0.6, 4, -4 }, ROCK_DARK, M.Slate, { r = { 70, 0, 0 } })
		return b
	end

	Kit.along(ctx, Kit.rim(ctx, 38), 8, 8, function(cf, i)
		if i % 4 == 0 then
			local b = Kit.new("RimCheese", cf, n(0.8, 1.3))
			cheeseBlock(b, 0, 0, 0, 12, 9, 9, 0)
			return b
		elseif i % 4 == 2 then
			local b = Kit.new("RimBeacon", cf)
			b.add("Cyl", { 5, 2 }, { 0, 1, 0 }, STEEL_DARK, M.Metal, SOLID)
			b.add("Cyl", { 1.4, 13 }, { 0, 7, 0 }, STEEL, M.Metal, SOLID)
			b.add("Ball", { 4 }, { 0, 14.6, 0 }, if i % 8 == 2 then CYAN else PINK, M.Neon, if i % 8 == 2 then { light = 26 } else nil)
			return b
		end
		return boulder(cf, i)
	end)
	scatter(ctx, { count = 24, margin = 11, block = 9 }, function(cf)
		local b = Kit.new("Crater", cf, n(0.8, 1.6))
		crater(b, 0, 0, 15)
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 14, margin = 6, solid = true, block = 5 }, boulder)
	scatter(ctx, { count = 18, per = { 1, 3 }, spread = 10, margin = 5, block = 4, breakable = true }, function(cf)
		local b = Kit.new("CheeseChunk", cf, n(0.6, 1.2))
		cheeseBlock(b, 0, 0, 0, 7, 5, 5, 0)
		return b
	end)
	scatter(ctx, { count = 17, per = { 1, 3 }, spread = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("StarCrystal", cf, n(0.8, 1.5))
		local col = if i % 3 == 0 then CYAN elseif i % 3 == 1 then PINK else GOLD
		b.add("Block", { 2, 9, 2 }, { 0, 3.6, 0 }, col, M.Neon, { r = { 5, 20, 4 }, t = 0.12 })
		b.add("Block", { 1.5, 6, 1.5 }, { 2.2, 2, 0.8 }, col:Lerp(WHITE, 0.3), M.Neon, { r = { 0, 50, -24 }, t = 0.12 })
		b.add("Block", { 1.4, 5, 1.4 }, { -2, 1.8, 0.6 }, col, M.Neon, { r = { 10, 0, 26 }, t = 0.12 })
		return b
	end)
	scatter(ctx, { count = 11, margin = 5, block = 5 }, function(cf, i)
		local b = Kit.new("MouseCrew", cf, n(0.9, 1.2))
		mouse(b, 0, 0, 0, 0.7, if i % 4 == 0 then RED elseif i % 4 == 1 then CYAN elseif i % 4 == 2 then PINK else RIND)
		return b
	end)
	scatter(ctx, { count = 12, per = { 1, 2 }, spread = 9, margin = 4, block = 4, breakable = true }, function(cf, i)
		local b = Kit.new("MoonCrate", cf, n(0.9, 1.3))
		b.add("Block", { 6, 5, 5 }, { 0, 2.5, 0 }, if i % 2 == 0 then STEEL else NAVY, M.DiamondPlate, SOLID)
		b.add("Block", { 6.3, 0.8, 5.3 }, { 0, 2.6, 0 }, if i % 2 == 0 then RED else GOLD, M.Neon)
		return b
	end)
	scatter(ctx, { count = 9, margin = 5, block = 4, breakable = true }, function(cf)
		local b = Kit.new("SolarPanel", cf, n(0.9, 1.3))
		b.add("Cyl", { 1.2, 6 }, { 0, 3, 0 }, STEEL, M.Metal, SOLID)
		b.add("Block", { 13, 0.7, 7 }, { 0, 6.6, 0 }, NAVY, M.Glass, { r = { -32, 0, 0 }, reflect = 0.2 })
		b.add("Block", { 13.4, 0.5, 0.5 }, { 0, 6.9, -0.2 }, STEEL, nil, { r = { -32, 0, 0 } })
		return b
	end)
	local signs = { "JUMP!", "STARS >", "DON'T EAT THE GROUND", "GRAVITY: 30%", "MICE AT WORK", "NO CATS" }
	scatter(ctx, { count = 10, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("MoonSign", cf)
		b.add("Cyl", { 0.9, 7 }, { 0, 3.5, 0 }, STEEL, M.Metal, SOLID)
		Kit.sign(b.add("Block", { 9, 3.4, 0.6 }, { 0, 6.6, -0.5 }, NAVY, nil, { r = { 0, 0, if i % 2 == 0 then 6 else -5 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], GOLD)
		return b
	end)
	-- small and flat things
	scatter(ctx, { count = 46, margin = 13 }, function(cf, i)
		local b = Kit.new("DustHill", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 4.4), n(12, 22) }, { 0, 0, 0 }, if i % 4 == 0 then CHEESE elseif i % 2 == 0 then DUST else ROCK, M.Sandstone)
		return b
	end)
	scatter(ctx, { count = 34, per = { 2, 4 }, spread = 7, margin = 2.5 }, function(cf, i)
		local b = Kit.new("Pebble", cf, n(0.7, 1.6))
		b.add("Ellipsoid", { 3, 2.2, 2.6 }, { 0, 0.5, 0 }, if i % 5 == 0 then CHEESE else ROCK, M.Slate)
		return b
	end)
	scatter(ctx, { count = 20, per = { 3, 5 }, spread = 9, margin = 2 }, function(cf)
		local b = Kit.new("Footprint", cf)
		b.add("Ellipsoid", { 1.4, 0.2, 2.2 }, { -0.9, 0.05, 0 }, ROCK_DARK)
		b.add("Ellipsoid", { 1.4, 0.2, 2.2 }, { 0.9, 0.05, -2.2 }, ROCK_DARK)
		return b
	end)
	scatter(ctx, { count = 26, per = { 2, 3 }, spread = 14, margin = 3 }, function(cf)
		local b = Kit.new("StarDust", cf)
		b.add("Ball", { 0.9 }, { 0, n(6, 26), 0 }, if n(0, 1) < 0.5 then GOLD else WHITE, M.Neon)
		return b
	end)
end

return CheeseMoonDecor
