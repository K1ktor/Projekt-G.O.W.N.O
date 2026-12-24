-- CandyLandDecor: everything that stands on the Candy Land island. Reserve() builds the Color Crunch stage
-- (geometry in Shared/ColorCrunchPlan, played by ColorCrunchService + UI/ColorCrunch) and the hand-placed
-- landmarks, Build() scatters the small props on whatever ground is left.
-- Offsets are studs from the island centre; roads: avenue x = 0 / z > 98, ring of radius 118 around (0, -20),
-- cross road z = -20 outside of it, loop |x| = 365 / |z| = 265.
-- ColorCrunchService uses the parts CrunchTile_1..64 and CrunchSign.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.BiomeKit)
local Plan = require(ReplicatedStorage.Shared.ColorCrunchPlan)
local Config = require(ReplicatedStorage.Shared.Config)

local CandyLandDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local PINK = rgb(255, 120, 190)
local HOT = rgb(255, 60, 150)
local MINT = rgb(140, 240, 205)
local SKY = rgb(110, 210, 255)
local LEMON = rgb(255, 228, 90)
local GRAPE = rgb(170, 100, 235)
local ORANGE = rgb(255, 150, 60)
local RED = rgb(235, 50, 70)
local LIME = rgb(150, 230, 80)
local CREAM = rgb(255, 246, 228)
local WHITE = rgb(252, 252, 255)
local CHOCO = rgb(108, 62, 40)
local CHOCO_DARK = rgb(76, 42, 30)
local COOKIE = rgb(214, 158, 92)
local WAFER = rgb(238, 196, 128)
local GINGER = rgb(190, 118, 62)
local DARK = rgb(40, 28, 44)
local CANDY = { PINK, SKY, LEMON, GRAPE, LIME, ORANGE, RED, MINT }
local SOLID = { solid = true }

CandyLandDecor.Lanes = {}

----------------------------------------------------------------------
-- Color Crunch stage
----------------------------------------------------------------------
local function stage(ctx)
	local origin = CFrame.new(ctx.Zone.Center + Plan.Stage)
	local b = Kit.new("CrunchStage", origin)
	local top, half, edge = Plan.Deck, Plan.Half, Plan.Border
	local outer = half + edge
	-- whipped cream below: this is where you land
	b.add("Cyl", { outer * 2 + 26, 0.3 }, { 0, 0.15, 0 }, CREAM, M.SmoothPlastic)
	b.add("Cyl", { outer * 2 + 28, 0.2 }, { 0, 0.1, 0 }, HOT, M.Neon)
	for i = 0, 11 do
		local a = i * 2.4
		local r = 8 + i * 3.6
		b.add("Ellipsoid", { 12 + i % 3 * 3, 3 + i % 2, 12 + i % 3 * 3 }, { math.cos(a) * r, 0, math.sin(a) * r }, WHITE)
	end
	-- frame of the floor + candy cane pillars
	for k = 0, 3 do
		local f = Kit.new("Frame", origin * CFrame.Angles(0, k * math.pi / 2, 0))
		f.add("Block", { outer * 2, 1.6, edge }, { 0, top - 0.8, half + edge / 2 }, WAFER, M.WoodPlanks, SOLID)
		f.add("Block", { outer * 2 + 0.6, 0.5, 0.6 }, { 0, top - 0.8, outer }, HOT, M.Neon)
		f.add("Block", { half * 2, 0.12, 0.8 }, { 0, top + 0.04, half + 0.5 }, WHITE, M.Neon)
		for _, x in { -outer + 3, -outer / 3, outer / 3 } do
			f.add("Cyl", { 4, top - 1.6 }, { x, (top - 1.6) / 2, outer - 3 }, WHITE, nil, SOLID)
			for s = 0, 2 do
				f.add("Cyl", { 4.3, 1.3 }, { x, 1.8 + s * 3.2, outer - 3 }, RED, nil, { r = { 14, 0, 0 } })
			end
		end
		-- stairs: chocolate bars
		for s = 1, 11 do
			f.add("Block", { 22, s, 2 }, { 0, s / 2, outer + (12 - s) * 2 - 1 }, if s % 2 == 0 then CHOCO else CHOCO_DARK, M.SmoothPlastic, SOLID)
		end
		for _, x in { -12.4, 12.4 } do
			f.bar({ x, 0, outer + 23 }, { x, 7, outer + 23 }, 1.4, WHITE)
			f.add("Ball", { 5 }, { x, 9, outer + 23 }, CANDY[k * 2 + (if x < 0 then 1 else 2)], M.Neon)
		end
		-- lollipops on the corners
		f.bar({ outer - 2, top, outer - 2 }, { outer - 2, top + 17, outer - 2 }, 1.4, WHITE, nil, SOLID)
		f.add("Cyl", { 12, 2 }, { outer - 2, top + 21, outer - 2 }, CANDY[k + 1], nil, { r = { 90, 45, 0 } })
		f.add("Cyl", { 8, 2.3 }, { outer - 2, top + 21, outer - 2 }, WHITE, nil, { r = { 90, 45, 0 } })
		f.add("Cyl", { 4.4, 2.6 }, { outer - 2, top + 21, outer - 2 }, CANDY[k + 5], nil, { r = { 90, 45, 0 } })
		for _, c in f.Model:GetChildren() do
			c.Parent = b.Model
		end
	end
	-- the tiles
	for i = 1, Plan.Count do
		local p = Plan.TilePos(i)
		local x, z = (i - 1) % Plan.Size, (i - 1) // Plan.Size
		local t = b.add("Block", { Plan.Tile - 0.3, 1.6, Plan.Tile - 0.3 }, { p.X, top - 0.8, p.Z }, Config.ColorCrunch.Palette[(x + z) % 6 + 1].Color, M.SmoothPlastic, { solid = true, name = "CrunchTile_" .. i })
		t.CastShadow = false -- its looks change all the time
	end
	-- floating cube with the colour of the round
	local sign = b.add("Block", { 20, 13, 20 }, { 0, top + 40, 0 }, WHITE, M.SmoothPlastic, { name = "CrunchSign" })
	sign.CastShadow = false
	b.add("Block", { 21.4, 1.4, 21.4 }, { 0, top + 47, 0 }, HOT, M.Neon)
	b.add("Block", { 21.4, 1.4, 21.4 }, { 0, top + 33, 0 }, HOT, M.Neon)
	b.add("Ellipsoid", { 20, 9, 20 }, { 0, top + 50, 0 }, CREAM)
	b.add("Ellipsoid", { 13, 8, 13 }, { 0, top + 54, 0 }, CREAM)
	b.add("Ball", { 6 }, { 0, top + 60, 0 }, RED)
	Kit.place(ctx, b, 101)
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
local function icing(b, x0: number, x1: number, y: number, z: number, count: number)
	for i = 0, count - 1 do
		b.add("Ellipsoid", { (x1 - x0) / count * 1.05, 2.4 + i % 2 * 1.6, 1.8 }, { x0 + (x1 - x0) * (i + 0.5) / count, y, z }, WHITE)
	end
