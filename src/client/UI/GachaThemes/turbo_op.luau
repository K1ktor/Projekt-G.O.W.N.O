--!nonstrict
-- TURBO OP Crate, "Orbital strike": 3, 2, 1 and a rocket lifts off out of the crate. It drops its boosters, leaves the
-- little planet behind and brings its energy core to a colossal cannon in orbit. Satellites lock in, the cannon turns
-- and charges up in the rarity colour, everything says OP. Then it fires, and the camera dives beside the laser down
-- to the crate while the planet cracks.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local v3, cfn, rot = Vector3.new, CFrame.new, CFrame.Angles
local METAL, NEON, SMOOTH = Enum.Material.Metal, Enum.Material.Neon, Enum.Material.SmoothPlastic
local RED, PINK, GOLD, WHITE, DARK, STEEL, BLUE = rgb(235, 26, 66), rgb(255, 70, 140), rgb(255, 196, 60), rgb(206, 202, 220), rgb(34, 28, 48), rgb(98, 94, 122), rgb(70, 190, 255)

local R = 1000 -- radius of the planet
local CENTER = v3(0, -R - 7, 0)
local ORBIT = 540 -- height of the cannon
local DOCK = 6.12 -- the core arrives in the cannon
local DROP1, DROP2 = 4.72, 5.36 -- boosters fall off, first stage falls off
local FIRE = T.RAYS
local MUZZLE = ORBIT - 176

local Theme = {
	Floor = false,
	Crate = false,
	Use = { Stars = true, Nebula = true, Mist = false }, -- the planet is what lies below
	SkyWall = { rgb(8, 6, 26), rgb(14, 8, 40), rgb(64, 16, 72), rgb(178, 34, 86), rgb(66, 16, 58), rgb(12, 7, 28) },
	SkyRoof = { rgb(4, 4, 16), rgb(6, 5, 20), rgb(8, 6, 26) },
	Nebula = { rgb(255, 50, 110), rgb(150, 40, 200), rgb(255, 110, 60), rgb(80, 60, 220) },
	Ambient = rgb(146, 134, 160),
	Disc = rgb(44, 8, 40),
	DiscGlow = rgb(255, 40, 100),
	Back = { rgb(110, 16, 60), rgb(230, 50, 90) },
	Confetti = { RED, GOLD, WHITE, PINK },
	HaloColor = RED,
	Magic = { rgb(255, 210, 80), rgb(255, 120, 60), rgb(255, 60, 110) },
	ApexFlash = 0.6,
	Shakes = { { T.LAUNCH, 1.6, 1.4 }, { DROP1, 0.9, 0.4 }, { DROP2, 0.9, 0.4 }, { DOCK, 1.4, 0.4 }, { T.APEX, 2, 0.6 }, { FIRE, 2.4, 1.2 }, { 8.75, 1.4, 1.2 } },
	Sounds = {
		{ T.LAUNCH, "RocketLaunch", 1, 0.9 },
		{ T.LAUNCH, "Explosion", 0.9, 0.7 },
		{ T.LAUNCH + 0.5, "Whoosh", 0.7, 0.7 },
		{ DROP1, "TrapSnap", 0.9, 0.8 },
		{ DROP1 + 0.03, "Boom", 0.6, 1.2 },
		{ DROP2, "Explosion", 0.7, 1.1 },
		{ DROP2 + 0.05, "NitroBoost", 0.8, 1.2 },
		{ 5.5, "Lock", 0.7, 0.8 },
		{ 5.7, "Lock", 0.7, 0.95 },
		{ 5.9, "Lock", 0.7, 1.1 },
		{ DOCK, "HeavyHit", 1, 0.6 },
		{ DOCK + 0.05, "BeamCharge", 1, 1.1 },
		{ T.APEX, "RebirthBoom", 1, 0.8 },
		{ T.APEX + 0.05, "MegaphoneBlast", 0.8, 0.7 },
		{ T.APEX + 0.7, "Alarm", 0.4, 1.3 },
		{ FIRE, "BeamFire", 1, 0.7 },
		{ FIRE + 0.02, "MegaphoneBlast", 1, 0.55 },
		{ FIRE + 0.45, "Explosion", 1, 0.55 },
		{ FIRE + 0.9, "IceCrack", 0.9, 0.6 },
		{ FIRE + 1.3, "IceCrack", 0.9, 0.75 },
	},
}

-- a place on the planet: angle away from the crate, direction, height above the ground
local function onPlanet(away: number, around: number, high: number): CFrame
	return cfn(CENTER) * rot(0, around, 0) * rot(away, 0, 0) * cfn(0, R + high, 0)
end

