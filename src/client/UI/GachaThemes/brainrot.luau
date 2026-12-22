--!nonstrict
-- Brainrot Crate, "Swallowed": the crate turns into a giant mouth and eats the camera. Down the striped throat, past
-- bananas, eyes and sneakers, to a huge brain that swells until it pops. Its tiny leftover shows us the way out: a slide.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, lerp, hash = K.span, K.smooth, K.outCubic, K.lerp, K.hash

local rgb, V = Color3.fromRGB, Vector3.new
local RINGS, SIDES, GAP = 24, 12, 14.5 -- of the throat
local LONG = RINGS * GAP
local PINK, PURPLE, YELLOW, TEAL = rgb(255, 80, 165), rgb(92, 36, 150), rgb(255, 205, 50), rgb(40, 200, 190)
local FLESH, FOLD = rgb(255, 150, 185), rgb(170, 44, 100)
local STRIPES = { PINK, PURPLE, YELLOW, PURPLE }
local SLIDE = { rgb(255, 80, 90), rgb(255, 160, 50), rgb(255, 220, 70), PINK, rgb(80, 210, 120), rgb(70, 160, 255), rgb(160, 90, 240) }
local SMOOTH = Enum.Material.SmoothPlastic

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(58, 20, 110), rgb(96, 30, 140), rgb(170, 50, 160), rgb(240, 110, 130), rgb(130, 40, 140), rgb(60, 22, 104) },
	SkyRoof = { rgb(34, 12, 76), rgb(44, 16, 92), rgb(56, 20, 108) },
	Ambient = rgb(175, 150, 180),
	Disc = rgb(66, 20, 100),
	DiscGlow = rgb(150, 40, 130),
	Back = { rgb(150, 40, 120), rgb(150, 100, 40) },
	Confetti = { PINK, YELLOW, TEAL },
	HaloColor = YELLOW,
	Mist = { rgb(86, 30, 120), rgb(110, 38, 136), rgb(136, 46, 148) },
	Magic = { PINK, YELLOW, rgb(120, 240, 90) },
	Shakes = { { T.LAUNCH, 1, 0.6 }, { T.LAUNCH + 0.5, 0.7, 0.5 }, { T.APEX - 1, 0.5, 1 }, { T.APEX, 2.2, 0.8 }, { T.RAYS + 0.3, 0.6, 1.4 } },
	Sounds = {
		{ T.LAUNCH, "Summon", 1, 0.7 },
		{ T.LAUNCH + 0.05, "Boom", 0.7, 1.2 },
		{ T.LAUNCH + 0.4, "Whoosh", 0.9, 0.5 },
		{ T.LAUNCH + 0.75, "Oof", 0.6, 0.7 },
		{ T.LAUNCH + 1.2, "Horn", 0.4, 1.3 },
		{ T.LAUNCH + 1.6, "Whoosh", 0.7, 1.2 },
		{ T.APEX - 1.1, "Ouch", 0.6, 0.7 },
		{ T.APEX - 0.6, "Ouch", 0.7, 0.9 },
		{ T.APEX - 0.25, "Ouch", 0.8, 1.2 },
		{ T.APEX, "Explosion", 0.9, 1.2 },
		{ T.APEX, "ConfettiShot", 1, 0.7 },
		{ T.APEX + 0.45, "Click", 0.7, 0.7 },
		{ T.APEX + 0.65, "Click", 0.7, 0.9 },
		{ T.APEX + 0.85, "Click", 0.7, 1.1 },
		{ T.RAYS, "JumpLaunch", 0.9, 1.1 },
		{ T.RAYS + 0.4, "Skid", 0.5, 1.2 },
		{ T.RAYS + 1, "Whoosh", 0.8, 1.1 },
	},
}

-- middle of the throat at depth d (0 = the lips)
local function throat(d: number): Vector3
	local w = smooth(span(d, 0, 90)) * (1 - 0.75 * smooth(span(d, LONG - 90, LONG)))
	return V(24 * math.sin(d / 46) * w - 70 * smooth(span(d, 20, 190)), 10 + 0.28 * math.max(d, 0) + 11 * math.sin(d / 37) * w, 6 + d)
