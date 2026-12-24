-- GrumbleSwampDecor: everything that stands on the Grumble Swamp island. Reserve() builds Mudrick, his soup pot
-- (geometry in Shared/SwampSoupPlan, played by SwampSoupService + UI/SwampSoup) and the hand-placed landmarks,
-- Build() scatters the small props on whatever ground is left.
-- Offsets are studs from the island centre; the bridge comes from -Z. Roads: avenue x = 0 / z < -60,
-- cross road z = -60, loop |x| = 365 / |z| = 265.
-- The game uses the parts SoupBoard, SoupSurface and the model Mudrick (parts MudrickJaw, MudrickLid, MudrickHead).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.SwampSoupPlan)

local GrumbleSwampDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local MUD = rgb(92, 70, 48)
local MUD_DARK = rgb(66, 50, 36)
local WATER = rgb(96, 128, 60)
local SLIME = rgb(170, 230, 70)
local MOSS = rgb(98, 132, 58)
local MOSS_LIGHT = rgb(142, 176, 74)
local BARK = rgb(88, 66, 48)
local BARK_DARK = rgb(62, 47, 36)
local PLANK = rgb(142, 106, 68)
local PLANK_OLD = rgb(112, 86, 60)
local PURPLE = rgb(126, 84, 170) -- Mudrick
local PURPLE_DARK = rgb(92, 58, 132)
local BELLY = rgb(206, 178, 224)
local CAP_RED = rgb(214, 66, 58)
local CAP_BLUE = rgb(84, 214, 226)
local CAP_PINK = rgb(236, 112, 190)
local CREAM = rgb(244, 232, 206)
local WHITE = rgb(250, 250, 245)
local GLOW = rgb(255, 214, 110)
local LILY = rgb(82, 158, 70)
local STEEL = rgb(82, 86, 94)
local RUST = rgb(168, 92, 52)
local STONE = rgb(120, 124, 108)
local BLACK = rgb(26, 22, 30)
local CAPS = { CAP_RED, CAP_BLUE, CAP_PINK, rgb(250, 176, 60) }
local SOLID = { solid = true }

GrumbleSwampDecor.Lanes = {}

local function mushroom(b, x: number, y: number, z: number, h: number, d: number, cap: Color3, glow: boolean?)
	b.add("Cyl", { d * 0.26, h }, { x, y + h / 2, z }, CREAM, nil, if h > 5 then SOLID else nil)
	b.add("Ellipsoid", { d, d * 0.56, d }, { x, y + h, z }, cap, if glow then M.Neon else nil)
	b.add("Cyl", { d * 0.84, d * 0.06 }, { x, y + h - d * 0.03, z }, CREAM)
	for i = 0, 2 do
		local a = i * 2.1 + x
		b.add("Ball", { d * 0.17 }, { x + math.cos(a) * d * 0.3, y + h + d * 0.2, z + math.sin(a) * d * 0.3 }, WHITE)
	end
end

local function lilyPad(b, x: number, z: number, d: number, y: number, flower: boolean?)
	b.add("Cyl", { d, 0.3 }, { x, y, z }, LILY)
	b.add("Wedge", { d * 0.16, 0.34, d * 0.5 }, { x, y + 0.02, z - d * 0.27 }, WATER)
	if flower then
		b.add("Ellipsoid", { d * 0.4, d * 0.24, d * 0.4 }, { x + d * 0.1, y + 0.6, z + d * 0.1 }, CAP_PINK)
		b.add("Ball", { d * 0.17 }, { x + d * 0.1, y + 1, z + d * 0.1 }, GLOW, M.Neon)
	end
end

local function lantern(b, x: number, y: number, z: number)
	b.add("Cyl", { 1.8, 2.6 }, { x, y, z }, GLOW, M.Neon, { light = 16 })
	b.add("Cyl", { 2.2, 0.4 }, { x, y + 1.5, z }, STEEL, M.Metal)
	b.add("Cyl", { 2.2, 0.4 }, { x, y - 1.5, z }, STEEL, M.Metal)
end

