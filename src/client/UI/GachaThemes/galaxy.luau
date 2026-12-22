--!nonstrict
-- Galaxy Crate, "Birth of a star": a little star jumps out of the crate and leaves the planet. We chase it past the moon,
-- through the ring of a giant planet and between comets into the heart of a galaxy, where it becomes a supernova.
-- Everything is pulled back in, and a comet shoots out: we race it home, flying backwards.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, lerp, hash = K.span, K.smooth, K.outCubic, K.lerp, K.hash

local rgb, V = Color3.fromRGB, Vector3.new
local SMOOTH = Enum.Material.SmoothPlastic
local YELLOW, ORANGE = rgb(255, 215, 70), rgb(255, 150, 50)
local ARM_COLORS = { rgb(255, 210, 140), rgb(245, 110, 190), rgb(150, 90, 245), rgb(70, 140, 250) } -- middle to rim
local PULL = T.APEX + 0.85 -- the star starts to pull everything in

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(8, 6, 30), rgb(16, 10, 50), rgb(38, 20, 88), rgb(66, 34, 120), rgb(28, 16, 70), rgb(8, 6, 28) },
	SkyRoof = { rgb(5, 4, 20), rgb(8, 6, 30), rgb(14, 9, 44) },
	Nebula = { rgb(200, 60, 170), rgb(60, 90, 220), rgb(110, 50, 210), rgb(30, 150, 190) },
	Use = { Nebula = true, Mist = false },
	Ambient = rgb(135, 125, 175),
	Disc = rgb(28, 18, 66),
	DiscGlow = rgb(110, 70, 220),
	Back = { rgb(70, 60, 190), rgb(170, 60, 170) },
	Confetti = { YELLOW, rgb(150, 190, 255), rgb(230, 130, 220) },
	Magic = { rgb(110, 90, 240), rgb(220, 90, 210), YELLOW },
	Shakes = { { T.LAUNCH, 1.2, 0.9 }, { T.LAUNCH + 1.35, 0.7, 0.4 }, { T.APEX - 0.3, 0.6, 0.3 }, { T.APEX, 2.4, 0.9 }, { PULL, 0.7, 0.5 }, { T.RAYS, 1.6, 0.5 }, { T.IMPACT - 0.5, 0.8, 1 } },
	Sounds = {
		{ T.LAUNCH, "RocketLaunch", 1, 1 },
		{ T.LAUNCH, "Boom", 0.8, 0.9 },
		{ T.LAUNCH + 0.8, "Whoosh", 0.7, 0.8 },
		{ T.LAUNCH + 1.35, "Whoosh", 1, 0.6 },
		{ T.LAUNCH + 1.4, "Zap", 0.4, 0.6 },
		{ T.LAUNCH + 2, "PropFly", 0.6, 1.2 },
		{ T.APEX - 0.7, "BeamCharge", 0.8, 0.9 },
		{ T.APEX, "RebirthBoom", 1, 0.7 },
		{ T.APEX + 0.03, "Explosion", 0.8, 0.6 },
		{ PULL, "RebirthCharge", 0.8, 1.3 },
		{ T.RAYS, "BeamFire", 0.9, 0.8 },
		{ T.RAYS + 0.05, "RocketLaunch", 0.8, 0.8 },
		{ T.RAYS + 0.9, "Whoosh", 0.8, 0.6 },
		{ T.RAYS + 1.4, "JumpLaunch", 0.8, 0.7 },
	},
}

----------------------------------------------------------------------
-- Map of the trip
----------------------------------------------------------------------
local GALAXY = V(0, 560, 980)
local MOON = V(-84, 165, 120)
local GIANT = V(100, 330, 400) -- the planet with the rings
local TILT = V(0.4, 0.72, 0.56).Unit -- its axis
local GATE = GIANT + (V(-1, 0, 0) - TILT * V(-1, 0, 0):Dot(TILT)).Unit * 85 -- the gap between its two rings
local ROUTE = { { T.LAUNCH, V(0, 6, 0) }, { T.LAUNCH + 0.65, V(6, 96, 40) }, { T.LAUNCH + 1.4, GATE }, { T.LAUNCH + 2, V(-14, 470, 660) }, { T.APEX - 0.35, GALAXY } }