end

local function lollipop(b, x: number, z: number, h: number, d: number, c1: Color3, c2: Color3, yaw: number)
	b.bar({ x, 0, z }, { x, h, z }, d * 0.11, WHITE, nil, SOLID)
	local y = h + d * 0.42
	b.add("Cyl", { d, d * 0.2 }, { x, y, z }, c1, nil, { r = { 90, yaw, 0 }, solid = true })
	b.add("Cyl", { d * 0.7, d * 0.23 }, { x, y, z }, c2, nil, { r = { 90, yaw, 0 } })
	b.add("Cyl", { d * 0.4, d * 0.26 }, { x, y, z }, c1, nil, { r = { 90, yaw, 0 } })
	b.add("Cyl", { d * 0.16, d * 0.29 }, { x, y, z }, c2, nil, { r = { 90, yaw, 0 } })
end

local function cane(b, x: number, z: number, h: number, thick: number, side: number)
	for i = 0, 5 do
		b.add("Cyl", { thick, h / 6 + 0.05 }, { x, h * (i + 0.5) / 6, z }, if i % 2 == 0 then WHITE else RED, nil, if i < 3 then SOLID else nil)
	end
	local last = { x, h, z }
	for i = 1, 4 do
		local a = math.rad(i * 45)
		local r = thick * 1.7
		local p = { x + side * (r - math.cos(a) * r), h + math.sin(a) * r, z }
		b.bar(last, p, thick, if i % 2 == 1 then RED else WHITE)
		last = p
	end
end

