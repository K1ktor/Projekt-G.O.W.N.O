--!nonstrict
-- ULTRA Squad Crate, "Combine!": the crate shoots out an energy core, huge robot parts fly in from all sides and slam
-- together around it (feet, legs, hips, chest, arms, head). The visor lights up in the rarity colour, wings unfold,
-- and the robot fires its fist: up into the sky, over the top and straight down on the crate.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local PINK, HOT, IVORY, NAVY, STEEL, GOLD = rgb(255, 70, 175), rgb(200, 30, 130), rgb(188, 184, 214), rgb(44, 38, 74), rgb(104, 100, 136), rgb(255, 190, 50)
local METAL = Enum.Material.Metal
local ROOT = CFrame.new(0, -14, 86) -- where the robot stands (feet at y = 0 of its own space), it looks at the crate (-Z)
local WATCH = CFrame.new(-150, -72, 260) * CFrame.Angles(0, math.rad(-24), 0) -- where it stands behind the influencer at the end
local PUNCH = T.RAYS -- the fist takes off
local TURN = T.RAYS + 0.8 -- it hangs in the air and turns over
local TOP = 430 -- how high

-- when each piece locks in, where it comes from (robot space) and what the hit looks like
local PIECES = {
	{ Name = "footL", At = 3.95, From = Vector3.new(-420, 60, 160), Hit = Vector3.new(-24, 6, -8), Say = "CLANK!" },
	{ Name = "footR", At = 4.12, From = Vector3.new(420, 60, 120), Hit = Vector3.new(24, 6, -8) },
	{ Name = "legL", At = 4.42, From = Vector3.new(-380, 120, -200), Hit = Vector3.new(-23, 16, -4) },
	{ Name = "legR", At = 4.55, From = Vector3.new(380, 160, 200), Hit = Vector3.new(23, 26, -4), Say = "CHONK!" },
	{ Name = "hips", At = 4.88, From = Vector3.new(60, 420, 260), Hit = Vector3.new(0, 48, 0) },
	{ Name = "torso", At = 5.25, From = Vector3.new(-80, 460, 200), Hit = Vector3.new(0, 82, 0), Say = "BOOM!" },
	{ Name = "armL", At = 5.6, From = Vector3.new(-460, 90, 80), Hit = Vector3.new(-32, 112, 0) },
	{ Name = "armR", At = 5.76, From = Vector3.new(460, 130, 60), Hit = Vector3.new(32, 112, 0), Say = "KLANG!" },
	{ Name = "head", At = 6.14, From = Vector3.new(0, 430, 60), Hit = Vector3.new(0, 122, 0) },
}

local Theme = {
	Floor = false, -- the camera goes around the robot below the studio floor
	Crate = true, -- it is what the fist aims at
	Use = { Sea = true, Moon = true, Stars = true },
	SkyWall = { rgb(14, 16, 62), rgb(22, 30, 98), rgb(30, 62, 150), rgb(48, 158, 200), rgb(24, 60, 130), rgb(12, 18, 60) },
	SkyRoof = { rgb(8, 8, 36), rgb(10, 11, 48), rgb(14, 16, 62) },
	Ambient = rgb(136, 136, 172),
	Sea = { rgb(44, 62, 140), rgb(96, 150, 206) },
	Mist = { rgb(22, 30, 84), rgb(26, 40, 104), rgb(32, 54, 124) },
	Disc = rgb(20, 18, 62),
	DiscGlow = rgb(120, 70, 220),
	Back = { rgb(70, 30, 120), rgb(200, 60, 170) },
	Confetti = { PINK, GOLD, rgb(120, 230, 255) },
	HaloColor = PINK,
	Magic = { rgb(110, 220, 255), rgb(190, 110, 255), rgb(255, 80, 200) },
	ApexFlash = 0.35, -- the visor is the flash
	Shakes = {
		{ T.LAUNCH, 1, 0.6 }, { 3.95, 0.8, 0.3 }, { 4.12, 0.8, 0.3 }, { 4.55, 1, 0.35 }, { 4.88, 1.1, 0.35 }, { 5.25, 1.4, 0.4 },
		{ 5.76, 1.2, 0.35 }, { 6.14, 1.3, 0.3 }, { T.APEX, 1.8, 0.7 }, { PUNCH, 1.6, 0.8 }, { TURN + 0.35, 0.7, 1.5 },
	},
	Sounds = {
		{ T.LAUNCH, "BeamFire", 0.9, 1.1 },
		{ T.LAUNCH + 0.05, "Explosion", 0.7, 0.9 },
		{ 3.95, "HeavyHit", 0.9, 0.7 },
		{ 4.12, "HeavyHit", 0.9, 0.78 },
		{ 4.42, "Smash", 0.6, 0.8 },
		{ 4.55, "HeavyHit", 0.9, 0.86 },
		{ 4.88, "Crash", 0.7, 0.8 },
		{ 5.25, "Boom", 1, 0.8 },
		{ 5.6, "Smash", 0.6, 1 },
		{ 5.76, "HeavyHit", 0.9, 1 },
		{ 6.14, "TrapSnap", 1, 0.7 },
		{ T.APEX, "MegaphoneBlast", 0.7, 0.8 },
		{ T.APEX, "RebirthBoom", 0.8, 1 },
		{ T.APEX + 0.7, "BeamCharge", 0.8, 1.2 },
		{ PUNCH, "RocketLaunch", 1, 1 },
		{ PUNCH + 0.05, "Explosion", 0.7, 1 },
		{ TURN, "Whoosh", 0.8, 0.6 },
		{ TURN + 0.35, "JumpLaunch", 0.9, 0.6 },
	},
}

