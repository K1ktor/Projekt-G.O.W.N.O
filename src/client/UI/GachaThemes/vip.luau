--!nonstrict
-- VIP Crate, "Pop the FIZZ": a giant party soda bottle rises out of the crate, shakes and shoots its cork. We chase the
-- cork over a turquoise sea with yachts, palms and dolphins until it hits the setting sun, which is a giant gold coin.
-- We fly around the coin, then it is tossed all the way back to the island between fountains of foam.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local PLASTIC, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon
local GOLD, DARK_GOLD = rgb(255, 196, 64), rgb(196, 126, 30)
local FOAM = rgb(196, 212, 208)
local SEA = -9 -- height of the water
local POP = T.LAUNCH + 1.1 -- the cork flies
local SUN = V(0, 158, 830) -- the coin
local R = 78 -- its radius
local FACE = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder into a disc

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(26, 48, 104), rgb(60, 72, 142), rgb(156, 76, 116), rgb(222, 122, 72), rgb(24, 104, 116), rgb(14, 70, 88) },
	SkyRoof = { rgb(16, 28, 74), rgb(20, 38, 90), rgb(26, 48, 104) },
	Ambient = rgb(134, 122, 126),
	Mist = { rgb(14, 104, 116), rgb(16, 108, 120), rgb(18, 112, 124) },
	Disc = rgb(104, 34, 52),
	DiscGlow = rgb(255, 150, 80),
	Back = { rgb(150, 56, 70), rgb(230, 150, 70) },
	Confetti = { rgb(255, 205, 80), rgb(120, 240, 225), rgb(255, 240, 200) },
	Magic = { rgb(120, 240, 225), rgb(255, 220, 130), rgb(255, 196, 64) },
	LaunchFlash = 0.6,
	ApexFlash = 0.6,
	Shakes = { { T.LAUNCH, 0.8, 0.6 }, { T.LAUNCH + 0.55, 0.45, 0.6 }, { POP, 1.7, 0.5 }, { POP + 0.95, 0.6, 0.3 }, { T.APEX, 2.1, 0.7 }, { T.RAYS + 0.2, 0.7, 0.5 } },
	Sounds = {
		{ T.LAUNCH, "Boom", 0.8, 1 },
		{ T.LAUNCH + 0.05, "JumpLaunch", 0.7, 0.8 },
		{ T.LAUNCH + 0.5, "RebirthCharge", 0.6, 1.5 },
		{ POP, "RocketLaunch", 1, 1.2 },
		{ POP, "Explosion", 0.7, 1.4 },
		{ POP + 0.4, "Whoosh", 0.8, 1 },
		{ POP + 0.95, "Whoosh", 1, 0.7 },
		{ POP + 1.4, "Horn", 0.4, 1.2 },
		{ T.APEX, "RebirthBoom", 0.9, 1.1 },
		{ T.APEX, "Coins", 1, 0.8 },
		{ T.APEX + 0.1, "WinLegendary", 0.7, 1.1 },
		{ T.APEX + 0.4, "Firework", 0.9, 1 },
		{ T.APEX + 0.8, "Firework", 0.8, 1.15 },
		{ T.RAYS, "Whoosh", 1, 0.7 },
		{ T.RAYS + 0.3, "Coins", 0.8, 1 },
		{ T.RAYS + 0.9, "Cash", 0.7, 1 },
		{ T.RAYS + 1.3, "JumpLaunch", 0.8, 0.8 },
	},
}

----------------------------------------------------------------------
-- Who is where
----------------------------------------------------------------------
local function bottleFrame(t: number): CFrame
	local rise = outBack(span(t, T.LAUNCH + 0.12, T.LAUNCH + 0.62))
	local shake = span(t, T.LAUNCH + 0.45, POP) * (1 - span(t, POP, POP + 0.12))
	local lean = 0.62 * smooth(span(t, POP - 0.4, POP - 0.05)) * (1 - 0.75 * smooth(span(t, POP + 1.5, POP + 2.4)))
	local kick = 6 * (1 - span(t, POP, POP + 0.5)) * (if t >= POP then 1 else 0)
	local down = 80 * smooth(span(t, T.IMPACT - 0.5, T.IMPACT - 0.15))
	return CFrame.new(math.sin(t * 74) * 1.3 * shake, lerp(-52, 0, rise) - down, -kick) * CFrame.Angles(lean, 0, math.sin(t * 61) * 0.09 * shake)
