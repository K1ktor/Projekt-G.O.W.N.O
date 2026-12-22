--!nonstrict
-- Legends, "Stairway to Olympus": marble steps rise out of golden clouds, we run up between columns and lightning, a
-- thunderbolt throws two giant gates open and a colossal trophy cup stands behind them in the rarity colour. Then the
-- cup tips over and a wave of liquid gold chases us all the way down the stairs.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local STEPS = 34
local DEEP, HIGH = 11, 5.5 -- one step
local FOOT = 20 -- where the stairs start
local TOP = STEPS * HIGH -- height of the terrace with the gates
local EDGE = FOOT + STEPS * DEEP + 6 -- front edge of the terrace
local GATE = EDGE + 42
local CUP = GATE + 175
local OPEN = T.APEX - 0.5 -- the thunderbolt hits the gates

local MARBLE, MARBLE2 = rgb(126, 118, 156), rgb(98, 90, 132)
local GOLD, GOLD2 = rgb(212, 136, 22), rgb(158, 88, 18)
local LIQUID = rgb(236, 142, 10)
local SHINY = rgb(244, 182, 60)

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(16, 18, 62), rgb(34, 34, 98), rgb(84, 54, 120), rgb(190, 96, 88), rgb(214, 128, 66), rgb(80, 44, 74) },
	SkyRoof = { rgb(8, 10, 42), rgb(12, 14, 52), rgb(16, 18, 62) },
	Ambient = rgb(168, 150, 150),
	Disc = rgb(36, 22, 62),
	DiscGlow = rgb(255, 180, 70),
	Back = { rgb(150, 96, 40), rgb(255, 196, 80) },
	Confetti = { rgb(255, 200, 60), rgb(255, 240, 200), rgb(255, 150, 40) },
	Mist = { rgb(120, 84, 84), rgb(160, 110, 90), rgb(190, 140, 100) },
	HaloColor = rgb(255, 190, 60),
	Magic = { rgb(220, 200, 180), rgb(255, 170, 60), rgb(255, 200, 60) },
	LaunchFlash = 0.7,
	ApexFlash = 0.45,
	Shakes = { { T.LAUNCH, 1.2, 0.7 }, { T.LAUNCH + 0.9, 0.5, 0.35 }, { T.LAUNCH + 1.6, 0.6, 0.35 }, { OPEN, 1.4, 0.5 }, { T.APEX, 1.4, 0.7 }, { T.RAYS + 0.45, 0.8, 1.4 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 0.9, 0.9 },
		{ T.LAUNCH, "Boom", 0.8, 0.8 },
		{ T.LAUNCH + 0.2, "Build", 0.7, 0.8 },
		{ T.LAUNCH + 0.5, "Build", 0.7, 0.9 },
		{ T.LAUNCH + 0.8, "Build", 0.7, 1 },
		{ T.LAUNCH + 0.9, "Zap", 0.9, 0.7 },
		{ T.LAUNCH + 1.1, "Build", 0.7, 1.1 },
		{ T.LAUNCH + 1.4, "Build", 0.7, 1.2 },
		{ T.LAUNCH + 1.6, "Zap", 0.9, 0.8 },
		{ T.LAUNCH + 1.85, "Land", 0.9, 0.6 },
		{ OPEN, "Explosion", 0.8, 0.9 },
		{ OPEN, "Zap", 1, 0.6 },
		{ OPEN + 0.1, "CrateOpen", 0.9, 0.6 },
		{ T.APEX, "RebirthBoom", 1, 1 },
		{ T.APEX + 0.2, "WinLegendary", 0.7, 1 },
		{ T.RAYS, "CargoUnload", 0.8, 0.6 },
		{ T.RAYS + 0.4, "Explosion", 0.7, 0.6 },
		{ T.RAYS + 0.5, "Coins", 0.9, 0.8 },
		{ T.RAYS + 0.9, "Coins", 0.9, 0.9 },
		{ T.RAYS + 1.1, "Whoosh", 0.8, 0.7 },
		{ T.RAYS + 1.3, "Coins", 1, 1 },
	},
}