----------------------------------------------------------------------
-- The soup: pot, board and Mudrick
----------------------------------------------------------------------
local function soupPot(ctx)
	local b = Kit.new("SoupPot", CFrame.new(ctx.Zone.Center + Plan.Pot))
	local r, top = Plan.PotRadius, Plan.PotTop
	b.add("Cyl", { r * 2 + 22, 0.4 }, { 0, 0.2, 0 }, MUD_DARK, M.Mud)
	-- fire under it
	for i = 0, 7 do
		local a = math.rad(i * 45)
		local x, z = math.cos(a) * (r - 1), math.sin(a) * (r - 1)
		b.bar({ x * 1.35, 0.6, z * 1.35 }, { x * 0.3, 2.4, z * 0.3 }, 1.8, BARK, M.Wood)
		b.add("Ellipsoid", { 4, 5 + i % 3, 4 }, { x * 0.75, 2, z * 0.75 }, if i % 2 == 0 then rgb(255, 150, 40) else rgb(255, 210, 70), M.Neon, { t = 0.15 })
		b.add("Ellipsoid", { 5, 3.4, 4.4 }, { x * 1.62, 0.8, z * 1.62 }, STONE, M.Slate, { r = { 0, -i * 45, 0 } })
	end
	-- the pot itself: a wall you can't climb into
	b.add("Ellipsoid", { r * 2 + 1, 11, r * 2 + 1 }, { 0, 7, 0 }, STEEL, M.Metal)
	b.add("Cyl", { r * 2, top - 5 }, { 0, (top + 5) / 2, 0 }, STEEL, M.Metal, SOLID)
	b.add("Cyl", { r * 2 + 3, 1.8 }, { 0, top - 0.4, 0 }, rgb(60, 62, 70), M.Metal, SOLID)
	b.add("Cyl", { r * 2 - 1, 0.6 }, { 0, top + 0.6, 0 }, SLIME, M.Neon, { name = "SoupSurface", t = 0.1 })
	for i = 0, 5 do
		local a = i * 1.7
		b.add("Ball", { 2.4 + i % 3 }, { math.cos(a) * (3 + i * 1.6), top + 0.6, math.sin(a) * (3 + i * 1.6) }, SLIME:Lerp(WHITE, 0.3), M.Neon, { t = 0.2 })
	end
	Kit.smoke(b.add("Block", { 8, 1, 8 }, { 0, top + 1, 0 }, SLIME, M.Neon, { t = 1 }), rgb(210, 255, 150), 14, 5)
	for _, s in { -1, 1 } do -- handles and the frame
		b.add("Cyl", { 6, 1.6 }, { s * (r + 1.5), 10, 0 }, rgb(60, 62, 70), M.Metal, { r = { 90, 0, 0 } })
		b.bar({ s * (r + 11), 0, -8 }, { s * (r + 10), 17, -8 }, 1.8, BARK, M.Wood, SOLID)
		lantern(b, s * (r + 10), 18.5, -8)
	end
	-- the ladle
	b.bar({ 5, top + 1, -4 }, { 15, top + 21, -10 }, 1.3, PLANK, M.Wood)
	b.add("Ball", { 3 }, { 15, top + 21, -10 }, PLANK, M.Wood)
	Kit.place(ctx, b, r + 28)

	-- the board over Mudrick says what to do; text by SwampSoupService
	local s = Kit.new("SoupBoardStand", CFrame.new(ctx.Zone.Center + Plan.Mudrick + Vector3.new(0, 0, 16)))
	for _, k in { -1, 1 } do
		s.bar({ k * 31, 0, 0 }, { k * 29, 90, 0 }, 3.4, BARK, M.Wood, SOLID)
		s.add("Ellipsoid", { 15, 8, 13 }, { k * 29, 91, 0 }, MOSS, M.Grass)
		s.add("Block", { 1.6, 11, 1.6 }, { k * 34, 84, 0 }, MOSS_LIGHT, M.Grass)
	end
	s.add("Block", { 66, 22, 1.6 }, { 0, 77, -2 }, PLANK_OLD, M.WoodPlanks)
	s.add("Block", { 62, 19, 2.2 }, { 0, 77, -2 }, BLACK, M.SmoothPlastic, { name = "SoupBoard" })
	s.Model.Parent = ctx.Folder
end

