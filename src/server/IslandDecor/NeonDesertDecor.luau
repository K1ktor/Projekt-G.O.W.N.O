-- NeonDesertDecor: decorations of the Neon Desert island (landmarks placed by hand + random small props).
-- Reserve() places the landmarks before MapService builds the island (its random mesas and cacti keep clear), Build() adds the small props after it.
-- Offsets are studs from the island centre; the drag strip is |z| < 22, the loop road sits near |x| = 465 / |z| = 325.
local Kit = require(script.Parent.BiomeKit)

local NeonDesertDecor = {}

local M = Enum.Material
local rgb = Color3.fromRGB
local SAND = rgb(235, 200, 130)
local SAND_LIGHT = rgb(246, 216, 152)
local SAND_DARK = rgb(214, 172, 104)
local STONE = { rgb(205, 110, 60), rgb(225, 140, 80), rgb(190, 95, 55), rgb(214, 124, 70) }
local BONE = rgb(243, 233, 208)
local BONE_DARK = rgb(214, 198, 164)
local WOOD = rgb(150, 100, 62)
local WOOD_DARK = rgb(104, 68, 44)
local DARK = rgb(26, 26, 36)
local CHROME = rgb(120, 128, 146)
local WHITE = rgb(246, 246, 250)
local CYAN = rgb(0, 235, 255)
local PINK = rgb(255, 50, 175)
local ORANGE = rgb(255, 150, 40)
local LIME = rgb(130, 255, 90)
local PURPLE = rgb(185, 65, 255)
local GREEN = rgb(74, 164, 84)
local GREEN_DARK = rgb(52, 130, 74)
local NEONS = { CYAN, PINK, ORANGE, LIME, PURPLE }

NeonDesertDecor.Lanes = {
	{ X0 = -210, X1 = -60, Z0 = 125, Z1 = 175 }, -- mega ramp
	{ X0 = -150, X1 = -60, Z0 = 85, Z1 = 215 }, -- stunt park kickers
}

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
-- skeleton of a giant sand beast; the rib cage is a tunnel you can drive through
local function beast(ctx, cf: CFrame)
	local b = Kit.new("SandBeast", cf)
	local solid = { solid = true }
	for i = 0, 6 do
		local z = -24 + i * 8
		local k = 1 - math.abs(i - 2.5) * 0.07
		b.add("Block", { 4.5, 4, 6 }, { 0, 24 * k, z }, BONE, M.Sandstone, { r = { (i - 2.5) * 3, 0, 0 }, solid = true })
		b.add("Wedge", { 1.6, 5, 5 }, { 0, 24 * k + 4, z }, BONE_DARK, M.Sandstone)
		if i <= 5 then
			for _, s in { -1, 1 } do
				b.bar({ s * 1.5, 24 * k, z }, { s * 12 * k, 20 * k, z }, 2.4, BONE, nil, solid)
				b.bar({ s * 12 * k, 20 * k, z }, { s * 17 * k, 9 * k, z }, 2.2, BONE, nil, solid)
				b.bar({ s * 17 * k, 9 * k, z }, { s * 14 * k, -1, z - 1 }, 1.9, BONE_DARK, nil, solid)
			end
		end
	end
	-- tail sinking into the sand
	for i = 1, 4 do
		b.add("Block", { 4 - i * 0.6, 3.6 - i * 0.5, 5.5 }, { math.sin(i * 0.7) * 3, 18 - i * 4.6, 26 + i * 5 }, BONE, M.Sandstone, { r = { 40, i * 8, 0 } })
	end
	-- skull resting on the ground
	b.bar({ 0, 23, -26 }, { 0, 12, -34 }, 4, BONE, M.Sandstone, solid)
	b.add("Block", { 15, 10, 13 }, { 0, 7.5, -39 }, BONE, M.Sandstone, solid)
	b.add("Wedge", { 11, 7, 12 }, { 0, 6, -51 }, BONE, M.Sandstone, { solid = true })
	b.add("Block", { 12, 2, 20 }, { 0, 1, -46 }, BONE_DARK, M.Sandstone, solid)
	for _, s in { -1, 1 } do
		b.add("Ball", { 4.6 }, { s * 5.6, 8.5, -44.6 }, DARK)
		b.add("Ball", { 1.8 }, { s * 5.6, 8.5, -46.6 }, PINK, M.Neon)
		b.bar({ s * 6, 12, -36 }, { s * 14, 17, -38 }, 3, BONE_DARK, nil, solid)
		b.bar({ s * 14, 17, -38 }, { s * 17, 24, -46 }, 2, BONE_DARK)
		for i = 0, 3 do
			b.add("Block", { 1, 2, 1 }, { s * 4.6, 2.6, -55.5 + i * 3.4 }, WHITE, nil, { r = { 0, 45, 0 } })
		end
	end
	Kit.place(ctx, b, 46)
end

