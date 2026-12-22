--!nonstrict
-- Viral crate, "One like": a single phone jumps out of the crate and posts. Its heart wakes up two phones, those wake
-- four, then eight... until a whole wall of phones is on and the counter hits 1B. At the climax the wall draws one
-- beating heart in the rarity colour, then it breaks like a tsunami and everything pours back to the crate's place.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local COLS, ROWS = 23, 13
local PX, PY = 6.4, 9.8 -- distance between phones
local CENTER = V(0, 78, 30) -- the first phone, middle of the wall
local FINAL = V(0, 46, 100) -- the wall behind the influencer
local POST = T.LAUNCH + 0.62 -- the first phone posts
local DOUBLE = 0.255 -- seconds until twice as many phones are on
local SCREENS = { rgb(255, 196, 20), rgb(255, 196, 20), rgb(255, 120, 30), rgb(255, 70, 130), rgb(40, 190, 240), rgb(255, 214, 80) }
local OFF, CASE = rgb(26, 22, 44), rgb(58, 50, 84)

local Theme = {
	Floor = false,
	Crate = false,
	Use = { Stars = true },
	SkyWall = { rgb(12, 8, 26), rgb(22, 14, 40), rgb(52, 26, 52), rgb(124, 62, 30), rgb(62, 28, 34), rgb(14, 8, 20) },
	SkyRoof = { rgb(6, 4, 16), rgb(9, 6, 20), rgb(12, 8, 26) },
	Ambient = rgb(165, 150, 170),
	Disc = rgb(40, 20, 44),
	DiscGlow = rgb(255, 160, 40),
	Back = { rgb(120, 70, 20), rgb(255, 190, 40) },
	Confetti = { rgb(255, 200, 30), rgb(255, 80, 140), rgb(60, 200, 245) },
	Mist = { rgb(40, 22, 40), rgb(60, 32, 40), rgb(84, 46, 36) },
	HaloColor = rgb(255, 190, 40),
	Magic = { rgb(190, 160, 70), rgb(255, 150, 40), rgb(255, 206, 40) },
	LaunchFlash = 0.7,
	ApexFlash = 0.45,
	Shakes = { { T.LAUNCH, 1.1, 0.6 }, { POST, 0.4, 0.25 }, { T.APEX, 1.6, 0.6 }, { T.APEX + 0.55, 0.7, 0.25 }, { T.APEX + 0.98, 0.7, 0.25 }, { T.RAYS + 0.7, 1.1, 1.2 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 0.9, 1.1 },
		{ T.LAUNCH, "JumpLaunch", 0.9, 1 },
		{ T.LAUNCH + 0.2, "Whoosh", 0.7, 1.2 },
		{ POST, "Camera", 1, 1 },
		{ POST + 0.05, "Notify", 0.9, 1 },
		{ T.APEX - 0.35, "RebirthCharge", 0.4, 1.7 },
		{ T.APEX, "RebirthBoom", 1, 1.1 },
		{ T.APEX + 0.55, "HeavyHit", 0.9, 0.6 },
		{ T.APEX + 0.7, "HeavyHit", 0.7, 0.5 },
		{ T.APEX + 0.98, "HeavyHit", 0.9, 0.6 },
		{ T.APEX + 1.13, "HeavyHit", 0.7, 0.5 },
		{ T.RAYS, "Whoosh", 0.9, 0.5 },
		{ T.RAYS + 0.55, "SandWind", 0.8, 1.2 },
		{ T.RAYS + 0.7, "Explosion", 0.7, 0.7 },
		{ T.RAYS + 1.2, "Coins", 0.8, 1.2 },
		{ T.RAYS + 1.5, "Coins", 0.9, 1.4 },
	},
}
for i = 1, 8 do -- each wave of likes one tone higher
	table.insert(Theme.Sounds, { POST + 0.1 + i * DOUBLE, "Notify", 0.75, 0.9 + i * 0.12 })
end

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

-- the big heart, drawn with phones (top row first)
local PICTURE = {
	"...#####...#####...",
	".########.########.",
	"###################",
	"###################",
	"###################",
	".#################.",
	"..###############..",
	"....###########....",
	"......#######......",
	"........###........",
	".........#.........",
}
local function inHeart(col: number, row: number): boolean
	local line = PICTURE[ROWS - row]
	local k = col - (COLS - 19) / 2
	return line ~= nil and k >= 1 and line:sub(k, k) == "#"
end

