--!nonstrict
-- Silver Crate, "Going live": the camera gets sucked into the stream. It races through a tunnel of screens behind the
-- LIVE sign while the viewer counter explodes and chat and hearts fly by, up to a giant webcam with a ring light that
-- flashes in the rarity colour. Then the stream glitches and everything is rewound to the start.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb = Color3.fromRGB
local V = Vector3.new
local MATTE = Enum.Material.SmoothPlastic
local DARK, NIGHT = rgb(34, 32, 52), rgb(18, 16, 34)
local RED, PALE = rgb(236, 40, 64), rgb(196, 198, 218)
local SCREENS = { rgb(130, 70, 230), rgb(40, 130, 220), rgb(20, 170, 160), rgb(220, 60, 140), rgb(230, 120, 40), rgb(70, 170, 70) }
local FLAT = CFrame.Angles(0, math.rad(90), 0) -- cylinder facing -Z

local RINGS, STEP, RADIUS = 13, 42, 27 -- rings of six screens
local FIRST = 24 -- z of the first ring
local CAM_Z = 660 -- the webcam at the end of the tunnel
local END_Z = 520 -- where the camera stops in front of it

local Theme = {
	Floor = false,
	Crate = false,
	SkyWall = { rgb(10, 8, 26), rgb(16, 12, 40), rgb(30, 20, 70), rgb(50, 28, 100), rgb(30, 20, 70), rgb(12, 10, 30) },
	SkyRoof = { rgb(6, 5, 18), rgb(8, 7, 22), rgb(10, 8, 26) },
	Ambient = rgb(134, 130, 150),
	Mist = { rgb(20, 16, 44), rgb(26, 20, 54), rgb(32, 24, 64) },
	Disc = rgb(26, 20, 56),
	DiscGlow = rgb(120, 80, 230),
	Back = { rgb(110, 60, 210), rgb(40, 150, 220) },
	Confetti = SCREENS,
	HaloColor = rgb(80, 190, 255),
	Magic = { rgb(120, 200, 255), rgb(170, 110, 255), rgb(255, 70, 90) },
	LaunchFlash = 0.6,
	ApexFlash = 0.8,
	Shakes = { { T.LAUNCH, 1, 0.6 }, { 4.1, 0.4, 0.3 }, { 4.7, 0.5, 0.3 }, { 5.3, 0.6, 0.3 }, { 5.9, 0.8, 0.4 }, { T.APEX, 2, 0.6 }, { T.RAYS, 2.4, 0.5 }, { 8.6, 1, 0.3 }, { 9.2, 1.4, 0.5 } },
	Sounds = {
		{ T.LAUNCH, "IceShatter", 0.9, 1.1 },
		{ T.LAUNCH + 0.05, "Whoosh", 1, 0.7 },
		{ 4.1, "Notify", 0.8, 1 },
		{ 4.4, "Notify", 0.5, 1.3 },
		{ 4.7, "Notify", 0.8, 1.15 },
		{ 5, "Whoosh", 0.7, 1.2 },
		{ 5.3, "Notify", 0.9, 1.3 },
		{ 5.6, "XP", 0.7, 1.2 },
		{ 5.9, "LevelUp", 0.8, 1.2 },
		{ 6.15, "BeamCharge", 0.7, 1.6 },
		{ T.APEX, "Camera", 1, 0.8 },
		{ T.APEX + 0.02, "Boom", 0.8, 1.1 },
		{ T.APEX + 0.1, "WinEpic", 0.7, 1 },
		{ T.APEX + 0.9, "Camera", 0.7, 1.1 },
		{ T.RAYS, "Zap", 1, 0.6 },
		{ T.RAYS + 0.1, "MegaphoneBlast", 0.5, 1.6 },
		{ T.RAYS + 0.35, "Zap", 0.7, 1.1 },
		{ 8.6, "Zap", 0.8, 0.8 },
		{ 9.2, "Whoosh", 1, 1.6 },
		{ 9.45, "Zap", 0.8, 1.4 },
	},
}

-- middle of the tunnel at depth z: it starts straight, swings around and ends straight in front of the webcam
local function axis(z: number): Vector3
	local w = smooth(span(z, 10, 160)) * (1 - smooth(span(z, 440, 580)))
	return V(math.sin(z * 0.017) * 34 * w, 10 + 16 * smooth(span(z, 10, 160)) + math.sin(z * 0.023 + 1) * 18 * w, z)