-- a huge grumpy catfish, up to his belly in the mud. Faces the pot (-Z).
local function mudrick(ctx)
	local cf = CFrame.new(ctx.Zone.Center + Plan.Mudrick)
	local ground = Kit.new("MudrickPool", cf)
	ground.add("Cyl", { 74, 0.5 }, { 0, 0.25, 6 }, MUD, M.Mud)
	ground.add("Cyl", { 62, 0.5 }, { 0, 0.42, 6 }, MUD_DARK, M.Glass, { reflect = 0.08 })
	for i = 0, 13 do
		local a = math.rad(i * 25.7)
		ground.add("Ellipsoid", { 13, 4 + i % 3, 9 }, { math.cos(a) * 35, 0, 6 + math.sin(a) * 35 }, if i % 2 == 0 then MUD else MOSS, M.Mud, { r = { 0, -i * 25.7 + 90, 0 } })
	end
	-- tail
	ground.bar({ 16, 0, 26 }, { 24, 15, 32 }, 7, PURPLE, nil, SOLID)
	ground.add("Ellipsoid", { 5, 21, 12 }, { 26, 24, 34 }, PURPLE_DARK, nil, { r = { -18, 0, -18 } })
	ground.add("Ellipsoid", { 4, 14, 8 }, { 30, 21, 28 }, PURPLE_DARK, nil, { r = { 30, 0, -30 } })
	Kit.place(ctx, ground, 41)

	local b = Kit.new("Mudrick", cf)

	b.Model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- moved by clients, so it must arrive whole
	-- body
	b.add("Ellipsoid", { 50, 46, 44 }, { 0, 12, 6 }, PURPLE, nil, SOLID)
	b.add("Ellipsoid", { 38, 36, 12 }, { 0, 11, -12.5 }, BELLY)
	for i = 0, 2 do
		b.add("Ellipsoid", { 26 - i * 4, 1.4, 2 }, { 0, 17 - i * 6, -18.6 + i * 0.2 }, BELLY:Lerp(PURPLE, 0.4))
	end
	-- head, wide and flat
	local head = b.add("Ellipsoid", { 46, 27, 36 }, { 0, 37, 0 }, PURPLE, nil, { solid = true, name = "MudrickHead" })
	b.Model.PrimaryPart = head
	b.add("Ellipsoid", { 42, 9, 32 }, { 0, 30.4, -3.4 }, BLACK) -- the open mouth behind the jaw
	b.add("Ellipsoid", { 43, 6.5, 33 }, { 0, 34, -4 }, PURPLE_DARK) -- upper lip
	b.add("Ellipsoid", { 41, 8, 32 }, { 0, 28.4, -4 }, BELLY, nil, { name = "MudrickJaw" })
	for _, s in { -1, 1 } do
		-- eyes on top, heavy lids and angry brows
		b.add("Ball", { 11 }, { s * 11, 48, -9 }, PURPLE)
		b.add("Ball", { 9.4 }, { s * 11, 48.4, -10.6 }, rgb(255, 226, 90))
		b.add("Ellipsoid", { 3, 4.6, 1.6 }, { s * 10.2, 48, -15 }, BLACK)
		b.add("Ellipsoid", { 10.6, 6, 10.4 }, { s * 11, 51.4, -10.2 }, PURPLE_DARK, nil, { r = { 0, 0, s * 20 }, name = "MudrickLid" })
		b.bar({ s * 4.6, 50.4, -15.6 }, { s * 17, 55.4, -13 }, 2.4, MOSS, M.Grass)
		-- whiskers
		b.bar({ s * 18, 34, -13 }, { s * 30, 38, -20 }, 1.8, PURPLE_DARK)
		b.bar({ s * 30, 38, -20 }, { s * 40, 30, -23 }, 1.4, PURPLE_DARK)
		b.bar({ s * 40, 30, -23 }, { s * 44, 20, -22 }, 0.9, PURPLE_DARK)
		b.bar({ s * 12, 27, -17 }, { s * 17, 18, -24 }, 1.3, PURPLE_DARK)
		b.bar({ s * 17, 18, -24 }, { s * 16, 9, -25 }, 0.8, PURPLE_DARK)
		b.add("Ball", { 1.6 }, { s * 4, 38.6, -18 }, BLACK)
		-- fins folded over the belly
		b.add("Ellipsoid", { 9, 22, 13 }, { s * 25, 20, -4 }, PURPLE, nil, { r = { 30, 0, s * 24 } })
		b.add("Ellipsoid", { 19, 9, 5 }, { s * 14, 12, -20 }, PURPLE_DARK, nil, { r = { 0, s * 18, s * -14 } })
		for k = 0, 2 do -- spots
			b.add("Ellipsoid", { 5 - k, 5 - k, 1.6 }, { s * (16 + k * 3.6), 41 - k * 3, -11.6 + k * 4.4 }, PURPLE_DARK, nil, { r = { 0, s * -40, 0 } })
		end
	end
	-- mushrooms and moss grow on him, he hates it
	b.add("Ellipsoid", { 28, 7, 20 }, { 0, 49, 6 }, MOSS, M.Grass)
	mushroom(b, 0, 50, 4, 9, 13, CAP_RED)
	mushroom(b, 8, 50, 9, 5, 8, CAP_PINK)
	mushroom(b, -8, 50, 8, 6, 9, CAP_BLUE, true)
	mushroom(b, 21, 32, 14, 4, 7, CAP_RED)
	-- a bird that is not afraid of him
	b.add("Ellipsoid", { 4, 3.4, 5 }, { -13, 56.6, -7 }, rgb(255, 170, 70))
	b.add("Ball", { 2.8 }, { -13, 59, -9 }, rgb(255, 170, 70))
	b.add("Wedge", { 1, 1, 1.8 }, { -13, 58.8, -11 }, rgb(255, 90, 60))
	b.Model.Parent = ctx.Folder
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
local function hollowTree(ctx, cf: CFrame, scale: number)
	local b = Kit.new("HollowTree", cf, scale)
	b.add("Cyl", { 24, 16 }, { 0, 8, 0 }, BARK, M.Wood, SOLID)
	b.add("Cyl", { 19, 18 }, { 1, 25, 0 }, BARK, M.Wood, SOLID)
	b.add("Cyl", { 15, 14 }, { 2, 40, 1 }, BARK, M.Wood, { solid = true, r = { 6, 0, -6 } })
	for i = 0, 7 do -- roots
		local a = math.rad(i * 45 + 12)
		b.bar({ math.cos(a) * 9, 8, math.sin(a) * 9 }, { math.cos(a) * 22, 0, math.sin(a) * 22 }, 5, BARK_DARK, M.Wood)
	end
	-- a crooked face nobody carved
	for _, s in { -1, 1 } do
		b.add("Ellipsoid", { 4.4, 5.4, 2 }, { s * 4.6, 24, -9 }, GLOW, M.Neon, { r = { 0, 0, s * 20 } })
	end
	b.add("Ellipsoid", { 10, 13, 4 }, { 0, 7, -11 }, BLACK)
	b.add("Ellipsoid", { 4, 4, 2 }, { 0, 5, -12.6 }, SLIME, M.Neon, { light = 14 })
	for i, p in { { -20, 50, 4 }, { 22, 54, -4 }, { 6, 62, 14 }, { -4, 58, -16 }, { 18, 46, 14 }, { -16, 44, -12 } } do
		b.bar({ 2, 40, 1 }, p, 4.4 - i * 0.3, BARK, M.Wood)
		b.add("Ellipsoid", { 25, 11, 23 }, { p[1], p[2] + 2, p[3] }, if i % 2 == 0 then MOSS else MOSS_LIGHT, M.Grass)
		for k = 0, 2 do -- hanging moss
			local a = k * 2.1 + i
			local h = 8 + (i * k) % 7
			b.add("Block", { 1.6, h, 1.6 }, { p[1] + math.cos(a) * 9, p[2] - 2 - h / 2, p[3] + math.sin(a) * 9 }, MOSS_LIGHT, M.Grass, { r = { 0, k * 40, 0 } })
		end
	end
	mushroom(b, 12, 15, -6, 2, 8, CAP_BLUE, true)
	mushroom(b, -11, 21, -5, 2, 7, CAP_BLUE, true)
	Kit.place(ctx, b, 25 * scale)
