--!nonstrict
-- Basic Crate, "It's a prank!": a boxing glove on a giant spring boings out of the crate inside a circus tent. It
-- punches a pie, a slime balloon and a present, then the big red button nobody should push. The roof opens, ducks,
-- pies, bananas and slime rain down, and a giant rubber duck squashes the spring back into the crate.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local MATTE = Enum.Material.SmoothPlastic
local RED, YELLOW, CREAM, GREEN = rgb(226, 44, 50), rgb(250, 196, 40), rgb(222, 212, 192), rgb(96, 214, 60)
local PARTY = { rgb(255, 90, 150), rgb(60, 180, 240), YELLOW, rgb(120, 210, 80), rgb(170, 100, 230) }
local WALL = 150 -- radius of the tent
local ROOF = 296
local HOLE = 46 -- half width of the trapdoor
local BUTTON = 262 -- height of the red button
-- what the glove punches on the way: { time, height, colours of the splash }
local HITS = {
	{ 3.85, 56, { CREAM, CREAM, rgb(200, 130, 70) } },
	{ 4.75, 122, { GREEN, rgb(60, 170, 40), rgb(160, 240, 110) } },
	{ 5.65, 196, PARTY },
}

local Theme = {
	Floor = false,
	SkyWall = { rgb(40, 22, 70), rgb(60, 30, 90), rgb(90, 40, 110), rgb(120, 50, 110), rgb(80, 36, 90), rgb(40, 22, 60) },
	SkyRoof = { rgb(30, 16, 56), rgb(36, 20, 64), rgb(40, 22, 70) },
	Ambient = rgb(138, 130, 134),
	Mist = { rgb(60, 30, 60), rgb(70, 36, 66), rgb(80, 40, 70) },
	Disc = rgb(60, 24, 70),
	DiscGlow = rgb(200, 80, 160),
	Back = { rgb(150, 40, 80), rgb(250, 190, 60) },
	Confetti = PARTY,
	HaloColor = YELLOW,
	Magic = { rgb(255, 235, 190), rgb(255, 170, 60), rgb(255, 80, 70) },
	LaunchFlash = 0.5,
	Shakes = { { T.LAUNCH, 1, 0.6 }, { HITS[1][1], 1.2, 0.35 }, { HITS[2][1], 1.4, 0.35 }, { HITS[3][1], 1.6, 0.35 }, { T.APEX, 2.6, 0.7 }, { 7, 0.9, 0.6 }, { 8.1, 1.6, 0.5 }, { 9.3, 0.8, 0.5 } },
	Sounds = {
		{ T.LAUNCH, "JumpLaunch", 1, 1.3 },
		{ T.LAUNCH + 0.05, "Smash", 0.7, 1.2 },
		{ HITS[1][1], "HeavyHit", 1, 1.1 },
		{ HITS[1][1] + 0.3, "JumpLaunch", 0.7, 1.5 },
		{ HITS[2][1], "HeavyHit", 1, 1 },
		{ HITS[2][1] + 0.02, "TrapSnap", 0.7, 0.8 },
		{ HITS[2][1] + 0.3, "JumpLaunch", 0.7, 1.7 },
		{ HITS[3][1], "HeavyHit", 1, 0.9 },
		{ HITS[3][1] + 0.02, "ConfettiShot", 0.9, 1 },
		{ HITS[3][1] + 0.35, "JumpLaunch", 0.8, 1.9 },
		{ T.APEX, "HeavyHit", 1, 0.7 },
		{ T.APEX + 0.02, "Boom", 0.9, 1 },
		{ T.APEX + 0.15, "AlarmBeep", 0.6, 1 },
		{ 6.95, "Unlock", 0.8, 0.7 },
		{ 7.1, "Firework", 0.9, 1 },
		{ T.RAYS, "Whoosh", 0.9, 0.7 },
		{ 8.1, "Land", 1, 0.8 },
		{ 8.15, "Horn", 0.7, 1.7 },
		{ 8.75, "JumpLaunch", 0.7, 1.2 },
		{ 9.2, "Whoosh", 0.9, 1.1 },
	},
}