-- flying saucer that ploughed into the sand
local function ufo(ctx, cf: CFrame)
	local b = Kit.new("CrashedSaucer", cf)
	local tilt = CFrame.new(0, 9, 0) * CFrame.Angles(math.rad(16), 0, math.rad(9))
	local s = Kit.new("CrashedSaucer", cf * tilt)
	local solid = { solid = true }
	s.add("Cyl", { 30, 3 }, { 0, -3, 0 }, CHROME, M.Metal, solid)
	s.add("Cyl", { 50, 2.6 }, { 0, 0, 0 }, rgb(168, 176, 196), M.Metal, solid)
	s.add("Cyl", { 51.5, 0.8 }, { 0, 0, 0 }, LIME, M.Neon)
	s.add("Cyl", { 38, 2.4 }, { 0, 2.4, 0 }, CHROME, M.Metal, solid)
	s.add("Cyl", { 26, 2 }, { 0, 4.4, 0 }, rgb(168, 176, 196), M.Metal, solid)
	s.add("Ball", { 20 }, { 0, 6, 0 }, rgb(120, 255, 210), M.Glass, { t = 0.45 })
	s.add("Block", { 3, 4, 3 }, { 0, 7.5, 2 }, DARK)
	for i = 0, 9 do
		local a = math.rad(i * 36)
		s.add("Ball", { 2.4 }, { math.cos(a) * 21.5, 1.6, math.sin(a) * 21.5 }, if i % 2 == 0 then PINK else LIME, M.Neon)
	end
	for _, c in s.Model:GetChildren() do
		c.Parent = b.Model
	end
	-- crater rim, skid trench and torn-off panels
	for i = 0, 11 do
		local a = math.rad(i * 30 + 8)
		local d = 31 + (i % 3) * 1.5
		b.add("Block", { 9 + i % 4, 5 + i % 3 * 1.5, 6 }, { math.cos(a) * d, 0.8, math.sin(a) * d }, if i % 2 == 0 then SAND_DARK else STONE[i % 4 + 1], M.Sandstone, { r = { 14, -i * 30, 20 }, solid = true })
	end
	b.add("Cyl", { 58, 0.3 }, { 0, 0.16, 0 }, rgb(120, 86, 62), M.Sand)
	b.add("Block", { 7, 0.5, 7 }, { 24, 1.4, -26 }, CHROME, M.DiamondPlate, { r = { 25, 30, 10 } })
	b.add("Block", { 5, 0.5, 8 }, { -28, 1.2, -22 }, CHROME, M.DiamondPlate, { r = { -20, 60, 12 } })
	-- the pilot came out to look for wifi
	local p = Kit.new("Pilot", cf * CFrame.new(9, 0, -33) * CFrame.Angles(0, math.rad(15), 0))
	p.add("Ellipsoid", { 2.6, 3.6, 2.2 }, { 0, 2.6, 0 }, PURPLE)
	p.add("Ellipsoid", { 4.2, 3.6, 3.6 }, { 0, 5.8, 0 }, LIME)
	for _, sx in { -1, 1 } do
		p.add("Ellipsoid", { 1.2, 1.7, 0.7 }, { sx * 0.95, 5.9, -1.6 }, DARK)
		p.bar({ sx * 0.6, 1.4, 0 }, { sx * 0.7, 0, 0 }, 0.7, LIME)
		p.bar({ sx * 1.1, 3.4, 0 }, { sx * 1.7, 4.6, -1.8 }, 0.5, LIME)
		p.bar({ sx * 0.7, 7.3, 0 }, { sx * 1.3, 8.8, 0 }, 0.2, LIME)
		p.add("Ball", { 0.6 }, { sx * 1.3, 8.9, 0 }, PINK, M.Neon)
	end
	p.add("Block", { 1.4, 2.2, 0.2 }, { 1.7, 5.2, -2 }, CYAN, M.Neon)
	p.Model.Parent = b.Model
	local vent = b.add("Block", { 2, 1, 2 }, { 8, 13, 10 }, DARK, M.Metal, { light = 30 })
	Kit.smoke(vent, rgb(90, 90, 100), 9, 5)
	Kit.place(ctx, b, 40)
end

-- natural sandstone arch, wide enough for a car
local function rockArch(ctx, cf: CFrame)
	local b = Kit.new("SandstoneArch", cf)
	for _, s in { -1, 1 } do
		for i = 0, 4 do
			local w = 17 - i * 1.6 + (i % 2) * 2
			b.add("Block", { w, 7, w * 0.95 }, { s * (24 - i * i * 0.45), 3 + i * 6.4, 0 }, STONE[(i + (if s > 0 then 1 else 0)) % 4 + 1], M.Sandstone, { r = { 0, i * 23 * s, s * i * 2 }, solid = true })
		end
		b.add("Block", { 12, 6, 9 }, { s * 34, 2, 5 * s }, STONE[3], M.Sandstone, { r = { 8, 30, 10 }, solid = true })
	end
	for i, x in { -12, 0, 12 } do
		b.add("Block", { 16, 7.5, 13 - i % 2 * 2 }, { x, if x == 0 then 35.5 else 33.5, 0 }, STONE[i], M.Sandstone, { r = { 0, i * 6, -x * 1.1 }, solid = true })
	end
	b.add("Block", { 9, 3, 8 }, { 3, 40, 0 }, SAND_DARK, M.Sandstone, { r = { 0, 25, 0 } })
	-- glowing strata lines
	for _, s in { -1, 1 } do
		b.add("Block", { 14.6, 0.5, 14 }, { s * 23.3, 12.8, 0 }, ORANGE, M.Neon, { r = { 0, 23 * s, 0 } })
		b.add("Block", { 15, 0.5, 14 }, { s * 20, 25.6, 0 }, PINK, M.Neon, { r = { 0, 69 * s, 0 } })
	end
	Kit.place(ctx, b, 40)
end

-- sphinx cat with neon headphones
local function sphinxCat(ctx, cf: CFrame)
	local b = Kit.new("SphinxCat", cf)
	local solid = { solid = true }
	local body = rgb(232, 186, 112)
	local stripe = rgb(40, 110, 190)
	b.add("Block", { 32, 3, 66 }, { 0, 1.5, 4 }, STONE[4], M.Sandstone, solid)
	b.add("Block", { 32.6, 0.6, 66.6 }, { 0, 2.6, 4 }, CYAN, M.Neon)
	b.add("Block", { 20, 14, 38 }, { 0, 10, 13 }, body, M.Sandstone, solid)
	b.add("Wedge", { 18, 5, 26 }, { 0, 19.4, 9 }, body, M.Sandstone, { r = { 0, 180, 0 }, solid = true })
	b.add("Block", { 17, 18, 12 }, { 0, 14, -9 }, body, M.Sandstone, solid)
	for _, s in { -1, 1 } do
		b.add("Block", { 6.5, 5, 24 }, { s * 6.6, 5.5, -21 }, body, M.Sandstone, solid)
		for k = -1, 1 do
			b.add("Block", { 0.5, 2.4, 0.4 }, { s * 6.6 + k * 1.8, 4.6, -33.1 }, DARK)
		end
		b.add("Block", { 5, 12, 16 }, { s * 11.5, 8.5, 22 }, SAND_DARK, M.Sandstone, solid)
		-- ears, eyes, whiskers
		b.add("Wedge", { 2.4, 8, 6 }, { s * 6, 42, -10 }, body, M.Sandstone, { r = { 0, s * 90, 0 } })
		b.add("Block", { 4.4, 3.2, 0.6 }, { s * 4.2, 31, -20.2 }, DARK)
		b.add("Block", { 1.4, 3, 0.7 }, { s * 4.2, 31, -20.4 }, LIME, M.Neon)
		b.bar({ s * 3, 26.5, -20.5 }, { s * 11, 28, -21 }, 0.35, WHITE)
		b.bar({ s * 3, 25.8, -20.5 }, { s * 11, 24.8, -21 }, 0.35, WHITE)
		-- striped head cloth
		for i = 0, 3 do
			b.add("Block", { 3.4, 4.6, 12 - i }, { s * (10 + i * 0.7), 34 - i * 4.6, -9 }, if i % 2 == 0 then stripe else rgb(255, 205, 60), M.SmoothPlastic, { r = { 0, 0, s * 8 } })
		end
		-- headphones
		b.add("Cyl", { 10, 4 }, { s * 14, 30, -13 }, DARK, nil, { r = { 0, 0, 90 } })
		b.add("Cyl", { 7, 4.6 }, { s * 14, 30, -13 }, PINK, M.Neon, { r = { 0, 0, 90 } })
		b.bar({ s * 14, 34, -13 }, { s * 9, 43, -13 }, 2, DARK)
	end
	b.bar({ -9.6, 43, -13 }, { 9.6, 43, -13 }, 2, DARK)
	b.add("Block", { 19, 16, 15 }, { 0, 30, -12.5 }, body, M.Sandstone, solid)
	b.add("Block", { 6, 3.6, 2 }, { 0, 26.4, -20.6 }, SAND_LIGHT, M.Sandstone)
	b.add("Block", { 2.4, 1.4, 1 }, { 0, 28, -21.4 }, PINK)
	b.add("Block", { 14, 2, 1 }, { 0, 20.6, -15.6 }, rgb(255, 205, 60), M.Metal)
	b.bar({ 8, 5, 34 }, { 16, 5, 30 }, 3, body, M.Sandstone)
	b.bar({ 16, 5, 30 }, { 17, 7, 14 }, 2.6, SAND_DARK, M.Sandstone)
	Kit.place(ctx, b, 42)
	ctx.Block((cf * CFrame.new(0, 0, -62)).Position, 20) -- keep the view from the front open
