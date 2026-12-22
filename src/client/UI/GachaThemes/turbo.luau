--!nonstrict
-- Turbo Crate, "Race day": a flaming race car jumps out of the crate onto a floating neon track. Through a curve, a
-- loop and a tunnel, faster and faster, it smashes through the finish gate in the rarity colour (slow motion), then a
-- ramp throws it high into the air and it comes down on the crate as a ball of fire.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local v3, cfn, rot = Vector3.new, CFrame.new, CFrame.Angles
local ORANGE, YELLOW, RED, CYAN, DARK, ROAD, WHITE = rgb(255, 104, 20), rgb(255, 205, 50), rgb(225, 40, 40), rgb(50, 225, 255), rgb(26, 24, 40), rgb(44, 42, 66), rgb(214, 212, 226)
local METAL, NEON = Enum.Material.Metal, Enum.Material.Neon

local Theme = {
	Floor = false, -- the camera drives away and comes back from above
	Crate = true, -- the car lands on it
	Use = { Sea = true },
	SkyWall = { rgb(24, 12, 60), rgb(46, 20, 96), rgb(120, 34, 120), rgb(240, 96, 60), rgb(110, 34, 90), rgb(30, 12, 50) },
	SkyRoof = { rgb(10, 6, 34), rgb(14, 8, 44), rgb(24, 12, 60) },
	Ambient = rgb(146, 128, 158),
	Sea = { rgb(54, 26, 92), rgb(150, 58, 122) },
	Mist = { rgb(34, 16, 62), rgb(46, 20, 76), rgb(60, 26, 84) },
	Disc = rgb(40, 14, 58),
	DiscGlow = rgb(255, 120, 50),
	Back = { rgb(110, 36, 60), rgb(230, 110, 30) },
	Confetti = { ORANGE, YELLOW, WHITE, DARK },
	HaloColor = ORANGE,
	Magic = { CYAN, rgb(255, 200, 60), rgb(255, 120, 30) },
	LaunchFlash = 0.7,
	ApexFlash = 0.5,
	Shakes = { { T.LAUNCH, 1.1, 0.5 }, { T.LAUNCH + 0.62, 1, 0.35 }, { 5.55, 0.7, 0.4 }, { 6, 0.8, 0.5 }, { T.APEX, 1.8, 0.5 }, { T.RAYS, 0.9, 0.5 }, { 8.9, 0.7, 0.9 } },
	Sounds = {
		{ T.LAUNCH, "Explosion", 0.8, 1 },
		{ T.LAUNCH + 0.02, "NitroBoost", 1, 1 },
		{ T.LAUNCH + 0.62, "HeavyHit", 0.8, 0.9 },
		{ T.LAUNCH + 0.65, "Engine", 0.8, 1.2 },
		{ T.LAUNCH + 0.95, "Skid", 0.6, 1.1 },
		{ 4.85, "Whoosh", 0.8, 0.8 },
		{ 5.55, "NitroBoost", 0.9, 1.15 },
		{ 6, "NitroBoost", 1, 1.3 },
		{ 6.02, "BeamFire", 0.5, 1.3 },
		{ T.APEX, "Smash", 1, 0.8 },
		{ T.APEX + 0.02, "Firework", 1, 0.9 },
		{ T.APEX + 0.35, "ConfettiShot", 0.8, 1 },
		{ T.APEX + 0.7, "Firework", 0.7, 1.1 },
		{ T.RAYS - 0.05, "NitroBoost", 1, 0.9 },
		{ 8.3, "JumpLaunch", 0.9, 0.8 },
		{ 8.9, "RocketLaunch", 0.9, 0.8 },
	},
}

