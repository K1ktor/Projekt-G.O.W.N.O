--!nonstrict
-- Celebrity Crate, "The award show": we walk on a floor of stars through one pair of giant curtains after another. At
-- the end the golden star comes down from the sky onto its podium. Then the star chases us back out of the theatre,
-- every curtain slams shut behind it, and it takes the last bow in front of the closed curtain, where the crate stood.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local PLASTIC, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon
local RED, WINE = rgb(206, 22, 40), rgb(128, 8, 32)
local GOLD, DARK_GOLD = rgb(255, 190, 50), rgb(186, 116, 22)
local WARM = rgb(255, 214, 130)
local GATES = { 26, 68, 112, 158 } -- z of the curtains
local FOLDS = 9 -- of each half
local HIGH = 58 -- curtains
local STOP = 184 -- where we stand in front of the podium
local PODIUM = 322
local STAR = V(0, 104, PODIUM) -- the trophy on its podium
local TILES = 17

local Theme = {
	Floor = false,
	Crate = false,
	Use = { Back = false },
	SkyWall = { rgb(24, 6, 22), rgb(44, 8, 30), rgb(92, 16, 42), rgb(150, 44, 40), rgb(60, 12, 30), rgb(20, 5, 16) },
	SkyRoof = { rgb(12, 3, 14), rgb(16, 4, 18), rgb(24, 6, 22) },
	Ambient = rgb(156, 128, 122),
	Mist = { rgb(30, 6, 20), rgb(40, 8, 24), rgb(54, 12, 28) },
	Disc = rgb(50, 8, 20),
	DiscGlow = rgb(255, 180, 70),
	Confetti = { rgb(255, 205, 80), rgb(255, 240, 200), rgb(220, 30, 50) },
	Magic = { rgb(255, 214, 130), rgb(255, 190, 60), rgb(255, 200, 70) },
	LaunchFlash = 0.6,
	ApexFlash = 0.65,
	Shakes = { { T.LAUNCH, 0.7, 0.6 }, { T.APEX, 2, 0.6 }, { T.RAYS + 0.3, 0.5, 0.3 }, { T.RAYS + 0.65, 0.5, 0.3 }, { T.RAYS + 0.95, 0.5, 0.3 }, { T.RAYS + 1.3, 0.9, 0.4 } },
	Sounds = {
		{ T.LAUNCH, "Firework", 0.8, 1 },
		{ T.LAUNCH + 0.05, "Announce", 0.8, 1 },
		{ T.LAUNCH + 0.15, "Whoosh", 0.9, 0.7 },
		{ T.LAUNCH + 0.75, "Whoosh", 0.9, 0.78 },
		{ T.LAUNCH + 1.25, "Whoosh", 0.9, 0.86 },
		{ T.LAUNCH + 1.7, "Whoosh", 0.9, 0.94 },
		{ T.LAUNCH + 2.2, "BeamCharge", 0.8, 1.1 },
		{ T.APEX, "RebirthBoom", 0.9, 1.1 },
		{ T.APEX, "HeavyHit", 0.9, 0.7 },
		{ T.APEX + 0.05, "WinLegendary", 0.8, 1 },
		{ T.APEX + 0.3, "Firework", 0.9, 0.9 },
		{ T.APEX + 0.6, "Firework", 0.8, 1.1 },
		{ T.APEX + 0.95, "Firework", 0.8, 0.8 },
		{ T.RAYS, "RocketLaunch", 0.8, 1.2 },
		{ T.RAYS + 0.3, "Swing", 1, 0.6 },
		{ T.RAYS + 0.65, "Swing", 1, 0.66 },
		{ T.RAYS + 0.95, "Swing", 1, 0.72 },
		{ T.RAYS + 1.3, "HeavyHit", 0.8, 0.8 },
		{ T.RAYS + 1.45, "BeamCharge", 0.7, 1.4 },
	},
}

----------------------------------------------------------------------
-- Who is where
----------------------------------------------------------------------
-- how deep in the theatre we are on the way in
local function walk(t: number): number
	local u = span(t, T.LAUNCH, T.LAUNCH + 2.55)
	return lerp(-13, STOP, lerp(u, smooth(u), 0.55))