-- smooth way through a list of { time, value, value, ... }
local function fly(keys: { { any } }, t: number): ...any
	local n = #keys
	local i = 1
	while i < n - 1 and t >= keys[i + 1][1] do
		i += 1
	end
	local a, b = keys[i], keys[i + 1]
	local d = b[1] - a[1]
	local u = math.clamp((t - a[1]) / d, 0, 1)
	local out = {}
	for c = 2, #a do
		local ma = if i > 1 then (b[c] - keys[i - 1][c]) / (b[1] - keys[i - 1][1]) else a[c] * 0
		local mb = if i + 1 < n then (keys[i + 2][c] - a[c]) / (keys[i + 2][1] - a[1]) else a[c] * 0
		out[c - 1] = a[c] * (2 * u ^ 3 - 3 * u ^ 2 + 1) + ma * (d * (u ^ 3 - 2 * u ^ 2 + u)) + b[c] * (3 * u ^ 2 - 2 * u ^ 3) + mb * (d * (u ^ 3 - u ^ 2))
	end
	return table.unpack(out)
end

-- top of the stairs at z
local function ground(z: number): number
	return math.clamp((z - FOOT) / DEEP, 0, STEPS) * HIGH
end
-- when something at step i (may be a fraction) comes out of the clouds
local function rise(i: number): number
	return T.LAUNCH + 0.12 + 2.0 * (i / STEPS) ^ 0.8
end

-- the cup as a stack of discs: height, radius
local PROFILE = {
	{ 0, 26, 7 }, { 7, 21, 6 }, { 13, 9, 7 }, { 20, 6, 12 }, { 32, 10, 5 }, { 37, 18, 6 }, { 43, 25, 7 }, { 50, 30, 8 },
	{ 58, 33.5, 10 }, { 68, 35.5, 10 }, { 78, 37, 12 }, { 90, 40, 5 },
}

local function bolt(folder: Instance): any
	local b = { Glow = K.newCard(folder, "glow", 1.4) }
	for i = 1, 6 do
		b[i] = K.newPart(folder, "Bolt", "Block", rgb(255, 226, 90))
	end
	return b
