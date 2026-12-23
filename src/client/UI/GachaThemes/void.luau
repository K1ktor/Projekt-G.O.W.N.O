--!nonstrict
-- Void Crate, "It woke up": slow and heavy. The light goes out, four giant shadow hands grab the island and close over
-- the crate while eyes open in the dark. Then the whole sky opens as one gigantic eye. It looks at us, blinks, swallows
-- everything and spits us out above the crate.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local PLASTIC = Enum.Material.SmoothPlastic
local SHADOW, SHADOW2 = rgb(17, 10, 30), rgb(30, 18, 52)
local PURPLE = rgb(150, 60, 255)
local FACE = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder into a disc
local STAND = V(0, 66, -122) -- where we stand when the sky opens
local EYE = V(0, 196, 260)
local A, B, IRIS = 330, 165, 122 -- half width and half height of the open eye, radius of its iris
local COLS = 23 -- strips per eyelid
local RINGS, RIBS = 15, 10 -- the throat behind the eye
local SWALLOW = T.RAYS + 0.72 -- we are through the pupil

-- when each hand slams down, and where it holds the island (angle around the crate, 0 = right)
local HANDS = {
	{ T.LAUNCH + 0.75, -24 },
	{ T.LAUNCH + 1.25, 204 },
	{ T.LAUNCH + 1.7, 52 },
	{ T.LAUNCH + 2.1, 128 },
}

local Theme = {
	Floor = false,
	Use = { Back = false, Stars = false },
	SkyWall = { rgb(12, 7, 24), rgb(20, 10, 40), rgb(46, 18, 86), rgb(98, 34, 140), rgb(34, 14, 60), rgb(10, 6, 20) },
	SkyRoof = { rgb(5, 3, 10), rgb(8, 5, 17), rgb(12, 7, 24) },
	Ambient = rgb(118, 98, 158),
	Sun = 0.9,
	Glow = 0.85, -- the only crate that is meant to be dark
	Mist = { rgb(74, 34, 128), rgb(66, 28, 116), rgb(60, 24, 104) },
	Disc = rgb(20, 10, 34),
	DiscGlow = rgb(140, 50, 220),
	Confetti = { rgb(150, 60, 255), rgb(70, 30, 120), rgb(255, 60, 110) },
	HaloColor = rgb(150, 60, 255),
	Magic = { rgb(110, 50, 200), rgb(150, 60, 255), rgb(200, 70, 255) },
	LaunchFlash = 0.35,
	ApexFlash = 0.25,
	Shakes = {
		{ T.LAUNCH, 0.8, 0.8 },
		{ HANDS[1][1], 1.5, 0.45 },
		{ HANDS[2][1], 1.6, 0.45 },
		{ HANDS[3][1], 1.7, 0.4 },
		{ HANDS[4][1], 1.9, 0.5 },
		{ T.APEX, 1.6, 1 },
		{ T.APEX + 1, 0.6, 0.3 },
		{ T.RAYS, 1, 1.4 },
	},
	Sounds = {
		{ T.LAUNCH, "Boom", 1, 0.45 },
		{ T.LAUNCH + 0.1, "RebirthCharge", 0.6, 0.5 },
		{ HANDS[1][1], "HeavyHit", 1, 0.5 },
		{ HANDS[2][1], "HeavyHit", 1, 0.47 },
		{ HANDS[3][1], "HeavyHit", 1, 0.44 },
		{ HANDS[4][1], "HeavyHit", 1, 0.4 },
		{ HANDS[4][1] + 0.35, "Whoosh", 0.9, 0.4 },
		{ T.APEX, "RebirthBoom", 1, 0.5 },
		{ T.APEX + 0.05, "Boom", 0.8, 0.4 },
		{ T.APEX + 0.98, "Swing", 0.8, 0.5 },
		{ T.RAYS, "Whoosh", 1, 0.35 },
		{ T.RAYS + 0.3, "RocketLaunch", 0.7, 0.45 },
		{ SWALLOW, "Zap", 0.6, 0.5 },
		{ T.RAYS + 1.35, "JumpLaunch", 0.9, 0.5 },
	},
}

