--!nonstrict
-- Influencer Crate, "Paparazzi": a red carpet shoots out of the crate and turns into a rollercoaster above the city. We
-- ride it between photographers and their flashes, straight at a giant camera. It takes THE photo, and the print falls
-- back down with us.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local RED, DARK_RED = rgb(225, 24, 44), rgb(176, 12, 36)
local GOLD = rgb(255, 196, 60)
local NIGHT = rgb(24, 20, 48)
local SEG = 8 -- length of one piece of carpet
local TRACK_END = 464 -- z where the carpet stops
local PEOPLE = 34
local POSTS = 13 -- pairs of velvet rope posts in front of us
local LENS = Vector3.new(0, 232, 540) -- middle of the giant camera
local R = 34 -- radius of its glass
local FACE = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder into a disc that looks at us

local Theme = {
	Floor = false,
	Crate = false,
	Use = { Stars = true },
	SkyWall = { rgb(14, 10, 40), rgb(26, 14, 62), rgb(74, 22, 86), rgb(168, 38, 84), rgb(60, 18, 58), rgb(20, 12, 40) },
	SkyRoof = { rgb(6, 5, 20), rgb(9, 7, 28), rgb(14, 10, 40) },
	Ambient = rgb(150, 124, 152),
	Mist = { rgb(26, 16, 48), rgb(38, 18, 58), rgb(54, 22, 66) },
	Disc = rgb(62, 12, 34),
	DiscGlow = rgb(255, 70, 90),
	Back = { rgb(150, 24, 48), rgb(255, 190, 80) },
	Confetti = { rgb(255, 60, 80), rgb(255, 205, 90), rgb(255, 255, 255) },
	Magic = { rgb(255, 120, 130), rgb(255, 60, 80), rgb(255, 190, 70) },
	LaunchFlash = 0.7,
	ApexFlash = 0.95, -- this one IS the camera flash
	Shakes = { { T.LAUNCH, 0.9, 0.7 }, { T.LAUNCH + 1.35, 0.4, 0.4 }, { T.APEX, 1.3, 0.5 }, { T.RAYS - 0.6, 0.4, 0.3 }, { T.RAYS, 0.5, 0.5 } },
	Sounds = {
		{ T.LAUNCH, "Boom", 0.8, 1 },
		{ T.LAUNCH + 0.05, "RocketLaunch", 0.7, 1.2 },
		{ T.LAUNCH + 0.5, "Camera", 0.6, 1 },
		{ T.LAUNCH + 0.8, "Camera", 0.5, 1.15 },
		{ T.LAUNCH + 1.1, "Whoosh", 0.8, 0.9 },
		{ T.LAUNCH + 1.3, "Camera", 0.6, 0.95 },
		{ T.LAUNCH + 1.6, "Camera", 0.5, 1.2 },
		{ T.LAUNCH + 1.9, "Whoosh", 0.8, 1.1 },
		{ T.LAUNCH + 2.1, "Camera", 0.6, 1.05 },
		{ T.APEX - 0.3, "Lock", 0.8, 0.8 },
		{ T.APEX, "Camera", 1, 0.55 },
		{ T.APEX + 0.02, "Explosion", 0.7, 1.2 },
		{ T.APEX + 0.1, "WinEpic", 0.7, 0.9 },
		{ T.RAYS - 0.65, "Unlock", 0.8, 0.7 },
		{ T.RAYS, "Whoosh", 1, 0.7 },
		{ T.RAYS + 0.8, "Whoosh", 0.8, 0.9 },
		{ T.RAYS + 1.2, "JumpLaunch", 0.8, 0.8 },
	},
}

----------------------------------------------------------------------
-- The track
----------------------------------------------------------------------
-- { z, height, sideways }: smooth hills between these points
local HILLS = { { -40, 0.1, 0 }, { 40, 0.1, 0 }, { 158, 74, 26 }, { 236, 50, -26 }, { 400, 204, 0 }, { 900, 204, 0 } }
local function track(z: number): Vector3
	for i = 1, #HILLS - 1 do
		local a, b = HILLS[i], HILLS[i + 1]
		if z <= b[1] then
			local u = smooth(span(z, a[1], b[1]))
			return Vector3.new(lerp(a[3], b[3], u), lerp(a[2], b[2], u), z)
		end
	end
	return Vector3.new(0, 204, z)