----------------------------------------------------------------------
-- The robot. Each piece has its own space; the numbers in Pose say where that space sits in the robot.
----------------------------------------------------------------------
-- { piece, shape, size, place, colour, "light" = glows in the colour of the magic / material }
local function spec(): { any }
	local list = {}
	local function add(piece: string, shape: string, size: Vector3, cf: CFrame, color: Color3, how: any?)
		table.insert(list, { piece, shape, size, cf, color, how })
	end
	local v, at, turn = Vector3.new, CFrame.new, CFrame.Angles
	for _, side in { -1, 1 } do
		local tag = if side < 0 then "L" else "R"
		local foot, leg, arm, fore = "foot" .. tag, "leg" .. tag, "arm" .. tag, "fore" .. tag
		-- boots with a big toe cap
		add(foot, "Block", v(24, 6, 38), at(0, 3, -3), NAVY)
		add(foot, "Block", v(21, 9, 22), at(0, 9, 3), PINK)
		add(foot, "Block", v(21, 8, 13), at(0, 7, -15) * turn(math.rad(-24), 0, 0), IVORY)
		add(foot, "Block", v(25, 1.6, 34), at(0, 6.6, -3), PINK, "light")
		add(foot, "Cylinder", v(22, 9, 9), at(0, 15, 2), STEEL, METAL)
		-- lower legs, wide at the bottom, with knee guards
		add(leg, "Block", v(20, 14, 22), at(0, 7, 1), PINK)
		add(leg, "Block", v(16, 22, 18), at(0, 22, 0), IVORY)
		add(leg, "Block", v(7, 24, 3), at(0, 17, -11), NAVY)
		add(leg, "Block", v(3, 20, 1.6), at(0, 17, -12.6), PINK, "light")
		add(leg, "Block", v(18, 11, 9), at(0, 35, -8) * turn(math.rad(12), 0, 0), HOT)
		add(leg, "Block", v(8, 5, 3), at(0, 36, -13), GOLD, METAL)
		add(leg, "Cylinder", v(20, 12, 12), at(0, 34, 1), STEEL, METAL)
		add(leg, "Block", v(6, 20, 7), at(side * 11, 16, 5), NAVY)
		-- thighs belong to the hips
		add("hips", "Block", v(14, 26, 16), at(side * 18, -17, 0) * turn(0, 0, side * math.rad(8)), STEEL, METAL)
		add("hips", "Block", v(17, 16, 19), at(side * 17, -13, 0) * turn(0, 0, side * math.rad(8)), IVORY)
		add("hips", "Block", v(15, 15, 4), at(side * 15, -4, -12) * turn(math.rad(14), 0, side * math.rad(6)), PINK)
		add("hips", "Block", v(5, 16, 18), at(side * 27, -4, 0) * turn(0, 0, side * math.rad(16)), PINK)
		-- chest halves, vents, collar, back rockets
		add("torso", "Block", v(29, 28, 30), at(side * 14, 24, 0) * turn(0, side * math.rad(-9), 0), PINK)
		add("torso", "Block", v(22, 7, 6), at(side * 15, 32, -16) * turn(math.rad(-16), side * math.rad(-9), side * math.rad(9)), IVORY)
		for k = 0, 2 do
			add("torso", "Block", v(12, 1.8, 2.5), at(side * 18, 17 + k * 4, -16.4) * turn(0, side * math.rad(-9), 0), NAVY)
		end
		add("torso", "Block", v(9, 10, 26), at(side * 11, 42, 1) * turn(0, 0, side * math.rad(-24)), IVORY)
		add("torso", "Block", v(13, 26, 12), at(side * 13, 26, 20), NAVY)
		add("torso", "Cylinder", v(9, 11, 11), at(side * 13, 11, 21) * K.UPRIGHT, STEEL, METAL)
		-- shoulder armour like a big shield, upper arm
		add(arm, "Block", v(24, 22, 28), at(side * 7, 3, 0) * turn(0, 0, side * math.rad(-10)), PINK)
		add(arm, "Block", v(27, 5, 31), at(side * 8, 14, 0) * turn(0, 0, side * math.rad(-10)), IVORY)
		add(arm, "Block", v(25.5, 2.4, 29.5), at(side * 7, -3, 0) * turn(0, 0, side * math.rad(-10)), PINK, "light")
		add(arm, "Block", v(3, 13, 13), at(side * 20.5, 4, 0) * turn(0, 0, side * math.rad(-10)), GOLD, METAL)
		add(arm, "Block", v(12, 20, 13), at(side * 2, -16, 0), STEEL, METAL)
		add(arm, "Ball", v(15, 15, 15), at(side * 2, -27, 0), NAVY)
		-- forearm and fist: this is the rocket punch
		add(fore, "Block", v(19, 25, 20), at(0, -15, 0), IVORY)
		add(fore, "Block", v(22, 9, 23), at(0, -24, 0), PINK)
		add(fore, "Block", v(20.5, 2, 21.5), at(0, -17, 0), PINK, "light")
		add(fore, "Block", v(6, 22, 6), at(side * 11, -13, 0), HOT)
		add(fore, "Cylinder", v(6, 15, 15), at(0, -30, 0) * K.UPRIGHT, STEEL, METAL)
		add(fore, "Block", v(18, 15, 18), at(0, -39, 0), NAVY)
		for f = 0, 3 do -- knuckles
			add(fore, "Block", v(4.1, 7, 8), at(-6.9 + f * 4.6, -44, -7), IVORY)
			add(fore, "Block", v(4.1, 6, 11), at(-6.9 + f * 4.6, -46, 2), STEEL, METAL)
		end
		add(fore, "Block", v(6, 7, 13), at(-side * 10, -38, -5) * turn(math.rad(20), 0, 0), IVORY)
		-- head: ear pods with antennas
		add("head", "Cylinder", v(5, 12, 12), at(side * 11, 9, 1), PINK)
		add("head", "Cylinder", v(6, 6, 6), at(side * 11.5, 9, 1), PINK, "light")
		add("head", "Block", v(2.4, 18, 4), at(side * 13, 20, 3) * turn(math.rad(14), 0, side * math.rad(-14)), GOLD, METAL)
		add("head", "Block", v(3, 5, 4), at(side * 6.4, 2.5, -10) * turn(0, side * math.rad(-20), 0), IVORY)
	end
	add("hips", "Block", v(38, 12, 20), at(0, 3, 0), NAVY)
	add("hips", "Block", v(13, 17, 8), at(0, -2, -11) * turn(math.rad(8), 0, 0), GOLD, METAL)
	add("hips", "Block", v(7, 7, 2), at(0, 2, -15.6) * turn(math.rad(8), 0, math.rad(45)), PINK, "light")
	add("torso", "Block", v(26, 12, 18), at(0, 4, 0), STEEL, METAL)
	add("torso", "Block", v(30, 4, 20), at(0, 7, 0), NAVY)
	add("torso", "Cylinder", v(5, 19, 19), at(0, 22, -16) * turn(0, math.rad(90), 0), GOLD, METAL)
	add("torso", "Block", v(12, 14, 14), at(0, 42, 1), NAVY)
	add("head", "Block", v(18, 17, 19), at(0, 8, 0), IVORY)
	add("head", "Block", v(19.5, 7, 20), at(0, 14, 0.4), PINK)
	add("head", "Block", v(17, 5, 3), at(0, 8.4, -9.4), NAVY)
	add("head", "Block", v(9, 4, 5), at(0, 0.6, -8.4), HOT)
	for i = -1, 1 do -- crown
		add("head", "Block", v(3.4, if i == 0 then 15 else 9, 3), at(i * 5, if i == 0 then 22 else 19, -8) * turn(math.rad(-12), 0, i * math.rad(-20)), GOLD, METAL)
	end
	return list
