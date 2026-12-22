--!nonstrict
-- Gold Crate, "World record": a geyser of liquid gold throws a barbell into the night. Weights, donuts and burgers slam
-- onto it one pair after another until it is huge; the last two plates hit it in a golden stadium in the sky. Then it is
-- too heavy: it drops like a meteor, all the way down to the crate.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local MATTE = Enum.Material.SmoothPlastic
local GOLD, DEEP, AMBER = rgb(240, 180, 40), rgb(176, 112, 20), rgb(255, 206, 84)
local NAVY, STEEL, MARBLE = rgb(26, 28, 66), rgb(66, 70, 96), rgb(176, 170, 190)
local TOP = 330 -- where the barbell hangs in the stadium
local SLAMS = { 4, 4.6, 5.2, 5.8, T.APEX } -- when each pair of plates hits the bar
local FALL = 8.15

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(12, 12, 40), rgb(20, 20, 62), rgb(40, 34, 96), rgb(96, 60, 110), rgb(60, 40, 90), rgb(16, 14, 40) },
	SkyRoof = { rgb(6, 6, 24), rgb(8, 8, 30), rgb(12, 12, 40) },
	Use = { Stars = true },
	Ambient = rgb(140, 132, 140),
	Mist = { rgb(40, 32, 70), rgb(50, 38, 78), rgb(60, 44, 84) },
	Disc = rgb(34, 28, 72),
	DiscGlow = rgb(255, 180, 60),
	Back = { rgb(120, 80, 30), rgb(240, 180, 40) },
	Confetti = { GOLD, AMBER, rgb(255, 120, 170) },
	HaloColor = GOLD,
	Magic = { rgb(255, 220, 130), rgb(255, 190, 60), rgb(255, 160, 30) },
	LaunchFlash = 0.6,
	Shakes = { { T.LAUNCH, 1.2, 0.7 }, { SLAMS[1], 0.8, 0.3 }, { SLAMS[2], 1, 0.3 }, { SLAMS[3], 1.2, 0.35 }, { SLAMS[4], 1.6, 0.4 }, { SLAMS[5], 3, 0.8 }, { FALL, 0.8, 0.4 }, { 9.1, 1, 0.9 } },
	Sounds = {
		{ T.LAUNCH, "Explosion", 0.9, 0.9 },
		{ T.LAUNCH + 0.05, "RocketLaunch", 0.7, 0.9 },
		{ SLAMS[1], "HeavyHit", 0.8, 1.3 },
		{ SLAMS[1], "BuildDone", 0.5, 1.2 },
		{ SLAMS[2], "HeavyHit", 0.9, 1.15 },
		{ SLAMS[3], "HeavyHit", 1, 1 },
		{ SLAMS[4], "HeavyHit", 1, 0.85 },
		{ SLAMS[4], "Crash", 0.5, 0.9 },
		{ T.APEX - 0.35, "Whoosh", 0.8, 0.7 },
		{ T.APEX, "RebirthBoom", 1, 0.9 },
		{ T.APEX, "Crash", 0.8, 0.7 },
		{ T.APEX + 0.2, "BattleWin", 0.6, 1 },
		{ T.RAYS, "Skid", 0.5, 0.6 },
		{ FALL, "Whoosh", 1, 0.6 },
		{ FALL + 0.2, "RocketLaunch", 0.9, 0.6 },
		{ 9, "Whoosh", 1, 0.9 },
	},
}

local function barY(t: number): number
	if t < T.RAYS then
		local u = span(t, T.LAUNCH, T.APEX + 0.15)
		return lerp(5, TOP, u * (1.75 - 0.75 * u)) + math.sin(math.max(0, t - T.APEX) * 5) * 2 * (1 - span(t, 7.4, T.RAYS))
	end
	-- a last little jump, then it falls
	local up = math.sin(span(t, T.RAYS, FALL + 0.15) * math.pi) * 7
	local u = span(t, FALL - 0.1, T.IMPACT)
	return lerp(TOP, 20, u * u * (1.35 - 0.35 * u)) + up