end

-- the school bus that took the wrong turn
local function sunkenBus(ctx, cf: CFrame)
	local p = Kit.new("BusPond", cf)
	p.add("Cyl", { 62, 0.5 }, { 0, 0.25, 0 }, MUD_DARK, M.Mud)
	p.add("Cyl", { 54, 0.5 }, { 0, 0.42, 0 }, WATER, M.Glass, { reflect = 0.1 })
	for i = 0, 5 do
		local a = i * 1.1 + 0.4
		lilyPad(p, math.cos(a) * 22, math.sin(a) * 22, 6 + i % 3, 0.8, i % 2 == 0)
	end
	Kit.place(ctx, p, 33)
	local b = Kit.new("SunkenBus", cf * CFrame.new(0, 2, 0) * CFrame.Angles(math.rad(12), math.rad(18), math.rad(9)))
	local yellow = rgb(222, 170, 48)
	b.add("Block", { 15, 13, 40 }, { 0, 6, 3 }, yellow, M.SmoothPlastic, SOLID)
	b.add("Block", { 14, 1.4, 38 }, { 0, 13, 3 }, yellow:Lerp(WHITE, 0.2), nil, SOLID)
	b.add("Block", { 13, 7, 8 }, { 0, 3, -20 }, yellow, nil, SOLID)
	b.add("Block", { 15.4, 1, 40.4 }, { 0, 4, 3 }, BLACK)
	b.add("Block", { 13, 5, 0.6 }, { 0, 9, -17.2 }, rgb(150, 200, 190), M.Glass)
	for _, s in { -1, 1 } do
		for k = 0, 4 do
			b.add("Block", { 0.5, 4.4, 5.4 }, { s * 7.6, 9, -11 + k * 7 }, if (k + s) % 3 == 0 then BLACK else rgb(150, 200, 190), M.Glass)
		end
		b.add("Ball", { 2.4 }, { s * 4.4, 3.6, -24 }, GLOW, M.Neon, { light = if s == 1 then 18 else nil })
		b.add("Cyl", { 7, 2.4 }, { s * 7, 0, -13 }, BLACK, nil, { r = { 0, 0, 90 } })
		b.add("Cyl", { 7, 2.4 }, { s * 7, 0, 16 }, BLACK, nil, { r = { 0, 0, 90 } })
	end
	Kit.sign(b.add("Block", { 11, 2.6, 0.6 }, { 0, 12.6, -17.4 }, BLACK), Enum.NormalId.Front, "NOT LOST", GLOW)
	b.add("Block", { 5, 0.4, 9 }, { 3, 14, 8 }, RUST, M.CorrodedMetal)
	b.add("Ellipsoid", { 10, 2.4, 16 }, { -2, 14, 14 }, MOSS, M.Grass)
	b.Model.Parent = ctx.Folder
end

