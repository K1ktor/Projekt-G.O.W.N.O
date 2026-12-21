--!nonstrict
-- Lava Rift decorations: landmarks at fixed spots + clustered props on the empty ground.
local Kit = require(script.Parent.LavaCloudKit)

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local rot = function(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local NEON = Enum.Material.Neon
local BASALT = Enum.Material.Basalt
local METAL = Enum.Material.Metal
local WOOD = Enum.Material.Wood
local LAVA_MAT = Enum.Material.CrackedLava

local STONE = rgb(82, 66, 64)
local STONE_L = rgb(112, 90, 84)
local STONE_D = rgb(44, 36, 40)
local OBSIDIAN = rgb(38, 28, 56)
local LAVA = rgb(255, 100, 20)
local HOT = rgb(255, 190, 50)
local BONE = rgb(235, 220, 190)
local BONE_D = rgb(200, 180, 145)
local CHAR = rgb(52, 40, 38)
local IRON = rgb(74, 74, 86)
local PURPLE = rgb(190, 80, 255)
local PINK = rgb(255, 70, 130)

local SOLID = { mat = BASALT, solid = true, shadow = true }
local ROCK = { mat = BASALT }
local GLOW = { mat = NEON }

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
-- Skeleton of a huge dragon, half sunk in the ground; you can run through the rib cage. Spine along X.
local function dragonFossil(cf: CFrame)
	local b = Kit.model("DragonFossil", cf)
	local bone = { solid = true, shadow = true }
	-- spine: rises over the ribs, tail curls down on +X
	local spine = {}
	for i = 0, 11 do
		local x = -18 + i * 5
		local y = 19 * math.max(0.06, math.cos(math.clamp((i - 3) / 9, -0.6, 1) * math.pi / 2))
		table.insert(spine, v3(x, y, math.max(0, i - 7) ^ 1.5 * 1.6))
	end
	for i = 1, #spine - 1 do
		b:bar(spine[i], spine[i + 1], 2.6 - i * 0.14, BONE, bone)
		if i < 9 then
			b:wedge(v3(0.9, 3.4 - i * 0.2, 2.4), cfn(spine[i] + v3(0, 2.6, 0)) * rot(0, 90, 0), BONE_D)
		end
	end
	-- ribs: 3-piece arches on both sides
	for i = 1, 6 do
		local top = spine[i]
		local w = 11 - math.abs(i - 3) * 1.4
		for _, s in { -1, 1 } do
			local p1 = top + v3(0, -1.5, s * w * 0.75)
			local p2 = v3(top.X, top.Y * 0.45, s * w)
			local p3 = v3(top.X - 0.5, -0.5, s * w * 0.7)
			b:bar(top, p1, 1.4, BONE)
			b:bar(p1, p2, 1.3, BONE, bone)
			b:bar(p2, p3, 1.1, BONE_D, bone)
		end
	end
	-- neck + skull resting on the ground
	b:bar(spine[1], v3(-25, 12, 0), 2.6, BONE, bone)
	b:bar(v3(-25, 12, 0), v3(-29, 6, 0), 2.4, BONE, bone)
	local h = cfn(-33, 4.5, 0)
	b:box(v3(9, 6.5, 9), h, BONE, bone)
	b:box(v3(9, 3.4, 6), h * cfn(-8, -0.8, 0), BONE, bone)
	b:box(v3(12, 1.4, 5.4), h * cfn(-6.5, -4.2, 0) * rot(0, 0, 6), BONE_D)
	for _, s in { -1, 1 } do
		b:ball(2.8, v3(-36.4, 5.6, s * 3.4), LAVA, GLOW)
		b:box(v3(1, 1, 0.6), h * cfn(-12.3, 0.2, s * 1.5), CHAR)
		b:bar(v3(-31, 7, s * 3.6), v3(-26, 11, s * 6.5), 1.7, BONE_D)
		b:bar(v3(-26, 11, s * 6.5), v3(-23, 16, s * 6), 1, BONE_D)
		for t = 0, 2 do
			b:wedge(v3(0.8, 1.6, 0.8), h * cfn(-5.5 - t * 2.6, -2.9, s * 2.5) * rot(180, 0, 0), rgb(255, 248, 230))
		end
		-- clawed front leg bones
		b:bar(v3(-14, 13, s * 8), v3(-18, 5, s * 15), 1.6, BONE, bone)
		b:bar(v3(-18, 5, s * 15), v3(-24, 0.6, s * 14), 1.4, BONE_D, bone)
	end
	-- the ember heart still glows inside
	local heart = b:ball(5, v3(-6, 7, 0), LAVA, GLOW)
	b:light(heart, LAVA, 26, 1.4)
	b:particles(heart, HOT, LAVA, 6, 5, 0.6, 2)
	return b
end

-- Magma golem climbing out of a lava pool
local function magmaGolem(cf: CFrame, ctx: any)
	local b = Kit.model("MagmaGolem", cf)
	b:cyl(0.4, 52, cfn(0, 0.15, 4), LAVA, { mat = LAVA_MAT })
	ctx.LavaPool((cf * cfn(0, 0, 4)).Position, 25)
	for i = 0, 11 do -- broken crust around the pool
		local a = i * 30 + (i % 3) * 5
		local r = 27 + (i % 2) * 2
		b:box(v3(9, 3 + i % 3 * 1.2, 5), cfn(0, 1, 4) * rot(0, a, 0) * cfn(0, 0, r) * rot(-14, 0, i % 2 * 8), if i % 2 == 0 then STONE else STONE_D, ROCK)
	end
	-- torso
	b:box(v3(22, 14, 15), cfn(0, 6, 6), STONE_D, SOLID)
	b:box(v3(28, 14, 17), cfn(0, 19, 5) * rot(-8, 0, 0), STONE, SOLID)
	b:box(v3(12, 3, 1), cfn(0, 11, -2.6), LAVA, GLOW)
	b:box(v3(1.4, 11, 0.8), cfn(-4, 19, -4.4) * rot(-8, 0, 28), LAVA, GLOW)
	b:box(v3(1.4, 9, 0.8), cfn(3, 18, -4.3) * rot(-8, 0, -34), HOT, GLOW)
	local core = b:ball(6, v3(0, 19, -2.2), HOT, GLOW)
	b:light(core, LAVA, 34, 1.6)
	-- head
	b:box(v3(12, 10, 11), cfn(0, 31, -1), STONE_L, SOLID)
	b:box(v3(13, 3, 4), cfn(0, 34, -5.4), STONE_D, ROCK)
	b:box(v3(10, 4, 4), cfn(0, 26.6, -4.6), STONE_D, ROCK)
	for _, s in { -1, 1 } do
		b:box(v3(3, 1.6, 0.8), cfn(s * 3, 31.6, -6.6) * rot(0, 0, s * 14), HOT, GLOW)
		b:box(v3(1.6, 1.8, 0.8), cfn(s * 2.6, 28.4, -6.4), LAVA, GLOW)
		-- horns
		b:bar(v3(s * 5, 35, 0), v3(s * 10, 40, 0), 3, STONE_D, ROCK)
		b:bar(v3(s * 10, 40, 0), v3(s * 10.5, 46, -1), 1.8, LAVA, GLOW)
		-- shoulder, arm, fist planted on the ground
		b:box(v3(12, 11, 13), cfn(s * 19, 24, 3) * rot(0, 0, s * -14), STONE_L, SOLID)
		b:box(v3(1, 8, 9), cfn(s * 25.4, 24, 3) * rot(0, 0, s * -14), LAVA, GLOW)
		b:bar(v3(s * 21, 20, 1), v3(s * 25, 9, -10), 8, STONE, SOLID)
		b:bar(v3(s * 20.8, 17, -3), v3(s * 23.4, 9, -13.6), 1.4, LAVA, GLOW)
		b:box(v3(12, 9, 12), cfn(s * 25, 4.5, -15), STONE_D, SOLID)
		for k = -1, 1 do
			b:box(v3(2.8, 3, 3), cfn(s * 25 + k * 3.6, 3.6, -21.5), STONE_L, ROCK)
		end
	end
	-- crystals on the back
	for i, o in { v3(-7, 28, 12), v3(1, 31, 12), v3(8, 27, 12) } do
		b:box(v3(3, 13, 3), cfn(o) * rot(28, 45, (i - 2) * -16), if i == 2 then HOT else LAVA, GLOW)
	end
	b:particles(core, HOT, LAVA, 8, 9, 0.9, 2.2)
	return b
end

-- Obsidian cliff with twin lavafalls into a pool; stairs of basalt columns on the sides
local function lavaFalls(cf: CFrame, ctx: any)
	local b = Kit.model("LavaFalls", cf)
	local cols = {
		{ -27, 8, 14, 12 }, { -18, 8, 25, 13 }, { -7, 10, 37, 14 }, { 6, 10, 33, 13 },
		{ 17, 9, 41, 13 }, { 27, 8, 21, 12 }, { 34, 7, 10, 10 }, { -35, 7, 8, 10 },
	}
	for i, c in cols do
		b:box(v3(c[4], c[3], c[4] + 3), cfn(c[1], c[3] / 2, c[2]) * rot(0, i * 23, 0), if i % 2 == 0 then STONE else STONE_D, SOLID)
		b:box(v3(c[4] * 0.8, 1.2, c[4] * 0.8), cfn(c[1], c[3] + 0.5, c[2]) * rot(0, i * 23 + 30, 0), STONE_L, ROCK)
	end
	for _, f in { { -8, 36, 8 }, { 7, 32, 6 } } do
		b:box(v3(f[3], f[2], 1.6), cfn(f[1], f[2] / 2, -1.6), LAVA, GLOW)
		b:box(v3(f[3] * 0.45, f[2], 1.8), cfn(f[1] + 0.6, f[2] / 2, -1.7), HOT, GLOW)
		b:box(v3(f[3], 1.6, 10), cfn(f[1], f[2], 3), LAVA, GLOW)
	end
	b:cyl(0.4, 34, cfn(0, 0.15, -14), LAVA, { mat = LAVA_MAT })
	ctx.LavaPool((cf * cfn(0, 0, -14)).Position, 16)
	for i = 0, 9 do
		local a = 100 + i * 18 + 20 * (i // 5)
		b:box(v3(6, 2.4 + i % 2, 4), cfn(0, 0.8, -14) * rot(0, a, 0) * cfn(0, 0, 18.5), if i % 2 == 0 then STONE_L else STONE, ROCK)
	end
	local splash = b:cyl(0.5, 12, cfn(0, 0.5, -3), HOT, GLOW)
	b:light(splash, LAVA, 34, 1.4)
	b:particles(splash, HOT, LAVA, 12, 10, 1, 1.4)
	return b
end

-- 40-stud lava lamp: chrome base and cap, glowing blobs in a tinted column
local function giantLavaLamp(blob: Color3, tint: Color3)
	return function(cf: CFrame)
		local b = Kit.model("GiantLavaLamp", cf)
		local metal = { mat = METAL, solid = true, shadow = true }
		b:cyl(2, 20, cfn(0, 1, 0), IRON, metal)
		b:cyl(5, 15, cfn(0, 4.5, 0), rgb(150, 150, 165), metal)
		b:cyl(3, 11, cfn(0, 8.5, 0), IRON, metal)
		b:cyl(24, 12, cfn(0, 22, 0), tint, { alpha = 0.55, solid = true })
		b:cyl(2, 11, cfn(0, 35, 0), IRON, metal)
		b:cyl(4, 8, cfn(0, 38, 0), rgb(150, 150, 165), metal)
		b:ball(3, v3(0, 41, 0), blob, GLOW)
		local main = b:ball(7.5, v3(0.6, 14.5, 0.3), blob, GLOW)
		b:ball(5, v3(-1.6, 21, 0.8), blob, GLOW)
		b:ball(3.4, v3(1.8, 25.5, -1), blob, GLOW)
		b:ball(5.6, v3(0, 31, 0), blob, GLOW)
		b:ball(2, v3(-2.4, 27.5, -1.4), blob, GLOW)
		b:light(main, blob, 30, 1.3)
		return b
	end
end

-- Giant's forge: anvil with a glowing blade on it, hammer leaning, quench trough and coal pile
local function giantForge(cf: CFrame)
	local b = Kit.model("GiantForge", cf)
	local iron = { mat = METAL, solid = true, shadow = true }
	b:box(v3(34, 1.2, 26), cfn(0, 0.6, 0), STONE_D, SOLID)
	b:box(v3(14, 3, 9), cfn(0, 2.7, 0), IRON, iron)
	b:box(v3(8, 5, 6), cfn(0, 6.7, 0), IRON, iron)
	b:box(v3(20, 4.6, 9), cfn(0, 11.5, 0), rgb(96, 96, 110), iron)
	b:wedge(v3(7, 4, 8), cfn(-14, 11.8, 0) * rot(180, 90, 0), rgb(96, 96, 110), iron)
	-- blade
	local blade = b:box(v3(26, 0.8, 3.4), cfn(3, 14.3, 0) * rot(0, 10, 0), LAVA, GLOW)
	b:box(v3(24, 0.9, 1.2), cfn(3, 14.4, 0) * rot(0, 10, 0), HOT, GLOW)
	b:light(blade, LAVA, 26, 1.4)
	b:particles(blade, HOT, LAVA, 8, 8, 0.5, 1.2)
	-- hammer
	b:bar(v3(12, 1, 9), v3(8, 25, 5.4), 2, rgb(125, 82, 52), { mat = WOOD, solid = true, shadow = true })
	b:box(v3(13, 7, 7), cfn(8, 25, 5.4) * rot(8, 12, -10), IRON, iron)
	b:box(v3(1, 7.4, 7.4), cfn(3, 25.9, 6.4) * rot(8, 12, -10), LAVA, GLOW)
	b:box(v3(1, 7.4, 7.4), cfn(13, 24.1, 4.4) * rot(8, 12, -10), LAVA, GLOW)
	-- coal pile + trough
	for i = 0, 5 do
		b:ball(4 + i % 3, v3(-12 + i % 3 * 3.4, 2.4 + i // 3 * 1.6, 9 - i // 3 * 2), if i % 2 == 0 then CHAR else LAVA, if i % 2 == 0 then ROCK else GLOW)
	end
	b:box(v3(9, 4, 5), cfn(-11, 3, -9), rgb(95, 62, 42), { mat = WOOD, solid = true })
	b:box(v3(7.6, 0.4, 3.8), cfn(-11, 5.1, -9), rgb(90, 190, 230), GLOW)
	return b
end

-- Obsidian ring portal with a swirling core (scenery only)
local function riftPortal(cf: CFrame)
	local b = Kit.model("RiftPortal", cf)
	b:cyl(1.6, 26, cfn(0, 0.8, 0), STONE_D, SOLID)
	b:cyl(1, 21, cfn(0, 2, 0), STONE, SOLID)
	local R = 13
	for i = 0, 13 do
		local a = i / 14 * math.pi * 2
		local c = cfn(math.cos(a) * R, 17 + math.sin(a) * R, 0) * CFrame.Angles(0, 0, a)
		b:box(v3(4.4 + i % 2 * 1.4, 6.4, 5), c, if i % 2 == 0 then OBSIDIAN else STONE_D, SOLID)
		if i % 2 == 0 then
			b:box(v3(1, 2.6, 5.4), c, PURPLE, GLOW)
		end
	end
	local disc = b:cyl(0.5, 23, cfn(0, 17, 0) * rot(90, 0, 0), rgb(120, 30, 170), GLOW)
	b:cyl(0.8, 16, cfn(0.8, 17.4, 0) * rot(90, 0, 0), PURPLE, GLOW)
	b:cyl(1.1, 9, cfn(-0.6, 16.6, 0) * rot(90, 0, 0), PINK, GLOW)
	b:cyl(1.4, 4, cfn(0, 17, 0) * rot(90, 0, 0), HOT, GLOW)
	b:light(disc, PURPLE, 32, 1.5)
	b:particles(disc, PURPLE, PINK, 8, 6, 0.8, 2)
	for _, s in { -1, 1 } do
		b:box(v3(4, 9, 4), cfn(s * 16, 4.5, -5) * rot(0, 45, s * 6), OBSIDIAN, SOLID)
		b:box(v3(1.6, 1.6, 1.6), cfn(s * 16.5, 11.5, -5) * rot(45, 0, 45), PURPLE, GLOW)
	end
	return b
end

-- Campfire for giants with marshmallows on sticks
local function marshmallowFire(cf: CFrame)
	local b = Kit.model("MarshmallowFire", cf)
	b:cyl(0.6, 24, cfn(0, 0.3, 0), CHAR, ROCK)
	for i = 0, 8 do
		b:ball(4.4, v3(math.cos(i * 0.698) * 11, 1, math.sin(i * 0.698) * 11), if i % 2 == 0 then STONE_L else STONE, SOLID)
	end
	for i = 0, 3 do
		b:cyl(17, 2.8, cfn(0, 3.6, 0) * rot(0, i * 45, 0) * rot(66, 0, 0), rgb(110, 72, 46), { mat = WOOD, solid = true })
	end
	local flame = b:box(v3(7, 11, 7), cfn(0, 9, 0) * rot(0, 20, 4), LAVA, GLOW)
	b:box(v3(4.6, 13, 4.6), cfn(0.4, 11, 0) * rot(5, 60, -4), HOT, GLOW)
	b:box(v3(2.4, 9, 2.4), cfn(-2.4, 11, 1.6) * rot(-8, 30, 12), rgb(255, 235, 140), GLOW)
	b:light(flame, LAVA, 36, 1.6)
	b:particles(flame, HOT, LAVA, 14, 13, 1.2, 1.8)
	for i, a in { 20, 140, 255 } do
		local s = cfn() * rot(0, a, 0)
		local from, to = (s * cfn(0, 0.5, 17)).Position, (s * cfn(0, 14, 5)).Position
		b:bar(from, to, 0.8, rgb(150, 105, 65), { mat = WOOD })
		local dir = (to - from).Unit
		local c = CFrame.lookAt(to - dir * 1.5, to) * rot(90, 0, 0)
		b:cyl(4.6, 4, c, rgb(255, 250, 240), { shadow = true })
		b:cyl(1.4, 4.1, c * cfn(0, if i == 2 then 1.7 else -1.7, 0), rgb(205, 140, 80))
	end
	return b
end

-- Dragon nest with three patterned eggs
local function dragonNest(cf: CFrame)
	local b = Kit.model("DragonNest", cf)
	for i = 0, 11 do
		b:box(v3(8, 2.4, 2.6), cfn(0, 1.4 + i % 2 * 1.3, 0) * rot(0, i * 30, 0) * cfn(0, 0, 9.4) * rot(i % 3 * 7 - 7, 8, i % 2 * 12 - 6), if i % 3 == 0 then CHAR else rgb(98, 66, 48), { mat = WOOD, solid = i % 2 == 0 })
	end
	b:cyl(1.4, 17, cfn(0, 0.8, 0), CHAR, ROCK)
	b:cyl(0.4, 12, cfn(0, 1.6, 0), LAVA, GLOW)
	for i, e in { { -3.4, 1.4, rgb(220, 50, 60) }, { 3.6, 0.6, OBSIDIAN }, { 0, -3.6, rgb(250, 160, 40) } } do
		local h = 8.5 - i * 0.6
		b:egg(v3(5.6, h, 5.6), cfn(e[1], 1.4 + h / 2, e[2]) * rot(6, 0, (i - 2) * 9), e[3], { solid = true, shadow = true })
		b:egg(v3(5.9, 1, 5.9), cfn(e[1], 1.6 + h * 0.45, e[2]) * rot(6, 0, (i - 2) * 9), if i == 2 then PURPLE else HOT, GLOW)
	end
	return b
end

-- Boulder hovering over the ground, chained down
local function chainedRock(cf: CFrame)
	local b = Kit.model("ChainedRock", cf)
	b:box(v3(17, 10, 15), cfn(0, 34, 0) * rot(8, 20, -6), STONE, { mat = BASALT, shadow = true })
	b:box(v3(12, 11, 12), cfn(1, 28, 0) * rot(-10, 50, 12), STONE_D, ROCK)
	b:box(v3(11, 6, 10), cfn(-2, 40, 1) * rot(4, 70, 8), STONE_L, ROCK)
	local g = b:box(v3(6, 6, 6), cfn(0.5, 22.5, 0) * rot(45, 0, 45), LAVA, GLOW)
	b:box(v3(17.6, 1.2, 9), cfn(0, 33, 0) * rot(8, 20, 14), LAVA, GLOW)
	b:light(g, LAVA, 28, 1.1)
	for i = 0, 2 do
		local r = rot(0, i * 120 + 20, 0)
		local base, top = (r * cfn(0, 1.4, 11)).Position, (r * cfn(0, 28, 5)).Position
		b:box(v3(4, 2.8, 4), cfn(base) * r, IRON, { mat = METAL, solid = true })
		for k = 0, 5 do -- alternating links
			local p, q = base:Lerp(top, k / 6), base:Lerp(top, (k + 0.86) / 6)
			b:bar(p, q, if k % 2 == 0 then 1.5 else 0.5, rgb(100, 98, 112), { mat = METAL }, if k % 2 == 0 then 0.5 else 1.5)
		end
	end
	return b
end

local LANDMARKS = {
	{ x = -112, z = -170, r = 42, build = dragonFossil },
	{ x = 118, z = -172, r = 38, build = magmaGolem },
	{ x = -112, z = 178, r = 40, build = lavaFalls },
	{ x = 318, z = -72, r = 13, build = giantLavaLamp(rgb(255, 110, 30), rgb(255, 60, 120)) },
	{ x = -335, z = 165, r = 13, build = giantLavaLamp(rgb(120, 255, 90), rgb(90, 60, 220)) },
	{ x = -312, z = -88, r = 22, build = giantForge },
	{ x = -318, z = 82, r = 20, build = riftPortal },
	{ x = -122, z = 82, r = 19, build = marshmallowFire },
	{ x = 108, z = -76, r = 14, build = dragonNest },
	{ x = -36, z = -72, r = 16, build = chainedRock },
	{ x = 168, z = 72, r = 16, build = chainedRock },
	{ x = 330, z = 88, r = 16, build = chainedRock },
	{ x = 316, z = -190, r = 20, build = riftPortal, face = { 230, -60 } },
}

----------------------------------------------------------------------
-- Scattered props (few parts each)
----------------------------------------------------------------------
local function basaltColumns(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("BasaltColumns", cf, s)
	for i, o in { { 0, 0 }, { 3.6, 0.6 }, { 1.4, 3.5 }, { -2.6, 2.6 }, { -3.2, -1.6 }, { 1.2, -3.4 } } do
		local h = if i == 1 then 13 else rng:NextNumber(3, 10)
		b:cyl(h, 3.9, cfn(o[1], h / 2, o[2]), if i % 2 == 0 then STONE else STONE_L, SOLID)
		if i <= 2 then
			b:cyl(0.3, 2.6, cfn(o[1], h + 0.1, o[2]), LAVA, GLOW)
		end
	end
	return b
end

local function emberTree(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("EmberTree", cf, s)
	local leaf = if rng:NextNumber() < 0.65 then rgb(255, 120, 35) else rgb(225, 50, 45)
	b:bar(v3(0, 0, 0), v3(0.8, 7, 0), 1.7, CHAR, { mat = WOOD, solid = true })
	b:bar(v3(0.8, 6.6, 0), v3(-2.6, 11, 1), 1.1, CHAR, { mat = WOOD })
	b:bar(v3(0.8, 6.6, 0), v3(3.6, 10.6, -1), 1.1, CHAR, { mat = WOOD })
	b:ball(5.6, v3(-2.8, 12.4, 1), leaf, { shadow = true })
	b:ball(6.4, v3(3.4, 12, -1), leaf:Lerp(HOT, 0.3), { shadow = true })
	b:ball(4.4, v3(0.4, 15, 0.4), leaf:Lerp(HOT, 0.6))
	return b
end

local function fireCrystals(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("FireCrystals", cf, s)
	local c = ({ LAVA, HOT, PINK, PURPLE })[rng:NextInteger(1, 4)]
	b:box(v3(5, 1.4, 5), cfn(0, 0.5, 0) * rot(0, 20, 0), STONE_D, { mat = BASALT, solid = true })
	b:box(v3(1.9, 8, 1.9), cfn(0, 4.4, 0) * rot(4, 45, 3), c, GLOW)
	b:box(v3(1.4, 5.4, 1.4), cfn(1.5, 3.2, 0.6) * rot(0, 30, -22), c:Lerp(rgb(255, 255, 255), 0.25), GLOW)
	b:box(v3(1.4, 4.6, 1.4), cfn(-1.4, 2.8, -0.5) * rot(14, 10, 24), c:Lerp(rgb(40, 0, 20), 0.2), GLOW)
	return b
end

local function brazier(cf: CFrame, s: number)
	local b = Kit.model("Brazier", cf, s)
	b:cyl(1, 4, cfn(0, 0.5, 0), STONE_D, { mat = BASALT, solid = true })
	b:cyl(5, 1.4, cfn(0, 3.4, 0), IRON, { mat = METAL, solid = true })
	b:cyl(1.6, 4.4, cfn(0, 6.6, 0), IRON, { mat = METAL, solid = true })
	b:box(v3(2.2, 3.2, 2.2), cfn(0, 8.6, 0) * rot(0, 45, 6), LAVA, GLOW)
	b:box(v3(1.3, 3, 1.3), cfn(0.2, 9.6, 0) * rot(8, 10, -6), HOT, GLOW)
	return b
end

local function vent(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("SteamVent", cf, s)
	b:cyl(1.6, 9, cfn(0, 0.8, 0), STONE_D, { mat = BASALT, solid = true })
	b:cyl(2.6, 6, cfn(0, 1.8, 0), STONE, { mat = BASALT, solid = true })
	local top = b:cyl(0.3, 3.6, cfn(0, 3.2, 0), LAVA, GLOW)
	if rng:NextNumber() < 0.6 then
		b:particles(top, rgb(255, 170, 90), rgb(120, 100, 100), 5, 12, 2.2, 2)
	end
	return b
end

local function mineCart(cf: CFrame, s: number)
	local b = Kit.model("OreCart", cf, s)
	for _, x in { -1.8, 1.8 } do
		b:box(v3(0.5, 0.4, 20), cfn(x, 0.6, 0), IRON, { mat = METAL })
	end
	for z = -8, 8, 4 do
		b:box(v3(6, 0.4, 1.2), cfn(0, 0.3, z), rgb(105, 70, 48), { mat = WOOD })
	end
	b:box(v3(5, 3.4, 7), cfn(0, 3.4, 1), rgb(120, 78, 60), { mat = METAL, solid = true, shadow = true })
	b:box(v3(5.4, 0.6, 7.4), cfn(0, 5.2, 1), IRON, { mat = METAL })
	b:cyl(5.6, 1.8, cfn(0, 1.4, -1) * rot(0, 0, 90), STONE_D)
	b:cyl(5.6, 1.8, cfn(0, 1.4, 3) * rot(0, 0, 90), STONE_D)
	b:ball(3.2, v3(-0.6, 5.6, -0.4), LAVA, GLOW)
	b:ball(3, v3(0.7, 5.6, 2.4), STONE_L, ROCK)
	return b
end

local function bonePile(cf: CFrame, s: number)
	local b = Kit.model("OldBones", cf, s)
	for i, y in { 0.5, 0.5, 1.1 } do
		b:cyl(5.6, 0.7, cfn(0, y, 0) * rot(0, i * 58, 0) * rot(90, 0, 0), BONE)
	end
	b:bar(v3(2.8, 0, 2), v3(3.4, 4, 2), 0.7, BONE_D)
	b:bar(v3(3.4, 4, 2), v3(1.6, 6.2, 2), 0.6, BONE_D)
	return b
end

local function fireFlowers(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("FireFlowers", cf, s)
	local c = if rng:NextNumber() < 0.5 then HOT else PINK
	for i, o in { { 0, 0, 3 }, { 1.8, 0.8, 2.2 }, { -1.2, 1.6, 2.5 } } do
		b:cyl(o[3], 0.3, cfn(o[1], o[3] / 2, o[2]), rgb(120, 60, 50))
		b:ball(if i == 1 then 1.5 else 1.1, v3(o[1], o[3], o[2]), c, GLOW)
	end
	return b
end

local function rubble(cf: CFrame, s: number)
	local b = Kit.model("Rubble", cf, s)
	b:box(v3(3, 2, 2.6), cfn(0, 0.8, 0) * rot(10, 20, 14), STONE_L, ROCK)
	b:box(v3(1.8, 1.4, 1.8), cfn(2.4, 0.5, 0.8) * rot(0, 50, 20), STONE, ROCK)
	b:box(v3(1.2, 1, 1.2), cfn(-1.6, 0.4, 1.8) * rot(25, 10, 0), STONE_L, ROCK)
	return b
end

local patchLayer = 0
local function groundPatch(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("AshPatch", cf, s)
	patchLayer = (patchLayer + 1) % 9 -- every patch at its own height: overlapping ones never z-fight
	local c = ({ rgb(76, 60, 56), rgb(38, 31, 34), rgb(96, 62, 50) })[rng:NextInteger(1, 3)]
	b:cyl(0.1, 18, cfn(0, (0.02 + patchLayer * 0.012) / s, 0), c, ROCK)
	b:cyl(0.1, 11, cfn(9, (0.026 + patchLayer * 0.012) / s, 5), c, ROCK)
	return b
end

local SCATTER = {
	{ count = 5, radius = 11, build = mineCart, scale = { 1, 1.15 } },
	{ count = 26, radius = 5.6, build = basaltColumns, scale = { 0.9, 1.7 }, gap = 3 },
	{ count = 30, radius = 4.5, build = emberTree, scale = { 0.9, 1.5 }, breakable = true, gap = 2 },
	{ count = 8, radius = 4.6, build = vent, scale = { 1, 1.5 }, gap = 3 },
	{ count = 30, radius = 3, build = fireCrystals, scale = { 0.8, 1.6 }, breakable = true },
	{ count = 12, radius = 2.4, build = brazier, breakable = true },
	{ count = 12, radius = 3.6, build = bonePile, scale = { 0.9, 1.4 } },
	{ count = 40, radius = 2.2, build = fireFlowers, scale = { 0.8, 1.3 } },
	{ count = 40, radius = 2.6, build = rubble, scale = { 0.7, 1.7 } },
	{ count = 40, radius = 15, build = groundPatch, scale = { 0.6, 1.2 }, ghost = true, gap = -12 },
}

local LavaRiftDecor = {}

function LavaRiftDecor.Reserve(ctx: any)
	Kit.reserve(ctx, LANDMARKS)
end

function LavaRiftDecor.Build(ctx: any)
	Kit.buildLandmarks(ctx, LANDMARKS)
	Kit.scatter(ctx, Random.new(3535), SCATTER, 26)
end

return LavaRiftDecor
