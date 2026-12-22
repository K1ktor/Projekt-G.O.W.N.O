--!nonstrict
-- Viral Machines, "Match found": we get sucked into the machine and race low over a city built on a circuit board.
-- Robot arms snap a giant cube together, its screen says MATCH FOUND and the whole board lights up in the rarity
-- colour. Then a laser grid scans the city and a printer builds the influencer layer by layer on the crate's place.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local TEAL = rgb(0, 220, 200)
local DARK = rgb(10, 26, 32)
local BOARD = -30 -- height of the circuit board
local HUB = V(0, 34, 420) -- middle of the cube
local HALF = 15 -- half the size of one of its eight pieces
local FIRST_SNAP, SNAP_GAP = T.LAUNCH + 1.3, 0.21

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(2, 8, 14), rgb(3, 14, 22), rgb(4, 30, 38), rgb(6, 66, 70), rgb(4, 30, 36), rgb(2, 8, 12) },
	SkyRoof = { rgb(1, 4, 8), rgb(2, 7, 12), rgb(2, 8, 14) },
	Ambient = rgb(130, 165, 170),
	Disc = rgb(4, 32, 40),
	DiscGlow = rgb(0, 150, 140),
	Back = { rgb(0, 80, 84), rgb(0, 190, 170) },
	Confetti = { rgb(0, 240, 210), rgb(255, 255, 255), rgb(255, 210, 60) },
	Mist = { rgb(4, 24, 30), rgb(6, 36, 42), rgb(8, 50, 54) },
	HaloColor = rgb(0, 220, 200),
	Magic = { rgb(60, 140, 160), rgb(0, 190, 220), rgb(0, 240, 200) },
	ApexFlash = 0.45,
	Shakes = { { T.LAUNCH, 1.2, 0.7 }, { T.APEX, 1.8, 0.7 }, { T.RAYS, 0.6, 0.8 } },
	Sounds = {
		{ T.LAUNCH, "BeamFire", 0.9, 0.8 },
		{ T.LAUNCH, "Smash", 0.8, 1 },
		{ T.LAUNCH + 0.25, "NitroBoost", 0.8, 1.2 },
		{ T.LAUNCH + 0.9, "Whoosh", 0.7, 0.8 },
		{ T.APEX - 0.25, "RebirthCharge", 0.4, 1.6 },
		{ T.APEX, "RebirthBoom", 1, 1 },
		{ T.APEX + 0.15, "LevelUp", 0.8, 1 },
		{ T.RAYS, "BeamCharge", 0.9, 1.3 },
		{ T.RAYS + 0.3, "NitroBoost", 0.6, 0.7 },
		{ T.RAYS + 1.1, "Zap", 0.7, 0.9 },
		{ T.RAYS + 1.35, "Zap", 0.7, 1.1 },
		{ T.RAYS + 1.6, "Zap", 0.8, 1.3 },
	},
}
for i = 0, 7 do
	table.insert(Theme.Sounds, 5 + i, { FIRST_SNAP + i * SNAP_GAP, "TrapSnap", 0.8, 0.8 + i * 0.08 })
	table.insert(Theme.Shakes, { FIRST_SNAP + i * SNAP_GAP, 0.35, 0.15 })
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

-- after the match the cube takes off from its table
local function lift(t: number): number
	return 9 * outBack(span(t, T.APEX + 0.45, T.APEX + 0.8)) + math.sin(t * 4) * smooth(span(t, T.APEX + 0.6, T.APEX + 1))
end

-- where piece i (1..8) of the cube is: carried in by its arm, then in its slot
local function slot(i: number): Vector3
	return V(if i % 2 == 1 then -1 else 1, if i <= 4 then -1 else 1, if (i - 1) % 4 < 2 then 1 else -1)
end
local function piece(i: number, t: number): (Vector3, number)
	local at = FIRST_SNAP + (i - 1) * SNAP_GAP
	local u = span(t, at - 0.62, at)
	local d = slot(i)
	local from = HUB + V(d.X * 74, 26 + d.Y * 8, d.Z * 40)
	local open = 0.6 + 4 * (1 - outCubic(span(t, T.APEX, T.APEX + 0.35))) * (if t >= T.APEX then 1 else 0)
	return from:Lerp(HUB + V(0, lift(t), 0) + d * (HALF + open), u * u * u), u
