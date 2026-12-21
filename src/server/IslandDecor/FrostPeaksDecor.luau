-- FrostPeaksDecor: decorations of the Frost Peaks island (landmarks placed by hand + random small props).
-- Reserve() places the landmarks before MapService builds the island (its random ice spikes, pines and snowmen keep clear), Build() adds the small props after it.
-- Offsets are studs from the island centre; the drag strip is |z| < 22, the loop road sits near |x| = 465 / |z| = 325.
local Kit = require(script.Parent.BiomeKit)

local FrostPeaksDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local SNOW = rgb(245, 250, 255)
local SNOW_BLUE = rgb(222, 238, 252)
local ICE = rgb(165, 225, 255)
local ICE_DEEP = rgb(105, 185, 240)
local ROCK = rgb(98, 110, 134)
local ROCK_DARK = rgb(74, 84, 108)
local WOOD = rgb(140, 94, 60)
local WOOD_DARK = rgb(92, 62, 44)
local DARK = rgb(26, 28, 40)
local CHROME = rgb(130, 142, 164)
local CYAN = rgb(0, 235, 255)
local AURORA = rgb(110, 255, 200)
local PURPLE = rgb(185, 90, 255)
local PINK = rgb(255, 70, 180)
local RED = rgb(226, 58, 70)
local GOLD = rgb(255, 205, 60)
local WARM = rgb(255, 180, 80)
local PINE = rgb(44, 116, 88)
local CORNER_UP = CFrame.Angles(0, 0, math.rad(35.264)) * CFrame.Angles(math.rad(45), 0, 0)
local NEONS = { CYAN, AURORA, PURPLE, PINK }

FrostPeaksDecor.Lanes = {
	{ X0 = 95, X1 = 235, Z0 = -182, Z1 = -138 }, -- ski jump landing
	{ X0 = -180, X1 = -90, Z0 = -178, Z1 = -132 }, -- ice park kicker
}

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
-- low-poly mountains: a cube standing on its corner is a three-sided peak, a second one is the snow cap
local function mountains(ctx, cf: CFrame, peaks: { { number } })
	local b = Kit.new("SnowPeak", cf)
	for i, p in peaks do
		local s = p[3]
		local rock = b.add("Block", { s, s, s }, { p[1], s * 0.12, p[2] }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Slate, { solid = true })
		rock.CFrame *= CFrame.Angles(0, math.rad(p[4]), 0) * CORNER_UP
		local k = s * 0.5
		local cap = b.add("Block", { k, k, k }, { p[1], s * 0.12 + (s - k) * 0.866 + 0.9, p[2] }, SNOW, M.Snow, { solid = true })
		cap.CFrame *= CFrame.Angles(0, math.rad(p[4]), 0) * CORNER_UP
		-- snow piled up at the foot
		b.add("Ellipsoid", { s * 1.5, s * 0.16, s * 1.4 }, { p[1], 0, p[2] }, SNOW_BLUE, M.Snow)
	end
	Kit.place(ctx, b, 52)
end

-- woolly mammoth still frozen in its ice block, mid-excavation
local function mammoth(ctx, cf: CFrame)
	local b = Kit.new("FrozenMammoth", cf)
	local fur = rgb(122, 78, 54)
	local fur2 = rgb(96, 60, 44)
	local tusk = rgb(250, 240, 214)
	b.add("Ellipsoid", { 15, 17, 24 }, { 0, 17, 4 }, fur, M.Fabric)
	b.add("Ellipsoid", { 13, 12, 13 }, { 0, 23, -3 }, fur2, M.Fabric)
	b.add("Ellipsoid", { 12, 13, 11 }, { 0, 21, -12 }, fur, M.Fabric)
	b.add("Ellipsoid", { 9, 6, 8 }, { 0, 27.5, -11 }, fur2, M.Fabric)
	for _, s in { -1, 1 } do
		b.bar({ s * 4.6, 13, -2 }, { s * 5, 3, -3 }, 5.4, fur, M.Fabric)
		b.bar({ s * 4.6, 13, 11 }, { s * 5, 3, 11.6 }, 5.4, fur, M.Fabric)
		b.add("Ellipsoid", { 1.6, 7, 6 }, { s * 6.6, 22, -9.5 }, fur2, M.Fabric, { r = { 0, s * -24, 0 } })
		b.bar({ s * 3.2, 17, -16.5 }, { s * 5.6, 9.5, -22 }, 1.8, tusk)
		b.bar({ s * 5.6, 9.5, -22 }, { s * 4.4, 11.4, -27.5 }, 1.4, tusk)
		b.add("Ball", { 1.7 }, { s * 3.6, 22.6, -16.6 }, SNOW)
		b.add("Ball", { 0.9 }, { s * 3.7, 22.6, -17.3 }, DARK)
	end
	b.bar({ 0, 19, -17 }, { 0, 10, -20.5 }, 3.4, fur, M.Fabric)
	b.bar({ 0, 10, -20.5 }, { 0, 5.6, -24.5 }, 2.6, fur2, M.Fabric)
	-- the ice block, chipped at the corners
	b.add("Block", { 30, 32, 50 }, { 0, 16.4, -2 }, ICE, M.SmoothPlastic, { t = 0.62, solid = true, reflect = 0.08 })
	b.add("Block", { 32, 2.4, 52 }, { 0, 1.2, -2 }, ICE_DEEP, M.Ice, { solid = true })
	b.add("Block", { 27, 2, 44 }, { 1, 33, -1 }, SNOW, M.Snow, { r = { 0, 3, 2 } })
	for i, p in { { -18, 16, 7 }, { 18, -20, 8 }, { -17, -24, 6 }, { 20, 14, 5 }, { 6, 27, 6 } } do
		b.add("Block", { p[3], p[3] * 0.8, p[3] }, { p[1], p[3] * 0.3, p[2] }, ICE, M.Ice, { r = { 14, i * 37, 18 }, solid = true })
	end
	-- scaffold, flood lights and a very necessary sign
	for _, z in { -12, 0, 12 } do
		b.bar({ -22, 0, z }, { -22, 21, z }, 0.7, WARM, M.Metal, { solid = true })
	end
	b.add("Block", { 6, 0.6, 26 }, { -19.4, 12, 0 }, WOOD, M.WoodPlanks, { solid = true })
	b.add("Block", { 6, 0.6, 26 }, { -19.4, 20, 0 }, WOOD, M.WoodPlanks)
	for _, x in { -15, 15 } do
		b.bar({ x, 0, -36 }, { x, 7, -36 }, 0.6, DARK, M.Metal)
		b.add("Block", { 3.4, 2.4, 1.4 }, { x, 7.6, -36 }, rgb(255, 240, 200), M.Neon, { r = { 22, 0, 0 } })
	end
	b.bar({ 0, 0, -37 }, { 0, 4, -37 }, 0.6, WOOD_DARK, M.Wood)
	local sign = b.add("Block", { 12, 4, 0.6 }, { 0, 5.4, -37.4 }, DARK, M.WoodPlanks)
	Kit.sign(sign, Enum.NormalId.Front, "DO NOT LICK THE ICE", CYAN)
	Kit.place(ctx, b, 42)
	ctx.Block((cf * CFrame.new(0, 0, -62)).Position, 20) -- keep the view from the front open
