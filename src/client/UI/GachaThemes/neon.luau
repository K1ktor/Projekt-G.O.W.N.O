--!nonstrict
-- Neon Crate, "Bass drop": the biggest rave in town. A disco ball rolls out of the crate down an avenue of equalizer
-- towers with a dancing crowd, climbs over the city, fires its lasers, everything goes silent... and then the drop.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, lerp, hash = K.span, K.smooth, K.outCubic, K.lerp, K.hash

local rgb = Color3.fromRGB
local BEAT = 60 / 128 -- the music runs at 128 bpm and a beat falls exactly on APEX
local ROWS, LEVELS, STEP = 14, 8, 24 -- towers per side, lamps per tower, distance between towers
local LAMP = 6.6 -- height of one lamp
local HUSH = T.RAYS - 0.45 -- the silence before the drop
local CYAN, PINK, YELLOW, BLUE = rgb(30, 210, 235), rgb(240, 40, 160), rgb(250, 200, 40), rgb(70, 70, 240)
local PARTY = { CYAN, PINK, YELLOW, BLUE }
local UNLIT = rgb(30, 20, 58)

local Theme = {
	Crate = false,
	SkyWall = { rgb(10, 6, 34), rgb(20, 10, 60), rgb(48, 16, 98), rgb(130, 28, 130), rgb(60, 14, 90), rgb(14, 8, 34) },
	SkyRoof = { rgb(5, 4, 20), rgb(8, 6, 28), rgb(12, 8, 42) },
	Ambient = rgb(130, 110, 180),
	Disc = rgb(40, 14, 78),
	DiscGlow = rgb(200, 40, 190),
	Back = { rgb(30, 130, 190), rgb(190, 30, 140) },
	Confetti = { CYAN, PINK, YELLOW },
	HaloColor = CYAN,
	Mist = { rgb(20, 10, 48), rgb(26, 12, 58), rgb(34, 14, 70) },
	Magic = { CYAN, BLUE, PINK },
	Shakes = {
		{ T.LAUNCH, 1.1, 0.7 }, { T.APEX, 1.8, 0.6 }, { T.RAYS, 1.8, 0.4 },
		{ T.RAYS + BEAT, 1.2, 0.35 }, { T.RAYS + BEAT * 2, 1.4, 0.35 }, { T.RAYS + BEAT * 3, 1.6, 0.35 },
	},
	Sounds = {
		{ T.LAUNCH, "Boom", 1, 0.8 },
		{ T.LAUNCH + 0.05, "MegaphoneBlast", 0.6, 0.8 },
		{ T.APEX - BEAT * 5, "HeavyHit", 0.6, 0.6 },
		{ T.APEX - BEAT * 4, "HeavyHit", 0.6, 0.65 },
		{ T.APEX - BEAT * 3, "HeavyHit", 0.7, 0.7 },
		{ T.APEX - BEAT * 2.5, "BeamCharge", 0.7, 1.2 },
		{ T.APEX - BEAT * 2, "HeavyHit", 0.7, 0.8 },
		{ T.APEX - BEAT, "HeavyHit", 0.8, 0.9 },
		{ T.APEX, "BeamFire", 0.9, 1.1 },
		{ T.APEX + 0.05, "Explosion", 0.7, 0.9 },
		{ T.APEX + BEAT, "Zap", 0.6, 0.9 },
		{ T.APEX + BEAT * 2, "Zap", 0.6, 1.1 },
		{ HUSH, "Whoosh", 0.6, 0.5 },
		{ T.RAYS, "RebirthBoom", 1, 0.7 },
		{ T.RAYS + BEAT, "Boom", 0.9, 0.7 },
		{ T.RAYS + BEAT * 2, "Boom", 0.9, 0.75 },
		{ T.RAYS + BEAT * 3, "Boom", 1, 0.8 },
	},
}

-- how hard the music hits: 1 on the beat, falling to 0 before the next one
local function kick(t: number): number
	local b = ((t - (if t >= T.RAYS and t < T.IMPACT then T.RAYS else T.APEX)) / BEAT) % 1
	return (1 - b) ^ 2