end
local function camZ(t: number): number
	if t < T.RAYS then
		local u = span(t, T.LAUNCH, T.APEX)
		return lerp(-13, END_Z, u * u * (2.1 - 1.1 * u)) - 26 * smooth(span(t, T.APEX, T.RAYS))
	end
	-- rewind: a jolt back, a short stutter, then all the way
	local u = span(t, T.RAYS, T.IMPACT)
	return lerp(END_Z - 26, -11, smooth(u) + 0.02 * math.sin(u * math.pi * 6) * (1 - u))
end

local COUNTER = { { 3.7, "3 VIEWERS" }, { 4.1, "250 VIEWERS" }, { 4.7, "18,000 VIEWERS" }, { 5.3, "640,000 VIEWERS" }, { 5.9, "5,000,000 VIEWERS!" } }
local CHAT = { "W", "GG", "POG", "NO WAY", "LET'S GO", "LOL", "W W W", "HYPE", "OMG", "CLIP IT", "EZ", "HI MOM", "SHEESH", "GOAT" }
local LAST_CHAT = { { "W", V(-13, 9.5, 14) }, { "GG", V(13.5, 8, 15) }, { "POG", V(-17, 4.2, 17) }, { "NO WAY", V(18.5, 12.5, 20) }, { "HYPE", V(19, 3.6, 18) } }