end

-- yeti chilling in a hot spring
local function yetiSpring(ctx, cf: CFrame)
	local b = Kit.new("YetiHotSpring", cf)
	local fur = rgb(236, 244, 255)
	local skin = rgb(120, 170, 220)
	b.add("Cyl", { 52, 1 }, { 0, 0.5, 0 }, ROCK, M.Slate, { solid = true })
	b.add("Cyl", { 46, 0.5 }, { 0, 1.1, 0 }, rgb(70, 225, 235), M.Neon, { t = 0.25 })
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		local w = 6 + i % 3 * 1.6
		b.add("Block", { w, 4 + i % 4, 5.5 }, { math.cos(a) * 25, 1.4, math.sin(a) * 25 }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Slate, { r = { 8, -i * 22.5 + 90, 10 }, solid = true })
		if i % 2 == 0 then
			b.add("Ellipsoid", { w + 1, 2, 6 }, { math.cos(a) * 25, 4.2 + i % 4 * 0.5, math.sin(a) * 25 }, SNOW, M.Snow, { r = { 0, -i * 22.5 + 90, 0 } })
		end
	end
	b.add("Ellipsoid", { 21, 24, 17 }, { 0, 9, 11 }, fur, M.Fabric, { solid = true })
	b.add("Ellipsoid", { 12, 13, 4 }, { 0, 9, 3.4 }, rgb(208, 226, 246), M.Fabric)
	b.add("Ellipsoid", { 15, 14, 13 }, { 0, 24, 9 }, fur, M.Fabric)
	b.add("Ellipsoid", { 11, 8, 4 }, { 0, 23.4, 3.6 }, skin)
	b.add("Block", { 5, 0.8, 0.8 }, { 0, 21, 1.6 }, DARK, nil, { r = { 0, 0, 4 } })
	for _, s in { -1, 1 } do
		b.add("Block", { 0.9, 1.6, 0.6 }, { s * 1.5, 20.4, 1.6 }, SNOW)
		b.add("Block", { 4, 2.8, 0.8 }, { s * 2.5, 25.2, 1.4 }, DARK, nil, { reflect = 0.2 }) -- shades
		b.bar({ s * 5.4, 29, 9 }, { s * 9, 33.5, 8 }, 2.2, ROCK_DARK)
		b.add("Cyl", { 7, 3 }, { s * 8, 24, 9 }, DARK, nil, { r = { 0, 0, 90 } })
		b.add("Cyl", { 5, 3.6 }, { s * 8, 24, 9 }, AURORA, M.Neon, { r = { 0, 0, 90 } })
		-- arms spread over the rim
		b.bar({ s * 8, 16, 11 }, { s * 17, 11, 15 }, 6, fur, M.Fabric)
		b.bar({ s * 17, 11, 15 }, { s * 23, 6.5, 10 }, 5, fur, M.Fabric)
		b.add("Ball", { 5 }, { s * 23, 6.5, 9 }, skin)
		-- feet sticking out of the water
		b.add("Ellipsoid", { 5, 7, 3 }, { s * 5, 3, -11 }, skin, nil, { r = { 16, 0, 0 } })
	end
	b.bar({ -7.6, 27, 9 }, { 0, 31.6, 9 }, 1.4, DARK)
	b.bar({ 7.6, 27, 9 }, { 0, 31.6, 9 }, 1.4, DARK)
	-- cocoa on a floating tray, boombox on the shore
	b.add("Block", { 6, 0.6, 4 }, { 8, 1.8, -6 }, WOOD, M.WoodPlanks)
	b.add("Cyl", { 2, 2.4 }, { 8, 3.2, -6 }, RED)
	b.add("Block", { 9, 5.4, 3 }, { -24, 2.7, -18 }, DARK, nil, { r = { 0, 35, 0 }, solid = true })
	b.add("Block", { 9.3, 0.5, 3.3 }, { -24, 5.2, -18 }, PINK, M.Neon, { r = { 0, 35, 0 } })
	local steam = b.add("Block", { 26, 0.4, 20 }, { 0, 1.2, -4 }, SNOW, nil, { t = 1 })
	Kit.smoke(steam, SNOW, 8, 6)
	Kit.place(ctx, b, 32)
end