end

local function camel(cf: CFrame, cloth: Color3)
	local b = Kit.new("Camel", cf)
	local fur = rgb(206, 156, 98)
	b.add("Ellipsoid", { 4.4, 4.6, 9 }, { 0, 6.4, 0 }, fur)
	b.add("Ellipsoid", { 3, 4, 3.4 }, { 0, 8.8, 1.6 }, fur)
	b.add("Ellipsoid", { 3, 4, 3.4 }, { 0, 8.8, -1.8 }, fur)
	b.add("Block", { 4.7, 3, 2 }, { 0, 7.6, 0 }, cloth, M.Fabric)
	for _, s in { -1, 1 } do
		b.bar({ s * 1.3, 5.4, 3 }, { s * 1.4, 0, 3.2 }, 1, fur)
		b.bar({ s * 1.3, 5.4, -3 }, { s * 1.4, 0, -2.8 }, 1, fur)
	end
	b.bar({ 0, 6.4, -4 }, { 0, 10.6, -6.4 }, 1.6, fur)
	b.add("Ellipsoid", { 1.9, 2, 3.8 }, { 0, 11, -7.4 }, fur)
	b.add("Block", { 2.3, 0.6, 0.6 }, { 0, 11.6, -7.4 }, DARK) -- cool shades
	return b
end

-- nomad market: striped tents around a camp fire
local function bazaar(ctx, cf: CFrame)
	local b = Kit.new("NomadBazaar", cf)
	local cloths = { rgb(230, 60, 90), rgb(40, 150, 200), rgb(250, 170, 40), rgb(140, 80, 210) }
	for i = 1, 4 do
		local a = math.rad(i * 90 - 45)
		local t = Kit.new("Tent", cf * CFrame.new(math.cos(a) * 27, 0, math.sin(a) * 21) * CFrame.Angles(0, -a + math.pi / 2 + math.pi, 0))
		for _, sx in { -1, 1 } do
			t.bar({ sx * 7, 0, -5 }, { sx * 7, 8, -5 }, 0.6, WOOD, M.Wood, { solid = true })
			t.bar({ sx * 7, 0, 5 }, { sx * 7, 10.5, 5 }, 0.6, WOOD, M.Wood, { solid = true })
		end
		for k = -2, 2 do
			t.add("Block", { 3.3, 0.4, 13 }, { k * 3.3, 9.4, -0.4 }, if k % 2 == 0 then cloths[i] else WHITE, M.Fabric, { r = { -13, 0, 0 } })
			t.add("Block", { 3.3, 1.8, 0.3 }, { k * 3.3, 7.2, -6.7 }, if k % 2 == 0 then cloths[i] else WHITE, M.Fabric)
		end
		t.add("Block", { 14, 9.6, 0.4 }, { 0, 4.8, 5 }, cloths[i]:Lerp(DARK, 0.25), M.Fabric)
		t.add("Block", { 12, 3, 3 }, { 0, 1.5, -4 }, WOOD, M.WoodPlanks, { solid = true })
		for k = -1, 1 do
			t.add("Ball", { 1.7 }, { k * 3.4, 3.7, -4 }, NEONS[(i + k) % 5 + 1], if k == 0 then M.Neon else M.SmoothPlastic)
		end
		t.add("Block", { 15, 0.15, 12 }, { 0, 0.1, -1 }, cloths[i % 4 + 1], M.Fabric)
		t.Model.Parent = b.Model
	end
	for i = 0, 2 do
		b.bar({ math.cos(i * 2.1) * 2.6, 0.3, math.sin(i * 2.1) * 2.6 }, { 0, 2.4, 0 }, 0.8, WOOD_DARK, M.Wood)
	end
	local fire = b.add("Ball", { 2.4 }, { 0, 1.4, 0 }, ORANGE, M.Neon, { light = 26 })
	local flame = Instance.new("Fire")
	flame.Heat = 8
	flame.Size = 5
	flame.Parent = fire
	for i = 0, 5 do
		local a = math.rad(i * 60)
		b.add("Block", { 1.8, 1.2, 1.4 }, { math.cos(a) * 4, 0.5, math.sin(a) * 4 }, STONE[3], M.Rock, { r = { 0, i * 50, 0 } })
	end
	for i, p in { { -12, 0, 6, 70 }, { 11, 0, -7, -60 } } do
		camel(cf * CFrame.new(p[1], 0, p[3]) * CFrame.Angles(0, math.rad(p[4]), 0), cloths[i]).Model.Parent = b.Model
	end
	Kit.place(ctx, b, 42)
end

