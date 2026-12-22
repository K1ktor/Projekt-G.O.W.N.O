--!nonstrict
-- Cardboard Crate, "Paper world": everything is cut out of paper. A paper plane shoots out of the box, the camera
-- chases it past hanging clouds and through a rainbow, it rips the paper sun in half, and comes back as a dart that hits the bullseye.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local PAPER = Enum.Material.SmoothPlastic
local KRAFT = rgb(178, 142, 100) -- the back of every cut-out
local CREAM = rgb(204, 196, 180)
local CRAYON = { rgb(240, 70, 70), rgb(255, 150, 40), rgb(250, 205, 50), rgb(80, 190, 90), rgb(70, 130, 240), rgb(180, 90, 220) }
local SUN = V(0, 190, 330)
local ARCH = V(0, 92, 180) -- middle of the rainbow
local BACK_OUT = 7.35 -- the dart comes out of the torn sun

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(44, 84, 176), rgb(54, 110, 204), rgb(66, 134, 210), rgb(96, 164, 212), rgb(90, 156, 186), rgb(66, 130, 156) },
	SkyRoof = { rgb(30, 60, 140), rgb(36, 70, 156), rgb(44, 84, 176) },
	Ambient = rgb(134, 132, 134),
	Mist = { rgb(62, 128, 66), rgb(74, 142, 72), rgb(88, 156, 80) }, -- green paper meadow
	Disc = rgb(38, 52, 120),
	DiscGlow = rgb(90, 130, 230),
	Back = { rgb(60, 90, 190), rgb(250, 190, 60) },
	Confetti = CRAYON,
	HaloColor = rgb(250, 205, 50),
	Magic = { rgb(250, 240, 210), rgb(255, 190, 70), rgb(255, 215, 80) },
	LaunchFlash = 0.5,
	Shakes = { { T.LAUNCH, 0.9, 0.6 }, { 5.3, 0.6, 0.4 }, { T.APEX, 2, 0.7 }, { T.RAYS + 0.1, 0.8, 0.5 }, { 9, 0.6, 0.8 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 0.8, 1.3 },
		{ T.LAUNCH + 0.05, "Whoosh", 1, 1 },
		{ T.LAUNCH + 0.8, "Whoosh", 0.7, 1.3 },
		{ T.LAUNCH + 1.4, "PropFly", 0.6, 1.2 },
		{ 5.3, "WinRare", 0.7, 1.2 },
		{ 5.8, "Whoosh", 0.8, 1.5 },
		{ T.APEX, "Crash", 0.7, 1.4 },
		{ T.APEX, "Firework", 1, 1 },
		{ T.APEX + 0.15, "WinEpic", 0.7, 1 },
		{ BACK_OUT, "Whoosh", 0.8, 0.8 },
		{ T.RAYS, "JumpLaunch", 0.9, 1 },
		{ T.RAYS + 0.6, "Whoosh", 0.8, 1.2 },
		{ T.RAYS + 1.2, "Whoosh", 1, 1.5 },
	},
}

-- smooth curve through { time, point } keys
local function path(keys: { any }, t: number): Vector3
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
	local function slope(k: number): Vector3
		local a, b = keys[math.max(1, k - 1)], keys[math.min(n, k + 1)]
		return if k == 1 then Vector3.zero else (b[2] - a[2]) / (b[1] - a[1])
	end
	local a, b = keys[i], keys[i + 1]
	local d = b[1] - a[1]
	local u = (t - a[1]) / d
	local u2, u3 = u * u, u * u * u
	return a[2] * (2 * u3 - 3 * u2 + 1) + slope(i) * d * (u3 - 2 * u2 + u) + b[2] * (3 * u2 - 2 * u3) + slope(i + 1) * d * (u3 - u2)
end

