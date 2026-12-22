--!nonstrict
-- Diamond Crate, "The biggest diamond in the world": crystals burst out of the ground, a crystal tree grows in jumps and
-- lifts one giant cut diamond into the sky. A beam of light hits it, it splits into a rainbow with a huge band of the
-- rarity colour, cracks, and shatters. We fall between the shards, and what was inside comes down with us.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, lerp, hash = K.span, K.smooth, K.outCubic, K.lerp, K.hash

local rgb = Color3.fromRGB
local ICE = { rgb(120, 200, 245), rgb(70, 150, 230), rgb(165, 225, 250), rgb(50, 110, 205) }
local RAINBOW = { rgb(255, 60, 70), rgb(255, 150, 40), rgb(255, 225, 60), rgb(70, 220, 110), rgb(60, 150, 255), rgb(150, 80, 255) }
local STEPS, STEP_AT, STEP_LEN = 5, T.LAUNCH + 0.15, 0.6 -- the tree grows in five jumps
local TOP = 104 -- height of the diamond at the end

local Theme = {
	Crate = false,
	SkyWall = { rgb(8, 14, 48), rgb(14, 26, 80), rgb(26, 58, 130), rgb(90, 150, 205), rgb(40, 70, 140), rgb(10, 18, 52) },
	SkyRoof = { rgb(4, 7, 30), rgb(6, 10, 38), rgb(9, 16, 54) },
	Ambient = rgb(150, 160, 200),
	Disc = rgb(18, 40, 96),
	DiscGlow = rgb(90, 170, 240),
	Back = { rgb(60, 140, 220), rgb(170, 130, 230) },
	Confetti = { rgb(150, 220, 255), rgb(240, 170, 230), rgb(255, 225, 130) },
	HaloColor = rgb(120, 210, 255),
	Mist = { rgb(18, 34, 84), rgb(24, 46, 104), rgb(32, 60, 124) },
	Magic = { rgb(90, 160, 240), rgb(110, 220, 250), rgb(190, 235, 255) },
	Shakes = {
		{ T.LAUNCH, 1.2, 0.7 }, { STEP_AT + STEP_LEN, 0.5, 0.3 }, { STEP_AT + STEP_LEN * 2, 0.6, 0.3 }, { STEP_AT + STEP_LEN * 3, 0.7, 0.3 },
		{ STEP_AT + STEP_LEN * 4, 0.8, 0.3 }, { T.APEX, 1.6, 0.6 }, { T.APEX + 0.7, 0.8, 0.25 }, { T.APEX + 1.05, 1, 0.25 }, { T.RAYS, 2.4, 0.7 },
	},
	Sounds = {
		{ T.LAUNCH, "IceShatter", 1, 0.7 },
		{ T.LAUNCH, "Boom", 0.8, 0.8 },
		{ STEP_AT + STEP_LEN, "IceHit", 0.8, 0.8 },
		{ STEP_AT + STEP_LEN * 2, "IceHit", 0.8, 0.95 },
		{ STEP_AT + STEP_LEN * 3, "IceHit", 0.8, 1.1 },
		{ STEP_AT + STEP_LEN * 4, "IceHit", 0.9, 1.25 },
		{ T.APEX - 0.4, "BeamCharge", 0.7, 1.3 },
		{ T.APEX, "BeamFire", 1, 1.2 },
		{ T.APEX + 0.1, "WinEpic", 0.6, 1.1 },
		{ T.APEX + 0.7, "IceCrack", 0.8, 1 },
		{ T.APEX + 1.05, "IceCrack", 0.9, 0.8 },
		{ T.RAYS, "IceShatter", 1, 0.8 },
		{ T.RAYS + 0.02, "Explosion", 0.7, 1.1 },
		{ T.RAYS + 0.9, "JumpLaunch", 0.7, 0.8 },
	},
}

----------------------------------------------------------------------
-- Cut stones: every facet is a triangle made of two wedges
----------------------------------------------------------------------
local function newWedge(folder: Instance, name: string, color: Color3, material: Enum.Material?): any
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.Material = material or Enum.Material.SmoothPlastic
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