-- smooth curve through { time, value } keys
local function curve(keys: { { number } }, t: number): number
	local n = #keys
	if t <= keys[1][1] then
		return keys[1][2]
	elseif t >= keys[n][1] then
		return keys[n][2]
	end
	local i = 1
	while t > keys[i + 1][1] do
		i += 1
	end
	local function slope(k: number): number
		-- flat at the turning points, so it stops there and springs back
		local a, b, c = keys[math.max(1, k - 1)], keys[k], keys[math.min(n, k + 1)]
		if (b[2] - a[2]) * (c[2] - b[2]) <= 0 then
			return 0
		end
		return (c[2] - a[2]) / (c[1] - a[1])
	end
	local a, b = keys[i], keys[i + 1]
	local d = b[1] - a[1]
	local u = (t - a[1]) / d
	return a[2] * (2 * u ^ 3 - 3 * u ^ 2 + 1) + slope(i) * d * (u ^ 3 - 2 * u ^ 2 + u) + b[2] * (3 * u ^ 2 - 2 * u ^ 3) + slope(i + 1) * d * (u ^ 3 - u ^ 2)
end

local GLOVE = {
	{ T.LAUNCH - 0.1, -4 }, { HITS[1][1], 47 }, { 4.12, 42 }, { HITS[2][1], 112 }, { 5.02, 104 }, { HITS[3][1], 186 }, { 5.92, 176 }, { T.APEX, 250 },
	{ 6.75, 226 }, { 7, 236 }, { 7.3, 230 }, { 8.1, 226 }, { 8.45, 160 }, { 8.7, 172 }, { T.IMPACT, 6 },
}
local CAMERA_Y = {
	{ T.LAUNCH, 1.6 }, { 3.85, 30 }, { 4.75, 92 }, { 5.65, 162 }, { 6.2, 200 }, { T.APEX, 214 }, { 7.2, 212 }, { T.RAYS, 236 }, { 8.4, 214 }, { 9, 178 }, { 9.4, 100 }, { T.IMPACT, 44 },
}
local LOOK_Y = {
	{ T.LAUNCH, 5.4 }, { 3.85, 56 }, { 4.75, 120 }, { 5.65, 192 }, { 6.2, 240 }, { T.APEX, 258 }, { 7.2, 264 }, { T.RAYS, 262 }, { 8.4, 192 }, { 9, 158 }, { 9.4, 76 }, { T.IMPACT, 20 },
}
local function gloveY(t: number): number
	return curve(GLOVE, t)
end
local function duckY(t: number): number
	local free = 356 - 400 * span(t, 7.45, 8.45) ^ 2 -- falls out of the roof until it sits on the glove
	return math.max(free, gloveY(t) + 15)
end
-- the camera walks around the spring
local function yaw(t: number): number
	return smooth(span(t, T.LAUNCH, T.APEX)) * 2.2 + smooth(span(t, T.RAYS - 0.2, T.IMPACT)) * 2
end