end
-- centre, size and spin of the trophy
local function trophy(t: number): (Vector3, number, number)
	if t < T.APEX then
		local u = span(t, T.LAUNCH + 1.2, T.APEX)
		return STAR + V(0, 330 * (1 - u) ^ 1.6, 0), 1, (1 - u) * 14
	end
	local u = span(t, T.RAYS - 0.05, T.IMPACT - 0.45)
	local e = smooth(u) * 0.75 + 0.25 * u
	local hop = math.abs(math.sin(span(t, T.APEX, T.APEX + 0.5) * math.pi)) * 6 * (1 - span(t, T.APEX, T.APEX + 0.5))
	-- low through the gates, landing where the crate stood
	local y = lerp(STAR.Y, 26, smooth(span(e, 0, 0.42)))
	y = lerp(y, 7.5, smooth(span(e, 0.5, 1)))
	-- last bow: it jumps up spinning and comes down exactly on the white flash
	local bow = span(t, T.IMPACT - 0.45, T.IMPACT)
	hop += 9 * math.sin(math.pi * bow)
	return V(0, y + hop, lerp(PODIUM, 0, e)), lerp(lerp(1, 0.4, smooth(span(e, 0, 0.45))), 0.14, smooth(span(e, 0.45, 1))), math.pi * 6 * smooth(u) + math.pi * 4 * bow * bow + 0.25 * math.sin(t * 2)
end

-- 0 closed .. 1 open, for gate i
local function opened(i: number, t: number): number
	local z = GATES[i]
	if t < T.APEX then
		return smooth(span(walk(t), z - 44, z - 8))
	end
	local at = select(1, trophy(t)).Z
	return 1 - outCubic(1 - span(at, z - 40, z - 4))
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
-- a five-pointed star with edges, made of 20 wedges in the XY plane
local function newStar(folder: Instance, outer: number, inner: number, depth: number, color: Color3, material: Enum.Material): any
	local list = {}
	local along, across = inner * math.cos(math.rad(36)), inner * math.sin(math.rad(36))
	for tip = 0, 4 do
		local a = math.rad(90 + tip * 72)
		local u = V(math.cos(a), math.sin(a), 0)
		for _, side in { -1, 1 } do
			local y = V(-math.sin(a), math.cos(a), 0) * side
			for _, leg in { { along, -1 }, { outer - along, 1 } } do
				-- right angle at the foot on the axis, one leg to the side, one along the axis
				local z = u * -leg[2]
				local p = Instance.new("WedgePart")
				p.Name = "Star"
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
				p.CastShadow = false
				p.Material = material
				p.Color = color
				p.Parent = folder
				table.insert(list, {
					P = p,
					CF = CFrame.fromMatrix(u * along + y * (across / 2) + u * (leg[2] * leg[1] / 2), y:Cross(z), y, z),
					Size = V(depth, across, leg[1]),
				})
			end
		end
	end
	return list