local function gingerbreadHouse(ctx, cf: CFrame)
	local b = Kit.new("GingerbreadHouse", cf)
	b.add("Block", { 52, 1.6, 46 }, { 0, 0.8, 2 }, COOKIE, M.SmoothPlastic, SOLID)
	b.add("Block", { 40, 20, 32 }, { 0, 11.6, 4 }, GINGER, M.SmoothPlastic, SOLID)
	for _, s in { -1, 1 } do
		b.add("Block", { 29, 2.4, 40 }, { s * 11.6, 28.4, 4 }, CHOCO, M.SmoothPlastic, { r = { 0, 0, s * -42 }, solid = true })
		b.add("Block", { 29.6, 1, 40.6 }, { s * 11.9, 29.9, 4 }, PINK, nil, { r = { 0, 0, s * -42 } })
		for i = 0, 2 do -- gumdrops on the roof
			for k = 0, 2 do
				b.add("Ball", { 3.4 }, { s * (5 + i * 7), 36 - i * 6.3, -8 + k * 12 }, CANDY[(i * 3 + k) % 8 + 1])
			end
		end
		for z = 0, 3 do
			b.add("Ball", { 3 }, { s * 20.4, 2.8, -10 + z * 9.4 }, CANDY[z + 1])
		end
		-- windows
		b.add("Block", { 7, 7, 0.6 }, { s * 12.4, 12, -12.2 }, LEMON, M.Neon, { t = 0.1 })
		b.add("Block", { 7.8, 0.8, 0.9 }, { s * 12.4, 12, -12.4 }, WHITE)
		b.add("Block", { 0.8, 7.8, 0.9 }, { s * 12.4, 12, -12.4 }, WHITE)
		cane(b, s * 22, -18, 13, 1.8, -s)
		icing(b, if s < 0 then -21 else 1, if s < 0 then -1 else 21, 21.4, -12.4, 4)
	end
	for i = 0, 3 do -- gables
		b.add("Block", { 32 - i * 9, 4.6, 0.8 }, { 0, 23.6 + i * 4.4, -11.8 }, GINGER)
	end
	b.add("Cyl", { 6, 1 }, { 0, 28, -12.6 }, SKY, M.Neon, { r = { 90, 0, 0 } })
	b.add("Block", { 9, 13, 0.8 }, { 0, 8, -12.4 }, CHOCO_DARK)
	b.add("Cyl", { 9, 0.8 }, { 0, 14.4, -12.4 }, CHOCO_DARK, nil, { r = { 90, 0, 0 } })
	b.add("Ball", { 1.4 }, { 3, 8, -13 }, LEMON, M.Neon)
	b.add("Block", { 6, 15, 6 }, { 11, 37, 12 }, GINGER, nil, SOLID)
	b.add("Ellipsoid", { 9, 4, 9 }, { 11, 44.6, 12 }, WHITE)
	Kit.smoke(b.add("Block", { 2, 1, 2 }, { 11, 46.4, 12 }, PINK, M.Neon), rgb(255, 200, 230), 9, 4)
	Kit.place(ctx, b, 38)
end

local function cakeCastle(ctx, cf: CFrame)
	local b = Kit.new("CakeCastle", cf)
	local y = 0
	for i, l in { { 50, 14, PINK }, { 36, 12, MINT }, { 23, 11, LEMON } } do
		local d, h = l[1] :: number, l[2] :: number
		b.add("Cyl", { d, h }, { 0, y + h / 2, 0 }, l[3] :: Color3, nil, SOLID)
		b.add("Cyl", { d + 1.4, 2 }, { 0, y + h - 0.6, 0 }, WHITE)
		b.add("Cyl", { d + 0.6, 1.4 }, { 0, y + h * 0.4, 0 }, if i == 2 then CHOCO else HOT)
		local drips = 14 - i * 2
		for k = 0, drips - 1 do
			local a = k / drips * math.pi * 2
			b.add("Ellipsoid", { 3.4, 4 + k % 3 * 2, 3.4 }, { math.cos(a) * d / 2, y + h - 2, math.sin(a) * d / 2 }, WHITE)
			if k % 2 == 0 then
				b.add("Ball", { 3 }, { math.cos(a) * (d / 2 - 2.4), y + h + 1.4, math.sin(a) * (d / 2 - 2.4) }, CANDY[(k + i) % 8 + 1])
			end
		end
		y += h
	end
	for k = 0, 4 do
		local a = math.rad(k * 72)
		local x, z = math.cos(a) * 6, math.sin(a) * 6
		b.add("Cyl", { 1.8, 9 }, { x, y + 4.5, z }, CANDY[k + 2])
		b.add("Ellipsoid", { 1.6, 3.2, 1.6 }, { x, y + 10.6, z }, LEMON, M.Neon)
	end
	-- towers of ice cream cones
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local x, z = math.cos(a) * 29, math.sin(a) * 29
		b.add("Cyl", { 9, 24 }, { x, 12, z }, WAFER, nil, SOLID)
		for r = 0, 2 do
			b.add("Cyl", { 9.4, 0.8 }, { x, 5 + r * 7, z }, COOKIE)
		end
		b.add("Ball", { 11 }, { x, 27, z }, CANDY[k + 1])
		b.add("Ball", { 7.4 }, { x, 33.4, z }, CANDY[k + 5])
		b.add("Ball", { 2.4 }, { x, 38, z }, RED)
	end
	b.add("Block", { 10, 10, 2 }, { 0, 5, -24.6 }, CHOCO_DARK)
	b.add("Cyl", { 10, 2 }, { 0, 10, -24.6 }, CHOCO_DARK, nil, { r = { 90, 0, 0 } })
	Kit.place(ctx, b, 39)