end

function Theme.Build(stage: any, folder: Instance): any
	-- World: parts that stand still and only show from LAUNCH on. Lit: neon that takes the rarity colour
	local s: any = { World = {}, Lit = {}, Traces = {} }
	local function still(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): any
		local p = K.solid(folder, name, shape, size, cf, color, material)
		table.insert(s.World, p)
		return p
	end
	local function lit(name: string, size: Vector3, cf: CFrame, color: Color3)
		local p = still(name, "Block", size, cf, color, Enum.Material.Neon)
		table.insert(s.Lit, { Part = p, Color = color, Far = (cf.Position - V(HUB.X, BOARD, HUB.Z)).Magnitude, Z = cf.Position.Z })
	end
	still("Board", "Block", V(1300, 4, 900), CFrame.new(0, BOARD - 2, 480), rgb(6, 40, 42))

	-- traces: long lines with a right-angled jog
	for i = 1, 34 do
		local side = if i % 2 == 0 then 1 else -1
		local lane = math.ceil(i / 2)
		local x1 = side * (if lane <= 3 then 6 + lane * 6 else 20 + lane * 14)
		local x2 = x1 + side * (if lane <= 3 then 0 else (hash(i, 1) - 0.5) * 60)
		local z1, z2, z3 = 34, 120 + hash(i, 2) * 240, 700
		local c = if i % 5 == 0 then rgb(40, 120, 255) else rgb(0, 130, 124)
		local w = if lane <= 3 then 1.4 else 2.2
		lit("Trace", V(w, 0.6, z2 - z1), CFrame.new(x1, BOARD + 0.3, (z1 + z2) / 2), c)
		if math.abs(x2 - x1) > 1 then
			lit("Trace", V(math.abs(x2 - x1) + w, 0.6, w), CFrame.new((x1 + x2) / 2, BOARD + 0.3, z2), c)
		end
		lit("Trace", V(w, 0.6, z3 - z2), CFrame.new(x2, BOARD + 0.3, (z2 + z3) / 2), c)
		s.Traces[i] = { X1 = x1, X2 = x2, Z1 = z1, Z2 = z2, Z3 = z3, C = c }
	end
	s.Pulse = {}
	for i = 1, 34 do
		s.Pulse[i] = K.newPart(folder, "Pulse", "Block", TEAL)
	end

	-- chips and towers of the city, tall ones further out
	for i = 1, 58 do
		local side = if i % 2 == 0 then 1 else -1
		local z = 70 + math.floor(i / 2) * 20 + hash(i, 5) * 10
		local x = side * (44 + hash(i, 6) ^ 1.4 * 210)
		if math.abs(z - HUB.Z) < 95 then
			x = side * (130 + hash(i, 6) * 130)
		end
		local w, d = 16 + hash(i, 7) * 18, 14 + hash(i, 8) * 12
		local h = 8 + hash(i, 9) * 26 + math.abs(x) * 0.28
		local body = DARK:Lerp(rgb(22, 60, 70), hash(i, 10))
		local chip = still("Chip", "Block", V(w, h, d), CFrame.new(x, BOARD + h / 2, z), body)
		table.insert(s.Lit, { Part = chip, Color = body, Far = (chip.CFrame.Position - K.Origin.Position - V(HUB.X, BOARD, HUB.Z)).Magnitude, Z = z, Body = true })
		local c = if hash(i, 11) > 0.7 then rgb(60, 130, 255) else rgb(0, 190, 170)
		lit("Light", V(w * 0.7, 1, d * 0.7), CFrame.new(x, BOARD + h + 0.2, z), c)
		lit("Light", V(w * 0.5, 2.4, 0.6), CFrame.new(x, BOARD + h * (0.45 + hash(i, 12) * 0.3), z - d / 2), c)
		if hash(i, 13) > 0.45 then
			lit("Light", V(0.6, h * 0.6, 2), CFrame.new(x - side * w / 2, BOARD + h * 0.5, z), c)
		end
	end

	-- giant gears half sunk into the board, right next to the road
	s.Gears = {}
	for i, g in { { -58, 150, 34, 1 }, { 60, 205, 38, -1 }, { -64, 275, 36, 1 }, { 150, 330, 60, -1 }, { -170, 380, 70, 1 } } do
		local gear = { X = g[1], Z = g[2], R = g[3], Dir = g[4], Teeth = {} }
		local c = if i % 2 == 0 then rgb(40, 96, 110) else rgb(30, 74, 90)
		gear.Disc = K.newPart(folder, "Gear", "Cylinder", c, Enum.Material.Metal)
		gear.Hub = K.newPart(folder, "Gear", "Cylinder", rgb(0, 200, 180))
		for k = 1, 10 do
			gear.Teeth[k] = K.newPart(folder, "Gear", "Block", c, Enum.Material.Metal)
		end
		s.Gears[i] = gear
	end

	-- falling numbers
	s.Digits = {}
	for i = 1, 44 do
		s.Digits[i] = K.newText(folder, if hash(i, 15) > 0.5 then "1" else "0", if i % 3 == 0 then rgb(170, 255, 240) else TEAL, rgb(0, 50, 56))
	end

	-- the way in: a tunnel of square frames
	s.Frames = {}
	for i = 1, 11 do
		local bars = {}
		for k = 1, 4 do
			bars[k] = K.newPart(folder, "Frame", "Block", TEAL)
		end
		s.Frames[i] = bars
	end

	-- the cube, its table and the robot arms
	still("Table", "Cylinder", V(24, 74, 74), CFrame.new(HUB.X, BOARD + 12, HUB.Z) * K.UPRIGHT, rgb(18, 50, 60), Enum.Material.Metal)
	still("Table", "Cylinder", V(8, 94, 94), CFrame.new(HUB.X, BOARD + 4, HUB.Z) * K.UPRIGHT, rgb(12, 34, 44), Enum.Material.Metal)
	s.TableRing = K.newPart(folder, "TableRing", "Cylinder", TEAL)
	s.Pieces = {}
	for i = 1, 8 do
		local p = { Body = K.newPart(folder, "Piece", "Block", rgb(22, 58, 70), Enum.Material.Metal), Panels = {} }
		for k = 1, 3 do
			p.Panels[k] = K.newPart(folder, "Panel", "Block", TEAL)
		end
		s.Pieces[i] = p
	end
	s.Screen = K.newPart(folder, "Screen", "Block", rgb(4, 16, 22), Enum.Material.SmoothPlastic)
	s.Search = K.newText(folder, "SEARCHING...", rgb(120, 255, 235), rgb(0, 40, 46))
	s.Match = K.newText(folder, "MATCH", K.WHITE, rgb(6, 20, 26))
	s.Found = K.newText(folder, "FOUND!", K.WHITE, rgb(6, 20, 26))
	s.CubeGlow = K.newCard(folder, "glow", 1.4)
	s.BoardGlow = K.newCard(folder, "glow", 1.4)
	s.Arms = {}
	for i = 1, 4 do
		local arm = {}
		for _, name in { "Base", "Upper", "Fore" } do
			arm[name] = K.newPart(folder, "Arm", "Cylinder", if name == "Fore" then rgb(255, 170, 30) else rgb(60, 74, 88), Enum.Material.Metal)
		end
		arm.Joint = K.newPart(folder, "Arm", "Ball", rgb(255, 170, 30), Enum.Material.Metal)
		arm.Hand = K.newPart(folder, "Arm", "Block", rgb(60, 74, 88), Enum.Material.Metal)
		arm.Claws = { K.newPart(folder, "Arm", "Block", rgb(255, 200, 60), Enum.Material.Metal), K.newPart(folder, "Arm", "Block", rgb(255, 200, 60), Enum.Material.Metal) }
		s.Arms[i] = arm
	end
	s.Ring = {} -- shock wave over the board
	for i = 1, 28 do
		s.Ring[i] = K.newPart(folder, "Ring", "Block", TEAL)
	end

	-- the way back: laser grid and printer
	s.Grid = {}
	for i = 1, 20 do
		s.Grid[i] = K.newPart(folder, "Grid", "Block", TEAL)
	end
	s.Rails, s.Layers = {}, {}
	for i = 1, 2 do
		s.Rails[i] = K.newPart(folder, "Rail", "Block", rgb(60, 74, 88), Enum.Material.Metal)
	end
	s.Bridge = K.newPart(folder, "Bridge", "Block", rgb(255, 170, 30), Enum.Material.Metal)
	s.Nozzle = K.newPart(folder, "Nozzle", "Block", rgb(60, 74, 88), Enum.Material.Metal)
	s.Laser = K.newPart(folder, "Laser", "Block", K.WHITE)
	for i = 1, 26 do
		s.Layers[i] = K.newPart(folder, "Layer", "Block", TEAL)
	end
	s.Shown = false
	for _, p in s.World do
		p.Transparency = 1
	end
	return s