-- viking longship locked in the ice
local function longship(ctx, cf: CFrame)
	local b = Kit.new("FrozenLongship", cf)
	local solid = { solid = true }
	b.add("Cyl", { 58, 0.4 }, { 0, 0.2, 0 }, ICE, M.Ice, { reflect = 0.1 })
	b.add("Block", { 12, 4, 40 }, { 0, 3, 0 }, WOOD_DARK, M.WoodPlanks, solid)
	for _, s in { -1, 1 } do
		b.add("Block", { 1.2, 5, 42 }, { s * 6.4, 6.4, 0 }, WOOD, M.WoodPlanks, { r = { 0, 0, s * -14 }, solid = true })
		-- bow and stern curve up
		b.add("Block", { 9, 4.4, 10 }, { 0, 5.6, s * 24 }, WOOD_DARK, M.WoodPlanks, { r = { s * -24, 0, 0 }, solid = true })
		b.add("Block", { 5, 3.6, 9 }, { 0, 10.8, s * 31 }, WOOD, M.WoodPlanks, { r = { s * -48, 0, 0 } })
		for i = 0, 5 do
			b.add("Cyl", { 4.4, 0.7 }, { s * 7.6, 7.4, -14 + i * 5.6 }, if i % 2 == 0 then RED else GOLD, M.WoodPlanks, { r = { 0, 0, 90 } })
			b.add("Ball", { 1.3 }, { s * 8, 7.4, -14 + i * 5.6 }, CHROME, M.Metal)
		end
		b.bar({ s * 4, 5, 6 }, { s * 17, 0.4, 9 }, 0.6, WOOD, M.Wood)
		b.bar({ s * 4, 5, -5 }, { s * 17, 0.4, -2 }, 0.6, WOOD, M.Wood)
	end
	-- dragon head
	b.bar({ 0, 13, -33 }, { 0, 21, -35 }, 3, WOOD, M.Wood)
	b.add("Block", { 3.6, 3.6, 7 }, { 0, 22, -37 }, WOOD, M.Wood, { r = { -8, 0, 0 } })
	b.add("Wedge", { 2, 3, 3 }, { 0, 25, -34.6 }, RED, M.Wood)
	for _, s in { -1, 1 } do
		b.add("Ball", { 1.1 }, { s * 1.9, 23, -38 }, CYAN, M.Neon)
	end
	-- mast + striped sail
	b.bar({ 0, 4, 0 }, { 0, 40, 0 }, 1.6, WOOD_DARK, M.Wood, solid)
	b.bar({ -14, 36, -0.8 }, { 14, 36, -0.8 }, 1, WOOD_DARK, M.Wood)
	for i = -3, 3 do
		b.add("Block", { 3.9, 20 - math.abs(i) * 0.8, 0.5 }, { i * 3.8, 25.4 + math.abs(i) * 0.4, -1.8 - (3 - math.abs(i)) * 0.5 }, if i % 2 == 0 then RED else SNOW, M.Fabric, { r = { 6, i * 5, 0 } })
	end
	b.add("Block", { 6, 2.6, 0.2 }, { 3.2, 41, 0 }, AURORA, M.Neon)
	for i, p in { { -9, 20, 4 }, { 10, -20, 5 }, { -11, -12, 3.4 }, { 11, 15, 3.6 } } do
		b.add("Block", { p[3], p[3] * 2.2, p[3] }, { p[1], p[3] * 0.6, p[2] }, ICE, M.Ice, { r = { 16, i * 40, 22 }, solid = true })
	end
	Kit.place(ctx, b, 38)
end

-- gondola lift crossing the whole island above the drag strip shoulder
local LIFT_Z = 62
local function gondolaLift(ctx)
	local root = Kit.spot(ctx, 0, LIFT_Z)
	local b = Kit.new("GondolaLift", root)
	local xs = { -384, -192, 0, 192, 384 }
	local H = 38
	local function cableY(t: number): number -- sag between pylons
		return H - 5.5 * 4 * t * (1 - t)
	end
	for i, x in xs do
		b.add("Block", { 6, 2, 6 }, { x, 1, 0 }, CHROME, M.Concrete, { solid = true })
		b.add("Cyl", { 2.6, H }, { x, H / 2, 0 }, ROCK_DARK, M.Metal, { solid = true })
		b.add("Block", { 2, 1.8, 17 }, { x, H + 0.6, 0 }, ROCK_DARK, M.Metal)
		b.add("Cyl", { 3, 0.8 }, { x, H * 0.55, 0 }, CYAN, M.Neon)
		for _, s in { -1, 1 } do
			b.add("Block", { 4, 1, 1 }, { x, H - 0.4, s * 7 }, CYAN, M.Neon)
		end
		ctx.Block((root * CFrame.new(x, 0, 0)).Position, 7)
		local nx = xs[i + 1]
		if nx then
			for _, s in { -1, 1 } do
				for k = 0, 3 do
					local t0, t1 = k / 4, (k + 1) / 4
					b.bar({ x + (nx - x) * t0, cableY(t0), s * 7 }, { x + (nx - x) * t1, cableY(t1), s * 7 }, 0.4, DARK, M.Metal)
				end
				local t = if s > 0 then 0.25 else 0.75
				local gx, gy = x + (nx - x) * t, cableY(t)
				local col = NEONS[(i + (if s > 0 then 0 else 2)) % 4 + 1]
				b.bar({ gx, gy, s * 7 }, { gx, gy - 4, s * 7 }, 0.6, CHROME, M.Metal)
				b.add("Block", { 9, 2.6, 6.4 }, { gx, gy - 11, s * 7 }, col:Lerp(DARK, 0.15), M.SmoothPlastic)
				b.add("Block", { 8.6, 3.6, 6 }, { gx, gy - 8, s * 7 }, rgb(170, 225, 250), M.Glass, { t = 0.35 })
				b.add("Block", { 9.2, 1.2, 6.6 }, { gx, gy - 5.8, s * 7 }, SNOW, M.Snow)
				b.add("Block", { 9.2, 0.4, 6.6 }, { gx, gy - 9.6, s * 7 }, col, M.Neon)
			end
		end
	end
	-- end stations
	for _, s in { -1, 1 } do
		local x = s * 384
		b.add("Block", { 14, 1.4, 26 }, { x + s * 7, 0.7, 0 }, WOOD, M.WoodPlanks, { solid = true })
		b.add("Block", { 10, 10, 9 }, { x + s * 9, 6, -9 }, WOOD_DARK, M.WoodPlanks, { solid = true })
		b.add("Block", { 12, 1.6, 11 }, { x + s * 9, 11.6, -9 }, SNOW, M.Snow)
		b.add("Block", { 0.4, 4, 5 }, { x + s * 3.9, 7, -9 }, WARM, M.Neon, { t = 0.1 })
		ctx.Block((root * CFrame.new(x + s * 8, 0, 0)).Position, 17)
	end
	b.Model.Parent = ctx.Folder