end

local function gummyBear(ctx, cf: CFrame, color: Color3, scale: number)
	local b = Kit.new("GummyBear", cf, scale)
	local o = { t = 0.18, solid = true }
	local g = { t = 0.18 }
	b.add("Ellipsoid", { 15, 18, 12 }, { 0, 11, 0 }, color, M.Glass, o)
	b.add("Ellipsoid", { 13, 12, 11 }, { 0, 24, 0 }, color, M.Glass, o)
	b.add("Ellipsoid", { 6, 4.6, 4.6 }, { 0, 22.6, -5.4 }, color:Lerp(WHITE, 0.3), M.Glass, g)
	b.add("Ball", { 1.8 }, { 0, 23.6, -7.4 }, DARK)
	for _, s in { -1, 1 } do
		b.add("Ball", { 5 }, { s * 5, 29.4, 0 }, color, M.Glass, g)
		b.add("Ball", { 1.7 }, { s * 2.8, 26, -5 }, DARK)
		b.add("Ellipsoid", { 5, 5, 9 }, { s * 7, 14.6, -5 }, color, M.Glass, g)
		b.add("Ellipsoid", { 7, 6, 10 }, { s * 5, 3, -4.6 }, color, M.Glass, o)
	end
	b.add("Ellipsoid", { 9, 10, 2 }, { 0, 11, -5.6 }, color:Lerp(WHITE, 0.3), M.Glass, g)
	Kit.place(ctx, b, 13 * scale)
end

-- chocolate lake with a wafer bridge and a fountain
local function chocolateLake(ctx, cf: CFrame)
	local b = Kit.new("ChocolateLake", cf)
	b.add("Cyl", { 76, 0.6 }, { 0, 0.2, 0 }, COOKIE)
	b.add("Cyl", { 68, 0.4 }, { 0, 0.4, 0 }, CHOCO, M.Glass, { reflect = 0.12 })
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		b.add("Ellipsoid", { 9, 3.6, 6 }, { math.cos(a) * 36, 0.8, math.sin(a) * 36 }, if i % 2 == 0 then CREAM else PINK, nil, { r = { 0, -i * 22.5 + 90, 0 } })
	end
	for i, l in { { 16, 3, 0 }, { 11, 9, 3 }, { 6, 14, 9 } } do
		b.add("Cyl", { 2.4 + (3 - i), l[2] - l[3] }, { 0, (l[2] + l[3]) / 2, 0 }, CHOCO_DARK, nil, SOLID)
		b.add("Cyl", { l[1], 1.2 }, { 0, l[2], 0 }, CHOCO_DARK, nil, SOLID)
		b.add("Cyl", { l[1] - 1.4, 0.5 }, { 0, l[2] + 0.7, 0 }, CHOCO, M.Glass)
		for k = 0, 5 do
			local a = math.rad(k * 60 + i * 20)
			b.add("Block", { 1.6, l[2] - l[3], 0.6 }, { math.cos(a) * l[1] / 2, (l[2] + l[3]) / 2, math.sin(a) * l[1] / 2 }, CHOCO, M.Glass, { r = { 0, -k * 60 - i * 20 + 90, 0 }, t = 0.1 })
		end
	end
	b.add("Ball", { 4 }, { 0, 17, 0 }, RED)
	-- floating marshmallows and strawberries
	for i = 0, 6 do
		local a = i * 2.1
		local r = 14 + i * 2.4
		if i % 2 == 0 then
			b.add("Cyl", { 4.4, 3.4 }, { math.cos(a) * r, 1.6, math.sin(a) * r }, if i % 4 == 0 then WHITE else PINK, nil, { r = { 14, 0, 10 }, solid = true })
		else
			b.add("Ellipsoid", { 4, 5, 4 }, { math.cos(a) * r, 1.4, math.sin(a) * r }, RED)
			b.add("Cyl", { 3, 0.5 }, { math.cos(a) * r, 3.8, math.sin(a) * r }, LIME)
		end
	end
	Kit.place(ctx, b, 42)
end