end
-- how the bar is turned: two somersaults out of the crate, then a slow turn; it tips over before it falls
local function barTurn(t: number): CFrame
	local flip = (1 - outCubic(span(t, T.LAUNCH, 4.1))) * math.pi * 3
	local dive = smooth(span(t, T.RAYS, 8.7))
	return CFrame.Angles(0, -0.55 + 0.25 * math.sin((t - T.LAUNCH) * 0.9), 0) * CFrame.Angles(0, 0, flip + 0.13 * dive + math.sin(t * 6) * 0.03)
end

-- barbell parts: { shape, distance from the middle, thickness, width, colour, pair }. Pair 0 is the bar itself.
local PLATES = {
	{ 0, 13, 1.6, 5.4, AMBER },
	{ 1, 17, 3, 14, STEEL }, { 1, 18.4, 1, 9, GOLD },
	-- donuts: dough, icing, hole
	{ 2, 22, 4.4, 19, rgb(206, 142, 76) }, { 2, 24, 1.8, 17.4, rgb(255, 110, 170) }, { 2, 24.6, 1.4, 5.4, rgb(110, 60, 40) }, { 2, 20, 1.8, 17.4, rgb(255, 110, 170) },
	-- burgers: bun, salad, cheese, meat, bun
	{ 3, 27, 2.6, 21, rgb(224, 146, 62) }, { 3, 28.8, 1.2, 23.4, rgb(90, 200, 70) }, { 3, 30.2, 1.8, 22, rgb(116, 60, 36) }, { 3, 31.6, 1, 22.6, rgb(255, 196, 50) }, { 3, 33.6, 3.4, 21, rgb(224, 146, 62) },
	{ 4, 38.4, 5, 32, GOLD }, { 4, 41, 1, 25, DEEP }, { 4, 41.4, 1.4, 12, AMBER },
	{ 5, 46.5, 8, 48, GOLD }, { 5, 50.6, 1, 40, DEEP }, { 5, 51, 1.6, 16, AMBER },
}
local function newBarbell(folder: Instance): any
	local b: any = { Parts = {}, Texts = {}, Seeds = {} }
	b.Bar = K.newPart(folder, "Bar", "Cylinder", MARBLE, MATTE)
	for _, d in PLATES do
		for side = -1, 1, 2 do
			table.insert(b.Parts, { Part = K.newPart(folder, "Plate", "Cylinder", d[5], MATTE), D = d, Side = side })
		end
	end
	for i = 1, 20 do -- sprinkles on the donuts
		b.Seeds[i] = K.newPart(folder, "Sprinkle", "Block", ({ rgb(90, 200, 255), AMBER, rgb(130, 230, 110), MARBLE })[i % 4 + 1], MATTE)
	end
	for i = 1, 2 do
		b.Texts[i] = K.newText(folder, "1000 KG", K.WHITE, rgb(90, 50, 10))
	end
	return b