-- a flat heart facing the camera: two discs and a square on its corner
local function newHeart(folder: Instance): any
	return { K.newPart(folder, "Heart", "Cylinder", K.WHITE), K.newPart(folder, "Heart", "Cylinder", K.WHITE), K.newPart(folder, "Heart", "Block", K.WHITE) }
end
local function placeHeart(h: any, cf: CFrame, size: number, color: Color3, alpha: number)
	local a = size * 0.58
	local turn = CFrame.Angles(0, math.rad(90), 0)
	K.put(h[1], cf * CFrame.new(-a * 0.353, a * 0.353, 0) * turn, V(size * 0.24, a, a), color, alpha)
	K.put(h[2], cf * CFrame.new(a * 0.353, a * 0.353, 0) * turn, V(size * 0.24, a, a), color, alpha)
	K.put(h[3], cf * CFrame.Angles(0, 0, math.rad(45)), V(a, a, size * 0.24), color, alpha)
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Phones = {}, Likes = {}, Near = {} }
	local list = {}
	for r = 1, ROWS do
		for c = 1, COLS do
			local x, y = (c - (COLS + 1) / 2) * PX, (r - (ROWS + 1) / 2) * PY
			local id = r * 100 + c
			table.insert(list, { X = x, Y = y, Row = (r - 1) / (ROWS - 1), Far = math.sqrt(x * x + y * y * 1.1) + hash(id, 1) * (if math.abs(x) + math.abs(y) < 1 then 0 else 7), Id = id, Heart = inHeart(c, r) })
		end
	end
	table.sort(list, function(a, b)
		return a.Far < b.Far
	end)
	for i, p in list do
		p.On = POST + math.log(i, 2) * DOUBLE -- 1, 2, 4, 8... are on
		p.Color = if i == 1 then rgb(255, 190, 10) else SCREENS[1 + math.floor(hash(p.Id, 2) * #SCREENS)]
		p.Case = K.newPart(folder, "Case", "Block", CASE, Enum.Material.SmoothPlastic)
		p.Screen = K.newPart(folder, "Screen", "Block", OFF, Enum.Material.Neon)
		s.Phones[i] = p
	end
	-- the first phone has a heart on its screen, a camera dot and a button
	s.First = newHeart(folder)
	s.Dot = K.newPart(folder, "Dot", "Ball", rgb(120, 220, 255))
	s.Button = K.newPart(folder, "Button", "Block", K.WHITE)
	for i = 1, 26 do
		s.Likes[i] = newHeart(folder)
	end
	s.Count = {}
	for i, text in { "1 LIKE", "10 LIKES", "1K LIKES", "1M LIKES", "1B LIKES!" } do
		s.Count[i] = K.newText(folder, text, if i == 5 then rgb(255, 214, 60) else K.WHITE, rgb(30, 14, 40))
	end
	-- giant phones far away on both sides
	s.Giants = {}
	for i = 1, 12 do
		s.Giants[i] = { K.newPart(folder, "GiantCase", "Block", CASE, Enum.Material.SmoothPlastic), K.newPart(folder, "GiantScreen", "Block", OFF) }
	end
	s.Back = K.newCard(folder, "glow", 1.3)
	s.Ring = {}
	for i = 1, 24 do
		s.Ring[i] = K.newPart(folder, "Ring", "Block", K.WHITE)
	end
	s.Goal = newHeart(folder) -- grows on the crate's place while everything pours into it
	s.GoalGlow = K.newCard(folder, "glow", 1.4)
	return s
end

-- where the first phone is while it jumps out of the crate
local function jump(t: number): Vector3
	local u = span(t, T.LAUNCH, POST - 0.08)
	return V(0, 3, 0):Lerp(CENTER, smooth(u))
end
-- heart beat: two thumps
local function beat(t: number): number
	local b = 0
	for _, at in { T.APEX, T.APEX + 0.55, T.APEX + 0.98 } do
		if t >= at then
			b += math.sin(math.min(1, (t - at) / 0.34) * math.pi) * (1 - span(t, at, at + 0.4) * 0.4)
		end
	end
	return b
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local final = view.Reveal >= 0
	local landed = t >= T.IMPACT
	local magic = view.Magic
	local apex = t >= T.APEX
	local thump = beat(t)
	local curl = smooth(span(t, T.RAYS - 0.05, T.RAYS + 0.65))

	for i, p in s.Phones do
		local on = if i == 1 then 1 else span(t, p.On, p.On + 0.22)
		local pop = if on > 0 and on < 1 then math.sin(on * math.pi) else 0
		local pos, turn, size, alpha
		local c = if on > 0 then p.Color:Lerp(K.WHITE, pop * 0.6) else OFF
		if landed then
			-- background: the wall further back, with a quiet hole behind the influencer
			local bend = (p.X / 80) ^ 2 * 40
			local twinkle = 0.5 + 0.5 * math.sin(t * 1.6 + p.X * 0.06 + p.Y * 0.05)
			pos, turn, size, alpha = FINAL + V(p.X * 1.7, p.Y * 1.5, -bend), CFrame.Angles(0, -p.X / 160, 0), 1.5, 1
			local lit = if p.Heart then magic:Lerp(K.BLACK, 0.45) else p.Color:Lerp(OFF, 0.55 + 0.25 * twinkle)
			c = lit:Lerp(OFF, 0.75 * (1 - span(math.abs(p.X), 10, 34)))
		else
			-- a slightly hollow wall; every phone does a flip when its like arrives
			local bend = (p.X / 80) ^ 2 * 26
			pos = CENTER + V(p.X, p.Y, -bend)
			turn = CFrame.Angles(0, -p.X / 130, 0) * CFrame.Angles(0, smooth(on) * math.pi * 2, 0)
			size, alpha = 1 + pop * 0.35, 1
			if i == 1 then
				pos = jump(t)
				local spin = (1 - span(t, T.LAUNCH, POST - 0.05)) ^ 1.5
				turn = CFrame.Angles(spin * 5, spin * 12, spin * 2)
				size = lerp(0.5, 1.15, outCubic(span(t, T.LAUNCH, POST - 0.1))) + 0.35 * math.sin(span(t, POST - 0.05, POST + 0.2) * math.pi)
			elseif t < p.On then
				-- the others wait in the dark and float in
				local wait = span(t, T.LAUNCH + 0.1, T.LAUNCH + 0.6)
				alpha = if wait > 0.02 then 1 else 0
				pos += V(0, 0, 26 * (1 - outCubic(wait)))
			end
			if apex then
				-- a wave runs from the middle to the edge and paints the heart
				local hit = span(t, T.APEX + p.Far * 0.0035, T.APEX + p.Far * 0.0035 + 0.16)
				if p.Heart then
					c = c:Lerp(magic, hit):Lerp(K.WHITE, 0.4 * math.sin(hit * math.pi) + 0.14 * thump)
					local k = 1 + 0.1 * thump * hit
					pos = CENTER + V(p.X * k, p.Y * k, -bend - 13 * outBack(hit) - 10 * thump)
					size = 1 + 0.22 * hit
				else
					c = c:Lerp(OFF:Lerp(magic, 0.1), hit)
					pos += V(0, 0, 10 * hit)
				end
			end
			if curl > 0 then
				-- the wall rears up into a breaking wave...
				local v = p.Row
				local a = v * v * 2.5 * curl
				local lean = V(pos.X * (1 - 0.15 * curl), CENTER.Y - 62 + (pos.Y - CENTER.Y + 62) * (1 - 0.2 * curl * v) + math.sin(a) * 26 * curl, pos.Z - (1 - math.cos(a)) * 52 * curl)
				lean += V(0, math.sin(t * 9 + p.X * 0.12 + v * 5) * 4 * curl, 0)
				-- ...and pours down into the crate's place, crest first
				local start = T.RAYS + 0.45 + 0.62 * (1 - v) + hash(p.Id, 4) * 0.12
				local fall = span(t, start, start + 0.66)
				local f = fall * fall * (1.4 - 0.4 * fall)
				local swirl = CFrame.Angles(0, f * 2.4, 0)
				pos = swirl * V(lean.X * (1 - f), 0, lean.Z * (1 - f)) + V(0, lerp(lean.Y, 5, f ^ 1.3), 0)
				turn = CFrame.Angles(-a * 0.8 - fall * 6 * (hash(p.Id, 5) + 0.3), fall * 7, fall * 3 * (hash(p.Id, 6) - 0.5))
				size *= 1 - 0.75 * f
				alpha = if fall >= 1 then 0 else 1
				c = c:Lerp(magic, if p.Heart then 1 else curl * 0.75)
			end
		end
		if t < T.LAUNCH then
			alpha = 0
		end
		local cf = CFrame.new(pos) * turn
		K.put(p.Case, cf, V(4.6, 7.9, 0.8) * size, if final then CASE:Lerp(K.BLACK, 0.35) else CASE, alpha)
		K.put(p.Screen, cf * CFrame.new(0, 0.1 * size, -0.06 * size), V(3.9, 6.6, 1.1) * size, c, alpha) -- shines on both sides
		if i == 1 then
			local show = if flying and not apex then 1 else 0
			local up = outBack(span(t, POST, POST + 0.22))
			placeHeart(s.First, cf * CFrame.new(0, 0.7 * size, -0.8 * size), math.max(0.05, 3 * up * (1 + 0.12 * math.sin(t * 16))) * size, rgb(255, 50, 90), if up > 0 then show else 0)
			K.put(s.Dot, cf * CFrame.new(0, 3.6 * size, -0.5 * size), V(0.5, 0.5, 0.5) * size, nil, show)
			K.put(s.Button, cf * CFrame.new(0, -2.3 * size, -0.65 * size), V(2.4, 0.5, 0.2) * size, nil, if up > 0 then show else 0)
		end
	end

	for i, g in s.Giants do
		local side = if i % 2 == 0 then 1 else -1
		local k = math.ceil(i / 2)
		local x, y = side * (128 + (k % 3) * 62), CENTER.Y + (if k > 3 then 58 else -46) + hash(i, 31) * 24
		local z = 90 + (k % 3) * 26
		local on = POST + 1.15 + k * 0.14 + (if side > 0 then 0.07 else 0)
		local u = span(t, on, on + 0.25)
		local c = OFF:Lerp(SCREENS[1 + i % #SCREENS]:Lerp(K.BLACK, 0.3), u)
		if final then
			c = SCREENS[1 + i % #SCREENS]:Lerp(OFF, 0.75)
		elseif apex then
			c = c:Lerp(magic:Lerp(K.BLACK, 0.62 - 0.25 * thump), span(t, T.APEX + 0.35, T.APEX + 0.5))
		end
		local wait = smooth(span(t, T.LAUNCH + 0.1, T.LAUNCH + 0.7))
		local cf = CFrame.new(x, y + math.sin(t * 1.3 + i) * 4 - 40 * (1 - wait), z) * CFrame.Angles(0, side * -0.35 + smooth(u) * math.pi * 2, side * 0.08)
		local show = if t >= T.LAUNCH and wait > 0.02 then 1 else 0
		K.put(g[1], cf, V(48, 84, 6), nil, show)
		K.put(g[2], cf * CFrame.new(0, 1, -0.4), V(41, 71, 8), c, show)
	end

	-- likes hop from phone to phone: number n was sent by number n / 2; later they ride the big wave
	for i, h in s.Likes do
		local to = s.Phones[i + 1]
		local from = s.Phones[math.max(1, math.floor((i + 1) / 2))]
		local start = to.On - 0.24
		local u = span(t, start, to.On)
		if u > 0 and u < 1 and flying then
			local a, b = CENTER + V(from.X, from.Y, -1), CENTER + V(to.X, to.Y, -1)
			local arc = math.sin(u * math.pi)
			placeHeart(h, CFrame.new(a:Lerp(b, u) + V(0, arc * 3, -arc * 5)) * CFrame.Angles(0, 0, math.sin(u * 9) * 0.3), 2.2 + 1.6 * arc, rgb(255, 50, 90), 1)
		elseif t >= T.APEX and t < T.RAYS then
			-- a fountain of hearts around the big one
			local life = ((t - T.APEX) * 0.9 + hash(i, 21)) % 1
			local a = hash(i, 22) * math.pi * 2
			local r = 30 + life * 90
			placeHeart(h, CFrame.new(CENTER + V(math.cos(a) * r, math.sin(a) * r * 0.8, -34 - life * 24)) * CFrame.Angles(0, 0, math.sin(t * 5 + i) * 0.4), 11 * math.sin(life * math.pi) * span(t, T.APEX, T.APEX + 0.2) + 0.1, magic:Lerp(K.WHITE, 0.3), 1)
		elseif t >= T.RAYS and flying then
			local start2 = T.RAYS + 0.42 + hash(i, 23) * 0.75
			local f = span(t, start2, start2 + 0.72) ^ 2
			local x, y = (hash(i, 24) - 0.5) * 120, 110 + hash(i, 25) * 30
			local rest = V(x, lerp(CENTER.Y, y, curl), lerp(-20, -62 - hash(i, 26) * 20, curl))
			placeHeart(h, CFrame.new((CFrame.Angles(0, f * 2.2, 0) * V(rest.X * (1 - f), 0, rest.Z * (1 - f))) + V(0, lerp(rest.Y, 6, f), 0)) * CFrame.Angles(0, 0, math.sin(t * 6 + i) * 0.5), 19 * (1 - 0.72 * f) * span(t, T.RAYS, T.RAYS + 0.3) + 0.1, magic:Lerp(K.WHITE, 0.12), if f < 1 then 1 else 0)
		else
			placeHeart(h, CFrame.new(), 1, magic, 0)
		end
	end

	-- counter, hangs in front of the camera under the first phone
	local here = K.Origin:Inverse() * view.Cam
	local times = { POST + 0.02, POST + 0.55, POST + 1.1, POST + 1.6, POST + 2.05, T.APEX }
	for i, c in s.Count do
		local u = span(t, times[i], times[i] + 0.16)
		local wide = math.min(1, view.Aspect * 1.05)
		local k = lerp(1.9, 1, outBack(u)) * wide * (1 + (i - 1) * 0.09)
		local at = here * CFrame.new(math.sin(t * 60) * 0.02 * (1 - u), -3.15, -9) * CFrame.Angles(0, math.pi, math.rad(3))
		K.placeText(c, at, 6 * k, 1.5 * k, if t >= times[i] and t < times[i + 1] and flying then 1 else 0)
	end

	-- light behind the wall and a shock ring at the climax
	K.placeCard(s.Back, K.Origin * CFrame.new(CENTER + V(0, 0, 50)), 560, 420, magic:Lerp(K.BLACK, 0.25), if apex and flying then (0.45 + 0.25 * thump) * (1 - curl) else 0)
	local wave = span(t, T.APEX, T.APEX + 0.7)
	for i, p in s.Ring do
		local a = i / #s.Ring * math.pi * 2
		local r = 20 + 150 * outCubic(wave)
		K.put(p, CFrame.new(CENTER + V(math.cos(a) * r, math.sin(a) * r, -30)) * CFrame.Angles(0, 0, a), V(7 * (1 - wave) + 0.5, r * 0.27, 2), magic:Lerp(K.WHITE, 0.4), if wave > 0 and wave < 1 then 1 - wave else 0)
	end

	-- the heart that swallows the wave
	local fill = span(t, T.RAYS + 1.1, T.IMPACT)
	local size = 3 + 11 * smooth(fill) + math.sin(t * 40) * 0.5
	placeHeart(s.Goal, CFrame.new(0, 5.5, 0) * CFrame.Angles(0, math.sin(t * 7) * 0.3, 0), size, magic:Lerp(K.WHITE, 0.15), if fill > 0 and flying then 1 else 0)
	K.glow(s.GoalGlow, view.Cam, V(0, 6, 5), 20 + 50 * fill, 20 + 50 * fill, magic, if flying then 0.7 * math.min(1, fill * 3) else 0)
end

local C = CENTER
local WAY = {
	{ T.LAUNCH, V(0, 1.6, -13), V(0, 5.4, 0), 46, 0 },
	{ T.LAUNCH + 0.28, V(3, 26, -22), V(0, 44, 12), 66, 0.18 },
	{ POST - 0.02, V(6, C.Y - 3, C.Z - 19), V(0, C.Y - 1, C.Z), 58, 0.1 },
	{ POST + 0.4, V(3, C.Y - 1, C.Z - 20), V(0, C.Y, C.Z), 58, -0.05 },
	{ POST + 0.9, V(-8, C.Y - 3, C.Z - 33), V(0, C.Y, C.Z), 62, -0.12 },
	{ POST + 1.4, V(-10, C.Y + 6, C.Z - 58), V(0, C.Y, C.Z), 66, 0.02 },
	{ POST + 1.9, V(12, C.Y + 4, C.Z - 98), V(0, C.Y - 2, C.Z), 68, 0.1 },
	{ T.APEX, V(4, C.Y - 8, C.Z - 158), V(0, C.Y - 6, C.Z), 66, 0 },
	{ T.APEX + 0.7, V(-14, C.Y - 12, C.Z - 172), V(0, C.Y - 9, C.Z), 66, -0.03 },
	{ T.RAYS, V(-4, C.Y - 22, C.Z - 160), V(0, C.Y - 5, C.Z), 68, 0 },
	{ T.RAYS + 0.65, V(8, 22, -92), V(0, 84, -10), 84, 0.1 },
	{ T.RAYS + 1.2, V(5, 13, -60), V(0, 34, 0), 80, -0.08 },
	{ T.IMPACT, V(0, 5, -25), V(0, 6, 0), 58, 0 },
}

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local pos, look, fov, roll = fly(WAY, t)
	if aspect < 1 then -- phones: further back, so that the whole heart fits
		pos -= V(0, 0, 58 * smooth(span(t, POST + 0.9, T.APEX)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.9))))
	end
	return pos, look, fov, roll
end

return Theme