end
-- 0 in the silence before the drop
local function volume(t: number): number
	if t >= T.RAYS then
		return 1
	end
	return 1 - smooth(span(t, HUSH, HUSH + 0.2)) * 0.95
end
-- equalizer level 0..1 of bar i
local function level(t: number, i: number): number
	local b = math.floor((t - T.APEX) / BEAT * 2) -- twice per beat
	local now, before = hash(i, b % 97 + 1), hash(i, (b - 1) % 97 + 1)
	local u = ((t - T.APEX) / BEAT * 2) % 1
	local v = lerp(before, now, outCubic(math.min(1, u * 2.5)))
	return math.clamp((0.18 + 0.6 * v + 0.3 * kick(t)) * volume(t), 0.06, 1)
end

-- the disco ball: rolls down the avenue, comes back high over the crate, falls on it
local function ball(t: number): (Vector3, number)
	local roll = smooth(span(t, T.LAUNCH, T.LAUNCH + 1.9))
	local climb = smooth(span(t, T.LAUNCH + 1.5, T.APEX + 0.1))
	local z = lerp(150 * roll, 0, climb)
	local y = 6 + 5 * math.sin(span(t, T.LAUNCH, T.LAUNCH + 0.5) * math.pi) + 3 * kick(t) * (1 - climb) + 112 * climb
	local r = lerp(lerp(2, 5.5, K.outBack(span(t, T.LAUNCH, T.LAUNCH + 0.4))), 25, climb)
	r *= 1 + 0.12 * smooth(span(t, HUSH, T.RAYS)) -- holds its breath
	local fall = span(t, T.RAYS, T.IMPACT - 0.05)
	y = lerp(y, 6, fall * fall)
	r = lerp(r, 7, fall)
	return Vector3.new(0, y, z), r
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Lamps = {}, Bars = {}, Caps = {}, Tiles = {}, Crowd = {}, Cones = {}, Mirrors = {}, Lasers = {}, Hoops = {} }
	K.solid(folder, "Ground", "Block", Vector3.new(1600, 2, 1600), CFrame.new(0, -4, 0), rgb(24, 12, 54), Enum.Material.Neon)
	-- the avenue: two rows of equalizer towers
	for row = 1, ROWS do
		for side = -1, 1, 2 do
			for k = 1, LEVELS do
				table.insert(s.Lamps, { P = K.newPart(folder, "Lamp", "Block", UNLIT), X = side * 30, Z = -4 + row * STEP, Row = row, K = k, I = row * 2 + side })
			end
		end
	end
	-- the city behind it: big bars with a bright top
	for i = 1, 44 do
		s.Bars[i] = K.newPart(folder, "Bar", "Block", rgb(44, 24, 88), Enum.Material.SmoothPlastic)
		s.Caps[i] = K.newPart(folder, "Cap", "Block", PARTY[i % 4 + 1])
	end
	-- the road is a dance floor
	for row = 1, 15 do
		for col = 1, 4 do
			local p = K.solid(folder, "Tile", "Block", Vector3.new(8.4, 1, 21), CFrame.new((col - 2.5) * 9, -0.9, 24 + row * 22), UNLIT, Enum.Material.Neon)
			table.insert(s.Tiles, { P = p, I = row * 4 + col, Row = row, Col = col })
		end
	end
	-- a happy crowd with glow sticks
	for i = 1, 36 do
		local skin = ({ rgb(240, 190, 150), rgb(150, 96, 66), rgb(255, 214, 90) })[i % 3 + 1]
		s.Crowd[i] = {
			Body = K.newPart(folder, "Body", "Block", PARTY[i % 4 + 1]:Lerp(K.BLACK, 0.35), Enum.Material.SmoothPlastic),
			Head = K.newPart(folder, "Head", "Block", skin, Enum.Material.SmoothPlastic),
			Stick = K.newPart(folder, "Stick", "Block", PARTY[(i + 1) % 4 + 1]),
		}
	end
	-- two walls of speakers next to the crate
	for side = -1, 1, 2 do
		for k = 0, 1 do
			K.solid(folder, "Speaker", "Block", Vector3.new(15, 14, 10), CFrame.new(side * 24, 6.5 + k * 14.5, 34) * CFrame.Angles(0, side * 0.35, 0), rgb(34, 28, 56))
			for ring = 1, 2 do
				table.insert(s.Cones, { P = K.newPart(folder, "Cone", "Cylinder", if ring == 1 then CYAN else rgb(16, 12, 30), if ring == 1 then nil else Enum.Material.SmoothPlastic), CF = CFrame.new(side * 24, 6.5 + k * 14.5, 34) * CFrame.Angles(0, side * 0.35, 0), Ring = ring, K = k })
			end
		end
	end
	-- the ball: a dark globe covered with mirrors
	s.Globe = K.newPart(folder, "Globe", "Ball", rgb(70, 60, 110), Enum.Material.SmoothPlastic)
	for lat = -4, 4 do
		local a = lat / 4.6 * math.pi / 2
		local n = math.max(4, math.floor(math.cos(a) * 15 + 0.5))
		for k = 1, n do
			table.insert(s.Mirrors, { P = K.newPart(folder, "Mirror", "Block", K.WHITE), CF = CFrame.Angles(0, k / n * math.pi * 2 + lat * 0.4, 0) * CFrame.Angles(a, 0, 0), W = 2 * math.pi * math.cos(a) / n * 0.86 })
		end
	end
	s.Glow = K.newCard(folder, "glow", 1.5)
	for i = 1, 34 do
		s.Lasers[i] = K.newPart(folder, "Laser", "Cylinder", K.WHITE)
	end
	-- hoops of the bass
	for k = 1, 4 do
		for i = 1, 20 do
			table.insert(s.Hoops, { P = K.newPart(folder, "Hoop", "Block", K.WHITE), K = k, A = i / 20 * math.pi * 2 })
		end
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local on = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local hit, vol = kick(t), volume(t)
	-- from APEX on the whole city plays in the rarity colour, during the show behind the influencer half of it
	local flood = if landed then 0.35 elseif t >= T.APEX then 1 else 0

	for _, l in s.Lamps do
		local up = if landed then 1 else K.outBack(span(t, T.LAUNCH + l.Row * 0.09, T.LAUNCH + l.Row * 0.09 + 0.35))
		local lit = l.K <= math.ceil(level(t, l.I) * LEVELS)
		local u = (l.K - 1) / (LEVELS - 1)
		local c = if u < 0.5 then CYAN:Lerp(BLUE, u * 2) else PINK:Lerp(YELLOW, u * 2 - 1)
		c = c:Lerp(view.Magic, flood * (if l.K % 2 == 0 then 1 else 0.75))
		local y = (l.K - 0.5) * LAMP - (1 - up) * LEVELS * LAMP
		K.put(l.P, CFrame.new(l.X, y, l.Z), Vector3.new(13, LAMP - 1, 13), if landed then c:Lerp(K.BLACK, 0.45) else c, if on and up > 0.02 and lit then 1 else 0)
	end
	for i, p in s.Bars do
		local side = if i % 2 == 0 then 1 else -1
		local row = math.floor((i - 1) / 2)
		local x, z = side * (62 + hash(i, 1) * 130), -40 + row * 30 + hash(i, 2) * 14
		if i <= 20 then -- a half circle behind the start of the avenue
			local a = (i - 0.5) / 20 * math.pi
			local far = 105 + (i % 3) * 45
			x, z = math.cos(a) * far * 1.3, -30 - math.sin(a) * far
		end
		local up = if landed then 1 else outCubic(span(t, T.LAUNCH + row * 0.05, T.LAUNCH + row * 0.05 + 0.6))
		local h = (24 + hash(i, 3) * 40 + 74 * level(t, i + 40)) * up
		local w = 17 + hash(i, 4) * 12
		K.put(p, CFrame.new(x, h / 2 - 3, z), Vector3.new(w, math.max(h, 0.1), w), rgb(44, 24, 88):Lerp(view.Magic:Lerp(PINK, 0.25), flood * (0.1 + 0.55 * hit * vol) * (if landed then 0.5 else 1)), if on then 1 else 0)
		K.put(s.Caps[i], CFrame.new(x, h - 1, z), Vector3.new(w + 0.6, 4, w + 0.6), PARTY[i % 4 + 1]:Lerp(view.Magic, flood), if on then 1 else 0)
	end
	local b = math.floor((t - T.APEX) / BEAT)
	for _, tile in s.Tiles do
		local lit = (tile.Row + tile.Col + b) % 3 == 0
		local c = PARTY[(tile.I + b) % 4 + 1]:Lerp(view.Magic, flood)
		K.put(tile.P, CFrame.new((tile.Col - 2.5) * 9, -0.9, 24 + tile.Row * 22), nil, if lit then UNLIT:Lerp(c, (0.35 + 0.5 * hit) * vol) else UNLIT, if on then 1 else 0)
	end
	for i, d in s.Crowd do
		local side = if i % 2 == 0 then 1 else -1
		local jump = math.abs(math.sin((t - T.APEX) / BEAT * math.pi + (i % 3) * 0.25)) * 2.6 * vol
		local at = CFrame.new(side * (18.6 + hash(i, 6) * 2.4), jump, 26 + math.floor((i - 1) / 2) * 9.5 + hash(i, 7) * 4) * CFrame.Angles(0, side * -0.9 + math.sin(t * 5 + i) * 0.3, 0)
		local a = if on and not (landed and i <= 4) then 1 else 0
		K.put(d.Body, at * CFrame.new(0, 2, 0), Vector3.new(2.2, 4, 1.5), nil, a)
		K.put(d.Head, at * CFrame.new(0, 5, 0), Vector3.new(1.8, 1.8, 1.8), nil, a)
		K.put(d.Stick, at * CFrame.new(side * 1.5, 4, 0) * CFrame.Angles(0, 0, math.sin((t - T.APEX) / BEAT * math.pi + i) * 0.7) * CFrame.new(0, 2.6, 0), Vector3.new(0.5, 4, 0.5), nil, a)
	end
	for _, c in s.Cones do
		local d = if c.Ring == 1 then 11.4 else 9.6
		K.put(c.P, c.CF * CFrame.new(0, 0, -4.8 - (c.Ring - 1) * 0.3 - hit * 1.4) * CFrame.Angles(0, math.rad(90), 0), Vector3.new(1, d + hit, d + hit), if c.Ring == 1 then PARTY[c.K + 1]:Lerp(view.Magic, flood) else nil, if on then 1 else 0)
	end

	-- the ball
	local at, r = ball(t)
	local shown = if on and not landed then 1 else 0
	if landed then -- hangs over the party
		at, r, shown = Vector3.new(-17, 25, 42), 5, 1
	end
	local turn = CFrame.new(at) * CFrame.Angles(t * 0.4 * (if t < T.APEX - 0.6 and on then 1 else 0), t * 1.7, 0.2)
	K.put(s.Globe, turn, Vector3.new(r, r, r) * 1.96, nil, shown)
	for i, m in s.Mirrors do
		local glint = hash(i, math.floor(t * 9 + hash(i, 9)) % 31)
		local c = if glint > 0.8 then K.WHITE else PARTY[i % 4 + 1]:Lerp(rgb(190, 200, 240), 0.55)
		c = c:Lerp(view.Magic, if t >= T.APEX then 0.55 * (1 - math.max(0, glint - 0.8) * 4) else 0)
		K.put(m.P, turn * m.CF * CFrame.new(0, 0, -r), Vector3.new(m.W * r, 0.3 * r, 0.1 * r), c, shown)
	end
	K.glow(s.Glow, view.Cam, at + (at - view.Eye).Unit * r, r * (4.6 + hit), r * (4.6 + hit), view.Magic, if landed then 0 else shown * 0.65)

	-- lasers: a fan over the city, it jumps to a new pose on every beat
	local fire = if t >= T.RAYS then 1 - 0.8 * span(t, T.RAYS + 1.2, T.IMPACT) else outCubic(span(t, T.APEX, T.APEX + 0.25)) * (1 - smooth(span(t, HUSH, HUSH + 0.15)))
	for i, p in s.Lasers do
		local pose = math.floor((t - T.APEX) / BEAT)
		local move = outCubic(math.min(1, ((t - T.APEX) / BEAT % 1) * 3))
		local yaw = i * 2.399 + (pose + move) * 0.5
		local pitch = lerp(math.sin(i * 1.7 + pose * 1.3 - 1.3), math.sin(i * 1.7 + pose * 1.3), move) * 0.75 - 0.05
		local dir = Vector3.new(math.cos(yaw) * math.cos(pitch), math.sin(pitch), math.sin(yaw) * math.cos(pitch))
		-- none of them points into the lens
		local lens = dir:Dot((view.Eye - at).Unit)
		K.line(p, at + dir * r, at + dir * (r + 520 * fire), (if i % 3 == 0 then 3.2 else 1.6) * (1 - 0.6 * span(t, T.RAYS, T.RAYS + 0.8)), if i % 4 == 0 then view.Magic:Lerp(K.WHITE, 0.6) else view.Magic, if t >= T.APEX and not landed and fire > 0.02 and lens < 0.8 then 0.9 else 0)
	end

	-- hoops of bass: each one races down around the ball, slams on the floor and spreads
	for _, h in s.Hoops do
		local start = T.RAYS + (h.K - 1) * BEAT
		local down, out = span(t, start - 0.12, start + 0.3), span(t, start + 0.3, start + 0.95)
		local radius = 26 + 3 * h.K + 110 * outCubic(out)
		local y = lerp(at.Y + 40, 1, down * down)
		local w = 2 * radius * math.tan(math.pi / 20) * 1.02
		K.put(h.P, CFrame.new(math.cos(h.A) * radius, y, math.sin(h.A) * radius) * CFrame.Angles(0, -h.A, 0), Vector3.new(2.4, 3.6, w), if h.K % 2 == 0 then view.Magic else view.Magic:Lerp(K.WHITE, 0.55), if down > 0 and out < 1 and not landed then 1 - out else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local start = Vector3.new(0, 1.6, -13)
	-- low behind the ball, then past it and turned round, so the avenue and the crate are in front of us again
	local b = ball(t - 0.05)
	local pass = smooth(span(t, T.LAUNCH + 0.7, T.LAUNCH + 2.1))
	local yaw = pass * math.pi
	local r = lerp(20, 34, pass)
	local street = Vector3.new(-math.sin(yaw) * 15, 9 + 5 * math.sin(yaw), b.Z - math.cos(yaw) * r)
	local wide = smooth(span(t, T.LAUNCH + 1.7, T.APEX + 0.1))
	local sway = math.sin((t - T.APEX) * 0.8)
	local pos = street:Lerp(Vector3.new(26 * sway, 66, 138), wide)
	local look = Vector3.new(0, lerp(b.Y + 1, b.Y - 38, wide), b.Z)
	-- the drop: down together with the ball
	local fall = span(t, T.RAYS, T.IMPACT)
	local d = smooth(fall)
	pos = pos:Lerp(Vector3.new(5, 17, 31), d)
	pos = Vector3.new(pos.X, lerp(pos.Y, b.Y + lerp(52, 14, fall), smooth(math.min(1, fall * 2.2))), pos.Z)
	look = Vector3.new(0, lerp(look.Y, b.Y, smooth(math.min(1, fall * 3))), look.Z)
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7)))
	look = Vector3.new(0, 5.4, 0):Lerp(look, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.4)))
	local punch = (if t > T.LAUNCH + 0.7 then kick(t) * volume(t) else 0) * 2.5
	return pos, look, lerp(46, 76, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))) - punch, math.sin(yaw) * 0.22 + math.sin(fall * math.pi) * 0.12
end

return Theme