local function frog(b, x: number, y: number, z: number, s: number, col: Color3, crown: boolean?)
	local belly = col:Lerp(WHITE, 0.55)
	b.add("Ellipsoid", { 12 * s, 9 * s, 13 * s }, { x, y + 4.4 * s, z }, col, nil, if s > 0.8 then SOLID else nil)
	b.add("Ellipsoid", { 9.6 * s, 7 * s, 4 * s }, { x, y + 3.8 * s, z - 4.9 * s }, belly)
	b.add("Ellipsoid", { 10.6 * s, 6 * s, 8 * s }, { x, y + 9 * s, z - 3 * s }, col)
	b.add("Ellipsoid", { 9.8 * s, 0.7 * s, 7.6 * s }, { x, y + 8.4 * s, z - 3.5 * s }, BLACK)
	for _, k in { -1, 1 } do
		b.add("Ball", { 3.8 * s }, { x + k * 3.2 * s, y + 12 * s, z - 3.4 * s }, col)
		b.add("Ball", { 2.6 * s }, { x + k * 3.3 * s, y + 12.3 * s, z - 4.5 * s }, WHITE)
		b.add("Ball", { 1.3 * s }, { x + k * 3.2 * s, y + 12.3 * s, z - 5.6 * s }, BLACK)
		b.add("Ellipsoid", { 5 * s, 5 * s, 9 * s }, { x + k * 6.4 * s, y + 2.6 * s, z + 2 * s }, col)
		b.add("Ellipsoid", { 5 * s, 1.4 * s, 5 * s }, { x + k * 6 * s, y + 0.7 * s, z - 5 * s }, col)
	end
	if crown then
		b.add("Cyl", { 5.6 * s, 1.6 * s }, { x, y + 13.4 * s, z - 1 * s }, rgb(255, 205, 60), M.Foil)
		for i = 0, 4 do
			local a = math.rad(i * 72)
			b.add("Ball", { 1.2 * s }, { x + math.cos(a) * 2.5 * s, y + 15 * s, z - s + math.sin(a) * 2.5 * s }, rgb(255, 205, 60), M.Neon)
		end
	end
end

-- a pond with a frog king and his audience
local function frogKing(ctx, cf: CFrame)
	local b = Kit.new("FrogKing", cf)
	b.add("Cyl", { 82, 0.5 }, { 0, 0.25, 0 }, MUD, M.Mud)
	b.add("Cyl", { 72, 0.5 }, { 0, 0.42, 0 }, WATER, M.Glass, { reflect = 0.1 })
	b.add("Ellipsoid", { 34, 7, 32 }, { 0, 0.6, 6 }, STONE, M.Slate, SOLID)
	b.add("Ellipsoid", { 26, 9, 24 }, { 0, 3.6, 6 }, MOSS, M.Grass, SOLID)
	frog(b, 0, 7, 6, 1.9, rgb(96, 190, 86), true)
	for i, p in { { -20, -14 }, { 0, -24 }, { 20, -15 }, { -27, 10 }, { 28, 8 } } do
		lilyPad(b, p[1], p[2], 11, 0.9, false)
		frog(b, p[1], 1, p[2], 0.55, if i % 2 == 0 then rgb(236, 150, 60) else rgb(90, 180, 200))
	end
	for i = 0, 8 do
		local a = i * 0.7
		lilyPad(b, math.cos(a) * 31, math.sin(a) * 31, 5 + i % 3 * 1.4, 0.75, i % 3 == 0)
	end
	Kit.place(ctx, b, 44)
end

-- fishing shack on stilts: BAIT & WI-FI
local function baitShack(ctx, cf: CFrame)
	local b = Kit.new("BaitShack", cf)
	b.add("Cyl", { 66, 0.5 }, { 0, 0.3, 0 }, WATER, M.Glass, { reflect = 0.1 })
	b.add("Cyl", { 72, 0.4 }, { 0, 0.2, 0 }, MUD, M.Mud)
	for _, x in { -14, 14 } do
		for _, z in { -10, 14 } do
			b.bar({ x * 1.15, 0, z * 1.15 }, { x, 9, z }, 2, BARK, M.Wood, SOLID)
		end
	end
	b.add("Block", { 36, 1.4, 34 }, { 0, 9, 0 }, PLANK, M.WoodPlanks, SOLID)
	b.add("Block", { 26, 15, 18 }, { 0, 17, 6 }, PLANK_OLD, M.WoodPlanks, { solid = true, r = { 0, 0, 3 } })
	b.add("Block", { 18, 1.4, 25 }, { -8, 28, 6 }, RUST, M.CorrodedMetal, { r = { 0, 0, 27 }, solid = true })
	b.add("Block", { 18, 1.4, 25 }, { 8, 28.6, 6 }, rgb(130, 78, 50), M.CorrodedMetal, { r = { 0, 0, -22 }, solid = true })
	b.add("Block", { 7, 11, 0.8 }, { -5, 15, -3.4 }, BARK_DARK, M.Wood)
	b.add("Block", { 8, 6, 0.8 }, { 6, 18, -3.6 }, GLOW, M.Neon, { t = 0.1 })
	b.add("Block", { 9, 0.8, 1.2 }, { 6, 18, -3.8 }, PLANK, M.Wood)
	Kit.sign(b.add("Block", { 21, 5, 1 }, { 0, 31, -7 }, BLACK, nil, { r = { 0, 0, -4 } }), Enum.NormalId.Front, "BAIT & WI-FI", SLIME)
	for i = 0, 7 do -- steps down to the shore
		b.add("Block", { 9, 1, 3.4 }, { 0, 8.4 - i * 1.06, -18 - i * 3 }, PLANK, M.WoodPlanks, SOLID)
	end
	for _, s in { -1, 1 } do
		b.bar({ s * 17, 9, -16 }, { s * 17, 20, -16 }, 1, BARK, M.Wood)
		lantern(b, s * 17, 18, -17.6)
		b.bar({ s * 17, 14, -16 }, { s * 17, 14, 16 }, 0.6, BARK, M.Wood)
	end
	b.bar({ 14, 24, 12 }, { 14, 46, 12 }, 0.8, STEEL, M.Metal) -- the antenna
	b.add("Ellipsoid", { 9, 9, 2.4 }, { 14, 46, 11 }, WHITE, nil, { r = { -30, 25, 0 } })
	b.add("Ball", { 1.8 }, { 13, 47, 8.6 }, CAP_RED, M.Neon)
	-- a rowing boat
	b.add("Ellipsoid", { 8, 5, 18 }, { 25, 1, -14 }, PLANK, M.Wood, { r = { 0, 25, 0 } })
	b.add("Ellipsoid", { 6, 3, 15 }, { 25, 2.6, -14 }, BARK_DARK, M.Wood, { r = { 0, 25, 0 } })
	Kit.place(ctx, b, 40)