end

local function iceCastle(ctx, cf: CFrame)
	local b = Kit.new("IceCastle", cf)
	local solid = { solid = true, reflect = 0.06 }
	b.add("Block", { 58, 1.6, 48 }, { 0, 0.8, 0 }, SNOW_BLUE, M.Snow, { solid = true })
	local function tower(x: number, z: number, d: number, h: number, col: Color3)
		b.add("Cyl", { d, h }, { x, h / 2, z }, ICE, M.Ice, solid)
		b.add("Cyl", { d + 2, 2 }, { x, h, z }, ICE_DEEP, M.Ice)
		b.add("Cyl", { d + 0.4, 0.6 }, { x, h * 0.6, z }, col, M.Neon)
		for i = 0, 3 do -- stepped spire
			b.add("Cyl", { (d + 0.6) * (1 - i * 0.24), h * 0.13 + 0.4 }, { x, h + 1 + h * 0.13 * (i + 0.5), z }, ICE_DEEP:Lerp(SNOW, i * 0.2), M.Ice)
		end
		b.add("Block", { 1.8, 3.4, 1.8 }, { x, h * 1.52 + 2.6, z }, col, M.Neon, { r = { 0, 45, 0 } })
	end
	tower(-24, -18, 9, 24, CYAN)
	tower(24, -18, 9, 24, CYAN)
	tower(-24, 18, 9, 28, PURPLE)
	tower(24, 18, 9, 28, PURPLE)
	tower(0, 9, 15, 42, AURORA)
	for _, s in { -1, 1 } do
		b.add("Block", { 14, 14, 3 }, { s * 14, 8, -18 }, ICE, M.Ice, solid)
		b.add("Block", { 3, 15, 30 }, { s * 24, 8, 0 }, ICE, M.Ice, solid)
		for i = -1, 1 do
			b.add("Block", { 2.6, 2.4, 3 }, { s * 14 + i * 5, 16, -18 }, SNOW, M.Snow)
			b.add("Block", { 3, 2.4, 2.8 }, { s * 24, 16.4, i * 9 }, SNOW, M.Snow)
		end
		b.add("Block", { 1, 9, 0.4 }, { s * 6.8, 6, -19.8 }, CYAN, M.Neon)
		b.add("Block", { 1.6, 6, 0.4 }, { s * 14, 9, -19.7 }, PURPLE, M.Neon)
	end
	b.add("Block", { 42, 16, 3 }, { 0, 8.5, 18 }, ICE, M.Ice, solid)
	b.add("Block", { 17, 4, 3.4 }, { 0, 14.6, -18 }, ICE_DEEP, M.Ice, solid)
	b.add("Block", { 26, 14, 18 }, { 0, 8, 9 }, ICE_DEEP, M.Ice, solid)
	b.add("Block", { 27, 1.4, 19 }, { 0, 15.6, 9 }, SNOW, M.Snow)
	b.add("Block", { 7, 9, 0.6 }, { 0, 6, -0.2 }, CYAN, M.Neon, { t = 0.2, light = 34 })
	Kit.place(ctx, b, 38)
end

-- giant decorated pine
local function lightTree(ctx, cf: CFrame)
	local b = Kit.new("GiantLightTree", cf)
	b.add("Cyl", { 5, 9 }, { 0, 4.5, 0 }, WOOD_DARK, M.Wood, { solid = true })
	local layers = { { 27, 9 }, { 23, 15 }, { 19, 21 }, { 15, 27 }, { 11, 33 }, { 7, 38.5 } }
	for i, l in layers do
		b.add("Cyl", { l[1], 3.4 }, { 0, l[2], 0 }, PINE:Lerp(SNOW, i * 0.03), M.Grass, { solid = i <= 2 })
		b.add("Cyl", { l[1] * 0.8, 3 }, { 0, l[2] + 3, 0 }, PINE:Lerp(DARK, 0.12), M.Grass)
		b.add("Cyl", { l[1] * 0.93, 0.4 }, { 0, l[2] + 1.8, 0 }, SNOW, M.Snow)
		if i <= 5 then
			for k = 0, 4 do
				local a = math.rad(k * 72 + i * 31)
				b.add("Ball", { 1.9 }, { math.cos(a) * l[1] * 0.5, l[2] - 0.8, math.sin(a) * l[1] * 0.5 }, ({ RED, GOLD, CYAN, PINK, AURORA })[(k + i) % 5 + 1], M.Neon)
			end
		end
	end
	b.add("Block", { 3.4, 3.4, 1 }, { 0, 43.4, 0 }, GOLD, M.Neon, { light = 40 })
	b.add("Block", { 3.4, 3.4, 1 }, { 0, 43.4, 0 }, GOLD, M.Neon, { r = { 0, 0, 45 } })
	for i, p in { { 9, -10, 4 }, { 13, -5, 3 }, { -10, -9, 3.6 }, { -13, 3, 4.4 }, { 6, 13, 3.4 } } do
		local col = ({ RED, CYAN, GOLD, PURPLE, AURORA })[i]
		b.add("Block", { p[3], p[3], p[3] }, { p[1], p[3] / 2, p[2] }, col:Lerp(DARK, 0.1), nil, { r = { 0, i * 21, 0 }, solid = true })
		b.add("Block", { p[3] + 0.1, p[3] + 0.1, 0.8 }, { p[1], p[3] / 2, p[2] }, SNOW, nil, { r = { 0, i * 21, 0 } })
	end
	Kit.place(ctx, b, 18)