-- frame of the giant eye: its front looks at us
local LOOK = CFrame.lookAt(EYE, STAND)
-- the way through the eye: a big turn in the dark that ends above the crate
local WAY = { EYE + LOOK.LookVector * 26, EYE + V(130, 50, 250), V(430, 290, 130), V(0, 74, 14) }
local function bend(v: number): Vector3
	local w = 1 - v
	return WAY[1] * (w * w * w) + WAY[2] * (3 * w * w * v) + WAY[3] * (3 * w * v * v) + WAY[4] * (v * v * v)
end
-- even steps along the bend, so the speed is ours to choose
local STEPS = 80
local ALONG = { 0 }
for i = 1, STEPS do
	ALONG[i + 1] = ALONG[i] + (bend(i / STEPS) - bend((i - 1) / STEPS)).Magnitude
end
-- 0 = at the pupil, 1 = above the crate, 1.2 = on the crate
local function throat(v: number): Vector3
	if v > 1 then
		return WAY[4]:Lerp(V(0, 5, 0), math.min((v - 1) / 0.2, 1))
	end
	local d = math.max(v, 0) * ALONG[STEPS + 1]
	for i = 1, STEPS do
		if d <= ALONG[i + 1] then
			return bend((i - 1 + (d - ALONG[i]) / (ALONG[i + 1] - ALONG[i])) / STEPS)
		end
	end
	return WAY[4]