local PLANE_UP = {
	{ T.LAUNCH - 0.15, V(0, 0, -1) }, { 3.7, V(0, 17, 5) }, { 4.25, V(15, 44, 42) }, { 4.8, V(-17, 64, 106) }, { 5.3, V(0, 88, 180) },
	{ 5.9, V(12, 134, 252) }, { T.APEX, SUN },
}
local PLANE_DOWN = {
	{ BACK_OUT, SUN + V(0, 0, 8) }, { T.RAYS, V(20, 194, 262) }, { 8.3, V(22, 170, 196) }, { 8.8, V(-6, 108, 112) }, { 9.35, V(4, 42, 34) }, { T.IMPACT, V(0, 1, -4) },
}
local CAMERA = {
	{ T.LAUNCH, V(0, 1.6, -13) }, { 3.8, V(-2, 13, -19) }, { 4.3, V(5, 42, 12) }, { 4.8, V(-7, 68, 76) }, { 5.3, V(3, 93, 149) },
	{ 5.9, V(2, 136, 214) }, { T.APEX, V(0, 178, 238) }, { 7.2, V(0, 180, 222) }, { T.RAYS, V(-4, 190, 222) }, { 8.3, V(2, 192, 222) },
	{ 8.8, V(-6, 138, 146) }, { 9.35, V(-2, 74, 64) }, { T.IMPACT, V(0, 27, 21) },
}
local function planeAt(t: number): Vector3
	return if t < T.APEX + 0.2 then path(PLANE_UP, t) else path(PLANE_DOWN, t)
end

-- thin right triangle: long side forward (-Z), wide end at the back, pointing along local +Y
local function newWedge(parent: Instance, name: string, color: Color3): any
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = PAPER
	p.Color = color
	p.Parent = parent
	return p
end

-- flat disc facing -Z
local FLAT = CFrame.Angles(0, math.rad(90), 0)
local function disc(folder: Instance, cf: CFrame, r: number, thick: number, color: Color3): any
	return K.solid(folder, "Disc", "Cylinder", V(thick, r * 2, r * 2), cf * FLAT, color)
end

-- cloud cut out of cardboard: cream front, brown back, hanging on a string
local function cloud(folder: Instance, cf: CFrame, s: number, tint: Color3)
	for i, lobe in { { 0, 0.14, 0.42 }, { -0.5, -0.04, 0.27 }, { 0.48, -0.02, 0.31 } } do
		disc(folder, cf * CFrame.new(lobe[1] * s, lobe[2] * s, i * 0.06), lobe[3] * s, 0.8, tint)
		disc(folder, cf * CFrame.new(lobe[1] * s, lobe[2] * s, 1 + i * 0.06), lobe[3] * s + 0.6, 0.8, KRAFT)
	end
	K.solid(folder, "CloudBase", "Block", V(s * 1.1, s * 0.3, 0.9), cf * CFrame.new(0, -0.18 * s, 0.05), tint)
	K.solid(folder, "CloudBase", "Block", V(s * 1.12, s * 0.33, 0.9), cf * CFrame.new(0, -0.18 * s, 1.05), KRAFT)
	K.solid(folder, "String", "Block", V(0.25, 160, 0.25), cf * CFrame.new(0, 80 + 0.5 * s, 0.6), CREAM)
end