function Theme.Build(stage: any, folder: Instance): any
	local s: any = { Screens = {}, Chat = {}, Hearts = {}, Last = {}, Ring = {}, Count = {}, Glitch = {}, Flight = {}, Glass = {} }
	-- tunnel of screens
	for ring = 1, RINGS do
		local z = FIRST + (ring - 1) * STEP
		local at = axis(z)
		for k = 0, 5 do
			local id = ring * 10 + k
			local phi = (k + (ring % 2) * 0.5) / 6 * math.pi * 2
			local out = V(math.sin(phi), -math.cos(phi), 0)
			-- the screen looks at the middle of the tunnel and towards the player who comes flying
			local cf = CFrame.new(at + out * (RADIUS + hash(id, 1) * 5)) * CFrame.Angles(0, 0, phi) * CFrame.Angles(math.rad(-52), 0, 0)
			local w, h = 23 + hash(id, 2) * 5, 15 + hash(id, 3) * 4
			local color = SCREENS[(ring + k * 2) % 6 + 1]
			local screen: any = { Color = color, Z = z, Id = id, Bits = {} }
			K.solid(folder, "Frame", "Block", V(w + 2, 1.6, h + 2), cf, DARK)
			-- a picture on it: play button, heart, face or bars. Local x to the side, z up the picture, y towards us
			local function bit(shape: string, size: Vector3, rel: CFrame, c: Color3)
				table.insert(screen.Bits, { Part = K.solid(folder, "Picture", shape, size, cf * CFrame.new(0, 1, 0) * rel, c), Color = c })
			end
			screen.Part = K.solid(folder, "Screen", "Block", V(w, 0.6, h), cf * CFrame.new(0, 0.8, 0), color)
			local kind = id % 4
			if kind == 0 then -- play button
				for half = -1, 1, 2 do
					local p = Instance.new("WedgePart")
					p.Name = "Picture"
					p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
					p.Material = MATTE
					p.Color = PALE
					p.Size = V(0.8, 4.2, 7.6)
					-- tip to the right
					p.CFrame = K.Origin * cf * CFrame.new(0, 1.3, half * 2.1) * CFrame.fromMatrix(Vector3.zero, V(0, half, 0), V(0, 0, half), V(1, 0, 0))
					p.Parent = folder
					table.insert(screen.Bits, { Part = p, Color = PALE })
				end
			elseif kind == 1 then -- face
				for x = -1, 1, 2 do
					bit("Block", V(2.2, 0.7, 3.4), CFrame.new(x * 4, 0.3, 2), NIGHT)
				end
				bit("Block", V(9, 0.7, 2), CFrame.new(0, 0.3, -3.4), NIGHT)
			elseif kind == 2 then -- bars that dance
				for x = -1, 1 do
					bit("Block", V(3.4, 0.7, 5 + hash(id + x, 4) * 6), CFrame.new(x * 5, 0.3, 0), PALE)
				end
			else -- heart
				bit("Block", V(5.4, 0.7, 5.4), CFrame.new(0, 0.3, -0.6) * CFrame.Angles(0, math.rad(45), 0), RED)
				for x = -1, 1, 2 do
					bit("Cylinder", V(0.7, 5.4, 5.4), CFrame.new(x * 1.9, 0.3, 1.3) * K.UPRIGHT, RED)
				end
			end
			table.insert(s.Screens, screen)
		end
		-- light strip around the ring
		for k = 0, 5 do
			local a = (k + 0.5 + (ring % 2) * 0.5) / 6 * math.pi * 2
			local p = K.solid(folder, "Strip", "Block", V(12, 1, 1), CFrame.new(at + V(math.sin(a), -math.cos(a), 0) * (RADIUS + 5)) * CFrame.Angles(0, 0, a), rgb(90, 80, 190), Enum.Material.Neon)
			table.insert(s.Screens, { Part = p, Color = rgb(90, 80, 190), Z = z, Id = ring * 100 + k, Bits = {}, Strip = true })
		end
	end
	-- glass of the first screen, shattered by the launch
	for i = 1, 26 do
		s.Glass[i] = K.newPart(folder, "Glass", "Block", SCREENS[i % 6 + 1], MATTE)
	end
	-- LIVE sign and the counter below it
	s.Live = { K.newPart(folder, "Live", "Block", RED, MATTE), K.newPart(folder, "Live", "Block", PALE, MATTE), K.newPart(folder, "Dot", "Cylinder", PALE, MATTE), K.newText(folder, "LIVE", K.WHITE, rgb(120, 10, 30)) }
	s.Board = { K.newPart(folder, "Board", "Block", NIGHT, MATTE), K.newPart(folder, "Board", "Block", rgb(80, 190, 255), MATTE) }
	for i, c in COUNTER do
		s.Count[i] = K.newText(folder, c[2], if i == #COUNTER then rgb(255, 214, 70) else K.WHITE)
	end
	s.Rewind = K.newText(folder, "<< REWIND", K.WHITE, rgb(20, 12, 36))
	-- chat bubbles: a coloured block, a little tail, the message
	local function bubble(text: string, i: number): any
		return { Body = K.newPart(folder, "Bubble", "Block", SCREENS[i % 6 + 1], MATTE), Tail = K.newPart(folder, "Bubble", "Block", SCREENS[i % 6 + 1], MATTE), Text = K.newText(folder, text, K.WHITE), Wide = 3 + #text * 1.25 }
	end
	for i, text in CHAT do
		s.Chat[i] = bubble(text, i)
	end
	for i, c in LAST_CHAT do
		s.Last[i] = bubble(c[1], i)
	end
	for i = 1, 16 do -- hearts: a turned square and two discs
		s.Hearts[i] = { K.newPart(folder, "Heart", "Block", RED, MATTE), K.newPart(folder, "Heart", "Cylinder", RED, MATTE), K.newPart(folder, "Heart", "Cylinder", RED, MATTE) }
	end
	-- the webcam: body, lens rings, stand; the ring light around it
	local at = axis(CAM_Z)
	s.CamAt = at
	local function cam(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3): any
		return K.solid(folder, name, shape, size, CFrame.new(at) * cf, color)
	end
	cam("Body", "Ellipsoid", V(104, 104, 70), CFrame.new(0, 0, 20), rgb(60, 60, 84))
	cam("Stand", "Cylinder", V(120, 14, 14), CFrame.new(0, -104, 24) * K.UPRIGHT, rgb(60, 60, 84))
	cam("Lens", "Cylinder", V(16, 80, 80), CFrame.new(0, 0, -14) * FLAT, rgb(112, 114, 140))
	cam("Lens", "Cylinder", V(16, 68, 68), CFrame.new(0, 0, -15.4) * FLAT, DARK)
	s.Iris = cam("Iris", "Cylinder", V(16, 52, 52), CFrame.new(0, 0, -16.6) * FLAT, rgb(50, 90, 200))
	s.Pupil = cam("Pupil", "Cylinder", V(16, 28, 28), CFrame.new(0, 0, -17.6) * FLAT, NIGHT)
	cam("Shine", "Cylinder", V(16, 12, 12), CFrame.new(-13, 13, -18.6) * FLAT, PALE)
	cam("Shine", "Cylinder", V(16, 5, 5), CFrame.new(9, -10, -18.6) * FLAT, PALE)
	for i = 1, 28 do
		local a = math.rad(90) - i / 28 * math.pi * 2
		s.Ring[i] = cam("RingLight", "Block", V(12, 17.2, 8), CFrame.new(math.cos(a) * 76, math.sin(a) * 76, 0) * CFrame.Angles(0, 0, a), rgb(74, 74, 100))
	end
	s.Flash = K.newCard(folder, "glow", 1.5)
	s.Rays = {}
	for i = 1, 14 do
		s.Rays[i] = K.newCard(folder, "ray", 1.5)
	end
	for i = 1, 14 do
		s.Glitch[i] = K.newPart(folder, "Glitch", "Block", SCREENS[i % 6 + 1])
	end
	return s
end

local function placeBubble(b: any, cf: CFrame, size: number, alpha: number)
	K.put(b.Body, cf, V(b.Wide * size, 4.6 * size, 0.6), nil, alpha)
	K.put(b.Tail, cf * CFrame.new(-b.Wide * size * 0.3, -2.4 * size, 0.1) * CFrame.Angles(0, 0, math.rad(45)), V(1.8 * size, 1.8 * size, 0.5), nil, alpha)
	K.placeText(b.Text, cf * CFrame.new(0, 0, -0.4), b.Wide * size * 0.94, 4 * size, alpha)
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local flying = t >= T.LAUNCH and t < T.IMPACT
	local rewind = t >= T.RAYS and flying
	local z = camZ(math.clamp(t, T.LAUNCH, T.IMPACT))
	local magic = view.Magic
	local tick = math.floor(t * 15)

	-- screens: hidden in the hammer room, dimmed behind the influencer. The flash of the webcam runs down the tunnel.
	local wave = CAM_Z - 900 * span(t, T.APEX, T.APEX + 0.9)
	for _, m in s.Screens do
		local color = m.Color
		if t >= T.IMPACT then
			color = color:Lerp(magic, 0.25):Lerp(NIGHT, if m.Strip then 0.45 else 0.5)
		elseif t >= T.APEX and m.Z > wave then
			color = if m.Strip then magic else color:Lerp(magic, 0.75):Lerp(K.BLACK, 0.15 + 0.25 * hash(m.Id, 5))
		end
		if rewind and hash(m.Id + tick, 6) > 0.72 then -- broken picture
			color = if hash(m.Id + tick, 7) > 0.5 then rgb(140, 142, 170) else NIGHT
		end
		m.Part.Color = color
		local on = if t < T.LAUNCH then 1 else 0
		if m.Shown ~= on then
			m.Shown = on
			m.Part.Transparency = on
			for _, b in m.Bits do
				b.Part.Transparency = on
			end
		end
	end
	for i, p in s.Glass do
		local u = t - T.LAUNCH
		local a, r = hash(i, 11) * math.pi * 2, 4 + hash(i, 12) * 10
		local size = 1.6 + hash(i, 13) * 2.4
		K.put(p, CFrame.new(math.cos(a) * r * (1 + u * 3), 6 + math.sin(a) * r * (0.5 + u * 3), 6 - 30 * u) * CFrame.Angles(u * 7 + i, u * 5, i), V(size, size * 1.3, 0.2), nil, if u > 0 and u < 0.7 then 1 else 0)
	end

	-- the LIVE sign races ahead of the camera and parks above the webcam at the end
	local ahead = lerp(34, 46, smooth(span(t, 4, 6)))
	local sz = math.min(z + ahead, CAM_Z - 60)
	local park = smooth(span(t, 6.05, T.APEX))
	local signOn = if flying and t > T.LAUNCH + 0.05 and t < T.RAYS + 0.05 then 1 else 0
	local pop = outBack(span(t, T.LAUNCH + 0.05, T.LAUNCH + 0.4))
	local at = (axis(sz) + V(math.sin(t * 3.1) * 2, -6 + math.sin(t * 4.3) * 1.2, 0)):Lerp(s.CamAt + V(0, 38, -56), park)
	local big = lerp(if view.Aspect < 1 then 0.72 else 1, 1.9, park) * pop
	local cf = CFrame.new(at) * CFrame.Angles(0, 0, math.sin(t * 5) * 0.05)
	local blink = math.floor(t * 3) % 2 == 0
	K.put(s.Live[2], cf * CFrame.new(0, 4.6 * big, 0.5), V(25 * big, 10.4 * big, 1), nil, signOn)
	K.put(s.Live[1], cf * CFrame.new(0, 4.6 * big, 0), V(24 * big, 9.4 * big, 1.4), if t >= T.APEX then magic:Lerp(K.BLACK, 0.2) else RED, signOn)
	K.put(s.Live[3], cf * CFrame.new(8 * big, 4.6 * big, -0.5) * FLAT, V(1.2, 4.4 * big, 4.4 * big), if blink then PALE else rgb(150, 24, 40), signOn)
	K.placeText(s.Live[4], cf * CFrame.new(-2.6 * big, 4.5 * big, -0.9), 15 * big, 8.4 * big, signOn)
	-- the counter jumps up in five steps, with a bump each time
	local now = 0
	for i, c in COUNTER do
		if t >= c[1] then
			now = i
		end
	end
	local bump = if now > 0 then lerp(1.45, 1, outCubic(span(t, COUNTER[now][1], COUNTER[now][1] + 0.3))) else 1
	local counterOn = if now > 0 and t < 6.3 then signOn else 0
	local row = cf * CFrame.new(0, -5.2 * big, -0.2)
	K.put(s.Board[2], row * CFrame.new(0, 0, 0.4), V(31 * big, 7 * big, 1), nil, counterOn)
	K.put(s.Board[1], row, V(30 * big, 6.2 * big, 1.2), nil, counterOn)
	for i, c in s.Count do
		K.placeText(c, row * CFrame.new(0, 0, -0.9 - bump), 28 * big * bump, 5.2 * big * bump, if i == now then counterOn else 0)
	end

	-- chat bubbles pop up on both sides of the way; in the rewind they fly by backwards
	for i, b in s.Chat do
		local bz = 58 + i * 31
		local side = if i % 2 == 0 then 1 else -1
		local near = bz - z
		local grow = if rewind then 1 else outBack(span(near, 120, 75))
		local shown = if flying and near > 7 and near < 120 then 1 else 0
		placeBubble(b, CFrame.new(axis(bz) + V(side * (16 + hash(i, 21) * 5), -5 + hash(i, 22) * 17, 0)) * CFrame.Angles(0, 0, side * 0.1 + math.sin(t * 6 + i) * 0.06), 1.5 * grow, shown)
	end
	for i, b in s.Last do -- the chat goes wild around the influencer
		local u = outBack(span(t, T.REVEAL + 0.3 + i * 0.12, T.REVEAL + 0.6 + i * 0.12))
		placeBubble(b, CFrame.new((LAST_CHAT[i][2] :: any) + V(0, math.sin(t * 2 + i) * 0.3, 0)) * CFrame.Angles(0, 0, (if i % 2 == 0 then 1 else -1) * 0.08), 0.72 * u, if u > 0.02 then 1 else 0)
	end
	-- hearts stream up around the sign and past the camera
	for i, h in s.Hearts do
		local life = (t * 0.8 + hash(i, 31)) % 1
		local hz = z + (if rewind then 20 + 90 * life else 110 * (1 - life))
		local a = hash(i, 32) * math.pi * 2
		local r = 18 + hash(i, 33) * 7
		local on = if flying and hz > z + 9 and hz < CAM_Z - 70 and t > 4.2 then 1 else 0
		local size = (2 + hash(i, 34) * 2) * span(life, 0, 0.15)
		local hcf = CFrame.new(axis(hz) + V(math.cos(a) * r, math.sin(a) * r * 0.8 + life * 6, 0)) * CFrame.Angles(0, 0, math.sin(t * 5 + i) * 0.3)
		local c = if t >= T.APEX and i % 2 == 0 then magic else ({ RED, rgb(255, 90, 160) })[i % 2 + 1]
		K.put(h[1], hcf * CFrame.Angles(0, 0, math.rad(45)), V(size, size, 0.6), c, on)
		K.put(h[2], hcf * CFrame.new(-size * 0.354, size * 0.354, 0) * FLAT, V(0.6, size, size), c, on)
		K.put(h[3], hcf * CFrame.new(size * 0.354, size * 0.354, 0) * FLAT, V(0.6, size, size), c, on)
	end

	-- the ring light loads like a progress circle, the lens opens, FLASH
	local load = span(t, 5.5, T.APEX - 0.05) * #s.Ring
	local flash = t >= T.APEX
	for i, p in s.Ring do
		local lit = i <= load
		p.Color = if flash then (if (i + math.floor(t * 10)) % 4 == 0 then magic:Lerp(K.WHITE, 0.5) else magic) elseif lit then PALE else rgb(74, 74, 100)
		p.Transparency = if t < T.LAUNCH or t >= T.IMPACT then 1 else 0
	end
	local open = if flash then outBack(span(t, T.APEX, T.APEX + 0.4)) else 0
	local pupil = lerp(lerp(28, 12, smooth(span(t, 6, T.APEX))), 44, open) + (if flash then math.sin(t * 22) * 1.2 else 0)
	s.Pupil.Size = V(16, pupil, pupil)
	s.Pupil.Color = if flash then magic:Lerp(K.WHITE, 0.35) else NIGHT
	s.Iris.Color = if flash then magic:Lerp(K.BLACK, 0.3) else rgb(50, 90, 200)
	-- second photo flash a moment later
	local shot = math.max(1 - span(t, T.APEX, T.APEX + 0.6), if t >= T.APEX + 0.9 then 1 - span(t, T.APEX + 0.9, T.APEX + 1.3) else 0)
	K.glow(s.Flash, view.Cam, s.CamAt + V(0, 0, -34), 260, 260, magic, if flash and flying then 0.35 + 0.5 * shot else 0)
	for i, c in s.Rays do
		local a = i / #s.Rays * math.pi * 2 + t * 0.35
		local from = s.CamAt + V(math.cos(a) * 84, math.sin(a) * 84, 6)
		K.softLine(c, view.Cam, from, from + V(math.cos(a), math.sin(a), -0.35) * 190 * open, 46, magic, if flying then 0.6 * open else 0)
	end

	-- glitch bars tear through the picture while it rewinds
	local eye = axis(z + 26)
	for i, p in s.Glitch do
		local k = i + tick * 17
		local on = rewind and hash(k, 41) > 0.45
		local up = (hash(k, 42) - 0.5) * 34
		if math.abs(up) < 5 then
			up += 9
		end
		K.put(p, CFrame.new(eye + V((hash(k, 43) - 0.5) * 50, up, 0)), V(8 + hash(k, 44) * 40, 0.4 + hash(k, 45) * 1.6, 0.4), if i % 3 == 0 then magic else SCREENS[(i + tick) % 6 + 1], if on then 0.85 else 0)
	end
	local jerk = if hash(tick, 46) > 0.6 then (hash(tick, 47) - 0.5) * 6 else 0
	K.placeText(s.Rewind, CFrame.new(axis(z + 30) + V(jerk, 1, 0)), if view.Aspect < 1 then 20 else 30, 8, if rewind and t > T.RAYS + 0.35 and hash(tick, 48) > 0.12 then 1 else 0)
end

function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local z = camZ(t)
	local start = V(0, 1.6, -13)
	local on = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.6))
	local pos = start:Lerp(axis(z) + V(0, 0, 0), on)
	pos = V(pos.X, pos.Y, z)
	local look = V(0, 5.4, 0):Lerp(axis(z + 42), on)
	look = look:Lerp(axis(CAM_Z), smooth(span(t, 5.7, 6.4)) * (1 - smooth(span(t, 7.8, 8.4))))
	-- into the bends like a roller coaster, upright at the end
	local bend = (axis(z + 40).X - axis(z).X) * 0.018
	local fov = lerp(46, 84, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.6))) - 14 * smooth(span(t, 5.8, T.APEX)) + 14 * smooth(span(t, T.RAYS, T.RAYS + 0.4))
	if aspect < 1 then -- phones are narrow: look wider at the webcam
		fov += 14 * smooth(span(t, 5.8, T.APEX)) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.4)))
	end
	return pos, look, fov, -bend * on
end

return Theme