local function gumballMachine(ctx, cf: CFrame)
	local b = Kit.new("GumballMachine", cf)
	b.add("Cyl", { 26, 4 }, { 0, 2, 0 }, RED, M.SmoothPlastic, SOLID)
	b.add("Cyl", { 20, 14 }, { 0, 11, 0 }, RED, M.SmoothPlastic, SOLID)
	b.add("Cyl", { 26, 3 }, { 0, 19, 0 }, rgb(200, 205, 220), M.Metal, SOLID)
	b.add("Ball", { 34 }, { 0, 34, 0 }, rgb(210, 240, 255), M.Glass, { t = 0.65, solid = true })
	for i = 0, 25 do -- gumballs fill the lower half
		local layer = i // 9
		local a = math.rad(i * 40 + layer * 20)
		local r = if layer == 0 then 7 elseif layer == 1 then 11.4 else 8
		b.add("Ball", { 6 }, { math.cos(a) * r, 24 + layer * 5, math.sin(a) * r }, CANDY[i % 8 + 1])
	end
	b.add("Cyl", { 15, 3 }, { 0, 51, 0 }, RED)
	b.add("Ball", { 5 }, { 0, 54, 0 }, RED)
	b.add("Block", { 9, 7, 2 }, { 0, 12, -10 }, rgb(200, 205, 220), M.Metal)
	b.add("Cyl", { 5, 1.4 }, { 0, 13, -11.4 }, WHITE, M.Metal, { r = { 90, 0, 0 } })
	b.add("Block", { 5, 1, 0.8 }, { 0, 13, -12.4 }, DARK, nil, { r = { 0, 0, 30 } })
	b.add("Block", { 7, 5, 3 }, { 0, 5, -11.6 }, DARK)
	Kit.sign(b.add("Block", { 12, 3.4, 0.6 }, { 0, 17.4, -10.6 }, LEMON), Enum.NormalId.Front, "1 CLOUT", RED)
	for i, p in { { -9, -17 }, { 4, -20 }, { 12, -15 } } do
		b.add("Ball", { 5 }, { p[1], 2.5, p[2] }, CANDY[i * 2], nil, SOLID)
	end
	Kit.place(ctx, b, 24)
end

local function lollipopGrove(ctx, cf: CFrame)
	local b = Kit.new("LollipopGrove", cf)
	for i, p in { { 0, 0, 22, 17 }, { -17, 9, 15, 13 }, { 16, 7, 18, 14 }, { -10, -16, 11, 10 }, { 13, -15, 13, 11 }, { 2, 20, 12, 11 }, { -24, -7, 9, 8 }, { 26, -5, 9, 8 } } do
		lollipop(b, p[1], p[2], p[3], p[4], CANDY[i], if i % 2 == 0 then WHITE else CANDY[i % 8 + 1], i * 25)
	end
	b.add("Cyl", { 50, 0.24 }, { 0, 0.12, 0 }, rgb(180, 240, 170), M.SmoothPlastic)
	Kit.place(ctx, b, 30)
end

-- scoops melting out of a dropped cone
local function iceCreamHill(ctx, cf: CFrame)
	local b = Kit.new("IceCreamHill", cf)
	b.add("Cyl", { 54, 0.4 }, { 0, 0.2, 0 }, PINK)
	b.add("Ellipsoid", { 36, 26, 34 }, { 0, 7, 4 }, PINK, nil, SOLID)
	b.add("Ellipsoid", { 25, 22, 25 }, { -4, 23, 4 }, CREAM, nil, SOLID)
	b.add("Ellipsoid", { 18, 17, 18 }, { 2, 36, 4 }, CHOCO, nil, SOLID)
	b.add("Ball", { 6 }, { 2, 46, 4 }, RED)
	b.bar({ 2, 48, 4 }, { 5, 53, 5 }, 0.6, LIME)
	for i = 0, 17 do
		local a = i * 1.9
		local lvl = i % 3
		local r = if lvl == 0 then 16 elseif lvl == 1 then 11 else 8
		b.add("Block", { 1, 1, 3.6 }, { -4 * (lvl % 2) + math.cos(a) * r, 13 + lvl * 13.4, 4 + math.sin(a) * r }, CANDY[i % 8 + 1], nil, { r = { i * 31, i * 47, 0 } })
	end
	for i = 0, 4 do -- the cone lies next to it
		b.add("Cyl", { 17 - i * 3.4, 6 }, { 17 + i * 3.4, 8.4 - i * 1.6, -15 - i * 4.4 }, if i % 2 == 0 then WAFER else COOKIE, nil, { r = { -72, 38, 0 }, solid = i < 3 })
	end
	b.bar({ -14, 26, -2 }, { -25, 45, -8 }, 2.6, WAFER) -- wafer roll
	b.bar({ -11, 27, 10 }, { -19, 47, 14 }, 2.6, CHOCO_DARK)
	Kit.place(ctx, b, 31)