-- star scribbled with a crayon: five strokes
local function star(folder: Instance, cf: CFrame, r: number, color: Color3)
	for i = 0, 4 do
		local a, b = math.rad(90 + i * 144), math.rad(90 + (i + 1) * 144)
		local x1, y1, x2, y2 = math.cos(a) * r, math.sin(a) * r, math.cos(b) * r, math.sin(b) * r
		K.solid(folder, "Star", "Block", V(r * 2, r * 0.2, 0.5), cf * CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, i * 0.12) * CFrame.Angles(0, 0, math.atan2(y2 - y1, x2 - x1)), color)
	end
	K.solid(folder, "String", "Block", V(0.2, 120, 0.2), cf * CFrame.new(0, 60 + r, 0), CREAM)
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Plane = {}, Sun = {}, Wheel = {}, Scraps = {} }
	local root = folder
	local function group(name: string): any
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = root
		return f
	end
	folder = group("Flight") -- only seen during the flight
	s.Flight = folder
	-- clouds beside the flight path, near and far, and stars between them
	for i = 1, 17 do
		local at = path(PLANE_UP, 3.6 + i / 17 * 2.7)
		local side = if i % 2 == 0 then 1 else -1
		local far = 26 + hash(i, 1) * 34 + (if i % 3 == 0 then 50 else 0) + (if at.Z > 190 then 45 else 0)
		cloud(folder, CFrame.new(at.X * 0.4 + side * far, at.Y - 12 + hash(i, 2) * 40, at.Z + 14), 17 + hash(i, 3) * 13 + far * 0.12, CREAM:Lerp(rgb(170, 205, 240), hash(i, 4) * 0.6))
	end
	for i = 1, 16 do
		local a = i * 2.399
		local r = 34 + hash(i, 5) * 60 + (if i > 11 then 40 else 0)
		star(folder, CFrame.new(math.cos(a) * r, 26 + i * 11, 10 + i * 17 + math.sin(a) * 20) * CFrame.Angles(0, 0, hash(i, 6) - 0.5), 4 + hash(i, 7) * 4, CRAYON[i % 6 + 1])
	end
	-- the bullseye around the place where the crate stood
	for i = 1, 5 do
		K.solid(folder, "Target", "Cylinder", V(1, 116 - i * 20, 116 - i * 20), CFrame.new(0, -5 + i * 0.6, 0) * K.UPRIGHT, if i % 2 == 1 then CRAYON[1] else CREAM)
	end
	-- what hangs behind the influencer in the last shot: a round piece of dark paper, clouds, stars
	folder = group("Hero")
	s.Hero = folder
	disc(folder, CFrame.new(0, 5, 26), 13, 0.6, rgb(34, 40, 92))
	disc(folder, CFrame.new(0, 5, 27), 14, 0.6, KRAFT)
	for _, c in { { -25, 12, 34, 15 }, { 26, 14, 38, 16 }, { -44, 2, 60, 20 }, { 45, 2, 62, 18 } } do
		cloud(folder, CFrame.new(c[1], c[2], c[3]), c[4], rgb(150, 170, 204))
	end
	for i, c in { { -11.5, 10, 20 }, { 12, 11, 22 }, { -17, 3, 24 }, { 18, 4, 26 } } do
		star(folder, CFrame.new(c[1], c[2], c[3]) * CFrame.Angles(0, 0, 0.3 * i), 2, CRAYON[i])
	end
	folder = root
	-- paper hills in two rows all around, each with a pale cut edge
	for i = 0, 21 do
		local row = i % 2
		local r = 70 + hash(i, 8) * 26
		local cf = CFrame.Angles(0, (i + 0.5) / 22 * math.pi * 2, 0) * CFrame.new(0, -44 - row * 6 - hash(i, 9) * 14, 190 + row * 110)
		local green = if row == 0 then rgb(66, 146, 84) else rgb(48, 112, 104)
		disc(folder, cf, r, 1.5, green:Lerp(rgb(130, 190, 90), hash(i, 10) * 0.5))
		disc(folder, cf * CFrame.new(0, 0, 1.6), r + 2.5, 1.5, CREAM)
	end
	-- little houses on the meadow
	for i = 1, 14 do
		local a, r = i * 2.399 + 0.5, 95 + hash(i, 11) * 70
		local cf = CFrame.new(math.cos(a) * r, -47, math.sin(a) * r + 20) * CFrame.Angles(0, hash(i, 12) * 6, 0)
		K.solid(folder, "House", "Block", V(16, 14, 14), cf, CRAYON[i % 6 + 1]:Lerp(CREAM, 0.45))
		K.solid(folder, "Roof", "Block", V(12.4, 12.4, 15), cf * CFrame.new(0, 7, 0) * CFrame.Angles(0, 0, math.rad(45)), CRAYON[(i + 2) % 6 + 1])
	end
	-- rainbow gate
	for c = 1, 6 do
		local r = 40 - c * 3
		for k = 0, 11 do
			local a = (k + 0.5) / 12 * math.pi
			K.solid(folder, "Rainbow", "Block", V(3.1, 2 * r * math.tan(math.pi / 24) + 0.5, 1.4), CFrame.new(ARCH) * CFrame.new(math.cos(a) * r, math.sin(a) * r - 6, 0) * CFrame.Angles(0, 0, a), CRAYON[c])
		end
	end
	for x = -1, 1, 2 do
		cloud(folder, CFrame.new(ARCH) * CFrame.new(x * 30, -9, -2), 26, CREAM)
	end

	s.Whole = K.newPart(folder, "Sun", "Cylinder", rgb(248, 182, 48), PAPER) -- until it rips
	-- the sun, cut in two halves that can be ripped apart. Offsets are from the middle of the sun.
	local function piece(p: any, side: number, cf: CFrame, size: Vector3)
		table.insert(s.Sun, { Part = p, Side = side, Rel = cf, Size = size })
	end
	local R = 44
	for side = -1, 1, 2 do
		for i = 0, 10 do -- strips with a ragged edge in the middle
			local y = (i - 5) * 8
			local w = math.sqrt(R * R - y * y)
			local rag = if i % 2 == 0 then 3 else -3
			local x0, x1 = rag * 1, side * w
			piece(K.newPart(folder, "Sun", "Block", rgb(248, 182, 48), PAPER), side, CFrame.new((x0 + x1) / 2, y, 0), V(math.abs(x1 - x0), 8.1, 1.5))
			piece(K.newPart(folder, "Sun", "Block", CREAM, PAPER), side, CFrame.new((x0 + x1) / 2 - side * 1.2, y, 0.9), V(math.abs(x1 - x0) + 0.5, 8.1, 1))
		end
		for i = 0, 5 do -- triangular rays
			local a = math.rad(90 - side * (i + 0.5) * 30)
			for half = -1, 1, 2 do
				local p = newWedge(folder, "Ray", if i % 2 == 0 then rgb(255, 150, 40) else rgb(250, 110, 60))
				-- the tip points away from the sun
				local out = CFrame.new(math.cos(a) * (R + 9), math.sin(a) * (R + 9), 2) * CFrame.Angles(0, 0, a - math.pi / 2)
				piece(p, side, out * CFrame.new(half * 4.5, 0, 0) * CFrame.fromMatrix(Vector3.zero, V(0, 0, -half), V(half, 0, 0), V(0, -1, 0)), V(1.2, 9, 22))
			end
		end
		piece(K.newPart(folder, "Eye", "Cylinder", rgb(60, 40, 40), PAPER), side, CFrame.new(side * 15, 9, -1) * FLAT, V(1, 9, 9))
		piece(K.newPart(folder, "Eye", "Cylinder", CREAM, PAPER), side, CFrame.new(side * 15 + 1.5, 11, -1.6) * FLAT, V(1, 3, 3))
		piece(K.newPart(folder, "Cheek", "Cylinder", rgb(255, 130, 110), PAPER), side, CFrame.new(side * 26, -3, -1) * FLAT, V(1, 11, 11))
		for i = 0, 2 do
			local a = math.rad(-90 + side * (12 + i * 24))
			piece(K.newPart(folder, "Smile", "Block", rgb(190, 60, 50), PAPER), side, CFrame.new(math.cos(a) * 18, math.sin(a) * 18 + 3, -1) * CFrame.Angles(0, 0, a + math.pi / 2), V(8.2, 3.6, 1))
		end
	end
	-- behind it: a paper pinwheel in the colour of the rarity
	for i = 1, 14 do
		s.Wheel[i] = newWedge(folder, "Pinwheel", CREAM)
	end
	s.Hub = K.newPart(folder, "Hub", "Cylinder", CREAM)
	s.Fill = K.newPart(folder, "Hub", "Cylinder", CREAM, PAPER)
	s.HubGlow = K.newCard(folder, "glow", 1.5)

	-- the plane: two wings and the folded keel
	for i = 1, 6 do
		s.Plane[i] = newWedge(folder, "Plane", CREAM)
	end
	s.Trail = {}
	for i = 1, 26 do -- dashes a child would draw behind it
		s.Trail[i] = K.newPart(folder, "Dash", "Block", CREAM, PAPER)
	end
	for i = 1, 64 do
		s.Scraps[i] = K.newPart(folder, "Scrap", "Block", CRAYON[i % 6 + 1], PAPER)
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local diving = t >= BACK_OUT

	-- paper decorations: nothing pokes into the hammer room, and only the backdrop stays for the last shot
	local phase = if t < T.LAUNCH then 0 elseif t < T.IMPACT then 1 else 2
	if s.Phase ~= phase then
		s.Phase = phase
		for _, p in s.Flight:GetChildren() do
			p.Transparency = if phase == 1 then 0 else 1
		end
		for _, p in s.Hero:GetChildren() do
			p.Transparency = if phase == 2 then 0 else 1
		end
	end

	-- the plane banks into every turn and does a barrel roll after the rainbow
	local at = planeAt(t)
	local ahead = planeAt(t + 0.04) - planeAt(t - 0.04)
	if ahead.Magnitude < 0.01 then
		ahead = V(0, 1, 0.2)
	end
	local roll = -math.clamp(ahead.X * 0.09, -0.9, 0.9) + smooth(span(t, 5.35, 6)) * math.pi * 2 + (if diving then smooth(span(t, 7.9, 9.5)) * math.pi * 4 else 0)
	local fold = smooth(span(t, BACK_OUT, T.RAYS + 0.2)) -- the wings fold in: a dart
	local cf = CFrame.lookAt(at, at + ahead + V(0, 0.001, 0.001)) * CFrame.Angles(0, 0, roll)
	local on = if flying and (t < T.APEX + 0.05 or diving) then 1 else 0
	local size = outCubic(span(t, T.LAUNCH - 0.1, T.LAUNCH + 0.5)) * lerp(1, 1.25, fold)
	local span2, long = lerp(11, 7, fold) * size, lerp(22, 32, fold) * size
	local keel = lerp(4.4, 5, fold) * size
	local paper = if diving then view.Magic else rgb(222, 220, 212)
	local flap = 0.16 + math.sin(t * 17) * 0.05
	for i, p in s.Plane do
		local side = if i % 2 == 0 then 1 else -1
		if i <= 2 then -- wings
			K.put(p, cf * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * span2 / 2, 0, 0) * CFrame.Angles(0, 0, -side * math.pi / 2), V(0.3, span2, long), paper, on)
		elseif i <= 4 then -- crease strips on the wings, a crayon stripe
			K.put(p, cf * CFrame.Angles(0, 0, side * flap) * CFrame.new(side * span2 * 0.3, 0.05, long * 0.12) * CFrame.Angles(0, 0, -side * math.pi / 2), V(0.4, span2 * 0.45, long * 0.76), if diving then view.Magic:Lerp(K.WHITE, 0.45) else CRAYON[1], on)
		else -- keel
			K.put(p, cf * CFrame.new(side * 0.25, -keel / 2, 0) * CFrame.Angles(0, 0, math.pi - side * 0.1), V(0.3, keel, long), if diving then view.Magic:Lerp(K.BLACK, 0.25) else rgb(196, 200, 214), on)
		end
	end
	for i, p in s.Trail do
		local when = math.floor(t * 16) / 16 - i / 16
		local a, b = planeAt(when), planeAt(when + 0.03)
		local ok = on > 0 and when > T.LAUNCH + 0.02 and when < t - 0.05 and (if diving then when > BACK_OUT else when < T.APEX) and (b - a).Magnitude > 0.05
		if ok and ((K.Origin * CFrame.new(a)).Position - view.Cam.Position).Magnitude > 14 then
			local w = 0.9 * (1 - i / 32)
			K.put(p, CFrame.lookAt(a, b + V(0, 0.001, 0)), V(w, w, 3.6), if diving then view.Magic:Lerp(CREAM, 0.35) else CRAYON[i % 6 + 1], 1)
		else
			K.hide(p)
		end
	end

	-- the sun swings on its strings, then the plane rips it apart
	local rip = outBack(span(t, T.APEX, T.APEX + 0.55))
	local drop = span(t, T.APEX + 0.7, T.IMPACT)
	local sunOn = if t < T.IMPACT then 1 else 0
	K.put(s.Whole, CFrame.new(SUN + V(0, 0, -0.4)) * FLAT, V(1.4, 90, 90), nil, if t < T.APEX then 1 else 0)
	local swing = math.sin(t * 2.4) * 0.05 * (1 - rip)
	for _, p in s.Sun do
		local half = CFrame.new(SUN) * CFrame.new(p.Side * 44 * rip, -30 * drop * drop, -10 * rip) * CFrame.Angles(0, p.Side * 0.5 * rip, swing - p.Side * 0.32 * rip)
		K.put(p.Part, half * p.Rel, p.Size, nil, sunOn)
	end
	local open = if t >= T.APEX and t < T.IMPACT then 1 else 0
	local grow = outBack(span(t, T.APEX, T.APEX + 0.6))
	for i, p in s.Wheel do
		local len = 230 * grow
		local a = i / #s.Wheel * math.pi * 2 + (t - T.APEX) * 0.7
		-- narrow at the middle, wide at the rim
		K.put(p, CFrame.new(SUN + V(0, 0, 14 + i % 2)) * CFrame.Angles(0, 0, a) * CFrame.fromMatrix(V(0, len / 2, 0), V(0, 0, 1), V(1, 0, 0), V(0, 1, 0)), V(1, 100 * grow, len), if i % 2 == 0 then view.Magic else view.Magic:Lerp(rgb(120, 40, 60), 0.42), open)
	end
	local hub = 24 * grow + math.sin(t * 24) * 0.8
	K.put(s.Hub, CFrame.new(SUN + V(0, 0, 12)) * FLAT, V(1, hub * 2, hub * 2), view.Magic:Lerp(K.WHITE, 0.3), open)
	K.put(s.Fill, CFrame.new(SUN + V(0, 0, 17)) * FLAT, V(1, 150 * grow, 150 * grow), view.Magic:Lerp(rgb(60, 30, 90), 0.2), open)
	K.glow(s.HubGlow, view.Cam, SUN + V(0, 0, 8), 150 * grow, 150 * grow, view.Magic, open * 0.35)

	-- scraps of paper: out of the box, out of the ripped sun, and trailing behind the dart
	for i, p in s.Scraps do
		local a, r = hash(i, 21) * math.pi * 2, hash(i, 22)
		local size2 = 0.7 + hash(i, 23) * 1.1
		local pos, alpha
		if t < T.APEX then
			local u = t - T.LAUNCH
			pos = V(math.cos(a) * (3 + 16 * r) * u, 3 + (16 + 24 * hash(i, 24)) * u - 14 * u * u, math.sin(a) * (3 + 16 * r) * u)
			alpha = if u > 0 and u < 1.3 then 1 else 0
		elseif t < T.RAYS then
			local u = outCubic(span(t, T.APEX, T.APEX + 1.6))
			pos = SUN + V(math.cos(a) * (20 + 70 * r) * u, math.sin(a) * (20 + 60 * r) * u - 24 * u * u, -12 - 50 * hash(i, 24) * u)
			size2 *= 2.4
			alpha = 1
		else
			local life = (t * 1.6 + hash(i, 25)) % 1
			local from = planeAt(math.max(BACK_OUT, t - 0.05 - life * 0.3))
			pos = from + V(math.cos(a), math.sin(a), 0) * (3 + 8 * r * life)
			size2 *= 0.8
			-- none of them right in front of the camera
			local near = ((K.Origin * CFrame.new(pos)).Position - view.Cam.Position).Magnitude < 26
			alpha = if t < T.IMPACT and i % 3 == 0 and not near then 1 else 0
		end
		K.put(p, CFrame.new(pos) * CFrame.Angles(t * 6 + i, t * 4, i), V(size2 * 1.5, 0.12, size2), if t >= T.APEX and i % 2 == 0 then view.Magic else CRAYON[i % 6 + 1], alpha)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local pos = path(CAMERA, t)
	if aspect < 1 then -- phones: step back, so both halves of the sun fit
		pos -= V(0, 0, 55) * smooth(span(t, 5.5, T.APEX)) * (1 - smooth(span(t, 7.7, 8.8)))
	end
	-- look a bit ahead of the plane; hold on the sun until the dart rushes past, then turn after it
	local look = V(0, 5.4, 0):Lerp(planeAt(math.min(t + 0.03, T.APEX)) + V(0, 2, 0), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.35)))
	look = look:Lerp(SUN + V(0, 2, 0), smooth(span(t, 5.7, T.APEX)))
	if t > BACK_OUT then
		look = look:Lerp(planeAt(t), smooth(span(t, 7.6, 8.05)))
		look = look:Lerp(V(0, 2, -4), smooth(span(t, 8.6, T.IMPACT)) * 0.6)
	end
	local fov = lerp(46, 72, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))) + 8 * smooth(span(t, 8, 9.4))
	local bank = -path(PLANE_UP, t + 0.1).X * 0.012 * (1 - span(t, 6, T.APEX)) * span(t, T.LAUNCH, T.LAUNCH + 0.6)
	return pos, look, fov, bank + math.sin(span(t, T.RAYS, T.IMPACT) * math.pi) * 0.25
end

return Theme