end
-- how far we are
local function depth(t: number): number
	local x = span(t, SWALLOW, T.IMPACT - 0.12)
	return x * (1.6 - 0.6 * x)
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Hands = {}, Eyes = {}, Upper = {}, Lower = {}, RimU = {}, RimL = {}, Spokes = {}, Rings = {}, Chunks = {}, Island = {}, Creep = {} }
	-- island: only there during the trip, before and after it is the studio
	local function isle(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?)
		table.insert(s.Island, { P = K.newPart(folder, name, shape, color, material or PLASTIC), CF = cf, Size = size })
	end
	isle("Isle", "Cylinder", V(3, 108, 108), CFrame.new(0, -1.7, 0) * K.UPRIGHT, rgb(112, 74, 176))
	isle("Isle", "Cylinder", V(12, 90, 90), CFrame.new(0, -9, 0) * K.UPRIGHT, rgb(74, 46, 122))
	isle("Isle", "Cylinder", V(18, 56, 56), CFrame.new(0, -23, 0) * K.UPRIGHT, rgb(50, 30, 86))
	for i = 1, 5 do -- glowing cracks towards the crate
		local a = i / 5 * math.pi * 2 + 0.5
		isle("Crack", "Block", V(15, 0.4, 0.9), CFrame.new(math.cos(a) * 17, -0.1, math.sin(a) * 17) * CFrame.Angles(0, -a + 0.2, 0), rgb(130, 50, 220), Enum.Material.Neon)
	end
	-- dead trees and crooked stones, the far ones stay as the background
	local function tree(cf: CFrame, k: number, add: (string, string, Vector3, CFrame, Color3) -> ())
		local bark = rgb(26, 16, 40)
		local trunk = cf * CFrame.new(0, 6 * k, 0) * CFrame.Angles(0, 0, 0.12)
		add("Tree", "Block", V(1.8, 12, 1.8) * k, trunk, bark)
		for i, b in { { 1, 0.9, 7 }, { 3.4, -0.8, 8 }, { 5.6, 0.45, 7 } } do
			add("Branch", "Block", V(1, b[3], 1) * k, trunk * CFrame.new(0, b[1] * k, 0) * CFrame.Angles(0, i * 1.1, b[2]) * CFrame.new(0, b[3] / 2 * k, 0), bark)
		end
	end
	for i, a in { 1.2, 2.0 } do
		tree(CFrame.new(math.cos(a) * 33, -0.4, math.sin(a) * 33) * CFrame.Angles(0, i * 2, 0), 1 + hash(i, 1) * 0.5, isle)
	end
	for i = 1, 7 do
		local a = i / 7 * math.pi * 2 + 0.2
		local h = 4 + hash(i, 2) * 7
		isle("Stone", "Block", V(3.6, h, 2.4), CFrame.new(math.cos(a) * 25, h / 2 - 0.6, math.sin(a) * 25) * CFrame.Angles((hash(i, 3) - 0.5) * 0.5, a, (hash(i, 4) - 0.5) * 0.5), rgb(140, 104, 200))
	end
	local function far(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3)
		K.solid(folder, name, shape, size, cf, color)
	end
	for i = 1, 6 do
		local side = if i % 2 == 0 then 1 else -1
		tree(CFrame.new(side * (44 + i * 11), -16 + hash(i, 5) * 6, 60 + hash(i, 6) * 60) * CFrame.Angles(0, i, 0), 2.6 + hash(i, 7) * 2, far)
	end
	for i = 1, 14 do -- hills in the fog
		local side = if i % 2 == 0 then 1 else -1
		local w = 90 + hash(i, 8) * 120
		far("Hill", "Ellipsoid", V(w, 50 + hash(i, 9) * 50, w), CFrame.new(side * (40 + i * 22), -34, 130 + hash(i, 10) * 190), rgb(26, 13, 48):Lerp(rgb(54, 24, 92), hash(i, 11)))
	end

	-- hands: arm, palm, five fingers of three pieces with a claw
	for i = 1, #HANDS do
		local h: any = { Arm = {}, Fingers = {} }
		for k = 1, 5 do
			h.Arm[k] = K.newPart(folder, "Arm", "Cylinder", SHADOW, PLASTIC)
		end
		h.Palm = K.newPart(folder, "Palm", "Block", SHADOW2, PLASTIC)
		for f = 1, 5 do
			local finger = {}
			for k = 1, 3 do
				finger[k] = K.newPart(folder, "Finger", "Block", SHADOW:Lerp(SHADOW2, k / 3), PLASTIC)
			end
			finger[4] = K.newPart(folder, "Claw", "Block", PURPLE)
			h.Fingers[f] = finger
		end
		h.Dust = K.newCard(folder, "glow", 1.5)
		s.Hands[i] = h
	end
	-- small eyes in the dark
	for i = 1, 16 do
		local side = if i % 2 == 0 then 1 else -1
		local near = i > 12
		local pos = V(side * (if near then 58 + hash(i, 12) * 14 else 34 + hash(i, 12) * 170), if near then -14 + hash(i, 13) * 16 else 14 + hash(i, 13) * 95, if near then -40 + hash(i, 14) * 50 else 90 + hash(i, 14) * 140)
		local e: any = { Pos = pos, Size = if near then 4 else 7 + hash(i, 15) * 9, At = T.LAUNCH + 0.35 + i * 0.16, Color = ({ rgb(255, 50, 80), rgb(190, 70, 255), rgb(255, 120, 60) })[i % 3 + 1] }
		for k = 1, 2 do
			e[k] = { Ball = K.newPart(folder, "SmallEye", "Ellipsoid", e.Color), Dot = K.newPart(folder, "SmallPupil", "Ellipsoid", rgb(14, 6, 22), PLASTIC) }
		end
		s.Eyes[i] = e
	end
	-- the giant eye
	s.White = K.newPart(folder, "EyeWhite", "Ellipsoid", rgb(52, 26, 84), PLASTIC)
	s.EyeGlow = K.newCard(folder, "glow", 1.5)
	s.IrisRim = K.newPart(folder, "IrisRim", "Cylinder", rgb(16, 8, 28), PLASTIC)
	s.Iris = K.newPart(folder, "Iris", "Cylinder", K.WHITE)
	for i = 1, 26 do
		s.Spokes[i] = K.newPart(folder, "Spoke", "Block", K.WHITE)
	end
	s.Pupil = K.newPart(folder, "Pupil", "Ellipsoid", rgb(6, 3, 10), PLASTIC)
	s.Shine = K.newPart(folder, "Shine", "Ellipsoid", rgb(255, 245, 255), PLASTIC)
	for i = 1, COLS do
		local c = rgb(20, 11, 36):Lerp(rgb(34, 18, 58), hash(i, 16))
		s.Upper[i] = K.newPart(folder, "Lid", "Block", c, PLASTIC)
		s.Lower[i] = K.newPart(folder, "Lid", "Block", c, PLASTIC)
		if i < COLS then
			s.RimU[i] = K.newPart(folder, "LidEdge", "Cylinder", PURPLE)
			s.RimL[i] = K.newPart(folder, "LidEdge", "Cylinder", PURPLE)
		end
	end
	-- the throat, the thing it spits out, everything it swallows
	for i = 1, RINGS * RIBS do
		s.Rings[i] = K.newPart(folder, "Rib", "Block", PURPLE)
	end
	s.Orb = K.newPart(folder, "Orb", "Ball", K.WHITE)
	s.OrbGlow = K.newCard(folder, "glow", 2)
	s.OrbTail = K.newCard(folder, "ray", 2)
	for i = 1, 44 do
		s.Chunks[i] = K.newPart(folder, "Chunk", "Block", if i % 5 == 0 then PURPLE else rgb(70, 50, 108), if i % 5 == 0 then Enum.Material.Neon else PLASTIC)
	end
	for i = 1, 14 do
		s.Creep[i] = K.newPart(folder, "Creep", "Cylinder", rgb(20, 8, 36), PLASTIC)
	end
	s.CrateGlow = K.newCard(folder, "glow", 1.5)
	s.Fog = K.newCard(folder, "glow", 1)
	return s