-- show cars planted nose-first in the sand
local function carRanch(ctx, cf: CFrame)
	local b = Kit.new("CarRanch", cf)
	for i = 1, 6 do
		local col = NEONS[(i - 1) % 5 + 1]
		local c = Kit.new("BuriedCar", cf * CFrame.new(-37.5 + i * 11, 4.5, 0) * CFrame.Angles(math.rad(-62 - i % 3 * 6), 0, 0))
		c.add("Block", { 7, 3, 18 }, { 0, 0, 0 }, col:Lerp(DARK, 0.15), M.Metal, { solid = true })
		c.add("Block", { 6, 2.6, 8 }, { 0, 2.7, 1 }, rgb(150, 215, 240), M.Glass, { t = 0.2 })
		c.add("Block", { 6.1, 0.5, 6.4 }, { 0, 4.1, 1 }, col, M.Metal)
		c.add("Block", { 7.2, 0.5, 18.2 }, { 0, -1, 0 }, if i % 2 == 0 then WHITE else CYAN, M.Neon)
		c.add("Block", { 7.2, 0.9, 0.3 }, { 0, 0.6, 9.1 }, rgb(255, 60, 60), M.Neon)
		for _, z in { -5.5, 5.5 } do
			c.add("Cyl", { 3.6, 7.8 }, { 0, -1.4, z }, DARK, M.SmoothPlastic, { r = { 0, 0, 90 } })
		end
		c.Model.Parent = b.Model
		b.add("Ellipsoid", { 13, 4, 11 }, { -37.5 + i * 11, 0, -2 }, SAND_DARK, M.Sand)
	end
	Kit.place(ctx, b, 40)
end

-- deserted western street: every shop is just a facade with a porch
local function ghostTown(ctx, cf: CFrame)
	local b = Kit.new("GhostTown", cf)
	local shops = {
		{ "SALOON", rgb(170, 96, 62), 22 },
		{ "CLOUT BANK", rgb(120, 140, 120), 17 },
		{ "HOTEL", rgb(186, 140, 82), 24 },
		{ "SHERIFF", rgb(120, 92, 120), 16 },
	}
	for i, shop in shops do
		local x = -78 + i * 31
		local col, h = shop[2] :: Color3, shop[3] :: number
		local s = Kit.new("Shop", cf * CFrame.new(x, 0, 0))
		s.add("Block", { 24, h - 5, 17 }, { 0, (h - 5) / 2, 9 }, col:Lerp(DARK, 0.2), M.WoodPlanks, { solid = true })
		s.add("Block", { 26, h, 1.4 }, { 0, h / 2, 0 }, col, M.WoodPlanks, { solid = true })
		s.add("Block", { 27.4, 1.2, 2.4 }, { 0, h, 0 }, WHITE:Lerp(col, 0.35), M.Wood)
		s.add("Block", { 26, 0.8, 7 }, { 0, 0.4, -4 }, WOOD, M.WoodPlanks, { solid = true })
		s.add("Block", { 26, 0.6, 8 }, { 0, 9.6, -4 }, WOOD_DARK, M.WoodPlanks, { r = { 8, 0, 0 } })
		for _, sx in { -1, 1 } do
			s.bar({ sx * 12, 0.8, -7 }, { sx * 12, 9.2, -7 }, 0.8, WOOD_DARK, M.Wood, { solid = true })
			s.add("Block", { 4.6, 4.6, 0.3 }, { sx * 7.6, 5, -0.8 }, rgb(255, 215, 120), M.Neon, { t = 0.15 })
			s.add("Block", { 0.4, 4.6, 0.5 }, { sx * 7.6, 5, -0.9 }, WOOD_DARK, M.Wood)
		end
		s.add("Block", { 4.6, 7, 0.4 }, { 0, 4.2, -0.8 }, WOOD_DARK, M.WoodPlanks)
		local board = s.add("Block", { 18, 3.6, 0.6 }, { 0, h - 3.4, -1 }, DARK, M.WoodPlanks)
		Kit.sign(board, Enum.NormalId.Front, shop[1] :: string, NEONS[i], nil)
		s.Model.Parent = b.Model
	end
	-- wagon and barrels out front
	local w = Kit.new("Wagon", cf * CFrame.new(-16, 0, -19) * CFrame.Angles(0, math.rad(20), 0))
	w.add("Block", { 14, 2.4, 6.4 }, { 0, 3.6, 0 }, WOOD, M.WoodPlanks, { solid = true })
	w.add("Cyl", { 7, 11 }, { 0, 6, 0 }, rgb(240, 228, 204), M.Fabric, { r = { 0, 0, 90 } })
	for _, x in { -4.5, 4.5 } do
		w.add("Cyl", { 5, 7.6 }, { x, 2.5, 0 }, WOOD_DARK, M.Wood, { r = { 90, 0, 0 } })
	end
	w.Model.Parent = b.Model
	for i, p in { { 16, -11 }, { 19, -11.6 }, { 17.4, -14 }, { -48, -11 } } do
		b.add("Cyl", { 2.8, 3.8 }, { p[1], 1.9, p[2] }, if i == 2 then WOOD_DARK else WOOD, M.WoodPlanks, { solid = true })
	end
	Kit.place(ctx, b, 34)
	for _, x in { -52, 52 } do
		ctx.Block((cf * CFrame.new(x, 0, 0)).Position, 26)
	end
end

local function waterTower(ctx, cf: CFrame)
	local b = Kit.new("WaterTower", cf)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b.bar({ sx * 7, 0, sz * 7 }, { sx * 4.6, 24, sz * 4.6 }, 1.1, WOOD_DARK, M.Wood, { solid = true })
		end
		b.bar({ sx * 6.4, 6, -6.4 }, { sx * 5.2, 18, 5.2 }, 0.5, WOOD_DARK, M.Wood)
		b.bar({ -6.4, 6, sx * 6.4 }, { 5.2, 18, sx * 5.2 }, 0.5, WOOD_DARK, M.Wood)
	end
	b.add("Cyl", { 16, 1 }, { 0, 24.5, 0 }, WOOD_DARK, M.WoodPlanks)
	b.add("Cyl", { 14, 13 }, { 0, 31.5, 0 }, WOOD, M.WoodPlanks, { solid = true })
	b.add("Cyl", { 14.4, 0.6 }, { 0, 28, 0 }, CYAN, M.Neon)
	b.add("Cyl", { 14.4, 0.6 }, { 0, 35, 0 }, CYAN, M.Neon)
	b.add("Cyl", { 15.6, 1.4 }, { 0, 38.6, 0 }, STONE[3], M.Metal)
	b.add("Cyl", { 10, 1.8 }, { 0, 40, 0 }, STONE[3], M.Metal)
	b.add("Cyl", { 4.5, 1.8 }, { 0, 41.6, 0 }, STONE[3], M.Metal)
	Kit.place(ctx, b, 11)
end

local function solarField(ctx, cf: CFrame)
	local b = Kit.new("SolarField", cf)
	for row = 0, 1 do
		for i = 0, 3 do
			local x, z = -36 + i * 24, -11 + row * 24
			b.bar({ x, 0, z }, { x, 5.4, z }, 1.2, CHROME, M.Metal, { solid = true })
			b.add("Block", { 19, 0.6, 11 }, { x, 6.4, z }, rgb(28, 52, 120), M.Glass, { r = { 28, 0, 0 }, reflect = 0.15, solid = true })
			b.add("Block", { 19.6, 0.4, 11.6 }, { x, 6.2, z }, CYAN, M.Neon, { r = { 28, 0, 0 } })
		end
	end
	b.add("Block", { 7, 8, 5 }, { 46, 4, 2 }, WHITE, M.Metal, { solid = true })
	b.add("Block", { 4, 1.2, 0.3 }, { 46, 6, -0.6 }, LIME, M.Neon)
	Kit.place(ctx, b, 32)
	for _, x in { -30, 30 } do
		ctx.Block((cf * CFrame.new(x, 0, 0)).Position, 24)
	end