end

-- polar research base with a snowcat parked outside
local function researchBase(ctx, cf: CFrame)
	local b = Kit.new("ResearchBase", cf)
	b.add("Cyl", { 31, 2 }, { 0, 1, 0 }, ROCK_DARK, M.Metal, { solid = true })
	b.add("Ball", { 27 }, { 0, 2, 0 }, SNOW, M.SmoothPlastic, { solid = true })
	b.add("Cyl", { 27.6, 1 }, { 0, 4, 0 }, WARM, M.Neon)
	for i = 0, 5 do
		local a = math.rad(i * 60 + 30)
		b.add("Block", { 5, 3.4, 1.4 }, { math.sin(a) * 11.4, 9, math.cos(a) * 11.4 }, rgb(120, 210, 250), M.Neon, { r = { 0, i * 60 + 30, 0 }, t = 0.1 })
	end
	b.add("Block", { 8, 8, 9 }, { 0, 5, -14 }, CHROME, M.Metal, { solid = true })
	b.add("Block", { 5, 6, 0.4 }, { 0, 5, -18.7 }, DARK, M.Metal)
	b.bar({ 0, 15, 0 }, { 0, 31, 0 }, 0.8, CHROME, M.Metal)
	b.bar({ -4, 24, 0 }, { 4, 24, 0 }, 0.4, CHROME, M.Metal)
	b.bar({ -2.6, 27, 0 }, { 2.6, 27, 0 }, 0.4, CHROME, M.Metal)
	b.add("Ball", { 1.8 }, { 0, 31.6, 0 }, RED, M.Neon)
	-- snowcat
	local s = Kit.new("Snowcat", cf * CFrame.new(20, 0, -13) * CFrame.Angles(0, math.rad(-35), 0))
	s.add("Block", { 8, 3, 13 }, { 0, 3.6, 0 }, RED, M.Metal, { solid = true })
	s.add("Block", { 7.4, 4, 6 }, { 0, 7, -2 }, RED:Lerp(DARK, 0.15), M.Metal, { solid = true })
	s.add("Block", { 7.6, 2.2, 5 }, { 0, 7.4, -2.8 }, rgb(150, 220, 250), M.Glass, { t = 0.15 })
	s.add("Block", { 11, 3.4, 0.8 }, { 0, 2, -9 }, GOLD, M.Metal, { r = { -14, 0, 0 } })
	for _, x in { -1, 1 } do
		s.add("Block", { 2.4, 2.8, 14 }, { x * 4.4, 1.5, 0 }, DARK, M.DiamondPlate)
		s.add("Block", { 1.4, 0.9, 0.3 }, { x * 2.6, 4.2, -6.6 }, rgb(255, 245, 200), M.Neon)
	end
	s.Model.Parent = b.Model
	for i, p in { { -17, -10, 4.4 }, { -20, -5, 3.4 }, { -17.4, -10, 3 } } do
		b.add("Block", { p[3], p[3], p[3] }, { p[1], if i == 3 then 5.9 else p[3] / 2, p[2] }, if i == 2 then WARM else CHROME, M.DiamondPlate, { r = { 0, i * 18, 0 }, solid = true })
	end
	Kit.place(ctx, b, 29)
end

-- natural ice arch to drive through
local function iceArch(ctx, cf: CFrame)
	local b = Kit.new("IceArch", cf)
	local prev = { -21, -1, 0 }
	for i = 1, 8 do
		local a = math.rad(180 - i * 22.5)
		local p = { math.cos(a) * 21, math.sin(a) * 27 - 1, math.sin(i * 1.7) * 1.4 }
		local dx, dy = p[1] - prev[1], p[2] - prev[2]
		local len = math.sqrt(dx * dx + dy * dy)
		b.add("Block", { len + 3.4, 8 - (i % 3), 9 - (i % 2) * 2 }, { (p[1] + prev[1]) / 2, (p[2] + prev[2]) / 2, prev[3] }, if i % 2 == 0 then ICE else ICE_DEEP, M.Ice, { r = { i * 9, 0, math.deg(math.atan2(dy, dx)) }, solid = true })
		prev = p
	end
	for i = -3, 3 do -- icicles
		b.add("Wedge", { 1.2, 4 + i % 3 * 1.6, 1.2 }, { i * 3.6, 20.5 - math.abs(i) * 1.5, 0 }, SNOW_BLUE, M.Ice, { r = { 180, i * 40, 0 } })
	end
	b.add("Ellipsoid", { 18, 4, 11 }, { 0, 29, 0 }, SNOW, M.Snow)
	Kit.place(ctx, b, 26)
end

local function snowFort(ctx, cf: CFrame)
	local b = Kit.new("SnowFort", cf)
	for side = -1, 1, 2 do
		local col = if side > 0 then CYAN else PINK
		for i = -2, 2 do
			b.add("Block", { 6.4, 5, 4 }, { i * 6, 2.5, side * (17 - math.abs(i) * 1.6) }, if i % 2 == 0 then SNOW else SNOW_BLUE, M.Snow, { r = { 0, i * side * 12, 0 }, solid = true })
			if i % 2 == 0 then
				b.add("Block", { 3.4, 2.4, 3.6 }, { i * 6, 6, side * (17 - math.abs(i) * 1.6) }, SNOW, M.Snow, { r = { 0, i * side * 12, 0 } })
			end
		end
		b.bar({ side * 9, 0, side * 22 }, { side * 9, 14, side * 22 }, 0.6, WOOD_DARK, M.Wood)
		b.add("Block", { 6, 3.6, 0.3 }, { side * 9 + 3.2, 12, side * 22 }, col, M.Neon)
		for i, p in { { 0, 0, 0 }, { 2.2, 0, 0 }, { 1.1, 0, 1.9 }, { 1.1, 1.8, 0.7 } } do
			b.add("Ball", { 2.3 }, { -8 * side + p[1], 1 + p[2], side * 22 + p[3] }, if i == 4 then SNOW_BLUE else SNOW, M.Snow)
		end
	end
	Kit.place(ctx, b, 26)
