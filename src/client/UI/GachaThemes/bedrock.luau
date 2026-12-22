--!nonstrict
-- Bedrock Crate, "Down to bedrock": this one does not fly up. The floor gives way and a drill bores straight down
-- through dirt, stone, diamonds and lava, cracks the bedrock, and the find comes up with an eruption.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, lerp, hash = K.span, K.smooth, K.outCubic, K.lerp, K.hash

local rgb = Color3.fromRGB
local SHAFT = 26 -- inner half width of the tunnel
local LAYER = 100 -- depth of one layer
local LAYERS = {
	{ rgb(118, 80, 50), rgb(92, 60, 38), rgb(96, 170, 60) }, -- dirt with grass
	{ rgb(120, 122, 130), rgb(92, 94, 104), rgb(60, 60, 66) }, -- stone with coal
	{ rgb(78, 82, 96), rgb(62, 66, 80), rgb(90, 240, 255) }, -- deep stone with diamonds
	{ rgb(70, 30, 30), rgb(50, 22, 26), rgb(255, 120, 30) }, -- lava caves
	{ rgb(44, 42, 52), rgb(28, 27, 36), rgb(200, 90, 255) }, -- bedrock with crystals
}
local BOTTOM = -LAYER * #LAYERS - 10

local Theme = {
	Floor = false, -- the camera dives through the floor of the studio
	Crate = false,
	SkyWall = { rgb(20, 16, 24), rgb(30, 24, 34), rgb(56, 34, 34), rgb(120, 58, 30), rgb(60, 28, 24), rgb(14, 10, 14) },
	SkyRoof = { rgb(6, 5, 8), rgb(10, 8, 12), rgb(20, 16, 24) },
	Ambient = rgb(150, 132, 128),
	Disc = rgb(74, 30, 18),
	DiscGlow = rgb(255, 130, 40),
	Back = { rgb(150, 60, 24), rgb(255, 170, 60) },
	Confetti = { rgb(90, 240, 255), rgb(255, 170, 60), rgb(200, 90, 255) },
	Mist = { rgb(60, 26, 20), rgb(84, 34, 22), rgb(112, 44, 24) },
	Magic = { rgb(160, 160, 170), rgb(90, 240, 255), rgb(255, 130, 40) },
	Shakes = { { T.LAUNCH, 1.2, 0.8 }, { T.LAUNCH + 1.2, 0.5, 0.4 }, { T.LAUNCH + 1.9, 0.6, 0.4 }, { T.LAUNCH + 2.5, 0.8, 0.4 }, { T.APEX, 2.2, 0.8 }, { T.RAYS, 1.2, 1.6 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 1, 0.8 },
		{ T.LAUNCH, "Boom", 0.9, 0.7 },
		{ T.LAUNCH + 0.3, "Skid", 0.5, 0.6 },
		{ T.LAUNCH + 1.2, "Crash", 0.7, 0.8 },
		{ T.LAUNCH + 1.9, "IceCrack", 0.8, 1 },
		{ T.LAUNCH + 2.5, "Explosion", 0.6, 0.7 },
		{ T.APEX, "RebirthBoom", 0.9, 0.8 },
		{ T.APEX + 0.5, "IceCrack", 0.8, 0.7 },
		{ T.APEX + 0.9, "IceCrack", 0.8, 0.85 },
		{ T.RAYS, "Explosion", 1, 0.6 },
		{ T.RAYS + 0.1, "RocketLaunch", 0.9, 0.7 },
		{ T.RAYS + 0.9, "JumpLaunch", 0.8, 0.7 },
	},
}

-- depth of the drill tip
local function tip(t: number): number
	local u = span(t, T.LAUNCH, T.APEX)
	return lerp(4, BOTTOM, u * u * (1.7 - 0.7 * u))