end

local function windTurbine(ctx, cf: CFrame, phase: number)
	local b = Kit.new("WindTurbine", cf)
	b.add("Cyl", { 8, 1.6 }, { 0, 0.8, 0 }, CHROME, M.Concrete, { solid = true })
	b.add("Cyl", { 3.4, 30 }, { 0, 16, 0 }, WHITE, M.Metal, { solid = true })
	b.add("Cyl", { 2.4, 28 }, { 0, 44, 0 }, WHITE, M.Metal)
	b.add("Block", { 4, 4, 9 }, { 0, 59, 0.5 }, WHITE, M.Metal)
	b.add("Ball", { 4.6 }, { 0, 59, -5 }, ORANGE, M.Neon)
	for i = 0, 2 do
		local a = math.rad(phase + i * 120)
		b.add("Block", { 2.6, 24, 0.6 }, { math.sin(a) * 13, 59 + math.cos(a) * 13, -5 }, WHITE, nil, { r = { 0, 0, -math.deg(a) } })
		b.add("Block", { 2.7, 3, 0.7 }, { math.sin(a) * 23.4, 59 + math.cos(a) * 23.4, -5 }, PINK, M.Neon, { r = { 0, 0, -math.deg(a) } })
	end
	Kit.place(ctx, b, 8)
end

-- cargo plane that did not make it
local function planeWreck(ctx, cf: CFrame)
	local b = Kit.new("PlaneWreck", cf)
	local solid = { solid = true, r = { 84, 0, 0 } }
	local hull = rgb(222, 226, 232)
	b.add("Cyl", { 12, 26 }, { 0, 4.6, -6 }, hull, M.Metal, solid)
	b.add("Ball", { 12 }, { 0, 3.3, -19 }, hull, M.Metal, { solid = true })
	b.add("Block", { 8, 3, 4 }, { 0, 7.4, -21 }, rgb(120, 210, 240), M.Glass, { r = { 30, 0, 0 } })
	b.add("Cyl", { 12.2, 2 }, { 0, 5.2, -1 }, ORANGE, M.SmoothPlastic, { r = { 84, 0, 0 } })
	b.add("Cyl", { 10.4, 0.6 }, { 0, 5.9, 7.2 }, DARK, nil, { r = { 84, 0, 0 } })
	-- the tail broke off
	local t = Kit.new("Tail", cf * CFrame.new(7, 0, 21) * CFrame.Angles(0, math.rad(28), math.rad(8)))
	t.add("Cyl", { 10, 13 }, { 0, 4.4, 0 }, hull, M.Metal, { r = { 80, 0, 0 }, solid = true })
	t.add("Block", { 1, 13, 7 }, { 0, 14, 4 }, ORANGE, M.Metal, { r = { -18, 0, 0 } })
	t.add("Block", { 20, 0.9, 5 }, { 0, 8, 5 }, hull, M.Metal)
	t.Model.Parent = b.Model
	b.add("Block", { 24, 1, 8 }, { -17, 5, -5 }, hull, M.Metal, { r = { 0, 14, 13 }, solid = true })
	b.add("Block", { 21, 1, 8 }, { 20, 0.9, -12 }, hull, M.Metal, { r = { 0, -40, 3 } })
	for _, s in { -1, 1 } do
		b.add("Cyl", { 4, 6 }, { s * 16, 2.6, -10 }, CHROME, M.Metal, { r = { 90, s * 12, 0 } })
		for i = 0, 3 do
			b.add("Cyl", { 1.8, 0.4 }, { s * 5.9, 6 + i * 0.4, -13 + i * 4 }, rgb(255, 230, 150), M.Neon, { r = { 0, 0, 90 } })
		end
	end
	for i, p in { { 13, 6, 5 }, { 18, 2, 4 }, { -12, 12, 4 }, { -8, 17, 3 } } do
		b.add("Block", { p[3], p[3], p[3] }, { p[1], p[3] / 2, p[2] }, if i % 2 == 0 then WOOD else rgb(200, 150, 90), M.WoodPlanks, { r = { 0, i * 25, 0 }, solid = true })
	end
	Kit.place(ctx, b, 29)
end

-- roadside mascot: giant cactus in shades
local function coolCactus(ctx, cf: CFrame)
	local b = Kit.new("CoolCactus", cf)
	local solid = { solid = true }
	b.add("Cyl", { 14, 2 }, { 0, 1, 0 }, STONE[1], M.Sandstone, solid)
	b.add("Cyl", { 14.4, 0.5 }, { 0, 1.8, 0 }, PINK, M.Neon)
	b.add("Cyl", { 9, 28 }, { 0, 16, 0 }, GREEN, M.Grass, solid)
	b.add("Ball", { 9 }, { 0, 30, 0 }, GREEN, M.Grass)
	for i = 0, 7 do
		local a = math.rad(i * 45)
		b.bar({ math.cos(a) * 4.5, 3, math.sin(a) * 4.5 }, { math.cos(a) * 4.5, 29, math.sin(a) * 4.5 }, 0.6, GREEN_DARK)
	end
	-- one arm waves, the other one flexes
	b.bar({ 3, 13, 0 }, { 11, 13, 0 }, 4.6, GREEN, M.Grass)
	b.bar({ 11, 12, 0 }, { 12, 26, -2 }, 4.6, GREEN, M.Grass)
	b.add("Ball", { 4.8 }, { 12, 26, -2 }, GREEN, M.Grass)
	b.bar({ -3, 16, 0 }, { -11, 16, 0 }, 4.6, GREEN, M.Grass)
	b.bar({ -11, 17, 0 }, { -10, 8, -3 }, 4.6, GREEN, M.Grass)
	b.add("Ball", { 4.8 }, { -10, 8, -3 }, GREEN, M.Grass)
	b.add("Ball", { 4.6 }, { -11, 16, 0 }, GREEN, M.Grass)
	b.add("Ball", { 4.6 }, { 11, 13, 0 }, GREEN, M.Grass)
	for _, s in { -1, 1 } do
		b.add("Block", { 4.2, 3, 0.8 }, { s * 2.4, 26, -4.6 }, DARK, nil, { reflect = 0.2 })
		b.add("Block", { 1.6, 0.5, 0.2 }, { s * 2.4 - 0.6, 26.8, -5.1 }, CYAN, M.Neon, { r = { 0, 0, 25 } })
	end
	b.add("Block", { 9.6, 0.7, 1 }, { 0, 27.2, -4.5 }, DARK)
	b.add("Block", { 4.4, 0.8, 0.6 }, { 0.4, 22, -4.5 }, WHITE, nil, { r = { 0, 0, 8 } })
	b.add("Cyl", { 15, 0.8 }, { 0, 32, 0 }, rgb(224, 176, 96), M.Fabric, { r = { 0, 0, 6 } })
	b.add("Cyl", { 7.4, 5 }, { -0.4, 34.4, 0 }, rgb(224, 176, 96), M.Fabric, { r = { 0, 0, 6 } })
	b.add("Cyl", { 7.8, 1.2 }, { -0.1, 33, 0 }, PINK, M.Fabric, { r = { 0, 0, 6 } })
	Kit.place(ctx, b, 14)