end
local function putStar(star: any, cf: CFrame, k: number, color: Color3?, alpha: number)
	for _, w in star do
		K.put(w.P, cf * (w.CF.Rotation + w.CF.Position * k), w.Size * k, color, alpha)
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Gates = {}, Tiles = {}, Heads = {}, Lamps = {}, Beams = {}, Shells = {}, Bulbs = {}, Rays = {} }
	-- the hall
	K.solid(folder, "Hall", "Block", V(116, 2, 330), CFrame.new(0, -1.6, 190), rgb(34, 16, 30))
	s.Front = K.newPart(folder, "Front", "Block", rgb(34, 16, 30), PLASTIC)
	for i = 1, 22 do -- lamps along both edges of the walk
		local side = if i % 2 == 0 then 1 else -1
		s.Lamps[i] = K.solid(folder, "Lamp", "Ball", V(2.2, 2.2, 2.2), CFrame.new(side * 24, 0.4, 14 + math.ceil(i / 2) * 15), WARM, NEON)
	end
	for g, z in GATES do
		local gate: any = { Z = z, Folds = {} }
		for i = 1, FOLDS * 2 do
			gate.Folds[i] = K.newPart(folder, "Curtain", "Cylinder", if i % 2 == 0 then RED else WINE, PLASTIC)
			gate.Folds[i + 100] = K.newPart(folder, "Fringe", "Cylinder", GOLD, PLASTIC)
		end
		for _, side in { -1, 1 } do
			K.solid(folder, "Column", "Block", V(8, HIGH + 14, 8), CFrame.new(side * 54, HIGH / 2 + 6, z), DARK_GOLD)
			K.solid(folder, "Column", "Block", V(4, HIGH + 10, 2), CFrame.new(side * 54, HIGH / 2 + 4, z - 4.6), GOLD)
		end
		K.solid(folder, "Beam", "Block", V(124, 12, 10), CFrame.new(0, HIGH + 9, z), DARK_GOLD)
		K.solid(folder, "Beam", "Block", V(124, 3, 12), CFrame.new(0, HIGH + 14, z), GOLD)
		for i = 1, 7 do -- scallops
			K.solid(folder, "Valance", "Ellipsoid", V(17, 17, 7), CFrame.new((i - 4) * 14.6, HIGH + 2, z - 5), if i % 2 == 0 then WINE else RED)
		end
		for i = 1, 8 do
			table.insert(s.Bulbs, K.solid(folder, "Bulb", "Ball", V(3, 3, 3), CFrame.new((i - 4.5) * 13.6, HIGH + 9.5, z - 5.6), WARM, NEON))
		end
		s.Gates[g] = gate
	end
	-- the audience in the dark
	for i = 1, 56 do
		local side = if i % 2 == 0 then 1 else -1
		local row = i % 4 // 2
		s.Heads[i] = { P = K.newPart(folder, "Fan", "Block", ({ rgb(214, 150, 110), rgb(150, 96, 70), rgb(96, 60, 52) })[i % 5 % 3 + 1], PLASTIC), Body = K.newPart(folder, "Shoulders", "Block", ({ rgb(60, 30, 90), rgb(30, 50, 90), rgb(90, 24, 50) })[i % 3 + 1], PLASTIC), X = side * (34 + row * 9 + hash(i, 2) * 3), Y = 2 + row * 4, Z = 36 + (i // 4) * 9.6 + hash(i, 3) * 4 }
	end
	-- walk of fame
	for i = 1, TILES do
		s.Tiles[i] = {
			Z = -14 + i * 17,
			Plate = K.newPart(folder, "Tile", "Block", rgb(92, 40, 60), PLASTIC),
			Star = K.newText(folder, "★", rgb(255, 206, 80), rgb(120, 60, 10)),
			Glow = K.newCard(folder, "glow", 1),
		}
	end
	-- podium
	for i, r in { { 40, 10 }, { 32, 12 }, { 24, 14 }, { 17, 14 } } do
		local y = ({ 5, 16, 29, 43 })[i]
		K.solid(folder, "Podium", "Cylinder", V(r[2], r[1] * 2, r[1] * 2), CFrame.new(0, y, PODIUM) * K.UPRIGHT, if i % 2 == 1 then RED else rgb(246, 210, 150))
		local ring = K.solid(folder, "PodiumRing", "Cylinder", V(2, r[1] * 2 + 3, r[1] * 2 + 3), CFrame.new(0, y + r[2] / 2 - 1, PODIUM) * K.UPRIGHT, GOLD, NEON)
		table.insert(s.Rays, ring)
	end
	s.Shadow = newStar(folder, 68, 33, 5, rgb(74, 6, 30), PLASTIC) -- dark edge, so it stands out from its own light
	s.Rim = newStar(folder, 59, 28, 9, GOLD, NEON)
	s.Star = newStar(folder, 49, 22.5, 14, rgb(240, 158, 26), PLASTIC)
	s.Core = newStar(folder, 27, 12, 18, rgb(255, 214, 90), PLASTIC)
	s.StarGlow = K.newCard(folder, "glow", 1.5)
	s.Fan = {}
	for i = 1, 14 do
		s.Fan[i] = K.newCard(folder, "ray", 1.5)
	end
	for i = 1, 10 do
		s.Beams[i] = K.newCard(folder, "ray", 1)
	end
	for i = 1, 90 do
		s.Shells[i] = K.newPart(folder, "Spark", "Block", GOLD)
	end
	s.Spots = { K.newCard(folder, "glow", 1.5), K.newCard(folder, "glow", 1.5), K.newCard(folder, "glow", 1.5) }
	return s
end

----------------------------------------------------------------------
-- Update
----------------------------------------------------------------------
function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local won = t >= T.APEX
	local me = view.Eye.Z
	local at, k, spin = trophy(t)
	K.put(s.Front, CFrame.new(0, -1.6, -20), V(116, 2, 90), nil, if flying then 1 else 0)

	-- curtains
	for g, gate in s.Gates do
		local open = if landed then 0 else opened(g, t)
		local there = if g == 1 and t < T.LAUNCH then 0 else 1 -- the first pair stands where the wall of the room was
		for i = 1, FOLDS * 2 do
			local side = if i % 2 == 0 then 1 else -1
			local n = math.ceil(i / 2) -- 1 = in the middle of the stage
			local mid = 1 - (n - 1) / FOLDS
			local from, to = (n - 0.5) * 5.3, 27 + n * 2.6
			-- the cloth swings behind while it moves and never hangs quite still
			local swing = math.sin(open * math.pi) * 0.34 * mid * side * (if won then -1 else 1) + 0.012 * math.sin(t * 2.2 + n)
			local x = side * lerp(from, to, open)
			local wave = math.sin(n * 1.3 + t * 2.5 + g) * 0.7 + (n % 2) * 1.6
			local cf = CFrame.new(x, HIGH, gate.Z + wave) * CFrame.Angles(0, 0, -swing) * CFrame.new(0, -HIGH / 2, 0)
			local color = if n % 2 == 0 then RED else WINE
			if landed then
				color = color:Lerp(rgb(28, 2, 12), 0.35 + 0.4 * mid) -- darkest right behind the influencer
			elseif won then
				color = color:Lerp(view.Magic, 0.16)
			end
			K.put(gate.Folds[i], cf * K.UPRIGHT, V(HIGH, 7.4, 7.4), color, there)
			K.put(gate.Folds[i + 100], cf * CFrame.new(0, -HIGH / 2 + 2, 0) * K.UPRIGHT, V(3.6, 7.9, 7.9), if landed then DARK_GOLD:Lerp(K.BLACK, 0.3) else GOLD, there)
		end
	end
	for i, p in s.Bulbs do -- running lights
		p.Color = if (i + math.floor(t * 9)) % 3 == 0 then rgb(255, 246, 214) else (if won and not landed then view.Magic else rgb(196, 120, 40))
	end
	for i, h in s.Heads do
		local hop = math.abs(math.sin(t * (7 + hash(i, 4) * 3) + i)) * (if won then 4 else 1.4)
		K.put(h.P, CFrame.new(h.X, h.Y + hop, h.Z), V(4.2, 4.4, 4.2), nil, if flying then 1 else 0)
		K.put(h.Body, CFrame.new(h.X, h.Y + hop - 4.8, h.Z), V(7, 5, 4), nil, if flying then 1 else 0)
	end

	-- stars on the floor light up under our feet
	for i, tile in s.Tiles do
		local lit = outBack(span(walk(t), tile.Z - 46, tile.Z - 26))
		local on = if flying then 1 else 0
		K.put(tile.Plate, CFrame.new(0, -0.5, tile.Z), V(15, 0.5, 15), rgb(66, 28, 48):Lerp(if won then view.Magic else rgb(200, 90, 60), 0.45 * lit), on)
		local size = 13 * lit
		K.placeText(tile.Star, CFrame.new(0, -0.15, tile.Z) * CFrame.Angles(math.rad(90), 0, 0), size, size, if lit > 0.1 then on else 0)
		K.placeCard(tile.Glow, K.Origin * CFrame.new(0, 0, tile.Z) * CFrame.Angles(math.rad(90), 0, 0), 30, 30, if won then view.Magic else WARM, on * lit * 0.4)
	end

	-- the trophy
	local face = CFrame.new(at) * CFrame.Angles(0, spin, 0)
	local on = if flying then 1 else 0
	putStar(s.Shadow, face, k, nil, on)
	putStar(s.Rim, face, k, if won then view.Magic else rgb(255, 150, 30), on)
	putStar(s.Star, face, k, nil, on)
	putStar(s.Core, face, k, if won then view.Magic:Lerp(K.WHITE, 0.25) else rgb(255, 214, 90), on)
	local burst = if won and flying then 1 else 0
	local settle = 1 - span(t, T.RAYS, T.RAYS + 0.5)
	K.glow(s.StarGlow, view.Cam, at + V(0, 0, 26 * k), 330 * k, 330 * k, if won then view.Magic else WARM, on * (if won then 0.5 else 0.45))
	for i, c in s.Fan do
		local len = 330 * outCubic(span(t, T.APEX, T.APEX + 0.6))
		K.placeCard(c, K.Origin * CFrame.new(STAR + V(0, 0, 30)) * CFrame.Angles(0, 0, i / #s.Fan * math.pi * 2 + t * 0.3) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 64 else 34, len, if i % 2 == 0 then view.Magic else rgb(255, 120, 50), burst * settle * 0.6)
	end
	for _, ring in s.Rays do
		ring.Color = if won then view.Magic else GOLD
	end

	-- searchlights: sweep along the walk, then all of them point at the star
	for i, c in s.Beams do
		local side = if i % 2 == 0 then 1 else -1
		local from = V(side * 62, 2, 20 + i * 30)
		local free = from + V(side * -40 + 90 * math.sin(t * 1.9 + i * 1.7), 210, 70 + 60 * math.sin(t * 1.3 + i))
		local aim = from + (at - from).Unit * 300
		local to = free:Lerp(aim, smooth(span(t, T.APEX - 0.9, T.APEX - 0.1)) * settle)
		K.softLine(c, view.Cam, from, to, 34, if won then view.Magic:Lerp(WARM, (i % 3) * 0.4) else (if i % 3 == 0 then rgb(255, 150, 150) else WARM), on * 0.5)
	end

	-- fireworks around the star
	for i, p in s.Shells do
		local shell = (i - 1) // 18
		local begin = T.APEX + ({ 0, 0.22, 0.48, 0.76, 1.02 })[shell + 1]
		local u = span(t, begin, begin + 0.95)
		if t >= begin and u < 1 and flying then
			local c = STAR + ({ V(-96, 46, 40), V(100, 60, 40), V(-60, 96, 50), V(66, 104, 50), V(0, 118, 60) })[shell + 1]
			-- even points on a ball
			local n = (i - 1) % 18
			local y = 1 - (n + 0.5) / 9
			local r = math.sqrt(1 - y * y)
			local dir = V(math.cos(n * 2.399) * r, y, math.sin(n * 2.399) * r)
			local pos = c + dir * (58 * outCubic(u)) - V(0, 22 * u * u, 0)
			local size = 5.5 * (1 - u) + 0.4
			K.put(p, CFrame.lookAt(pos, pos + dir + V(0.01, 0, 0)), V(size, size, size * 3.4), if shell % 2 == 0 then view.Magic else (if n % 2 == 0 then GOLD else view.Magic:Lerp(K.WHITE, 0.5)), 1)
		else
			K.hide(p)
		end
	end

	-- two spotlights search the closed curtain and meet on the star
	local hunt = span(t, T.RAYS + 1.05, T.IMPACT - 0.15)
	local apart = 1 - smooth(hunt)
	for i, c in s.Spots do
		local x = if i == 3 then 0 else (if i == 1 then 1 else -1) * 34 * apart * math.cos(hunt * 7)
		local y = 12 + (if i == 3 then 0 else 14 * apart * math.sin(hunt * 9 + i * 2))
		K.placeCard(c, K.Origin * CFrame.new(x, y, GATES[1] - 6), 28, 28, if i == 2 then view.Magic else WARM, if flying and hunt > 0 then (if i == 3 then 0.5 * (1 - apart) else 0.5) elseif landed and i == 3 then 0.2 else 0)
	end
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local tall = math.max(0, 1 - aspect)
	local z = walk(t)
	local into = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7))
	local step = math.sin(t * 8) * 0.5 * into -- a proud walk
	local pos = V(0, lerp(1.6, 11, into) + step, z)
	local look = V(0, lerp(5.4, 17, into), z + lerp(13, 60, into))
	-- look up to the star that comes down, then a slow push
	local up = smooth(span(t, T.APEX - 1.25, T.APEX - 0.35))
	pos = pos:Lerp(V(0, 38, STOP - tall * 34), up)
	local star = trophy(t)
	-- below the words while it comes down, above the rarity once it stands
	look = look:Lerp(V(0, math.min(star.Y, 210) + lerp(24, -22, smooth(span(t, T.APEX - 0.2, T.APEX + 0.15))), PODIUM), up)
	local fov = lerp(46, 70, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	fov = lerp(fov, 74, up) - 5 * span(t, T.APEX + 0.3, T.RAYS)
	local roll = 0.05 * math.sin(t * 2.1) * into
	-- backwards out of the theatre, the star behind us
	local out = span(t, T.RAYS - 0.1, T.IMPACT - 0.42)
	if out > 0 then
		local e = smooth(out) * 0.75 + 0.25 * out
		pos = V(0, lerp(pos.Y, 9, smooth(span(out, 0.05, 0.6))), lerp(pos.Z, -34 - tall * 16, e))
		look = look:Lerp(star + V(0, 3 * out, 0), smooth(span(out, 0, 0.3)))
		fov = lerp(fov, lerp(80, 62, smooth(span(out, 0.6, 1))), smooth(span(out, 0, 0.3)))
		roll = roll * (1 - out) + 0.14 * math.sin(out * math.pi * 2)
	end
	return pos, look, fov, roll
end

return Theme