end
local NECK = 57 -- height of the cork on the bottle

-- { z, height, sideways } of the cork's flight
local FLIGHT = { { 32, 46, 0 }, { 190, 92, 22 }, { 440, 2, -24 }, { 610, 78, 12 }, { SUN.Z - 12, SUN.Y, 0 } }
local function route(z: number): Vector3
	for i = 1, #FLIGHT - 1 do
		local a, b = FLIGHT[i], FLIGHT[i + 1]
		if z <= b[1] then
			local u = span(z, a[1], b[1])
			local s = smooth(u)
			return V(lerp(a[3], b[3], s), lerp(a[2], b[2], s), z)
		end
	end
	return V(0, SUN.Y, z)
end
local function corkZ(t: number): number
	local u = span(t, POP, T.APEX)
	return lerp(32, SUN.Z - 12, lerp(u, smooth(u), 0.4))
end

-- angle of our flight around the coin: 0 = in front of it, 180 = behind it, looking back at the island
local function around(t: number): number
	return math.pi * smooth(span(t, T.APEX + 0.35, T.RAYS + 0.15))
end
-- the coin: place, size and turn
local function coin(t: number): (CFrame, number, Vector3)
	local u = span(t, T.RAYS, T.IMPACT + 0.03)
	local e = lerp(u, u * u, 0.35)
	e = lerp(e, smooth(u), 0.5)
	local at = SUN:Lerp(V(0, 7, 0), e) + V(0, 110 * math.sin(math.pi * e) * (1 - 0.4 * e), 0)
	local hit = 1 - span(t, T.APEX, T.APEX + 0.85)
	local yaw = -around(t) + (if t >= T.APEX then math.pi * 4 * (1 - hit * hit) else 0)
	local flips = math.pi * 2 * 5 * u ^ 1.3 -- heads, tails, heads, tails
	return CFrame.new(at) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(flips, 0, 0), lerp(1, 0.13, smooth(e)), at
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Island = {}, Bottle = {}, Foam = {}, Cork = {}, Trail = {}, Yachts = {}, Fins = {}, Coin = {}, Rays = {}, Shells = {}, Rain = {}, Geysers = {}, Ripples = {} }
	local function solid(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): any
		return K.solid(folder, name, shape, size, cf, color, material)
	end
	-- sea and sky
	solid("Sea", "Block", V(2040, 2, 2040), CFrame.new(0, SEA - 1, 560), rgb(14, 116, 126))
	solid("Shallow", "Cylinder", V(1, 260, 260), CFrame.new(0, SEA - 0.3, 0) * K.UPRIGHT, rgb(34, 150, 150))
	for i = 1, 9 do
		local side = if i % 2 == 0 then 1 else -1
		local at = CFrame.new(side * (130 + hash(i, 1) * 260), 150 + hash(i, 2) * 150, 240 + i * 90)
		local tint = rgb(236, 138, 128):Lerp(rgb(255, 196, 150), hash(i, 3))
		for k = 1, 3 do
			local w = (90 - k * 14) * (0.8 + hash(i + k, 4) * 0.5)
			solid("Cloud", "Ellipsoid", V(w, w * 0.34, w * 0.5), at * CFrame.new((k - 2) * 44, if k == 2 then 10 else 0, 0), tint)
		end
	end
	for i = 1, 34 do
		s.Ripples[i] = K.newPart(folder, "Ripple", "Block", rgb(74, 178, 178), PLASTIC)
	end
	-- palms
	local function palm(cf: CFrame, k: number, add: (string, string, Vector3, CFrame, Color3) -> ())
		local at = cf
		for j = 1, 3 do
			at = at * CFrame.Angles(0, 0, 0.13)
			add("Trunk", "Block", V(2.6 - j * 0.4, 9, 2.6 - j * 0.4) * k, at * CFrame.new(0, 4 * k, 0), rgb(150, 96, 58))
			at = at * CFrame.new(0, 8 * k, 0)
		end
		for j = 1, 6 do
			add("Leaf", "Block", V(11, 0.8, 3.6) * k, at * CFrame.Angles(0, j / 6 * math.pi * 2, 0) * CFrame.Angles(0, 0, -0.42) * CFrame.new(5 * k, 0, 0), if j % 2 == 0 then rgb(48, 168, 92) else rgb(30, 134, 84))
		end
	end
	for i, p in { { -62, 250, 1.5 }, { 66, 372, 1.8 }, { -70, 545, 2 }, { 84, 660, 2 } } do
		solid("Isle", "Ellipsoid", V(64, 16, 52), CFrame.new(p[1], SEA, p[2]), rgb(202, 162, 102))
		palm(CFrame.new(p[1], SEA + 5, p[2]) * CFrame.Angles(0, i * 2, 0), p[3], solid)
	end
	-- our island: only there from the launch on, before that it is the studio
	local function isle(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3)
		table.insert(s.Island, { P = K.newPart(folder, name, shape, color, PLASTIC), CF = cf, Size = size, Color = color })
	end
	isle("Sand", "Cylinder", V(9, 150, 150), CFrame.new(0, -4.9, -14) * K.UPRIGHT, rgb(178, 134, 82))
	isle("WetSand", "Cylinder", V(8, 164, 164), CFrame.new(0, -6.4, -14) * K.UPRIGHT, rgb(138, 100, 68))
	for i = 1, 12 do
		local x = (i - 6.5) * 7.6
		local h = 7 + hash(i, 5) * 5 - (if math.abs(x) < 14 then 3 else 0)
		isle("Bush", "Ellipsoid", V(12, h * 1.5, 8), CFrame.new(x, 0, 25), rgb(30, 120, 84):Lerp(rgb(52, 158, 92), hash(i, 6)))
	end
	palm(CFrame.new(21, -1, 27), 0.8, isle)
	palm(CFrame.new(-21, -1, 23) * CFrame.Angles(0, math.pi, 0), 0.72, isle)

	-- yachts: hull with a bow, two decks, dark windows, mast with a flag
	for i, y in { { 58, 215, 0.2 }, { -52, 330, -0.15 }, { 48, 480, 0.1 }, { -60, 620, 0.25 }, { 130, 330, 0.5 } } do
		local list = {}
		local function add(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3)
			local p
			if shape == "Wedge" then
				p = Instance.new("WedgePart")
				p.Name = name
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
				p.CastShadow = false
				p.Material = PLASTIC
				p.Color = color
				p.Parent = folder
			else
				p = K.newPart(folder, name, shape, color, PLASTIC)
			end
			table.insert(list, { P = p, CF = cf, Size = size })
		end
		local white = rgb(204, 202, 204)
		add("Hull", "Block", V(15, 8, 40), CFrame.new(0, 3, 0), white)
		add("Bow", "Wedge", V(15, 8, 18), CFrame.new(0, 3, -29) * CFrame.Angles(0, 0, math.pi), white)
		add("Stripe", "Block", V(15.6, 1.6, 40.4), CFrame.new(0, 4.6, 0), GOLD)
		add("Deck", "Block", V(12, 6, 26), CFrame.new(0, 10, 3), rgb(214, 214, 216))
		add("Windows", "Block", V(12.6, 2.6, 22), CFrame.new(0, 10.4, 3), rgb(28, 52, 84))
		add("Top", "Block", V(9, 5, 14), CFrame.new(0, 15.5, 5), white)
		add("Windows", "Block", V(9.6, 2.2, 11), CFrame.new(0, 15.8, 5), rgb(28, 52, 84))
		add("Mast", "Block", V(1, 12, 1), CFrame.new(0, 23, 8), GOLD)
		add("Flag", "Block", V(0.6, 4, 8), CFrame.new(0, 27, 12.5), ({ rgb(255, 80, 110), rgb(255, 200, 60), rgb(120, 90, 255) })[i % 3 + 1])
		s.Yachts[i] = { X = y[1], Z = y[2], Yaw = y[3], Parts = list }
	end
	-- dolphins: body, nose, fin, tail
	for i = 1, 4 do
		local c = rgb(70, 124, 176)
		s.Fins[i] = {
			K.newPart(folder, "Dolphin", "Ellipsoid", c, PLASTIC),
			K.newPart(folder, "Dolphin", "Ellipsoid", c, PLASTIC),
			K.newPart(folder, "Dolphin", "Block", rgb(52, 98, 148), PLASTIC),
			K.newPart(folder, "Dolphin", "Block", rgb(52, 98, 148), PLASTIC),
			K.newPart(folder, "Belly", "Ellipsoid", rgb(214, 228, 236), PLASTIC),
		}
	end

	-- the bottle, standing on its own origin
	local glass, glass2 = rgb(14, 128, 104), rgb(26, 160, 126)
	for _, b in {
		{ "Cylinder", V(28, 21, 21), 14, glass },
		{ "Cylinder", V(2.4, 22, 22), 1.4, GOLD },
		{ "Ellipsoid", V(21, 20, 21), 28, glass },
		{ "Cylinder", V(18, 8, 8), 42, glass2 },
		{ "Cylinder", V(9, 9, 9), 47, GOLD },
		{ "Cylinder", V(2, 10.2, 10.2), 51.5, DARK_GOLD },
		{ "Cylinder", V(13, 21.8, 21.8), 14, rgb(240, 212, 142) },
		{ "Cylinder", V(1.4, 22.2, 22.2), 21, GOLD },
		{ "Cylinder", V(1.4, 22.2, 22.2), 7, GOLD },
	} do
		table.insert(s.Bottle, { P = K.newPart(folder, "Bottle", b[1], b[4], PLASTIC), CF = CFrame.new(0, b[3], 0) * (if b[1] == "Cylinder" then K.UPRIGHT else CFrame.identity), Size = b[2] })
	end
	table.insert(s.Bottle, { P = K.newPart(folder, "Gleam", "Block", rgb(150, 236, 210), PLASTIC), CF = CFrame.new(-7, 26, -8.4) * CFrame.Angles(0.24, 0.6, 0.16), Size = V(1.8, 9, 1) })
	s.Label = K.newText(folder, "FIZZ", rgb(20, 130, 110), rgb(255, 250, 225))
	s.Label2 = K.newText(folder, "FIZZ", rgb(20, 130, 110), rgb(255, 250, 225))
	for i, c in { rgb(214, 160, 100), rgb(232, 184, 122), GOLD } do
		s.Cork[i] = K.newPart(folder, "Cork", "Cylinder", c, PLASTIC)
	end
	s.CorkTop = K.newPart(folder, "CorkTop", "Ellipsoid", GOLD, PLASTIC)
	for i = 1, 46 do
		s.Foam[i] = K.newPart(folder, "Foam", "Ball", FOAM:Lerp(rgb(255, 232, 170), hash(i, 7) * 0.5), PLASTIC)
	end
	for i = 1, 34 do
		s.Trail[i] = K.newPart(folder, "Trail", "Ball", if i % 3 == 0 then GOLD else FOAM, PLASTIC)
	end
	s.PopGlow = K.newCard(folder, "glow", 1.5)

	-- the coin: rim with notches, dark ring, face, crown on both sides
	local function part(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, role: string?, material: Enum.Material?)
		table.insert(s.Coin, { P = K.newPart(folder, name, shape, color, material or PLASTIC), CF = cf, Size = size, Role = role })
	end
	part("Rim", "Cylinder", V(18, R * 2, R * 2), FACE, GOLD, "magic", NEON)
	part("Groove", "Cylinder", V(19, R * 1.76, R * 1.76), FACE, rgb(150, 84, 20), "dark")
	part("Plate", "Cylinder", V(20, R * 1.64, R * 1.64), FACE, rgb(240, 160, 40), "face")
	for i = 1, 20 do
		part("Notch", "Block", V(7, 9, 19), CFrame.Angles(0, 0, i / 20 * math.pi * 2) * CFrame.new(0, R, 0), rgb(214, 136, 30), "face")
	end
	for _, z in { -11, 11 } do
		part("Crown", "Block", V(72, 15, 6), CFrame.new(0, -25, z), rgb(255, 226, 130), "light")
		for i = -1, 1 do
			local h = if i == 0 then 48 else 38
			part("Crown", "Block", V(17, h, 6), CFrame.new(i * 27, -20 + h / 2, z), rgb(255, 226, 130), "light")
			part("Gem", "Ball", V(15, 15, 15), CFrame.new(i * 27, -14 + h, z), rgb(255, 90, 110), "gem")
		end
		part("Crown", "Block", V(24, 20, 5), CFrame.new(-13.5, -14, z), rgb(255, 226, 130), "light")
		part("Crown", "Block", V(24, 20, 5), CFrame.new(13.5, -14, z), rgb(255, 226, 130), "light")
	end
	s.SunGlow = K.newCard(folder, "glow", 1.5)
	for i = 1, 16 do
		s.Rays[i] = K.newCard(folder, "ray", 1.5)
	end
	s.Path = K.newCard(folder, "shaft", 1)
	for i = 1, 80 do
		s.Shells[i] = K.newPart(folder, "Spark", "Block", GOLD)
	end
	for i = 1, 54 do
		s.Rain[i] = K.newPart(folder, "SmallCoin", "Cylinder", if i % 3 == 0 then rgb(255, 226, 130) else GOLD, PLASTIC)
	end
	for i = 1, 14 do -- fountains on both sides of the way back
		s.Geysers[i] = { K.newPart(folder, "Geyser", "Ellipsoid", FOAM, PLASTIC), K.newPart(folder, "Geyser", "Ellipsoid", FOAM, PLASTIC), K.newPart(folder, "Geyser", "Ellipsoid", rgb(110, 196, 192), PLASTIC) }
	end
	return s