end

local function mushroomGrove(ctx, cf: CFrame)
	local b = Kit.new("MushroomGrove", cf)
	b.add("Ellipsoid", { 62, 5, 58 }, { 0, 0, 0 }, MOSS, M.Grass)
	for i, p in { { 0, 0, 30, 34 }, { -19, 8, 18, 22 }, { 18, 10, 21, 23 }, { -10, -18, 13, 17 }, { 14, -16, 15, 17 }, { 3, 22, 10, 14 }, { -26, -8, 7, 10 }, { 27, -5, 8, 10 }, { 0, -26, 5, 8 } } do
		mushroom(b, p[1], 1, p[2], p[3], p[4], CAPS[i % 4 + 1], i % 3 == 0)
	end
	b.add("Ball", { 1 }, { 0, 12, -10 }, CAP_BLUE, M.Neon, { light = 40 })
	Kit.place(ctx, b, 31)
end

-- an airboat hanging in a tree-high pile of mud: somebody took the ramp too fast
local function airboat(ctx, cf: CFrame)
	local b = Kit.new("AirboatWreck", cf)
	b.add("Ellipsoid", { 44, 22, 38 }, { 0, 2, 4 }, MUD, M.Mud, SOLID)
	b.add("Ellipsoid", { 28, 18, 26 }, { 6, 8, 8 }, MOSS, M.Grass, SOLID)
	local d = Kit.new("Airboat", cf * CFrame.new(0, 17, 0) * CFrame.Angles(math.rad(38), math.rad(-12), math.rad(8)))
	d.add("Block", { 13, 3, 26 }, { 0, 0, 0 }, rgb(214, 74, 54), nil, SOLID)
	d.add("Wedge", { 13, 3, 7 }, { 0, 0, -16.4 }, rgb(214, 74, 54), nil, { solid = true, r = { 0, 0, 180 } })
	d.add("Block", { 13.4, 0.8, 26.4 }, { 0, 1.4, 0 }, WHITE)
	d.add("Block", { 5, 5, 4 }, { 0, 4, -1 }, BLACK)
	d.add("Block", { 5, 7, 1.4 }, { 0, 6, 1.6 }, BLACK)
	d.add("Block", { 6, 6, 5 }, { 0, 5, 8 }, STEEL, M.Metal)
	for i = 0, 11 do
		local a, n = math.rad(i * 30), math.rad(i * 30 + 30)
		d.bar({ math.cos(a) * 8, 12 + math.sin(a) * 8, 12 }, { math.cos(n) * 8, 12 + math.sin(n) * 8, 12 }, 0.7, STEEL, M.Metal)
	end
	for i = 0, 2 do
		d.add("Block", { 1.6, 14, 0.5 }, { 0, 12, 11 }, PLANK, M.Wood, { r = { 0, 12, i * 60 } })
	end
	d.Model.Parent = ctx.Folder
	Kit.place(ctx, b, 25)
end

-- gate over the avenue: two leaning trees and a board
local function gate(ctx, cf: CFrame)
	local b = Kit.new("SwampGate", cf)
	for _, s in { -1, 1 } do
		b.add("Cyl", { 10, 12 }, { s * 28, 6, 0 }, BARK, M.Wood, SOLID)
		b.bar({ s * 28, 10, 0 }, { s * 25, 27, 0 }, 6.4, BARK, M.Wood, SOLID)
		b.bar({ s * 25, 26, 0 }, { s * 14, 40, 0 }, 4.6, BARK, M.Wood)
		for k = 0, 3 do
			local a = math.rad(k * 90 + 30)
			b.bar({ s * 28, 5, 0 }, { s * 28 + math.cos(a) * 10, 0, math.sin(a) * 10 }, 3, BARK_DARK, M.Wood)
		end
		b.add("Ellipsoid", { 26, 12, 20 }, { s * 25, 43, 0 }, MOSS, M.Grass)
		b.add("Ellipsoid", { 18, 9, 17 }, { s * 11, 47, 1 }, MOSS_LIGHT, M.Grass)
		for k = 0, 3 do
			local h = 6 + k % 3 * 3
			b.add("Block", { 1.4, h, 1.4 }, { s * (17 + k * 5), 38 - h / 2, (k % 2 * 2 - 1) * 5 }, MOSS_LIGHT, M.Grass)
		end
		lantern(b, s * 20, 25, -3)
		b.bar({ s * 20, 26.6, -3 }, { s * 20, 33, 0 }, 0.4, BARK_DARK)
		mushroom(b, s * 35, 0, -5, 6, 8, if s < 0 then CAP_RED else CAP_BLUE, s > 0)
	end
	local sign = b.add("Block", { 36, 8, 5 }, { 0, 34, 0 }, PLANK_OLD, M.WoodPlanks)
	b.add("Block", { 38, 9.6, 4 }, { 0, 34, 0 }, BARK_DARK, M.Wood)
	Kit.sign(sign, Enum.NormalId.Front, "🐸 GRUMBLE SWAMP", SLIME)
	Kit.sign(sign, Enum.NormalId.Back, "🐸 BYE. FINALLY.", GLOW)
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 29, 0, 0)).Position, 11)
	end