end
-- away[pair] = how far out this pair still is; tint colours the gold of the last two pairs
local function placeBarbell(b: any, cf: CFrame, k: number, away: (number) -> number, tint: Color3?, mix: number, alpha: number, long: number)
	K.put(b.Bar, cf, V(long * k, 4 * k, 4 * k), nil, alpha)
	for _, m in b.Parts do
		local d = m.D
		local out = away(d[1])
		local color = d[5]
		if tint and d[1] >= 4 then
			color = color:Lerp(tint, mix)
			if d[5] == DEEP then -- keep the relief of the plate readable
				color = color:Lerp(rgb(70, 30, 20), 0.45 * mix)
			end
		end
		K.put(m.Part, cf * CFrame.new(m.Side * (d[2] * k + out), 0, 0) * CFrame.Angles(out * 0.05, 0, 0), V(d[3] * k, d[4] * k, d[4] * k), color, if out > 200 then 0 else alpha)
	end
	for i, p in b.Seeds do
		local side = if i % 2 == 0 then 1 else -1
		local out = away(2)
		local a = i * 0.63 + out * 0.05
		K.put(p, cf * CFrame.new(side * (25 * k + out), math.cos(a) * 6 * k, math.sin(a) * 6 * k) * CFrame.Angles(i, 0, 0), V(0.6, 0.8, 2.6) * k, nil, if out > 200 then 0 else alpha)
	end
	for i, c in b.Texts do
		local side = if i == 1 then 1 else -1
		local out = away(5)
		K.placeText(c, cf * CFrame.new(side * (52 * k + out), 12.5 * k, 0) * CFrame.Angles(0, -side * math.pi / 2, 0), 26 * k, 8 * k, if out > 200 then 0 else alpha)
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Flight = {}, Rims = {}, Lamps = {}, Crowd = {}, Flow = {}, Foam = {}, Drops = {}, Fire = {}, Wave = {}, Sparks = {} }
	local function flight(...): any -- only seen during the flight
		local p = K.solid(folder, ...)
		table.insert(s.Flight, p)
		return p
	end
	-- marble columns with gold bands: they show how fast it goes
	for i = 0, 8 do
		local a = (i + 0.5) / 9 * math.pi * 2
		local r = if i % 2 == 0 then 118 else 146
		local at = CFrame.new(math.sin(a) * r, 0, math.cos(a) * r)
		K.solid(folder, "Column", "Cylinder", V(330, 17, 17), at * CFrame.new(0, 105, 0) * K.UPRIGHT, MARBLE:Lerp(NAVY, if i % 2 == 0 then 0.3 else 0.5))
		for k = 0, 5 do
			K.solid(folder, "Band", "Cylinder", V(5, 22, 22), at * CFrame.new(0, 16 + k * 45, 0) * K.UPRIGHT, if k % 2 == 0 then GOLD else DEEP)
		end
	end
	-- arena floor
	flight("Arena", "Cylinder", V(3, 300, 300), CFrame.new(0, -4, 0) * K.UPRIGHT, rgb(58, 46, 96))
	flight("Arena", "Cylinder", V(3, 150, 150), CFrame.new(0, -3.4, 0) * K.UPRIGHT, DEEP)
	flight("Arena", "Cylinder", V(3, 138, 138), CFrame.new(0, -2.9, 0) * K.UPRIGHT, rgb(76, 58, 116))
	flight("Arena", "Cylinder", V(3, 60, 60), CFrame.new(0, -2.4, 0) * K.UPRIGHT, GOLD)
	flight("Arena", "Cylinder", V(3, 50, 50), CFrame.new(0, -2, 0) * K.UPRIGHT, rgb(58, 46, 96))

	-- the stadium in the sky: three rows of seats with a crowd, floodlights, a scoreboard
	for row = 0, 2 do
		local r = 132 + row * 17
		for i = 0, 23 do
			local turn = CFrame.new(0, TOP - 34 + row * 13, 0) * CFrame.Angles(0, (i + 0.5) / 24 * math.pi * 2, 0)
			flight("Stand", "Block", V(2 * r * math.tan(math.pi / 24) + 5, 13, 19), turn * CFrame.new(0, 0, r), if (i + row) % 2 == 0 then rgb(66, 50, 120) else rgb(52, 40, 100))
			if row == 0 then
				table.insert(s.Rims, flight("Rim", "Block", V(2 * r * math.tan(math.pi / 24) + 1, 3, 2), turn * CFrame.new(0, 7, r - 9), GOLD))
			end
			if (i + row) % 2 == 0 then
				for side = -1, 1, 2 do
					local color = ({ rgb(240, 90, 90), rgb(90, 180, 250), AMBER, rgb(120, 220, 110), rgb(250, 130, 200) })[(i + row + side) % 5 + 1]
					table.insert(s.Crowd, { Part = K.newPart(folder, "Fan", "Ball", color, MATTE), CF = turn * CFrame.new(side * 7, 10, r + 2), I = i * 3 + row + side })
				end
			end
		end
	end
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2 + 0.2
		local at = V(math.cos(a) * 176, TOP + 74, math.sin(a) * 176)
		flight("Pole", "Block", V(4, 110, 4), CFrame.new(at - V(0, 54, 0)), STEEL)
		s.Lamps[i] = { At = at, Lamp = flight("Lamp", "Block", V(30, 18, 4), CFrame.new(at) * CFrame.Angles(0, -a + math.pi / 2, 0) * CFrame.Angles(math.rad(-20), 0, 0), AMBER), Ray = K.newCard(folder, "ray", 1.5) }
	end
	flight("Score", "Block", V(150, 42, 4), CFrame.new(0, TOP + 84, 168), NAVY)
	flight("Score", "Block", V(158, 50, 3), CFrame.new(0, TOP + 84, 170), GOLD)
	s.Score = K.newText(folder, "NEW RECORD!", AMBER)

	-- geyser of liquid gold: a column with bulges running up, foam under the barbell, falling drops
	s.Column = K.newPart(folder, "Geyser", "Cylinder", GOLD, MATTE)
	s.Core = K.newCard(folder, "shaft", 1)
	for i = 1, 14 do
		s.Flow[i] = K.newPart(folder, "Geyser", "Ellipsoid", if i % 2 == 0 then AMBER else rgb(226, 156, 28), MATTE)
	end
	for i = 1, 11 do
		s.Foam[i] = K.newPart(folder, "Geyser", "Ellipsoid", if i % 2 == 0 then AMBER else GOLD, MATTE)
	end
	for i = 1, 26 do
		s.Drops[i] = K.newPart(folder, "Drop", "Ellipsoid", if i % 3 == 0 then AMBER else GOLD, MATTE)
	end
	s.Barbell = newBarbell(folder)
	-- shock wave of the last clang, sparks of every clang, fire of the meteor
	for i = 1, 30 do
		s.Wave[i] = K.newPart(folder, "Wave", "Block", GOLD)
	end
	for i = 1, 28 do
		s.Sparks[i] = K.newPart(folder, "Spark", "Block", AMBER)
	end
	for i = 1, 64 do
		s.Fire[i] = K.newPart(folder, "Fire", "Block", GOLD, MATTE)
	end
	s.Tails = { K.newCard(folder, "ray", 1.5), K.newCard(folder, "ray", 1.5), K.newCard(folder, "ray", 1.5) }
	s.FireGlow = K.newCard(folder, "glow", 1.5)
	s.BarGlow = K.newCard(folder, "glow", 1.5)

	-- after the landing the barbell stands stuck in the floor behind the influencer
	s.Last = newBarbell(folder)
	s.Cracks = {}
	for i = 1, 12 do
		s.Cracks[i] = K.newPart(folder, "Crack", "Block", DEEP, MATTE)
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local fly = if flying then 1 else 0
	local magic = view.Magic
	local boom = t >= T.APEX
	local phase = if t < T.LAUNCH then 0 elseif flying then 1 else 2
	if s.Phase ~= phase then
		s.Phase = phase
		for _, p in s.Flight do
			p.Transparency = 1 - fly
		end
		placeBarbell(s.Last, CFrame.new(0, 6.4, 19) * CFrame.Angles(0, 0, 0.05), 0.31, function()
			return 0
		end, NAVY, 0.4, if phase == 2 then 1 else 0, 112)
		for i, p in s.Cracks do
			local a = i / #s.Cracks * math.pi * 2
			local side = if i % 2 == 0 then 1 else -1
			local len = 3 + hash(i, 1) * 5
			K.put(p, CFrame.new(side * 14.6 + math.cos(a) * len / 2, -0.5, 19 + math.sin(a) * len / 2) * CFrame.Angles(0, -a, 0), V(len, 0.3, 0.7), nil, if phase == 2 then 1 else 0)
		end
	end

	-- the barbell with everything that flies onto it
	local y = barY(t)
	local cf = CFrame.new(0, y, 0) * barTurn(t)
	-- every clang makes the whole thing ring
	local ring = 0
	local slam = 0
	for i, at in SLAMS do
		if t >= at then
			ring = math.sin((t - at) * 50) * 0.05 * (1 - span(t, at, at + 0.35))
			slam = i
		end
	end
	local grow = outBack(span(t, T.LAUNCH - 0.05, T.LAUNCH + 0.35)) * 0.9 + 0.1
	-- the bar gets longer with every pair
	local long = 38
	for i, at in SLAMS do
		long += ({ 6, 12, 16, 18, 22 })[i] * outBack(span(t, at - 0.4, at - 0.15))
	end
	placeBarbell(s.Barbell, cf * CFrame.Angles(0, 0, ring), grow, function(pair: number): number
		if pair == 0 then
			return 0
		end
		local u = span(t, SLAMS[pair] - 0.42, SLAMS[pair])
		return if u <= 0 then 999 else 130 * (1 - u * u)
	end, magic, if boom then 0.7 + 0.15 * math.sin(t * 16) else 0, fly, long)
	K.glow(s.BarGlow, view.Cam, V(0, y, 0), 260, 190, magic, if boom and t < FALL then 0.35 * fly * (1 - 0.6 * span(t, T.APEX, T.APEX + 0.8)) else 0)
	-- sparks where the plates hit
	local at = if slam > 0 then SLAMS[slam] else 0
	local reach = ({ 17, 22, 30, 38, 46 })[math.max(slam, 1)]
	for i, p in s.Sparks do
		local u = t - at
		local side = if i % 2 == 0 then 1 else -1
		local a, v = hash(i, 11) * math.pi * 2, (24 + hash(i, 12) * 50) * (0.7 + slam * 0.12)
		local size = (1 + slam * 0.35) * (1 - u / 0.6)
		K.put(p, cf * CFrame.new(side * reach + (hash(i, 13) - 0.5) * 30 * u, math.cos(a) * (6 + v * u), math.sin(a) * (6 + v * u)) * CFrame.Angles(a, 0, 0), V(0.7, size * 2.6, 0.7), if boom then magic:Lerp(K.WHITE, 0.3) else AMBER, if slam > 0 and u < 0.6 then fly else 0)
	end

	-- the geyser carries it up and collapses when the barbell gets too heavy
	local top = lerp(y - 7, -20, smooth(span(t, 6.7, 7.6)))
	local wide = 6 + math.sin(t * 30) * 0.5 + 2 * (1 - span(t, T.LAUNCH, T.LAUNCH + 0.6))
	local jet = if flying and top > 2 then 1 else 0
	K.placeBeam(s.Column, 0, 0, -2, top, wide, GOLD, jet)
	K.placeShaft(s.Core, view.Cam, 0, 0, -2, top + 14, 60, AMBER, jet * 0.35)
	for i, p in s.Flow do
		local h = top - ((i / #s.Flow - t * 1.3) % 1) * 90
		local size = wide * (1.25 + 0.35 * hash(i, 21))
		K.put(p, CFrame.new(0, h, 0) * CFrame.Angles(0, t * 3 + i, 0), V(size, 14, size), nil, if h > 0 then jet else 0)
	end
	for i, p in s.Foam do
		local a = i / #s.Foam * math.pi * 2 + t * 2.5
		local r = 5 + 2 * math.sin(t * 9 + i * 2)
		local size = 5.5 + 1.5 * math.sin(t * 11 + i)
		K.put(p, CFrame.new(math.cos(a) * r, top - 2 + math.sin(t * 8 + i * 1.7) * 2, math.sin(a) * r), V(size, size * 0.8, size), nil, jet)
	end
	for i, p in s.Drops do
		local life = (t * 1.1 + hash(i, 22)) % 1
		local a, r = hash(i, 23) * math.pi * 2, 5 + life * (14 + 16 * hash(i, 24))
		local size = (1.4 + hash(i, 25) * 1.8) * (1 - life * 0.6)
		local at2 = V(math.cos(a) * r, top + 12 * life - 60 * life * life, math.sin(a) * r)
		K.put(p, CFrame.new(at2), V(size, size * 1.5, size), nil, if (at2 - view.Eye).Magnitude > 9 then jet else 0)
	end

	-- the crowd jumps, higher after the last clang; lights and rims take the colour of the rarity
	local tick = math.floor(t * 8)
	for _, f in s.Crowd do
		local jump = math.abs(math.sin(t * (if boom then 9 else 5) + f.I)) * (if boom then 7 else 2.5)
		K.put(f.Part, f.CF * CFrame.new(0, jump, 0), V(8, 8, 8), nil, if t > 5 then fly else 0)
	end
	for i, p in s.Rims do
		p.Color = if boom then (if (i + tick) % 3 == 0 then AMBER else magic) else GOLD
	end
	local on = smooth(span(t, 5.7, 6.3))
	for i, l in s.Lamps do
		l.Lamp.Color = if boom then magic:Lerp(K.WHITE, 0.25) else AMBER
		local aim = V(math.sin(t * 2 + i) * 30, y, math.cos(t * 2 + i) * 30):Lerp(V(0, y, 0), if boom then 1 else on * 0.8)
		K.softLine(l.Ray, view.Cam, l.At, l.At + (aim - l.At) * 1.5, 52, if boom then magic else AMBER, if t < 8.7 then on * fly * (if boom then 0.6 else 0.35) else 0)
	end
	local pop = outBack(span(t, T.APEX + 0.15, T.APEX + 0.5))
	K.placeText(s.Score, CFrame.new(0, TOP + 84, 165), 140 * pop, 32 * pop, if boom then fly * (if tick % 4 == 0 then 0.5 else 1) else 0)
	-- shock wave: a ring around the barbell, turned to the camera
	local u = span(t, T.APEX, T.APEX + 0.75)
	local radius = lerp(20, 125, outCubic(u))
	for i, p in s.Wave do
		local a = i / #s.Wave * math.pi * 2
		K.put(p, CFrame.new(0, TOP, 8) * CFrame.Angles(0, 0, a) * CFrame.new(radius, 0, 0), V(9 * (1 - u) + 0.5, 2 * radius * math.tan(math.pi / #s.Wave) + 1, 3), magic, if boom and u < 1 then fly else 0)
	end

	-- meteor: flames stream up from the falling barbell
	local heat = smooth(span(t, FALL, FALL + 0.4)) * fly
	for i, p in s.Fire do
		local life = (t * 2.4 + hash(i, 31)) % 1
		-- most of it burns behind the two big plates
		local x = (if i % 2 == 0 then 1 else -1) * (if i % 5 == 0 then hash(i, 32) * 30 else 38 + hash(i, 32) * 14)
		local size = (6 + hash(i, 33) * 6) * (1 - life * 0.92) * heat
		local base = (cf * CFrame.new(x, 0, 0)).Position
		local wild = V(math.sin(t * 9 + i * 3) * 4 * life, 0, (hash(i, 35) - 0.5) * 34 * (1 - life))
		K.put(p, CFrame.new(V(base.X, base.Y + 10 + 14 * hash(i, 36) + life * (60 + 60 * hash(i, 34)), base.Z) + wild) * CFrame.Angles(t * 5 + i, i, t * 4), V(size, size, size), magic:Lerp(rgb(235, 80, 20), 0.25 + 0.75 * life), if size > 0.5 then heat else 0)
	end
	for i, c in s.Tails do -- the glowing tail of the meteor
		local base = (cf * CFrame.new(({ -46, 0, 46 })[i], 0, 0)).Position
		K.softLine(c, view.Cam, base, base + V(0, if i == 2 then 230 else 150, 0), if i == 2 then 70 else 64, if i == 2 then magic else rgb(255, 130, 40), heat * 0.85)
	end
	K.glow(s.FireGlow, view.Cam, V(0, y + 10, 0), 200, 130, magic, heat * 0.3)
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	-- beside the barbell, further away the bigger it gets; phones see it more from its end
	local phone = if aspect < 1 then 1 else 0
	local far = smooth(span(t, T.LAUNCH, 4.3)) * 29 + smooth(span(t, 4.3, 6.2)) * 34 + smooth(span(t, 6, 6.6)) * 20 - smooth(span(t, T.RAYS, 8.7)) * 12
	local r = 13 + far * (1 + 0.1 * phone)
	local a = smooth(span(t, T.LAUNCH, T.APEX)) * -0.35 + smooth(span(t, T.RAYS, T.IMPACT)) * 0.15 + 0.95 * phone * smooth(span(t, T.LAUNCH, 4.3))
	local start = V(0, 1.6, -13)
	local y = barY(t - 0.05)
	-- it starts below, ends up a bit above; while it falls the camera sinks from above to below it
	local h = lerp(-15, -9, smooth(span(t, 4.4, 5.6)))
	h = lerp(h, 40, smooth(span(t, T.RAYS - 0.5, 8.9)))
	h = lerp(h, 14, smooth(span(t, 9.1, T.IMPACT)))
	local pos = V(-math.sin(a) * r, math.max(1.6, y + h), -math.cos(a) * r)
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	local look = V(0, 5.4, 0):Lerp(V(0, y + 6, 0), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.4)))
	look += V(0, 14, 0) * smooth(span(t, 6, 6.6)) * (1 - smooth(span(t, 7.8, 8.4)))
	look -= V(0, 16, 0) * smooth(span(t, 8, 8.8)) * (1 - smooth(span(t, 9.2, T.IMPACT)))
	return pos, look, lerp(46, 74, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))) + 10 * phone * smooth(span(t, 4, 5)), 0.12 * math.sin(span(t, T.LAUNCH, T.IMPACT) * math.pi * 4)
end

return Theme