end

local function donutTower(ctx, cf: CFrame)
	local b = Kit.new("DonutTower", cf)
	local function donut(x: number, y: number, z: number, r: number, glaze: Color3, rot: { number })
		local d = Kit.new("Donut", cf * CFrame.new(x, y, z) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])))
		for i = 0, 9 do
			local a = math.rad(i * 36)
			local px, pz = math.cos(a) * r, math.sin(a) * r
			d.add("Ellipsoid", { r * 0.8, r * 0.62, r * 0.86 }, { px, 0, pz }, WAFER, nil, { r = { 0, -i * 36, 0 }, solid = i % 2 == 0 })
			d.add("Ellipsoid", { r * 0.76, r * 0.5, r * 0.88 }, { px, r * 0.1, pz }, glaze, nil, { r = { 0, -i * 36, 0 } })
			d.add("Block", { 0.7, 0.7, 2.2 }, { px * 1.05, r * 0.35, pz * 1.05 }, CANDY[i % 8 + 1], nil, { r = { 0, i * 61, 0 } })
		end
		for _, c in d.Model:GetChildren() do
			c.Parent = b.Model
		end
	end
	donut(0, 4, 0, 13, PINK, { 0, 0, 0 })
	donut(1.5, 11, 0.6, 11.4, CHOCO, { 3, 20, 4 })
	donut(-0.6, 17.4, -0.4, 10, MINT, { -4, 40, -3 })
	donut(-2, 11, -23, 9, LEMON, { 72, 0, 0 }) -- leans on the stack
	Kit.place(ctx, b, 26)
end

local function cottonBalloon(ctx, cf: CFrame, a: Color3, c: Color3)
	local b = Kit.new("CottonBalloon", cf)
	for i, p in { { 0, 24, 0, 24 }, { 9, 20, 4, 18 }, { -9, 21, -3, 18 }, { 2, 19, -9, 17 }, { -3, 32, 3, 17 } } do
		b.add("Ball", { p[4] }, { p[1], p[2], p[3] }, if i % 2 == 0 then a else c)
	end
	b.add("Block", { 7, 5, 7 }, { 0, -2, 0 }, WAFER)
	b.add("Block", { 7.6, 0.9, 7.6 }, { 0, 0.6, 0 }, CHOCO)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b.bar({ sx * 3.2, 0.6, sz * 3.2 }, { sx * 4.4, 14, sz * 4.4 }, 0.4, WHITE)
		end
	end
	b.Model.Parent = ctx.Folder
end

-- candy cane arch over the avenue
local function gate(ctx, cf: CFrame)
	local b = Kit.new("CandyGate", cf)
	for _, s in { -1, 1 } do
		b.add("Cyl", { 11, 4 }, { s * 27, 2, 0 }, CHOCO, nil, SOLID)
		cane(b, s * 27, 0, 30, 4.4, -s)
		b.add("Ball", { 5 }, { s * 27, 4.6, -5 }, if s < 0 then SKY else LEMON, M.Neon)
	end
	local sign = b.add("Block", { 40, 9, 6 }, { 0, 32, 0 }, HOT)
	b.add("Block", { 42, 11, 5.2 }, { 0, 32, 0 }, WHITE)
	Kit.sign(sign, Enum.NormalId.Front, "🍭 CANDY LAND", WHITE)
	Kit.sign(sign, Enum.NormalId.Back, "🍭 CANDY LAND", LEMON)
	for i = -3, 3 do
		b.add("Ball", { 4 }, { i * 6, 38.4, 0 }, CANDY[i + 4])
	end
	b.Model.Parent = ctx.Folder
	for _, s in { -1, 1 } do
		ctx.Block((cf * CFrame.new(s * 28, 0, 0)).Position, 9)
	end
end

function CandyLandDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 61301, CandyLandDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	stage(ctx)
	gate(ctx, at(0, 200, 180))
	gingerbreadHouse(ctx, at(-262, 165, -35))
	cakeCastle(ctx, at(262, 165, 35))
	iceCreamHill(ctx, at(-140, 196, 200))
	lollipopGrove(ctx, at(140, 200))
	gummyBear(ctx, at(-250, 58, -90), RED, 1.25)
	gummyBear(ctx, at(-286, 30, -60), LIME, 0.8)
	gummyBear(ctx, at(-212, 34, -120), ORANGE, 0.7)
	gumballMachine(ctx, at(262, 50, 60))
	chocolateLake(ctx, at(-262, -160))
	donutTower(ctx, at(262, -95, 40))
	iceCreamHill(ctx, at(250, -185, 30))
	lollipopGrove(ctx, at(-140, -205, 60))
	cakeCastle(ctx, at(118, -207, 0))
	cottonBalloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(-190, 82, 100)), PINK, WHITE)
	cottonBalloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(200, 96, -40)), SKY, WHITE)
	cottonBalloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(-60, 108, -230)), MINT, LEMON)
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function CandyLandDecor.Build(hooks)
	local ctx = Kit.context(hooks, 61302, CandyLandDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter
	local function cottonTree(cf: CFrame, i: number)
		local b = Kit.new("CottonCandyTree", cf, n(0.9, 1.5))
		local col = if i % 3 == 0 then SKY elseif i % 3 == 1 then PINK else rgb(200, 160, 250)
		b.bar({ 0, -0.5, 0 }, { 0, 9, 0 }, 1.8, WHITE, nil, SOLID)
		b.add("Cyl", { 2, 1.2 }, { 0, 3, 0 }, HOT, nil, { r = { 14, 0, 0 } })
		b.add("Cyl", { 2, 1.2 }, { 0, 6, 0 }, HOT, nil, { r = { 14, 0, 0 } })
		b.add("Ball", { 9 }, { 0, 12, 0 }, col)
		b.add("Ball", { 6.6 }, { 3.4, 10.6, 1.6 }, col:Lerp(WHITE, 0.3))
		b.add("Ball", { 6 }, { -3, 11, -1.8 }, col:Lerp(WHITE, 0.3))
		b.add("Ball", { 5.6 }, { 0.6, 16.4, 0 }, col:Lerp(WHITE, 0.15))
		return b
	end

	Kit.along(ctx, Kit.rim(ctx, 40), 8, 8, function(cf, i)
		if i % 3 == 0 then
			local b = Kit.new("ChocolateBar", cf)
			local h = n(12, 22)
			b.add("Block", { 13, h, 4 }, { 0, h / 2 - 1, 0 }, if i % 2 == 0 then CHOCO else CHOCO_DARK, nil, { r = { 7, 0, 0 }, solid = true })
			b.add("Block", { 13.6, h * 0.5, 4.8 }, { 0, h * 0.22, 0.3 }, CANDY[i % 8 + 1], M.Foil, { r = { 7, 0, 0 } })
			return b
		elseif i % 3 == 1 then
			local b = Kit.new("RimCane", cf)
			cane(b, 0, 0, n(12, 18), 2.4, 1)
			return b
		end
		return cottonTree(cf, i)
	end)
	scatter(ctx, { count = 24, per = { 1, 3 }, spread = 18, margin = 6, block = 5, breakable = true }, cottonTree)
	scatter(ctx, { count = 22, per = { 1, 3 }, spread = 10, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("Lollipop", cf, n(0.8, 1.4))
		lollipop(b, 0, 0, 8, 6, CANDY[i % 8 + 1], if i % 2 == 0 then WHITE else CANDY[(i + 3) % 8 + 1], 0)
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 2 }, spread = 9, margin = 4, block = 3, breakable = true }, function(cf)
		local b = Kit.new("CandyCane", cf, n(0.8, 1.3))
		cane(b, 0, 0, 9, 1.5, 1)
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 3 }, spread = 10, margin = 5, solid = true, block = 5 }, function(cf, i)
		local b = Kit.new("JellyCube", cf, n(0.8, 1.5))
		local col = CANDY[i % 8 + 1]
		b.add("Block", { 7, 6, 7 }, { 0, 2.8, 0 }, col, M.Glass, { t = 0.25, solid = true })
		b.add("Block", { 4, 3.4, 4 }, { 0, 2.8, 0 }, col:Lerp(WHITE, 0.45), M.Neon, { t = 0.3 })
		b.add("Ellipsoid", { 4, 1.6, 4 }, { 0.4, 6.2, 0 }, WHITE)
		return b
	end)
	scatter(ctx, { count = 14, per = { 2, 3 }, spread = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("Macaron", cf, n(0.8, 1.6))
		local col = CANDY[i % 8 + 1]
		b.add("Ellipsoid", { 5, 2.4, 5 }, { 0, 1, 0 }, col, nil, SOLID)
		b.add("Cyl", { 4.6, 0.8 }, { 0, 1.8, 0 }, CREAM)
		b.add("Ellipsoid", { 5, 2.4, 5 }, { 0, 2.6, 0 }, col)
		return b
	end)
	scatter(ctx, { count = 14, per = { 2, 3 }, spread = 6, margin = 3.5, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("Marshmallow", cf, n(0.8, 1.5))
		b.add("Cyl", { 3.4, 3 }, { 0, 1.5, 0 }, if i % 2 == 0 then WHITE else rgb(255, 205, 225), nil, { r = { 0, 0, if i % 3 == 0 then 90 else 0 }, solid = true })
		return b
	end)
	scatter(ctx, { count = 12, margin = 5, block = 4 }, function(cf, i)
		local b = Kit.new("Cupcake", cf, n(0.9, 1.6))
		b.add("Cyl", { 5, 3.6 }, { 0, 1.8, 0 }, CANDY[i % 8 + 1], nil, SOLID)
		b.add("Ellipsoid", { 6.6, 3.6, 6.6 }, { 0, 4.4, 0 }, if i % 2 == 0 then CREAM else CHOCO)
		b.add("Ellipsoid", { 4.4, 3, 4.4 }, { 0, 6.4, 0 }, if i % 2 == 0 then CREAM else CHOCO)
		b.add("Ball", { 1.7 }, { 0, 8.2, 0 }, RED)
		return b
	end)
	local signs = { "SWEET!", "COLOR CRUNCH >", "NO LICKING", "SUGAR RUSH", "BRUSH TEETH" }
	scatter(ctx, { count = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("WaferSign", cf)
		b.add("Cyl", { 0.9, 7 }, { 0, 3.5, 0 }, WHITE, nil, SOLID)
		Kit.sign(b.add("Block", { 8, 3, 0.6 }, { 0, 6.8, -0.4 }, WAFER, nil, { r = { 0, 0, -4 } }), Enum.NormalId.Front, signs[(i - 1) % #signs + 1], CHOCO_DARK)
		return b
	end)
	scatter(ctx, { count = 10, margin = 6 }, function(cf)
		local b = Kit.new("WaferFence", cf)
		for k = -2, 2 do
			b.add("Block", { 2, 4.6, 0.7 }, { k * 2.8, 2.2, 0 }, if k % 2 == 0 then WAFER else COOKIE)
		end
		b.add("Block", { 14, 0.7, 0.5 }, { 0, 3, -0.4 }, CHOCO)
		return b
	end)
	-- small and flat things
	scatter(ctx, { count = 40, per = { 2, 4 }, spread = 7, margin = 2.5 }, function(cf, i)
		local b = Kit.new("Gumdrop", cf, n(0.7, 1.7))
		b.add("Ellipsoid", { 2.4, 3, 2.4 }, { 0, 0.7, 0 }, CANDY[i % 8 + 1])
		return b
	end)
	scatter(ctx, { count = 22, per = { 1, 3 }, spread = 7, margin = 3 }, function(cf, i)
		local b = Kit.new("Peppermint", cf, n(0.8, 1.6))
		b.add("Cyl", { 4, 0.8 }, { 0, 0.3, 0 }, WHITE)
		b.add("Block", { 3.7, 0.86, 0.9 }, { 0, 0.3, 0 }, if i % 2 == 0 then RED else GRAPE)
		b.add("Block", { 0.9, 0.86, 3.7 }, { 0, 0.3, 0 }, if i % 2 == 0 then RED else GRAPE)
		return b
	end)
	scatter(ctx, { count = 44, margin = 14 }, function(cf, i)
		local b = Kit.new("SugarHill", cf)
		b.add("Ellipsoid", { n(18, 34), n(2, 3.8), n(12, 20) }, { 0, 0, 0 }, if i % 3 == 0 then CREAM elseif i % 3 == 1 then rgb(255, 214, 234) else rgb(205, 240, 225))
		return b
	end)
	scatter(ctx, { count = 16, margin = 8 }, function(cf, i)
		local b = Kit.new("SyrupPuddle", cf, n(0.9, 1.5))
		local col = if i % 2 == 0 then ORANGE else HOT
		b.add("Cyl", { 11, 0.12 }, { 0, 0.07, 0 }, col, M.Glass)
		b.add("Cyl", { 6, 0.12 }, { 6, 0.06, 2 }, col, M.Glass)
		return b
	end)
	scatter(ctx, { count = 40, per = { 3, 5 }, spread = 6, margin = 2 }, function(cf, i)
		local b = Kit.new("Sprinkle", cf, n(0.8, 1.4))
		b.add("Cyl", { 0.8, 3 }, { 0, 0.4, 0 }, CANDY[i % 8 + 1], nil, { r = { 0, 0, 90 } })
		return b
	end)
end

return CandyLandDecor