-- smooth curve through the points of the route
local function route(t: number): Vector3
	local n = #ROUTE
	if t <= ROUTE[1][1] then
		return ROUTE[1][2]
	elseif t >= ROUTE[n][1] then
		return ROUTE[n][2]
	end
	local i = 1
	while t > ROUTE[i + 1][1] do
		i += 1
	end
	local function speed(k: number): Vector3
		if k == 1 then
			return V(0, 60, 0)
		elseif k == n then
			return V(0, 0, 0)
		end
		return (ROUTE[k + 1][2] - ROUTE[k - 1][2]) / (ROUTE[k + 1][1] - ROUTE[k - 1][1])
	end
	local a, b = ROUTE[i], ROUTE[i + 1]
	local h = b[1] - a[1]
	local u = (t - a[1]) / h
	local u2, u3 = u * u, u * u * u
	return a[2] * (2 * u3 - 3 * u2 + 1) + speed(i) * ((u3 - 2 * u2 + u) * h) + b[2] * (3 * u2 - 2 * u3) + speed(i + 1) * ((u3 - u2) * h)
end
-- the comet on its way home, u 0..1
local function home(t: number): Vector3
	local u = span(t, T.RAYS, T.IMPACT + 0.02)
	u = u * (0.55 + 0.45 * u)
	return GALAXY:Lerp(V(0, 3, 0), u) + V(-70 * math.sin(u * math.pi), 30 * math.sin(u * math.pi), 0)
end

local function newWedge(folder: Instance, name: string, color: Color3): any
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Parent = folder
	return p
end
-- the two wedges { CFrame, height, depth } that fill the triangle a b c
local function triangle(a: Vector3, b: Vector3, c: Vector3): { any }
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up, back = bc:Cross(right).Unit, bc.Unit
	local h = math.abs(ab:Dot(up))
	return {
		{ CFrame.fromMatrix((a + b) / 2, right, up, back), h, math.abs(ab:Dot(back)) },
		{ CFrame.fromMatrix((a + c) / 2, right * -1, up, back * -1), h, math.abs(ac:Dot(back)) },
	}