end

local function ruins(ctx, cf: CFrame)
	local b = Kit.new("SunTemple", cf)
	local stone = rgb(236, 210, 160)
	b.add("Block", { 58, 1.6, 34 }, { 0, 0.8, 0 }, SAND_DARK, M.Sandstone, { solid = true })
	b.add("Block", { 50, 1.4, 27 }, { 0, 2.2, 0 }, stone, M.Sandstone, { solid = true })
	local heights = { 20, 20, 13, 20, 7, 20, 20, 16 }
	for i = 0, 7 do
		local x = -21 + (i % 4) * 14
		local z = if i < 4 then -10 else 10
		local h = heights[i + 1]
		b.add("Cyl", { 4.2, h }, { x, 2.9 + h / 2, z }, stone, M.Sandstone, { solid = true })
		b.add("Block", { 5.6, 1.4, 5.6 }, { x, 3.4, z }, SAND_DARK, M.Sandstone)
		if h == 20 then
			b.add("Block", { 5.8, 1.6, 5.8 }, { x, 23.4, z }, SAND_DARK, M.Sandstone)
		end
	end
	b.add("Block", { 21, 3, 5 }, { -14, 25.6, -10 }, stone, M.Sandstone)
	b.add("Block", { 21, 3, 5 }, { 0, 25.6, 10 }, stone, M.Sandstone)
	b.add("Cyl", { 4, 13 }, { 14, 4.8, -1 }, stone, M.Sandstone, { r = { 0, 35, 90 }, solid = true })
	-- floating sun disc
	b.add("Cyl", { 12, 1.6 }, { 0, 14, 0 }, ORANGE, M.Neon, { r = { 90, 0, 0 }, light = 34 })
	b.add("Cyl", { 15, 0.8 }, { 0, 14, 0 }, rgb(255, 205, 60), M.Metal, { r = { 90, 0, 0 } })
	for i = 0, 7 do
		local a = math.rad(i * 45)
		b.add("Block", { 1.4, 4.6, 0.8 }, { math.sin(a) * 11, 14 + math.cos(a) * 11, 0 }, rgb(255, 205, 60), M.Metal, { r = { 0, 0, -i * 45 } })
	end
	Kit.place(ctx, b, 35)
end

local function radioDish(ctx, cf: CFrame)
	local b = Kit.new("RadioDish", cf)
	b.add("Cyl", { 20, 2 }, { 0, 1, 0 }, CHROME, M.Concrete, { solid = true })
	b.add("Cyl", { 7, 14 }, { 0, 8, 0 }, WHITE, M.Metal, { solid = true })
	b.add("Block", { 10, 5, 6 }, { 0, 16.5, 0 }, CHROME, M.Metal, { solid = true })
	local d = Kit.new("Dish", cf * CFrame.new(0, 23, 0) * CFrame.Angles(math.rad(-48), 0, 0))
	d.add("Cyl", { 12, 2 }, { 0, 0, 0 }, WHITE, M.Metal)
	for i = 0, 11 do
		local a = math.rad(i * 30)
		d.add("Block", { 8.4, 0.7, 12 }, { math.sin(a) * 11, 3, math.cos(a) * 11 }, if i % 2 == 0 then WHITE else rgb(212, 218, 230), M.Metal, { r = { 0, i * 30, 0 } }).CFrame *= CFrame.Angles(math.rad(-28), 0, 0)
	end
	for i = 0, 2 do
		local a = math.rad(i * 120)
		d.bar({ math.sin(a) * 12, 4, math.cos(a) * 12 }, { 0, 17, 0 }, 0.5, CHROME, M.Metal)
	end
	d.add("Ball", { 3 }, { 0, 17, 0 }, PINK, M.Neon)
	d.Model.Parent = b.Model
	b.add("Block", { 12, 7, 9 }, { 16, 3.5, 6 }, WHITE, M.Metal, { solid = true })
	b.add("Block", { 12.4, 0.6, 9.4 }, { 16, 7, 6 }, CYAN, M.Neon)
	b.add("Block", { 7, 2.4, 0.3 }, { 16, 4.4, 1.4 }, rgb(120, 210, 240), M.Neon)
	Kit.place(ctx, b, 22)
end

local function balloon(ctx, cf: CFrame, a: Color3, c: Color3)
	local b = Kit.new("HotAirBalloon", cf)
	b.add("Ellipsoid", { 32, 36, 32 }, { 0, 26, 0 }, a, M.Fabric)
	b.add("Ellipsoid", { 33.4, 11, 33.4 }, { 0, 27, 0 }, c, M.Fabric)
	b.add("Cyl", { 32.2, 1 }, { 0, 27, 0 }, WHITE, M.Neon)
	b.add("Cyl", { 12, 4 }, { 0, 9.6, 0 }, c, M.Fabric)
	b.add("Block", { 7, 5, 7 }, { 0, -2, 0 }, WOOD, M.WoodPlanks)
	b.add("Block", { 7.6, 0.8, 7.6 }, { 0, 0.6, 0 }, WOOD_DARK, M.Wood)
	b.add("Ball", { 2 }, { 0, 5, 0 }, ORANGE, M.Neon)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b.bar({ sx * 3.2, 0.6, sz * 3.2 }, { sx * 4, 8, sz * 4 }, 0.3, WOOD_DARK)
		end
	end
	b.Model.Parent = ctx.Folder -- floats high above everything, so nothing to block
end

