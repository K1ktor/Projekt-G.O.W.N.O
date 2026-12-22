--!nonstrict
-- Squad Crate, "Team combo": four little heroes with capes jump out of the crate and fly together over floating islands,
-- with us right in front of their faces. They loop around each other, high-five in pairs, then crash together into one
-- huge four-part star in the rarity colour, twist down as one rope and land side by side behind the influencer.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local TEAM = { rgb(30, 110, 255), rgb(240, 40, 50), rgb(40, 200, 70), rgb(255, 190, 20) }
local TEAM2 = { rgb(120, 200, 255), rgb(255, 150, 110), rgb(170, 255, 130), rgb(255, 236, 130) } -- trails
local STAR = V(0, 150, -420) -- where they meet (they fly towards the camera, away from the crate)
local CLAP1, CLAP2, SPLIT = T.LAUNCH + 1.35, T.LAUNCH + 2.0, T.LAUNCH + 2.4
local TRAIL = 9 -- pieces of one trail
local ROPE = 26 -- pieces of one strand of the rope

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(8, 18, 84), rgb(12, 34, 122), rgb(18, 66, 162), rgb(52, 116, 186), rgb(22, 66, 144), rgb(10, 28, 92) },
	SkyRoof = { rgb(5, 10, 56), rgb(6, 14, 70), rgb(8, 18, 84) },
	Ambient = rgb(150, 160, 185),
	Disc = rgb(16, 30, 92),
	DiscGlow = rgb(60, 130, 255),
	Back = { rgb(30, 70, 180), rgb(90, 180, 255) },
	Confetti = TEAM,
	Mist = { rgb(60, 100, 170), rgb(80, 130, 190), rgb(110, 160, 210) },
	HaloColor = rgb(110, 190, 255),
	Magic = { rgb(90, 130, 200), rgb(60, 150, 255), rgb(110, 210, 255) },
	LaunchFlash = 0.7,
	ApexFlash = 0.5,
	Shakes = { { T.LAUNCH, 1.1, 0.6 }, { CLAP1, 0.8, 0.3 }, { CLAP2, 0.8, 0.3 }, { T.APEX, 2, 0.7 }, { T.RAYS + 0.1, 0.6, 1.2 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 0.9, 1 },
		{ T.LAUNCH, "RocketLaunch", 0.7, 1.1 },
		{ T.LAUNCH + 0.08, "JumpLaunch", 0.7, 0.9 },
		{ T.LAUNCH + 0.18, "JumpLaunch", 0.7, 1.05 },
		{ T.LAUNCH + 0.28, "JumpLaunch", 0.7, 1.2 },
		{ T.LAUNCH + 0.38, "JumpLaunch", 0.7, 1.35 },
		{ T.LAUNCH + 0.8, "Whoosh", 0.8, 0.9 },
		{ CLAP1, "HeavyHit", 1, 1.3 },
		{ CLAP1, "Firework", 0.6, 1.2 },
		{ T.LAUNCH + 1.7, "Whoosh", 0.7, 1.1 },
		{ CLAP2, "HeavyHit", 1, 1.5 },
		{ CLAP2, "Firework", 0.6, 1.4 },
		{ SPLIT, "NitroBoost", 0.8, 1.2 },
		{ T.APEX, "RebirthBoom", 1, 1.1 },
		{ T.APEX + 0.1, "BattleSpecial", 0.8, 1 },
		{ T.APEX + 0.6, "LevelUp", 0.7, 1 },
		{ T.RAYS, "RocketLaunch", 0.8, 0.8 },
		{ T.RAYS + 0.5, "Whoosh", 0.9, 0.7 },
		{ T.RAYS + 1.1, "Whoosh", 0.9, 0.9 },
		{ T.IMPACT - 0.1, "Land", 1, 0.8 },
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

-- middle of the formation
local PATH = {
	{ T.LAUNCH, V(0, 3, 0) },
	{ T.LAUNCH + 0.5, V(0, 26, -30) },
	{ CLAP1, V(-14, 62, -140) },
	{ CLAP2, V(12, 104, -262) },
	{ SPLIT + 0.1, V(0, 140, -345) },
	{ T.APEX, STAR },
}
local function middle(t: number): Vector3
	return (fly(PATH, t))
end
-- how close two heroes are to clapping hands
local function near(t: number, at: number): number
	return smooth(span(t, at - 0.36, at)) * (1 - smooth(span(t, at + 0.06, at + 0.4)))
end

-- where hero i flies before the star
local function hero(i: number, t: number): Vector3
	local out = smooth(span(t, T.LAUNCH + 0.02 + i * 0.05, T.LAUNCH + 0.6))
	-- circling around the middle; the circle tightens into a braid and opens again
	local a = (i - 0.5) * math.pi / 2 + 2.6 * smooth(span(t, T.LAUNCH + 0.45, T.LAUNCH + 1.2)) + 2.6 * smooth(span(t, CLAP1 + 0.25, CLAP2 - 0.1))
	local r = 17 * out + 2 * math.sin(t * 5 + i)
	local offset = V(math.cos(a) * r * 1.3, math.sin(a) * r * 0.72, math.sin(t * 3 + i * 1.7) * 4)
	-- 1 claps with 2, later 3 with 4
	for k, at in { CLAP1, CLAP2 } do
		if math.ceil(i / 2) == k then
			local side = if i % 2 == 0 then 1 else -1
			offset = offset:Lerp(V(side * 12.6, 0, -5), near(t, at))
		elseif near(t, at) > 0 then
			offset = offset:Lerp(V((if i % 2 == 0 then 1 else -1) * 30, 9, 26), near(t, at)) -- make room and watch
		end
	end
	-- all four fan out and dive at each other
	local split = smooth(span(t, SPLIT, SPLIT + 0.36))
	local dive = span(t, SPLIT + 0.36, T.APEX) ^ 2
	local q = (i - 0.5) * math.pi / 2
	offset = offset:Lerp(V(math.cos(q) * 78, math.sin(q) * 52, 0) * (1 - dive), split)
	return middle(t) + offset
end

-- strand i of the rope at u (0 = star, 1 = crate)
local function rope(i: number, u: number, t: number): Vector3
	local a = i * math.pi / 2 + u * 15 - t * 5
	local r = lerp(24, 3, smooth(span(u, 0.5, 1)))
	local mid = V(math.sin(u * math.pi) * 40, lerp(STAR.Y, 5, u) + math.sin(u * math.pi) * 16, lerp(STAR.Z, 0, u))
	return mid + V(math.cos(a) * r, math.sin(a) * r, 0)
end
local function ropeHead(t: number): number
	local u = span(t, T.RAYS + 0.05, T.IMPACT - 0.08)
	return u * u * (1.7 - 0.7 * u)
end

local function newStar(folder: Instance, name: string): any
	local s = {}
	for i = 1, 4 do
		s[i] = K.newPart(folder, name, "Block", K.WHITE)
	end
	return s
end
-- sparkle with four long points
local function placeStar(s: any, cf: CFrame, size: number, color: Color3, alpha: number)
	for i, p in s do
		local long = i <= 2
		local l = size * (if long then 1 else 0.55)
		K.put(p, cf * CFrame.Angles(0, 0, math.rad(({ 0, 90, 45, 135 })[i])), V(l, l * 0.13, size * 0.05), color, alpha)
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { World = {}, Heroes = {}, Clouds = {} }
	local function still(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): any
		local p = K.solid(folder, name, shape, size, cf, color, material)
		table.insert(s.World, { Part = p, Color = color })
		return p
	end
	-- floating islands: grass, earth, rock below, a few block trees, some with a waterfall
	local islands = {
		{ -74, -14, 74, 46 }, { 78, 0, 118, 50 }, { -92, 22, 190, 58 }, { 88, 52, 232, 46 }, { -120, 78, 300, 66 }, { 126, 86, 350, 64 },
		{ -60, 40, 330, 34 }, { 64, 18, 180, 26 }, { -190, 40, 420, 90 }, { 200, 30, 460, 100 }, { 0, 20, 470, 90 }, { -48, -36, 130, 40 }, { 170, -20, 180, 60 }, { -180, -30, 160, 64 },
	}
	for i, d in islands do
		local cf = CFrame.new(d[1], d[2], 330 - d[3] * 1.5) * CFrame.Angles(0, hash(i, 1) * 2 - 1, 0)
		local w = d[4]
		still("Grass", "Block", V(w, 5, w * 0.8), cf, rgb(40, 124, 60):Lerp(rgb(72, 146, 50), hash(i, 2)))
		still("Earth", "Block", V(w * 0.9, 8, w * 0.7), cf * CFrame.new(0, -6, 0), rgb(134, 88, 58))
		still("Rock", "Block", V(w * 0.64, 14, w * 0.5), cf * CFrame.new(w * 0.04, -16, 0), rgb(98, 96, 124))
		still("Rock", "Block", V(w * 0.3, 16, w * 0.26), cf * CFrame.new(-w * 0.03, -29, 0), rgb(78, 76, 106))
		for k = 1, if i <= 8 then 3 else 2 do
			local x, z = (hash(i * 10 + k, 3) - 0.5) * w * 0.7, (hash(i * 10 + k, 4) - 0.5) * w * 0.5
			local h = 7 + hash(i * 10 + k, 5) * 6
			still("Trunk", "Block", V(2.2, h, 2.2), cf * CFrame.new(x, 2 + h / 2, z), rgb(112, 72, 48))
			still("Leaves", "Block", V(9, 8, 9), cf * CFrame.new(x, 4 + h, z), rgb(40, 132, 74))
			still("Leaves", "Block", V(5.5, 5, 5.5), cf * CFrame.new(x, 10 + h, z), rgb(60, 160, 84))
		end
		if i % 3 == 1 then
			still("Water", "Block", V(w * 0.2, 60, 2), cf * CFrame.new(w * 0.2, -27.6, -w * 0.4 - 1), rgb(90, 190, 240))
		end
	end
	for i = 1, 60 do
		local side = if i % 2 == 0 then 1 else -1
		local z = -520 + hash(i, 6) * 860
		local w = 34 + hash(i, 7) * 60
		local x = side * ((if i % 4 == 0 then 150 else 60) + hash(i, 8) * 330)
		local y = -70 + hash(i, 9) * 50 + (if i % 4 == 0 then 150 else 0)
		still("Cloud", "Ellipsoid", V(w, w * 0.34, w * 0.6), CFrame.new(x, y, z), rgb(118, 142, 192):Lerp(rgb(74, 104, 168), hash(i, 10)))
		s.World[#s.World].Cloud = true
	end

	-- the heroes
	for i = 1, 4 do
		local h = { Trail = {}, Rope = {}, Cape = {} }
		local c = TEAM[i]
		local function part(color: Color3, neon: boolean?): any
			return K.newPart(folder, "Hero", "Block", color, if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		end
		h.Head, h.Hair, h.Visor = part(rgb(238, 186, 150)), part(c:Lerp(K.BLACK, 0.35)), part(K.WHITE, true)
		h.Body, h.Badge = part(c), part(K.WHITE, true)
		h.Arms, h.Fists = { part(c), part(c) }, { part(rgb(232, 180, 146)), part(rgb(232, 180, 146)) }
		h.Legs = { part(c:Lerp(K.BLACK, 0.45)), part(c:Lerp(K.BLACK, 0.45)) }
		for k = 1, 3 do
			h.Cape[k] = part(c:Lerp(TEAM2[i], 0.25 + k * 0.12))
		end
		for k = 1, TRAIL do
			h.Trail[k] = K.newPart(folder, "Trail", "Cylinder", TEAM2[i])
		end
		for k = 1, ROPE do
			h.Rope[k] = K.newPart(folder, "Rope", "Cylinder", c, Enum.Material.Neon)
		end
		h.Glow = K.newCard(folder, "glow", 1.2)
		s.Heroes[i] = h
	end
	s.Claps = { newStar(folder, "Clap"), newStar(folder, "Clap") }
	s.ClapText = { K.newText(folder, "HIGH FIVE!", K.WHITE, rgb(20, 40, 120)), K.newText(folder, "TEAM UP!", K.WHITE, rgb(20, 40, 120)) }
	-- the big star: every hero makes one point (stack of shrinking blocks)
	s.Points = {}
	for i = 1, 4 do
		s.Points[i] = {}
		for k = 1, 7 do
			s.Points[i][k] = K.newPart(folder, "Point", "Block", TEAM[i], Enum.Material.Neon)
		end
	end
	s.Rim = {} -- dark outline, so the star stands out from its own light
	for i = 1, 28 do
		s.Rim[i] = K.newPart(folder, "Rim", "Block", K.BLACK, Enum.Material.SmoothPlastic)
	end
	s.Core = K.newPart(folder, "Core", "Block", K.WHITE)
	s.StarGlow = K.newCard(folder, "glow", 1.3)
	s.Rays = {}
	for i = 1, 16 do
		s.Rays[i] = K.newCard(folder, "ray", 1.3)
	end
	s.Ring = {}
	for i = 1, 28 do
		s.Ring[i] = K.newPart(folder, "Ring", "Block", K.WHITE)
	end
	s.Shown = -1
	for _, w in s.World do
		w.Part.Transparency = 1
	end
	return s
end

-- a hero: the face looks along -Z of cf; reach = arm stretched to the side (-1, 0, 1)
local function placeHero(h: any, cf: CFrame, size: number, t: number, i: number, reach: number, stand: boolean, shade: number, alpha: number)
	local function p(part: any, at: CFrame, sz: Vector3)
		h.Paint = h.Paint or {}
		h.Paint[part] = h.Paint[part] or part.Color
		K.put(part, cf * CFrame.new(at.Position * size) * at.Rotation, sz * size, h.Paint[part]:Lerp(K.BLACK, shade), alpha)
	end
	p(h.Head, CFrame.new(0, 3.1, 0), V(2.3, 2.1, 2.2))
	p(h.Hair, CFrame.new(0, 3.95, 0.12), V(2.5, 0.9, 2.5))
	p(h.Visor, CFrame.new(0, 3.1, -1.06), V(1.7, 0.55, 0.3))
	p(h.Body, CFrame.new(0, 0.8, 0), V(2.6, 2.7, 1.5))
	p(h.Badge, CFrame.new(0, 1.1, -0.75) * CFrame.Angles(0, 0, math.rad(45)), V(0.9, 0.9, 0.2))
	for k = 1, 2 do
		local side = if k == 1 then -1 else 1
		-- one fist up in flight, both down when standing
		local swing = math.rad(side * (if stand then 24 elseif side == (if i % 2 == 0 then 1 else -1) then 165 else 30))
		if reach == side then
			swing = math.rad(side * 105)
		end
		local arm = CFrame.new(side * 1.7, 1.8, 0) * CFrame.Angles(0, 0, swing)
		p(h.Arms[k], arm * CFrame.new(0, -1.3, 0), V(0.95, 2.6, 1))
		p(h.Fists[k], arm * CFrame.new(0, -2.8, 0), V(1.25, 1.1, 1.3))
		p(h.Legs[k], CFrame.new(side * 0.7, -1.8, 0) * CFrame.Angles(if stand then 0 else math.sin(t * 12 + i + k * 3) * 0.2, 0, 0), V(1.1, 2.7, 1.2))
	end
	local at = CFrame.new(0, 2, 0.95)
	for k = 1, 3 do
		at = at * CFrame.Angles((if stand then -0.1 elseif k == 1 then -0.75 else -0.12) + math.sin(t * (if stand then 3 else 13) - k * 1.1 + i) * (if stand then 0.08 else 0.22), 0, 0)
		p(h.Cape[k], at * CFrame.new(0, -0.95, 0), V(2.7 + k * 0.5, 2, 0.25))
		at = at * CFrame.new(0, -1.85, 0)
	end
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local inside = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local flying = inside and not landed
	local final = view.Reveal >= 0
	local magic = view.Magic
	local apex = t >= T.APEX
	local flood = smooth(span(t, T.APEX, T.APEX + 0.4)) * (1 - 0.6 * smooth(span(t, T.RAYS + 0.5, T.IMPACT)))
	local key = if final then 9 elseif inside then 1 + math.floor(flood * 20) / 20 else 0
	if s.Shown ~= key then
		s.Shown = key
		for _, w in s.World do
			w.Part.Transparency = if inside then 0 else 1
			w.Part.Color = if final then w.Color:Lerp(rgb(14, 30, 96), 0.5) else w.Color:Lerp(magic, flood * (if w.Cloud then 0.7 else 0.4))
		end
	end

	-- heroes: flying to the star, inside the rope's head, standing guard at the end
	local down = ropeHead(t)
	for i, h in s.Heroes do
		if landed then
			local side = if i % 2 == 0 then 1 else -1
			local far = if i <= 2 then 7 else 11.5
			local drop = 1 - outCubic(span(t, T.IMPACT, T.IMPACT + 0.3))
			local cf = CFrame.new(side * far, 2.6 + drop * 20 + math.abs(math.sin(t * 3 + i * 0.8)) * 0.4, if i <= 2 then 9 else 14) * CFrame.Angles(0, side * 0.25, 0)
			placeHero(h, cf, 0.82, t, i, if final then side * (if i <= 2 then 1 else 0) else 0, true, if final then 0.18 else 0.5, 1)
		elseif flying and (t < T.APEX or t >= T.RAYS) then
			local at, ahead, size
			if t < T.APEX then
				at, ahead, size = hero(i, t), hero(i, t + 0.05), 2.5 + 1.6 * smooth(span(t, SPLIT, SPLIT + 0.36))
			else
				at, ahead, size = rope(i, down, t), rope(i, math.min(1.02, down + 0.02), t + 0.02), 2.6 - 0.9 * smooth(span(down, 0.6, 1))
			end
			local dir = ahead - at
			local fwd = if t < T.APEX then V(0, 0, -1) else V(0, -0.3, 1).Unit
			if dir.Magnitude > 0.01 then
				fwd = (dir.Unit + fwd * 1.6).Unit
			end
			-- half upright and leaning into the flight, so that the face can be seen; one barrel roll after the start
			local lean = if t < T.APEX then 0.35 else 1.1
			local up = (V(0, 1, 0) + fwd * lean).Unit
			local side = up:Cross(fwd * -1).Unit
			local cf = CFrame.fromMatrix(at, side, up, side:Cross(up))
			local roll = math.sin(t * 6 + i * 1.6) * 0.25 + math.pi * 2 * smooth(span(t, T.LAUNCH + 0.55 + i * 0.07, T.LAUNCH + 1))
			local pair = if i <= 2 then near(t, CLAP1) else near(t, CLAP2)
			local reach = if pair > 0.35 and t < T.APEX then (if i % 2 == 0 then -1 else 1) else 0
			placeHero(h, cf * CFrame.Angles(0, 0, roll * (1 - pair)), size, t, i, reach, false, 0, 1)
			local tail = fwd * (-2.5 * size) - up * size
			for k, p in h.Trail do
				local a = if t < T.APEX then hero(i, math.max(T.LAUNCH, t - 0.02 - k * 0.032)) else at
				local b = if t < T.APEX then hero(i, math.max(T.LAUNCH, t - 0.052 - k * 0.032)) else a
				K.line(p, a + tail, b + tail, 2.6 * (1 - k / (TRAIL + 2)), TEAM2[i], if t < T.APEX and t > T.LAUNCH + 0.12 then 0.9 - k * 0.05 else 0)
			end
			K.glow(h.Glow, view.Cam, at - fwd * 3 * size, 11 * size, 11 * size, TEAM[i], 0.25)
		else
			placeHero(h, CFrame.new(), 1, t, i, 0, false, 0, 0)
			for _, p in h.Trail do
				K.hide(p)
			end
			K.glow(h.Glow, view.Cam, V(0, 0, 0), 0, 0, magic, 0)
		end
		-- its strand of the rope, from the star down to the heroes
		for k, p in h.Rope do
			local from = math.max(0, down - 0.5) -- the end of the rope follows
			local a, b = lerp(from, down, (k - 1) / ROPE), lerp(from, down, k / ROPE)
			K.line(p, rope(i, a, t), rope(i, b, t), 3.4 - 1.2 * smooth(down), TEAM[i]:Lerp(magic, 0.15), if t > T.RAYS + 0.08 and flying then 1 else 0)
		end
	end

	-- high fives
	for k, c in s.Claps do
		local at = ({ CLAP1, CLAP2 })[k]
		local u = span(t, at - 0.02, at + 0.42)
		local on = if u > 0 and u < 1 then 1 - u * u else 0
		local pos = middle(t) + V(0, 5, -8)
		placeStar(c, CFrame.new(pos) * CFrame.Angles(0, 0, u * 0.9), 8 + 24 * outCubic(u), (TEAM2[k * 2 - 1]):Lerp(K.WHITE, 0.5), on)
		local pop = outBack(span(t, at, at + 0.14))
		K.placeText(s.ClapText[k], CFrame.new(pos + V(0, -15, -8)) * CFrame.Angles(0, 0, if k == 1 then 0.1 else -0.1), 26 * pop, 6.5 * pop, if t >= at and t < at + 0.5 then math.min(1, (at + 0.5 - t) * 6) else 0)
	end

	-- the team star: four coloured points, then the rarity colour runs through them from the middle
	local hit = outBack(span(t, T.APEX - 0.02, T.APEX + 0.3))
	local shrink = 1 - smooth(span(t, T.RAYS + 0.05, T.RAYS + 0.8))
	local starOn = if t >= T.APEX - 0.02 and flying and shrink > 0.02 then 1 else 0
	local pulse = 1 + 0.05 * math.sin(t * 9) + 0.12 * math.sin(span(t, T.APEX + 0.55, T.APEX + 0.85) * math.pi)
	local turn = CFrame.new(STAR) * CFrame.Angles(0, 0, 0.35 * math.sin((t - T.APEX) * 1.4) + 6 * smooth(span(t, T.RAYS - 0.1, T.RAYS + 0.8)))
	local size = 1.15 * math.max(0.02, hit * shrink) * pulse
	for i, point in s.Points do
		local a = turn * CFrame.Angles(0, 0, (i - 1) * math.pi / 2)
		for k, p in point do
			local u = (k - 1) / #point
			local fill = smooth(span(t, T.APEX + 0.35 + u * 0.35, T.APEX + 0.6 + u * 0.35))
			local w = 34 * (1 - u) ^ 1.7 + 3
			local c = TEAM[i]:Lerp(magic, fill * (if k >= #point - 1 then 0 else 1)):Lerp(K.WHITE, 0.35 * math.sin(fill * math.pi))
			K.put(p, a * CFrame.new(0, (9 + (k - 1) * 9.4) * size, (k % 2) * 0.6), V(w * size, 9.8 * size, (13 - k) * size), c, starOn)
			K.put(s.Rim[(i - 1) * 7 + k], a * CFrame.new(0, (9.6 + (k - 1) * 9.4) * size, 9 * size), V((w + 7) * size, 13 * size, 2), rgb(12, 20, 74):Lerp(magic, 0.12), starOn)
		end
	end
	K.put(s.Core, turn * CFrame.new(0, 0, -5 * size) * CFrame.Angles(0, 0, math.rad(45) + t), V(15, 15, 8) * size, magic:Lerp(K.WHITE, 0.55), starOn)
	K.glow(s.StarGlow, view.Cam, STAR + V(0, 0, 40), 520 * hit * shrink, 520 * hit * shrink, magic, starOn * 0.22)
	for i, c in s.Rays do
		local len = 380 * outCubic(span(t, T.APEX, T.APEX + 0.45))
		K.placeCard(c, K.Origin * CFrame.new(STAR + V(0, 0, 60)) * CFrame.Angles(0, 0, i / #s.Rays * math.pi * 2 - t * 0.3) * CFrame.new(0, len / 2 + 60, 0), if i % 2 == 0 then 90 else 46, len, if i % 2 == 0 then magic else TEAM[1 + math.floor(i / 2) % 4]:Lerp(magic, flood * 0.6), starOn * shrink * 0.5)
	end
	local wave = span(t, T.APEX, T.APEX + 0.8)
	for i, p in s.Ring do
		local a = i / #s.Ring * math.pi * 2
		local r = 20 + 210 * outCubic(wave)
		K.put(p, CFrame.new(STAR) * CFrame.Angles(0, 0, a) * CFrame.new(r, 0, 0), V(10 * (1 - wave) + 0.5, r * 0.235, 3), TEAM[i % 4 + 1]:Lerp(K.WHITE, 0.25), if wave > 0 and wave < 1 then 1 - wave else 0)
	end
end

-- point in front of the flying team
local function ahead(t: number, off: Vector3): Vector3
	return middle(t) + off
end
local WAY = {
	{ T.LAUNCH, V(0, 1.6, -13), V(0, 5.4, 0), 46, 0 },
	{ T.LAUNCH + 0.45, ahead(T.LAUNCH + 0.45, V(4, -6, -44)), ahead(T.LAUNCH + 0.45, V(0, 3, 0)), 68, 0.1 },
	{ T.LAUNCH + 0.9, ahead(T.LAUNCH + 0.9, V(16, -7, -42)), ahead(T.LAUNCH + 0.9, V(0, 5, 0)), 74, -0.2 },
	{ CLAP1, ahead(CLAP1, V(-5, -2, -44)), ahead(CLAP1, V(0, 5, 0)), 64, 0.08 },
	{ T.LAUNCH + 1.7, ahead(T.LAUNCH + 1.7, V(-16, 6, -44)), ahead(T.LAUNCH + 1.7, V(0, 5, 0)), 74, 0.2 },
	{ CLAP2, ahead(CLAP2, V(5, -3, -44)), ahead(CLAP2, V(0, 5, 0)), 64, -0.08 },
	{ SPLIT + 0.35, STAR + V(0, -10, -100), STAR + V(0, 2, 0), 74, 0 },
	{ T.APEX, STAR + V(0, -18, -146), STAR + V(0, -17, 0), 70, 0 },
	{ T.APEX + 0.7, STAR + V(-12, -24, -156), STAR + V(0, -18, 0), 68, -0.04 },
	{ T.RAYS, STAR + V(-6, -14, -146), STAR + V(0, -14, 0), 70, 0 },
	{ T.RAYS + 0.6, V(14, 152, -452), V(20, 140, -330), 82, 0.2 },
	{ T.RAYS + 1.15, V(34, 116, -262), V(30, 84, -150), 84, -0.2 },
	{ T.RAYS + 1.55, V(14, 54, -112), V(8, 22, -20), 76, 0.1 },
	{ T.IMPACT, V(0, 6, -27), V(0, 5, 0), 60, 0 },
}

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local pos, look, fov, roll = fly(WAY, t)
	if aspect < 1 then -- phones: further back, so that all four fit
		pos -= V(0, 0, 14 * smooth(span(t, T.LAUNCH + 0.2, T.LAUNCH + 0.8)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.6))))
		pos -= V(0, 0, 46 * smooth(span(t, SPLIT - 0.2, T.APEX)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.6))))
	end
	return pos, look, fov, roll
end

return Theme