end

----------------------------------------------------------------------
-- Update
----------------------------------------------------------------------
function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local won = t >= T.APEX
	local on = if flying then 1 else 0
	local eye = view.Eye

	for _, p in s.Island do
		-- in the evening shade behind the influencer
		K.put(p.P, p.CF, p.Size, if landed then p.Color:Lerp(rgb(40, 24, 60), 0.4) else p.Color, if t >= T.LAUNCH then 1 else 0)
	end
	-- light stripes on the water, always around us
	for i, p in s.Ripples do
		local z0 = if landed then 60 else eye.Z - 60
		local z = z0 + (hash(i, 11) * 420 - z0) % 420
		local x = (hash(i, 12) - 0.5) * 300
		K.put(p, CFrame.new(x, SEA + 0.1, z), V(12 + hash(i, 13) * 26, 0.4, 1.6), nil, if t >= T.LAUNCH and (math.abs(x) > 90 or math.abs(z + 14) > 90) then 1 else 0)
	end
	for i, y in s.Yachts do
		local bob = CFrame.new(y.X, SEA + math.sin(t * 1.8 + i) * 0.8, y.Z) * CFrame.Angles(0, y.Yaw, math.sin(t * 1.5 + i * 2) * 0.05) * CFrame.new(0, 0, 0)
		for _, p in y.Parts do
			K.put(p.P, bob * p.CF, p.Size, nil, 1)
		end
	end

	-- bottle and its cork
	local b = bottleFrame(t)
	for _, p in s.Bottle do
		K.put(p.P, b * p.CF, p.Size, nil, on)
	end
	K.placeText(s.Label, b * CFrame.new(0, 14, -11.2), 17, 10, on)
	K.placeText(s.Label2, b * CFrame.new(0, 14, 11.2) * CFrame.Angles(0, math.pi, 0), 17, 10, on)
	local z = corkZ(t)
	local at = route(z)
	local ahead = (route(z + 4) - at).Unit
	local mouth = b * CFrame.new(0, NECK, 0)
	local free = t >= POP
	-- Y along the flight, tumbling a little
	local ccf = if free then CFrame.lookAt(at, at + ahead) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0.35 * math.sin(t * 13), t * 9, 0.3 * math.sin(t * 11)) else mouth
	local calm = smooth(span(t, POP, POP + 0.25))
	if free and calm < 1 then
		local from = (bottleFrame(POP) * CFrame.new(0, NECK, 0))
		ccf = from:Lerp(ccf, calm)
	end
	local cork = if won then 0 else on
	K.put(s.Cork[1], ccf * CFrame.new(0, -4, 0) * K.UPRIGHT, V(8, 7, 7), nil, cork)
	K.put(s.Cork[2], ccf * CFrame.new(0, 1.6, 0) * K.UPRIGHT, V(5, 10.4, 10.4), nil, cork)
	K.put(s.Cork[3], ccf * CFrame.new(0, 0, 0) * K.UPRIGHT, V(1.2, 11, 11), nil, cork)
	K.put(s.CorkTop, ccf * CFrame.new(0, 4, 0), V(10.4, 5, 10.4), nil, cork)

	-- foam shoots out of the bottle, and goes on as a fountain behind us
	local dir = b.UpVector
	for i, p in s.Foam do
		local life = (t * (1.1 + hash(i, 14) * 0.5) + hash(i, 15)) % 1
		local born = t - life * 0.8
		local speed = 60 + hash(i, 16) * 50
		local side = V(hash(i, 17) - 0.5, hash(i, 18) - 0.5, hash(i, 19) - 0.5) * 60
		local pos = mouth.Position + (dir * speed + side) * life - V(0, 74 * life * life, 0)
		local size = 1.6 + 6 * life + hash(i, 20) * 2
		K.put(p, CFrame.new(pos), V(size, size, size), nil, if flying and born > POP and t < T.IMPACT - 0.4 and pos.Y > SEA and (pos - eye).Magnitude > 30 then 1 else 0)
	end
	local puff = span(t, POP, POP + 0.45)
	K.glow(s.PopGlow, view.Cam, mouth.Position, 70 + 60 * puff, 70 + 60 * puff, rgb(255, 236, 180), if free and puff < 1 then 0.5 * (1 - puff) else 0)
	-- bubbles behind the cork, a wall of spray where it skims the water
	local low = 1 - span(at.Y, SEA + 10, SEA + 32)
	for i, p in s.Trail do
		local life = (t * 2.6 + hash(i, 21)) % 1
		local a = hash(i, 22) * math.pi * 2
		local back = route(math.max(z - 8 - life * 46, 32))
		local out = 3 + life * 13
		local pos = back + V(math.cos(a) * out, -5 + math.sin(a) * out * 0.6, 0)
		if low > 0 then
			local wing = if i % 2 == 0 then 1 else -1
			pos = pos:Lerp(V(back.X + wing * (6 + life * 26), SEA + math.sin(life * math.pi) * (10 + hash(i, 23) * 16), back.Z), low)
		end
		local size = (1.2 + hash(i, 24) * 2) * (1 - life * 0.4) * (1 + low)
		K.put(p, CFrame.new(pos), V(size, size, size), nil, if free and not won and t > POP + 0.2 then 1 else 0)
	end
	-- dolphins jump next to the cork
	for i, d in s.Fins do
		local start = POP + 0.55 + i * 0.16
		local u = span(t, start, start + 1)
		local side = if i % 2 == 0 then 1 else -1
		local pos = V(-24 + side * (20 + i * 4), SEA - 6 + 36 * math.sin(math.pi * u), 372 + i * 32 + u * 70)
		local cf = CFrame.new(pos) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(1.1 * math.cos(math.pi * u), 0, 0)
		local alpha = if u > 0 and u < 1 then on else 0
		K.put(d[1], cf, V(6, 6.6, 18), nil, alpha)
		K.put(d[2], cf * CFrame.new(0, -0.6, -9), V(2.6, 2.4, 6), nil, alpha)
		K.put(d[3], cf * CFrame.new(0, 3.6, 1) * CFrame.Angles(-0.6, 0, 0), V(1, 4.4, 3), nil, alpha)
		K.put(d[4], cf * CFrame.new(0, 0.6, 9.6), V(8, 0.9, 3.4), nil, alpha)
		K.put(d[5], cf * CFrame.new(0, -1.2, -1), V(5, 5, 14), nil, alpha)
	end

	-- the coin
	local ccoin, k, center = coin(t)
	local heat = if won then span(t, T.APEX, T.APEX + 0.25) else 0
	for _, p in s.Coin do
		local c
		if p.Role == "magic" then
			c = if won then view.Magic else rgb(255, 178, 60)
		elseif p.Role == "face" then
			c = rgb(236, 142, 34):Lerp(view.Magic:Lerp(rgb(90, 40, 30), 0.5), heat)
		elseif p.Role == "dark" then
			c = rgb(140, 74, 20):Lerp(view.Magic:Lerp(K.BLACK, 0.65), heat * 0.8)
		end
		K.put(p.P, ccoin * (p.CF.Rotation + p.CF.Position * k), p.Size * k, c, on)
	end
	local away = (center - eye).Unit
	K.glow(s.SunGlow, view.Cam, center + away * 40 * k, 420 * k, 420 * k, if won then view.Magic else rgb(255, 190, 90), on * 0.4)
	local show = on * (1 - span(t, T.RAYS, T.RAYS + 0.4))
	local base = CFrame.lookAt((K.Origin * CFrame.new(center + away * 44)).Position, view.Cam.Position)
	for i, c in s.Rays do
		local len = if won then lerp(170, 400, outCubic(span(t, T.APEX, T.APEX + 0.5))) else 150 + 14 * math.sin(t * 5 + i * 2)
		K.placeCard(c, base * CFrame.Angles(0, 0, i / #s.Rays * math.pi * 2 + t * 0.3) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 62 else 34, len, if won and i % 2 == 0 then view.Magic else rgb(255, 170, 80), show * 0.45)
	end
	-- its light on the water
	K.placeCard(s.Path, K.Origin * CFrame.new(0, SEA + 0.6, center.Z / 2 + 60) * CFrame.Angles(math.rad(90), 0, 0), 120, math.max(center.Z, 40), if won then view.Magic else rgb(255, 190, 110), on * 0.5)

	-- fireworks
	for i, p in s.Shells do
		local shell = (i - 1) // 16
		local begin = T.APEX + ({ 0, 0.3, 0.6, 0.9, 1.2 })[shell + 1]
		local u = span(t, begin, begin + 0.95)
		if t >= begin and u < 1 and flying then
			-- always left, right and above the coin as we see it
			local side = ({ 0, -1, 1, -0.6, 0.8 })[shell + 1]
			local right = V(-math.cos(around(begin)), 0, -math.sin(around(begin)))
			local c = SUN + right * side * 132 + V(0, ({ 0, 60, 74, 108, 100 })[shell + 1], 0)
			local n = (i - 1) % 16
			local y = 1 - (n + 0.5) / 8
			local r = math.sqrt(1 - y * y)
			local d = V(math.cos(n * 2.399) * r, y, math.sin(n * 2.399) * r)
			local pos = c + d * ((if shell == 0 then 130 else 60) * outCubic(u)) - V(0, 24 * u * u, 0)
			local size = 7 * (1 - u) + 0.4
			K.put(p, CFrame.lookAt(pos, pos + d + V(0.01, 0, 0)), V(size, size, size * 3), if n % 3 == 0 then GOLD else view.Magic, if (pos - eye).Magnitude > 75 then 1 else 0)
		else
			K.hide(p)
		end
	end
	-- gold rain around the coin, all the way home
	for i, p in s.Rain do
		local life = (t * (0.8 + hash(i, 25) * 0.5) + hash(i, 26)) % 1
		local a = hash(i, 27) * math.pi * 2
		local wide = lerp(1, 0.4, span(t, T.RAYS, T.IMPACT))
		local r = (46 + hash(i, 28) * 90) * wide
		local pos = center + V(math.cos(a) * r, (90 - 190 * life) * wide, math.sin(a) * r)
		local size = (7 + hash(i, 29) * 5) * lerp(1, 0.5, span(t, T.RAYS, T.IMPACT))
		local clear = (pos - eye).Magnitude > 34
		K.put(p, CFrame.new(pos) * CFrame.Angles(t * 6 + i, t * 4 + i * 2, 0), V(size * 0.2, size, size), nil, if won and flying and clear and pos.Y > SEA and t > T.APEX + 0.1 then 1 else 0)
	end
	-- fountains break out of the sea as the coin passes
	for i, g in s.Geysers do
		local side = if i % 2 == 0 then 1 else -1
		local gz = 820 - math.ceil(i / 2) * 100
		local x = side * (62 + (i % 4) * 5)
		local start = 0
		local gone = span(SUN.Z - center.Z, SUN.Z - gz - 130, SUN.Z - gz + 20)
		if t >= T.RAYS and gone > 0 and flying then
			start = outBack(gone)
		end
		local h = 78 * start + 6 * math.sin(t * 17 + i)
		local alpha = if start > 0.02 then 1 else 0
		K.put(g[1], CFrame.new(x, SEA + h * 0.4, gz), V(24, math.max(h, 1), 24), nil, alpha)
		K.put(g[2], CFrame.new(x, SEA + h * 0.75, gz), V(15, math.max(h * 0.7, 1), 15), nil, alpha)
		K.put(g[3], CFrame.new(x, SEA + 1, gz), V(44, 14, 44) * math.max(start, 0.1), nil, alpha)
	end
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local tall = math.max(0, 1 - aspect)
	-- back off so the whole bottle fits, then swing over its neck
	local back = smooth(span(t, T.LAUNCH - 0.02, T.LAUNCH + 0.66))
	local pos = V(0, 1.6, -13):Lerp(V(-16, 26, -92 - tall * 16), back)
	local look = V(0, 5.4, 0):Lerp(V(0, 41, 0), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	local fov = lerp(46, 66, back)
	local roll = 0
	-- behind the cork
	local z = corkZ(t)
	local at = route(z)
	local chase = smooth(span(t, POP - 0.3, POP + 0.35))
	local behind = route(math.max(z - 34 - tall * 10, 32)) + V(0, 13, if z < 66 then z - 66 else 0)
	pos = pos:Lerp(behind, chase)
	look = look:Lerp(route(z + 60) + V(0, 4, 0), chase)
	fov = lerp(fov, 80, chase)
	roll = 0.24 * math.sin(span(t, POP, T.APEX - 0.3) * math.pi * 2.5) * chase
	-- stop in front of the coin, then around it
	local stop = smooth(span(t, T.APEX - 0.75, T.APEX + 0.1))
	if stop > 0 then
		local a = around(t)
		local d = 196 + tall * 110
		local ring = SUN + V(-math.sin(a) * d, 6 + 30 * math.sin(a / 2), -math.cos(a) * d)
		pos = pos:Lerp(ring, stop)
		look = look:Lerp(SUN + V(0, -26, 0), stop)
		fov = lerp(fov, 74, stop)
		roll = roll * (1 - stop) + 0.16 * math.sin(a)
	end
	-- chase the coin back to the island
	local home = smooth(span(t, T.RAYS, T.RAYS + 0.55))
	if home > 0 then
		local _, _, center = coin(t)
		local u = span(t, T.RAYS, T.IMPACT)
		local d = lerp(196 + tall * 110, 34 + tall * 14, smooth(u))
		pos = pos:Lerp(center + V(0, lerp(36, 13, u), d), home)
		look = look:Lerp(center + V(0, lerp(-26, -4, u), 0), home)
		roll += 0.12 * math.sin(u * math.pi * 2) * home
	end
	return pos, look, fov, roll
end

return Theme