end
local BRAIN = throat(LONG) + V(0, 6, 150)
local EXIT = BRAIN - V(0, 14, 142) -- where the slide starts, right under the camera of the climax

-- middle of the slide, u from 0 (top) to 1 (the crate): two turns against the direction of the throat
local function slide(u: number): Vector3
	local a, wide = -u * math.pi * 4, 38 * math.sin(math.min(1, u * 1.02) * math.pi)
	return V(math.sin(a) * wide + EXIT.X * (1 - smooth(u)), lerp(EXIT.Y, 3, u) + (1 - math.cos(a)) * wide * 0.32, lerp(EXIT.Z, 8, u))
end
local function ride(t: number): number
	local u = span(t, T.RAYS + 0.1, T.IMPACT)
	return u * u * (1.6 - 0.6 * u)
end

-- small models: { shape, size, CFrame, colour, material? }
local function googly(size: number, x: number, y: number, z: number): { any }
	return { { "Ball", V(1, 1, 1) * size, CFrame.new(x, y, z), K.WHITE, SMOOTH }, { "Ball", V(1, 1, 1) * size * 0.55, CFrame.new(x, y, z - size * 0.3), rgb(20, 16, 30), SMOOTH, true } }
end
local THINGS: { { any } } = {
	googly(8, 0, 0, 0),
	{ -- banana
		{ "Block", V(2.6, 2.6, 4), CFrame.new(0, 0, 0), YELLOW },
		{ "Block", V(2.3, 2.3, 4), CFrame.new(0, 1.1, 3.1) * CFrame.Angles(-0.6, 0, 0), YELLOW },
		{ "Block", V(2.3, 2.3, 4), CFrame.new(0, 1.1, -3.1) * CFrame.Angles(0.6, 0, 0), YELLOW },
		{ "Block", V(1.1, 1.1, 2), CFrame.new(0, 3, 5.4) * CFrame.Angles(-0.8, 0, 0), rgb(110, 70, 30) },
	},
	{ -- sneaker
		{ "Block", V(3.6, 1, 8), CFrame.new(0, -1.6, 0), K.WHITE },
		{ "Block", V(3.4, 2, 7.6), CFrame.new(0, -0.2, 0), rgb(60, 130, 255) },
		{ "Block", V(3.4, 3.4, 3.8), CFrame.new(0, 2, 1.9), rgb(60, 130, 255) },
		{ "Block", V(3.6, 0.7, 2.4), CFrame.new(0, 1.1, -1.4) * CFrame.Angles(0.25, 0, 0), YELLOW },
	},
	{ -- mouth
		{ "Ellipsoid", V(9, 5.4, 2.6), CFrame.new(0, 0, 0), rgb(235, 40, 90) },
		{ "Ellipsoid", V(6.6, 3.2, 2.2), CFrame.new(0, 0, -0.6), rgb(70, 10, 40) },
		{ "Block", V(4.4, 1, 0.6), CFrame.new(0, 0.9, -1.6), K.WHITE },
	},
	{ -- duck
		{ "Ellipsoid", V(6, 4.6, 7.4), CFrame.new(0, 0, 0), rgb(255, 225, 60) },
		{ "Ball", V(4.4, 4.4, 4.4), CFrame.new(0, 3.6, -2), rgb(255, 225, 60) },
		{ "Block", V(2, 0.8, 2), CFrame.new(0, 3.3, -4.6), rgb(255, 130, 40) },
		{ "Ball", V(0.9, 0.9, 0.9), CFrame.new(1.4, 4.4, -3.6), rgb(20, 16, 30) },
	},
}
local SIGNS = { "?!", "67", "BRUH", "???", "LOL", "HUH?!", "6 7", "WAT", "?!?!", "67!" }

local function build(folder: Instance, model: { any }, name: string): { any }
	local list = {}
	for i, m in model do
		list[i] = { P = K.newPart(folder, name, m[1], m[4], m[5] or SMOOTH), Size = m[2], CF = m[3], Pupil = m[6] }
	end
	return list