-- a brilliant of radius 1 with n corners, point down
local function newGem(folder: Instance, n: number, name: string): any
	local list, count = {}, 0
	local function at(i: number, r: number, y: number): Vector3
		local a = i / n * math.pi * 2
		return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
	end
	local function facet(a: Vector3, b: Vector3, c: Vector3)
		count += 1
		local mid = (a + b + c) / 3
		for _, w in triangle(a, b, c) do
			table.insert(list, { P = newWedge(folder, name, ICE[1]), CF = w[1], H = w[2], D = w[3], Out = mid.Unit, I = count })
		end
	end
	local tip, top = Vector3.new(0, -1.05, 0), Vector3.new(0, 0.44, 0)
	for i = 1, n do
		facet(at(i, 0.6, 0.44), at(i + 1, 0.6, 0.44), top)
		facet(at(i, 0.6, 0.44), at(i + 1, 0.6, 0.44), at(i + 0.5, 1, 0))
		facet(at(i + 0.5, 1, 0), at(i + 1.5, 1, 0), at(i + 1, 0.6, 0.44))
		facet(at(i + 0.5, 1, 0), at(i + 1.5, 1, 0), at(i + 1, 0.55, -0.5))
		facet(at(i, 0.55, -0.5), at(i + 1, 0.55, -0.5), at(i + 0.5, 1, 0))
		facet(at(i, 0.55, -0.5), at(i + 1, 0.55, -0.5), tip)
	end
	return list
end

-- move(facet) returns an extra CFrame in front of the stone's own one, for the shattering
local function placeGem(gem: any, cf: CFrame, r: number, gap: number, tint: Color3, much: number, t: number, alpha: number, move: any?)
	for _, f in gem do
		if alpha <= 0.01 then
			K.hide(f.P)
			continue
		end
		local at = cf * CFrame.new(f.Out * gap) * CFrame.new(f.CF.Position * r) * f.CF.Rotation
		if move then
			at = move(f, at)
		end
		-- facets flash white when they turn past the light
		local shine = math.max(0, math.sin(t * 2.6 + f.I * 2.4 + f.Out.X * 3)) ^ 10
		local c = ICE[f.I % 4 + 1]:Lerp(tint, much):Lerp(K.BLACK, 0.14 * (f.I % 3)):Lerp(K.WHITE, 0.75 * shine)
		K.put(f.P, at, Vector3.new(math.max(0.05, 0.05 * r), math.max(0.05, f.H * r), math.max(0.05, f.D * r)), c, alpha)
	end
end

-- a crystal: a square column with a slanted tip, standing on its CFrame
local function newCrystal(folder: Instance, i: number): any
	local c = ICE[i % 4 + 1]:Lerp(rgb(40, 80, 180), 0.35)
	return {
		Body = K.newPart(folder, "Crystal", "Block", c, Enum.Material.SmoothPlastic),
		TipA = newWedge(folder, "Crystal", c:Lerp(K.WHITE, 0.25)),
		TipB = newWedge(folder, "Crystal", c:Lerp(K.BLACK, 0.2)),
	}
end
local function placeCrystal(c: any, cf: CFrame, w: number, h: number, alpha: number)
	if h < 0.3 or alpha <= 0.01 then
		K.hide(c.Body)
		K.hide(c.TipA)
		K.hide(c.TipB)
		return
	end
	local tip = math.min(w * 1.1, h * 0.45)
	K.put(c.Body, cf * CFrame.new(0, (h - tip) / 2, 0), Vector3.new(w, h - tip, w), nil, alpha)
	K.put(c.TipA, cf * CFrame.new(0, h - tip / 2, -w / 4), Vector3.new(w, tip, w / 2), nil, alpha)
	K.put(c.TipB, cf * CFrame.new(0, h - tip / 2, w / 4) * CFrame.Angles(0, math.pi, 0), Vector3.new(w, tip, w / 2), nil, alpha)
end

----------------------------------------------------------------------
-- Course of events
----------------------------------------------------------------------
-- 0..1, how far the tree has grown
local function grown(t: number): number
	local g = 0
	for k = 0, STEPS - 1 do
		local at = STEP_AT + k * STEP_LEN
		g += K.outBack(span(t, at, at + 0.38))
	end
	return g / STEPS
end
local function gemAt(t: number): (Vector3, number)
	local g = grown(t)
	return Vector3.new(0, lerp(6, TOP, g), 0), lerp(1.5, 31, g) * K.outBack(span(t, T.LAUNCH, T.LAUNCH + 0.3))