end

-- how far piece p is on its way in: 0 far away, 1 locked
local function inward(p: any, t: number): number
	return span(t, p.At - 0.62, p.At)
end

-- where every piece is (robot space) at time t
local function pose(t: number): { [string]: CFrame }
	local hero = outBack(span(t, T.APEX + 0.12, T.APEX + 0.6)) -- the power pose
	local load = smooth(span(t, PUNCH - 0.5, PUNCH)) * (1 - span(t, PUNCH, PUNCH + 0.12)) -- pulls the arm back before the shot
	local recoil = span(t, PUNCH, PUNCH + 0.1) * (1 - smooth(span(t, PUNCH + 0.1, PUNCH + 0.8)))
	local breathe = math.sin(t * 5) * 0.5
	local dip = -5 * load - 6 * recoil
	local twist = CFrame.Angles(0, math.rad(10) * hero, 0)
	local at = CFrame.new
	local out: { [string]: CFrame } = {
		footL = at(-25, 0, 0) * CFrame.Angles(0, math.rad(10), 0),
		footR = at(25, 0, 0) * CFrame.Angles(0, math.rad(-10), 0),
		legL = at(-24.5, 15, 0) * CFrame.Angles(0, math.rad(8), math.rad(-7)),
		legR = at(24.5, 15, 0) * CFrame.Angles(0, math.rad(-8), math.rad(7)),
		hips = at(0, 74 + dip * 0.5, 0),
	}
	local torso = at(0, 80 + dip + breathe * hero, 0) * twist
	out.torso = torso
	out.head = torso * at(0, 47, -1) * CFrame.Angles(math.rad(8) * load, math.rad(-10) * hero, 0)
	-- arm: swing sideways (0 hangs down, 170 points at the sky), elbow bends forward
	local function arm(side: number, swing: number, bend: number, lean: number): (CFrame, CFrame)
		local shoulder = torso * at(side * 33, 33, 0) * CFrame.Angles(lean, 0, side * swing)
		return shoulder, shoulder * at(side * 2, -27, 0) * CFrame.Angles(bend, 0, 0)
	end
	out.armL, out.foreL = arm(-1, math.rad(lerp(14, 42, hero)), math.rad(lerp(10, 105, hero)), 0)
	out.armR, out.foreR = arm(1, math.rad(lerp(14, 168, hero)), 0, math.rad(-10) * load)
	-- still on the way in
	for _, p in PIECES do
		local u = inward(p, t)
		if u < 1 then
			local e = 1 - u ^ 1.7
			local spin = CFrame.Angles(e * 5, e * 3, e * 2)
			for _, name in { p.Name, if p.Name == "armL" then "foreL" elseif p.Name == "armR" then "foreR" else p.Name } do
				if name ~= p.Name then -- the forearm rides along with its arm
					out[name] = out[p.Name] * at((if name == "foreL" then -1 else 1) * 2, -27, 0)
				else
					out[name] = CFrame.new(p.From * e) * out[name] * spin
				end
			end
		else
			local k = t - p.At -- short bounce after the hit
			local jolt = math.exp(-k * 9) * math.sin(k * 42) * 2.2
			out[p.Name] = out[p.Name] * at(0, jolt, 0)
		end
	end
	return out