----------------------------------------------------------------------
-- Rocket, nose up, y = 0 is the bottom of the first stage. Groups: one (first stage), two (second stage), b1..b4 boosters
----------------------------------------------------------------------
local UP = K.UPRIGHT
local ROCKET: { any } = {
	{ "one", "Cylinder", v3(24, 11, 11), cfn(0, 13, 0) * UP, WHITE },
	{ "one", "Cylinder", v3(4, 11.3, 11.3), cfn(0, 8, 0) * UP, RED },
	{ "one", "Cylinder", v3(1.5, 11.4, 11.4), cfn(0, 21, 0) * UP, GOLD, METAL },
	{ "one", "Cylinder", v3(3.4, 8.4, 8.4), cfn(0, -0.4, 0) * UP, DARK, METAL },
	{ "two", "Cylinder", v3(3, 9.4, 9.4), cfn(0, 26.4, 0) * UP, DARK, METAL },
	{ "two", "Cylinder", v3(12, 9, 9), cfn(0, 33, 0) * UP, RED },
	{ "two", "Cylinder", v3(1.6, 9.4, 9.4), cfn(0, 37, 0) * UP, GOLD, METAL },
	{ "two", "Ellipsoid", v3(9, 22, 9), cfn(0, 39, 0), WHITE },
	{ "two", "Ball", v3(3, 3, 3), cfn(0, 49.6, 0), RED, NEON },
}
for i = 1, 4 do
	local turn = rot(0, math.rad(i * 90 + 45), 0)
	for _, p in {
		{ "b" .. i, "Cylinder", v3(17, 6, 6), turn * cfn(0, 8.5, -8.6) * UP, RED },
		{ "b" .. i, "Ellipsoid", v3(6, 10, 6), turn * cfn(0, 17, -8.6), WHITE },
		{ "b" .. i, "Cylinder", v3(2, 6.3, 6.3), turn * cfn(0, 4, -8.6) * UP, GOLD, METAL },
		{ "b" .. i, "Cylinder", v3(2.4, 4.4, 4.4), turn * cfn(0, -1, -8.6) * UP, DARK, METAL },
		{ "b" .. i, "Block", v3(0.9, 9, 6), turn * cfn(0, 3.4, -13.4) * rot(math.rad(-24), 0, 0), WHITE },
	} do
		table.insert(ROCKET, p)
	end
end

----------------------------------------------------------------------
-- Cannon, the muzzle points down (-Y), y = 0 is the middle of the core. "light" parts glow in the colour of the magic
----------------------------------------------------------------------
local CANNON: { any } = {
	{ "Cylinder", v3(34, 74, 74), cfn(0, 52, 0) * UP, DARK },
	{ "Cylinder", v3(12, 88, 88), cfn(0, 48, 0) * UP, RED },
	{ "Cylinder", v3(22, 54, 54), cfn(0, 78, 0) * UP, STEEL, METAL },
	{ "Cylinder", v3(6, 62, 62), cfn(0, 72, 0) * UP, RED, "light" },
	{ "Cylinder", v3(16, 24, 24), cfn(0, 95, 0) * UP, DARK },
	{ "Cylinder", v3(16, 70, 70), cfn(0, -36, 0) * UP, DARK },
	{ "Cylinder", v3(7, 80, 80), cfn(0, -36, 0) * UP, GOLD, METAL },
	{ "Cylinder", v3(110, 40, 40), cfn(0, -98, 0) * UP, STEEL, METAL },
	{ "Cylinder", v3(14, 58, 58), cfn(0, -160, 0) * UP, DARK },
	{ "Cylinder", v3(5, 64, 64), cfn(0, -160, 0) * UP, RED },
	{ "Cylinder", v3(2, 44, 44), cfn(0, -167.4, 0) * UP, RED, "light" },
}
for i = 0, 3 do -- charge rings along the barrel, they light up one after another
	table.insert(CANNON, { "Cylinder", v3(5, 58 - i * 3, 58 - i * 3), cfn(0, -58 - i * 25, 0) * UP, RED, "charge", i })
end
for i = 1, 4 do
	local turn = rot(0, math.rad(i * 90 + 45), 0)
	for _, p in {
		{ "Block", v3(9, 60, 9), turn * cfn(0, 4, -36), STEEL, METAL }, -- cage around the core
		{ "Block", v3(12, 120, 14), turn * cfn(0, -104, -36) * rot(math.rad(3), 0, 0), RED }, -- long side armour
		{ "Block", v3(5, 106, 3), turn * cfn(0, -104, -44) * rot(math.rad(3), 0, 0), RED, "light" },
		{ "Block", v3(14, 20, 20), turn * cfn(0, -168, -37), DARK }, -- claws at the muzzle
		{ "Block", v3(6, 30, 40), turn * cfn(0, 66, -56) * rot(math.rad(-20), 0, 0), RED }, -- fins at the back
		{ "Block", v3(7, 5, 34), turn * cfn(0, 82, -60) * rot(math.rad(-20), 0, 0), GOLD, METAL },
	} do
		table.insert(CANNON, p)
	end