-- a prop is a list of parts that move together; sizes are for scale 1
local DUCK = {
	{ "Ellipsoid", V(0, 0, 0), V(12, 9, 15), YELLOW },
	{ "Ball", V(0, 7, -4), V(8.5, 8.5, 8.5), YELLOW },
	{ "Ellipsoid", V(0, 6.4, -8.6), V(5, 1.9, 4.5), rgb(255, 120, 30) },
	{ "Ball", V(-2.4, 8.6, -7.4), V(1.7, 1.7, 1.7), rgb(30, 26, 40) },
	{ "Ball", V(2.4, 8.6, -7.4), V(1.7, 1.7, 1.7), rgb(30, 26, 40) },
	{ "Ellipsoid", V(0, 3, 7), V(5, 4, 5), YELLOW },
	{ "Ellipsoid", V(-6, 0.6, 1.5), V(2.4, 5, 9), rgb(240, 170, 30) },
	{ "Ellipsoid", V(6, 0.6, 1.5), V(2.4, 5, 9), rgb(240, 170, 30) },
}
local PIE = {
	{ "Cylinder", V(0, 0, 0), V(3.4, 13, 13), rgb(190, 122, 62) },
	{ "Ellipsoid", V(0, 2, 0), V(11.6, 6, 11.6), CREAM },
	{ "Ball", V(0, 5.6, 0), V(3, 3, 3), RED },
}
local BANANA = {
	{ "Block", V(-5.2, 2.6, 0), V(5.5, 2.6, 2.6), YELLOW, -0.75 },
	{ "Block", V(0, 0.4, 0), V(6.6, 3.2, 3.2), YELLOW, 0 },
	{ "Block", V(5.2, 2.6, 0), V(5.5, 2.6, 2.6), YELLOW, 0.75 },
	{ "Block", V(7.8, 5, 0), V(2, 1.4, 1.4), rgb(110, 76, 40), 0.75 },
}
local SLIME = {
	{ "Ellipsoid", V(0, 0, 0), V(11, 8, 11), GREEN },
	{ "Ball", V(-2.4, 1.6, -4.4), V(2.6, 2.6, 2.6), CREAM },
	{ "Ball", V(2.4, 1.6, -4.4), V(2.6, 2.6, 2.6), CREAM },
	{ "Ball", V(-2.4, 1.6, -5.6), V(1.2, 1.2, 1.2), rgb(30, 26, 40) },
	{ "Ball", V(2.4, 1.6, -5.6), V(1.2, 1.2, 1.2), rgb(30, 26, 40) },
}
local GLOVE_PROP = {
	{ "Ellipsoid", V(0, 1, 0), V(15, 16, 13), RED },
	{ "Ellipsoid", V(0, 5.5, -1), V(14, 9, 12.5), rgb(240, 62, 62) },
	{ "Ellipsoid", V(7.4, 0, -2), V(6, 10, 7), rgb(200, 30, 44) },
	{ "Cylinder", V(0, -7.6, 0), V(3.4, 11, 11), CREAM },
	{ "Cylinder", V(0, -9.4, 0), V(1.4, 12, 12), YELLOW },
	-- a cheeky face
	{ "Ball", V(-3, 3.6, -5.6), V(4, 4, 4), CREAM },
	{ "Ball", V(3, 3.6, -5.6), V(4, 4, 4), CREAM },
	{ "Ball", V(-2.4, 3.8, -7.2), V(1.8, 1.8, 1.8), rgb(30, 26, 40) },
	{ "Ball", V(2.4, 3.8, -7.2), V(1.8, 1.8, 1.8), rgb(30, 26, 40) },
	{ "Block", V(-3, 6.6, -6.9), V(4.4, 1, 1), rgb(90, 14, 24), -0.35 },
	{ "Block", V(3, 6.6, -6.9), V(4.4, 1, 1), rgb(90, 14, 24), 0.35 },
	{ "Ellipsoid", V(0, -1.4, -6), V(7, 3.4, 2), rgb(90, 14, 24) },
	{ "Block", V(0, -0.6, -6.9), V(4.6, 1.1, 0.6), CREAM },
}
local function newProp(folder: Instance, spec: any): any
	local list = {}
	for i, d in spec do
		local turn = CFrame.Angles(0, 0, d[5] or 0)
		if d[1] == "Cylinder" then
			turn = K.UPRIGHT
		end
		list[i] = { Part = K.newPart(folder, "Prop", d[1], d[4], MATTE), Rel = CFrame.new(d[2]) * turn, Size = d[3], Upright = d[1] == "Cylinder" }
	end
	return list