end

local function penguin(cf: CFrame, i: number, scale: number?)
	local b = Kit.new("Penguin", cf, scale)
	b.add("Ellipsoid", { 2.4, 3.8, 2.2 }, { 0, 2, 0 }, DARK)
	b.add("Ellipsoid", { 1.9, 2.9, 1 }, { 0, 1.8, -0.75 }, SNOW)
	b.add("Wedge", { 0.7, 0.5, 0.8 }, { 0, 3.2, -1.3 }, WARM)
	b.add("Block", { 1.9, 0.3, 1.3 }, { 0, 0.15, -0.4 }, WARM)
	if i % 3 == 0 then
		b.add("Cyl", { 2.1, 0.7 }, { 0, 2.8, 0 }, NEONS[i % 4 + 1], M.Fabric) -- scarf
	else
		b.add("Block", { 2.9, 1.8, 0.7 }, { 0, 2.1, 0 }, DARK)
	end
	return b
end

-- huts, fishing holes and penguins on the frozen lake (its middle stays free: a crate lands there)
local function fishingVillage(ctx, cf: CFrame)
	local b = Kit.new("IceFishing", cf)
	for i = 0, 2 do
		local a = math.rad(i * 120 + 40)
		local o = CFrame.new(math.cos(a) * 43, 0.3, math.sin(a) * 43) * CFrame.Angles(0, -a + math.pi / 2, 0)
		local h = Kit.new("FishingHut", cf * o)
		h.add("Block", { 9, 8, 8 }, { 0, 4, 0 }, ({ RED, rgb(50, 110, 190), WARM })[i + 1], M.WoodPlanks, { solid = true })
		h.add("Block", { 11, 1, 6.4 }, { 0, 9.6, -2.5 }, SNOW, M.Snow, { r = { -28, 0, 0 } })
		h.add("Block", { 11, 1, 6.4 }, { 0, 9.6, 2.5 }, SNOW, M.Snow, { r = { 28, 0, 0 } })
		h.add("Block", { 3, 5.6, 0.3 }, { -1.6, 2.8, -4.1 }, WOOD_DARK, M.WoodPlanks)
		h.add("Block", { 2.2, 2.2, 0.3 }, { 2.4, 4.8, -4.1 }, rgb(255, 215, 120), M.Neon)
		h.add("Cyl", { 5, 0.2 }, { 0, 0.12, -12 }, rgb(20, 70, 120))
		h.add("Cyl", { 6, 0.14 }, { 0, 0.08, -12 }, SNOW, M.Snow)
		h.add("Cyl", { 2, 1.8 }, { 4.6, 0.9, -12 }, WOOD, M.Wood)
		h.bar({ 3.6, 1.6, -12 }, { 0.6, 4.4, -12 }, 0.2, WOOD_DARK)
		h.bar({ 0.6, 4.4, -12 }, { 0.2, 0.2, -12 }, 0.08, SNOW)
		h.Model.Parent = b.Model
		for k = 0, 2 do
			local pa = math.rad(i * 120 + 96 + k * 11)
			local d = 38 + k * 4
			penguin(cf * CFrame.new(math.cos(pa) * d, 0.3, math.sin(pa) * d) * CFrame.Angles(0, pa * 3 + k, 0), i * 3 + k, 0.9 + k * 0.15).Model.Parent = b.Model
		end
	end
	b.Model.Parent = ctx.Folder
end

function FrostPeaksDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 158397, FrostPeaksDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	mountains(ctx, at(-360, 218), { { 0, 0, 56, 10 }, { -24, 0, 34, 50 }, { 24, 16, 34, 80 }, { 18, -24, 30, 25 } })
	mountains(ctx, at(360, -214), { { 0, 0, 58, 40 }, { 24, 4, 34, 15 }, { -24, -16, 36, 70 }, { -14, 26, 30, 0 } })
	mammoth(ctx, at(366, 224, 40))
	yetiSpring(ctx, at(-62, -252, 180))
	longship(ctx, at(40, 236, 68))
	gondolaLift(ctx)
	iceCastle(ctx, at(180, -250, 180))
	lightTree(ctx, at(-62, -76))
	researchBase(ctx, at(-384, 132, 200))
	iceArch(ctx, at(-384, -78, 90))
	snowFort(ctx, at(374, -84, 25))
	fishingVillage(ctx, at(-120, 140))
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function FrostPeaksDecor.Build(hooks)
	local ctx = Kit.context(hooks, 158398, FrostPeaksDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter

	-- ridge of small peaks around the edge
	Kit.along(ctx, Kit.rim(ctx, 44), 9, 10, function(cf, i)
		local b = Kit.new("RimPeak", cf)
		local s = n(13, 20)
		local rock = b.add("Block", { s, s, s }, { 0, s * 0.4, 0 }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Slate, { solid = true })
		rock.CFrame *= CORNER_UP
		local cap = b.add("Block", { s * 0.5, s * 0.5, s * 0.5 }, { 0, s * 0.86, 0 }, SNOW, M.Snow)
		cap.CFrame *= CORNER_UP
		b.add("Ellipsoid", { s * 1.3, s * 0.4, s * 1.2 }, { 0, 0, 0 }, SNOW_BLUE, M.Snow)
		return b
	end)
	Kit.along(ctx, Kit.shoulders(ctx, 26), 3, nil, function(cf, i)
		local b = Kit.new("Roadside", cf, n(1, 1.6))
		if i % 3 == 0 then
			b.add("Block", { 0.5, 6, 0.5 }, { 0, 3, 0 }, RED)
			b.add("Block", { 0.6, 1, 0.6 }, { 0, 5, 0 }, CYAN, M.Neon)
		else
			b.add("Ellipsoid", { 6, 3, 4.4 }, { 0, 0.5, 0 }, if i % 2 == 0 then SNOW_BLUE else ICE:Lerp(SNOW, 0.5), M.Snow)
			b.add("Block", { 1, 3.4, 1 }, { 1.8, 1.4, 0.6 }, ICE, M.Ice, { r = { 10, 20, -16 } })
		end
		return b
	end)
	scatter(ctx, { count = 24, per = { 3, 5 }, spread = 20, margin = 6, block = 5, breakable = true }, function(cf)
		local b = Kit.new("SnowPine", cf, n(1, 1.9))
		b.add("Cyl", { 1.4, 4 }, { 0, 1.6, 0 }, WOOD_DARK, M.Wood, { solid = true })
		b.add("Cyl", { 9, 3 }, { 0, 4.6, 0 }, PINE, M.Grass)
		b.add("Cyl", { 6.4, 3 }, { 0, 7.6, 0 }, PINE:Lerp(SNOW, 0.15), M.Grass)
		b.add("Cyl", { 3.4, 3.4 }, { 0, 10.8, 0 }, SNOW, M.Snow)
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 13, margin = 7, solid = true, block = 7 }, function(cf, i)
		local b = Kit.new("SnowyBoulder", cf, n(0.8, 1.6))
		b.add("Block", { 8, 6, 7 }, { 0, 2, 0 }, if i % 2 == 0 then ROCK else ROCK_DARK, M.Slate, { r = { 10, 0, 12 }, solid = true })
		b.add("Ellipsoid", { 8.6, 3, 7.4 }, { -0.4, 5.1, 0 }, SNOW, M.Snow, { r = { 8, 0, 10 } })
		b.add("Block", { 4, 3, 3.6 }, { 5, 1, -2.4 }, ROCK, M.Slate, { r = { 20, 40, 8 } })
		return b
	end)
	scatter(ctx, { count = 14, margin = 6, solid = true, block = 5 }, function(cf, i)
		local b = Kit.new("GlowCrystals", cf, n(0.9, 1.6))
		local col = NEONS[i % 4 + 1]
		b.add("Block", { 2.2, 11, 2.2 }, { 0, 4.6, 0 }, col, M.Neon, { r = { 6, 20, -5 }, solid = true })
		b.add("Block", { 1.8, 7.5, 1.8 }, { 1.9, 3, 0.6 }, ICE, M.Ice, { r = { 0, 45, -24 } })
		b.add("Block", { 1.6, 6, 1.6 }, { -1.7, 2.4, -0.8 }, col:Lerp(SNOW, 0.4), M.Neon, { r = { 10, 0, 26 } })
		b.add("Ellipsoid", { 7, 2.4, 6 }, { 0, 0.2, 0 }, SNOW, M.Snow)
		return b
	end)
	scatter(ctx, { count = 12, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("LanternPost", cf)
		b.add("Block", { 0.7, 9, 0.7 }, { 0, 4.5, 0 }, WOOD_DARK, M.Wood, { solid = true })
		b.add("Block", { 0.5, 0.5, 3.4 }, { 0, 8.6, -1.4 }, WOOD_DARK, M.Wood)
		b.add("Block", { 1.4, 2, 1.4 }, { 0, 7.2, -2.6 }, WARM, M.Neon)
		b.add("Block", { 1.8, 0.5, 1.8 }, { 0, 8.3, -2.6 }, if i % 2 == 0 then SNOW else DARK)
		return b
	end)
	local signs = { "< LODGE", "YETI XING", "BRRR", "SKI JUMP >", "NO SIGNAL" }
	scatter(ctx, { count = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("TrailSign", cf)
		b.add("Block", { 0.7, 8, 0.7 }, { 0, 4, 0 }, WOOD_DARK, M.Wood, { solid = true })
		local plank = b.add("Block", { 7.4, 2.2, 0.5 }, { 0.4, 6.8, -0.5 }, WOOD, M.WoodPlanks, { r = { 0, 0, -4 } })
		Kit.sign(plank, Enum.NormalId.Front, signs[(i - 1) % #signs + 1], SNOW)
		b.add("Block", { 7.6, 0.6, 1 }, { 0.4, 8.1, -0.5 }, SNOW, M.Snow, { r = { 0, 0, -4 } })
		return b
	end)
	scatter(ctx, { count = 8, margin = 5, block = 4, breakable = true }, function(cf, i)
		local b = Kit.new("Sled", cf)
		b.add("Block", { 4, 0.5, 8 }, { 0, 1.8, 0 }, ({ RED, WOOD, rgb(50, 110, 190) })[i % 3 + 1], M.WoodPlanks, { solid = true })
		for _, s in { -1, 1 } do
			b.add("Block", { 0.4, 0.5, 9 }, { s * 1.6, 0.25, -0.4 }, CHROME, M.Metal)
			b.bar({ s * 1.6, 0.4, -4.8 }, { s * 1.6, 2.4, -5.8 }, 0.4, CHROME, M.Metal)
		end
		b.add("Block", { 2.4, 1.8, 2.4 }, { 0, 2.9, 1.8 }, WARM, M.Fabric)
		return b
	end)
	scatter(ctx, { count = 8, margin = 5, block = 5 }, function(cf)
		local b = Kit.new("LogPile", cf)
		for _, p in { { -2.2, 1.1 }, { 0, 1.1 }, { 2.2, 1.1 }, { -1.1, 3 }, { 1.1, 3 } } do
			b.add("Cyl", { 2.2, 9 }, { p[1], p[2], 0 }, WOOD, M.Wood, { r = { 90, 0, 0 }, solid = p[2] < 2 })
		end
		b.add("Ellipsoid", { 5, 1.4, 8.6 }, { 0, 4.1, 0 }, SNOW, M.Snow)
		return b
	end)
	scatter(ctx, { count = 5, margin = 8, block = 6 }, function(cf)
		local b = Kit.new("CampFire", cf)
		b.bar({ -1.8, 0.4, 0 }, { 1.8, 0.8, 0.6 }, 0.8, WOOD_DARK, M.Wood)
		b.bar({ 0.4, 0.4, -1.8 }, { -0.4, 0.9, 1.8 }, 0.8, WOOD_DARK, M.Wood)
		b.add("Ball", { 1.8 }, { 0, 1.4, 0 }, WARM, M.Neon, { light = 18 })
		for i = 0, 1 do
			b.add("Cyl", { 2, 7 }, { 0, 1, i * 12 - 6 }, WOOD, M.Wood, { r = { 0, i * 20, 90 }, solid = true })
		end
		return b
	end)
	scatter(ctx, { count = 5, margin = 7, solid = true, block = 6 }, function(cf)
		local b = Kit.new("PolarBear", cf, n(0.9, 1.3))
		b.add("Ellipsoid", { 5.4, 5.4, 9.4 }, { 0, 5, 0 }, SNOW, M.Fabric, { solid = true })
		b.add("Ellipsoid", { 3.6, 3.4, 4 }, { 0, 6.2, -5.2 }, SNOW, M.Fabric)
		b.add("Ellipsoid", { 1.8, 1.6, 2.4 }, { 0, 5.6, -7.2 }, SNOW_BLUE, M.Fabric)
		b.add("Ball", { 0.8 }, { 0, 6, -8.3 }, DARK)
		for _, s in { -1, 1 } do
			b.bar({ s * 1.6, 4, -2.8 }, { s * 1.7, 0, -3 }, 2, SNOW, M.Fabric)
			b.bar({ s * 1.6, 4, 2.8 }, { s * 1.7, 0, 3 }, 2, SNOW, M.Fabric)
			b.add("Ball", { 1.2 }, { s * 1.4, 7.8, -4.6 }, SNOW_BLUE, M.Fabric)
			b.add("Ball", { 0.5 }, { s * 0.9, 6.8, -6.9 }, DARK)
		end
		return b
	end)
	scatter(ctx, { count = 6, per = { 3, 5 }, spread = 7, margin = 3 }, function(cf, i)
		return penguin(cf, i, n(0.9, 1.3))
	end)
	scatter(ctx, { count = 14, per = { 1, 3 }, spread = 9, margin = 4, block = 4, breakable = true }, function(cf)
		local b = Kit.new("BabyPine", cf, n(0.8, 1.4))
		b.add("Cyl", { 5, 2 }, { 0, 1.6, 0 }, PINE, M.Grass, { solid = true })
		b.add("Cyl", { 3.4, 2 }, { 0, 3.5, 0 }, PINE:Lerp(SNOW, 0.12), M.Grass)
		b.add("Cyl", { 1.8, 2 }, { 0, 5.4, 0 }, SNOW, M.Snow)
		return b
	end)
	scatter(ctx, { count = 9, margin = 3 }, function(cf, i)
		local b = Kit.new("CrossedSkis", cf)
		local col = NEONS[i % 4 + 1]
		b.add("Block", { 0.8, 9, 0.25 }, { 0, 4, 0 }, col, nil, { r = { 0, 0, 14 } })
		b.add("Block", { 0.8, 9, 0.25 }, { 0, 4, 0.4 }, col, nil, { r = { 0, 0, -14 } })
		b.add("Ellipsoid", { 4, 1.6, 3 }, { 0, 0, 0 }, SNOW, M.Snow)
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 2 }, spread = 8, margin = 3 }, function(cf)
		local b = Kit.new("SnowyStump", cf, n(0.8, 1.4))
		b.add("Cyl", { 2.8, 2.2 }, { 0, 1, 0 }, WOOD_DARK, M.Wood)
		b.add("Ellipsoid", { 3.1, 1.2, 3.1 }, { 0, 2.2, 0 }, SNOW, M.Snow)
		return b
	end)
	-- ground details: snow drifts, glowing frost flowers, ice shards, frozen shrubs
	scatter(ctx, { count = 80, margin = 20 }, function(cf, i)
		local b = Kit.new("SnowDrift", cf)
		b.add("Ellipsoid", { n(22, 42), n(2, 4.4), n(13, 22) }, { 0, 0, 0 }, if i % 2 == 0 then SNOW else SNOW_BLUE, M.Snow)
		return b
	end)
	scatter(ctx, { count = 20, per = { 2, 4 }, spread = 6, margin = 2 }, function(cf, i)
		local b = Kit.new("FrostFlower", cf, n(0.8, 1.4))
		b.add("Block", { 0.25, 2.2, 0.25 }, { 0, 1.1, 0 }, PINE)
		b.add("Block", { 1.3, 1.3, 1.3 }, { 0, 2.5, 0 }, NEONS[i % 4 + 1], M.Neon, { r = { 45, 0, 35 } })
		return b
	end)
	scatter(ctx, { count = 24, per = { 2, 4 }, spread = 7, margin = 2.5 }, function(cf)
		local b = Kit.new("IceShard", cf, n(0.7, 1.7))
		b.add("Block", { 1.1, 3.6, 1.1 }, { 0, 1.3, 0 }, ICE, M.Ice, { r = { 12, 30, 14 } })
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 8, margin = 2.5 }, function(cf)
		local b = Kit.new("FrozenShrub", cf, n(0.8, 1.3))
		b.add("Ball", { 2.8 }, { 0, 1, 0 }, rgb(150, 200, 205), M.Grass)
		b.add("Ellipsoid", { 2.4, 1.2, 2.4 }, { 0.1, 2.2, 0 }, SNOW, M.Snow)
		return b
	end)
end

return FrostPeaksDecor