end
-- CFrame at p whose Y axis points along up
local function stand(p: Vector3, up: Vector3): CFrame
	local side = up:Cross(if math.abs(up.Z) > 0.9 then V(1, 0, 0) else V(0, 0, 1)).Unit
	return CFrame.fromMatrix(p, side, up, side:Cross(up))
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Star = {}, Trail = {}, Arms = {}, Clouds = {}, Shock = {}, Rays = {}, Comets = {}, Tail = {}, Rings = {}, Bits = {} }
	-- the home planet: seas, green land, clouds
	local low = V(0, -354, 0)
	K.solid(folder, "Planet", "Ball", V(700, 700, 700), CFrame.new(low), rgb(40, 120, 210))
	for i = 1, 26 do
		local a, h = i * 2.399, 0.97 - (i / 26) * 0.9
		local q = math.sqrt(1 - h * h)
		local up = V(math.cos(a) * q, h, math.sin(a) * q)
		local cloud = i % 3 == 0
		local size = 60 + hash(i, 1) * 90
		K.solid(folder, if cloud then "Cloud" else "Land", "Ellipsoid", V(size * 1.3, if cloud then 9 else 7, size * 0.8), stand(low + up * (if cloud then 356 else 348.5), up) * CFrame.Angles(0, i, 0), if cloud then rgb(225, 235, 255) else rgb(80, 185, 95):Lerp(rgb(225, 200, 120), hash(i, 2) * 0.5))
	end
	-- the dark below everything
	for i = 0, 1 do
		K.solid(folder, "Deep", "Block", V(2048, 2, 2048), CFrame.new(0, -440 - i * 4, i * 950), rgb(12, 8, 38), Enum.Material.Neon)
	end
	-- the moon with craters
	s.Moon = { { P = K.newPart(folder, "Moon", "Ball", rgb(200, 200, 215), SMOOTH), Up = V(0, 1, 0), Size = V(2, 2, 2), At = 0 } }
	for i = 1, 11 do
		local a, h = i * 2.399, 0.9 - i / 11 * 1.7
		local q = math.sqrt(1 - h * h)
		local size = 0.35 + hash(i, 3) * 0.4
		table.insert(s.Moon, { P = K.newPart(folder, "Crater", "Ellipsoid", rgb(150, 150, 172), SMOOTH), Up = V(math.cos(a) * q, h, math.sin(a) * q), Size = V(size, 0.12, size), At = 0.96 })
	end
	-- the giant with two rings
	s.Giant = { K.newPart(folder, "Giant", "Ball", rgb(240, 165, 90), SMOOTH) }
	for i = 1, 3 do
		s.Giant[i + 1] = K.newPart(folder, "Band", "Cylinder", if i == 2 then rgb(255, 215, 150) else rgb(205, 105, 70), SMOOTH)
	end
	for ring = 1, 2 do
		for i = 1, 34 do
			table.insert(s.Rings, { P = K.newPart(folder, "Ring", "Block", if (i + ring) % 3 == 0 then rgb(255, 225, 170) elseif ring == 1 then rgb(225, 160, 120) else rgb(170, 140, 215), SMOOTH), R = if ring == 1 then 65 else 108, A = i / 34 * math.pi * 2, W = if ring == 1 then 17 else 20 })
		end
	end
	-- stars and rocks along the way
	for i = 1, 74 do
		local u = i / 74
		local a, r = i * 2.399, 60 + hash(i, 4) * 330
		local size = 1.6 + hash(i, 5) * 3
		K.solid(folder, "FarStar", "Ball", V(size, size, size), CFrame.new(math.cos(a) * r, 60 + 640 * u + math.sin(a) * r * 0.55, 30 + 900 * u), if i % 3 == 0 then YELLOW else rgb(190, 205, 255), Enum.Material.Neon)
	end
	for i = 1, 22 do
		local at = GATE + (GATE - route(T.LAUNCH + 1.2)).Unit * (hash(i, 6) * 220 - 60) + V(math.cos(i * 2.4), math.sin(i * 2.4), 0) * (24 + hash(i, 7) * 40)
		local size = 4 + hash(i, 8) * 9
		K.solid(folder, "Rock", "Block", V(size, size * 0.8, size * 1.2), CFrame.new(at) * CFrame.Angles(i, i * 2, i * 3), rgb(130, 105, 125):Lerp(rgb(90, 80, 130), hash(i, 9)))
	end
	for i = 1, 4 do
		s.Comets[i] = { K.newPart(folder, "Comet", "Ball", rgb(190, 235, 255), SMOOTH), K.newPart(folder, "CometTail", "Ellipsoid", rgb(90, 190, 250)), K.newCard(folder, "ray", 1.5) }
	end
	-- the hero: a chunky five-pointed star
	for i = 0, 4 do
		local a = math.pi / 2 + i / 5 * math.pi * 2
		local w = math.pi / 5
		local tip = V(math.cos(a), math.sin(a), 0)
		local l, r = V(math.cos(a + w), math.sin(a + w), 0) * 0.5, V(math.cos(a - w), math.sin(a - w), 0) * 0.5
		for k, tri in { triangle(l, r, tip), triangle(l, r, V(0, 0, 0)) } do
			for _, w2 in tri do
				table.insert(s.Star, { P = newWedge(folder, "Star", if k == 1 then YELLOW else rgb(255, 230, 120)), CF = w2[1], H = w2[2], D = w2[3] })
			end
		end
	end
	s.StarGlow = K.newCard(folder, "glow", 1.5)
	for i = 1, 26 do
		s.Trail[i] = K.newPart(folder, "Trail", "Ball", YELLOW)
	end
	-- the galaxy
	for i = 1, 216 do
		local arm, u = i % 3, (math.ceil(i / 3) - 0.5) / 72
		local r = 34 + 160 * u
		s.Arms[i] = {
			P = K.newPart(folder, "ArmStar", "Ball", K.WHITE),
			A = arm / 3 * math.pi * 2 - 2.7 * math.log(r / 34) + (hash(i, 11) - 0.5) * (0.62 - 0.3 * u),
			R = r + (hash(i, 12) - 0.5) * 16,
			Y = (hash(i, 13) - 0.5) * 20 * (1 - u * 0.6),
			S = 6 + hash(i, 14) * 10,
			C = ARM_COLORS[1 + math.floor(u * 2.99)]:Lerp(ARM_COLORS[2 + math.floor(u * 2.99)], u * 2.99 % 1):Lerp(K.WHITE, if i % 7 == 0 then 0.6 else 0),
			U = u,
		}
	end
	for i = 1, 18 do
		local u = (math.ceil(i / 3) - 0.3) / 6
		local r = 34 + 150 * u
		s.Clouds[i] = { C = K.newCard(folder, "glow", 1), A = i % 3 / 3 * math.pi * 2 - 2.7 * math.log(r / 34), R = r, Tint = ARM_COLORS[2 + math.floor(u * 2.5)], S = 55 + 45 * u }
	end
	s.Core = K.newPart(folder, "Core", "Ball", ARM_COLORS[1])
	s.CoreGlow = K.newCard(folder, "glow", 1.5)
	s.Flood = K.newCard(folder, "glow", 1.5)
	for i = 1, 56 do
		s.Shock[i] = K.newPart(folder, "Shock", "Block", K.WHITE)
	end
	for i = 1, 14 do
		s.Rays[i] = K.newCard(folder, "ray", 1.5)
	end
	-- the comet that brings us home
	s.Head = K.newPart(folder, "Head", "Ball", K.WHITE)
	s.HeadGlow = K.newCard(folder, "glow", 1.5)
	for i = 1, 5 do
		s.Tail[i] = K.newCard(folder, "ray", 1.5)
	end
	for i = 1, 40 do
		s.Bits[i] = K.newPart(folder, "Bit", "Block", K.WHITE)
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local on = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local boom = t - T.APEX
	local show = if on or landed then 1 else 0

	-- moon and giant; behind the influencer they stand closer to the horizon
	local moon, moonR = MOON, 42
	local giant, axis, k = GIANT, TILT, 1
	if landed then
		moon, moonR = V(-250, 170, 420), 46
		giant, axis, k = V(-430, 120, 760), V(0.45, 0.85, -0.3).Unit, 1.35
	end
	for _, m in s.Moon do
		K.put(m.P, stand(moon + m.Up * moonR * m.At, m.Up), m.Size * moonR, nil, show)
	end
	local pose = stand(giant, axis)
	K.put(s.Giant[1], pose, V(94, 94, 94) * k, nil, show)
	for i = 1, 3 do
		local y = (i - 2) * 24
		local d = 2 * math.sqrt(47 * 47 - (math.abs(y) - 4) ^ 2) + 0.8
		K.put(s.Giant[i + 1], pose * CFrame.new(0, y * k, 0) * K.UPRIGHT, V(9, d, d) * k, nil, show)
	end
	for _, b in s.Rings do
		local a = b.A + t * 0.35
		K.put(b.P, pose * CFrame.Angles(0, -a, 0) * CFrame.new(b.R * k, 0, 0), V(b.W, 2.5, 2 * b.R * math.tan(math.pi / 34) * 0.9) * k, nil, show)
	end
	-- comets cross our way
	for i, c in s.Comets do
		local at0 = T.LAUNCH + 1.45 + i * 0.16
		local u = span(t, at0, at0 + 1.3)
		local side = if i % 2 == 0 then 1 else -1
		local dir = V(-side, -0.45, -0.75).Unit
		local at = V(side * 190, 480 + i * 34, 640 + i * 62) + dir * 420 * u
		local seen = if on and u > 0 and u < 1 then 1 else 0
		K.put(c[1], CFrame.new(at) * CFrame.Angles(t * 3, t * 2, 0), V(13, 13, 13), nil, seen)
		K.put(c[2], CFrame.lookAt(at - dir * 26, at), V(9, 9, 60), nil, seen * 0.8)
		K.softLine(c[3], view.Cam, at, at - dir * 150, 30, rgb(120, 210, 255), seen * 0.9)
	end

	-- the little star and its trail of sparks
	local star = route(t)
	local arrive = span(t, T.APEX - 0.75, T.APEX - 0.35)
	local size = 5 * K.outBack(span(t, T.LAUNCH, T.LAUNCH + 0.35)) + 3 * span(t, T.LAUNCH + 0.3, T.LAUNCH + 1) + 22 * smooth(arrive)
	size *= 1 + 0.12 * math.sin(t * 28) + 0.35 * smooth(span(t, T.APEX - 0.25, T.APEX))
	local flying = on and boom < 0
	local face = CFrame.lookAt(star, view.Eye) * CFrame.Angles(0, 0, math.sin(t * 6) * 0.35)
	for _, w in s.Star do
		K.put(w.P, face * CFrame.new(w.CF.Position * size * 1.25) * w.CF.Rotation, V(size * 0.42, math.max(0.05, w.H * size * 1.25), math.max(0.05, w.D * size * 1.25)), nil, if flying then 1 else 0)
	end
	K.glow(s.StarGlow, view.Cam, star + (star - view.Eye).Unit * size, size * 4.4, size * 4.4, ORANGE, if flying then 0.7 else 0)
	for i, p in s.Trail do
		local age = i * 0.011
		local at = route(t - age)
		local d = size * 0.55 * (1 - i / #s.Trail)
		local a = i * 1.3 + t * 12
		K.put(p, CFrame.new(at + V(math.cos(a), math.sin(a), 0) * size * 0.35), V(d, d, d), YELLOW:Lerp(if i % 2 == 0 then rgb(255, 90, 160) else rgb(110, 130, 255), i / #s.Trail), if flying and arrive < 1 and t - age > T.LAUNCH and d > 0.2 then 1 else 0)
	end

	-- the galaxy turns, is hit by the supernova, falls into its middle; reborn behind the influencer
	local pull = span(t, PULL, T.RAYS)
	local shrink = 1 - 0.96 * pull ^ 2.2
	local turn = -t * 0.32 - 5 * pull * pull
	local middle, tilt, big = GALAXY, CFrame.Angles(math.rad(-52), 0, 0) * CFrame.Angles(0, 0, 0.2), 1
	local gone = t >= T.RAYS and not landed
	if landed then
		middle, tilt, big, shrink, turn = V(330, 235, 900), CFrame.Angles(math.rad(-55), 0, 0) * CFrame.Angles(0, 0, -0.35), 1, 1, -t * 0.12
	end
	local base = CFrame.new(middle) * tilt
	local wave = 330 * outCubic(span(boom, 0, 0.75))
	for _, a in s.Arms do
		local push = 1
		if boom > 0 and not landed then
			push = 1 + 0.32 * math.sin(math.pi * span(wave, a.R - 10, a.R + 190))
		end
		local r = a.R * shrink * push * big
		local ang = a.A + turn + (1 - shrink) * 2 * a.U
		local c = a.C
		if landed then
			c = c:Lerp(view.Magic, 0.35):Lerp(K.BLACK, 0.2)
		elseif wave > a.R then
			c = view.Magic:Lerp(K.WHITE, if a.S > 13 then 0.5 else 0.05)
		end
		if gone then break end
		local d = a.S * (if boom > 0 and not landed then 1.25 else 1) * (0.4 + 0.6 * shrink) * big
		K.put(a.P, base * CFrame.new(math.cos(ang) * r, a.Y * shrink, math.sin(ang) * r), V(d, d, d), c, if show == 1 then 1 else 0)
	end
	-- on the way home the same stars stand along the road and rush past
	for i, a in if gone then s.Arms else {} do
		local u = (i - 0.5) / #s.Arms
		local ang, far = i * 2.399, 78 + hash(i, 15) ^ 1.5 * 170
		local d = 2.5 + hash(i, 16) * 5
		local c = if i % 3 == 0 then view.Magic elseif i % 3 == 1 then ARM_COLORS[i % 4 + 1] else rgb(200, 215, 255)
		K.put(a.P, CFrame.new(GALAXY:Lerp(V(0, 40, -60), u) + V(math.cos(ang) * far, math.sin(ang) * far * 0.8, 0)), V(d, d, d), c, if on then outCubic(span(t, T.RAYS, T.RAYS + 0.3)) else 0)
	end
	for _, c in s.Clouds do
		local r = c.R * shrink * big
		local ang = c.A + turn
		local p = (base * CFrame.new(math.cos(ang) * r, -14, math.sin(ang) * r)).Position
		K.glow(c.C, view.Cam, p, c.S * 1.5 * shrink, c.S * 1.1 * shrink, if boom > 0 then c.Tint:Lerp(view.Magic, if landed then 0.4 else 0.85) else c.Tint, if show == 1 and not gone then 0.38 else 0)
	end
	-- the core: from a warm ball to the supernova and down to a point
	local burst = K.outBack(span(boom, 0, 0.45))
	local core = 24
	if landed then
		core = 20
	elseif boom >= 0 then
		core = (24 + 46 * burst + 2.5 * math.sin(t * 30)) * (1 - 0.86 * smooth(pull)) * (1 - span(t, T.RAYS, T.RAYS + 0.25))
	end
	K.put(s.Core, CFrame.new(middle), V(core, core, core) * 1.6, if boom >= 0 then view.Magic:Lerp(K.WHITE, if landed then 0.1 else 0.22 + 0.5 * pull) else ARM_COLORS[1], if show == 1 and core > 0.5 then 1 else 0)
	K.glow(s.CoreGlow, view.Cam, middle, core * 5.5, core * 5.5, if boom >= 0 then view.Magic else ORANGE, if show == 1 then 0.7 else 0)
	local after = if boom >= 0 and not landed then 1 - span(t, T.RAYS, T.RAYS + 0.9) else 0
	K.glow(s.Flood, view.Cam, middle + V(0, 60, 240), 1100 * burst * (1 - 0.45 * pull), 900 * burst * (1 - 0.45 * pull), view.Magic:Lerp(K.BLACK, 0.12), after * 0.6)
	for i, c in s.Rays do
		local a = i / #s.Rays * math.pi * 2 + t * 0.35
		local len = (if i % 2 == 0 then 420 else 290) * burst * (1 - pull)
		-- a flat star of rays behind the core, turned to the camera
		local look = CFrame.lookAt(middle, view.Eye)
		local out = (look * CFrame.new(math.cos(a), math.sin(a), 0)).Position - middle
		K.softLine(c, view.Cam, middle + out * core * 0.6, middle + out * (core * 0.6 + len), if i % 2 == 0 then 70 else 40, if i % 2 == 0 then view.Magic:Lerp(K.WHITE, 0.35) else view.Magic, if boom >= 0 and not landed and len > 1 then 0.85 else 0)
	end
	-- two shock rings: one in the plane of the galaxy, one upright
	for i, p in s.Shock do
		local ring = if i <= 28 then 1 else 2
		local a = i / 28 * math.pi * 2
		local u = span(boom, (ring - 1) * 0.16, (ring - 1) * 0.16 + 1)
		local r = 40 + 370 * outCubic(u)
		if boom > 0 and pull > 0 then -- sucked back in
			u = 0.35
			r = lerp(330, 14, math.min(1, pull + (ring - 1) * 0.12) ^ 1.8)
		end
		local plane = if ring == 1 then base else CFrame.new(middle) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, 0, 0.5)
		K.put(p, plane * CFrame.Angles(0, -a, 0) * CFrame.new(r, 0, 0), V(12 * (1 - u) + 2, 9 * (1 - u) + 1, 2 * r * math.tan(math.pi / 28) * 1.03), if ring == 1 then K.WHITE:Lerp(view.Magic, 0.3) else view.Magic, if boom >= 0 and t < T.RAYS and u > 0 and u < 1 then (if pull > 0 then math.min(1, pull * 5) else 1 - u * u) else 0)
	end

	-- the comet: a glowing rock with a long tail that points back to where the galaxy was
	local ride = t >= T.RAYS and on
	local at = home(t)
	local dir = (home(t + 0.03) - home(t - 0.03))
	dir = if dir.Magnitude > 0.1 then dir.Unit else V(0, -0.5, -0.87)
	local hot = K.outBack(span(t, T.RAYS, T.RAYS + 0.3))
	local head = lerp(30, 10, smooth(span(t, T.RAYS + 0.2, T.IMPACT))) * math.max(hot, 0.02)
	K.put(s.Head, CFrame.new(at) * CFrame.Angles(t * 5, t * 3, 0), V(head, head, head), view.Magic:Lerp(K.WHITE, 0.3), if ride then 1 else 0)
	K.glow(s.HeadGlow, view.Cam, at + (at - view.Eye).Unit * head, head * 3.4, head * 3.4, view.Magic:Lerp(ORANGE, 0.25), if ride then 0.6 else 0)
	local side = dir:Cross(V(1, 0, 0)).Unit
	for i, c in s.Tail do
		local spread = (i - 3) * 0.13
		local out = (dir * -1 + V(spread, 0, 0) + side * (if i % 2 == 0 then 0.1 else -0.06)).Unit
		K.softLine(c, view.Cam, at, at + out * head * (if i == 3 then 15 else 9) * hot, head * (if i == 3 then 3.6 else 2.6), if i % 2 == 1 then view.Magic else view.Magic:Lerp(K.WHITE, 0.5), if ride then 0.95 else 0)
	end
	for i, p in s.Bits do
		local life = (t * 1.9 + hash(i, 21)) % 1
		local a = hash(i, 22) * math.pi * 2
		local wide = head * (0.6 + life * 2.2)
		local d = head * (0.14 + hash(i, 23) * 0.26) * (1 - life)
		K.put(p, CFrame.new(at - dir * head * (0.4 + life * 11) + V(math.cos(a), 0, 0) * wide + side * math.sin(a) * wide) * CFrame.Angles(t * 8 + i, t * 6, i), V(d, d, d), if i % 3 == 0 then YELLOW elseif i % 3 == 1 then view.Magic else rgb(96, 70, 110), if ride and d > 0.05 then 1 else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local start = V(0, 1.6, -13)
	-- right behind the star
	local star = route(t)
	local lag = lerp(0.05, 0.13, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.8)))
	local pos = route(t - lag) + V(0, 3, -16)
	local look = star:Lerp(route(t + 0.12), 0.4)
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH + 0.05, T.LAUNCH + 0.6)))
	look = V(0, 5.4, 0):Lerp(look, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.35)))
	-- it dives into the galaxy, we stay in front of it
	local hold = smooth(span(t, T.LAUNCH + 1.6, T.APEX - 0.2))
	local far = if aspect < 1 then 400 else 330
	local drift = V(34 * math.sin((t - T.APEX) * 0.7), 20 * math.sin((t - T.APEX) * 0.5), 26 * span(t, PULL, T.RAYS))
	pos = pos:Lerp(GALAXY + V(0, -30, -far) + drift, hold)
	look = look:Lerp(GALAXY - V(0, 34, 0), hold)
	local roll = 0.4 * math.sin(span(t, T.LAUNCH + 0.3, T.APEX - 0.2) * math.pi * 2)
	-- home: we fly backwards in front of the comet and see it come after us, at the end it overtakes
	local out = smooth(span(t, T.RAYS - 0.1, T.RAYS + 0.6))
	if out > 0 then
		local u = span(t, T.RAYS, T.IMPACT)
		local comet = home(t)
		local lead = lerp(112, 36, smooth(u))
		local a = 0.5 * math.sin(u * math.pi * 1.5)
		local seat = comet + V(math.sin(a) * lead, -lead * 0.42 * (1 - u) + 24 * u * u, -math.cos(a) * lead)
		seat = V(seat.X, math.max(seat.Y, 5), seat.Z)
		pos = pos:Lerp(seat, out)
		look = look:Lerp(comet + V(0, 4, 0), out)
		roll = 0.35 * math.sin(u * math.pi * 2)
	end
	return pos, look, lerp(46, 80, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))) - 12 * hold * (1 - out), roll
end

return Theme