end
local SATS, SAT_R = 8, 158

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Rocket = {}, Cannon = {}, Sats = {}, Smoke = {}, Trail = {}, Flames = {}, Clouds = {}, Ops = {}, Cracks = {}, Rocks = {}, Hoops = {}, Gate = {} }
	-- the planet: sea, land, clouds
	K.solid(folder, "Planet", "Ball", v3(2 * R, 2 * R, 2 * R), cfn(CENTER), rgb(34, 92, 190))
	s.Air = K.newPart(folder, "Air", "Ball", rgb(110, 200, 255))
	for i = 1, 30 do
		local away = 0.16 + (i / 30) ^ 0.8 * 1.5
		local cf = onPlanet(away, i * 2.399 + hash(i, 1), -38) * rot(0, hash(i, 2) * 6, 0)
		local size = 190 + hash(i, 3) * 230
		K.solid(folder, "Land", "Ellipsoid", v3(size, 100, size * (0.55 + hash(i, 4) * 0.4)), cf, ({ rgb(64, 176, 92), rgb(96, 196, 90), rgb(216, 184, 104) })[i % 3 + 1])
	end
	for i = 1, 20 do
		local cf = onPlanet(0.12 + (i / 20) ^ 0.8 * 1.3, i * 1.9 + 1, 20 + hash(i, 5) * 14) * rot(0, hash(i, 6) * 6, 0)
		local size = 60 + hash(i, 7) * 90
		K.solid(folder, "PlanetCloud", "Ellipsoid", v3(size * 1.8, 12, size * 0.7), cf, rgb(176, 190, 226))
	end
	-- far away: a moon and a planet with a ring
	K.solid(folder, "FarMoon", "Ball", v3(240, 240, 240), cfn(620, 560, 1000), rgb(196, 160, 200))
	K.solid(folder, "FarMoon", "Ball", v3(70, 70, 70), cfn(540, 610, 900), rgb(168, 130, 176))
	K.solid(folder, "FarPlanet", "Ball", v3(330, 330, 330), cfn(-820, 700, 900), rgb(232, 120, 90))
	K.solid(folder, "FarRing", "Cylinder", v3(5, 640, 640), cfn(-820, 700, 900) * rot(math.rad(24), 0, math.rad(70)), rgb(255, 196, 130)).Transparency = 0.35
	-- launch pad and towers
	K.solid(folder, "Pad", "Cylinder", v3(6, 50, 50), cfn(0, -4.6, 0) * UP, STEEL)
	K.solid(folder, "PadRim", "Cylinder", v3(4, 56, 56), cfn(0, -5, 0) * UP, RED)
	s.Tower = {}
	for _, side in { -1, 1 } do
		for k = 0, 4 do
			table.insert(s.Tower, { K.newPart(folder, "Tower", "Block", if k % 2 == 0 then RED else WHITE, SMOOTH), cfn(side * 19, 4 + k * 10, 10), v3(4, 10, 4), side })
		end
		table.insert(s.Tower, { K.newPart(folder, "Tower", "Block", STEEL, SMOOTH), cfn(side * 13, 34, 8), v3(12, 2.4, 2.4), side })
	end
	s.Count = { K.newText(folder, "3", K.WHITE, DARK), K.newText(folder, "2", rgb(255, 130, 50), DARK), K.newText(folder, "1", rgb(255, 50, 90), DARK) }
	s.Marks = { K.newText(folder, "LIFTOFF!", GOLD, DARK), K.newText(folder, "FASTER!", PINK, DARK), K.newText(folder, "SPACE!", BLUE, DARK) }

	for i, d in ROCKET do
		s.Rocket[i] = K.newPart(folder, "Rocket", d[2], d[5], d[6] or SMOOTH)
	end
	for i = 1, 5 do -- main fire (3) and the fire of the second stage (2)
		s.Flames[i] = K.newPart(folder, "Flame", "Ellipsoid", GOLD)
	end
	s.FlameGlow = K.newCard(folder, "glow", 2)
	s.FlameRay = K.newCard(folder, "ray", 2)
	for i = 1, 24 do
		s.Smoke[i] = K.newPart(folder, "Smoke", "Ellipsoid", WHITE, SMOOTH)
	end
	for i = 1, 26 do
		s.Trail[i] = K.newPart(folder, "Trail", "Ellipsoid", WHITE, SMOOTH)
	end
	-- two rings of clouds around the way up
	for i = 1, 26 do
		s.Clouds[i] = K.newPart(folder, "HighCloud", "Ellipsoid", rgb(206, 196, 226):Lerp(rgb(150, 132, 196), hash(i, 8)), SMOOTH)
	end

	for i, d in CANNON do
		s.Cannon[i] = K.newPart(folder, "Cannon", d[1], d[4], if type(d[5]) == "string" then NEON else d[5] or SMOOTH)
		s.Cannon[i].Size = d[2]
	end
	s.Core = K.newPart(folder, "Core", "Ball", PINK)
	s.CoreGlow = K.newCard(folder, "glow", 2)
	s.Orbit = {} -- the big ring that carries the satellites
	for i = 1, 24 do
		s.Orbit[i] = K.newPart(folder, "Orbit", "Block", if i % 3 == 0 then RED else STEEL, if i % 3 == 0 then NEON else METAL)
	end
	for i = 1, SATS do
		s.Sats[i] = {
			Body = K.newPart(folder, "Sat", "Block", GOLD, METAL),
			Left = K.newPart(folder, "SatPanel", "Block", rgb(50, 90, 220), SMOOTH),
			Right = K.newPart(folder, "SatPanel", "Block", rgb(50, 90, 220), SMOOTH),
			Dish = K.newPart(folder, "SatDish", "Cylinder", WHITE, SMOOTH),
			Beam = K.newPart(folder, "SatBeam", "Cylinder", PINK),
			Text = K.newText(folder, "OP", if i % 2 == 0 then GOLD else rgb(255, 80, 120), DARK),
		}
	end
	s.Mega = { K.newText(folder, "OP!", GOLD, rgb(120, 0, 40)), K.newText(folder, "OP!", GOLD, rgb(120, 0, 40)) }
	for i = 1, 3 do -- hoops spinning around the core
		s.Gate[i] = {}
		for k = 1, 14 do
			s.Gate[i][k] = K.newPart(folder, "Spin", "Block", PINK)
		end
	end
	s.Rays = {}
	for i = 1, 18 do
		s.Rays[i] = K.newCard(folder, "ray", 2)
	end
	s.Sucked = {} -- energy that flows into the core
	for i = 1, 30 do
		s.Sucked[i] = K.newPart(folder, "Energy", "Block", K.WHITE)
	end

	-- laser
	s.Laser = K.newPart(folder, "Laser", "Cylinder", K.WHITE)
	s.LaserSkin = K.newPart(folder, "LaserSkin", "Cylinder", PINK)
	s.LaserSoft = K.newCard(folder, "shaft", 2)
	s.LaserWide = K.newCard(folder, "shaft", 2)
	s.MuzzleGlow = K.newCard(folder, "glow", 2)
	for i = 1, 5 do
		s.Hoops[i] = {}
		for k = 1, 10 do
			s.Hoops[i][k] = K.newPart(folder, "LaserHoop", "Block", PINK)
		end
	end
	s.Wind = {}
	for i = 1, 26 do
		s.Wind[i] = K.newPart(folder, "Wind", "Block", if i % 2 == 0 then GOLD else K.WHITE)
	end
	-- cracks in the planet: 12 zigzag lines of 5 pieces
	for i = 1, 60 do
		s.Cracks[i] = K.newPart(folder, "Crack", "Block", PINK)
	end
	s.HitGlow = K.newCard(folder, "glow", 2)
	s.Dome = K.newPart(folder, "Dome", "Ball", PINK)
	s.Shock = {}
	for i = 1, 28 do
		s.Shock[i] = K.newPart(folder, "Shock", "Block", K.WHITE)
	end
	for i = 1, 30 do
		s.Rocks[i] = K.newPart(folder, "Rock", "Block", ({ rgb(64, 150, 86), rgb(128, 92, 78), rgb(92, 66, 70) })[i % 3 + 1], SMOOTH)
	end
	return s