end

-- the flying fist: centre and orientation
local RAISED = ROOT * pose(PUNCH - 0.001).foreR
local FROM = (RAISED * CFrame.new(0, -26, 0)).Position
local function fist(t: number): CFrame
	local rise, fall = span(t, PUNCH, TURN + 0.1), span(t, TURN + 0.1, T.IMPACT)
	local y = lerp(lerp(FROM.Y, TOP, outCubic(rise)), 12, fall ^ 2)
	local side = 1 - smooth(span(t, PUNCH + 0.1, TURN + 0.35))
	local pos = Vector3.new(FROM.X * side, y, FROM.Z * side)
	local over = smooth(span(t, TURN - 0.4, TURN + 0.35))
	local roll = (t - PUNCH) * 3 + fall * fall * 14
	return CFrame.new(pos) * RAISED.Rotation:Lerp(CFrame.new(), over) * CFrame.Angles(0, roll * (if t < PUNCH then 0 else 1), 0)
end

----------------------------------------------------------------------
function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Bot = {}, Sparks = {}, Trail = {}, Wings = {}, Hoops = {}, Lines = {}, Says = {}, Boost = {} }
	for i, d in spec() do
		s.Bot[i] = { Part = K.newPart(folder, "Bot", d[2], d[5], if d[6] == "light" then Enum.Material.Neon else d[6] or Enum.Material.SmoothPlastic), Piece = d[1], Rel = d[4], Size = d[3], Light = d[6] == "light" }
		s.Bot[i].Part.Size = d[3]
	end
	s.Visor = K.newPart(folder, "Visor", "Block", PINK)
	s.VisorGlow = K.newCard(folder, "ray", 2)
	s.VisorGlow2 = K.newCard(folder, "ray", 2)
	s.Core = K.newPart(folder, "Core", "Ball", PINK)
	s.CoreGlow = K.newCard(folder, "glow", 2)
	s.CoreTrail = K.newCard(folder, "ray", 2)
	-- landing pad under the robot
	local pad = CFrame.new(0, -14, 86)
	K.solid(folder, "Pad", "Cylinder", Vector3.new(6, 132, 132), pad * CFrame.new(0, -3.4, 0) * K.UPRIGHT, NAVY)
	K.solid(folder, "Pad", "Cylinder", Vector3.new(14, 104, 104), pad * CFrame.new(0, -12, 0) * K.UPRIGHT, rgb(66, 60, 112))
	K.solid(folder, "Pad", "Cylinder", Vector3.new(16, 60, 60), pad * CFrame.new(0, -26, 0) * K.UPRIGHT, rgb(48, 42, 90))
	s.PadLights = {}
	for i = 1, 16 do
		local a = i / 16 * math.pi * 2
		s.PadLights[i] = K.solid(folder, "PadLight", "Block", Vector3.new(16, 1.4, 3), pad * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 58), PINK, Enum.Material.Neon)
	end
	-- the island with the crate
	K.solid(folder, "Grass", "Cylinder", Vector3.new(3, 46, 46), CFrame.new(0, -2.6, 0) * K.UPRIGHT, rgb(52, 150, 104))
	for i, d in { { 42, 7 }, { 32, 9 }, { 19, 10 }, { 8, 9 } } do
		K.solid(folder, "Rock", "Cylinder", Vector3.new(d[2], d[1], d[1]), CFrame.new(0, ({ -7, -15, -24, -33 })[i], 0) * K.UPRIGHT, rgb(132 - i * 12, 84 - i * 8, 120 - i * 8))
	end
	-- floating rocks far and near, so the camera trip has depth
	for i = 1, 22 do
		local a = i * 2.399
		local r = 190 + hash(i, 1) * 260
		local size = 16 + hash(i, 2) * 34
		local cf = CFrame.new(math.cos(a) * r, -10 + hash(i, 3) * 190, 86 + math.sin(a) * r) * CFrame.Angles(hash(i, 4) * 0.4, hash(i, 5) * 6, hash(i, 6) * 0.4)
		K.solid(folder, "FarRock", "Block", Vector3.new(size, size * 0.55, size * 0.9), cf, rgb(62, 66, 128))
		K.solid(folder, "FarRock", "Block", Vector3.new(size * 0.6, size * 0.5, size * 0.55), cf * CFrame.new(0, -size * 0.45, 0), rgb(44, 46, 100))
		K.solid(folder, "FarTop", "Block", Vector3.new(size * 1.04, size * 0.12, size * 0.94), cf * CFrame.new(0, size * 0.3, 0), rgb(104, 196, 190))
	end
	for i in PIECES do
		s.Trail[i] = { K.newCard(folder, "ray", 2), K.newCard(folder, "ray", 2) }
	end
	for i = 1, 44 do
		s.Sparks[i] = K.newPart(folder, "Spark", "Block", GOLD)
	end
	s.HitGlow = K.newCard(folder, "glow", 2)
	s.HitRing = {}
	for i = 1, 20 do
		s.HitRing[i] = K.newPart(folder, "HitRing", "Block", K.WHITE)
	end
	for i, p in PIECES do
		if p.Say then
			s.Says[i] = K.newText(folder, p.Say, if i % 2 == 0 then rgb(255, 230, 90) else rgb(130, 235, 255), NAVY)
		end
	end
	-- wings: five blades on each side, each with a soft light behind
	for i = 1, 10 do
		s.Wings[i] = { Blade = K.newPart(folder, "Wing", "Block", PINK), Edge = K.newPart(folder, "WingEdge", "Block", K.WHITE), Soft = K.newCard(folder, "ray", 2) }
	end
	s.Burst = {}
	for i = 1, 16 do
		s.Burst[i] = K.newCard(folder, "ray", 2)
	end
	-- fire of the rocket fist, hoops it breaks through, lines of wind
	for i = 1, 4 do
		s.Boost[i] = K.newPart(folder, "Fire", "Ellipsoid", if i == 1 then K.WHITE else rgb(255, 150, 60))
	end
	s.FireSoft = K.newCard(folder, "ray", 2)
	s.FistGlow = K.newCard(folder, "glow", 2)
	for i = 1, 4 do
		s.Hoops[i] = {}
		for k = 1, 16 do
			s.Hoops[i][k] = K.newPart(folder, "Hoop", "Block", K.WHITE)
		end
	end
	for i = 1, 34 do
		s.Lines[i] = K.newPart(folder, "Wind", "Block", if i % 3 == 0 then GOLD else K.WHITE)
	end
	s.Shout = { K.newText(folder, "ROCKET", rgb(255, 230, 90), NAVY), K.newText(folder, "PUNCH!", rgb(255, 110, 200), NAVY) }
	s.Target = {}
	for i = 1, 24 do
		s.Target[i] = K.newPart(folder, "Target", "Block", PINK)
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local lit = t >= T.APEX
	local place = pose(math.min(t, T.IMPACT))
	local magic = view.Magic
	local gone = {}
	for _, p in PIECES do
		if t < T.LAUNCH or inward(p, t) <= 0 then
			gone[p.Name] = true
		end
	end
	gone.foreL, gone.foreR = gone.armL, gone.armR
	local punch = t >= PUNCH
	local fly = fist(t)

	-- robot. Its lights are weak until the head is on, then everything burns in the rarity colour
	local root = if landed then WATCH else ROOT
	local dim = magic:Lerp(NAVY, if lit then 0 else 0.45)
	for _, b in s.Bot do
		if gone[b.Piece] then
			K.hide(b.Part)
		else
			local cf = if b.Piece == "foreR" and punch and not landed then fly * CFrame.new(0, 26, 0) else root * place[b.Piece]
			K.put(b.Part, cf * b.Rel, nil, if b.Light then dim else nil)
		end
	end
	local on = (flying or landed) and not gone.head
	local head = root * place.head
	local wake = outBack(span(t, T.APEX - 0.02, T.APEX + 0.2))
	K.put(s.Visor, head * CFrame.new(0, 8.4, -11), Vector3.new(lerp(3, 15, wake), lerp(0.6, 3.4, wake), 1.6), if lit then magic:Lerp(K.WHITE, 0.35) else rgb(90, 60, 120), if on then 1 else 0)
	-- the look: a sharp flash to both sides
	local flash = if lit and flying then math.max(0.25, 1 - span(t, T.APEX + 0.2, T.APEX + 1)) else 0
	local eye = (head * CFrame.new(0, 8.4, -13)).Position
	K.softLine(s.VisorGlow, view.Cam, eye, eye + Vector3.new(95 * wake, 8, 0), 12, magic, flash)
	K.softLine(s.VisorGlow2, view.Cam, eye, eye + Vector3.new(-95 * wake, -8, 0), 12, magic, flash)

	-- the core: out of the crate, up in a curve, waits for the parts and ends up in the chest
	local home = (ROOT * place.torso * CFrame.new(0, 22, -19)).Position
	local wait = Vector3.new(0, 20 + 60 * smooth(span(t, 4.1, 5.2)), 86)
	local c1 = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.55))
	local core = Vector3.new(0, 3, 0):Lerp(wait, c1) + Vector3.new(0, math.sin(c1 * math.pi) * 26, 0)
	core = core:Lerp(home, smooth(span(t, 5, 5.25)))
	local coreSize = lerp(lerp(3, 12, c1), 13, span(t, 5, 5.25)) * (1 + 0.08 * math.sin(t * 30))
	K.put(s.Core, CFrame.new(core), Vector3.new(coreSize, coreSize, coreSize), magic:Lerp(K.WHITE, 0.4), if flying then 1 else 0)
	K.glow(s.CoreGlow, view.Cam, core, coreSize * 4.5, coreSize * 4.5, magic, if flying then 0.7 else 0)
	K.softLine(s.CoreTrail, view.Cam, core, Vector3.new(0, 3, 0):Lerp(core, smooth(span(t, T.LAUNCH + 0.15, T.LAUNCH + 0.9))), 14, magic, if flying and t < T.LAUNCH + 0.9 then 0.9 else 0)
	for i, p in s.PadLights do
		p.Color = if (i + math.floor(t * 12)) % 4 == 0 then magic:Lerp(K.WHITE, 0.4) else magic:Lerp(NAVY, 0.35)
		p.Transparency = if view.Reveal >= 0 then 1 else 0
	end

	-- rocket trails of the pieces, sparks and a ring at the newest joint
	local last, lastIndex = nil, 1
	for i, p in PIECES do
		local u = inward(p, t)
		local now = (ROOT * place[p.Name]).Position
		local back = p.From.Unit
		local a = if flying and u > 0 and u < 1 then 0.95 else 0
		for k, card in s.Trail[i] do
			local off = Vector3.new(0, if k == 1 then 6 else -6, 0)
			K.softLine(card, view.Cam, now + off + back * 8, now + off + back * (60 + 150 * (1 - u)), 16, if k == 1 then rgb(255, 190, 90) else magic, a)
		end
		if t >= p.At then
			last, lastIndex = p, i
		end
	end
	local age = if last then t - last.At else 9
	local hit = if last then (ROOT * CFrame.new(last.Hit)).Position else Vector3.new()
	local sparks = flying and age < 0.6
	for i, p in s.Sparks do
		local a, h = hash(i, 11 + lastIndex) * math.pi * 2, hash(i, 12) * 1.6 - 0.5
		local v = 50 + hash(i, 13) * 70
		local e = outCubic(math.min(1, age / 0.6))
		local dir = Vector3.new(math.cos(a), h, math.sin(a)).Unit
		local pos = hit + dir * (14 + v * e * 0.7) - Vector3.new(0, 60 * age * age, 0)
		local size = (0.7 + hash(i, 14) * 1.1) * (1 - age / 0.62)
		K.put(p, CFrame.lookAt(pos, pos + dir + Vector3.new(0.001, 0, 0)), Vector3.new(size, size, size * 5), if i % 3 == 0 then K.WHITE else GOLD, if sparks and size > 0.05 then 1 else 0)
	end
	K.glow(s.HitGlow, view.Cam, hit, 64 - 60 * age, 64 - 60 * age, rgb(255, 214, 140), if flying and age < 0.22 then 1 - age / 0.22 else 0)
	for i, p in s.HitRing do
		local a = i / #s.HitRing * math.pi * 2
		local r = 20 + 70 * outCubic(math.min(1, age / 0.45))
		K.put(p, CFrame.new(hit) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r), Vector3.new(r * 0.33, 1.6 * (1 - age / 0.46), 2.4), magic:Lerp(K.WHITE, 0.5), if flying and age < 0.45 then 0.9 * (1 - age / 0.45) else 0)
	end
	for i, text in s.Says do
		local p = PIECES[i]
		local u = t - p.At
		local at = (ROOT * CFrame.new(p.Hit)).Position
		at = at:Lerp(view.Eye, 0.42) - Vector3.new(0, 3, 0)
		local k = outBack(span(u, 0, 0.14)) * (1 + 0.2 * u)
		K.placeText(text, CFrame.lookAt(at, view.Eye) * CFrame.new(if i % 4 < 2 then 11 else -11, 0, 0) * CFrame.Angles(0, 0, math.rad(if i % 4 < 2 then 12 else -12)), 22 * k, 7 * k, if flying and u >= 0 then 1 - span(u, 0.38, 0.55) else 0)
	end

	-- wings and a burst behind the robot
	local open = outBack(span(t, T.APEX + 0.25, T.APEX + 0.7))
	local flap = math.sin(t * 6) * 0.05
	for i, w in s.Wings do
		local side = if i % 2 == 0 then 1 else -1
		local k = math.ceil(i / 2) -- 1 top .. 5 bottom
		local a = math.rad(62 - (k - 1) * 27) * open + flap * k
		local len = (118 - k * 11) * open
		local cf = ROOT * place.torso * CFrame.new(side * 12, 30, 27 + k) * CFrame.Angles(0, side * math.rad(-14), side * a)
		local show = if lit and flying then 1 else 0
		K.put(w.Blade, cf * CFrame.new(side * (len / 2 + 8), 0, 0), Vector3.new(math.max(len, 0.1), 11 - k * 0.8, 2), magic:Lerp(NAVY, 0.12), show)
		K.put(w.Edge, cf * CFrame.new(side * (len / 2 + 11), 5.4 - k * 0.4, -0.6), Vector3.new(math.max(len, 0.1), 1.8, 2.4), magic:Lerp(K.WHITE, 0.65), show)
		K.softLine(w.Soft, view.Cam, (cf * CFrame.new(side * 6, 0, 4)).Position, (cf * CFrame.new(side * (len * 1.5 + 9), 0, 4)).Position, 46, magic, show * 0.6)
	end
	-- later the same burst turns behind the flying fist
	local fan = span(t, PUNCH + 0.3, PUNCH + 0.6) * (1 - span(t, TURN + 0.3, TURN + 0.65))
	local behind = K.Origin * CFrame.new(0, 84, 170)
	if t > PUNCH + 0.3 then
		local away = (fly.Position - view.Eye).Unit
		behind = K.Origin * CFrame.lookAt(fly.Position + away * 90, view.Eye)
	end
	for i, c in s.Burst do
		local len = (300 + (i % 2) * 120) * outCubic(span(t, T.APEX, T.APEX + 0.45))
		K.placeCard(c, behind * CFrame.Angles(0, 0, i / #s.Burst * math.pi * 2 + t * 0.35) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 110 else 60, len, if i % 2 == 0 then magic else magic:Lerp(K.WHITE, 0.4), if lit and flying then 0.75 * (if t > PUNCH + 0.3 then fan else 1 - span(t, PUNCH, PUNCH + 0.3)) else 0)
	end

	-- rocket fist: glow while it loads, fire behind it in flight
	local center = if punch then fly else ROOT * place.foreR * CFrame.new(0, -26, 0)
	local loading = smooth(span(t, PUNCH - 0.75, PUNCH))
	K.glow(s.FistGlow, view.Cam, center.Position + (view.Eye - center.Position).Unit * -16, 70 + 50 * loading, 70 + 50 * loading, magic, if flying and loading > 0 then 0.5 * loading * (1 - span(t, PUNCH + 0.3, TURN)) else 0)
	local tail = (center * CFrame.new(0, 27, 0)).Position
	local back = center.UpVector
	local thrust = if punch and flying then 1 - 0.75 * smooth(span(t, TURN - 0.4, TURN)) * (1 - smooth(span(t, TURN + 0.25, TURN + 0.5))) else 0
	for i, p in s.Boost do
		local w = (15 - i * 2.4) * thrust * (1 + 0.12 * math.sin(t * 60 + i * 2))
		local len = (18 + i * 13) * thrust * (1 + 0.15 * math.sin(t * 47 + i))
		K.put(p, CFrame.new(tail + back * len * 0.42) * center.Rotation, Vector3.new(w, math.max(len, 0.1), w), if i == 1 then rgb(255, 240, 200) elseif i == 2 then rgb(255, 190, 70) else magic, if thrust > 0.05 then (if i == 1 then 1 else 0.6) else 0)
	end
	K.softLine(s.FireSoft, view.Cam, tail, tail + back * (40 + 50 * thrust), 26, magic, thrust * 0.6)

	-- the name of the move, behind the fist
	local shout = span(t, PUNCH + 0.38, PUNCH + 0.55)
	for i, text in s.Shout do
		local at = fly.Position + (fly.Position - view.Eye).Unit * 30
		local k = lerp(2, 1, outBack(shout)) * (if view.Aspect < 1 then 0.62 else 1)
		K.placeText(text, CFrame.lookAt(at, view.Eye) * CFrame.Angles(0, 0, math.rad(8)) * CFrame.new(0, (if i == 1 then 34 else -36) * (if view.Aspect < 1 then 0.8 else 1), 0), 92 * k, 26 * k, if flying and shout > 0 then math.min(1, shout * 3) * (1 - span(t, TURN + 0.1, TURN + 0.3)) else 0)
	end

	-- hoops of energy on the way down: each one bursts open when the fist goes through
	local fistY = fly.Position.Y
	for i, hoop in s.Hoops do
		local y = ({ 330, 236, 146, 66 })[i]
		local born = outBack(span(t, TURN - 0.25 + i * 0.09, TURN + 0.1 + i * 0.09))
		local passed = outCubic(span(y - fistY, -8, 110))
		local r = 32 * born + 46 * passed
		for k, p in hoop do
			local a = k / #hoop * math.pi * 2 + t * (if i % 2 == 0 then 2 else -2)
			K.put(p, CFrame.new(0, y, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r), Vector3.new(r * (0.38 - 0.14 * (k % 2)), 3.4, 3.4), if i % 2 == 0 then magic else magic:Lerp(K.WHITE, 0.35), if punch and flying and born > 0.05 then 0.95 * (1 - passed) else 0)
		end
	end
	local dive = span(t, TURN + 0.3, TURN + 0.6) * (if flying then 1 else 0)
	for i, p in s.Lines do
		local a, r = hash(i, 31) * math.pi * 2, 18 + hash(i, 32) * 20 + (i % 2) * 58 -- the camera flies at 52
		local y = view.Eye.Y + 30 - (hash(i, 33) * 190 - t * 420) % 190
		K.put(p, CFrame.new(math.cos(a) * r, y, math.sin(a) * r), Vector3.new(0.5, 26 + hash(i, 34) * 30, 0.5), nil, dive * 0.6)
	end
	-- crosshair around the crate
	for i, p in s.Target do
		local inner = i > 16
		local a = i / (if inner then 8 else 16) * math.pi * 2 + (if inner then -t * 3 else t * 1.5)
		local r = (if inner then 9 else 17) * (1 + 0.1 * math.sin(t * 16))
		K.put(p, CFrame.new(0, 0.2, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, r), if inner then Vector3.new(1.6, 0.8, 7) else Vector3.new(4.6, 0.8, 1.8), magic, if t >= PUNCH and flying then 1 else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local start = Vector3.new(0, 1.6, -13)
	local narrow = if aspect < 1 then 1.35 else 1
	-- once around the robot while it grows, from the boots up to the head
	local turn = smooth(span(t, T.LAUNCH + 0.15, T.APEX - 0.1)) * math.pi * 2
	local climb = smooth(span(t, 4.1, 6.2))
	local r = lerp(lerp(99, 78, smooth(span(t, T.LAUNCH, 4.2))), 104, smooth(span(t, 4.7, 5.8))) * lerp(1, narrow, span(t, 3.8, 5))
	r = lerp(r, 62 * lerp(1, narrow, 0.5), smooth(span(t, T.APEX - 0.55, T.APEX))) -- close to the face when the visor lights up
	r = lerp(r, 158 * narrow, smooth(span(t, T.APEX + 0.12, T.APEX + 0.7)))
	local y = lerp(lerp(1.6, 4, smooth(span(t, T.LAUNCH, 3.9))), 112, climb)
	y = lerp(y, 44, smooth(span(t, T.APEX + 0.1, T.APEX + 0.7)))
	r -= 10 * smooth(span(t, T.APEX + 0.7, PUNCH))
	local pos = Vector3.new(math.sin(turn) * r, y, 86 - math.cos(turn) * r)
	local lookY = lerp(lerp(5.4, 12, smooth(span(t, T.LAUNCH, 4))), 108, smooth(span(t, 4.15, 6.1)))
	lookY = lerp(lookY, 116, smooth(span(t, T.APEX - 0.4, T.APEX)))
	lookY = lerp(lookY, 88, smooth(span(t, T.APEX + 0.12, T.APEX + 0.7)))
	local look = Vector3.new(0, lookY, 86 * smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7)))
	pos = start:Lerp(pos, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.4)))
	local fov = lerp(46, 74, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	-- with the fist: first below it, then over the top, then right behind it on the way down
	local f = fist(t).Position
	local over = smooth(span(t, TURN - 0.35, TURN + 0.45))
	local ride = f + Vector3.new(0, -30, -52):Lerp(Vector3.new(16, 34, -50), over) * lerp(1, 1.15, narrow - 1)
	local join = smooth(span(t, PUNCH - 0.05, TURN + 0.05))
	pos = pos:Lerp(ride, join)
	look = look:Lerp(f + Vector3.new(0, -26 * smooth(span(t, TURN, TURN + 0.6)), 0), smooth(span(t, PUNCH - 0.1, PUNCH + 0.45)))
	fov = lerp(fov, 84, smooth(span(t, TURN + 0.2, T.IMPACT)))
	local roll = math.sin(span(t, T.LAUNCH, T.APEX) * math.pi * 2) * -0.16 + math.sin(span(t, PUNCH, T.IMPACT) * math.pi * 2) * 0.22
	return pos, look, fov, roll
end

return Theme