end
-- the stone from inside the diamond: hangs for a moment, then falls onto the crate
local function heartY(t: number): number
	local u = span(t, T.RAYS + 0.35, T.IMPACT - 0.05)
	return lerp(TOP, 5, u * u * (1.5 - 0.5 * u))
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Ring = {}, Tree = {}, Fan = {}, Shards = {}, Twinkle = {} }
	K.solid(folder, "Ice", "Block", Vector3.new(2000, 2, 2000), CFrame.new(0, -4, 0), rgb(26, 60, 130), Enum.Material.Neon)
	-- a land of crystal mountains
	for i = 1, 30 do
		local a = i * 2.399
		local r = 130 + (i / 30) * 420
		local c = newCrystal(folder, i)
		local h = 50 + hash(i, 1) * 90 + r * 0.12
		local x, z = math.cos(a) * r, math.sin(a) * r
		if z < 0 and math.abs(x) < 90 then -- the camera needs this place
			x += if x < 0 then -110 else 110
		end
		local dark = ICE[i % 4 + 1]:Lerp(rgb(24, 48, 116), 0.35 + r / 1100)
		c.Body.Color, c.TipA.Color, c.TipB.Color = dark, dark:Lerp(K.WHITE, 0.3), dark:Lerp(K.BLACK, 0.25)
		placeCrystal(c, CFrame.new(x, -8, z) * CFrame.Angles((hash(i, 2) - 0.5) * 0.6, hash(i, 3) * 6, (hash(i, 4) - 0.5) * 0.6), 22 + hash(i, 5) * 26, h, 1)
	end
	for i = 1, 16 do
		s.Ring[i] = newCrystal(folder, i)
	end
	for i = 1, STEPS * 6 do
		s.Tree[i] = newCrystal(folder, i)
	end
	s.Gem = newGem(folder, 8, "Gem")
	s.Heart = newGem(folder, 6, "Heart")
	s.Fire = K.newPart(folder, "Fire", "Ball", K.WHITE)
	-- light: the beam that comes in and the rainbow that goes out
	s.Beam = K.newPart(folder, "Beam", "Cylinder", K.WHITE)
	s.BeamSoft = K.newCard(folder, "shaft", 1.5)
	for i = 1, 7 do
		s.Fan[i] = { newWedge(folder, "Fan", K.WHITE, Enum.Material.Neon), newWedge(folder, "Fan", K.WHITE, Enum.Material.Neon) }
	end
	s.Flood = K.newCard(folder, "glow", 1.5)
	s.Glow = K.newCard(folder, "glow", 1.5)
	for i = 1, 64 do
		s.Shards[i] = newWedge(folder, "Shard", ICE[i % 4 + 1])
	end
	for i = 1, 10 do
		s.Twinkle[i] = { K.newPart(folder, "Twinkle", "Ellipsoid", K.WHITE), K.newPart(folder, "Twinkle", "Ellipsoid", K.WHITE) }
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local on = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local broken = t >= T.RAYS
	local lit = if t >= T.APEX then outCubic(span(t, T.APEX, T.APEX + 0.35)) else 0
	local gem, r = gemAt(t)
	local heart = heartY(t)

	-- the ring of crystals that breaks through the floor
	for i, c in s.Ring do
		local a = (i + 0.5) / #s.Ring * math.pi * 2
		local far = 48 + (i % 3) * 8
		local h = (20 + hash(i, 11) * 24) * K.outBack(span(t, T.LAUNCH + hash(i, 12) * 0.35, T.LAUNCH + 0.3 + hash(i, 12) * 0.35))
		local z = math.sin(a) * far
		placeCrystal(c, CFrame.new(math.cos(a) * far * 1.1, -2, z) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, -0.35 - hash(i, 13) * 0.25) * CFrame.Angles(0, hash(i, 14) * 3, 0), 7 + hash(i, 15) * 5, h, if on and not (landed and z < 8) then 1 else 0)
	end
	-- the tree: five floors of crystals, they fall apart when the heart comes down past them
	for i, c in s.Tree do
		local floor = math.floor((i - 1) / 6)
		local at = STEP_AT + floor * STEP_LEN
		local base = floor * 14.5 - 2
		local h = (if i % 6 == 0 then 26 else 16 + hash(i, 21) * 8) * K.outBack(span(t, at, at + 0.35))
		h *= smooth(span(heart, base + 22, base + 46))
		local a = i / 5 * math.pi * 2 + floor * 0.7
		local lean = if i % 6 == 0 then 0 else -0.62 - hash(i, 22) * 0.25
		placeCrystal(c, CFrame.new(0, base, 0) * CFrame.Angles(0, -a, 0) * CFrame.Angles(0, 0, lean) * CFrame.Angles(0, i, 0), if i % 6 == 0 then 8 else 5.5, h, if on and not landed then 1 else 0)
	end

	-- the diamond; before it breaks its facets come apart and light leaks out
	local crack = (span(t, T.APEX + 0.7, T.APEX + 0.76) + span(t, T.APEX + 1.05, T.APEX + 1.11) * 1.6) * 0.045 * r
	local turn = CFrame.Angles(0, t * 0.55, 0.16 * math.sin(t * 0.9))
	if landed then -- a show piece beside the influencer
		placeGem(s.Gem, CFrame.new(27, 17, 48) * turn, 11, 0, view.Magic, 0.25, t, 1)
		placeGem(s.Heart, CFrame.new(-25, 15, 48) * turn, 8, 0, view.Magic, 0.65, t, 1)
	else
		local u = t - T.RAYS
		local gone = span(u, 1.2, 1.75)
		placeGem(s.Gem, CFrame.new(gem) * turn, r, crack, view.Magic, 0.42 * lit, t, if on and gone < 1 then 1 else 0, if broken
			then function(f: any, at: CFrame): CFrame
				-- burst, hang in slow motion, then rain down
				local away = f.Out * (46 * outCubic(math.min(1, u / 0.7)) * (0.5 + hash(f.I, 31)) + 12 * u)
				local drop = 150 * math.max(0, u - 0.35) ^ 2 * (0.5 + 0.5 * hash(f.I, 32))
				local spin = u * (1 + hash(f.I, 33) * 2.5)
				local p = at.Position + away - Vector3.new(0, drop, 0)
				return CFrame.new(p) * CFrame.Angles(spin, spin * 0.7, 0) * at.Rotation
			end
			else nil)
		placeGem(s.Heart, CFrame.new(0, heart, 0) * CFrame.Angles(0, t * 3, 0), 8 + 1.5 * math.sin(t * 9), 0, view.Magic, 0.85, t, if broken then 1 else 0)
	end
	local leak = span(t, T.APEX + 0.7, T.RAYS)
	K.put(s.Fire, CFrame.new(gem), Vector3.new(r, r, r) * (0.9 + 0.35 * leak), view.Magic:Lerp(K.WHITE, 0.35), if leak > 0 and not broken then 1 else 0)
	K.glow(s.Glow, view.Cam, if broken then Vector3.new(0, heart, 2) else gem, if broken then 46 else r * (3 + leak), if broken then 46 else r * (3 + leak), view.Magic, if on and not landed then (if broken then 0.6 else 0.3 + 0.35 * lit) else 0)

	-- light goes in on one side and comes out as a rainbow; the middle band has the rarity colour
	local shine = lit * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.5)))
	local from = Vector3.new(620, TOP + 170, 60)
	local head = from:Lerp(Vector3.new(0, TOP, 0), outCubic(span(t, T.APEX - 0.35, T.APEX)))
	local beamOn = if t > T.APEX - 0.35 and t < T.RAYS + 0.5 then math.max(shine, if t < T.APEX then 1 else 0) else 0
	K.line(s.Beam, from, head, 5 + math.sin(t * 40), K.WHITE, beamOn)
	K.softLine(s.BeamSoft, view.Cam, from, head, 44, rgb(190, 230, 255), beamOn * 0.7)
	local len = 640 * lit
	local open = 0.86 * outCubic(span(t, T.APEX, T.APEX + 0.7)) + 0.05 * math.sin(t * 3)
	local slot = 0
	for i, pair in s.Fan do
		-- six narrow bands around one that is as wide as all the others
		local wide = if i == 4 then 6 else 1.15
		local a0 = (0.5 - slot / 12.9) * open - 0.16
		slot += wide
		local a1 = (0.5 - slot / 12.9) * open - 0.16
		local o = Vector3.new(0, TOP, 14 + math.abs(i - 4) * 0.4)
		if shine > 0.02 and len > 2 then
			local tri = triangle(o, o + Vector3.new(-math.cos(a0), math.sin(a0), 0) * len, o + Vector3.new(-math.cos(a1), math.sin(a1), 0) * len)
			local c = if i == 4 then view.Magic else RAINBOW[if i < 4 then i else i - 1]:Lerp(K.BLACK, 0.1)
			for k, w in tri do
				K.put(pair[k], w[1], Vector3.new(0.3, w[2], w[3]), c, shine * 0.9)
			end
		else
			K.hide(pair[1])
			K.hide(pair[2])
		end
	end
	K.glow(s.Flood, view.Cam, Vector3.new(0, TOP, 260), 900, 700, view.Magic, lit * (if landed then 0 else 1 - 0.5 * span(t, T.RAYS, T.IMPACT)) * 0.75)

	-- small shards: chips flying at the launch, later the rain we fall with
	for i, p in s.Shards do
		local a, far = hash(i, 41) * math.pi * 2, 6 + hash(i, 42) * 34
		local size = 0.8 + hash(i, 43) * 2.6
		if on and t < T.LAUNCH + 1.4 then
			local u = t - T.LAUNCH
			K.put(p, CFrame.new(math.cos(a) * (3 + far * u * 1.5), 3 + (14 + hash(i, 44) * 36) * u - 26 * u * u, math.sin(a) * (3 + far * u * 1.5)) * CFrame.Angles(u * 6 + i, u * 5, i), Vector3.new(0.4, size, size * 0.6), nil, 1)
		elseif broken and not landed then
			local u = t - T.RAYS
			local y = heart + (hash(i, 45) - 0.5) * 90 - (hash(i, 46) - 0.4) * 22 * u
			local out = outCubic(math.min(1, u / 0.6))
			K.put(p, CFrame.new(math.cos(a) * far * out, y, math.sin(a) * far * out) * CFrame.Angles(t * (1 + hash(i, 47)) + i, t * 1.3, i), Vector3.new(0.4, size * 1.4, size), if i % 3 == 0 then RAINBOW[i % 6 + 1] elseif i % 3 == 1 then view.Magic else ICE[3], if y > 0 then 1 else 0)
		else
			K.hide(p)
		end
	end
	-- four-pointed glints on the stone
	local face = K.Origin:ToObjectSpace(view.Cam).Rotation
	for i, pair in s.Twinkle do
		local turnAt = t * 1.6 + hash(i, 51)
		local n = math.floor(turnAt)
		local pulse = math.sin((turnAt % 1) * math.pi)
		local middle, size = gem, r
		if landed then
			middle, size = if i % 2 == 0 then Vector3.new(27, 17, 48) else Vector3.new(-25, 15, 48), 10
		elseif broken then
			middle, size = Vector3.new(0, heart, 0), 9
		end
		local at = middle + (view.Eye - middle).Unit * size * 0.95 + face.RightVector * (hash(i, n % 50 + 60) - 0.5) * size * 1.5 + face.UpVector * (hash(i, n % 50 + 61) - 0.35) * size * 0.9
		local long = size * 0.42 * pulse
		for k, p in pair do
			K.put(p, (face + at) * CFrame.Angles(0, 0, (k - 1) * math.pi / 2), Vector3.new(math.max(0.05, long * (if k == 1 then 0.6 else 1)), math.max(0.05, long * 0.09), 0.1), nil, if on and pulse > 0.1 and (i <= 7 or landed) then 1 else 0)
		end
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local start = Vector3.new(0, 1.6, -13)
	-- a spiral staircase around the tree, always a bit lower than the diamond
	local climb = span(t, T.LAUNCH, T.APEX)
	local up = climb ^ 1.25 -- a smooth version of the jumps
	local turn = smooth(span(t, T.LAUNCH, T.APEX + 0.1)) * math.pi * 2
	local hold = smooth(span(t, T.APEX - 0.7, T.APEX + 0.3))
	local narrow = if aspect < 1 then 1.15 else 1
	local r = lerp(lerp(32, 70, up), 104 * narrow, hold)
	local y = lerp(lerp(5, TOP - 18, up), TOP - 12, hold)
	local pos = Vector3.new(-math.sin(turn) * r, y, -math.cos(turn) * r)
	local look = Vector3.new(0, lerp(lerp(8, TOP - 2, up), TOP - 9, hold), 0)
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7)))
	look = Vector3.new(0, 5.4, 0):Lerp(look, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.5)))
	-- slowly closer while it cracks, then down between the shards, looking up at the heart
	pos += Vector3.new(0, 0, 14 * smooth(span(t, T.APEX + 0.6, T.RAYS)))
	local fall = span(t, T.RAYS + 0.05, T.IMPACT)
	if fall > 0 then
		local h = heartY(t)
		local a = smooth(fall) * 1.1
		local far = lerp(30, 25, fall)
		local ride = Vector3.new(-math.sin(a) * far, math.max(2.5, h - 15 * math.sin(math.min(1, fall * 1.6) * math.pi / 2)), -math.cos(a) * far)
		local u = smooth(math.min(1, fall * 2))
		pos = pos:Lerp(ride, u)
		look = look:Lerp(Vector3.new(0, h, 0), u)
	end
	return pos, look, lerp(46, 74, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))), 0.16 * math.sin(climb * math.pi * 2) + 0.25 * math.sin(fall * math.pi)
end

return Theme