----------------------------------------------------------------------
-- The track. A point walks along it and leaves a frame at every stud: -Z of a frame is forward, +Y is up from the road.
----------------------------------------------------------------------
-- speed over time, studs per second. Slow motion after the finish.
local SPEED = { { 3.4, 100 }, { 3.7, 150 }, { 4.05, 210 }, { 4.6, 330 }, { 5.45, 340 }, { 5.65, 430 }, { 6.5, 470 }, { 6.72, 62 }, { 7.7, 50 }, { 8.05, 230 }, { 8.4, 270 } }
local JUMP_OFF = 8.32 -- the car leaves the ramp
local function speedAt(t: number): number
	for i = 2, #SPEED do
		local a, b = SPEED[i - 1], SPEED[i]
		if t < b[1] then
			return lerp(a[2], b[2], span(t, a[1], b[1]))
		end
	end
	return SPEED[#SPEED][2]
end
local DIST: { number } = { 0 } -- driven distance at every 1/100 s
for i = 1, 660 do
	DIST[i + 1] = DIST[i] + speedAt(T.LAUNCH + (i - 0.5) / 100) / 100
end
local function driven(t: number): number
	local x = math.clamp((t - T.LAUNCH) * 100, 0, 658)
	local i = math.floor(x)
	return lerp(DIST[i + 1], DIST[i + 2], x - i)
end

local LAND, LOOP_R = 80, 45
local FINISH = math.floor(driven(T.APEX))
local RAMP_END = math.floor(driven(JUMP_OFF))
local LOOP_AT = LAND + 40 + 146
local LOOP_END = LOOP_AT + math.floor(LOOP_R * math.pi * 2)
local TUNNEL_AT = LOOP_END + 70
local HEADING = math.rad(-26) -- a bit to the side, away from the big pieces of the studio that fly straight on
local path: { CFrame } = {}
do
	local pos, yaw, pitch = v3(0, 3, 0), math.pi + HEADING, 0
	local function walk(studs: number, turn: number, climb: number, bank: number?, drift: number?)
		for i = 1, studs do
			local ease = math.sin((i - 0.5) / studs * math.pi) * math.pi / 2 -- turns start and end softly
			yaw += math.rad(turn) / studs * ease
			pitch += math.rad(climb) / studs * (if math.abs(climb) == 360 then 1 else ease)
			local f = cfn(pos) * rot(0, yaw, 0) * rot(pitch, 0, 0)
			pos = (f * cfn((drift or 0) / studs, 0, -1)).Position
			table.insert(path, cfn(pos) * f.Rotation * rot(0, 0, math.rad(bank or 0) * ease / (math.pi / 2)))
		end
	end
	pitch = math.rad(38)
	walk(LAND, 0, -58) -- the jump out of the crate
	walk(40, 0, 20)
	walk(146, -92, 0, -24)
	walk(LOOP_END - LOOP_AT, 0, 360, 0, 34)
	pitch = 0
	walk(150, -92, 0, -20)
	walk(FINISH - #path + 40, 0, 4)
	walk(RAMP_END - #path - 60, -62, 0, -10)
	walk(60, 0, 30)
end
-- from the end of the ramp in a high curve down to the crate
local AIR: { Vector3 } = {}
do
	local e = path[#path]
	local flat = v3(e.Position.X, 0, e.Position.Z).Unit
	AIR = { e.Position, e.Position + e.LookVector * 190, v3(0, 4, 0) + flat * 90 + v3(0, 205, 0), v3(0, 4, 0) }
end
local function air(u: number): CFrame
	local a, b, c, d = AIR[1], AIR[2], AIR[3], AIR[4]
	local w = 1 - u
	local pos = a * w ^ 3 + b * (3 * w * w * u) + c * (3 * w * u * u) + d * u ^ 3
	local dir = (b - a) * (3 * w * w) + (c - b) * (6 * w * u) + (d - c) * (3 * u * u)
	return CFrame.lookAt(pos, pos + dir)
end
local function frameAt(s: number): CFrame
	local x = math.clamp(s, 1, #path - 1)
	local i = math.floor(x)
	return path[i]:Lerp(path[i + 1], x - i)
end
local function airTime(t: number): number
	local x = span(t, JUMP_OFF, T.IMPACT)
	return 0.7 * x + 0.3 * x * x
end
-- the road under the car at time t
local function car(t: number): CFrame
	return if t < JUMP_OFF then frameAt(driven(t)) else air(airTime(t))
end

----------------------------------------------------------------------
-- { shape, size, place, colour, material }; forward is -Z, wheels stand on y = 0
local CAR = {
	{ "Block", v3(13, 3, 27), cfn(0, 3.4, 0), ORANGE },
	{ "Block", v3(9, 2.4, 11), cfn(0, 4.4, -10.5) * rot(math.rad(-9), 0, 0), ORANGE },
	{ "Block", v3(15.4, 1, 5), cfn(0, 1.9, -15), DARK },
	{ "Block", v3(15.4, 0.5, 4), cfn(0, 2.7, -15.2), YELLOW },
	{ "Block", v3(3.4, 0.5, 13), cfn(0, 5.75, -9.4) * rot(math.rad(-9), 0, 0), YELLOW },
	{ "Block", v3(8, 3.6, 10), cfn(0, 6.2, 1.5), DARK },
	{ "Block", v3(7.6, 0.7, 7), cfn(0, 8.2, 2.4), ORANGE },
	{ "Block", v3(7, 3, 1), cfn(0, 6.4, -3.8) * rot(math.rad(32), 0, 0), CYAN, METAL },
	{ "Block", v3(6, 3, 7), cfn(0, 6, 9.5), RED },
	{ "Block", v3(17, 0.9, 5), cfn(0, 11, 12.5) * rot(math.rad(-8), 0, 0), RED },
	{ "Block", v3(17, 0.5, 1.2), cfn(0, 11.5, 14.6), YELLOW },
	{ "Block", v3(13, 2.6, 1), cfn(0, 4.6, 13.8), DARK },
}
for _, side in { -1, 1 } do
	for _, p in {
		{ "Block", v3(1, 7, 6), cfn(side * 8.4, 10.4, 12.4), DARK },
		{ "Block", v3(1.2, 5, 2.5), cfn(side * 4.4, 8, 12.4), DARK },
		{ "Block", v3(2.6, 2.6, 12), cfn(side * 7.4, 3.4, 0.5), RED },
		{ "Block", v3(0.5, 1, 11), cfn(side * 8.8, 3.6, 0.5), YELLOW },
		{ "Block", v3(2.6, 1, 1), cfn(side * 4, 4.2, -14.6) * rot(0, side * math.rad(-14), 0), rgb(255, 244, 200), NEON },
		{ "Block", v3(3.4, 1.1, 0.6), cfn(side * 4.2, 5.2, 14.4), rgb(255, 40, 50), NEON },
		{ "Cylinder", v3(3, 3, 3), cfn(side * 3, 3.2, 14.6) * rot(0, math.rad(90), 0), WHITE, METAL },
		{ "Cylinder", v3(4, 5.6, 5.6), cfn(side * 8, 2.8, -9), DARK },
		{ "Cylinder", v3(4.3, 3, 3), cfn(side * 8, 2.8, -9), YELLOW, METAL },
		{ "Cylinder", v3(5, 7, 7), cfn(side * 8, 3.5, 8.5), DARK },
		{ "Cylinder", v3(5.3, 3.8, 3.8), cfn(side * 8, 3.5, 8.5), YELLOW, METAL },
	} do
		table.insert(CAR, p :: any)
	end
end

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Car = {}, Fire = {}, Wind = {}, Sheet = {}, Gate = {}, Rings = {}, Meteor = {}, Skids = {}, Flags = {}, Paper = {} }
	-- road: slabs with bright edges, loop in finer steps
	local at = LAND - 6
	local n = 0
	while at < #path - 2 do
		local step = if at > LOOP_AT - 8 and at < LOOP_END then 10.5 else 18
		local a, b = frameAt(at), frameAt(math.min(at + step, #path - 1))
		local mid = a:Lerp(b, 0.5)
		local len = (b.Position - a.Position).Magnitude + 1.6
		K.solid(folder, "Road", "Block", v3(34, 1.4, len), mid * cfn(0, -0.8, 0), if n % 2 == 0 then ROAD else rgb(52, 48, 78))
		for _, side in { -1, 1 } do
			K.solid(folder, "Edge", "Block", v3(1.6, 2.2, len), mid * cfn(side * 17.4, 0.3, 0), if n % 2 == 0 then CYAN else rgb(255, 70, 190), NEON)
		end
		if n % 2 == 0 then
			K.solid(folder, "Dash", "Block", v3(1.4, 0.2, len * 0.8), mid, YELLOW)
		end
		at += step
		n += 1
	end
	-- low sun with dark stripes, right ahead at the start
	local sun = cfn(-60, 40, 1320)
	for i, d in { { 620, rgb(255, 150, 50) }, { 540, rgb(255, 196, 70) } } do
		K.solid(folder, "Sun", "Cylinder", v3(4, d[1], d[1]), sun * cfn(0, 0, -i * 6) * rot(0, math.rad(90), 0), d[2])
	end
	for i = 1, 6 do
		K.solid(folder, "SunStripe", "Block", v3(640, 8 + i * 6, 4), sun * cfn(0, 90 - i * 48, -30), rgb(196, 62, 82))
	end
	-- towers that stand in the clouds beside the track
	local placed = 0
	for i = 1, 300 do
		if placed >= 42 then
			break
		end
		local x, z = lerp(-560, 330, hash(i, 1)), lerp(-330, 560, hash(i, 2))
		local near = math.sqrt(x * x + z * z) - 60
		for k = 1, #path, 12 do
			local p = path[k].Position
			near = math.min(near, math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2))
		end
		for k = 0, 10 do -- and the way through the air stays free
			local p = air(k / 10).Position
			near = math.min(near, math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2) - 14)
		end
		if near > 42 then
			placed += 1
			local w, h = 22 + hash(i, 3) * 22, 60 + hash(i, 4) * 90 + math.min(near, 160) * 0.5
			local tower = cfn(x, h / 2 - 60, z)
			K.solid(folder, "Tower", "Block", v3(w, h, w), tower, rgb(52, 32, 84):Lerp(rgb(84, 40, 96), hash(i, 5)))
			local tint = ({ CYAN, rgb(255, 70, 190), ORANGE, YELLOW })[placed % 4 + 1]
			K.solid(folder, "Windows", "Block", v3(w + 1, 2.4, w + 1), tower * cfn(0, h / 2 - 7, 0), tint, NEON)
			K.solid(folder, "Windows", "Block", v3(w * 0.22, h * 0.7, w + 1), tower * cfn(w * (hash(i, 6) - 0.5) * 0.5, -h * 0.04, 0), tint:Lerp(DARK, 0.55))
		end
	end
	-- tunnel: square hoops close together
	local hoops = 9
	s.Hoops = {}
	for i = 1, hoops do
		local f = frameAt(lerp(TUNNEL_AT, FINISH - 34, (i - 1) / (hoops - 1)))
		local tint = if i % 2 == 0 then rgb(255, 70, 190) else CYAN
		local depth = (FINISH - 34 - TUNNEL_AT) / (hoops - 1) - 3
		s.Hoops[i] = {
			K.solid(folder, "Hoop", "Block", v3(48, 2, 3), f * cfn(0, 31, 0), tint, NEON),
			K.solid(folder, "Hoop", "Block", v3(2, 30, 3), f * cfn(-24, 15, 0), tint, NEON),
			K.solid(folder, "Hoop", "Block", v3(2, 30, 3), f * cfn(24, 15, 0), tint, NEON),
		}
		if i < hoops then
			local g = frameAt(lerp(TUNNEL_AT, FINISH - 34, (i - 0.5) / (hoops - 1)))
			K.solid(folder, "Tunnel", "Block", v3(50, 2, depth), g * cfn(0, 33, 0), rgb(40, 26, 70))
			K.solid(folder, "Tunnel", "Block", v3(2, 34, depth), g * cfn(-26, 16, 0), rgb(58, 34, 92))
			K.solid(folder, "Tunnel", "Block", v3(2, 34, depth), g * cfn(26, 16, 0), rgb(58, 34, 92))
		end
	end
	-- boost rings: landing, after the loop, middle of the tunnel
	s.RingAt = { LAND + 26, LOOP_END + 30, math.floor((TUNNEL_AT + FINISH) / 2) }
	for i, d in s.RingAt do
		s.Rings[i] = {}
		for k = 1, 10 do
			s.Rings[i][k] = K.newPart(folder, "Ring", "Block", ORANGE)
		end
	end
	s.Speeds = { K.newText(folder, "100 MPH", CYAN, DARK), K.newText(folder, "300 MPH", YELLOW, DARK), K.newText(folder, "999 MPH!!", rgb(255, 110, 60), DARK) }
	-- finish: chequered gate with a sheet of light in it
	local g = frameAt(FINISH)
	s.GateCF = g
	for _, side in { -1, 1 } do
		K.solid(folder, "Gate", "Block", v3(9, 60, 9), g * cfn(side * 29, 24, 0), DARK)
		for k = 0, 5 do
			K.solid(folder, "GateCheck", "Block", v3(if k % 2 == 0 then 9.6 else 4.8, 5, 9.6), g * cfn(side * 29, k * 8 + 2, 0), WHITE)
		end
		table.insert(s.Gate, K.solid(folder, "GateLight", "Block", v3(2.5, 56, 11), g * cfn(side * 23.4, 24, 0), ORANGE, NEON))
	end
	K.solid(folder, "Gate", "Block", v3(76, 20, 9), g * cfn(0, 56, 0), DARK)
	for k = 0, 15 do
		local row = k % 2
		K.solid(folder, "GateCheck", "Block", v3(4.7, 4.7, 9.8), g * cfn((k - 7.5) * 4.72, 63.4 - row * 4.7, 0), WHITE)
	end
	table.insert(s.Gate, K.solid(folder, "GateLight", "Block", v3(48, 2.5, 11), g * cfn(0, 45, 0), ORANGE, NEON))
	table.insert(s.Gate, K.solid(folder, "GateLight", "Block", v3(80, 2, 11), g * cfn(0, 67.5, 0), ORANGE, NEON))
	-- the words of the gate: read while coming, read after passing
	local front, back = K.newText(folder, "FINISH", YELLOW, DARK), K.newText(folder, "WINNER!", YELLOW, DARK)
	K.placeText(front, g * cfn(0, 51.3, 5.2) * rot(0, math.pi, 0), 52, 10, 1)
	K.placeText(back, g * cfn(0, 51.3, -5.2), 52, 10, 1)
	for i = 1, 35 do -- the sheet of light, 7 x 5 tiles, flies to pieces
		s.Sheet[i] = K.newPart(folder, "Sheet", "Block", ORANGE)
	end
	s.GateGlow = K.newCard(folder, "glow", 2)
	s.GateRays = {}
	for i = 1, 16 do
		s.GateRays[i] = K.newCard(folder, "ray", 2)
	end
	for i = 1, 4 do -- waving flags beside the road, each 3 x 3 cloths
		local flag = { Cloth = {} }
		local f = frameAt(FINISH + 22 + math.floor((i - 1) / 2) * 34) * cfn(if i % 2 == 0 then 24 else -24, 0, 0)
		flag.CF = f
		K.solid(folder, "Pole", "Block", v3(1, 34, 1), f * cfn(0, 16, 0), WHITE)
		for k = 1, 9 do
			flag.Cloth[k] = K.newPart(folder, "Cloth", "Block", if k % 2 == 0 then DARK else WHITE, Enum.Material.SmoothPlastic)
		end
		s.Flags[i] = flag
	end
	for i = 1, 20 do
		s.Paper[i] = K.newPart(folder, "Paper", "Block", ({ YELLOW, ORANGE, CYAN, WHITE })[i % 4 + 1], Enum.Material.SmoothPlastic)
	end
	s.Works = {} -- fireworks beside the gate
	for i = 1, 3 do
		s.Works[i] = K.newCard(folder, "glow", 2)
	end

	for i, d in CAR do
		s.Car[i] = K.newPart(folder, "Car", d[1] :: any, d[4] :: any, (d :: any)[5] or Enum.Material.SmoothPlastic)
		s.Car[i].Size = d[2]
	end
	s.Helmet = K.newPart(folder, "Helmet", "Ball", YELLOW, Enum.Material.SmoothPlastic)
	for i = 1, 6 do
		s.Fire[i] = K.newPart(folder, "Fire", "Ellipsoid", YELLOW)
	end
	s.FireSoft = K.newCard(folder, "glow", 2)
	for i = 1, 20 do
		s.Wind[i] = K.newPart(folder, "Wind", "Block", if i % 3 == 0 then ORANGE else K.WHITE)
	end
	for i = 1, 16 do
		s.Skids[i] = K.newPart(folder, "SkidSpark", "Block", YELLOW)
	end
	for i = 1, 14 do -- flames all over the car on its way down
		s.Meteor[i] = K.newPart(folder, "Meteor", "Ellipsoid", ORANGE)
	end
	s.MeteorTail = K.newCard(folder, "ray", 2)
	s.MeteorGlow = K.newCard(folder, "glow", 2)
	-- landing pad with arrows around the crate
	K.solid(folder, "PadRim", "Cylinder", v3(2.4, 66, 66), cfn(0, -3, 0) * K.UPRIGHT, CYAN, NEON)
	K.solid(folder, "LandPad", "Cylinder", v3(3, 60, 60), cfn(0, -2.4, 0) * K.UPRIGHT, ROAD)
	K.solid(folder, "LandPad", "Cylinder", v3(3.2, 22, 22), cfn(0, -2.3, 0) * K.UPRIGHT, WHITE)
	local jump = frameAt(RAMP_END - 4)
	local sign = K.newText(folder, "JUMP!", YELLOW, DARK)
	K.placeText(sign, jump * cfn(0, 30, 0) * rot(0, math.pi, 0), 46, 16, 1)
	K.solid(folder, "LandPad", "Cylinder", v3(12, 34, 34), cfn(0, -9, 0) * K.UPRIGHT, rgb(60, 34, 96))
	s.Arrows = {}
	for i = 1, 16 do
		s.Arrows[i] = K.newPart(folder, "Arrow", "Block", ORANGE)
	end
	return s
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local magic = view.Magic
	local boom = t >= T.APEX
	local on = if flying then 1 else 0
	local flat = view.Aspect < 1
	local road = car(t)
	local gone = driven(t)

	-- the car: tilts into the jump, rolls over once in the air, is parked behind the influencer at the end
	local body = road
	if flying then
		local loops = smooth(span(t, JUMP_OFF + 0.05, JUMP_OFF + 0.85))
		body = road * cfn(0, 2.5, 0) * rot(0, 0, loops * math.pi * 2) * cfn(0, -2.5 + 0.25 * math.sin(t * 60), 0)
	elseif landed then
		body = cfn(-20, -0.6, 17) * rot(0, math.rad(-38), 0)
	end
	-- it is small inside the crate and grows while it jumps out
	local grown = if landed then 0.55 else lerp(0.12, 1, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.55)))
	for i, p in s.Car do
		local rel = CAR[i][3] :: any
		K.put(p, body * (rel.Rotation + rel.Position * grown), (CAR[i][2] :: any) * grown, nil, if flying or landed then 1 else 0)
	end
	K.put(s.Helmet, body * cfn(0, 8.8 * grown, -grown), v3(4.4, 4.4, 4.4) * grown, nil, if flying or landed then 1 else 0)

	-- exhaust fire, longer after every boost
	local power = 0.7
	for i, d in s.RingAt do
		local since = (gone - d) / 300
		if since > 0 then
			power = 0.7 + i * 0.14 + 0.8 * math.max(0, 1 - since * 1.4)
		end
	end
	if t >= T.APEX + 0.1 then
		power = lerp(power, 0.45, span(t, T.APEX + 0.1, T.APEX + 0.3)) + 1.1 * span(t, T.RAYS - 0.15, T.RAYS)
	end
	for i, p in s.Fire do
		local side = if i % 2 == 0 then 1 else -1
		local k = math.ceil(i / 2)
		local len = (5 + k * 4.2) * power * grown * (1 + 0.2 * math.sin(t * 70 + i * 2))
		local w = (4.2 - k * 0.8) * (0.8 + power * 0.25) * grown
		K.put(p, body * cfn(side * 3 * grown, 3.2 * grown, 16 * grown + len * 0.45), v3(w, w, len), ({ rgb(255, 244, 200), YELLOW, rgb(255, 90, 20) })[k], if flying then ({ 0.95, 0.75, 0.55 })[k] else 0)
	end
	K.glow(s.FireSoft, view.Cam, (body * cfn(0, 3.4, 18)).Position, 24 * power * grown, 20 * power * grown, rgb(255, 130, 40), on * 0.6)

	-- boost rings open when the car comes and burst when it is through
	for i, ring in s.Rings do
		local f = frameAt(s.RingAt[i])
		local past = span(gone, s.RingAt[i], s.RingAt[i] + 130)
		local r = 17 + 5 * math.sin(t * 9) * 0.2 + 26 * outCubic(past)
		for k, p in ring do
			local a = k / #ring * math.pi * 2 + t * 3
			K.put(p, f * cfn(0, 13, 0) * rot(0, 0, a) * cfn(0, r, 0), v3(r * 0.56, 3, 3), if k % 2 == 0 then rgb(255, 230, 120) else rgb(255, 110, 20), if flying and gone > s.RingAt[i] - 420 then 1 - past else 0)
		end
	end
	-- speed over the rear wing
	for i, text in s.Speeds do
		local since = gone - s.RingAt[i]
		local pop = span(since, 4, 44)
		local k = lerp(2.2, 1, outBack(pop)) * (1 + i * 0.12) * (if flat then 0.8 else 1)
		local at = (road * cfn(0, 15.5, 8)).Position
		local up = road.UpVector
		local face = CFrame.fromMatrix(at, road.RightVector * -1, up, road.LookVector) -- front side towards the camera behind
		K.placeText(text, face * rot(0, 0, math.rad(if i % 2 == 0 then -5 else 5) + math.sin(t * 40) * 0.02), 21 * k, 5.4 * k, if flying and since > 4 then math.min(1, pop * 3) * (1 - span(since, 175 + i * 15, 220 + i * 15)) else 0)
	end

	-- wind lines beside the road
	local fast = span(speedAt(math.min(t, JUMP_OFF)), 150, 330) * (if flying and t < T.APEX + 0.1 or t > T.RAYS then 1 else 0)
	for i, p in s.Wind do
		local a = hash(i, 21) * math.pi * 1.2 - math.pi * 0.1
		local r = 21 + hash(i, 22) * 9
		local along = (hash(i, 23) * 150 - gone * 0.5) % 150 - 20
		local f = if t < JUMP_OFF then frameAt(gone + along) else road * cfn(0, 0, -along)
		K.put(p, f * cfn(math.cos(a) * r, 4 + math.sin(a) * r * 0.9, 0), v3(0.35, 0.35, 16 + hash(i, 24) * 16), nil, if along + gone < #path - 2 or t >= JUMP_OFF then fast * 0.55 * on else 0)
	end
	-- sparks from the wheels: landing on the road, in the curve, at the finish
	local scratch = math.max(1 - span(t, 4.05, 4.4), if t > 4.3 and t < 4.75 then 0.8 else 0, if t > 5.6 and t < 5.95 then 0.8 else 0)
	for i, p in s.Skids do
		local life = (t * 3.4 + hash(i, 31)) % 1
		local side = if i % 2 == 0 then 1 else -1
		local at = road * cfn(side * (8 + life * 9 * hash(i, 32)), 0.6 + life * (1 - life) * 22 * hash(i, 33), 8 + life * 24)
		local size = 0.9 * (1 - life)
		K.put(p, at, v3(size, size, size * 4), nil, if flying and t > 4.02 then math.min(1, scratch * 2) else 0)
	end

	-- the finish gate
	local g = s.GateCF
	for _, p in s.Gate do
		p.Color = if (math.floor(t * 14) % 2 == 0) and not boom then K.WHITE:Lerp(ORANGE, 0.4) else magic:Lerp(K.WHITE, 0.15)
	end
	local after = t - T.APEX
	for i, p in s.Sheet do
		local col, row = (i - 1) % 7 - 3, math.floor((i - 1) / 7)
		local cf = g * cfn(col * 6.5, 4 + row * 8.6, 0)
		if boom then
			local e = outCubic(math.min(1, after / 1.5))
			local away = v3(col * 5 + (hash(i, 41) - 0.5) * 20, (row - 1) * 7 + hash(i, 42) * 16 - 16 * after * after, -30 - hash(i, 43) * 66)
			cf = g * cfn(v3(col * 6.5, 4 + row * 8.6, 0) + away * e) * rot(after * 3 * (hash(i, 44) - 0.5) + e, after * 4 * hash(i, 45), e * i)
		end
		local k = if boom then 1 - 0.5 * math.min(1, after) else 1
		K.put(p, cf, v3(6.2 * k, 8.2 * k, 0.6), if (i + math.floor(t * 10)) % 3 == 0 then magic:Lerp(K.WHITE, 0.45) else magic, if flying and t > 5.2 then (if boom then (1 - span(after, 0.9, 1.4)) * span((cf.Position - view.Eye).Magnitude, 12, 26) else 0.8) else 0)
	end
	local open = outCubic(span(t, T.APEX, T.APEX + 0.5))
	local fade = 1 - span(t, T.RAYS + 0.3, T.RAYS + 0.9)
	K.placeCard(s.GateGlow, K.Origin * g * cfn(0, 24, 4) * rot(0, 0, 0), 120 + 80 * open, 120 + 80 * open, magic, if flying and boom then 0.75 * fade else 0)
	for i, c in s.GateRays do
		local len = (150 + (i % 2) * 90) * open
		K.placeCard(c, K.Origin * g * cfn(0, 26, 7) * rot(0, 0, i / #s.GateRays * math.pi * 2 + t * 0.4) * cfn(0, len / 2, 0), if i % 2 == 0 then 54 else 30, len, if i % 2 == 0 then magic else magic:Lerp(K.WHITE, 0.4), if flying and boom then 0.85 * fade else 0)
	end
	for n, flag in s.Flags do
		local out = if n % 2 == 0 then 1 else -1
		for k, p in flag.Cloth do
			local col, row = (k - 1) % 3, math.floor((k - 1) / 3)
			local wave = math.sin(t * 9 - col * 1.1 + n) * (0.5 + col * 0.8)
			K.put(p, flag.CF * cfn(out * (3.4 + col * 5.4), 30 - row * 5, wave) * rot(0, math.cos(t * 9 - col * 1.1 + n) * 0.35 * out, 0), v3(5.7, 5, 0.5), nil, if landed then 0 else 1)
		end
	end
	for i, p in s.Paper do
		local fall = (hash(i, 51) + after * (0.3 + hash(i, 52) * 0.25)) % 1
		local at = g * cfn((hash(i, 53) - 0.5) * 70, 56 * (1 - fall), -10 - hash(i, 54) * 90)
		K.put(p, at * rot(t * 4 + i, t * 3, i), v3(2, 0.2, 1.3), if i % 3 == 0 then magic else nil, if flying and boom then fade else 0)
	end
	for i, c in s.Works do
		local u = ((after - i * 0.22) / 0.7) % 1
		local n = math.floor((after - i * 0.22) / 0.7)
		local at = (g * cfn((hash(i + n * 3, 61) - 0.5) * 190, 50 + hash(i + n * 3, 62) * 50, 50)).Position
		K.glow(c, view.Cam, at, 90 * outCubic(u), 90 * outCubic(u), ({ CYAN, rgb(255, 80, 190), YELLOW })[i], if flying and after > i * 0.22 then 0.8 * (1 - u) * fade else 0)
	end

	-- ball of fire on the way down
	local burn = smooth(span(t, 8.75, 9.2)) * on
	for i, p in s.Meteor do
		local life = (t * 2.6 + hash(i, 71)) % 1
		local a = hash(i, 72) * math.pi * 2
		local r = (6 + 5 * hash(i, 73)) * (1 - life * 0.5)
		local size = (13 - life * 8) * burn
		K.put(p, road * cfn(math.cos(a) * r, 4 + math.sin(a) * r * 0.8, -14 + life * 50), v3(size, size, size * 2.2), ({ rgb(255, 110, 20), YELLOW, magic })[i % 3 + 1], if burn > 0.05 then 0.75 * (1 - life * 0.6) else 0)
	end
	K.softLine(s.MeteorTail, view.Cam, (road * cfn(0, 5, -16)).Position, (road * cfn(0, 5, 90)).Position, 44, magic, burn * 0.7)
	K.glow(s.MeteorGlow, view.Cam, (road * cfn(0, 4, -10)).Position, 74, 74, magic:Lerp(ORANGE, 0.4), burn * 0.8)
	for i, p in s.Arrows do -- arrows run towards the crate
		local a = (i % 8) / 8 * math.pi * 2 + (if i > 8 then 0.2 else 0)
		local u = (t * 1.6 + (if i > 8 then 0.5 else 0)) % 1
		K.put(p, cfn(0, -0.6, 0) * rot(0, a, 0) * cfn(0, 0, lerp(27, 6, u)), v3(2 + 4 * (1 - u), 0.6, 3), magic, if t >= T.RAYS and flying then 1 else 0)
	end
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local narrow = if aspect < 1 then 1.3 else 1
	local road = car(t)
	local gone = driven(t)
	-- chase: low over the asphalt, right behind the exhaust; a boost pulls the car ahead for a moment
	local gap = lerp(20, 34, smooth(span(t, T.LAUNCH + 0.1, 4.3))) * narrow
	gap += 12 * smooth(span(t, JUMP_OFF - 0.2, JUMP_OFF + 0.4)) + 6 * smooth(span(t, 5.55, 5.8)) * (1 - smooth(span(t, 6.3, 6.6)))
	local behind = if t < JUMP_OFF then frameAt(gone - gap) else road * cfn(0, 0, gap)
	gap -= 16 * smooth(span(t, 8.9, T.IMPACT))
	if gone < gap then -- still in the jump out of the crate
		behind = path[1] * cfn(0, 0, gap - gone)
	end
	local height = 11
	local up = behind.UpVector
	local pos = behind.Position + up * height
	local inLoop = smooth(span(gone, LOOP_AT - 60, LOOP_AT + 20)) * (1 - smooth(span(gone, LOOP_END - 60, LOOP_END + 20)))
	local look = (road * cfn(0, lerp(16, 6, inLoop), -14)).Position
	-- slow motion: once around the car, the burning gate behind it
	local orbit = (smooth(span(t, T.APEX + 0.02, T.APEX + 0.75)) * 0.44 + 0.1 * span(t, T.APEX + 0.5, T.RAYS - 0.2) + smooth(span(t, T.RAYS - 0.35, T.RAYS + 0.35)) * 0.46) * math.pi * 2
	local around = smooth(span(t, T.APEX, T.APEX + 0.3)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.4)))
	local r = 38 * narrow
	local circle = road * cfn(math.sin(orbit) * r, 7, math.cos(orbit) * r)
	pos = pos:Lerp(circle.Position, around)
	look = look:Lerp((road * cfn(0, 13, 6)).Position, around)
	-- in the air: higher behind the car, the crate comes into view
	local high = smooth(span(t, JUMP_OFF, JUMP_OFF + 0.7))
	pos += v3(0, 30 * high, 0) + road.RightVector * (26 * smooth(span(t, 8.7, 9.4)))
	look = look:Lerp(road.Position:Lerp(v3(0, 0, 0), 0.35), high)
	local start = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.5))
	pos = v3(0, 1.6, -13):Lerp(pos, start)
	look = v3(0, 5.4, 0):Lerp(look, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.35)))
	-- roll so that "up" is away from the road, also upside down in the loop
	local dir = (look - pos).Unit
	if math.abs(dir.Y) > 0.985 then -- never exactly straight up or down
		look += road.RightVector * (look - pos).Magnitude * 0.18
		dir = (look - pos).Unit
	end
	local side = dir:Cross(v3(0, 1, 0)).Unit
	local top = side:Cross(dir)
	local roll = math.atan2(-up:Dot(side), up:Dot(top))
	roll *= start * (1 - around * 0.7) * (1 - high)
	local fov = lerp(46, 78, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6)))
	fov += 10 * smooth(span(t, 5.55, 6.1)) * (1 - smooth(span(t, T.APEX, T.APEX + 0.3)))
	fov -= 12 * around
	return pos, look, fov, roll
end

return Theme