end
-- frame on the track: -Z is forward, Y is out of the carpet, leaning into the curves
local function rail(z: number): CFrame
	local p, q = track(z), track(z + 1)
	local bend = (track(z + 14).X - 2 * p.X + track(z - 14).X) * 0.09
	return CFrame.lookAt(p, q) * CFrame.Angles(0, 0, math.clamp(bend, -0.38, 0.38))
end
-- how far our ride is and where the carpet still rolls out in front of it
local function rideZ(t: number): number
	local u = span(t, T.LAUNCH, T.APEX + 0.25)
	return lerp(-13, 404, lerp(u, smooth(u), 0.8))
end
local function rollZ(t: number): number
	return math.min(TRACK_END, rideZ(t) + 12 + 80 * smooth(span(t, T.LAUNCH, T.LAUNCH + 0.9)))
end

-- the finished photo: slides out of the camera, then flutters down to the crate next to the track
local function photo(t: number): (CFrame, number)
	local out = outCubic(span(t, T.RAYS - 0.65, T.RAYS - 0.2))
	local u = span(t, T.RAYS, T.IMPACT)
	local fall = lerp(u, u * u, 0.55)
	local from = LENS + Vector3.new(0, lerp(-34, -88, out), -27)
	local at = from:Lerp(Vector3.new(0, 11, 0), fall) + Vector3.new(74 * math.sin(math.pi * u ^ 0.7), 34 * math.sin(math.pi * u) * (1 - u), 0)
	local swing = smooth(span(u, 0, 0.15)) * (1 - smooth(span(u, 0.8, 1)))
	return CFrame.new(at) * CFrame.Angles(0.35 * swing * math.sin(t * 7), 0.75 * swing * math.sin(t * 6 + 1), 0.45 * swing * math.sin(t * 5.2)), lerp(1, 0.42, smooth(u))
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Carpet = {}, Posts = {}, People = {}, Blades = {}, Rays = {}, Photo = {}, Gates = {}, Signs = {}, Strobes = {} }
	-- the city at night
	K.solid(folder, "Street", "Block", Vector3.new(1500, 2, 1700), CFrame.new(0, -2.8, 300), NIGHT)
	for i = 1, 40 do
		local side = if i % 2 == 0 then 1 else -1
		local z = 40 + i * 21
		local x = side * (135 + hash(i, 1) * 140)
		local w, h = 34 + hash(i, 2) * 34, 50 + hash(i, 3) * 150
		local cf = CFrame.new(x, h / 2 - 2, z) * CFrame.Angles(0, (hash(i, 4) - 0.5) * 0.5, 0)
		K.solid(folder, "Tower", "Block", Vector3.new(w, h, w), cf, rgb(44, 32, 84):Lerp(rgb(84, 36, 96), hash(i, 5)))
		local lit = ({ rgb(255, 196, 96), rgb(255, 110, 150), rgb(110, 190, 255) })[i % 3 + 1]
		for k = 1, 2 do -- columns of windows on the side we come from
			K.solid(folder, "Windows", "Block", Vector3.new(w * 0.14, h * (0.4 + 0.4 * hash(i + k, 6)), 1), cf * CFrame.new((k - 1.5) * w * 0.5, h * 0.06, -w / 2), lit:Lerp(NIGHT, 0.25), Enum.Material.Neon)
		end
	end
	-- carpet with a golden border
	for i = 1, math.floor((TRACK_END + 48) / SEG) do
		local z = i * SEG - 48
		local a, b = track(z), track(z + SEG)
		local cf = rail(z + SEG / 2)
		cf = cf - cf.Position + (a + b) / 2
		local len = (b - a).Magnitude + 1
		s.Carpet[i] = {
			Z = z,
			CF = cf,
			Red = K.newPart(folder, "Carpet", "Block", if i % 2 == 0 then RED else RED:Lerp(DARK_RED, 0.55), Enum.Material.SmoothPlastic),
			Gold = K.newPart(folder, "Border", "Block", GOLD, Enum.Material.SmoothPlastic),
			Len = len,
		}
	end
	s.Roll = K.newPart(folder, "Roll", "Cylinder", rgb(240, 40, 60), Enum.Material.SmoothPlastic)
	s.RollEnds = K.newPart(folder, "RollEnds", "Cylinder", GOLD, Enum.Material.SmoothPlastic)
	s.RollGlow = K.newCard(folder, "glow", 2)
	for i = 1, POSTS * 2 do
		s.Posts[i] = {
			Post = K.newPart(folder, "Post", "Block", GOLD, Enum.Material.SmoothPlastic),
			Top = K.newPart(folder, "PostTop", "Ball", rgb(255, 224, 130), Enum.Material.SmoothPlastic),
			Rope = K.newPart(folder, "Rope", "Cylinder", rgb(150, 10, 50), Enum.Material.SmoothPlastic),
		}
	end
	-- golden gates across the track
	for i, z in { 74, 132, 196, 268, 336 } do
		local cf = rail(z)
		for _, side in { -1, 1 } do
			table.insert(s.Gates, { Z = z, P = K.newPart(folder, "Gate", "Block", GOLD, Enum.Material.SmoothPlastic), CF = cf * CFrame.new(side * 12, 9, 0), Size = Vector3.new(2.4, 20, 2.4) })
			table.insert(s.Gates, { Z = z, P = K.newPart(folder, "GateLight", "Block", rgb(255, 150, 170)), CF = cf * CFrame.new(side * 10.6, 9, -0.6), Size = Vector3.new(0.5, 18, 1) })
		end
		table.insert(s.Gates, { Z = z, P = K.newPart(folder, "Gate", "Block", GOLD, Enum.Material.SmoothPlastic), CF = cf * CFrame.new(0, 20, 0), Size = Vector3.new(29, 3.4, 3) })
		table.insert(s.Gates, { Z = z, P = K.newPart(folder, "GateBoard", "Block", DARK_RED, Enum.Material.SmoothPlastic), CF = cf * CFrame.new(0, 24, 0), Size = Vector3.new(20, 6, 2) })
		s.Signs[i] = { Z = z, T = K.newText(folder, ({ "SMILE!", "OVER HERE!", "WOW!", "ONE MORE!", "LOOK UP!" })[i], rgb(255, 240, 200)), CF = cf * CFrame.new(0, 24, 1.3) * CFrame.Angles(0, math.pi, 0) }
	end
	-- photographers
	local suits = { rgb(40, 60, 150), rgb(30, 130, 130), rgb(120, 50, 160), rgb(60, 60, 80), rgb(200, 90, 40) }
	local skin = { rgb(250, 205, 165), rgb(190, 130, 90), rgb(120, 80, 60) }
	local hair = { rgb(60, 36, 24), rgb(240, 190, 80), rgb(30, 26, 36), rgb(200, 60, 60) }
	for i = 1, PEOPLE do
		s.People[i] = {
			Body = K.newPart(folder, "Body", "Block", suits[i % #suits + 1], Enum.Material.SmoothPlastic),
			Head = K.newPart(folder, "Head", "Block", skin[i % #skin + 1], Enum.Material.SmoothPlastic),
			Hair = K.newPart(folder, "Hair", "Block", hair[i % #hair + 1], Enum.Material.SmoothPlastic),
			Cam = K.newPart(folder, "Camera", "Block", rgb(34, 34, 44), Enum.Material.SmoothPlastic),
			Lens = K.newPart(folder, "Lens", "Cylinder", rgb(110, 190, 230), Enum.Material.SmoothPlastic),
			Stand = K.newPart(folder, "Stand", "Block", rgb(58, 40, 96), Enum.Material.SmoothPlastic),
			Flash = K.newCard(folder, "glow", 2),
		}
	end
	-- the giant camera
	local at = CFrame.new(LENS)
	local cream, body = rgb(206, 186, 164), rgb(196, 30, 52)
	K.solid(folder, "CamBody", "Block", Vector3.new(168, 88, 44), at * CFrame.new(0, 4, 0), body)
	K.solid(folder, "CamLip", "Block", Vector3.new(180, 34, 58), at * CFrame.new(0, -48, -3), cream)
	K.solid(folder, "CamSlot", "Block", Vector3.new(66, 5, 60), at * CFrame.new(0, -62, -4), rgb(30, 24, 36))
	K.solid(folder, "CamTop", "Block", Vector3.new(120, 26, 38), at * CFrame.new(0, 58, 2), cream)
	K.solid(folder, "CamButton", "Cylinder", Vector3.new(10, 20, 20), at * CFrame.new(72, 52, 0) * K.UPRIGHT, GOLD)
	K.solid(folder, "CamFinder", "Block", Vector3.new(24, 16, 6), at * CFrame.new(-42, 58, -20), rgb(40, 60, 90))
	s.Bulb = K.solid(folder, "CamBulb", "Block", Vector3.new(44, 18, 6), at * CFrame.new(20, 58, -20), rgb(255, 250, 235))
	for i, c in { rgb(255, 80, 80), rgb(255, 170, 50), rgb(255, 230, 80), rgb(90, 210, 120), rgb(80, 150, 255) } do
		K.solid(folder, "CamStripe", "Block", Vector3.new(5, 34, 2), at * CFrame.new(-78 + i * 5, -48, -33), c)
	end
	K.solid(folder, "LensRim", "Cylinder", Vector3.new(20, R * 2 + 26, R * 2 + 26), at * CFrame.new(0, 2, -26) * FACE, cream)
	K.solid(folder, "LensTube", "Cylinder", Vector3.new(24, R * 2 + 14, R * 2 + 14), at * CFrame.new(0, 2, -27) * FACE, rgb(38, 36, 50))
	s.Glass = K.solid(folder, "LensGlass", "Cylinder", Vector3.new(24, R * 2, R * 2), at * CFrame.new(0, 2, -28.5) * FACE, rgb(40, 90, 170), Enum.Material.Neon)
	s.Inner = K.solid(folder, "LensInner", "Cylinder", Vector3.new(24, R, R), at * CFrame.new(0, 2, -29.2) * FACE, rgb(16, 22, 60))
	s.Shine = K.newPart(folder, "Shine", "Ellipsoid", rgb(230, 245, 255), Enum.Material.SmoothPlastic)
	for i = 1, 8 do
		s.Blades[i] = K.newPart(folder, "Blade", "Block", if i % 2 == 0 then rgb(56, 54, 72) else rgb(76, 74, 94), Enum.Material.SmoothPlastic)
	end
	s.BigGlow = K.newCard(folder, "glow", 1.5)
	s.Pop = K.newCard(folder, "glow", 2)
	for i = 1, 16 do
		s.Rays[i] = K.newCard(folder, "ray", 1.5)
	end
	-- searchlights of the show
	for i = 1, 6 do
		s.Strobes[i] = K.newCard(folder, "ray", 1)
	end
	-- the print
	local ph = s.Photo
	ph.Paper = K.newPart(folder, "Paper", "Block", rgb(246, 240, 228), Enum.Material.SmoothPlastic)
	ph.Back = K.newPart(folder, "PaperBack", "Block", rgb(44, 40, 52), Enum.Material.SmoothPlastic)
	ph.Picture = K.newPart(folder, "Picture", "Block", K.WHITE)
	ph.Head = K.newPart(folder, "WhoHead", "Block", rgb(18, 12, 30), Enum.Material.SmoothPlastic)
	ph.Body = K.newPart(folder, "WhoBody", "Block", rgb(18, 12, 30), Enum.Material.SmoothPlastic)
	ph.Mark = K.newText(folder, "?", K.WHITE)
	ph.Glow = K.newCard(folder, "glow", 2)
	return s
end

----------------------------------------------------------------------
-- Update
----------------------------------------------------------------------
local function person(p: any, cf: CFrame, view: any, flash: number, tall: number)
	-- cf: feet, front side -Z
	K.put(p.Body, cf * CFrame.new(0, 2.4, 0), Vector3.new(3.4, 4.8, 2))
	K.put(p.Head, cf * CFrame.new(0, 6.1, 0), Vector3.new(2.6, 2.6, 2.6))
	K.put(p.Hair, cf * CFrame.new(0, 7.5, 0.3), Vector3.new(3, 1, 3))
	K.put(p.Cam, cf * CFrame.new(0, 5.9, -2), Vector3.new(2.9, 1.8, 1.2))
	K.put(p.Lens, cf * CFrame.new(0, 5.8, -2.9) * FACE, Vector3.new(1, 1.4, 1.4))
	K.put(p.Stand, cf * CFrame.new(0, -tall / 2, 0), Vector3.new(6, tall, 6))
	local size = if view.Reveal > -2.5 then 7 * flash else 24 * flash -- small behind the influencer
	K.glow(p.Flash, view.Cam, (cf * CFrame.new(0.9, 7, -3)).Position, size, size, K.WHITE, flash)
end
-- 0..1, short pops at irregular moments
local function flashOf(i: number, t: number, rate: number): number
	local beat = t * rate + hash(i, 31)
	local k = math.floor(beat)
	return if hash(i * 7 + k, 32) > 0.3 then (1 - span(beat - k, 0, 0.7)) ^ 1.5 else 0
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local landed = t >= T.IMPACT
	local shot = t >= T.APEX
	local me, tip = rideZ(t), rollZ(t)

	-- carpet: every piece slaps down when the roll passes it; the first pieces stay under the influencer
	for _, c in s.Carpet do
		local on = if landed then c.Z < 60 else t >= T.LAUNCH and c.Z < tip and c.Z > -14
		local cf = if landed then c.CF - Vector3.new(0, 0.42, 0) else c.CF -- flat under the magic circle
		K.put(c.Red, cf, Vector3.new(15, 0.7, c.Len), nil, if on then 1 else 0)
		K.put(c.Gold, cf * CFrame.new(0, -0.25, 0), Vector3.new(17, 0.7, c.Len), nil, if on then 1 else 0)
	end
	local rolling = if flying and tip < TRACK_END then 1 else 0
	local fat = lerp(11, 4, span(tip, 0, TRACK_END))
	local at = rail(tip) * CFrame.new(0, fat / 2, 0) * CFrame.Angles(-tip * 0.3, 0, 0)
	K.put(s.Roll, at, Vector3.new(15, fat, fat), nil, rolling)
	K.put(s.RollEnds, at, Vector3.new(16.5, fat * 0.6, fat * 0.6), nil, rolling)
	K.glow(s.RollGlow, view.Cam, at.Position, 60, 60, rgb(255, 120, 90), rolling * 0.45)

	-- velvet ropes rush past
	for i, p in s.Posts do
		local side = if i % 2 == 0 then 1 else -1
		local z = (math.floor(me / 16) + math.ceil(i / 2) - 1) * 16
		if landed then
			z = -8 + math.ceil(i / 2) * 9
		end
		local on = if z > 4 and (landed and z < 46 or flying and z < tip - 4) and (landed or t < T.RAYS + 0.4) then 1 else 0
		local cf = rail(z)
		K.put(p.Post, cf * CFrame.new(side * 9.6, 2.6, 0), Vector3.new(0.8, 5.2, 0.8), nil, on)
		K.put(p.Top, cf * CFrame.new(side * 9.6, 5.5, 0), Vector3.new(1.7, 1.7, 1.7), nil, on)
		local a, b = (cf * CFrame.new(side * 9.6, 4.4, 0)).Position, (rail(z + (if landed then 9 else 16)) * CFrame.new(side * 9.6, 4.4, 0)).Position
		K.line(p.Rope, a, b, 0.7, rgb(190, 20, 60), if b.Z < tip or landed then on else 0)
	end

	-- gates pop up in front of the roll
	for _, g in s.Gates do
		local up = outBack(span(tip, g.Z - 20, g.Z + 30))
		K.put(g.P, g.CF, g.Size * math.max(up, 0.05), nil, if flying and t < T.RAYS and tip > g.Z - 20 and me < g.Z + 10 then 1 else 0)
	end
	for _, g in s.Signs do
		K.placeText(g.T, g.CF, 19, 5.4, if flying and tip > g.Z + 25 and me < g.Z then 1 else 0)
	end

	-- photographers on both sides of the ride, later a crowd behind the influencer
	for i, p in s.People do
		local side = if i % 2 == 0 then 1 else -1
		local k = math.ceil(i / 2)
		if landed then
			local x = side * (12 + (k % 9) * 5.2 + hash(i, 33) * 2)
			local row = if k > 9 then 1 else 0
			person(p, CFrame.new(x, row * 3, 27 + row * 7) * CFrame.Angles(0, side * 0.25, 0), view, 0.8 * flashOf(i, t, 0.9), 5)
		else
			local gap = 13
			local n = PEOPLE / 2
			local z = me + 4 + (k * gap - me) % (n * gap) -- wraps around: who falls behind us comes back in front
			local lane = k % 2
			if flying and z < tip + 30 and z > 14 and z < TRACK_END + 10 and t < T.RAYS + 0.12 then
				local cf = rail(z) * CFrame.new(side * (15 + lane * 7), lane * 2.6, 0) * CFrame.Angles(0, side * 0.9 + math.pi * 0, 0)
				local hop = math.abs(math.sin(t * 9 + i)) * 0.8
				-- front side towards the riders
				person(p, cf * CFrame.new(0, hop, 0) * CFrame.Angles(0, math.pi, 0), view, flashOf(i, t, 2.6) * span(z, me + 14, me + 40) * (if shot then 0.6 else 1), 5)
			else
				for name, q in p do
					if name == "Flash" then
						K.placeCard(q, K.Origin, 0, 0, K.WHITE, 0)
					else
						K.hide(q)
					end
				end
			end
		end
	end

	-- the giant camera: aims, shutter closes, FLASH, the glass is full of the rarity colour
	local close = smooth(span(t, T.APEX - 0.4, T.APEX - 0.08)) * (1 - outCubic(span(t, T.APEX, T.APEX + 0.3)))
	local lensCF = CFrame.new(LENS + Vector3.new(0, 2, -41.6))
	local hole = R * (1 - close * 0.97)
	for i, p in s.Blades do
		local w = R - hole
		K.put(p, lensCF * CFrame.new(0, 0, i % 2 * 0.3) * CFrame.Angles(0, 0, i / 8 * math.pi * 2 + close * 1.2) * CFrame.new(hole + w / 2, 0, 0), Vector3.new(math.max(w, 0.1), R * 0.86, 0.8), nil, if w > 0.4 and flying then 1 else 0)
	end
	s.Glass.Color = if landed then rgb(24, 40, 90) elseif shot then view.Magic else rgb(50, 110, 200):Lerp(view.Magic, 0.5 * span(t, T.APEX - 1, T.APEX - 0.4))
	s.Inner.Color = if shot and not landed then view.Magic:Lerp(K.WHITE, 0.25) else rgb(16, 22, 60)
	s.Inner.Material = if shot and not landed then Enum.Material.Neon else Enum.Material.SmoothPlastic
	K.put(s.Shine, lensCF * CFrame.new(R * 0.42, R * 0.45, 0.3) * CFrame.Angles(0, 0, -0.7), Vector3.new(18, 9, 1), nil, if close < 0.1 and t < T.IMPACT and not shot then 1 else 0)
	s.Bulb.Material = if shot and t < T.APEX + 0.9 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local burst = if shot and not landed then 1 else 0
	local pop = 1 - span(t, T.APEX, T.APEX + 0.7)
	K.glow(s.Pop, view.Cam, LENS + Vector3.new(20, 58, -46), 420 * pop, 420 * pop, K.WHITE, burst * pop)
	K.placeCard(s.BigGlow, K.Origin * CFrame.new(LENS + Vector3.new(0, 0, 60)), 760, 760, view.Magic, burst * 0.8)
	for i, c in s.Rays do
		local len = 520 * outCubic(span(t, T.APEX, T.APEX + 0.6))
		K.placeCard(c, K.Origin * CFrame.new(LENS + Vector3.new(0, 0, 50)) * CFrame.Angles(0, 0, i / #s.Rays * math.pi * 2 + t * 0.35) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 110 else 60, len, if i % 2 == 0 then view.Magic else view.Magic:Lerp(GOLD, 0.6), burst * 0.6)
	end
	for i, c in s.Strobes do
		local side = if i % 2 == 0 then 1 else -1
		local from = Vector3.new(side * (70 + i * 8), 0, 60 + i * 70)
		local lean = side * -0.15 + 0.45 * math.sin(t * 1.6 + i * 1.9)
		K.softLine(c, view.Cam, from, from + Vector3.new(lean * 260, 300, 60), 46, if i % 3 == 0 then rgb(255, 120, 160) else rgb(255, 224, 180), if landed then 0.15 elseif flying then 0.5 else 0)
	end

	-- the print
	local cf, k = photo(t)
	local on = if t >= T.RAYS - 0.65 and flying then 1 else 0
	local ph = s.Photo
	K.put(ph.Paper, cf, Vector3.new(50, 60, 1.6) * k, nil, on)
	K.put(ph.Back, cf * CFrame.new(0, 0, 0.7 * k), Vector3.new(48, 58, 1.4) * k, nil, on)
	K.put(ph.Picture, cf * CFrame.new(0, 5 * k, -0.6 * k), Vector3.new(42, 42, 1) * k, view.Magic, on)
	K.put(ph.Head, cf * CFrame.new(0, 9 * k, -1 * k), Vector3.new(16, 16, 1) * k, nil, on)
	K.put(ph.Body, cf * CFrame.new(0, -7.5 * k, -1 * k), Vector3.new(28, 17, 1) * k, nil, on)
	K.placeText(ph.Mark, cf * CFrame.new(0, 1 * k, -2 * k), 34 * k, 34 * k, on)
	K.glow(ph.Glow, view.Cam, (cf * CFrame.new(0, 0, 14)).Position, 130 * k, 130 * k, view.Magic, on * smooth(span(t, T.RAYS, T.RAYS + 0.3)) * 0.8)
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local z = rideZ(t)
	local tall = math.max(0, 1 - aspect)
	local into = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7))
	local cf = rail(z)
	local pos = (cf * CFrame.new(0, 7.5, 0)).Position
	local look = track(z + lerp(20, 40, into)) + Vector3.new(0, 6, 0)
	pos = Vector3.new(0, 1.6, -13 + (z + 13)):Lerp(pos, into)
	look = Vector3.new(0, 5.4, 0):Lerp(look, smooth(span(t, T.LAUNCH, T.LAUNCH + 0.35)))
	-- stop in front of the giant camera
	local aim = smooth(span(t, T.APEX - 1.1, T.APEX - 0.1))
	pos += Vector3.new(0, 10, -tall * 90) * aim
	look = look:Lerp(LENS + Vector3.new(0, -14, 0), aim)
	local _, _, _, r00, r01, r02, r10, r11 = cf:GetComponents()
	local roll = math.atan2(r10, r11) * (1 - aim)
	-- fall in front of the print and look back at it
	local down = smooth(span(t, T.RAYS - 0.1, T.RAYS + 0.5))
	if down > 0 then
		local ph, k = photo(t)
		local p = ph.Position
		pos = pos:Lerp(p + Vector3.new(-10 * math.sin(t * 2), 12 * k, -lerp(92, 40, span(t, T.RAYS, T.IMPACT)) * (1 + tall * 0.7)), down)
		look = look:Lerp(p + Vector3.new(0, 2, 0), down)
		roll = 0.3 * math.sin(span(t, T.RAYS, T.IMPACT) * math.pi * 2) * down
	end
	return pos, look, lerp(46, 78, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6))), roll
end

return Theme