end

function GrumbleSwampDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 71401, GrumbleSwampDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	soupPot(ctx)
	mudrick(ctx)
	gate(ctx, at(0, -205))
	-- the ingredients need free ground around them
	for _, kind in Plan.Ingredients do
		for _, s in kind.Spots do
			ctx.Block(ctx.Zone.Center + Vector3.new(s[1], 0, s[2]), Plan.SpotRadius)
		end
	end
	frogKing(ctx, at(-270, 70, 60))
	sunkenBus(ctx, at(272, 75, 0))
	hollowTree(ctx, at(-262, 185, 20), 1)
	hollowTree(ctx, at(262, 185, -25), 0.9)
	mushroomGrove(ctx, at(-80, 200, 0))
	airboat(ctx, at(88, 200, 200))
	baitShack(ctx, at(-275, -168, 200))
	mushroomGrove(ctx, at(272, -170, 90))
	hollowTree(ctx, at(-55, -215, 35), 0.65)
	hollowTree(ctx, at(58, -215, -20), 0.6)
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function GrumbleSwampDecor.Build(hooks)
	local ctx = Kit.context(hooks, 71402, GrumbleSwampDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function willow(cf: CFrame, i: number)
		local b = Kit.new("Willow", cf, n(0.85, 1.35))
		local lean = n(-3, 3)
		b.bar({ 0, -1, 0 }, { lean, 14, lean * 0.4 }, 2.6, BARK, M.Wood, SOLID)
		b.bar({ 0, 1.6, 0 }, { 3.4, -0.4, 2 }, 1.8, BARK_DARK, M.Wood)
		b.bar({ 0, 1.6, 0 }, { -3, -0.4, 2.4 }, 1.8, BARK_DARK, M.Wood)
		local col = if i % 2 == 0 then MOSS else MOSS_LIGHT
		b.add("Ellipsoid", { 15, 8, 14 }, { lean, 17, lean * 0.4 }, col, M.Grass)
		b.add("Ellipsoid", { 9, 6, 9 }, { lean + 1, 21, 0 }, col:Lerp(WHITE, 0.1), M.Grass)
		for k = 0, 4 do
			local a = k * 1.26 + i
			local h = 7 + (k * 3 + i) % 4
			b.add("Block", { 1.7, h, 0.7 }, { lean + math.cos(a) * 6.4, 16 - h / 2, math.sin(a) * 6.2 }, col:Lerp(GLOW, 0.12), M.Grass, { r = { 0, -math.deg(a) + 90, 0 } })
		end
		return b
	end

	Kit.along(ctx, Kit.rim(ctx, 38), 8, 8, function(cf, i)
		if i % 4 == 0 then
			local b = Kit.new("MossRock", cf, n(1, 1.7))
			b.add("Ellipsoid", { 12, 9, 10 }, { 0, 2, 0 }, STONE, M.Slate, SOLID)
			b.add("Ellipsoid", { 9, 4, 8 }, { 0.6, 6, 0 }, MOSS, M.Grass)
			return b
		elseif i % 4 == 2 then
			local b = Kit.new("RimShrooms", cf, n(0.9, 1.4))
			mushroom(b, 0, 0, 0, 11, 12, CAPS[i % 4 + 1], i % 3 == 0)
			mushroom(b, 5, 0, 3, 5, 7, CAPS[(i + 1) % 4 + 1])
			return b
		end
		return willow(cf, i)
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 20, margin = 6, block = 5, breakable = true }, willow)
	scatter(ctx, { count = 14, margin = 12, block = 10 }, function(cf, i)
		local b = Kit.new("SwampPuddle", cf, n(0.9, 1.5))
		b.add("Cyl", { 20, 0.24 }, { 0, 0.12, 0 }, MUD, M.Mud)
		b.add("Cyl", { 16, 0.3 }, { 0, 0.18, 0 }, WATER, M.Glass, { reflect = 0.08 })
		lilyPad(b, 3, 2, 4.6, 0.45, i % 2 == 0)
		lilyPad(b, -3.6, -2, 3.6, 0.45)
		b.add("Ball", { 1.6 }, { -1, 0.3, 4 }, SLIME, M.Neon, { t = 0.3 })
		b.add("Ball", { 1 }, { 1.6, 0.3, -4 }, SLIME, M.Neon, { t = 0.3 })
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("Toadstool", cf, n(0.7, 1.3))
		mushroom(b, 0, 0, 0, 5.4, 6.4, CAPS[i % 4 + 1], i % 4 == 0)
		return b
	end)
	scatter(ctx, { count = 13, per = { 1, 2 }, spread = 12, margin = 5, solid = true, block = 5, breakable = true }, function(cf, i)
		local b = Kit.new("RottenLog", cf, n(0.8, 1.4))
		b.add("Cyl", { 4.4, 15 }, { 0, 2, 0 }, BARK, M.Wood, { r = { 0, 0, 90 }, solid = true })
		b.add("Cyl", { 3.2, 15.2 }, { 0, 2, 0 }, BARK_DARK, M.Wood, { r = { 0, 0, 90 } })
		b.add("Ellipsoid", { 8, 1.8, 4 }, { -1, 4, 0 }, MOSS, M.Grass)
		b.add("Cyl", { 3, 0.6 }, { 4, 3.4, -2.2 }, CAPS[i % 4 + 1], nil, { r = { 20, 0, 0 } })
		return b
	end)
	scatter(ctx, { count = 11, per = { 1, 2 }, spread = 9, margin = 4, block = 4, breakable = true }, function(cf)
		local b = Kit.new("SwampStump", cf, n(0.8, 1.5))
		b.add("Cyl", { 6, 4 }, { 0, 1.8, 0 }, BARK, M.Wood, SOLID)
		b.add("Cyl", { 5, 0.3 }, { 0, 3.9, 0 }, PLANK, M.Wood)
		b.bar({ 2, 1.6, 0 }, { 5, -0.2, 1 }, 1.6, BARK_DARK, M.Wood)
		b.bar({ -2, 1.6, 0 }, { -4.6, -0.2, -1.6 }, 1.6, BARK_DARK, M.Wood)
		return b
	end)
	scatter(ctx, { count = 11, margin = 5, block = 4 }, function(cf, i)
		local b = Kit.new("SwampFrog", cf, n(0.8, 1.3))
		frog(b, 0, 0, 0, 0.4, if i % 3 == 0 then rgb(236, 150, 60) elseif i % 3 == 1 then rgb(96, 190, 86) else rgb(90, 180, 200))
		return b
	end)
	local signs = { "KEEP OUT", "NO YELLING", "SOUP >", "TOO LOUD!", "MUD: FREE", "WHO TOOK MY SOCK" }
	scatter(ctx, { count = 10, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("GrumpySign", cf)
		b.add("Cyl", { 0.9, 7 }, { 0, 3.5, 0 }, BARK, M.Wood, SOLID)
		Kit.sign(b.add("Block", { 9, 3.4, 0.6 }, { 0, 6.6, -0.5 }, PLANK, M.Wood, { r = { 0, 0, if i % 2 == 0 then 7 else -6 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], BLACK)
		return b
	end)
	scatter(ctx, { count = 9, margin = 5, block = 3, breakable = true }, function(cf)
		local b = Kit.new("SwampLantern", cf)
		b.bar({ 0, 0, 0 }, { 0.6, 11, 0 }, 1.1, BARK, M.Wood, SOLID)
		b.bar({ 0.6, 10.6, 0 }, { 4, 11.4, 0 }, 0.7, BARK, M.Wood)
		lantern(b, 4, 9, 0)
		return b
	end)
	-- small and flat things
	scatter(ctx, { count = 46, per = { 2, 4 }, spread = 6, margin = 2.5 }, function(cf)
		local b = Kit.new("Cattail", cf, n(0.8, 1.4))
		b.bar({ 0, 0, 0 }, { 0.5, 8, 0 }, 0.35, MOSS_LIGHT)
		b.add("Cyl", { 1, 2.4 }, { 0.5, 8, 0 }, BARK_DARK)
		b.bar({ 0.8, 0, 0.6 }, { 2, 6, 1 }, 0.4, MOSS)
		return b
	end)
	scatter(ctx, { count = 46, margin = 13 }, function(cf, i)
		local b = Kit.new("MossHill", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 3.8), n(12, 22) }, { 0, 0, 0 }, if i % 3 == 0 then MOSS elseif i % 3 == 1 then MOSS_LIGHT else MUD, if i % 3 == 2 then M.Mud else M.Grass)
		return b
	end)
	scatter(ctx, { count = 34, per = { 2, 4 }, spread = 8, margin = 2.5 }, function(cf, i)
		local b = Kit.new("Fern", cf, n(0.8, 1.6))
		for k = 0, 2 do
			b.add("Wedge", { 0.5, 1.4, 4.4 }, { 0, 1, 0 }, if i % 2 == 0 then LILY else MOSS_LIGHT, M.Grass, { r = { -28, k * 120, 0 } })
		end
		return b
	end)
	scatter(ctx, { count = 30, per = { 2, 3 }, spread = 10, margin = 3 }, function(cf)
		local b = Kit.new("Firefly", cf)
		b.add("Ball", { 0.8 }, { 0, n(3, 11), 0 }, rgb(225, 255, 120), M.Neon)
		return b
	end)
end

return GrumbleSwampDecor