end
local function scaled(cf: CFrame, k: number): CFrame
	return cf.Rotation + cf.Position * k
end
local function show(list: { any }, cf: CFrame, k: number, alpha: number, t: number)
	for i, m in list do
		if alpha <= 0.01 or k <= 0.02 then
			K.hide(m.P)
			continue
		end
		local at = scaled(m.CF, k)
		if m.Pupil then -- googly: the pupil rattles around
			local s = m.Size.X * k * 0.24
			at = at + V(math.sin(t * 7.3 + i) * s, math.cos(t * 9.1 + i * 2) * s, 0)
		end
		K.put(m.P, cf * at, m.Size * k, nil, alpha)
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Wall = {}, Lips = {}, Teeth = {}, Things = {}, Brain = {}, Burst = {}, Slime = {}, Signs = {} }
	for i = 0, RINGS * SIDES - 1 do -- the throat, later the same blocks are the slide
		s.Wall[i + 1] = { P = K.newPart(folder, "Stripe", "Block", PINK, SMOOTH), Ring = math.floor(i / SIDES), Side = i % SIDES }
	end
	for i = 1, 18 do
		s.Lips[i] = K.newPart(folder, "Lip", "Ellipsoid", rgb(235, 40, 90), SMOOTH)
	end
	for i = 1, 12 do
		s.Teeth[i] = K.newPart(folder, "Tooth", "Block", rgb(255, 250, 235), SMOOTH)
	end
	s.Tongue = K.newPart(folder, "Tongue", "Ellipsoid", rgb(255, 110, 140), SMOOTH)
	s.EyeL, s.EyeR = build(folder, googly(19, 0, 0, 0), "Eye"), build(folder, googly(15, 0, 0, 0), "Eye")
	for i = 1, 25 do
		s.Things[i] = build(folder, THINGS[i % #THINGS + 1], "Thing")
	end
	-- the brain, radius about 1: two halves, folds on top, a face, legs in sneakers
	local brain: { any } = {}
	for side = -1, 1, 2 do
		table.insert(brain, { "Ellipsoid", V(1.12, 1.5, 1.75), CFrame.new(side * 0.5, 0.12, 0), FOLD })
		for i = 1, 38 do
			local a, h = i * 2.399, 1 - (i - 0.5) / 38 * 1.6
			local q = math.sqrt(math.max(0, 1 - h * h))
			local p = V(side * (0.46 + math.cos(a) * q * 0.5), 0.12 + h * 0.72, math.sin(a) * q * 0.84)
			if p.X * side > 0.12 then
				local out = V(p.X - side * 0.46, p.Y, p.Z * 0.7)
				table.insert(brain, { "Ellipsoid", V(0.25, 0.24, 0.6), CFrame.lookAt(p, p + out + V(0, 0.001, 0.002)) * CFrame.Angles(hash(i, 1) * 3, math.pi / 2, 0), FLESH:Lerp(rgb(255, 180, 200), hash(i, 2)) })
			end
		end
	end
	for _, e in { googly(0.5, -0.34, -0.1, -0.9), googly(0.4, 0.32, -0.06, -0.9) } do
		table.insert(brain, e[1])
		table.insert(brain, e[2])
	end
	table.insert(brain, { "Ellipsoid", V(0.8, 0.3, 0.3), CFrame.new(0, -0.48, -0.78), rgb(70, 10, 40) })
	table.insert(brain, { "Block", V(0.34, 0.1, 0.1), CFrame.new(0, -0.4, -0.93), K.WHITE })
	for side = -1, 1, 2 do
		table.insert(brain, { "Block", V(0.13, 0.7, 0.13), CFrame.new(side * 0.4, -0.95, 0), FLESH })
		table.insert(brain, { "Block", V(0.3, 0.2, 0.55), CFrame.new(side * 0.4, -1.32, -0.1), rgb(60, 130, 255) })
		table.insert(brain, { "Block", V(0.32, 0.08, 0.57), CFrame.new(side * 0.4, -1.45, -0.1), K.WHITE })
		table.insert(brain, { "Block", V(0.7, 0.12, 0.12), CFrame.new(side * 1.2, -0.05, -0.1) * CFrame.Angles(0, 0, side * 0.6), FLESH })
	end
	s.Brain = build(folder, brain, "Brain")
	-- what is left of it: a tiny one
	local mini: { any } = { { "Ellipsoid", V(1.1, 1.2, 1.6), CFrame.new(-0.42, 0, 0), FLESH }, { "Ellipsoid", V(1.1, 1.2, 1.6), CFrame.new(0.42, 0, 0), FLESH } }
	for i = 1, 10 do
		table.insert(mini, { "Ellipsoid", V(0.3, 0.26, 0.6), CFrame.new((i % 2 - 0.5) * 0.95, 0.62 - 0.5 * (i / 10 - 0.5) ^ 2 * 2, (i / 10 - 0.6) * 1.35) * CFrame.Angles(0, 1.2 + i * 0.7, 0), FOLD })
	end
	for _, e in { googly(0.66, -0.36, -0.05, -0.8), googly(0.52, 0.34, 0, -0.8) } do
		table.insert(mini, e[1])
		table.insert(mini, e[2])
	end
	s.Mini = build(folder, mini, "Mini")
	-- wheel of stripes behind the brain, at the end the background of the influencer
	for i = 1, 40 do
		local w = Instance.new("WedgePart")
		w.Name = "Burst"
		w.Anchored, w.CanCollide, w.CanTouch, w.CanQuery, w.CastShadow = true, false, false, false, false
		w.Material = Enum.Material.Neon
		w.Parent = folder
		s.Burst[i] = w
	end
	for i = 1, 18 do
		s.Slime[i] = K.newPart(folder, "Slime", "Ellipsoid", K.WHITE, SMOOTH)
	end
	for i, text in SIGNS do
		s.Signs[i] = K.newText(folder, text, SLIDE[i % #SLIDE + 1]:Lerp(K.WHITE, 0.2))
	end
	s.Glow = K.newCard(folder, "glow", 1.2)
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local on = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local popped = t >= T.APEX
	local boom = t - T.APEX

	-- the mouth: jumps out of the crate, opens wide, bites the camera
	local mouth = if on and view.Eye.Z < 14 then K.outBack(span(t, T.LAUNCH, T.LAUNCH + 0.28)) else 0
	local open = 0.45 + 0.55 * smooth(span(t, T.LAUNCH + 0.12, T.LAUNCH + 0.5)) + 0.05 * math.sin(t * 24)
	for i, p in s.Lips do
		local a = i / #s.Lips * math.pi * 2
		K.put(p, CFrame.new(math.cos(a) * 21 * mouth, 10 + math.sin(a) * 19 * open * mouth, 5) * CFrame.Angles(0, 0, a), V(9.5, 10.5, 11) * mouth, nil, if mouth > 0.02 then 1 else 0)
	end
	for i, p in s.Teeth do
		local top = i <= 6
		local x = ((i - 1) % 6 - 2.5) * 5
		local y = math.sqrt(1 - (x / 21) ^ 2) * 15 * open
		local h = if i == 3 then 5 else 7
		K.put(p, CFrame.new(x * mouth, 10 + (if top then y - h * 0.3 else 1 - y) * mouth, 3.6), V(4.5, h, 3) * math.max(mouth, 0.01), nil, if mouth > 0.02 then 1 else 0)
	end
	K.put(s.Tongue, CFrame.new(0, 10 - 16 * open, 2 - 4 * open) * CFrame.Angles(0.12 + 0.08 * math.sin(t * 20), 0, 0), V(17, 5, 30) * math.max(mouth, 0.01), nil, if mouth > 0.02 then 1 else 0)
	show(s.EyeL, CFrame.new(-13, 36, 6), mouth, if mouth > 0.02 then 1 else 0, t)
	show(s.EyeR, CFrame.new(12, 37, 6), mouth, if mouth > 0.02 then 1 else 0, t)

	-- the throat turns around us; after the pop the same blocks are the slide
	if on and not popped then
		for _, w in s.Wall do
			local d = (w.Ring + 0.5) * GAP
			local at = throat(d)
			local r = (18.5 + 1.8 * math.sin(t * 9 - w.Ring * 0.9)) * math.max(0.05, math.min(1, mouth + (if view.Eye.Z > 0 then 1 else 0)))
			local a = w.Side / SIDES * math.pi * 2 + t * 2.4 + w.Ring * 0.12
			local far = span((at - view.Eye).Magnitude, 40, 230)
			local c = STRIPES[(w.Side + w.Ring) % 4 + 1]
			K.put(w.P, CFrame.lookAt(at, throat(d + 4)) * CFrame.Angles(0, 0, a) * CFrame.new(r, 0, 0), V(2, 2 * r * math.tan(math.pi / SIDES) + 1.2, (throat(d + GAP / 2) - throat(d - GAP / 2)).Magnitude + 3), c:Lerp(rgb(46, 14, 84), 0.7 * far), if at.Z < view.Eye.Z - 40 then 0 else 1)
		end
	else
		for i, w in s.Wall do
			local step, side = math.floor((i - 1) / 7), (i - 1) % 7 - 3
			local u = (step + 0.5) / 41
			if on and step < 41 then
				local a, b = slide(u - 0.0125), slide(u + 0.0125)
				local bank = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, 0, side * 0.42) -- a gutter: seven boards in an arc
				K.put(w.P, CFrame.new(0, 11, 0) * bank * CFrame.new(0, -11, 0), V(4.9, 1, (b - a).Magnitude + 1.4), if side == 0 or (step + side) % 6 == 0 then view.Magic else SLIDE[side + 4], if popped and boom > 0.4 then 1 else 0)
			else
				K.hide(w.P)
			end
		end
	end

	-- nonsense floating by: in the throat, then along the slide, at the end around the influencer
	for i, list in s.Things do
		local spin = CFrame.Angles(t * (0.8 + hash(i, 11)) + i, t * 1.1 + i, 0)
		if i % #THINGS == 0 or i % #THINGS == 3 then -- eyes and mouths keep looking at us
			spin = CFrame.Angles(0.2 * math.sin(t * 3 + i), 0.3 * math.sin(t * 2 + i), 0.3 * math.sin(t * 4 + i))
		end
		if landed then
			local a = (i - 0.5) / #s.Things * math.pi
			local far = 34 + (i % 4) * 13
			local x = math.cos(a) * far * 1.25
			local at = V(x, 5 + hash(i, 12) * 27 + 1.5 * math.sin(t * 2 + i), 12 + math.sin(a) * far)
			show(list, CFrame.new(at) * spin, 0.95, if math.abs(x) > 12 then 1 else 0, t)
		elseif popped then
			local u = (i - 0.5) / #s.Things
			local a = hash(i, 13) * math.pi * 2
			show(list, CFrame.new(slide(u) + V(math.cos(a) * 40, 14 + math.sin(a) * 26, 0)) * spin, 1.9, if on and boom > 0.4 then 1 else 0, t)
		else
			local d = 24 + i * 12.4
			local a = i * 2.2 + t * 0.9
			local at = throat(d) + V(math.cos(a) * 11, math.sin(a) * 11, 0)
			show(list, CFrame.new(at) * spin, 0.85, if on and at.Z > view.Eye.Z - 12 then 1 else 0, t)
		end
	end

	-- the brain: wobbles, swells in three gulps, pops
	local swell = 0
	for k = 0, 2 do
		swell += K.outBack(span(t, T.APEX - 1.1 + k * 0.38, T.APEX - 0.85 + k * 0.38))
	end
	local r = 31 + 5.5 * swell
	local jelly = 0.05 + 0.07 * swell / 3
	local squash = V(1 + jelly * math.sin(t * 19), 1 - jelly * math.sin(t * 19), 1)
	local body = CFrame.new(BRAIN + V(0, 3 * math.sin(t * 5), 0)) * CFrame.Angles(0, 0.18 * math.sin(t * 3), 0.1 * math.sin(t * 6))
	if on and not popped and view.Eye.Z > 60 then
		show(s.Brain, body, r, 1, t)
		for _, m in s.Brain do
			local p = m.CF.Position * r
			m.P.CFrame = K.Origin * body * (m.Pupil and CFrame.new(math.sin(t * 7) * 2, math.cos(t * 9) * 2, 0) or CFrame.new()) * CFrame.new(p.X * squash.X, p.Y * squash.Y, p.Z) * m.CF.Rotation
		end
	else
		for i, m in s.Brain do
			if popped and on and boom < 1.6 then -- pieces everywhere
				local dir = (m.CF.Position + V(hash(i, 21) - 0.5, hash(i, 22) - 0.3, hash(i, 23) - 0.5) * 0.8).Unit
				local go = 250 * outCubic(boom / 1.6) * (0.5 + hash(i, 24) * 0.7)
				local p = BRAIN + V(dir.X * go, dir.Y * go - 46 * boom * boom, math.abs(dir.Z) * go * 0.6)
				K.put(m.P, CFrame.new(p) * CFrame.Angles(boom * 6 + i, boom * 5, i), m.Size * r * 0.62, nil, 1)
			else
				K.hide(m.P)
			end
		end
	end

	-- slime in the rarity colour splashes over the whole wheel
	local splash = K.outBack(span(boom, 0, 0.4))
	for i, p in s.Slime do
		local a = i * 2.399
		local far = math.sqrt(i / #s.Slime) * 118 * splash
		local size = (34 + hash(i, 31) * 34) * splash * (1 + 0.06 * math.sin(t * 9 + i))
		K.put(p, CFrame.new(BRAIN + V(math.cos(a) * far, math.sin(a) * far * 0.8 - 14 * math.max(0, boom - 0.4) * hash(i, 32), 66)), V(size, size * (0.9 + 0.35 * boom * hash(i, 32)), 14), view.Magic:Lerp(if i % 3 == 0 then K.WHITE else K.BLACK, if i % 3 == 0 then 0.12 else 0.1 + 0.12 * (i % 2)), if popped and on then 1 else 0)
	end
	-- the wheel
	local middle, size = BRAIN + V(0, 0, 90), 420
	if landed then
		middle, size = V(0, 60, 1230), 1500
	end
	local half = math.pi / 20
	for i, w in s.Burst do
		local flip = if i % 2 == 0 then 1 else -1
		local sector = math.floor((i - 1) / 2)
		local a = sector * half * 2 - t * 0.5
		local c = if sector % 2 == 0 then PURPLE else PINK
		if landed then
			c = if sector % 2 == 0 then rgb(72, 24, 116) else rgb(150, 40, 122)
		elseif popped then
			c = if sector % 2 == 0 then view.Magic:Lerp(K.BLACK, 0.55) else view.Magic:Lerp(K.BLACK, 0.3)
		end
		-- a wedge is half of a slice: its long side runs outwards
		local long, high = size * math.cos(half), size * math.sin(half)
		local cf = CFrame.new(middle) * CFrame.Angles(0, 0, a) * CFrame.fromMatrix(V(long / 2, flip * high / 2, 0), V(0, 0, flip), V(0, flip, 0), V(1, 0, 0) * -1)
		cf = CFrame.new(middle) * CFrame.Angles(0, 0, a) * CFrame.fromMatrix(V(long / 2, flip * high / 2, 0), V(0, flip, 0):Cross(V(1, 0, 0)), V(0, flip, 0), V(1, 0, 0))
		K.put(w, cf, V(1, high, long), c, if landed or on and view.Eye.Z > 40 and t < T.RAYS + 1 then 1 else 0)
	end
	K.glow(s.Glow, view.Cam, BRAIN + V(0, 0, 50), 250, 250, if popped then view.Magic:Lerp(K.WHITE, 0.3) else YELLOW, if on and view.Eye.Z > 40 then (if popped then 0.5 * (1 - span(boom, 0.3, 1.2)) else 0.45) else 0)

	-- signs pop up around the bang
	for i, sign in s.Signs do
		local at = T.APEX + 0.08 + i * 0.09
		local k = K.outBack(span(t, at, at + 0.22)) * (1 - span(t, T.RAYS + 0.1, T.RAYS + 0.4))
		local a = lerp(-0.25, math.pi + 0.25, (i * 3 % 10) / 9) -- above the letters of the rarity
		local slim = math.min(1, view.Aspect)
		local h = (17 + hash(i, 41) * 9) * (0.4 + 0.6 * slim)
		-- front side towards the camera
		K.placeText(sign, CFrame.new(BRAIN + V(math.cos(a) * (76 * slim + 14 * boom), 6 + math.sin(a) * 47, -8)) * CFrame.Angles(0, 0, 0.3 * math.sin(t * 8 + i * 2)), h * math.max(1, #SIGNS[i] * 0.55) * k, h * k, if on then k else 0)
	end

	-- the tiny brain falls out, looks around, then slides ahead of us
	local u = ride(t)
	local pop = K.outBack(span(boom, 0.35, 0.65))
	local at = CFrame.new(BRAIN + V(0, 8 * math.abs(math.sin(boom * 7)) - 4, -30)) * CFrame.Angles(0, 0, 0.3 * math.sin(t * 11))
	local size2 = 15 * pop
	if t >= T.RAYS then
		local ahead = math.min(1, u + 0.05 + 0.03 * span(t, T.RAYS, T.RAYS + 0.5))
		local p, q = slide(ahead), slide(ahead + 0.01)
		-- sits on the slide and stares back at us
		local seat = CFrame.lookAt(p + V(0, 4.6, 0), p * 2 - q + V(0, 6, 0)) * CFrame.Angles(0, 0, 0.35 * math.sin(t * 13))
		local jump = smooth(span(t, T.RAYS, T.RAYS + 0.5))
		at = CFrame.new(at.Position:Lerp(seat.Position, jump) + V(0, 34 * math.sin(jump * math.pi), 0)) * at.Rotation:Lerp(seat.Rotation, jump)
		size2 = lerp(15, 4.8, jump)
	end
	show(s.Mini, at, size2, if popped and on and boom > 0.35 then 1 else 0, t)
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	-- a step back in shock, then sucked in
	local back = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.45))
	local suck = span(t, T.LAUNCH + 0.3, T.APEX - 0.75)
	local d = lerp(-19, -58, back) + (LONG + 58) * (suck ^ 1.9 * (1.7 - 0.7 * suck))
	local pos = throat(d)
	local inside = smooth(span(d, -20, 30))
	pos = V(pos.X, lerp(lerp(1.6, 11, back), pos.Y, inside), pos.Z)
	local look = V(0, lerp(5.4, 17, back), 0):Lerp(throat(d + 34), smooth(span(d, -46, -6)))
	-- out of the throat, in front of the brain
	local near = smooth(span(t, T.APEX - 1.25, T.APEX - 0.4))
	local far = if aspect < 1 then 132 else 116
	local stand = BRAIN - V(6 * math.sin(t * 0.9), 6, far)
	pos = pos:Lerp(stand, near)
	look = look:Lerp(BRAIN + V(0, 3, 0), near)
	local roll = 0.55 * math.sin(suck * math.pi * 2) * (1 - near)
	-- turn round and down the slide after the tiny brain
	local out = smooth(span(t, T.RAYS, T.RAYS + 0.75))
	if out > 0 then
		local u = ride(t)
		local seat = slide(u) + V(0, 9.5, 0)
		pos = pos:Lerp(seat, out)
		local ahead = (slide(u + 0.06) + V(0, 4, 0) - seat).Unit
		-- over the shoulder instead of through the back of the head
		local yaw = lerp(0, math.pi, out)
		local swing = V(math.sin(yaw), -0.1, math.cos(yaw)).Unit
		look = pos + swing:Lerp(ahead, smooth(span(out, 0.35, 1))).Unit * 40
		roll = 0.32 * math.sin(u * math.pi * 4) * out
	end
	return pos, look, lerp(46, 78, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.4))) + 10 * math.sin(suck * math.pi), roll
end

return Theme