end

local FACE = CFrame.new(0, 0, HUB.Z - HALF * 2 - 1.8) -- plane of the cube's front

function Theme.Update(stage: any, s: any, t: number, view: any)
	local inside = t >= T.LAUNCH
	local flying = inside and t < T.IMPACT
	if s.Shown ~= inside then
		s.Shown = inside
		for _, p in s.World do
			p.Transparency = if inside then 0 else 1
		end
	end

	-- lights of the city: the rarity colour runs out from the cube; the laser grid lights them up once more
	local wave = if t >= T.APEX then (t - T.APEX) * 620 else -1
	local sweep = lerp(560, -10, smooth(span(t, T.RAYS, T.RAYS + 1.45)))
	local final = view.Reveal >= 0
	if inside then
		for i, l in s.Lit do
			local c = l.Color
			if l.Body then -- walls of the towers only catch some of the light
				if wave > l.Far and not final then
					c = c:Lerp(view.Magic, 0.45)
				end
			elseif final then
				c = if i % 4 == 0 then view.Magic:Lerp(K.BLACK, 0.35) else c:Lerp(K.BLACK, 0.4)
			elseif wave > l.Far then
				c = view.Magic:Lerp(K.WHITE, 0.6 * (1 - span(wave - l.Far, 0, 120)))
				if t >= T.RAYS and l.Z > sweep then
					c = view.Magic:Lerp(K.BLACK, 0.3)
				end
			end
			if l.Part.Color ~= c then
				l.Part.Color = c
			end
		end
	end
	for i, p in s.Pulse do
		local tr = s.Traces[i]
		local jog = math.abs(tr.X2 - tr.X1)
		local len = tr.Z3 - tr.Z1 + jog
		local way = (t * (150 + hash(i, 20) * 130) + hash(i, 21) * len) % len
		local first = tr.Z2 - tr.Z1
		local x, z, along = tr.X1, tr.Z1 + way, true
		if way > first + jog then
			x, z = tr.X2, tr.Z2 + way - first - jog
		elseif way > first then
			x, z, along = lerp(tr.X1, tr.X2, (way - first) / jog), tr.Z2, false
		end
		K.put(p, CFrame.new(x, BOARD + 1.2, z), if along then V(3, 2, 16) else V(16, 2, 3), if t >= T.APEX then view.Magic:Lerp(K.WHITE, 0.4) else rgb(150, 255, 240), if inside then 1 else 0)
	end

	for _, g in s.Gears do
		local on = if inside then 1 else 0
		local cf = CFrame.new(g.X, BOARD + g.R * 0.55, g.Z) * CFrame.Angles(0, if g.Dir > 0 then 0.5 else -0.5, t * 1.7 * g.Dir)
		K.put(g.Disc, cf * CFrame.Angles(0, math.rad(90), 0), V(9, g.R * 1.7, g.R * 1.7), nil, on)
		K.put(g.Hub, cf * CFrame.Angles(0, math.rad(90), 0), V(10.5, g.R * 0.55, g.R * 0.55), if t >= T.APEX then view.Magic:Lerp(K.BLACK, if final then 0.4 else 0) else rgb(0, 200, 180), on)
		for k, p in g.Teeth do
			K.put(p, cf * CFrame.Angles(0, 0, k / 10 * math.pi * 2) * CFrame.new(0, g.R * 0.94, 0), V(g.R * 0.3, g.R * 0.32, 9), nil, on)
		end
	end

	-- rain of numbers on both sides of the road
	for i, c in s.Digits do
		local ink = if t >= T.APEX + 0.15 then view.Magic:Lerp(K.WHITE, 0.35) elseif i % 3 == 0 then rgb(170, 255, 240) else TEAL
		if c.Label.TextColor3 ~= ink then
			c.Label.TextColor3 = ink
		end
		local side = if i % 2 == 0 then 1 else -1
		local fall = (hash(i, 30) - t * (0.35 + hash(i, 31) * 0.3)) % 1
		local size = 9 + hash(i, 32) * 7
		local x = side * (30 + hash(i, 33) * 90)
		local z = 90 + (i / #s.Digits) * 520
		if final then
			x = side * (34 + hash(i, 33) * 130)
		elseif math.abs(z - HUB.Z) < 60 then
			x = side * (100 + hash(i, 33) * 60)
		end
		K.placeText(c, CFrame.new(x, BOARD + fall * 150, z), size, size * 1.2, if inside then math.min(1, fall * 5) * (if final then 0.6 else 1) else 0)
	end

	-- tunnel: frames rush by, each one turned a bit more
	for i, bars in s.Frames do
		local u = i / #s.Frames
		local on = if flying and t < T.LAUNCH + 1.2 then outCubic(span(t, T.LAUNCH + i * 0.012, T.LAUNCH + 0.12 + i * 0.012)) else 0
		local cf = CFrame.new(0, lerp(5, -8, u * u), 3 + u * 96) * CFrame.Angles(0, 0, math.sin(t * 3 + i * 0.5) * 0.3)
		local r = 11 + u * 7
		for k, p in bars do
			K.put(p, cf * CFrame.Angles(0, 0, k * math.pi / 2) * CFrame.new(0, r, 0), V(r * 2 + 1, 1, 1.6), if i % 2 == 0 then TEAL else rgb(50, 110, 255), on)
		end
	end

	-- the cube comes together piece by piece
	local pop = if t >= T.APEX then 1 - span(t, T.APEX, T.APEX + 0.4) else 0
	local gone = t >= T.IMPACT
	local cubeOn = if inside and not gone then 1 else 0
	for i, pc in s.Pieces do
		local pos, u = piece(i, t)
		local at = FIRST_SNAP + (i - 1) * SNAP_GAP
		local hit = if t >= at then 1 - span(t, at, at + 0.25) else 0
		local cf = CFrame.new(pos) * CFrame.Angles((1 - u) * 1.2, (1 - u) * 1.8, 0)
		local size = HALF * 2
		local d = slot(i)
		K.put(pc.Body, cf, V(size, size, size), nil, if u > 0 then cubeOn else 0)
		local c = (if t >= T.APEX then view.Magic else rgb(0, 170, 160)):Lerp(K.WHITE, math.max(hit * 0.6, pop * 0.5))
		local q = size * 0.72
		K.put(pc.Panels[1], cf * CFrame.new(d.X * HALF, 0, 0), V(1.4, q, q), c, if u > 0 then cubeOn else 0)
		K.put(pc.Panels[2], cf * CFrame.new(0, 0, d.Z * HALF), V(q, q, 1.4), c, if u > 0 then cubeOn else 0)
		K.put(pc.Panels[3], cf * CFrame.new(0, d.Y * HALF, 0), V(q, 1.4, q), c, if u > 0 then cubeOn else 0)
	end
	local screen = outBack(span(t, T.APEX - 0.3, T.APEX - 0.08))
	local mid = HUB.Y + lift(t)
	K.put(s.Screen, FACE * CFrame.new(0, mid, 0), V(54 * screen, 38 * screen, 1), rgb(4, 16, 22):Lerp(view.Magic, if t >= T.APEX then 0.22 else 0), if t > T.APEX - 0.3 then cubeOn else 0)
	local yes = outBack(span(t, T.APEX, T.APEX + 0.25))
	local yes2 = outBack(span(t, T.APEX + 0.14, T.APEX + 0.4))
	K.placeText(s.Search, FACE * CFrame.new(0, mid - 11, -1), 46, 12, if t > T.APEX - 0.22 and t < T.APEX then cubeOn else 0)
	K.placeText(s.Match, FACE * CFrame.new(0, mid + 9, -1.2), 48 * yes, 18 * yes, if t >= T.APEX then cubeOn else 0)
	K.placeText(s.Found, FACE * CFrame.new(0, mid - 9, -1.2), 48 * yes2, 18 * yes2, if t >= T.APEX + 0.14 then cubeOn else 0)
	K.glow(s.CubeGlow, view.Cam, HUB + V(0, 0, 60), 330, 330, view.Magic, if t >= T.APEX then cubeOn * (0.45 + 0.35 * pop) else 0)
	local spread = math.clamp(wave, 0, 700)
	K.placeCard(s.BoardGlow, K.Origin * CFrame.new(HUB.X, BOARD + 0.8, HUB.Z) * CFrame.Angles(math.rad(90), 0, 0), spread, spread, view.Magic, if flying and wave > 0 then 0.6 else 0)
	K.put(s.TableRing, CFrame.new(HUB.X, BOARD + 24.4, HUB.Z) * K.UPRIGHT, V(1.4, 66, 66), if final then view.Magic:Lerp(K.BLACK, 0.4) elseif t >= T.APEX then view.Magic else TEAL, if inside then 1 else 0)
	for i, p in s.Ring do
		local a = i / #s.Ring * math.pi * 2
		local r = 40 + wave * 0.7
		K.put(p, CFrame.new(HUB.X + math.cos(a) * r, BOARD + 4, HUB.Z + math.sin(a) * r) * CFrame.Angles(0, -a, 0), V(5, 8, r * 0.235), view.Magic:Lerp(K.WHITE, 0.4), if wave > 0 and wave < 560 then 1 - wave / 560 else 0)
	end

	-- robot arms: the hand holds the piece it is carrying, then swings back
	for i, arm in s.Arms do
		local d = slot(i)
		local base = V(HUB.X + d.X * 84, BOARD, HUB.Z + d.Z * 34)
		local shoulder = base + V(0, 26, 0)
		local cheer = smooth(span(t, T.APEX + 0.35, T.APEX + 0.7)) * (1 + 0.35 * math.sin(t * 14 + i * 1.6)) -- hands up!
		local rest = HUB + V(d.X * (66 + 10 * cheer), 30 + math.sin(t * 3 + i) * 3 + 26 * cheer, d.Z * 36)
		local hand = rest
		for _, k in { i, i + 4 } do
			local pos, u = piece(k, t)
			local at = FIRST_SNAP + (k - 1) * SNAP_GAP
			local hold = pos + V(d.X * (HALF + 6), slot(k).Y * 4, 0)
			if t >= at - 0.62 and t < at + 0.22 then
				hand = hold:Lerp(rest, smooth(span(t, at + 0.03, at + 0.22)))
				hand = rest:Lerp(hand, smooth(span(t, at - 0.62, at - 0.5)))
			end
		end
		local gap = hand - shoulder
		local bend = math.sqrt(math.max(0, 50 ^ 2 - (gap.Magnitude / 2) ^ 2))
		local elbow = (shoulder + hand) / 2 + V(d.X * 0.7, 1, 0).Unit * bend
		local on = if inside then 1 else 0
		K.put(arm.Base, CFrame.new(base + V(0, 13, 0)) * K.UPRIGHT, V(26, 20, 20), nil, on)
		K.line(arm.Upper, shoulder, elbow, 9, rgb(60, 74, 88), on)
		K.line(arm.Fore, elbow, hand, 6.5, rgb(255, 170, 30), on)
		K.put(arm.Joint, CFrame.new(elbow), V(14, 14, 14), nil, on)
		K.put(arm.Hand, CFrame.new(hand), V(5, 15, 15), nil, on)
		for k, p in arm.Claws do
			K.put(p, CFrame.new(hand + V(-d.X * 5, 0, if k == 1 then 9 else -9)), V(12, 6, 3.5), nil, on)
		end
	end

	-- laser grid sweeping over the city towards the crate
	local grid = if t >= T.RAYS and flying then span(sweep, view.Eye.Z + 30, view.Eye.Z + 110) else 0
	for i, p in s.Grid do
		if i <= 13 then
			K.put(p, CFrame.new((i - 7) * 26, BOARD + 60, sweep), V(1, 120, 1), view.Magic:Lerp(K.WHITE, 0.45), grid)
		else
			K.put(p, CFrame.new(0, BOARD + (i - 14) * 20, sweep), V(312, 1, 1), view.Magic:Lerp(K.WHITE, 0.45), grid)
		end
	end

	-- printer: builds a blocky person from the feet up
	local printed = span(t, T.RAYS + 1, T.IMPACT - 0.12)
	local on = if t > T.RAYS + 0.6 and flying then 1 else 0
	local top = printed * 9.1
	for i, p in s.Rails do
		K.put(p, CFrame.new(if i % 2 == 0 then 7 else -7, 6, 4), V(0.9, 13, 0.9), nil, on)
	end
	K.put(s.Bridge, CFrame.new(0, top + 2.4, 4), V(15, 1.1, 1.4), nil, on)
	local zig = math.sin(t * 34)
	K.put(s.Nozzle, CFrame.new(zig * 3, top + 1.6, 1.5), V(1.6, 1.5, 6), nil, on)
	K.put(s.Laser, CFrame.new(0, top, 0), V(8, 0.22, 5), view.Magic:Lerp(K.WHITE, 0.6), on)
	for i, p in s.Layers do
		-- 1..10 legs (left, right), 11..26 body and head
		local h, x, w
		if i <= 10 then
			h, x, w = math.ceil(i / 2) * 0.6 - 0.3, if i % 2 == 0 then 0.8 else -0.8, 1.3
		else
			h, x = 3 + (i - 10.5) * 0.38, 0
			w = if h < 5.8 then 5 elseif h < 6.2 then 2 else 3.5
		end
		local fresh = 1 - span(top - h, 0, 1.4)
		K.put(p, CFrame.new(x, h, 0), V(w, if i <= 10 then 0.5 else 0.3, if h > 6.2 then 3 else 1.6), view.Magic:Lerp(K.WHITE, fresh * 0.5), if top > h then on else 0)
	end
end

local WAY = {
	-- time, camera, looks at, field of view, roll
	{ T.LAUNCH, V(0, 1.6, -13), V(0, 5.4, 0), 46, 0 },
	{ T.LAUNCH + 0.22, V(0, 3, -7), V(0, 4, 30), 74, 0.1 },
	{ T.LAUNCH + 0.75, V(0, -6, 82), V(0, -14, 150), 86, 0.3 },
	{ T.LAUNCH + 1.15, V(-4, -14, 170), V(2, -10, 260), 84, -0.22 },
	{ T.LAUNCH + 1.6, V(8, -10, 258), V(0, 12, 380), 78, 0.12 },
	{ T.LAUNCH + 2.3, V(34, 14, 310), V(0, 30, 420), 70, 0.04 },
	{ T.APEX, V(10, 40, 304), V(0, 26, 420), 64, 0 },
	{ T.APEX + 0.7, V(-8, 58, 284), V(0, 20, 420), 66, 0 },
	{ T.RAYS, V(-12, 66, 274), V(0, 18, 420), 66, 0 },
	{ T.RAYS + 0.6, V(-8, 44, 170), V(0, 10, 320), 82, -0.12 },
	{ T.RAYS + 1.1, V(5, 26, 14), V(0, 2, 80), 80, 0.12 },
	{ T.RAYS + 1.45, V(3, 10, -17), V(0, 4, 4), 64, 0.04 },
	{ T.IMPACT, V(0, 4, -21), V(0, 5, 0), 56, 0 },
}

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local pos, look, fov, roll = fly(WAY, t)
	if aspect < 1 then -- phones: step back so that the whole cube fits
		pos -= V(0, 0, 45 * smooth(span(t, T.LAUNCH + 1.5, T.APEX)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.8))))
	end
	return pos, look, fov, roll
end

return Theme