end
-- wide and tall are the squash and stretch
local function placeProp(prop: any, cf: CFrame, scale: number, alpha: number, wide: number?, tall: number?)
	local w, h = scale * (wide or 1), scale * (tall or 1)
	for _, d in prop do
		if alpha <= 0.01 then
			K.hide(d.Part)
		else
			local p, s = d.Rel.Position, d.Size
			K.put(d.Part, cf * CFrame.new(p.X * w, p.Y * h, p.Z * w) * d.Rel.Rotation, if d.Upright then V(s.X * h, s.Y * w, s.Z * w) else V(s.X * w, s.Y * h, s.Z * w), nil, alpha)
		end
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Wall = {}, Spring = {}, Rain = {}, Splash = {}, Doors = {}, Bulbs = {}, Flight = {}, Hero = {} }
	local function flight(p: any): any -- only seen during the flight
		table.insert(s.Flight, p)
		return p
	end
	-- the tent: striped wall with rows of round flags
	for i = 0, 19 do
		local turn = CFrame.Angles(0, i / 20 * math.pi * 2, 0)
		local c = if i % 2 == 0 then rgb(150, 30, 46) else rgb(176, 146, 126)
		table.insert(s.Wall, { Part = K.solid(folder, "Tent", "Block", V(49, ROOF + 70, 2), turn * CFrame.new(0, (ROOF - 60) / 2, WALL), c), Color = c })
		for k = 0, 2 do
			local fc = PARTY[(i + k) % 5 + 1]:Lerp(rgb(90, 24, 60), 0.35)
			table.insert(s.Wall, { Part = K.solid(folder, "Flag", "Cylinder", V(1, 26, 26), turn * CFrame.new(0, 66 + k * 78, WALL - 3) * CFrame.Angles(0, math.pi / 2, 0), fc), Color = fc })
		end
	end
	flight(K.solid(folder, "Ring", "Cylinder", V(2, 320, 320), CFrame.new(0, -3, 0) * K.UPRIGHT, rgb(196, 146, 84)))
	for i = 1, 24 do
		local a = i / 24 * math.pi * 2
		flight(K.solid(folder, "Curb", "Block", V(5, 7, 13), CFrame.new(math.cos(a) * 48, 0, math.sin(a) * 48) * CFrame.Angles(0, -a, 0), if i % 2 == 0 then RED else YELLOW))
	end
	-- roof with a trapdoor in the middle
	for i = 0, 3 do
		K.solid(folder, "Roof", "Block", V(HOLE * 2 + 120, 3, 120), CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(-60, ROOF, HOLE + 60), rgb(74, 38, 104))
	end
	for i = 1, 2 do
		s.Doors[i] = { K.newPart(folder, "Door", "Block", rgb(110, 58, 150), MATTE), K.newPart(folder, "Door", "Block", YELLOW, MATTE), K.newPart(folder, "Door", "Block", YELLOW, MATTE) }
	end
	for i = 1, 24 do
		s.Bulbs[i] = K.newPart(folder, "Bulb", "Ball", YELLOW)
	end
	s.Above = K.newPart(folder, "Above", "Block", YELLOW)
	s.Beams = {}
	for i = 1, 12 do
		s.Beams[i] = K.newCard(folder, "ray", 1.5)
	end
	-- balloons at every height
	for i = 1, 26 do
		local a, r, y = i * 2.399, 62 + hash(i, 1) * 60, 12 + i * 9
		local size = 9 + hash(i, 2) * 8
		flight(K.solid(folder, "Balloon", "Ellipsoid", V(size, size * 1.2, size), CFrame.new(math.cos(a) * r, y, math.sin(a) * r), PARTY[i % 5 + 1]))
		flight(K.solid(folder, "Thread", "Block", V(0.3, 26, 0.3), CFrame.new(math.cos(a) * r, y - 13 - size * 0.6, math.sin(a) * r), CREAM))
	end

	-- the button that must not be pushed
	s.Button = K.newPart(folder, "Button", "Cylinder", RED, MATTE)
	s.ButtonGlow = K.newCard(folder, "glow", 1.5)
	s.Box = {}
	table.insert(s.Box, { K.newPart(folder, "Box", "Block", rgb(44, 40, 54), MATTE), CFrame.new(0, 7, 0), V(44, 8, 44) })
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		for k = 0, 5 do -- warning stripes around the edge
			table.insert(s.Box, { K.newPart(folder, "Stripe", "Block", if k % 2 == 0 then YELLOW else rgb(44, 40, 54), MATTE), turn * CFrame.new(-18.3 + k * 7.34, 2.6, 19.5), V(7.4, 1.4, 5) })
		end
	end
	s.Signs = {}
	for side = 1, 4 do
		s.Signs[side] = { K.newPart(folder, "Sign", "Block", YELLOW, MATTE), K.newText(folder, "DO NOT PUSH!", RED, CREAM) }
	end

	-- things to punch: pie, slime balloon, present
	s.Pie = newProp(folder, PIE)
	s.Blob = newProp(folder, SLIME)
	s.Gift = newProp(folder, {
		{ "Block", V(0, 0, 0), V(15, 13, 15), PARTY[2] },
		{ "Block", V(0, 0, 0), V(3.4, 13.4, 15.4), YELLOW },
		{ "Block", V(0, 0, 0), V(15.4, 13.4, 3.4), YELLOW },
		{ "Block", V(0, 7, 0), V(17, 3.4, 17), PARTY[1] },
		{ "Ellipsoid", V(-4, 11, 0), V(8, 5, 4), YELLOW },
		{ "Ellipsoid", V(4, 11, 0), V(8, 5, 4), YELLOW },
	})
	for i = 1, 42 do
		s.Splash[i] = K.newPart(folder, "Splash", "Ball", CREAM, MATTE)
	end

	s.Glove = newProp(folder, GLOVE_PROP)
	for i = 1, 170 do
		s.Spring[i] = K.newPart(folder, "Spring", "Cylinder", if i % 10 < 5 then rgb(120, 190, 240) else rgb(70, 120, 200), MATTE)
	end
	s.Duck = newProp(folder, DUCK)
	local kinds = { DUCK, PIE, BANANA, SLIME }
	for i = 1, 24 do
		s.Rain[i] = newProp(folder, kinds[i % 4 + 1])
	end
	-- what stands around the influencer after the prank
	for _, d in {
		{ DUCK, V(-16, 2.2, 13), 0.58, 0.5 }, { DUCK, V(16.5, 2.2, 14), 0.58, -0.6 }, { PIE, V(11, 1, 12), 0.55, 0 }, { SLIME, V(-26, 2.4, 20), 0.9, 0.4 },
		{ SLIME, V(25, 2, 18), 0.8, -0.5 }, { BANANA, V(-10.5, 0.4, 13), 0.5, 0.4 }, { PIE, V(-23, 1, 11), 0.6, 0 }, { DUCK, V(-34, 4, 34), 1, 0.6 },
	} do
		local prop = newProp(folder, d[1])
		for _, x in prop do -- a bit darker than the influencer
			x.Part.Color = x.Part.Color:Lerp(rgb(70, 24, 60), 0.3)
		end
		table.insert(s.Hero, { Prop = prop, At = CFrame.new(d[2]) * CFrame.Angles(0, d[4], 0), Scale = d[3] })
	end
	s.Curtain = K.solid(folder, "Curtain", "Cylinder", V(1, 34, 34), CFrame.new(0, 6, 44) * CFrame.Angles(0, math.pi / 2, 0), rgb(48, 20, 58))
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local fly = if flying then 1 else 0
	local phase = if t < T.LAUNCH then 0 elseif flying then 1 else 2
	if s.Phase ~= phase then
		s.Phase = phase
		for _, p in s.Flight do
			p.Transparency = 1 - fly
		end
		for _, w in s.Wall do -- the lights go down behind the influencer
			w.Part.Color = if phase == 2 then w.Color:Lerp(rgb(50, 16, 60), 0.66) else w.Color
		end
		s.Curtain.Transparency = if phase == 2 then 0 else 1
		for _, h in s.Hero do
			placeProp(h.Prop, h.At, h.Scale, if phase == 2 then 1 else 0)
		end
	end

	-- glove: long while it shoots up, flat when it hits something
	local y = gloveY(t)
	local speed = (gloveY(t + 0.03) - gloveY(t - 0.03)) / 0.06
	local tall = 1 + math.clamp(speed * 0.0022, -0.12, 0.35)
	for _, at in { HITS[1][1], HITS[2][1], HITS[3][1], T.APEX, 8.1 } do
		tall -= 0.5 * (1 - span(math.abs(t - at - 0.03), 0, 0.12))
	end
	tall = math.max(0.5, tall)
	local face = yaw(t)
	placeProp(s.Glove, CFrame.new(0, y, 0) * CFrame.Angles(0, face + 0.25 * math.sin(t * 9), 0.06 * math.sin(t * 13)), outCubic(span(t, T.LAUNCH - 0.1, T.LAUNCH + 0.3)), fly, 1 / math.sqrt(tall), tall)
	-- the spring: always the same number of coils, so it visibly stretches
	local top = y - 9 * tall
	local coils = 13
	local n = #s.Spring
	local wobble = math.sin(t * 22) * 1.6 * span(math.abs(speed), 0, 200)
	local function coil(k: number): Vector3
		local u = k / n
		local a = u * coils * math.pi * 2
		local sway = math.sin(u * math.pi) * wobble
		return V(math.cos(a) * 5.4 + sway, lerp(1, math.max(top, 2), u), math.sin(a) * 5.4)
	end
	local last = coil(0)
	for i, p in s.Spring do
		local at = coil(i)
		K.line(p, last, at + (at - last) * 0.08, 1.7, p.Color, fly)
		last = at
	end

	-- three things get punched
	for k, prop in { s.Pie, s.Blob, s.Gift } do
		local hit = HITS[k]
		placeProp(prop, CFrame.new(0, hit[2] + 4 + math.sin(t * 3 + k) * 1.2, 0) * CFrame.Angles(0, face, math.sin(t * 5 + k) * 0.12), ({ 1.5, 1.7, 1.3 })[k], if flying and t < hit[1] then 1 else 0)
	end
	local now
	for k, hit in HITS do
		if t >= hit[1] and t < hit[1] + 0.8 then
			now = k
		end
	end
	for i, p in s.Splash do
		if now then
			local hit = HITS[now]
			local u = t - hit[1]
			local a, up = hash(i, 11) * math.pi * 2, hash(i, 12)
			local v = 40 + hash(i, 13) * 50
			local size = (2 + hash(i, 14) * 4) * (1 - u / 0.85)
			local colors = hit[3] :: any
			K.put(p, CFrame.new(math.cos(a) * v * u, hit[2] + (up * 90 - 12) * u - 90 * u * u, math.sin(a) * v * u), V(size, size, size), colors[i % #colors + 1], fly)
		else
			K.hide(p)
		end
	end

	-- the button gives way, glows in the colour of the rarity and disappears through the roof
	local pushed = t >= T.APEX
	local press = if pushed then outBack(span(t, T.APEX, T.APEX + 0.15)) * 5 else 0
	local away = smooth(span(t, 6.8, 7.05)) * 50
	local on = if flying and t < 7.05 then 1 else 0
	local magic = view.Magic
	K.put(s.Button, CFrame.new(0, BUTTON + press + away, 0) * K.UPRIGHT, V(12, 30, 30), if pushed then magic else RED, on)
	K.glow(s.ButtonGlow, view.Cam, V(0, BUTTON - 4, 0), 90, 90, magic, if pushed then on * 0.8 else 0)
	for _, b in s.Box do
		K.put(b[1], CFrame.new(0, BUTTON + 2 + away, 0) * b[2], b[3], nil, on)
	end
	for i, sign in s.Signs do
		local cf = CFrame.new(0, BUTTON - 1 + away, 0) * CFrame.Angles(0, i * math.pi / 2 + yaw(T.APEX), 0) * CFrame.new(0, 0, -29) * CFrame.Angles(math.rad(-38), 0, math.sin(t * 6) * 0.03)
		K.put(sign[1], cf, V(38, 10, 1), nil, on)
		K.placeText(sign[2], cf * CFrame.new(0, 0, -0.7), 36, 8.5, on)
	end

	-- the roof opens
	local open = outBack(span(t, 6.9, 7.3)) * 1.75
	for i, door in s.Doors do
		local side = if i == 1 then 1 else -1
		local hinge = CFrame.new(side * HOLE, ROOF - 2, 0) * CFrame.Angles(0, 0, side * open) * CFrame.new(-side * HOLE / 2, 0, 0)
		K.put(door[1], hinge, V(HOLE, 2, HOLE * 2), nil, 1)
		K.put(door[2], hinge * CFrame.new(-side * (HOLE / 2 - 2), -0.6, 0), V(4, 2, HOLE * 2), nil, 1)
		K.put(door[3], hinge * CFrame.new(0, -0.6, 0), V(HOLE, 2, 4), nil, 1)
	end
	K.put(s.Above, CFrame.new(0, ROOF + 60, 0), V(300, 1, 300), magic, if t > 6.8 and flying then 1 else 0)
	local light = span(t, 6.95, 7.2) * fly
	for i, c in s.Beams do
		local a = i / #s.Beams * math.pi * 2 + t * 0.4
		local from = V(math.cos(a) * 20, ROOF + 10, math.sin(a) * 20)
		K.softLine(c, view.Cam, from, V(math.cos(a) * 110, 90, math.sin(a) * 110), 34, magic, light * 0.45)
	end
	for i, p in s.Bulbs do -- fairground lights around the trapdoor
		local a = i / #s.Bulbs * math.pi * 2
		local blink = (i + math.floor(t * 9)) % 2 == 0
		K.put(p, CFrame.new(math.cos(a) * 72, ROOF - 4, math.sin(a) * 72), V(6, 6, 6), if pushed then (if blink then magic else magic:Lerp(K.BLACK, 0.45)) elseif blink then YELLOW else rgb(150, 90, 40), fly)
	end

	-- a giant duck drops onto the glove, everything else rains around it
	local dy = duckY(t)
	local squash = 1 - 0.35 * (1 - span(math.abs(t - 8.16), 0, 0.16)) + 0.06 * math.sin(t * 20) * span(t, 8.2, 8.3)
	placeProp(s.Duck, CFrame.new(0, dy, 0) * CFrame.Angles(0, yaw(t) + 0.5 * math.sin(t * 2.2), math.sin(t * 7) * 0.12), 1.75, if flying and t > 7.45 then 1 else 0, 1 / math.sqrt(squash), squash)
	for i, prop in s.Rain do
		local start = 7.15 + hash(i, 21) * 1.3
		local u = t - start
		local h = ROOF + 30 - 60 * u - 85 * u * u
		local a, r = i * 2.399, 24 + hash(i, 22) * 46
		local at = V(math.cos(a) * math.min(r, 20 + u * 60), h, math.sin(a) * math.min(r, 20 + u * 60))
		placeProp(prop, CFrame.new(at) * CFrame.Angles(u * (1 + hash(i, 23) * 3), i + u * 2, u * 2), 0.75 + hash(i, 24) * 0.4, if flying and u > 0 and h > 2 and (at - view.Eye).Magnitude > 20 then 1 else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local a = yaw(t)
	local r = lerp(13, 44, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7))) + 26 * smooth(span(t, 5.6, 6.3)) - 20 * smooth(span(t, 7.6, 8.6))
	local pos = V(-math.sin(a) * r, curve(CAMERA_Y, t), -math.cos(a) * r)
	-- half steady, half following the glove as it bounces
	local follow = 0.4 * smooth(span(t, T.LAUNCH, T.LAUNCH + 0.4)) * (1 - smooth(span(t, 5.7, 6.2)))
	local look = V(0, lerp(curve(LOOK_Y, t), gloveY(t) + 9, follow), 0)
	return pos, look, lerp(46, 74, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))), math.sin(span(t, T.LAUNCH, T.IMPACT) * math.pi * 3) * 0.12
end

return Theme