end
-- chunky zigzag from the sky to a point
local function strike(b: any, cam: CFrame, t: number, at: number, to: Vector3, width: number)
	local u = t - at
	local on = if u >= 0 and u < 0.34 then (if u > 0.12 and u < 0.17 then 0.3 else 1) else 0
	local from = to + V(to.X * 0.5, 190, 40)
	local last = from
	for i = 1, 6 do
		local k = i / 6
		local p = from:Lerp(to, k)
		if i < 6 then
			p += V((if i % 2 == 0 then 1 else -1) * 17, 0, 0)
		end
		local d = p - last
		K.put(b[i], CFrame.new((p + last) / 2) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X)), V(d.Magnitude + width * 0.7, width * (1.3 - k * 0.6), 3), nil, on)
		last = p
	end
	K.glow(b.Glow, cam, to, 90, 90, rgb(255, 220, 120), on * 0.7)
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { World = {}, Steps = {}, Columns = {}, Clouds = {}, Doors = {} }
	local function still(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): any
		local p = K.solid(folder, name, shape, size, cf, color, material)
		table.insert(s.World, { Part = p, Color = color })
		return p
	end
	-- a round square under the crate
	still("Plaza", "Cylinder", V(4, 84, 84), CFrame.new(0, -3.4, 2) * K.UPRIGHT, GOLD2)
	still("Plaza", "Cylinder", V(3, 70, 70), CFrame.new(0, -2.6, 2) * K.UPRIGHT, rgb(84, 76, 116))
	for i = 1, STEPS do
		s.Steps[i] = { K.newPart(folder, "Step", "Block", MARBLE, Enum.Material.SmoothPlastic), K.newPart(folder, "StepTrim", "Block", GOLD, Enum.Material.SmoothPlastic), K.newPart(folder, "Flow", "Block", LIQUID, Enum.Material.SmoothPlastic) }
	end
	for i = 1, 22 do
		s.Columns[i] = {
			Shaft = K.newPart(folder, "Column", "Cylinder", MARBLE, Enum.Material.SmoothPlastic),
			Foot = K.newPart(folder, "Column", "Block", MARBLE2, Enum.Material.SmoothPlastic),
			Head = K.newPart(folder, "Column", "Block", GOLD, Enum.Material.SmoothPlastic),
			Bowl = K.newPart(folder, "Bowl", "Cylinder", GOLD2, Enum.Material.SmoothPlastic),
			Fire = K.newPart(folder, "Fire", "Ellipsoid", rgb(255, 130, 30)),
			Core = K.newPart(folder, "Fire", "Ellipsoid", rgb(255, 230, 110)),
		}
	end
	-- sea of clouds, and a few banks along the stairs
	for i = 1, 86 do
		local side = if i % 2 == 0 then 1 else -1
		local z = -60 + hash(i, 1) * 640
		local x = side * (60 + hash(i, 2) ^ 1.3 * 420)
		local y = -34 + math.max(0, ground(z)) * 0.82 - math.abs(x) * 0.12 + hash(i, 3) * 26
		if i > 66 then -- low ones hide the feet of the stairs
			x, y = side * hash(i, 2) * 70, ground(z) - 44
		end
		local w = 60 + hash(i, 4) * 90
		local tint = rgb(196, 126, 96):Lerp(rgb(138, 78, 112), hash(i, 5))
		local p = still("Cloud", "Ellipsoid", V(w, w * 0.36, w * 0.7), CFrame.new(x, y, z), tint)
		s.World[#s.World].Cloud = true
		s.Clouds[i] = p
	end
	-- small temples on floating rocks far out
	for i, at in { V(-190, 40, 210), V(210, 96, 300), V(-250, 170, 430), V(280, 10, 120) } do
		local cf = CFrame.new(at) * CFrame.Angles(0, if at.X < 0 then -0.5 else 0.5, 0)
		still("Rock", "Ellipsoid", V(96, 50, 74), cf * CFrame.new(0, -14, 0), rgb(150, 110, 130))
		still("Temple", "Block", V(76, 6, 54), cf * CFrame.new(0, 11, 0), MARBLE)
		for k = 0, 3 do
			still("Temple", "Cylinder", V(32, 7, 7), cf * CFrame.new(-28 + k * 18.7, 30, -20) * K.UPRIGHT, MARBLE)
		end
		still("Temple", "Block", V(56, 32, 24), cf * CFrame.new(0, 30, 8), MARBLE2)
		for k = 0, 2 do
			still("Temple", "Block", V(76 - k * 24, 6, 54), cf * CFrame.new(0, 49 + k * 6, 0), if k == 0 then GOLD else MARBLE)
		end
	end
	-- terrace, gate posts and roof
	s.Terrace = {
		{ K.newPart(folder, "Terrace", "Block", MARBLE, Enum.Material.SmoothPlastic), V(250, 20, 300), V(0, TOP - 10, EDGE + 150) },
		{ K.newPart(folder, "Terrace", "Block", GOLD, Enum.Material.SmoothPlastic), V(252, 3, 302), V(0, TOP - 4, EDGE + 150) },
	}
	for side = -1, 1, 2 do
		for _, p in { { "Cylinder", V(100, 20, 20), V(side * 54, TOP + 50, GATE), MARBLE }, { "Block", V(27, 9, 27), V(side * 54, TOP + 4, GATE), GOLD }, { "Block", V(27, 9, 27), V(side * 54, TOP + 100, GATE), GOLD } } do
			table.insert(s.Terrace, { K.newPart(folder, "GatePost", p[1] :: any, p[4] :: any, Enum.Material.SmoothPlastic), p[2], p[3], p[1] == "Cylinder" })
		end
	end
	for k = 0, 3 do
		table.insert(s.Terrace, { K.newPart(folder, "GateRoof", "Block", if k % 2 == 0 then MARBLE else GOLD, Enum.Material.SmoothPlastic), V(146 - k * 38, 11, 30), V(0, TOP + 110 + k * 10, GATE) })
	end
	for _, p in s.Terrace do
		p[5] = p[1].Color
	end
	-- two doors: panel, frame, four squares, handle
	for d = 1, 2 do
		local door = {}
		local function add(size: Vector3, at: Vector3, color: Color3)
			table.insert(door, { K.newPart(folder, "Door", "Block", color, Enum.Material.SmoothPlastic), size, at })
		end
		add(V(43, 94, 4), V(0, 0, 0), GOLD2)
		add(V(4, 94, 6), V(-19.5, 0, 0), GOLD)
		add(V(4, 94, 6), V(19.5, 0, 0), GOLD)
		for k = 0, 3 do
			add(V(43, 4, 6), V(0, -45 + k * 30, 0), GOLD)
		end
		for k = 0, 2 do
			add(V(22, 17, 6), V(0, -30 + k * 30, 0), SHINY)
		end
		add(V(4, 14, 10), V(13, -4, 0), rgb(255, 240, 190))
		s.Doors[d] = door
	end
	s.Gap = K.newCard(folder, "glow", 1.6)
	-- the trophy
	s.Cup = {}
	for i, p in PROFILE do
		s.Cup[i] = K.newPart(folder, "Cup", "Cylinder", if i == 12 or i == 5 or i == 2 then SHINY else GOLD, Enum.Material.SmoothPlastic)
	end
	s.CupInside = K.newPart(folder, "CupInside", "Cylinder", LIQUID)
	s.Handles = {}
	for i = 1, 16 do
		s.Handles[i] = K.newPart(folder, "Handle", "Cylinder", GOLD, Enum.Material.SmoothPlastic)
	end
	s.Star = {}
	for i = 1, 10 do
		s.Star[i] = K.newPart(folder, "Star", "Block", K.WHITE)
	end
	s.Band = K.newPart(folder, "Band", "Cylinder", K.WHITE)
	s.Halo = {}
	for i = 1, 36 do
		s.Halo[i] = K.newPart(folder, "Halo", "Block", K.WHITE)
	end
	s.Rays = {}
	for i = 1, 16 do
		s.Rays[i] = K.newCard(folder, "ray", 1.3)
	end
	s.CupGlow = K.newCard(folder, "glow", 1.4)
	s.Bolts = { bolt(folder), bolt(folder), bolt(folder) }
	-- liquid gold: the stream out of the cup and the front of the wave
	s.Stream, s.Wave = {}, {}
	s.Pool = K.newPart(folder, "Pool", "Block", LIQUID, Enum.Material.SmoothPlastic)
	for i = 1, 9 do
		s.Stream[i] = K.newPart(folder, "Stream", "Block", LIQUID, Enum.Material.SmoothPlastic)
	end
	for i = 1, 36 do
		s.Wave[i] = K.newPart(folder, "Wave", "Ellipsoid", if i % 3 == 0 then SHINY else LIQUID, Enum.Material.SmoothPlastic)
	end
	s.Shown = false
	for _, w in s.World do
		w.Part.Transparency = 1
	end
	return s
end

local CHASE = { { T.RAYS + 0.35, CUP - 150 }, { T.RAYS + 0.6, 400 }, { T.RAYS + 1.1, 214 }, { T.RAYS + 1.6, 64 }, { T.IMPACT - 0.02, 2 } }
-- front of the gold wave: z of its edge, runs from the cup down to the crate
local function waveZ(t: number): number
	return (fly(CHASE, t))
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local inside = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local on = if inside then 1 else 0
	local final = view.Reveal >= 0
	local magic = view.Magic
	local flood = if t >= T.APEX then smooth(span(t, T.APEX, T.APEX + 0.5)) else 0
	-- evening falls for the last picture, so the influencer is the brightest thing in it
	local dim = if final then 0.52 else 0
	local NIGHT = rgb(34, 22, 62)
	local key = if final then 2 elseif inside then 1 + flood * 0.5 else 0
	if s.Key ~= key then
		s.Key = key
		for _, w in s.World do
			w.Part.Transparency = 1 - on
			local c = if w.Cloud then w.Color:Lerp(magic, flood * (if final then 0.15 else 0.5)) else w.Color:Lerp(magic, if final then 0 else flood * 0.2)
			w.Part.Color = c:Lerp(NIGHT, dim)
		end
	end

	-- steps shoot up out of the clouds one after another; the gold runs over them on the way back
	local wave = waveZ(t)
	local running = t >= T.RAYS + 0.35
	for i, st in s.Steps do
		local z = FOOT + (i - 0.5) * DEEP
		local u = span(t, rise(i) - 0.02, rise(i) + 0.36)
		local y = lerp(-70, 0, outBack(u)) + i * HIGH
		local show = if u > 0 then on else 0
		K.put(st[1], CFrame.new(0, y - 10, z), V(56, 20, DEEP + 0.6), (if i % 2 == 0 then MARBLE else MARBLE2):Lerp(magic, if final then 0 else flood * 0.2):Lerp(NIGHT, dim), show)
		K.put(st[2], CFrame.new(0, y - 1.2, z - DEEP / 2), V(57, 1.6, 1.4), GOLD:Lerp(NIGHT, dim), show)
		local wet = running and wave < z + 4
		local wob = if final then 0 else math.sin(t * 14 + i * 1.3) * 0.7
		K.put(st[3], CFrame.new(math.sin(i * 1.7) * 1.5, y - 2.4 + wob, z - 1.4), V(if final then 26 else 44, 8, DEEP + 2.4), (if i % 2 == 0 then LIQUID else SHINY):Lerp(NIGHT, dim * 1.35), if wet then on else 0)
	end
	-- columns with bowls of fire, lit when we come by
	for i, c in s.Columns do
		local row = math.ceil(i / 2) * 3 - 1
		local side = if i % 2 == 0 then 1 else -1
		local z = FOOT + (row - 0.5) * DEEP
		local u = span(t, rise(row) - 0.12, rise(row) + 0.3)
		local y = row * HIGH + lerp(-90, 0, outBack(u))
		local show = if u > 0 then on else 0
		local x = side * 36
		local tall = 40
		local function paint(base: Color3): Color3
			return base:Lerp(magic, if final then 0 else flood * 0.2):Lerp(NIGHT, dim)
		end
		K.put(c.Shaft, CFrame.new(x, y + tall / 2 - 14, z) * K.UPRIGHT, V(tall + 14, 8, 8), paint(MARBLE), show)
		K.put(c.Foot, CFrame.new(x, y - 8, z), V(13, 20, 13), paint(MARBLE2), show)
		K.put(c.Head, CFrame.new(x, y + tall, z), V(13, 4, 13), paint(GOLD), show)
		K.put(c.Bowl, CFrame.new(x, y + tall + 4, z) * K.UPRIGHT, V(4, 12, 12), paint(GOLD2), show)
		local lit = outBack(span(t, rise(row) + 0.25, rise(row) + 0.5))
		local fl = 1 + 0.16 * math.sin(t * 19 + i * 2)
		local fire = (if t >= T.APEX then magic else rgb(255, 130, 30)):Lerp(NIGHT, dim * 0.5)
		K.put(c.Fire, CFrame.new(x, y + tall + 10 * fl, z) * CFrame.Angles(0, 0, math.sin(t * 13 + i) * 0.12), V(9, 17 * fl, 9) * math.max(lit, 0.01), fire, if lit > 0.02 then show else 0)
		K.put(c.Core, CFrame.new(x, y + tall + 8 * fl, z - 2.4), V(5, 9 * fl, 5) * math.max(lit, 0.01), rgb(255, 230, 110):Lerp(NIGHT, dim * 0.5), if lit > 0.02 then show else 0)
	end

	-- terrace and gates push up through the last clouds
	local up = lerp(-210, 0, outBack(span(t, T.LAUNCH + 1.25, T.LAUNCH + 1.85)))
	local gateOn = if t > T.LAUNCH + 1.2 then on else 0
	for _, p in s.Terrace do
		K.put(p[1], CFrame.new(p[3] + V(0, up, 0)) * (if p[4] == true then K.UPRIGHT else CFrame.new()), p[2], p[5]:Lerp(magic:Lerp(K.BLACK, 0.55), if final then 0 else flood * 0.5):Lerp(NIGHT, dim), gateOn)
	end
	local swing = outBack(span(t, OPEN, OPEN + 0.5)) * math.rad(104) + math.rad(3) * math.sin(span(t, OPEN - 0.5, OPEN) * 40) * (if t < OPEN then 1 else 0)
	for d, door in s.Doors do
		local side = if d == 1 then 1 else -1
		local hinge = CFrame.new(side * 43.5, TOP + up + 47, GATE) * CFrame.Angles(0, side * swing, 0) * CFrame.new(-side * 21.6, 0, 0)
		for _, p in door do
			K.put(p[1], hinge * CFrame.new(p[3].X * -side, p[3].Y, p[3].Z), p[2], nil, gateOn)
		end
	end
	local gap = span(t, OPEN - 0.05, OPEN + 0.4)
	K.glow(s.Gap, view.Cam, V(0, TOP + 45, GATE + 12), 40 + 130 * gap, 150, rgb(255, 226, 150), if gap > 0 and not landed then 0.9 * (1 - span(t, OPEN + 0.3, T.APEX + 0.3)) else 0)

	-- the trophy grows out of the light, then tips over
	local grow = outBack(span(t, T.APEX - 0.18, T.APEX + 0.2))
	local tilt = smooth(span(t, T.RAYS - 0.1, T.RAYS + 0.55)) * math.rad(82) * (if final then 0 else 1)
	local sway = math.sin(t * 5) * 0.03 * span(t, T.APEX + 0.6, T.RAYS)
	local cupOn = if t > T.APEX - 0.18 then on else 0
	-- turns around the front edge of its foot
	local base = CFrame.new(0, TOP, CUP - 24) * CFrame.Angles(-tilt + sway, 0, 0) * CFrame.new(0, 0, 24)
	local size = 1.22 * math.max(grow, 0.01)
	local shine = 0.12 + 0.1 * math.sin(t * 8)
	for i, p in s.Cup do
		local h, r, tall = PROFILE[i][1], PROFILE[i][2], PROFILE[i][3]
		local c = if i == 12 or i == 5 or i == 2 then SHINY else GOLD:Lerp(GOLD2, (i % 3) * 0.16)
		K.put(p, base * CFrame.new(0, (h + tall / 2) * size, 0) * K.UPRIGHT, V(tall * 1.04, r * 2, r * 2) * size, c:Lerp(magic, 0.18), cupOn)
	end
	K.put(s.CupInside, base * CFrame.new(0, 95.4 * size, 0) * K.UPRIGHT, V(0.6, 72, 72) * size, nil, cupOn)
	K.put(s.Band, base * CFrame.new(0, 83.5 * size, 0) * K.UPRIGHT, V(4, 75, 75) * size, magic, cupOn)
	for i, p in s.Handles do
		local side = if i % 2 == 0 then 1 else -1
		local k = math.ceil(i / 2)
		local function at(n: number): Vector3
			local a = math.rad(98 - n * 25)
			return V(side * (31 + math.cos(a) * 25), 62 + math.sin(a) * 23, 0) * size
		end
		local a, b = base * at(k - 1), base * at(k)
		K.line(p, a, b, 7.5 * size, GOLD:Lerp(magic, 0.18), cupOn)
	end
	-- star on the front made of five big points
	for i, p in s.Star do
		local k = math.ceil(i / 2)
		local a = k / 5 * math.pi * 2
		local mirror = if i % 2 == 0 then 1 else -1
		local pop = outBack(span(t, T.APEX + 0.1 + k * 0.05, T.APEX + 0.35 + k * 0.05))
		K.put(p, base * CFrame.new(0, 63 * size, -37.5 * size) * CFrame.Angles(0, 0, a) * CFrame.new(mirror * 2.1 * size, 8 * size, 0) * CFrame.Angles(0, 0, mirror * 0.26), V(5.4 * size, 18 * size, 3) * math.max(pop, 0.01), magic:Lerp(K.WHITE, 0.45 + shine), if pop > 0 then cupOn else 0)
	end
	-- halo and rays behind it flood the sky with the rarity colour
	local haloOn = if t >= T.APEX and not landed then 1 - 0.6 * span(t, T.RAYS, T.RAYS + 0.8) else 0
	local center = V(0, TOP + 96, CUP + 60)
	local ring = outBack(span(t, T.APEX + 0.05, T.APEX + 0.5))
	for i, p in s.Halo do
		local a = i / #s.Halo * math.pi * 2 + t * 0.5
		local long = if i % 3 == 0 then 30 else 13
		local r = 112 * ring + long / 2
		K.put(p, CFrame.new(center) * CFrame.Angles(0, 0, a) * CFrame.new(0, r, 0), V(if i % 3 == 0 then 9 else 12, long, 4), if i % 3 == 0 then magic:Lerp(K.WHITE, 0.35) else magic, haloOn)
	end
	for i, c in s.Rays do
		local len = 420 * outCubic(span(t, T.APEX, T.APEX + 0.5))
		local a = i / #s.Rays * math.pi * 2 + t * 0.22
		K.placeCard(c, K.Origin * CFrame.new(center + V(0, 0, 30)) * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2 + 30, 0), if i % 2 == 0 then 110 else 60, len, if i % 2 == 0 then magic else magic:Lerp(GOLD, 0.6), haloOn * 0.9)
	end
	K.glow(s.CupGlow, view.Cam, center + V(0, 0, 20), 620 * ring, 620 * ring, magic, haloOn * 0.55)

	strike(s.Bolts[1], view.Cam, t, T.LAUNCH + 0.9, V(74, 60, 190), 9)
	strike(s.Bolts[2], view.Cam, t, T.LAUNCH + 1.6, V(-84, 130, 330), 10)
	strike(s.Bolts[3], view.Cam, t, OPEN - 0.04, V(0, TOP + 60, GATE - 14), 14)

	-- liquid gold: out of the cup, over the terrace, down the stairs
	local pour = span(t, T.RAYS + 0.3, T.RAYS + 0.55)
	local lip = base * V(0, 96 * size, -36 * size)
	for i, p in s.Stream do
		local a, b = (i - 1) / #s.Stream, i / #s.Stream
		local function at(k: number): Vector3
			return V(math.sin(t * 9 + k * 4) * 1.5, lerp(lip.Y, TOP + 2, k * k), lip.Z - 34 * k)
		end
		local p1, p2 = at(a), at(math.min(b, math.max(a, pour)))
		local d = p2 - p1
		K.put(p, CFrame.new((p1 + p2) / 2) * CFrame.Angles(math.atan2(-d.Y, -d.Z), 0, 0), V(62 - 10 * a, 12, d.Magnitude + 6), if i % 2 == 0 then LIQUID else SHINY, if pour > a and not landed then 1 else 0)
	end
	local far = math.max(wave, EDGE - 8)
	K.put(s.Pool, CFrame.new(0, TOP + 1.5, (far + CUP - 90) / 2), V(60, 7, CUP - 90 - far), LIQUID:Lerp(NIGHT, dim * 0.8), if running and far < CUP - 100 then 1 else 0)
	for i, p in s.Wave do
		local tier = i % 3 -- 0 rolls in front, the others pile up behind it
		local x = ((i - 0.5) / #s.Wave - 0.5) * 62 + math.sin(t * 7 + i * 2) * 3
		local z = wave + tier * 11
		local r = 17 + hash(i, 9) * 9 + tier * 3
		local hop = math.abs(math.sin(t * 10 + i * 1.9)) * 8
		local calm = if wave < FOOT then span(wave, 0, FOOT) else 1
		K.put(p, CFrame.new(x, ground(z) + 2 + (hop + tier * 11) * calm, z) * CFrame.Angles(t * 8 + i, 0, 0), V(r * 1.15, r, r * 1.2), nil, if running and not landed then 1 else 0)
	end
end

local function above(z: number, h: number): number
	return ground(z) + h
end
local WAY = {
	{ T.LAUNCH, V(0, 1.6, -13), V(0, 5.4, 0), 46, 0 },
	{ T.LAUNCH + 0.4, V(7, 9, -22), V(0, 12, 40), 70, -0.08 },
	{ T.LAUNCH + 0.95, V(-13, above(48, 15), 48), V(4, above(130, 14), 130), 80, 0.16 },
	{ T.LAUNCH + 1.5, V(13, above(150, 13), 150), V(-3, above(250, 22), 250), 80, -0.16 },
	{ T.LAUNCH + 2.1, V(-5, above(258, 16), 258), V(0, TOP + 34, GATE), 74, 0.06 },
	{ T.APEX - 0.3, V(0, above(350, 20), 350), V(0, TOP + 44, GATE), 68, 0 },
	{ T.APEX + 0.15, V(0, TOP + 24, GATE + 8), V(0, TOP + 62, CUP), 72, 0 },
	{ T.APEX + 0.8, V(12, TOP + 20, GATE + 16), V(0, TOP + 60, CUP), 72, 0.04 },
	{ T.RAYS, V(-9, TOP + 22, GATE + 6), V(0, TOP + 60, CUP), 74, -0.03 },
	{ T.RAYS + 0.5, V(-6, above(320, 28), 320), V(0, TOP + 34, GATE + 20), 78, 0.06 },
	{ T.RAYS + 1.1, V(8, above(150, 26), 150), V(0, above(240, 14), 240), 84, -0.12 },
	{ T.RAYS + 1.6, V(2, 20, 6), V(0, 14, 70), 80, 0.05 },
	{ T.IMPACT, V(0, 6, -23), V(0, 5, 0), 60, 0 },
}

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local pos, look, fov, roll = fly(WAY, t)
	if aspect < 1 then -- phones: further back, so that the cup and its handles fit
		local k = smooth(span(t, T.LAUNCH + 1.6, T.APEX)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.6)))
		pos -= V(0, 18 * k, 60 * k)
	end
	return pos, look, fov, roll
end

return Theme