end

local function rocketY(t: number): number
	local u = span(t, T.LAUNCH, DOCK)
	return lerp(1, ORBIT - 40, u ^ 1.75)
end
-- where the cannon is and how it is turned: lies on its side, then swings down onto the target
local function cannonAt(t: number): CFrame
	local aim = outBack(span(t, DOCK - 0.05, T.APEX - 0.02))
	local kick = if t >= FIRE then 16 * (1 - outCubic(span(t, FIRE, FIRE + 0.5))) + 5 else 0
	local shiver = if t > T.APEX + 0.4 and t < FIRE then math.sin(t * 90) * 1.2 * span(t, T.APEX + 0.4, FIRE) else 0
	return cfn(shiver, ORBIT + kick, 0) * rot(0, t * 0.12, 0) * rot(math.rad(-12) * (1 - aim), 0, math.rad(-96) * (1 - aim))
end
-- the lower end of the laser
local function laserEnd(t: number): number
	return lerp(MUZZLE, -6, span(t, FIRE, FIRE + 0.45) ^ 1.3)
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local on = if flying then 1 else 0
	local magic, cam, eye = view.Magic, view.Cam, view.Eye
	local boom = t >= T.APEX
	local fired = t >= FIRE and flying
	local flat = view.Aspect < 1

	-- countdown above the crate
	for i, text in s.Count do
		local at = T.CHARGE + 0.3 + (i - 1) * 0.5
		local pop = span(t, at, at + 0.16)
		local k = lerp(2.4, 1, outBack(pop))
		K.placeText(text, CFrame.lookAt(v3(0, 5, -6), eye), 3.4 * k, 3.4 * k, if t >= at and t < T.LAUNCH then math.min(1, pop * 3) * (1 - span(t, at + 0.38, at + 0.5)) else 0)
	end

	-- the air around the planet is seen from above only
	local high = span(eye.Y, 90, 260)
	K.put(s.Air, cfn(CENTER), v3(2046, 2046, 2046), nil, if flying then 0.16 * high else 0)
	for _, d in s.Tower do -- swing aside when the rocket leaves
		local fall = smooth(span(t, T.LAUNCH + 0.1, T.LAUNCH + 1)) * math.rad(50)
		K.put(d[1], cfn(d[4] * 19, -2, 10) * rot(0, 0, -d[4] * fall) * cfn(-d[4] * 19, 2, -10) * d[2], d[3], nil, if t < 5 then on else 0)
	end

	-- rocket: grows out of the crate, loses boosters and the first stage on the way
	local y = rocketY(t)
	local grown = lerp(0.1, 1, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	local wobble = rot(math.sin(t * 9) * 0.02, t * 0.8, math.sin(t * 7) * 0.02)
	local ship = cfn(0, y, 0) * wobble
	for i, p in s.Rocket do
		local d = ROCKET[i]
		local group = d[1]
		local cf, alive = ship, flying and t < DOCK
		if group == "one" and t > DROP2 then
			local k = t - DROP2
			cf = cfn(0, rocketY(DROP2) + 120 * k - 150 * k * k, 0) * wobble * cfn(-10 * k, 0, 24 * k) * rot(k * 1.6, 0, k * 1.1)
			alive = flying and k < 1.2
		elseif group ~= "one" and group ~= "two" and t > DROP1 then
			local n = tonumber(string.sub(group, 2)) :: number
			local k = t - DROP1
			local out = rot(0, math.rad(n * 90 + 45), 0)
			cf = cfn(0, rocketY(DROP1) + 130 * k - 130 * k * k, 0) * wobble * out * cfn(0, 0, -44 * k) * rot(k * 2.4, 0, 0) * out:Inverse()
			alive = flying and k < 1.4
		end
		local rel = d[4]
		K.put(p, cf * (rel.Rotation + rel.Position * grown), d[3] * grown, nil, if alive then 1 else 0)
	end
	local second = t > DROP2 + 0.06
	local burning = if flying and t < DOCK then 1 else 0
	local flicker = 1 + 0.16 * math.sin(t * 63) + 0.08 * math.sin(t * 97)
	local size = (if second then 0.62 else 1) * grown * (if t < DROP1 then 1.25 else 0.9)
	local bottom = y + (if second then 25 else -1) * grown
	for i, p in s.Flames do
		local len = ({ 34, 26, 17, 12, 9 })[i] * size * flicker
		local w = ({ 13, 10, 7, 5, 3 })[i] * size
		K.put(p, cfn(0, bottom - len * 0.42, 0), v3(w, len, w), if second then ({ rgb(60, 110, 255), BLUE, rgb(150, 230, 255), K.WHITE, K.WHITE })[i] else ({ rgb(255, 60, 50), rgb(255, 120, 30), rgb(255, 190, 50), rgb(255, 230, 140), rgb(255, 250, 220) })[i], burning * (if i <= 2 then 0.6 else 0.9))
	end
	K.glow(s.FlameGlow, cam, v3(0, bottom - 8 * size, 0), 62 * size * flicker, 62 * size * flicker, if second then BLUE else rgb(255, 130, 50), burning * 0.7)
	K.softLine(s.FlameRay, cam, v3(0, bottom, 0), v3(0, bottom - 90 * size, 0), 34 * size, if second then BLUE else rgb(255, 150, 60), burning * 0.8)

	-- smoke: rolls over the pad, then a trail of puffs
	local since = t - T.LAUNCH
	for i, p in s.Smoke do
		local a = i / #s.Smoke * math.pi * 2 + hash(i, 11)
		local e = outCubic(math.min(1, since / 1.6))
		local r = 9 + (26 + 26 * hash(i, 12)) * e
		local d = (7 + 15 * hash(i, 13)) * (0.35 + e)
		K.put(p, cfn(math.cos(a) * r, 0 + d * 0.16, math.sin(a) * r + 6), v3(d * 1.3, d * 0.85, d), rgb(255, 170, 110):Lerp(rgb(190, 176, 204), math.min(1, since * 1.6)), if flying and since < 2 and (math.cos(a) * r - eye.X) ^ 2 + (math.sin(a) * r + 6 - eye.Z) ^ 2 > 500 then 1 - span(since, 1.2, 2) else 0)
	end
	for i, p in s.Trail do
		local at = 10 + i * 15
		local age = (y - at) / 200
		local d = (7 + 9 * hash(i, 14)) * (0.6 + math.max(0, age) * 1.3)
		K.put(p, cfn((hash(i, 15) - 0.5) * 6, at, (hash(i, 16) - 0.5) * 6), v3(d, d * 1.1, d), rgb(255, 150, 90):Lerp(rgb(196, 180, 210), span(age, 0, 0.3)), if flying and age > 0 and at + 20 < rocketY(DROP2) + 25 and t < T.APEX then 0.9 * (1 - span(age, 0.6, 1.1)) else 0)
	end
	-- clouds make room for the rocket, and are blown away by the laser
	local hole = laserEnd(t)
	for i, p in s.Clouds do
		local layer = i % 2
		local cy = if layer == 0 then 96 else 205
		local a = math.ceil(i / 4) * 2.1 + (i % 4) * 0.23 + layer -- heaps of two
		local blown = if fired then outCubic(span(cy + 40 - hole, 0, 160)) else 0
		local r = 92 + hash(i, 17) * 110 + 60 * blown
		local d = 34 + hash(i, 18) * 34
		K.put(p, cfn(math.cos(a) * r, cy + hash(i, 19) * 24, math.sin(a) * r) * rot(0, -a, 0), v3(d, d * 0.42, d * 1.2), nil, on)
	end
	for i, text in s.Marks do
		local at = ({ 52, 130, 300 })[i]
		local pop = span(y, at - 26, at)
		local k = lerp(2, 1, outBack(pop)) * (if flat then 0.55 else 1)
		local side = if i % 2 == 0 then -1 else 1
		local across = cam.RightVector * side * (if flat then 10 else 34)
		K.placeText(text, CFrame.lookAt(v3(across.X, y + (if flat then -8 else 10), across.Z), eye) * rot(0, 0, side * 0.12), 38 * k, 10 * k, if flying and pop > 0 then math.min(1, pop * 3) * (1 - span(y, at + 60 + i * 20, at + 90 + i * 24)) else 0)
	end

	-- the cannon. At the end it hangs in the sky behind the influencer
	local gun = if landed then cfn(-300, 150, 470) * rot(0, 0.5, 0) * rot(math.rad(20), 0, math.rad(-52)) else cannonAt(t)
	local charge = span(t, DOCK, T.APEX)
	local cold = rgb(120, 30, 60)
	for i, p in s.Cannon do
		local d = CANNON[i]
		local color = nil
		if d[5] == "light" then
			color = cold:Lerp(magic, charge)
		elseif d[5] == "charge" then
			local lit = t > DOCK + 0.06 + d[6] * 0.08
			color = if lit then magic:Lerp(K.WHITE, 0.25 + 0.25 * math.sin(t * 26 - d[6] * 1.4)) else cold
		end
		K.put(p, gun * d[3], nil, color, if flying or landed then 1 else 0)
	end
	-- core: rides in the nose of the rocket, swells while it charges, empties into the laser
	local load = smooth(span(t, T.APEX, FIRE))
	local coreSize = if t < DOCK then 7 else lerp(24, 46, outBack(charge)) + 12 * load + math.sin(t * 40) * (1 + 2 * load)
	if fired then
		coreSize = lerp(58, 30, span(t, FIRE, FIRE + 1))
	end
	local core = if t < DOCK then v3(0, y + 46, 0) else gun.Position
	K.put(s.Core, cfn(core), v3(coreSize, coreSize, coreSize), magic:Lerp(K.WHITE, 0.35), if flying and t >= DOCK - 0.3 or landed then 1 else 0)
	K.glow(s.CoreGlow, cam, core, coreSize * 4, coreSize * 4, magic, if flying and t >= DOCK - 0.3 then 0.75 else 0)
	for i, hoop in s.Gate do
		local r = 50 + i * 9 + 5 * load
		local turn = gun * rot(t * (2 + i) * (1 + load), i * 1.1, t * 2.5)
		for k, p in hoop do
			K.put(p, turn * rot(0, k / #hoop * math.pi * 2, 0) * cfn(0, 0, r), v3(r * 0.36, 3, 3), if i == 2 then GOLD else magic:Lerp(K.WHITE, 0.2), if flying and t > DOCK then outCubic(charge) else 0)
		end
	end
	-- the ring in orbit and its satellites: they fly in and lock one after another
	local ringTurn = t * 0.25 + 1.4 * smooth(span(t, DOCK, T.APEX + 0.3))
	local ringCF = cfn(0, ORBIT, 0) * rot(0, ringTurn, 0)
	local built = smooth(span(t, 5, 5.5))
	for i, p in s.Orbit do
		local a = i / #s.Orbit * math.pi * 2
		local cf = ringCF * rot(0, a, 0) * cfn(0, 0, -SAT_R)
		K.put(p, cf, v3(SAT_R * 0.25, 5, if i % 3 == 0 then 6 else 9), if i % 3 == 0 then cold:Lerp(magic, charge) else nil, built * on)
	end
	for i, sat in s.Sats do
		local lock = 5.3 + i * 0.09
		local u = outCubic(span(t, lock - 0.55, lock))
		local a = i / SATS * math.pi * 2
		local cf = ringCF * rot(0, a, 0) * cfn(0, 90 * (1 - u) * (if i % 2 == 0 then 1 else -1), -SAT_R - 420 * (1 - u)) * rot((1 - u) * 5, 0, (1 - u) * 3)
		local show = if flying and u > 0 then 1 else 0
		K.put(sat.Body, cf, v3(15, 17, 15), nil, show)
		K.put(sat.Left, cf * cfn(-25, 0, 0) * rot(0.5, 0, 0), v3(30, 1.4, 15), nil, show)
		K.put(sat.Right, cf * cfn(25, 0, 0) * rot(0.5, 0, 0), v3(30, 1.4, 15), nil, show)
		K.put(sat.Dish, cf * cfn(0, 0, 11) * rot(0, math.rad(90), 0), v3(3, 14, 14), nil, show)
		local from, to = (cf * cfn(0, 0, 13)).Position, gun.Position
		local feed = if t > DOCK and flying then span(t, DOCK + i * 0.03, DOCK + 0.15 + i * 0.03) * (1 - span(t, FIRE, FIRE + 0.3)) else 0
		K.line(sat.Beam, from, from:Lerp(to, math.max(feed, 0.01) * 0.76), 3.4 + math.sin(t * 50 + i) * 1.2, magic:Lerp(K.WHITE, 0.3), feed * 0.9)
		-- OP on every satellite
		local pop = span(t, T.APEX + 0.08 + i * 0.06, T.APEX + 0.26 + i * 0.06)
		local k = outBack(pop) * (1 + 0.12 * math.sin(t * 11 + i))
		local at = cf.Position + v3(0, 27, 0)
		K.placeText(sat.Text, CFrame.lookAt(at, eye) * rot(0, 0, math.sin(t * 6 + i * 2) * 0.16), 46 * k, 27 * k, if flying and pop > 0 then 1 - span(t, FIRE + 0.15, FIRE + 0.5) else 0)
	end
	local mega = span(t, T.APEX + 0.05, T.APEX + 0.3)
	local mk = lerp(3, 1, outBack(mega)) * (1 + 0.06 * math.sin(t * 16)) * (if flat then 0.52 else 1)
	for i, text in s.Mega do -- two giant ones beside the cannon
		local side = if i == 1 then -1 else 1
		local at = v3(0, ORBIT + (if flat then 118 else 66), 0) + cam.RightVector * side * (if flat then 58 else 150) + v3(0, 6 * math.sin(t * 8 + i * 1.5), 0)
		K.placeText(text, CFrame.lookAt(at, at + (eye - v3(0, ORBIT, 0))) * rot(0, 0, side * -0.14), 128 * mk, 74 * mk, if flying and mega > 0 then math.min(1, mega * 3) * (1 - span(t, FIRE, FIRE + 0.25)) else 0)
	end
	-- the whole sky behind it bursts into the rarity colour
	local away = (v3(0, ORBIT, 0) - eye).Unit
	local fan = K.Origin * CFrame.lookAt(v3(0, ORBIT, 0) + away * 240, eye)
	for i, c in s.Rays do
		local len = (560 + (i % 3) * 160) * outCubic(span(t, T.APEX, T.APEX + 0.5))
		K.placeCard(c, fan * rot(0, 0, i / #s.Rays * math.pi * 2 + t * 0.3) * cfn(0, len / 2, 0), if i % 2 == 0 then 170 else 90, len, if i % 3 == 0 then magic:Lerp(K.WHITE, 0.35) else magic, if boom and flying then 0.8 * (1 - span(t, FIRE + 0.1, FIRE + 0.5)) else 0)
	end
	for i, p in s.Sucked do
		local life = (t * 1.7 + hash(i, 31)) % 1
		local dir = v3(hash(i, 32) - 0.5, hash(i, 33) - 0.5, hash(i, 34) - 0.5).Unit
		local at = gun.Position + dir * lerp(210, 34, life * life)
		K.put(p, CFrame.lookAt(at, at + dir + v3(0.001, 0, 0)), v3(2.6, 2.6, 26 * (1.2 - life)), if i % 2 == 0 then magic else GOLD, if flying and t > DOCK and t < FIRE and (at - eye).Magnitude > 60 then math.sin(life * math.pi) else 0)
	end

	-- FIRE
	local grow = if fired then outBack(span(t, FIRE, FIRE + 0.18)) else 0
	local pulse = 1 + 0.1 * math.sin(t * 54)
	K.placeBeam(s.Laser, 0, 0, hole, MUZZLE + 8, 21 * grow * pulse, magic:Lerp(K.WHITE, 0.8), if fired then 1 else 0)
	K.placeBeam(s.LaserSkin, 0, 0, hole, MUZZLE + 8, 36 * grow * pulse, magic, if fired then 0.6 else 0)
	K.placeShaft(s.LaserSoft, cam, 0, 0, hole, MUZZLE + 8, 86 * grow, magic, if fired then 0.9 else 0)
	K.placeShaft(s.LaserWide, cam, 0, 0, hole, MUZZLE + 8, 210 * grow, magic, if fired then 0.35 else 0)
	K.glow(s.MuzzleGlow, cam, v3(0, MUZZLE, 0), 220 * grow, 220 * grow, magic, if fired then 0.9 * span((eye - v3(0, MUZZLE, 0)).Magnitude, 90, 230) else 0) -- fades when the camera passes
	for i, hoop in s.Hoops do
		local life = ((t - FIRE) * 1.5 + i / #s.Hoops) % 1
		local hy = lerp(MUZZLE - 6, 0, life)
		local r = 22 + 9 * math.sin(life * math.pi)
		for k, p in hoop do
			K.put(p, cfn(0, hy, 0) * rot(0, k / #hoop * math.pi * 2 + t * 5, 0) * cfn(0, 0, r), v3(r * 0.5, 5, 3), if i % 2 == 0 then GOLD else magic:Lerp(K.WHITE, 0.3), if fired and hy > hole then 1 else 0)
		end
	end
	local dive = span(t, FIRE + 0.5, FIRE + 0.8) * on
	for i, p in s.Wind do
		local a, r = hash(i, 41) * math.pi * 2, 30 + hash(i, 42) * 18 + (i % 2) * 62
		local wy = eye.Y + 40 - (hash(i, 43) * 260 - t * 520) % 260
		K.put(p, cfn(math.cos(a) * r, wy, math.sin(a) * r), v3(0.7, 34 + hash(i, 44) * 40, 0.7), nil, if wy > 0 then dive * 0.6 else 0)
	end

	-- the planet cracks open around the crate
	local hit = t - (FIRE + 0.45)
	local struck = fired and hit > 0
	local spread = outCubic(math.clamp(hit / 1.35, 0, 1))
	for i, p in s.Cracks do
		local lineNo, piece = (i - 1) % 12, math.floor((i - 1) / 12)
		local a = lineNo / 12 * math.pi * 2 + 0.2
		local reach = spread * 5 - piece
		local step = 0.055 + piece * 0.012
		local mid = 0.02 + piece * 0.06 + step / 2
		local zig = (if piece % 2 == 0 then 1 else -1) * 0.34
		local len = R * step * 1.3 * math.clamp(reach, 0, 1)
		K.put(p, onPlanet(mid, a + (hash(i, 51) - 0.5) * 0.12, 6) * rot(0, zig, 0), v3((11 - piece * 1.4) * (0.7 + 0.3 * math.sin(t * 22 + i)), 14, math.max(len, 0.1)), magic:Lerp(K.WHITE, 0.12), if struck and reach > 0.02 then 1 else 0)
	end
	local dome = 20 + 52 * outCubic(math.clamp(hit / 0.7, 0, 1))
	local near = span((eye - v3(0, 0, 0)).Magnitude, dome * 0.5 + 6, dome * 0.5 + 40)
	K.put(s.Dome, cfn(0, -4, 0), v3(dome, dome, dome), magic:Lerp(K.WHITE, 0.4), if struck then 0.5 * near else 0)
	K.glow(s.HitGlow, cam, v3(0, 6, 0), 150 + 130 * spread, 150 + 130 * spread, magic, if struck then 0.45 else 0)
	for i, p in s.Shock do
		local u = math.clamp(hit / 1.1, 0, 1)
		local angle = 0.03 + 0.42 * outCubic(u)
		K.put(p, onPlanet(angle, i / #s.Shock * math.pi * 2, 14), v3(R * math.sin(angle) * 0.236, 18 * (1 - u) + 2, 12), magic:Lerp(K.WHITE, 0.55), if struck and u < 1 then 0.9 * (1 - u) else 0)
	end
	for i, p in s.Rocks do
		local a = hash(i, 61) * math.pi * 2
		local k = math.max(0, hit - hash(i, 62) * 0.3)
		local r = 34 + hash(i, 63) * 100 + 40 * k
		local d = 7 + hash(i, 64) * 14
		local at = v3(math.cos(a) * r, -10 - r * r / 2 / R + (70 + 90 * hash(i, 65)) * k - 30 * k * k, math.sin(a) * r)
		K.put(p, cfn(at) * rot(k * 3 + i, k * 2, i), v3(d, d * 0.8, d * 1.1), nil, if struck and k > 0 and (at - eye).Magnitude > 58 then 1 else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local narrow = if aspect < 1 then 1.3 else 1
	local y = rocketY(t)
	-- up with the rocket: from below, then from above with the planet under it, then from below again towards the cannon
	local over = smooth(span(t, 4.25, 4.85)) * (1 - smooth(span(t, 5.2, 5.75)))
	local turn = lerp(0, math.pi * 1.5, smooth(span(t, T.LAUNCH + 0.2, 5.7))) + math.pi * 0.36 * smooth(span(t, 5.5, T.APEX + 0.2))
	local r = lerp(lerp(13, 58, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7))), 66, smooth(span(t, 5, 5.6))) * narrow
	local h = y + lerp(lerp(0.6, -12, smooth(span(t, T.LAUNCH + 0.3, 4.2))), 62, over) - 26 * smooth(span(t, 5.2, 5.75))
	h = math.max(h, 2.4)
	local look = v3(0, lerp(5.4, y + lerp(26, 6, over), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.5))), 0)
	look += v3(0, 34 * smooth(span(t, 5.3, 5.8)), 0)
	-- the whole cannon with the planet below
	local wide = smooth(span(t, 5.6, 6.4)) -- out below the ring of satellites, then up over it
	r = lerp(r, 262 * (if aspect < 1 then 1.3 else 1), wide)
	h = lerp(h, ORBIT + 128, smooth(span(t, 5.95, T.APEX + 0.15)))
	look = look:Lerp(v3(0, ORBIT - 42, 0), wide)
	local slow = span(t, T.APEX, FIRE)
	turn += 0.35 * slow
	r -= 18 * slow
	-- dive beside the laser
	local fall = span(t, FIRE + 0.12, T.IMPACT)
	local down = fall * fall * (3 - 2 * fall)
	h = lerp(h, 26, down ^ 1.1)
	r = lerp(r, 62, smooth(span(t, FIRE, FIRE + 0.95)))
	turn += 1.5 * smooth(fall)
	look = look:Lerp(v3(0, math.max(h - 190, 0), 0), smooth(span(t, FIRE, FIRE + 0.6)))
	local pos = v3(-math.sin(turn) * r, h, -math.cos(turn) * r)
	local fov = lerp(46, 76, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	fov = lerp(fov, 88, smooth(span(t, FIRE + 0.3, FIRE + 1.2)))
	local roll = math.sin(span(t, T.LAUNCH, T.APEX) * math.pi * 2) * 0.2 + math.sin(fall * math.pi) * 0.35
	return pos, look, fov, roll
end

return Theme
