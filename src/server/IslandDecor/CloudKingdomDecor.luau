--!nonstrict
-- Cloud Kingdom decorations: landmarks at fixed spots + clustered props on the empty ground.
-- The island top is almost white, so props use pastel colours + gold to stand out from it.
local Kit = require(script.Parent.LavaCloudKit)
local Plan = require(game:GetService("ReplicatedStorage").Shared.CloudClimbPlan)

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local rot = function(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local NEON = Enum.Material.Neon
local MARBLE = Enum.Material.Marble
local FOIL = Enum.Material.Foil
local WOOD = Enum.Material.Wood
local FABRIC = Enum.Material.Fabric

local WHITE = rgb(255, 255, 255)
local CREAM = rgb(255, 246, 228)
local GOLD = rgb(255, 200, 60)
local GOLD_L = rgb(255, 230, 140)
local PINK = rgb(255, 170, 210)
local LILAC = rgb(200, 170, 255)
local SKY = rgb(150, 210, 255)
local MINT = rgb(160, 240, 205)
local PEACH = rgb(255, 200, 160)
local LEAF = rgb(95, 200, 110)
local HULL = rgb(150, 100, 70)
local PASTELS = { PINK, LILAC, SKY, MINT, PEACH }

local GOLD_SOLID = { mat = FOIL, solid = true, shadow = true }
local GOLD_SOFT = { mat = FOIL }
local MARBLE_SOLID = { mat = MARBLE, solid = true, shadow = true }
local SOFT = { shadow = true }
local GLOW = { mat = NEON }

local function pastel(rng: Random): Color3
	return PASTELS[rng:NextInteger(1, #PASTELS)]
end

----------------------------------------------------------------------
-- Landmarks
----------------------------------------------------------------------
-- Sailing ship floating on a bank of clouds. Bow on -X.
local function skyGalleon(cf: CFrame)
	local b = Kit.model("SkyGalleon", cf)
	local wood = { mat = WOOD, solid = true, shadow = true }
	for i, o in { { -24, 13, -7 }, { -12, 17, 7 }, { 2, 18, -7 }, { 14, 17, 8 }, { 26, 14, -5 }, { -2, 14, 9 }, { -32, 10, 3 } } do
		b:ball(o[2], v3(o[1], o[2] * 0.22, o[3]), if i % 3 == 0 then rgb(225, 235, 255) elseif i % 3 == 1 then rgb(255, 235, 246) else WHITE, SOFT)
	end
	-- hull: three planks widening upwards, wedge bow, raised stern
	for i, w in { 9, 13, 16 } do
		b:box(v3(40, 4, w), cfn(2, 6 + i * 4, 0), if i == 3 then rgb(175, 120, 82) else HULL, wood)
		b:wedge(v3(w, 4, 9), cfn(-22.5, 6 + i * 4, 0) * rot(0, 90, 180) , if i == 3 then rgb(175, 120, 82) else HULL, wood)
	end
	b:box(v3(50, 0.9, 16.8), cfn(-1.6, 20.2, 0), GOLD, GOLD_SOFT)
	b:box(v3(12, 8, 16), cfn(17, 24.5, 0), HULL, wood)
	b:box(v3(13, 1, 17), cfn(17, 29, 0), GOLD, GOLD_SOFT)
	for _, z in { -5, 0, 5 } do
		b:box(v3(0.6, 3.6, 3), cfn(23.2, 24.5, z), GOLD_L, GLOW)
	end
	for _, s in { -1, 1 } do
		b:box(v3(36, 1, 0.8), cfn(-7, 23, s * 7.6), GOLD, GOLD_SOFT)
		for x = -24, 8, 8 do
			b:box(v3(0.8, 2.6, 0.8), cfn(x, 21.8, s * 7.6), CREAM)
		end
		for _, x in { -12, -2, 8 } do
			b:cyl(0.6, 3, cfn(x, 17.4, s * 8.1) * rot(90, 0, 0), SKY, GLOW)
		end
	end
	b:bar(v3(-24, 20, 0), v3(-39, 27, 0), 1.4, GOLD, GOLD_SOFT)
	b:ball(3, v3(-39.5, 27.4, 0), GOLD_L, GLOW)
	-- masts + billowing sails (3 slats each)
	for i, m in { { -9, 34, PINK }, { 6, 42, LILAC } } do
		b:cyl(m[2], 1.6, cfn(m[1], 20 + m[2] / 2, 0), rgb(130, 88, 60), { mat = WOOD, solid = true })
		local top = 20 + m[2]
		for k, w in { 15, 20, 24 } do
			b:box(v3(0.7, m[2] * 0.24, w), cfn(m[1] - 2.6 + math.abs(k - 2) * 1.1, top - 4 - (k - 1) * m[2] * 0.235, 0) * rot(0, 0, (2 - k) * -14), if k == 2 then WHITE else m[3], { mat = FABRIC, shadow = true })
		end
		b:box(v3(6, 2.4, 0.4), cfn(m[1] + 3, top + 0.4, 0), if i == 1 then SKY else GOLD, { mat = FABRIC })
	end
	return b
end

-- Crescent moon with a hanging swing and stars
local function moonSwing(cf: CFrame)
	local b = Kit.model("MoonSwing", cf)
	b:cyl(1.6, 26, cfn(0, 0.8, 0), LILAC, MARBLE_SOLID)
	b:cyl(0.6, 22, cfn(0, 1.9, 0), GOLD_L, GLOW)
	local R = 16
	for i = 0, 14 do -- crescent: opens towards +X, thick in the middle
		local t = i / 14
		local a = math.rad(48 + t * 264)
		local thick = 1.4 + 6.4 * math.sin(t * math.pi)
		local r = R - thick / 2
		b:box(v3(thick, R * 0.34, 2 + thick * 0.35), cfn(math.cos(a) * r, 18 + math.sin(a) * r, 0) * CFrame.Angles(0, 0, a), if i % 2 == 0 then rgb(255, 236, 160) else rgb(255, 226, 130), { solid = true, shadow = true })
	end
	for _, z in { -2.4, 2.4 } do
		b:bar(v3(4, 32, z * 0.4), v3(4, 10, z), 0.35, GOLD, GOLD_SOFT)
	end
	b:box(v3(3.4, 0.8, 6.4), cfn(4, 9.8, 0), PINK, { solid = true, shadow = true })
	for i, s in { { 14, 30, 2.6 }, { 9, 22, 1.7 }, { 15, 17, 2.1 } } do
		b:bar(v3(s[1], s[2], 0), v3(s[1], 34, 0), 0.15, GOLD_L)
		b:star(s[3], cfn(s[1], s[2], 0), if i == 2 then SKY else GOLD, GLOW)
	end
	b:light(b:ball(2.4, v3(-6, 20, -4.5), GOLD_L, GLOW), GOLD_L, 26, 1)
	return b
end

-- Beanstalk spiralling up to its own little cloud
local function beanstalk(cf: CFrame)
	local b = Kit.model("Beanstalk", cf)
	b:ball(15, v3(0, 0, 0), rgb(200, 160, 130), { mat = Enum.Material.Grass, solid = true })
	local function at(t: number, off: number): Vector3
		local a = t * math.pi * 5 + off
		local r = 5.5 - t * 3
		return v3(math.cos(a) * r, t * 92, math.sin(a) * r)
	end
	for i = 0, 17 do
		b:bar(at(i / 18, 0), at((i + 1.12) / 18, 0), 3.8 - i * 0.12, if i % 2 == 0 then LEAF else rgb(75, 175, 95), { solid = i < 4, shadow = true })
		if i % 2 == 0 and i < 17 then
			b:bar(at(i / 18, math.pi), at((i + 2.1) / 18, math.pi), 2, rgb(140, 220, 120))
		end
	end
	for i = 1, 11 do
		local p = at(i / 12, 0.4)
		local out = cfn(p) * CFrame.Angles(0, i * 2.1, 0) * rot(18, 0, 0)
		b:box(v3(5, 0.5, 7), out * cfn(0, 0, -5), if i % 2 == 0 then rgb(130, 225, 120) else LEAF)
		b:box(v3(3, 0.5, 3), out * cfn(0, 0, -8.4) * rot(0, 45, 0), rgb(150, 235, 130))
	end
	for i, o in { { 0, 96, 0, 20 }, { 11, 94, 4, 14 }, { -10, 95, 5, 15 }, { 2, 94, -10, 14 } } do
		b:ball(o[4], v3(o[1], o[2], o[3]), if i % 2 == 0 then rgb(255, 235, 246) else WHITE)
	end
	b:box(v3(6, 7, 6), cfn(0, 108, 0), CREAM)
	b:wedge(v3(8, 5, 4), cfn(0, 114, -2), PINK)
	b:wedge(v3(8, 5, 4), cfn(0, 114, 2) * rot(0, 180, 0), PINK)
	return b
end

-- Concert harp for a giant
local function goldenHarp(cf: CFrame)
	local b = Kit.model("GoldenHarp", cf)
	b:cyl(2, 22, cfn(0, 1, 0), CREAM, MARBLE_SOLID)
	b:box(v3(18, 3, 7), cfn(0, 3.4, 0), GOLD, GOLD_SOLID)
	b:bar(v3(8, 4, 0), v3(8, 34, 0), 2.6, GOLD, GOLD_SOLID)
	b:bar(v3(-7, 4, 0), v3(-11, 26, 0), 3.4, GOLD, GOLD_SOLID)
	local neck = { v3(8, 34, 0), v3(3, 35, 0), v3(-2, 31, 0), v3(-7, 28.5, 0), v3(-12, 29, 0) }
	for i = 1, #neck - 1 do
		b:bar(neck[i], neck[i + 1], 2.6, GOLD, GOLD_SOFT)
	end
	b:ball(4.6, v3(8, 36.4, 0), GOLD, GOLD_SOFT)
	b:ball(3.4, v3(-13, 28, 0), GOLD_L, GOLD_SOFT)
	for i = 0, 7 do
		local x = 5.6 - i * 1.7
		local topY = if i < 3 then 34 - i * 1.4 else 31 - (i - 3) * 0.7
		b:bar(v3(x, topY, 0), v3(x, 5, 0), 0.3, if i % 2 == 0 then WHITE else SKY, GLOW)
	end
	for _, s in { -1, 1 } do -- small wing on each side of the column
		for k = 0, 2 do
			b:box(v3(0.6, 8 - k * 1.6, 2.2), cfn(9.8 + k * 0.4, 22 - k * 1.8, s * (1.8 + k * 1.7)) * rot(s * (18 + k * 14), 0, 0), CREAM)
		end
	end
	return b
end

-- Hot-air balloon tied to the ground
local function hotAirBalloon(colA: Color3, colB: Color3, height: number)
	return function(cf: CFrame)
		local b = Kit.model("HotAirBalloon", cf)
		local y = height
		b:ball(26, v3(0, y + 24, 0), colA, SOFT)
		b:cyl(3.6, 26.4, cfn(0, y + 24, 0), colB)
		b:cyl(2.4, 23.4, cfn(0, y + 30.4, 0), CREAM)
		b:cyl(2.4, 23.4, cfn(0, y + 17.6, 0), CREAM)
		b:cyl(4, 14, cfn(0, y + 11.4, 0), colB)
		b:cyl(1, 5, cfn(0, y + 37, 0), GOLD, GOLD_SOFT)
		b:box(v3(7, 5, 7), cfn(0, y + 0.5, 0), rgb(190, 135, 90), { mat = WOOD, shadow = true })
		b:box(v3(7.8, 1, 7.8), cfn(0, y + 3.2, 0), GOLD, GOLD_SOFT)
		b:ball(2, v3(0, y + 6, 0), rgb(255, 170, 60), GLOW)
		for _, x in { -3, 3 } do
			for _, z in { -3, 3 } do
				b:bar(v3(x, y + 3, z), v3(x * 1.5, y + 10.5, z * 1.5), 0.3, CREAM)
			end
		end
		for i = 0, 2 do
			local r = rot(0, i * 120, 0)
			b:bar((r * cfn(0, 0.8, 9)).Position, (r * cfn(0, y - 1.6, 3)).Position, 0.35, GOLD_L)
			b:box(v3(1.8, 2, 1.8), r * cfn(0, 1, 9), GOLD, GOLD_SOFT)
		end
		return b
	end
end

-- Friendly whale swimming through the sky; nothing of it touches the ground
local function skyWhale(cf: CFrame)
	local b = Kit.model("SkyWhale", cf * cfn(0, 58, 0))
	local blue, belly = rgb(110, 170, 245), rgb(235, 245, 255)
	b:egg(v3(48, 21, 23), cfn(0, 0, 0), blue, SOFT)
	b:egg(v3(42, 15, 20), cfn(-2, -4.4, 0), belly)
	b:egg(v3(24, 10, 11), cfn(23, 3, 0) * rot(0, 0, 22), blue)
	for _, s in { -1, 1 } do
		b:egg(v3(9, 2.4, 15), cfn(33, 9, s * 6) * rot(0, s * -28, 16), blue)
		b:egg(v3(9, 2, 17), cfn(-6, -6, s * 14) * rot(s * 24, s * 22, 0), rgb(90, 150, 230))
		b:ball(2.6, v3(-17, 0.6, s * 8.6), rgb(35, 40, 70))
		b:ball(0.9, v3(-17.9, 1.3, s * 9.6), WHITE, GLOW)
		b:ball(2.6, v3(-17.6, -2.8, s * 8), PINK)
	end
	for i, o in { { -6, 9.6, 3 }, { 4, 9.8, -4 }, { 10, 8.4, 3 } } do
		b:star(1.8, cfn(o[1], o[2] + 0.4, o[3]) * rot(90, i * 25, 0), GOLD_L, GLOW)
	end
	-- cloud spout
	for i, o in { { -8, 14, 4 }, { -10, 18, 5.4 }, { -5.6, 18.6, 5 }, { -8, 21, 6 } } do
		b:ball(o[3], v3(o[1], o[2], (i % 2 - 0.5) * 2), if i % 2 == 0 then rgb(225, 240, 255) else WHITE)
	end
	return b
end

-- Angel-wings photo spot: stand on the pedestal between the wings
local function wingsPhotoSpot(cf: CFrame)
	local b = Kit.model("WingsPhotoSpot", cf)
	b:cyl(1.2, 24, cfn(0, 0.6, 0), LILAC, MARBLE_SOLID)
	b:cyl(1, 12, cfn(0, 1.7, 0), CREAM, MARBLE_SOLID)
	b:cyl(0.3, 12.6, cfn(0, 1.5, 0), GOLD, GLOW)
	b:box(v3(2.6, 18, 2), cfn(0, 11, 5), GOLD, GOLD_SOLID)
	b:star(4, cfn(0, 23, 5), GOLD_L, GLOW)
	for _, s in { -1, 1 } do
		for k = 0, 6 do -- feathers fan out from the shoulder
			local a = 24 + k * 17
			b:box(v3(2.9, 15 - k * 1.2, 0.9), cfn(s * 1.6, 13, 4.6 + k * 0.12) * rot(0, 0, -s * a) * cfn(0, 8 - k * 0.5, 0), if k % 2 == 0 then WHITE else rgb(255, 225, 240), SOFT)
		end
		b:bar(v3(s * 1.5, 13, 3.9), v3(s * 8, 22, 3.9), 1.6, GOLD, GOLD_SOFT)
		-- ring lights on stands
		b:cyl(8, 0.6, cfn(s * 9, 5, -6), rgb(70, 70, 90))
		b:cyl(0.5, 4.4, cfn(s * 9, 10, -6) * rot(0, s * 30, 0) * rot(90, 0, 0), WHITE, GLOW)
		b:cyl(0.7, 2.8, cfn(s * 9, 10, -6) * rot(0, s * 30, 0) * rot(90, 0, 0), rgb(70, 70, 90))
	end
	return b
end

-- Star-gazing deck with a golden telescope
local function telescope(cf: CFrame)
	local b = Kit.model("StarTelescope", cf)
	b:cyl(1.4, 27, cfn(0, 0.7, 0), SKY, MARBLE_SOLID)
	b:cyl(1.2, 20, cfn(0, 2, 0), CREAM, MARBLE_SOLID)
	for i = 0, 2 do
		local d = rot(0, i * 120, 0)
		b:bar((d * cfn(0, 2.4, 6.4)).Position, v3(0, 14, 0), 1.3, GOLD, GOLD_SOLID)
	end
	b:ball(4.4, v3(0, 14.4, 0), GOLD, GOLD_SOLID)
	local t = cfn(0, 17, 0) * rot(-52, 0, 0) -- barrel along local Y, tilted to the front
	b:cyl(14, 6, t * cfn(0, 2, 0), rgb(90, 80, 160), SOFT)
	b:cyl(8, 7.4, t * cfn(0, 12, 0), rgb(110, 95, 190), SOFT)
	b:cyl(1.2, 8.4, t * cfn(0, 16, 0), GOLD, GOLD_SOFT)
	b:cyl(1, 6.8, t * cfn(0, 6, 0), GOLD, GOLD_SOFT)
	b:cyl(0.4, 6.8, t * cfn(0, 16.6, 0), SKY, GLOW)
	b:cyl(4, 3, t * cfn(0, -7, 0), GOLD, GOLD_SOFT)
	for i = 0, 4 do
		local a = i * 72
		local p = (rot(0, a, 0) * cfn(0, 6 + i % 2 * 3, 11.5)).Position
		b:cyl(p.Y - 1.4, 0.4, cfn(p.X, (p.Y + 1.4) / 2, p.Z), GOLD, GOLD_SOFT)
		b:star(1.7, cfn(p) * rot(0, a, 0), PASTELS[i + 1], GLOW)
	end
	return b
end

-- Big bell hanging in a marble arch
local function skyBell(cf: CFrame)
	local b = Kit.model("SkyBell", cf)
	b:box(v3(30, 1.6, 14), cfn(0, 0.8, 0), PEACH, MARBLE_SOLID)
	for _, s in { -1, 1 } do
		b:box(v3(5, 2.4, 6), cfn(s * 11, 2.8, 0), GOLD, GOLD_SOLID)
		b:cyl(20, 3.6, cfn(s * 11, 14, 0), CREAM, MARBLE_SOLID)
		b:box(v3(5, 2, 6), cfn(s * 11, 25, 0), GOLD, GOLD_SOLID)
	end
	b:box(v3(32, 3, 7), cfn(0, 27.5, 0), CREAM, { mat = MARBLE, shadow = true })
	b:wedge(v3(7, 5, 16), cfn(-8, 31.5, 0) * rot(0, 90, 0), PINK)
	b:wedge(v3(7, 5, 16), cfn(8, 31.5, 0) * rot(0, -90, 0), PINK)
	b:cyl(3, 1, cfn(0, 24.6, 0), GOLD, GOLD_SOFT)
	b:ball(9, v3(0, 19.4, 0), GOLD, GOLD_SOFT)
	b:cyl(5, 9, cfn(0, 17, 0), GOLD, GOLD_SOFT)
	b:cyl(1.8, 11.6, cfn(0, 14, 0), GOLD_L, GOLD_SOFT)
	b:ball(3, v3(0, 12.6, 0), rgb(200, 145, 40), GOLD_SOFT)
	return b
end

local LANDMARKS = {
	{ x = 75, z = -190, r = 42, build = skyGalleon },
	{ x = -20, z = -88, r = 17, build = moonSwing },
	{ x = -300, z = -190, r = 16, build = beanstalk },
	{ x = 315, z = 72, r = 15, build = goldenHarp },
	{ x = -318, z = 72, r = 14, build = hotAirBalloon(PINK, rgb(255, 110, 160), 22) },
	{ x = 318, z = -78, r = 14, build = hotAirBalloon(SKY, rgb(90, 140, 255), 26) },
	{ x = 110, z = 218, r = 14, build = hotAirBalloon(MINT, rgb(255, 205, 80), 18) },
	{ x = -25, z = 218, r = 4, build = skyWhale },
	{ x = 300, z = -190, r = 16, build = wingsPhotoSpot, face = { 200, -60 } },
	{ x = -118, z = 205, r = 17, build = telescope },
	{ x = -50, z = -215, r = 18, build = skyBell },
	{ x = -262, z = -85, r = 16, build = wingsPhotoSpot },
	{ x = 125, z = -80, r = 18, build = moonSwing },
	{ x = 300, z = 195, r = 17, build = telescope, face = { 0, 0 } },
	{ x = 145, z = 78, r = 18, build = skyBell },
}

----------------------------------------------------------------------
-- Scattered props (few parts each)
----------------------------------------------------------------------
local function candyTree(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("CloudTree", cf, s)
	local c = pastel(rng)
	b:bar(v3(0, 0, 0), v3(0.6, 7, 0), 1.5, GOLD, { mat = FOIL, solid = true })
	b:ball(7.4, v3(0.6, 10, 0), c, SOFT)
	b:ball(5, v3(4, 8.6, 1), c:Lerp(WHITE, 0.4), SOFT)
	b:ball(5.2, v3(-2.8, 8.8, -1), c:Lerp(WHITE, 0.25), SOFT)
	b:ball(4.6, v3(0.8, 13.6, 0.4), c:Lerp(WHITE, 0.55))
	return b
end

local function starLamp(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("StarLamp", cf, s)
	b:cyl(0.8, 3, cfn(0, 0.4, 0), CREAM, { mat = MARBLE, solid = true })
	b:cyl(9, 0.7, cfn(0, 5, 0), GOLD, { mat = FOIL, solid = true })
	b:star(1.7, cfn(0, 10.6, 0), if rng:NextNumber() < 0.5 then GOLD_L else SKY, GLOW)
	return b
end

local function brokenColumn(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("OldColumn", cf, s)
	local h = rng:NextNumber(4, 11)
	b:box(v3(5, 1.2, 5), cfn(0, 0.6, 0), LILAC, MARBLE_SOLID)
	b:cyl(h, 3.2, cfn(0, 1.2 + h / 2, 0), CREAM, MARBLE_SOLID)
	b:cyl(0.7, 3.8, cfn(0, 2, 0), GOLD, GOLD_SOFT)
	b:cyl(5, 3, cfn(4.6, 1.5, 1) * rot(0, 24, 0) * rot(90, 0, 0), CREAM, MARBLE_SOLID)
	b:ball(1.8, v3(0.6, 1.2 + h, 0.8), LEAF)
	b:ball(1.4, v3(-1, 1.1 + h, 0), PINK)
	return b
end

local function crystals(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("SkyCrystals", cf, s)
	local c = pastel(rng):Lerp(rgb(120, 120, 255), 0.25)
	b:box(v3(1.9, 8, 1.9), cfn(0, 3.6, 0) * rot(3, 45, 4), c, GLOW)
	b:box(v3(1.4, 5.4, 1.4), cfn(1.6, 2.5, 0.5) * rot(0, 30, -24), c:Lerp(WHITE, 0.35), GLOW)
	b:box(v3(1.3, 4.4, 1.3), cfn(-1.5, 2, -0.4) * rot(14, 10, 26), c:Lerp(WHITE, 0.15), GLOW)
	return b
end

local function cloudSofa(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("CloudSofa", cf, s)
	local c = pastel(rng)
	b:box(v3(9, 2, 4.4), cfn(0, 1.6, 0), c, { solid = true, shadow = true })
	for i = -1, 1 do
		b:ball(4, v3(i * 3, 3.6, 2.2), c:Lerp(WHITE, 0.45))
	end
	for _, x in { -4.6, 4.6 } do
		b:ball(3.4, v3(x, 2.6, 0), c:Lerp(WHITE, 0.45))
	end
	b:box(v3(2, 2, 0.8), cfn(-2.4, 3.4, 0.4) * rot(-20, 0, 12), GOLD_L, { mat = FABRIC })
	return b
end

local function partyBalloons(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("PartyBalloons", cf, s)
	b:box(v3(1.8, 1.6, 1.8), cfn(0, 0.8, 0), GOLD, GOLD_SOFT)
	for i, o in { { 0, 12, 0 }, { 2.2, 10.4, 0.8 }, { -1.9, 10, 1 }, { 0.3, 9.6, -2 } } do
		b:bar(v3(0, 1.4, 0), v3(o[1], o[2] - 1.4, o[3]), 0.12, WHITE)
		b:ball(3, v3(o[1], o[2], o[3]), PASTELS[(i + rng:NextInteger(0, 4)) % 5 + 1])
	end
	return b
end

local function fluffMound(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("FluffMound", cf, s)
	local c = pastel(rng):Lerp(WHITE, 0.55)
	b:ball(9, v3(0, 1, 0), c, SOFT)
	b:ball(6.6, v3(5, 0.6, 1.4), c:Lerp(WHITE, 0.4))
	b:ball(7, v3(-4.6, 0.6, -1), c:Lerp(WHITE, 0.25))
	return b
end

local function starFlowers(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("StarFlowers", cf, s)
	local c = pastel(rng)
	for i, o in { { 0, 0, 2.6 }, { 1.7, 0.7, 1.9 }, { -1.3, 1.4, 2.2 } } do
		b:cyl(o[3], 0.28, cfn(o[1], o[3] / 2, o[2]), LEAF)
		b:ball(1.5, v3(o[1], o[3], o[2]), if i == 2 then c:Lerp(WHITE, 0.4) else c)
		b:ball(0.8, v3(o[1], o[3] + 0.55, o[2]), GOLD_L, GLOW)
	end
	return b
end

local function goldTiles(cf: CFrame, s: number)
	local b = Kit.model("SkyTiles", cf, s)
	for i, o in { { 0, 0 }, { 3.6, 2.6 }, { 6.6, 6 }, { -3.8, -2 } } do
		b:cyl(0.24, 3.4, cfn(o[1], 0.12, o[2]), if i % 2 == 0 then GOLD_L else LILAC, { mat = MARBLE })
	end
	return b
end

local patchLayer = 0
local function pastelPatch(cf: CFrame, s: number, rng: Random)
	local b = Kit.model("PastelPatch", cf, s)
	patchLayer = (patchLayer + 1) % 9 -- every patch at its own height: overlapping ones never z-fight
	local c = pastel(rng):Lerp(WHITE, 0.35)
	b:cyl(0.1, 18, cfn(0, (0.02 + patchLayer * 0.012) / s, 0), c)
	b:cyl(0.1, 11, cfn(9, (0.026 + patchLayer * 0.012) / s, 5), c)
	return b
end

local SCATTER = {
	{ count = 34, radius = 4.6, build = candyTree, scale = { 0.9, 1.6 }, breakable = true, gap = 2 },
	{ count = 14, radius = 6, build = brokenColumn, scale = { 0.9, 1.3 }, gap = 3 },
	{ count = 10, radius = 5.4, build = cloudSofa, breakable = true },
	{ count = 22, radius = 7, build = fluffMound, scale = { 0.8, 1.8 } },
	{ count = 14, radius = 2.4, build = starLamp, breakable = true },
	{ count = 26, radius = 3, build = crystals, scale = { 0.8, 1.6 }, breakable = true },
	{ count = 12, radius = 2.6, build = partyBalloons, scale = { 1, 1.3 } },
	{ count = 40, radius = 2.2, build = starFlowers, scale = { 0.9, 1.5 } },
	{ count = 14, radius = 6, build = goldTiles, scale = { 0.9, 1.2 }, ghost = true },
	{ count = 46, radius = 15, build = pastelPatch, scale = { 0.6, 1.2 }, ghost = true, gap = -12 },
}

local CloudKingdomDecor = {}

function CloudKingdomDecor.Reserve(ctx: any)
	Kit.reserve(ctx, LANDMARKS)
	-- dock of the Cloud Climb (CloudClimbService) at the west edge and the way up to it
	local dock = ctx.Zone.Center + Vector3.new(-ctx.Zone.HalfX, 0, Plan.OffsetZ)
	ctx.Block(dock + Vector3.new(8, 0, 0), 16)
	ctx.Block(dock + Vector3.new(28, 0, 0), 14)
end

function CloudKingdomDecor.Build(ctx: any)
	Kit.buildLandmarks(ctx, LANDMARKS)
	Kit.scatter(ctx, Random.new(5050), SCATTER, 26)
end

return CloudKingdomDecor