end
-- height of the lava that comes up after the rays
local function lavaTop(t: number): number
	local u = span(t, T.RAYS, T.IMPACT)
	return lerp(BOTTOM - 40, -6, smooth(u))
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Blocks = {}, Chunks = {}, Ribs = {}, Crack = {} }
	-- tunnel walls: rings of blocks, ore blocks stick out and glow
	for layer, c in LAYERS do
		for row = 0, 4 do
			local y = -(layer - 1) * LAYER - row * 20 - 14
			for side = 0, 3 do
				for col = 0, 2 do
					local id = layer * 1000 + row * 100 + side * 10 + col
					local ore = hash(id, 1) > 0.78
					local out = hash(id, 2) * 5
					local turn = CFrame.Angles(0, math.rad(side * 90), 0)
					K.solid(folder, "Wall", "Block", Vector3.new(19, 20, 12), turn * CFrame.new((col - 1) * 19, y, SHAFT + 6 + out), c[1]:Lerp(c[2], hash(id, 3)))
					if ore then
						for k = 0, 2 do
							local size = 2.5 + hash(id + k, 4) * 3
							K.solid(folder, "Ore", "Block", Vector3.new(size, size, 3), turn * CFrame.new((col - 1) * 19 + (hash(id + k, 5) - 0.5) * 12, y + (hash(id + k, 6) - 0.5) * 13, SHAFT + out), c[3], Enum.Material.Neon)
						end
					end
				end
			end
		end
	end
	-- the last floor: a plate of bedrock with a glowing crack star
	s.Plate = K.solid(folder, "Plate", "Block", Vector3.new(80, 8, 80), CFrame.new(0, BOTTOM - 6, 0), rgb(34, 33, 42))
	for i = 1, 14 do
		s.Crack[i] = K.newPart(folder, "Crack", "Block", rgb(255, 150, 60))
	end
	s.PlateGlow = K.newCard(folder, "glow", 2)
	-- drill: stacked discs with spiral ribs
	s.Drill = {}
	for i = 0, 6 do
		s.Drill[i + 1] = K.newPart(folder, "Drill", "Cylinder", if i % 2 == 1 then rgb(255, 200, 50) else rgb(60, 62, 74), Enum.Material.Metal)
	end
	for i = 1, 16 do
		s.Ribs[i] = K.newPart(folder, "Rib", "Block", rgb(255, 245, 210))
	end
	s.Spark = K.newCard(folder, "glow", 2)
	for i = 1, 46 do
		s.Chunks[i] = K.newPart(folder, "Chunk", "Block", rgb(120, 122, 130), Enum.Material.SmoothPlastic)
	end
	s.Lava = K.newPart(folder, "Lava", "Block", rgb(255, 110, 20))
	s.LavaGlow = K.newCard(folder, "glow", 2)
	s.Column = K.newPart(folder, "Column", "Cylinder", rgb(255, 190, 80))
	s.Shaft = K.newCard(folder, "shaft", 2)
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local y = tip(t)
	local boom = t >= T.APEX

	-- the drill eats its way down and bursts on the bedrock
	local spin = t * 26
	for i, p in s.Drill do
		local d = 2 + i * 1.7
		K.put(p, CFrame.new(0, y + i * 2.6, 0) * K.UPRIGHT, Vector3.new(2.7, d, d), nil, if flying and not boom then 1 else 0)
	end
	for i, p in s.Ribs do
		local h = i / #s.Ribs * 18
		local a = spin + i * 0.75
		local r = 1.4 + h * 0.34
		K.put(p, CFrame.new(math.cos(a) * r, y + h + 1.4, math.sin(a) * r) * CFrame.Angles(0, -a, 0.4), Vector3.new(1.2, 1.2, 3.4), nil, if flying and not boom then 1 else 0)
	end
	K.glow(s.Spark, view.Cam, Vector3.new(0, y, 0), 60 + 14 * math.sin(t * 50), 60, view.Magic, if flying and not boom then 0.9 else 0)

	-- rubble thrown up past the camera while it drills, in the colours of the current layer
	local layer = LAYERS[math.clamp(math.floor(-y / LAYER) + 1, 1, #LAYERS)]
	for i, p in s.Chunks do
		local life = (t * (1 + hash(i, 11) * 0.7) + hash(i, 12)) % 1
		local a, r = hash(i, 13) * math.pi * 2, 4 + hash(i, 14) * 6
		local size = 0.8 + hash(i, 15) * 1.8
		local h = y + life * 60 - 6
		if flying and t >= T.RAYS then -- carried by the eruption
			h = lavaTop(t) + 8 + hash(i, 16) * 60 * (1 - life)
		end
		local on = flying and (not boom or t >= T.RAYS) and h < 2
		K.put(p, CFrame.new(math.cos(a) * r, h, math.sin(a) * r) * CFrame.Angles(t * 7 + i, t * 5, i), Vector3.new(size, size, size), if i % 4 == 0 then layer[3] else layer[1]:Lerp(layer[2], hash(i, 17)), if on then 1 else 0)
	end

	-- bedrock cracks open under the letters
	local crack = K.outBack(span(t, T.APEX, T.APEX + 0.5))
	local more = smooth(span(t, T.APEX + 0.6, T.RAYS))
	for i, p in s.Crack do
		local a = i / #s.Crack * math.pi * 2 + hash(i, 21) * 0.3
		local len = (12 + hash(i, 22) * 16) * crack + 14 * more
		K.put(p, CFrame.new(math.cos(a) * len / 2, BOTTOM - 1.8, math.sin(a) * len / 2) * CFrame.Angles(0, -a, 0), Vector3.new(len, 0.8, 1 + 2.6 * more), view.Magic:Lerp(K.WHITE, 0.3 + 0.2 * math.sin(t * 20)), if boom and t < T.IMPACT then 1 else 0)
	end
	K.placeCard(s.PlateGlow, K.Origin * CFrame.new(0, BOTTOM - 0.8, 0) * CFrame.Angles(math.rad(90), 0, 0), 90 * crack + 60 * more, 90 * crack + 60 * more, view.Magic, if boom and t < T.IMPACT then 0.9 else 0)
	s.Plate.Transparency = if t >= T.RAYS then 1 else 0

	-- eruption: lava races up the tunnel behind the camera's feet
	local top = lavaTop(t)
	local up = if t >= T.RAYS and t < T.IMPACT then 1 else 0
	K.put(s.Lava, CFrame.new(0, top - 20 + math.sin(t * 20), 0) * CFrame.Angles(0, t, 0), Vector3.new(76, 40, 76), rgb(255, 110, 20):Lerp(view.Magic, 0.25), up)
	K.placeCard(s.LavaGlow, K.Origin * CFrame.new(0, top + 3, 0) * CFrame.Angles(math.rad(90), 0, 0), 120, 120, rgb(255, 220, 120), up)
	K.placeBeam(s.Column, 0, 0, top, top + 70, 7 + math.sin(t * 34), K.WHITE, up)
	K.placeShaft(s.Shaft, view.Cam, 0, 0, top, top + 130, 40, view.Magic, up)
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local start = Vector3.new(0, 1.6, -13)
	local turn = smooth(span(t, T.LAUNCH, T.RAYS)) * math.pi * 1.5
	-- above the drill, looking down at it; then low over the cracked bedrock; then backwards up the tunnel
	local y = tip(t - 0.07)
	local into = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.8))
	local r = lerp(13, 21, into)
	local hold = smooth(span(t, T.APEX - 0.5, T.APEX + 0.7))
	local h = lerp(lerp(1.6, y + 24, into), BOTTOM + 46, hold)
	local rise = span(t, T.RAYS - 0.1, T.IMPACT)
	h = lerp(h, 34, smooth(rise) ^ 0.9)
	local pos = Vector3.new(-math.sin(turn) * r, h, -math.cos(turn) * r)
	local look = Vector3.new(0, lerp(lerp(5.4, y + 5, into), BOTTOM, hold), 0)
	look = look:Lerp(Vector3.new(0, h - 45, 0), smooth(span(t, T.RAYS - 0.1, T.RAYS + 0.5)))
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.5)))
	return pos, look, lerp(46, 80, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))), math.sin(span(t, T.LAUNCH, T.IMPACT) * math.pi * 2) * 0.25
end

return Theme