end

----------------------------------------------------------------------
-- Update
----------------------------------------------------------------------
local function eyePair(e: any, view: any, open: number, look: number, alpha: number)
	-- angry slanted ellipses that always look at us
	local cf = CFrame.lookAt(e.Pos, view.Eye)
	for k = 1, 2 do
		local side = if k == 1 then 1 else -1
		local at = cf * CFrame.new(side * e.Size * 0.72, 0, 0) * CFrame.Angles(0, 0, side * 0.32)
		K.put(e[k].Ball, at, V(e.Size, math.max(e.Size * 0.62 * open, 0.1), 0.6), nil, if open > 0.03 then alpha else 0)
		K.put(e[k].Dot, at * CFrame.new(look * e.Size * 0.15, 0, -0.4), V(e.Size * 0.2, math.max(e.Size * 0.5 * open, 0.1), 0.5), nil, if open > 0.3 then alpha else 0)
	end
end

local function hand(h: any, i: number, t: number, view: any)
	local at, angle = HANDS[i][1], math.rad(HANDS[i][2])
	local dir = V(math.cos(angle), 0, math.sin(angle))
	local flying = t >= T.LAUNCH and t < SWALLOW
	local landed = t >= T.IMPACT
	-- up over the edge, slam, then all four close over the crate
	local rise = outCubic(span(t, at - 0.8, at - 0.22))
	local slam = span(t, at - 0.16, at) ^ 2
	local close = smooth(span(t, T.APEX - 0.85, T.APEX - 0.15))
	local tremble = math.sin(t * 23 + i * 2) * 0.02
	local r = lerp(lerp(72, 55, slam), 32, close)
	local y = lerp(lerp(-90, 46, rise), 6, slam) + 26 * close
	local tilt = lerp(lerp(-0.2, 1.45, slam), 1.0, close) + tremble
	local curl = lerp(lerp(0.1, 0.16, slam), 0.5, close) + tremble
	local drum = 0.35 * span(t, at + 0.15, at + 0.3) * (1 - close)
	local pull = span(t, T.RAYS - 0.15, SWALLOW - 0.12) ^ 2
	local pos = dir * r + V(0, y, 0)
	local k = 1.02
	if landed then -- two of them wait far behind the influencer
		pos, tilt, curl, k = V(math.sign(dir.X) * 32, 6 + math.sin(t * 0.9 + i) * 1.5, 48), 0.15 + 0.05 * math.sin(t + i), 0.3 + 0.12 * math.sin(t * 1.3 + i), 0.72
		dir = V(math.sign(dir.X), 0, 0.5).Unit
	end
	local on = if flying and t > at - 0.8 or landed and i <= 2 then 1 else 0
	pos = pos:Lerp(EYE, pull)
	k *= 1 - 0.75 * pull
	-- -Z towards the crate, Y along the fingers when it stands upright
	local H = CFrame.lookAt(pos, pos - dir) * CFrame.Angles(-tilt + pull * 3, 0, pull * 2)
	K.put(h.Palm, H, V(24, 22, 8) * k, nil, on)
	for f, finger in h.Fingers do
		local base
		if f == 5 then
			base = H * CFrame.new(12 * k * (if i % 2 == 0 then 1 else -1), -4 * k, 0) * CFrame.Angles(0, 0, if i % 2 == 0 then -0.9 else 0.9)
		else
			base = H * CFrame.new((f - 2.5) * 6.8 * k, 10 * k, 0) * CFrame.Angles(0, 0, -(f - 2.5) * 0.2)
		end
		local size = (if f == 5 then 0.8 elseif f == 1 or f == 4 then 0.88 else 1) * k
		for j = 1, 3 do
			local len = (16 - j * 2) * size
			-- impatient fingers drum on the ground
			base = base * CFrame.Angles((if j == 1 then drum * math.max(0, math.sin(t * 11 - f * 0.9)) else 0) - curl * (if j == 1 then 0.6 else 1.2), 0, 0)
			K.put(finger[j], base * CFrame.new(0, len / 2, 0), V((5.6 - j * 0.8) * size, len + 1.5, (6.4 - j * 0.7) * size), nil, on)
			base = base * CFrame.new(0, len, 0)
		end
		K.put(finger[4], base * CFrame.new(0, 1.6 * size, 0) * CFrame.Angles(-0.3, 0, 0), V(3, 6.5, 3) * size, view.Magic:Lerp(PURPLE, 0.5), on)
	end
	-- arm: a bent chain down into the dark
	local wrist = (H * CFrame.new(0, -9 * k, 1)).Position
	local elbow = wrist + (dir * 26 + V(0, lerp(-30, 4, slam) - 4, 0)) * (1 - pull)
	local root = if landed then V(pos.X * 1.6, -80, 80) else dir * 112 + V(0, -110, 0)
	local last = wrist
	for j, p in h.Arm do
		local u = j / #h.Arm
		local q = wrist * ((1 - u) ^ 2) + elbow * (2 * u * (1 - u)) + root * (u * u)
		K.line(p, last, q, (13 + u * 9) * k, SHADOW:Lerp(SHADOW2, (j % 2) * 0.5), if pull > 0 then 0 else on)
		last = q
	end
	local puff = span(t, at, at + 0.5)
	K.glow(h.Dust, view.Cam, dir * 40 + V(0, 6, 0), 30 + 80 * puff, 20 + 50 * puff, PURPLE, if t >= at and t < T.RAYS then 0.6 * (1 - puff) else 0)
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local through = t >= SWALLOW and flying

	for _, p in s.Island do
		K.put(p.P, p.CF, p.Size, nil, if flying then 1 else 0)
	end
	-- darkness creeps out of the crate before it bursts
	for i, p in s.Creep do
		local a = i / #s.Creep * math.pi * 2
		local len = 13 * smooth(span(t, T.CHARGE + 0.2 + hash(i, 21) * 0.8, T.LAUNCH))
		local bend = a + 0.3 * math.sin(t * 3 + i)
		K.line(p, V(math.cos(a) * 1.5, 0.3, math.sin(a) * 1.5), V(math.cos(bend) * (1.6 + len), 0.3, math.sin(bend) * (1.6 + len)), 0.9 + 0.3 * math.sin(t * 9 + i), rgb(20, 8, 36), if t < T.LAUNCH and len > 0.5 then 1 else 0)
	end
	local heart = 0.75 + 0.25 * math.sin(t * 6)
	K.glow(s.CrateGlow, view.Cam, V(0, 5, 0), 54 * heart, 54 * heart, view.Magic, if flying and not through then 0.7 elseif through then 1 else 0)
	-- purple fog behind everything, so the shadows have something to stand in front of
	K.placeCard(s.Fog, K.Origin * CFrame.new(0, 26, 360), 900, 330, rgb(120, 44, 190), if landed then 0.45 elseif t >= T.LAUNCH then 0.8 * (1 - 0.6 * span(t, T.APEX - 0.6, T.APEX)) else 0)

	for i, h in s.Hands do
		hand(h, i, t, view)
	end
	for i, e in s.Eyes do
		local open = outBack(span(t, e.At, e.At + 0.22))
		local blink = (t * 0.45 + hash(i, 22)) % 1
		if blink > 0.94 then
			open *= 0.1
		end
		-- they shut when the big one wakes up
		open *= 1 - 0.97 * span(t, T.APEX, T.APEX + 0.3) * (1 - span(t, T.IMPACT, T.IMPACT + 0.1))
		eyePair(e, view, open, math.sin(t * 1.1 + i), if t >= T.LAUNCH then 1 else 0)
	end

	-- the giant eye: a crack of light, wide open, looks around, blinks, stares, opens its pupil for us.
	-- After the landing it hangs far behind the influencer, half asleep, the black pupil right behind them.
	local on = if t >= T.APEX - 0.4 and t < SWALLOW or landed then 1 else 0
	local open = 0.12 * smooth(span(t, T.APEX - 0.22, T.APEX)) + 0.9 * outBack(span(t, T.APEX, T.APEX + 0.4))
	open *= 1 - 0.97 * math.sin(math.pi * span(t, T.APEX + 0.92, T.APEX + 1.16))
	local k, frame = 1, LOOK
	if landed then
		k, frame = 0.5, CFrame.lookAt(V(0, 36, 200), V(0, 5, -14))
		open = 0.92 + 0.05 * math.sin(t * 1.4)
	end
	local dart = V(-34, 6, 0) * (smooth(span(t, T.APEX + 0.42, T.APEX + 0.5)) - smooth(span(t, T.APEX + 0.66, T.APEX + 0.74))) + V(38, -4, 0) * (smooth(span(t, T.APEX + 0.66, T.APEX + 0.74)) - smooth(span(t, T.APEX + 0.98, T.APEX + 1.04)))
	if landed then
		dart = V(math.sin(t * 0.7) * 10, 0, 0)
	end
	local iris = frame * CFrame.new(dart * k) * CFrame.new(0, 0, -14 * k)
	local color = if landed then view.Magic:Lerp(rgb(24, 10, 40), 0.4) elseif t >= T.APEX then view.Magic else PURPLE
	K.put(s.White, frame * CFrame.new(0, 0, 10 * k), V(A * 2, B * 2, 30) * k, if landed then rgb(34, 17, 56) else rgb(52, 26, 84), on)
	K.placeCard(s.EyeGlow, K.Origin * iris * CFrame.new(0, 0, 4 * k), IRIS * 4.4 * k, IRIS * 4.4 * k, color, on * (if landed then 0.3 else 0.9) * math.min(1, open * 2))
	K.put(s.IrisRim, iris * CFrame.new(0, 0, 2 * k) * FACE, V(6, IRIS * 2.16, IRIS * 2.16) * k, nil, on)
	K.put(s.Iris, iris * CFrame.new(0, 0, 1 * k) * FACE, V(6, IRIS * 2, IRIS * 2) * k, color, on)
	s.Iris.Material = if landed then PLASTIC else Enum.Material.Neon
	for i, p in s.Spokes do
		local a = i / #s.Spokes * math.pi * 2 + math.sin(t * 0.8) * 0.12
		local len = IRIS * (0.34 + 0.24 * hash(i, 23))
		local out = i % 2 == 0
		K.put(p, iris * CFrame.Angles(0, 0, a) * CFrame.new(if out then IRIS * k - len * k / 2 else (IRIS * 0.36 + len / 2) * k, 0, -3 * k), V(len, 6, 1.4) * k, if out then color:Lerp(rgb(20, 6, 30), 0.45) else color:Lerp(K.WHITE, 0.4), on)
	end
	s.Pupil.Color = rgb(6, 3, 10)
	local wide = 26 - 8 * smooth(span(t, T.APEX + 0.1, T.APEX + 0.4)) + 14 * smooth(span(t, T.APEX + 1.1, T.APEX + 1.3)) + 95 * smooth(span(t, T.RAYS - 0.1, SWALLOW - 0.1))
	local high = math.max(94, wide)
	if landed then
		wide, high = 62, 92
	end
	K.put(s.Pupil, iris * CFrame.new(0, 0, -5 * k), V(wide * 2, high * 2, 6) * k, nil, on)
	K.put(s.Shine, iris * CFrame.new(IRIS * 0.44 * k, IRIS * 0.46 * k, -8 * k) * CFrame.Angles(0, 0, -0.6), V(44, 26, 3) * k, if landed then color:Lerp(K.WHITE, 0.3) else rgb(255, 245, 255), on * (1 - span(t, T.RAYS, T.RAYS + 0.3) * (if landed then 0 else 1)))
	-- lids: strips from the edge of the opening to the edge of the socket
	local lastU, lastL
	for i = 1, COLS do
		local x = (i - (COLS + 1) / 2) / ((COLS - 1) / 2) * A * 1.16
		local n = math.max(0, 1 - (x / A) ^ 2)
		local up, low = B * n ^ 0.8 * open, -B * 0.82 * n ^ 0.8 * open
		local rim = B * 1.42 * math.sqrt(math.max(0.02, 1 - (x / (A * 1.24)) ^ 2)) * (1 + 0.05 * math.sin(i * 1.7))
		local w = A * 2.32 / (COLS - 1) + 1
		local top, bottom = math.max(rim, up + 12), math.min(-rim, low - 12)
		K.put(s.Upper[i], frame * CFrame.new(x * k, (up + top) / 2 * k, -26 * k), V(w, top - up, 14) * k, nil, on)
		K.put(s.Lower[i], frame * CFrame.new(x * k, (low + bottom) / 2 * k, -26 * k), V(w, low - bottom, 14) * k, nil, on)
		local pu, pl = (frame * CFrame.new(x * k, up * k, -34 * k)).Position, (frame * CFrame.new(x * k, low * k, -34 * k)).Position
		if i > 1 then
			local c = if landed then rgb(70, 32, 116) else color:Lerp(PURPLE, 0.35)
			K.line(s.RimU[i - 1], lastU, pu, 13 * k, c, on)
			K.line(s.RimL[i - 1], lastL, pl, 10 * k, c, on)
		end
		lastU, lastL = pu, pl
	end

	-- swallowed: the island breaks apart and streams past us into the pupil
	for i, p in s.Chunks do
		local start = T.RAYS - 0.45 + hash(i, 24) * 0.7
		local u = span(t, start, start + 0.62) ^ 1.6
		local a = hash(i, 25) * math.pi * 2
		local from = V(math.cos(a) * (12 + hash(i, 26) * 32), 0, math.sin(a) * (12 + hash(i, 26) * 32))
		local size = 3 + hash(i, 27) * 6
		local pos = from:Lerp(EYE, u) + V(math.cos(a + t * 5), math.sin(a + t * 5), 0) * 60 * math.sin(math.pi * u)
		K.put(p, CFrame.new(pos) * CFrame.Angles(t * 5 + i, t * 4, i), V(size, size, size), nil, if u > 0 and u < 1 and flying and (pos - view.Eye).Magnitude > 16 then 1 else 0)
	end

	-- down the throat: ribs of light close behind us, the find flies in front
	local v = depth(t)
	for i, p in s.Rings do
		local ring = math.ceil(i / RIBS)
		local at = (ring - 0.5) / RINGS * 0.93
		local show = through and at > v - 0.02
		if show then
			local c = throat(at)
			local cf = CFrame.lookAt(c, throat(math.min(at + 0.01, 1)))
			local a = i / RIBS * math.pi * 2 + ring * 0.24 + t * (if ring % 2 == 0 then 1.6 else -1.6)
			local r = 27 + 3 * math.sin(t * 9 + ring)
			K.put(p, cf * CFrame.Angles(0, 0, a) * CFrame.new(r, 0, 0), V(3.4, 9, 13), if ring % 3 == 0 then rgb(74, 28, 120) else view.Magic:Lerp(PURPLE, if ring % 3 == 1 then 0.1 else 0.55), 1)
		else
			K.hide(p)
		end
	end
	local ahead = throat(v + 0.2)
	local size = 8 + math.sin(t * 40)
	K.put(s.Orb, CFrame.new(ahead), V(size, size, size), view.Magic:Lerp(K.WHITE, 0.55), if through then 1 else 0)
	K.glow(s.OrbGlow, view.Cam, ahead, 40, 40, view.Magic, if through then 0.95 else 0)
	K.softLine(s.OrbTail, view.Cam, ahead, throat(v + 0.12), 9, view.Magic, if through then 0.7 else 0)
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local tall = math.max(0, 1 - aspect)
	-- slowly backwards and up through the dark
	local u = span(t, T.LAUNCH, T.APEX - 0.25)
	local back = lerp(outCubic(u), smooth(u), 0.65)
	local pos = V(0, 1.6, -13):Lerp(STAND + V(0, 8 * tall, -40 * tall), back) + V(9 * math.sin(u * math.pi * 2), 26 * math.sin(u * math.pi) ^ 2, 0)
	local look = V(0, 5.4, 0):Lerp(V(0, 2, 0), smooth(u))
	local fov = lerp(46, 58, smooth(u))
	-- the head goes up to the sky
	local up = smooth(span(t, T.APEX - 0.62, T.APEX + 0.05))
	look = look:Lerp(EYE + V(0, -62, 0), up)
	fov = lerp(fov, 72, up)
	-- pulled in, faster and faster
	if t >= T.RAYS - 0.1 and t < SWALLOW then
		local p = span(t, T.RAYS - 0.1, SWALLOW)
		pos = pos:Lerp(WAY[1], p ^ 2.1)
		look = look:Lerp(EYE + LOOK.LookVector * -60, smooth(math.min(1, p * 1.6)))
		look = look:Lerp(throat(0.12), smooth(span(p, 0.8, 1)))
		fov = lerp(72, 88, smooth(p))
	elseif t >= SWALLOW then
		local v = depth(t)
		pos = throat(v)
		look = throat(math.min(v + 0.12, 1)):Lerp(V(0, 4, 0), smooth(span(v, 0.55, 0.95)))
		-- and the last bit down to the crate
		pos = pos:Lerp(V(0, 44, 9), smooth(span(t, T.IMPACT - 0.4, T.IMPACT + 0.1)))
		fov = lerp(88, 70, span(t, SWALLOW, T.IMPACT))
	end
	local spin = span(t, T.RAYS - 0.1, T.IMPACT)
	return pos, look, fov, 0.05 * math.sin(t * 0.9) * back + 0.7 * math.sin(spin * math.pi) ^ 2
end

return Theme