function NeonDesertDecor.Reserve(hooks)
	local ctx = Kit.context(hooks, 79207, NeonDesertDecor.Lanes)
	local function at(x: number, z: number, yaw: number?): CFrame
		return Kit.spot(ctx, x, z, yaw)
	end
	beast(ctx, at(368, -228, 48))
	ufo(ctx, at(0, -170))
	rockArch(ctx, at(-374, 228, 40))
	sphinxCat(ctx, at(368, 226, 40))
	bazaar(ctx, at(112, -250))
	carRanch(ctx, at(-368, -232, -40))
	ghostTown(ctx, at(-190, 262))
	waterTower(ctx, at(-92, 268))
	solarField(ctx, at(196, 82))
	windTurbine(ctx, at(150, 262, 10), 0)
	windTurbine(ctx, at(214, 228, -8), 40)
	windTurbine(ctx, at(270, 272, 6), 75)
	planeWreck(ctx, at(-84, -78, 62))
	coolCactus(ctx, at(120, -62, 180))
	ruins(ctx, at(-96, -258))
	radioDish(ctx, at(392, 92, 60))
	balloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(-330, 78, 62)), PINK, ORANGE)
	balloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(300, 96, -40)), CYAN, PURPLE)
	balloon(ctx, CFrame.new(ctx.Zone.Center + Vector3.new(-20, 110, 290)), ORANGE, rgb(255, 225, 90))
end

----------------------------------------------------------------------
-- Scattered props
----------------------------------------------------------------------
function NeonDesertDecor.Build(hooks)
	local ctx = Kit.context(hooks, 79208, NeonDesertDecor.Lanes)
	local rng: Random = ctx.Rng
	local function n(a: number, b: number): number
		return rng:NextNumber(a, b)
	end
	local scatter = Kit.scatter

	-- canyon skyline around the edge
	Kit.along(ctx, Kit.rim(ctx, 44), 9, 10, function(cf, i)
		local b = Kit.new("RimRock", cf)
		local h = n(10, 32)
		b.add("Block", { n(12, 16), h, n(11, 14) }, { 0, h / 2 - 1, 0 }, STONE[i % 4 + 1], M.Sandstone, { solid = true })
		b.add("Block", { n(8, 11), h * 0.45, n(8, 11) }, { n(-1, 1), h * 1.2 - 1, n(-1, 1) }, STONE[(i + 1) % 4 + 1], M.Sandstone, { r = { 0, 30, 0 } })
		return b
	end)
	Kit.along(ctx, Kit.shoulders(ctx, 26), 3, nil, function(cf, i)
		local b = Kit.new("Roadside", cf, n(1, 1.7))
		if i % 3 == 0 then
			b.add("Ellipsoid", { 3.4, 2.6, 3 }, { 0, 0.8, 0 }, if i % 2 == 0 then GREEN else rgb(150, 160, 80), M.Grass)
			b.add("Ball", { 0.8 }, { 0.5, 2.1, 0 }, NEONS[i % 5 + 1], M.Neon)
		else
			b.add("Block", { 3.4, 2.2, 2.6 }, { 0, 0.6, 0 }, STONE[i % 4 + 1], M.Sandstone, { r = { 9, 0, 12 } })
			b.add("Wedge", { 0.3, 2.8, 1.6 }, { 2.2, 1.3, 0.4 }, rgb(196, 168, 82), M.Grass, { r = { 6, 40, 0 } })
		end
		return b
	end)
	scatter(ctx, { count = 18, per = { 2, 4 }, spread = 20, margin = 6, block = 5, breakable = true }, function(cf)
		local b = Kit.new("JoshuaTree", cf, n(1, 1.8))
		b.bar({ 0, -0.5, 0 }, { 0, 7, 0 }, 1.6, WOOD, M.Wood, { solid = true })
		b.bar({ 0, 6, 0 }, { 3, 9.4, 0.6 }, 1.1, WOOD, M.Wood)
		b.add("Ball", { 4 }, { 0, 8.6, 0 }, rgb(112, 160, 84), M.Grass)
		b.add("Ball", { 3.4 }, { 3.4, 10.6, 0.6 }, rgb(134, 176, 92), M.Grass)
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 3 }, spread = 13, margin = 7, solid = true, block = 7 }, function(cf, i)
		local b = Kit.new("RockStack", cf, n(0.8, 1.5))
		b.add("Block", { 9, 5, 7 }, { 0, 2, 0 }, STONE[i % 4 + 1], M.Sandstone, { r = { 5, 0, 6 }, solid = true })
		b.add("Block", { 6, 4, 5.4 }, { 0.6, 5.6, 0.3 }, STONE[(i + 1) % 4 + 1], M.Sandstone, { r = { -6, 40, -5 }, solid = true })
		b.add("Block", { 4, 3, 4 }, { 5.6, 1.2, -2.6 }, STONE[(i + 2) % 4 + 1], M.Sandstone, { r = { 10, 60, 14 } })
		return b
	end)
	scatter(ctx, { count = 12, margin = 6, solid = true, block = 5 }, function(cf, i)
		local b = Kit.new("NeonCrystals", cf, n(0.9, 1.6))
		local col = NEONS[i % 5 + 1]
		b.add("Block", { 2.2, 11, 2.2 }, { 0, 4.6, 0 }, col, M.Neon, { r = { 6, 20, -5 }, solid = true })
		b.add("Block", { 1.7, 7.5, 1.7 }, { 1.9, 3, 0.6 }, col:Lerp(WHITE, 0.3), M.Neon, { r = { 0, 45, -24 } })
		b.add("Block", { 1.5, 6, 1.5 }, { -1.7, 2.4, -0.8 }, col:Lerp(DARK, 0.2), M.Neon, { r = { 10, 0, 26 } })
		b.add("Block", { 5.6, 1.6, 5 }, { 0, 0.4, 0 }, STONE[3], M.Rock, { r = { 0, 30, 0 } })
		return b
	end)
	scatter(ctx, { count = 12, margin = 5, block = 5, breakable = true }, function(cf)
		local b = Kit.new("DeadTree", cf, n(0.9, 1.5))
		b.bar({ 0, -0.5, 0 }, { 0.6, 7, 0 }, 1.5, WOOD_DARK, M.Wood, { solid = true })
		b.bar({ 0.6, 6.6, 0 }, { 3.6, 11, 1 }, 0.9, WOOD_DARK, M.Wood)
		b.bar({ 0.5, 5.6, 0 }, { -3.2, 9.6, -0.6 }, 0.9, WOOD_DARK, M.Wood)
		b.bar({ 2.4, 9.2, 0.6 }, { 1.4, 12.4, 0 }, 0.5, WOOD_DARK, M.Wood)
		return b
	end)
	scatter(ctx, { count = 14, per = { 1, 2 }, spread = 9, margin = 4, block = 4, breakable = true }, function(cf)
		local b = Kit.new("PricklyPear", cf, n(0.9, 1.4))
		b.add("Ellipsoid", { 3.4, 4.6, 1.4 }, { 0, 2, 0 }, GREEN, M.Grass, { solid = true })
		b.add("Ellipsoid", { 2.8, 3.6, 1.2 }, { 1.7, 4.8, 0.2 }, GREEN, M.Grass, { r = { 0, 25, -24 } })
		b.add("Ellipsoid", { 2.6, 3.4, 1.2 }, { -1.6, 4.6, 0 }, GREEN_DARK, M.Grass, { r = { 0, -20, 26 } })
		b.add("Ball", { 0.9 }, { 2.4, 6.6, 0.2 }, PINK, M.Neon)
		b.add("Ball", { 0.9 }, { -2.4, 6.2, 0 }, PINK, M.Neon)
		return b
	end)
	local arrows = { "VIBES >", "OASIS >", "NO WIFI", "STUNTS >", "CACTI: 9999" }
	scatter(ctx, { count = 9, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("RoadSign", cf)
		b.add("Block", { 0.7, 9, 0.7 }, { 0, 4.5, 0 }, WOOD_DARK, M.Wood, { solid = true })
		local plank = b.add("Block", { 7.4, 2.2, 0.5 }, { 0.6, 7.6, -0.5 }, WOOD, M.WoodPlanks, { r = { 0, 0, 5 } })
		Kit.sign(plank, Enum.NormalId.Front, arrows[(i - 1) % #arrows + 1], WHITE)
		b.add("Block", { 5.4, 1.7, 0.5 }, { -0.5, 5, -0.5 }, NEONS[i % 5 + 1], M.WoodPlanks, { r = { 0, 0, -7 } })
		return b
	end)
	scatter(ctx, { count = 9, per = { 1, 2 }, spread = 7, margin = 4, block = 3, breakable = true }, function(cf, i)
		local b = Kit.new("TyreStack", cf)
		for k = 0, 2 do
			b.add("Cyl", { 4.2, 1.4 }, { (k % 2) * 0.3, 0.7 + k * 1.4, 0 }, if k == 1 then NEONS[i % 5 + 1] else DARK, nil, { solid = true })
		end
		return b
	end)
	scatter(ctx, { count = 9, margin = 6 }, function(cf)
		local b = Kit.new("BrokenFence", cf)
		for k = 0, 2 do
			b.add("Block", { 0.7, 4.4, 0.7 }, { k * 5.4 - 5.4, 2, 0 }, WOOD_DARK, M.Wood, { r = { k * 5 - 4, 0, k * 6 - 7 } })
		end
		b.bar({ -5.6, 3.2, 0 }, { 0.2, 3, 0 }, 0.4, WOOD, M.Wood)
		b.bar({ 0, 2.8, 0 }, { 5.4, 0.3, 0.6 }, 0.4, WOOD, M.Wood)
		return b
	end)
	scatter(ctx, { count = 9, margin = 3 }, function(cf)
		local b = Kit.new("LonghornSkull", cf, n(0.9, 1.4))
		b.add("Block", { 2, 1.8, 2.2 }, { 0, 0.9, 0 }, BONE, M.Sandstone)
		b.add("Wedge", { 1.4, 1.2, 1.8 }, { 0, 0.6, -1.9 }, BONE, M.Sandstone)
		for _, s in { -1, 1 } do
			b.bar({ s * 0.9, 1.4, 0.2 }, { s * 3.2, 2.4, 0 }, 0.5, BONE_DARK)
		end
		return b
	end)
	scatter(ctx, { count = 20, per = { 1, 2 }, spread = 14, margin = 3 }, function(cf)
		local b = Kit.new("Tumbleweed", cf, n(0.8, 1.4))
		b.add("Ball", { 3 }, { 0, 1.4, 0 }, rgb(186, 142, 78), M.Grass)
		b.bar({ -1.5, 0.6, 0.8 }, { 1.4, 2.5, -0.9 }, 0.35, WOOD_DARK)
		return b
	end)
	scatter(ctx, { count = 22, per = { 1, 2 }, spread = 10, margin = 3 }, function(cf)
		local b = Kit.new("Agave", cf, n(0.8, 1.5))
		for k = 0, 4 do
			local a = math.rad(k * 72)
			b.bar({ 0, 0, 0 }, { math.sin(a) * 2, 2.4, math.cos(a) * 2 }, 0.6, if k % 2 == 0 then rgb(110, 178, 150) else rgb(84, 150, 130))
		end
		return b
	end)
	scatter(ctx, { count = 18, per = { 2, 4 }, spread = 5, margin = 2.5 }, function(cf, i)
		local b = Kit.new("BarrelCactus", cf, n(0.7, 1.4))
		b.add("Ellipsoid", { 2.6, 2.8, 2.6 }, { 0, 1.1, 0 }, if i % 2 == 0 then GREEN else GREEN_DARK, M.Grass)
		b.add("Ball", { 0.8 }, { 0, 2.5, 0 }, if i % 3 == 0 then rgb(255, 225, 90) else PINK, M.Neon)
		return b
	end)
	-- ground details: low dunes, dry grass, pebbles
	scatter(ctx, { count = 80, margin = 20 }, function(cf, i)
		local b = Kit.new("Dune", cf)
		b.add("Ellipsoid", { n(24, 44), n(2, 4), n(14, 22) }, { 0, 0, 0 }, if i % 2 == 0 then SAND_LIGHT else SAND:Lerp(SAND_DARK, 0.45), M.Sand)
		return b
	end)
	scatter(ctx, { count = 34, per = { 2, 4 }, spread = 9, margin = 2 }, function(cf)
		local b = Kit.new("DryGrass", cf, n(0.8, 1.4))
		b.add("Wedge", { 0.25, 2.4, 1.4 }, { 0, 1.2, 0 }, rgb(196, 168, 82), M.Grass, { r = { 8, 0, 6 } })
		b.add("Wedge", { 0.25, 1.9, 1.3 }, { 0.5, 0.9, 0.3 }, rgb(172, 158, 70), M.Grass, { r = { -4, 80, -8 } })
		return b
	end)
	scatter(ctx, { count = 28, per = { 2, 4 }, spread = 6, margin = 2 }, function(cf, i)
		local b = Kit.new("Pebble", cf, n(0.6, 1.6))
		b.add("Block", { 1.8, 1.1, 1.4 }, { 0, 0.3, 0 }, STONE[i % 4 + 1], M.Rock, { r = { 12, 20, 9 } })
		return b
	end)
end

return NeonDesertDecor
