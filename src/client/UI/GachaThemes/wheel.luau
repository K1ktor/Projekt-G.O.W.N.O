--!nonstrict
-- Wheel of fortune (not a crate: UI/TradeUpWheel plays it when the wheel lands on an influencer the player has not got),
-- "The wheel tears loose": the 2D wheel becomes a real one, rips off its stand and tumbles up through burning hoops,
-- lies flat in the sky like a UFO until the giant red pointer stabs it and it stops dead. Then the winning field opens
-- like a trapdoor and somebody falls out of it, all the way down onto the podium.
local K = require(script.Parent.Parent.GachaKit)
local T = K.Times
local span, smooth, outCubic, outBack, lerp, hash = K.span, K.smooth, K.outCubic, K.outBack, K.lerp, K.hash

local rgb, V3, turnBy = Color3.fromRGB, Vector3.new, CFrame.Angles
local PLASTIC = Enum.Material.SmoothPlastic
local TAU = math.pi * 2

-- The wheel in its own frame: the front is -Z, the pointer sits at the top (+Y), +angle = clockwise for the viewer
local R = 10.5 -- of the fields
local RIM = 12.2 -- with the rim
local HUB = 2.7
local FACE = -1.5 -- front side of the fields
local HOME = V3(0, 13.6, 25) -- where it stands at first
local TOP = 240 -- height of the climax
local HOOPS = { 74, 128, 182 } -- heights of the burning hoops
local HOOP_R, HOOP_PARTS = 21, 16
local COINS = 56
local HOST_DIST = RIM / 0.83 / math.tan(math.rad(25))
local DROP = T.RAYS + 0.12 -- somebody falls out of the open field

local GOLD, GOLD2, RED, CREAM = rgb(255, 196, 40), rgb(222, 140, 20), rgb(214, 28, 62), rgb(255, 244, 205)
local DARK = rgb(20, 10, 40)
local PARTY = { rgb(255, 70, 150), rgb(60, 200, 255), rgb(255, 205, 60), rgb(150, 90, 255), rgb(70, 230, 140) }

local Theme = {
	HostCam = CFrame.fromMatrix(V3(0, HOME.Y + 1, HOME.Z - HOST_DIST), V3(-1, 0, 0), V3(0, 1, 0), V3(0, 0, -1)),
	HostFov = 50,
	Floor = false,
	Crate = false,
	SkyWall = { rgb(24, 12, 66), rgb(40, 16, 92), rgb(92, 26, 130), rgb(190, 50, 140), rgb(84, 24, 104), rgb(38, 14, 70) },
	SkyRoof = { rgb(14, 8, 44), rgb(18, 9, 52), rgb(24, 12, 66) },
	Ambient = rgb(160, 144, 168),
	Disc = rgb(40, 14, 70),
	DiscGlow = rgb(255, 170, 60),
	Confetti = PARTY,
	Use = { Mist = false, Halo = false, Back = false, Circle = false }, -- the wheel itself is the halo
	Magic = { rgb(80, 200, 255), rgb(255, 90, 200), rgb(255, 205, 60) },
	LaunchFlash = 0.6,
	Shakes = { { T.LAUNCH, 1.4, 0.8 }, { 4.45, 0.5, 0.35 }, { 4.95, 0.5, 0.35 }, { 5.45, 0.6, 0.35 }, { T.APEX, 2.4, 0.7 }, { T.APEX + 0.7, 0.35, 0.7 }, { T.RAYS, 1.3, 0.8 } },
	Sounds = {
		{ T.LAUNCH, "Smash", 1, 0.8 },
		{ T.LAUNCH, "RocketLaunch", 1, 0.8 },
		{ T.LAUNCH + 0.35, "Coins", 0.7, 0.9 },
		{ 4.4, "Firework", 0.6, 1 },
		{ 4.9, "Firework", 0.6, 1.12 },
		{ 5.4, "Firework", 0.7, 1.25 },
		{ 6.05, "Whoosh", 1, 0.7 },
		{ T.APEX, "HeavyHit", 1, 0.7 },
		{ T.APEX, "RebirthBoom", 0.9, 0.9 },
		{ T.APEX + 0.7, "Lock", 0.6, 1.2 },
		{ T.APEX + 0.95, "Lock", 0.7, 1.35 },
		{ T.APEX + 1.2, "Lock", 0.8, 1.5 },
		{ T.RAYS, "Smash", 0.9, 1.1 },
		{ T.RAYS + 0.05, "Cash", 1, 0.9 },
		{ T.RAYS + 0.4, "Coins", 0.8, 1.1 },
		{ T.RAYS + 0.5, "JumpLaunch", 0.9, 0.7 },
	},
}

----------------------------------------------------------------------
-- Where things are at time t
----------------------------------------------------------------------
-- narrow screens: everything that has to be seen as a whole moves away
local function far(aspect: number): number
	return math.clamp(0.95 / aspect, 1, 1.75)
end

-- 0..1 way up
local function climb(t: number): number
	return smooth(span(t, T.LAUNCH, T.APEX - 0.25)) ^ 0.82
end
local function wheelAt(t: number, aspect: number): Vector3
	local u = climb(t)
	local z = HOME.Z + HOST_DIST * (far(aspect) - 1)
	return V3(0, lerp(HOME.Y, TOP, u), lerp(z, 0, smooth(span(t, T.LAUNCH, T.LAUNCH + 1.1))))
end
-- how far it is tipped over: one whole somersault, then flat with its face down
local function tilt(t: number): number
	return -math.rad(450) * smooth(span(t, T.LAUNCH + 0.25, T.APEX - 0.75))
end
-- degrees turned since the start: swings back a little, then faster and faster, and stops dead at APEX
local function turned(t: number): number
	local back = -14 * smooth(span(t, T.CHARGE + 0.1, T.CHARGE + 0.6))
	local run = math.max(0, math.min(t, T.APEX) - T.CHARGE - 0.5)
	return back + (if run < 1.5 then 270 * run * run else 607.5 + 810 * (run - 1.5))
end
local TOTAL = turned(T.APEX)

-- somebody falls: centre of the body
local function fallAt(t: number): Vector3
	local u = span(t, DROP, T.IMPACT)
	return V3(0, lerp(TOP + 1, 3.4, 0.22 * u + 0.78 * u * u), lerp(-6.8, 0, smooth(u)))
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
local function wedge(parent: Instance, name: string, color: Color3, material: Enum.Material?): any
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Parent = parent
	return p
end
-- half a slice of the wheel: a right triangle from the middle (0, 0) to the edge, its right angle at (0, len)
local function halfSlice(len: number, w: number, side: number, z: number): CFrame
	return CFrame.fromMatrix(V3(side * w / 2, len / 2, z), V3(0, 0, -side), V3(0, -1, 0), V3(-side, 0, 0))
end

-- two or three clearly different shades of the rarity colour, never the gold of the frame
local function shadesOf(c: Color3): { Color3 }
	local h, sat, _ = c:ToHSV()
	if sat < 0.1 then
		return { rgb(176, 180, 196), rgb(92, 96, 118), rgb(132, 136, 156) }
	end
	sat = math.max(sat, 0.78)
	return { Color3.fromHSV(h, sat, 0.92), Color3.fromHSV((h - 0.035) % 1, 0.95, 0.46), Color3.fromHSV((h - 0.02) % 1, 0.9, 0.68) }
end

function Theme.Build(stage: any, folder: Instance): any
	local info = stage.Host and stage.Host.Wheel or { Count = 8, Index = 1, Angle = 0, Known = {} }
	local count, index = info.Count, info.Index
	local step = 360 / count
	local s: any = { Count = count, Index = index, Step = step, Angle = info.Angle, Fields = {}, Spun = {}, Texts = {}, Bulbs = {}, Hole = {}, Gyro = {}, Hoops = {}, Coins = {}, Sparks = {}, Lights = {}, Legs = {}, Body = {}, PodiumBulbs = {}, Fire = {} }
	-- it has to stop with the winning field exactly under the pointer
	s.Fix = (-(index - 1) * step - info.Angle - TOTAL + 180) % 360 - 180

	-- world -----------------------------------------------------------
	local solid = K.solid
	solid(folder, "Ground", "Cylinder", V3(1, 1900, 1900), CFrame.new(0, -5, 0) * K.UPRIGHT, rgb(44, 16, 78))
	-- show floor: a target of rings around the podium, seen from high above
	for i, ring in { { 190, rgb(72, 26, 116) }, { 176, rgb(255, 80, 170) }, { 170, rgb(58, 20, 102) }, { 112, rgb(70, 190, 255) }, { 107, rgb(74, 26, 122) }, { 62, GOLD }, { 58, rgb(110, 30, 130) } } do
		solid(folder, "Floor", "Cylinder", V3(1, ring[1], ring[1]), CFrame.new(0, -4.4 + i * 0.35, 0) * K.UPRIGHT, ring[2] :: any)
	end
	for i, ring in { { 25, GOLD, -0.95 }, { 23.5, RED, -0.75 }, { 19, GOLD, -0.4 }, { 18, rgb(98, 30, 128), 0 } } do
		solid(folder, "Podium", "Cylinder", V3(1.4, ring[1], ring[1]), CFrame.new(0, (ring[3] :: any) - 0.7, 0) * K.UPRIGHT, ring[2] :: any)
	end
	for i = 1, 16 do
		s.PodiumBulbs[i] = K.newPart(folder, "Bulb", "Ball", CREAM)
	end
	-- game-show city: striped towers with lit floors and coloured roofs
	for i = 1, 22 do
		local a = i / 22 * TAU + 0.14
		local r = if i % 2 == 0 then 128 + hash(i, 1) * 26 else 205 + hash(i, 2) * 70
		local w = 22 + hash(i, 3) * 12
		local h = (if i % 2 == 0 then 24 else 58) + hash(i, 4) * 40
		local at = CFrame.new(math.sin(a) * r, -4, math.cos(a) * r) * turnBy(0, a, 0)
		local c = PARTY[i % #PARTY + 1]
		solid(folder, "Tower", "Block", V3(w, h, w), at * CFrame.new(0, h / 2, 0), c:Lerp(rgb(48, 16, 96), 0.68))
		for k = 1, 3 do -- lit floors
			solid(folder, "Windows", "Block", V3(w + 0.8, 2.4, w + 0.8), at * CFrame.new(0, h * (k - 0.35) / 3, 0), c:Lerp(DARK, 0.12), Enum.Material.Neon)
		end
		if i % 2 == 0 then
			solid(folder, "Roof", "Ball", V3(w, w, w), at * CFrame.new(0, h, 0), c)
		else
			solid(folder, "Roof", "Block", V3(w * 0.6, w * 0.5, w * 0.6), at * CFrame.new(0, h + w * 0.25, 0), GOLD)
		end
	end
	for i = 1, 8 do
		s.Lights[i] = K.newCard(folder, "ray", 1)
	end

	-- stand -------------------------------------------------------------
	for side = -1, 1, 2 do
		table.insert(s.Legs, { Side = side, Part = K.newPart(folder, "Leg", "Block", RED, PLASTIC), Foot = K.newPart(folder, "Foot", "Block", GOLD, PLASTIC) })
	end

	-- wheel -------------------------------------------------------------
	local function spun(p: any, size: Vector3, cf: CFrame): any
		p.Size = size
		table.insert(s.Spun, { Part = p, Rel = cf })
		return p
	end
	local function disc(d: number, front: number, back: number, color: Color3): any
		return spun(K.newPart(folder, "Wheel", "Cylinder", color, PLASTIC), V3(back - front, d, d), CFrame.new(0, 0, (front + back) / 2) * turnBy(0, math.rad(90), 0))
	end
	disc(RIM * 2, -1, 1, GOLD)
	disc(RIM * 2 - 0.7, -1.2, 1.2, RED)
	disc(R * 2 + 0.5, -1.35, 1.4, GOLD2)
	disc(R * 1.5, 0, 1.6, RED)
	disc(R * 1.36, 0, 1.8, GOLD2)
	s.Hub = { disc(HUB * 2 + 0.9, -2.2, 0, GOLD2), disc(HUB * 2, -2.6, 0, GOLD), disc(HUB * 1.25, -2.9, 0, RED) }
	s.HubColors = { GOLD2, GOLD, RED }
	s.Star = K.newText(folder, "★", CREAM, rgb(110, 10, 40))
	s.BackMark = K.newText(folder, "?", CREAM, rgb(110, 10, 40)) -- its back is seen in the somersault
	-- fields: slim triangles, so the wheel is round and the open one leaves a real hole
	local slices = math.ceil(20 / count)
	local half = math.rad(step / slices / 2)
	local w = R * math.tan(half)
	local shades = shadesOf(stage.Color)
	for i = 1, count do
		local mid = turnBy(0, 0, math.rad((i - 1) * step))
		local f = { Parts = {}, Mid = mid, Shade = if i == count and count % 2 == 1 then shades[3] else shades[(i - 1) % 2 + 1] }
		for k = 1, slices do
			local turn = turnBy(0, 0, (2 * k - 1 - slices) * half)
			for side = -1, 1, 2 do
				local p = wedge(folder, "Field", f.Shade)
				p.Size = V3(0.3, R, w)
				table.insert(f.Parts, { Part = p, Rel = turn * halfSlice(R, w, side, FACE + 0.15) })
				if i == index then
					local hole = wedge(folder, "Hole", CREAM)
					hole.Size = V3(0.1, R, w)
					table.insert(s.Hole, { Part = hole, Rel = turn * halfSlice(R, w, side, -1.39) })
				end
			end
		end
		s.Fields[i] = f
		if i == index or not (info.Known and info.Known[i]) then
			s.Texts[i] = K.newText(folder, "?", if i == index then rgb(255, 236, 120) else K.WHITE)
		else
			s.Texts[i] = K.newText(folder, "★", f.Shade:Lerp(K.WHITE, 0.55))
		end
		local edge = turnBy(0, 0, math.rad((i - 0.5) * step))
		spun(K.newPart(folder, "Divider", "Block", GOLD, PLASTIC), V3(0.36, R, 0.5), edge * CFrame.new(0, R / 2, FACE - 0.1))
		spun(K.newPart(folder, "Peg", "Ball", CREAM, PLASTIC), V3(1, 1, 1), edge * CFrame.new(0, R - 0.25, FACE - 0.5))
	end
	for i = 1, 28 do -- gold lip over the ends of the fields
		spun(K.newPart(folder, "Lip", "Block", GOLD, PLASTIC), V3(2 * (R + 0.35) * math.tan(math.pi / 28) + 0.02, 0.6, 0.9), turnBy(0, 0, i / 28 * TAU) * CFrame.new(0, R + 0.1, FACE + 0.1))
	end
	for i = 1, 24 do
		s.Bulbs[i] = spun(K.newPart(folder, "Bulb", "Ball", CREAM), V3(0.95, 0.95, 0.95), turnBy(0, 0, i / 24 * TAU) * CFrame.new(0, RIM - 0.75, -1.35))
	end
	s.Halo = K.newCard(folder, "glow", 1)
	s.Trail = K.newCard(folder, "ray", 1)
	-- two rings that swing around it like a gyroscope
	for ring = 1, 2 do
		for i = 1, 24 do
			local p = K.newPart(folder, "Gyro", "Block", if ring == 1 then GOLD else rgb(255, 90, 170), PLASTIC)
			table.insert(s.Gyro, { Part = p, Ring = ring, A = i / 24 * TAU })
		end
	end

	-- pointer: a fat red arrow head with a gold edge and a pin, its tip is at (0, 0) and it points down (-Y)
	s.Pointer = {}
	for layer = 0, 1 do
		for side = -1, 1, 2 do
			local p = wedge(folder, "Pointer", if layer == 0 then CREAM else rgb(255, 30, 50), if layer == 0 then PLASTIC else nil)
			local len, wide, up = if layer == 0 then 4.6 else 3.7, if layer == 0 then 2.1 else 1.6, if layer == 0 then 0 else 0.6
			table.insert(s.Pointer, { Part = p, Size = V3(0.8, len, wide), Rel = CFrame.new(0, up, -layer * 0.25) * halfSlice(len, wide, side, 0) })
		end
	end
	table.insert(s.Pointer, { Part = K.newPart(folder, "Pointer", "Cylinder", CREAM, PLASTIC), Size = V3(0.8, 4.2, 4.2), Rel = CFrame.new(0, 4.6, 0) * turnBy(0, math.rad(90), 0) })
	table.insert(s.Pointer, { Part = K.newPart(folder, "Pointer", "Cylinder", rgb(255, 30, 50)), Size = V3(0.8, 3.3, 3.3), Rel = CFrame.new(0, 4.6, -0.25) * turnBy(0, math.rad(90), 0) })
	table.insert(s.Pointer, { Part = K.newPart(folder, "Pointer", "Ball", GOLD, PLASTIC), Size = V3(1.5, 1.5, 1.5), Rel = CFrame.new(0, 4.6, -0.6) })
	s.PointerTrail = K.newCard(folder, "ray", 1.5)
	s.Hit = K.newCard(folder, "glow", 2)

	-- hoops, coins, sparks, fireworks -------------------------------------
	for h, y in HOOPS do
		for i = 1, HOOP_PARTS do
			table.insert(s.Hoops, { Part = K.newPart(folder, "Hoop", "Block", PARTY[h]), H = h, Y = y, A = i / HOOP_PARTS * TAU, I = i })
		end
	end
	for i = 1, COINS do
		s.Coins[i] = K.newPart(folder, "Coin", "Cylinder", if i % 3 == 0 then rgb(255, 224, 110) else GOLD, PLASTIC)
	end
	for i = 1, 26 do
		s.Sparks[i] = K.newPart(folder, "Spark", "Block", CREAM)
	end
	for i = 1, 28 do
		s.Fire[i] = K.newPart(folder, "Firework", "Ball", CREAM)
	end

	-- somebody --------------------------------------------------------------
	for i, b in {
		{ V3(2, 2, 1), V3(0, 0, 0) },
		{ V3(1.25, 1.25, 1.25), V3(0, 1.65, 0) },
		{ V3(0.9, 2, 0.95), V3(-1.5, 0.9, 0) },
		{ V3(0.9, 2, 0.95), V3(1.5, 0.9, 0) },
		{ V3(0.92, 2, 0.95), V3(-0.52, -1, 0) },
		{ V3(0.92, 2, 0.95), V3(0.52, -1, 0) },
	} do
		s.Body[i] = { Part = K.newPart(folder, "Somebody", if i == 2 then "Ball" else "Block", rgb(14, 8, 26), PLASTIC), Size = b[1], Joint = b[2] }
	end
	s.BodyText = K.newText(folder, "?", rgb(255, 236, 120))
	s.BodyGlow = K.newCard(folder, "glow", 2)
	s.Light = K.newCard(folder, "ray", 2)
	return s
end

-- 0..1: things that come too close to the camera fade away
local function clear(eye: Vector3, pos: Vector3, gone: number, full: number): number
	return span((pos - eye).Magnitude, gone, full)
end

----------------------------------------------------------------------
-- Update
----------------------------------------------------------------------
-- the wheel without its own turning
local function frameAt(t: number, aspect: number, tall: number): CFrame
	if t >= T.IMPACT then -- a huge halo behind the influencer
		local d = 28 + 24 * (far(aspect) - 1)
		return CFrame.new(0, tall * 0.55 + 4.5, d)
	end
	local shake = 0.22 * span(t, T.CHARGE + 0.4, T.LAUNCH) * (if t < T.LAUNCH then 1 else 0)
	local crouch = -0.5 * smooth(span(t, T.LAUNCH - 0.4, T.LAUNCH)) * (if t < T.LAUNCH then 1 else 0)
	return CFrame.new(wheelAt(t, aspect) + V3(math.sin(t * 77) * shake, crouch + math.sin(t * 91) * shake, 0)) * turnBy(tilt(t), 0, 0)
end

function Theme.Update(stage: any, s: any, t: number, view: any)
	local tall = stage.FigSize.Y
	local landed = t >= T.IMPACT
	local flying = t >= T.LAUNCH and not landed
	local boom = t >= T.APEX and not landed
	local magic = view.Magic
	local frame = frameAt(t, view.Aspect, tall)
	local knock = if boom then math.sin((t - T.APEX) * 38) * 7 * (1 - span(t, T.APEX, T.APEX + 0.45)) ^ 2 else 0
	local angle = s.Angle + turned(t) + s.Fix * smooth(span(t, T.LAUNCH, T.APEX - 0.4)) + knock + (if landed then (t - T.IMPACT) * 14 else 0)
	local rotor = frame * turnBy(0, 0, math.rad(angle))

	for _, p in s.Spun do
		K.put(p.Part, rotor * p.Rel)
	end
	for i, p in s.Hub do -- calm and dark behind the influencer
		p.Color = if landed then s.HubColors[i]:Lerp(DARK, 0.6) else s.HubColors[i]
	end
	K.placeText(s.Star, frame * CFrame.new(0, 0, -3), 2.7, 2.7, if landed then 0 else 1)
	K.placeText(s.BackMark, rotor * CFrame.new(0, 0, 1.95) * turnBy(0, math.pi, 0), 12, 14, if flying and not boom then 1 else 0)
	for i, p in s.Bulbs do -- chasing lights
		local on = (i + math.floor(t * (if boom then 20 else 6 + 12 * view.Charge))) % 3 == 0
		p.Color = if landed then (if on then GOLD else rgb(140, 70, 50)) elseif boom then magic:Lerp(K.WHITE, if on then 0.6 else 0) elseif on then CREAM else rgb(240, 120, 30)
	end

	-- fields: rarity colours, a party during the flight, all in the rarity colour at APEX, then only the winner is lit
	local party = smooth(span(t, T.LAUNCH, T.LAUNCH + 0.3)) * (if boom or landed then 0 else 1)
	local dim = if boom then smooth(span(t, T.APEX + 0.55, T.APEX + 0.9)) else 0
	local open = if landed then 0 else math.max(0, outBack(span(t, T.RAYS, T.RAYS + 0.32)))
	local rattle = if boom and t < T.RAYS then dim * math.sin(t * 95) * 0.03 * (1 + 2 * span(t, T.RAYS - 0.5, T.RAYS)) else 0
	for i, f in s.Fields do
		local winner = i == s.Index
		local color = f.Shade
		if party > 0 then
			color = color:Lerp(Color3.fromHSV((i / s.Count + t * 0.35) % 1, 0.8, if i % 2 == 0 then 0.98 else 0.72), party)
		elseif boom then
			color = magic:Lerp(f.Shade, 0.25 * (i % 2) + 0.35 * dim)
			color = color:Lerp(DARK, if winner then 0 else 0.62 * dim)
			color = color:Lerp(K.WHITE, 0.55 * (1 - span(t, T.APEX, T.APEX + 0.3)))
		elseif landed then
			color = color:Lerp(DARK, if winner then 0.1 else 0.5)
		end
		if winner and t < T.LAUNCH then
			color = color:Lerp(rgb(255, 226, 90), (0.45 + 0.35 * math.sin(t * 13)) * view.Intro)
		elseif winner and boom and t < T.RAYS then
			color = color:Lerp(rgb(255, 250, 215), dim * (0.35 + 0.35 * math.sin(t * 26)))
		end
		local cf = rotor * f.Mid
		if winner then -- the trapdoor hangs on its outer edge
			cf = cf * CFrame.new(0, R, FACE) * turnBy(math.rad(104) * open + math.abs(rattle) * 2, 0, rattle) * CFrame.new(0, -R, -FACE)
		end
		for _, p in f.Parts do
			K.put(p.Part, cf * p.Rel, nil, color)
		end
		local big = math.min(4.6, 1.75 * R * math.tan(math.rad(s.Step / 2))) * (if winner and boom then 1 + 0.12 * math.sin(t * 26) else 1)
		K.placeText(s.Texts[i], cf * CFrame.new(0, R * (if s.Count > 12 then 0.76 else 0.68), FACE - 0.12), big, big * 1.25, if landed then 0.4 else 1)
	end
	for _, p in s.Hole do
		K.put(p.Part, rotor * s.Fields[s.Index].Mid * p.Rel, nil, CREAM, if boom then 1 else 0)
	end
	local back = frame * CFrame.new(0, 0, 3)
	K.glow(s.Halo, view.Cam, back.Position, 46, 46, magic, if landed then 0.4 elseif boom then 0.4 else 0.25 + 0.2 * view.Charge)

	-- stand: the legs are thrown to the sides
	local z = wheelAt(0, view.Aspect).Z
	local loose = span(t, T.LAUNCH, T.LAUNCH + 1)
	for _, l in s.Legs do
		local fall = CFrame.new(l.Side * (5 + 30 * loose), 40 * loose * (1 - loose), z + 2.2) * turnBy(0, 0, l.Side * (0.36 - 4 * loose))
		K.put(l.Part, fall * CFrame.new(0, 6.2, 0), V3(1.7, 15, 1.4), nil, if t < T.LAUNCH + 1 then 1 else 0)
		K.put(l.Foot, fall * CFrame.new(0, -1.2, 0), V3(5, 1.4, 4), nil, if t < T.LAUNCH + 1 then 1 else 0)
	end

	-- gyroscope: unfolds during the climb, comes to rest flat around the wheel when it stops
	local grow = outBack(span(t, 4.7, 5.3)) * (1 - smooth(span(t, T.RAYS + 0.3, T.RAYS + 0.7)))
	local wait = math.max(0, T.APEX - t)
	for _, g in s.Gyro do
		local r = (if g.Ring == 1 then 15.2 else 18.2) * grow
		local swing = wait * wait * (if g.Ring == 1 then 2.2 else -1.7)
		local cf = frame * turnBy(swing, math.min(1, wait / 1.5) * (if g.Ring == 1 then 0.5 else 1.2), 0) * turnBy(0, 0, g.A) * CFrame.new(0, r, 0)
		K.put(g.Part, cf, V3(2 * r * math.tan(math.pi / 24) + 0.1, 0.6, 0.9), if boom then magic:Lerp(if g.Ring == 1 then GOLD else K.WHITE, 0.3) elseif g.Ring == 1 then GOLD else rgb(255, 90, 170), if flying and grow > 0.05 then 1 else 0)
	end

	-- pointer: left behind, chases the wheel and stabs the winning field
	local seat = CFrame.new(0, R - 1.1, FACE - 1.2)
	local tip, size
	if t < T.LAUNCH then
		local tick = math.max(0, math.sin(math.rad(angle) * s.Count)) * span(t, T.CHARGE + 0.5, T.CHARGE + 0.9)
		tip, size = frame * seat * CFrame.new(0, 4.6, 0) * turnBy(0, 0, 0.35 * tick) * CFrame.new(0, -4.6, 0), 1
	elseif t < T.APEX then
		-- races up from below in a spiral, takes aim above the wheel, stabs
		local aim = smooth(span(t, T.APEX - 1, T.APEX - 0.45))
		local stab = span(t, T.APEX - 0.13, T.APEX) ^ 2
		local swirl = t * 6
		local chase = CFrame.new(wheelAt(t, view.Aspect) + V3(math.sin(swirl) * 17, lerp(-150, -16, smooth(span(t, T.LAUNCH + 0.4, T.APEX - 1))), math.cos(swirl) * 17)) * turnBy(math.rad(180), t * 9, 0)
		local wait = CFrame.new(math.sin(t * 60) * 0.25, 7.5 * (1 - stab) + 1.5 * math.sin(span(t, T.APEX - 0.45, T.APEX - 0.13) * math.pi), 0)
		tip = chase:Lerp(CFrame.new(wheelAt(t, view.Aspect)) * turnBy(-math.pi / 2, 0, 0) * seat * wait, aim)
		size = 1.75
	else
		tip = frame * seat * CFrame.new(0, 0.5 * math.sin((t - T.APEX) * 45) * (1 - span(t, T.APEX, T.APEX + 0.4)), 0)
		size = if landed then 1 else 1.75
	end
	for _, p in s.Pointer do
		K.put(p.Part, tip * CFrame.new(p.Rel.Position * size) * p.Rel.Rotation, p.Size * size, nil, if flying and t < T.LAUNCH + 0.4 then 0 else 1)
	end
	local tail = tip * CFrame.new(0, 6, 0)
	K.softLine(s.PointerTrail, view.Cam, tail.Position, (tail * CFrame.new(0, 45, 0)).Position, 7, rgb(255, 70, 70), if flying and t < T.APEX - 0.6 and t > T.LAUNCH + 0.4 then 0.9 else 0)
	local hit = span(t, T.APEX, T.APEX + 0.35)
	K.glow(s.Hit, view.Cam, (frame * CFrame.new(0, R, -4)).Position, 60 * hit, 60 * hit, CREAM, if boom then 1 - hit else 0)

	-- comet tail of the wheel
	local at = frame.Position
	K.softLine(s.Trail, view.Cam, at, at - V3(0, 90 * span(t, T.LAUNCH, T.LAUNCH + 0.6), 0), 26, magic, if flying and not boom then 0.55 * (1 - span(t, T.APEX - 0.8, T.APEX - 0.2)) else 0)
	for i, p in s.Sparks do
		local life = (t * 2.2 + hash(i, 31)) % 1
		local a = i * 2.399 + math.floor(t * 2.2 + hash(i, 31)) * 1.7
		local r = RIM + 13 * life
		local cf = frame * turnBy(0, 0, a) * CFrame.new(-10 * life, r, -1) * turnBy(0, 0, 0.6)
		K.put(p, CFrame.new(0, -12 * life, 0) * cf, V3(3.4 * (1 - life) + 0.3, 0.45, 0.45), if i % 2 == 0 then CREAM else rgb(255, 150, 40), if t > T.LAUNCH - 0.6 and t < T.APEX then 1 - life * life else 0)
	end

	-- hoops: light up and burst when the wheel comes through, stand there again for the fall
	local wheelY = if t < T.APEX then at.Y else -99
	local bodyAt = fallAt(t)
	for _, h in s.Hoops do
		local u = span(wheelY, h.Y - 4, h.Y + 60)
		local near = math.max(0, 1 - math.abs(wheelY - h.Y) / 22, if t > DROP then 1 - math.abs(bodyAt.Y - h.Y) / 30 else 0)
		local r = HOOP_R + 5 * outCubic(u)
		local cz = if t < T.APEX then wheelAt(t, view.Aspect).Z * (1 - span(t, T.LAUNCH + 0.8, T.LAUNCH + 1.1)) else 0
		local cf = CFrame.new(math.sin(h.A) * r, h.Y - 22 * u * u, cz + math.cos(h.A) * r) * turnBy(0, h.A, 0) * turnBy(u * 5 * hash(h.I, 41), 0, u * 6 * (hash(h.I, 42) - 0.5))
		local on = (h.I + math.floor(t * 9)) % 2 == 0
		K.put(h.Part, cf, V3(2 * HOOP_R * math.tan(math.pi / HOOP_PARTS) * 0.86, 2, 2), PARTY[h.H]:Lerp(CREAM, (if on then 0.35 else 0) + 0.5 * near), if flying then (1 - u) * clear(view.Eye, cf.Position, 10, 18) else 0)
	end

	-- coins: jump on the floor, fly along, hang still while the world holds its breath, pour out of the hole, rain
	local hold = if t < T.APEX then t else T.APEX + 0.06 * (t - T.APEX)
	for i, p in s.Coins do
		local a = hash(i, 11) * TAU
		local size1 = 1.1 + hash(i, 12) * 0.9
		local cf, on
		if t < T.LAUNCH then
			local r = 13 + hash(i, 13) * 11
			local hop = math.abs(math.sin(t * (7 + hash(i, 14) * 5) + i)) * 5 * view.Charge ^ 2
			cf, on = CFrame.new(math.cos(a) * r, -0.9 + hop, 12 + math.sin(a) * r * 0.5) * turnBy(hop * 2, a, math.rad(90) + hop), view.Intro
		elseif not landed and (t < T.RAYS or i % 4 == 0) then
			local r = 16 + hash(i, 13) * 13
			local spin = a + hold * (1.6 + hash(i, 14))
			local y = (hash(i, 15) - 0.5) * 34 + math.sin(hold * 3 + i) * 3
			local home = CFrame.new(math.cos(spin) * r, y - 14 * (1 - span(t, T.LAUNCH, T.LAUNCH + 0.7)), math.sin(spin) * r)
			cf, on = CFrame.new(at) * home * turnBy(hold * 6 + i, hold * 4, i), 1
		elseif not landed then
			-- a flood around the falling body
			local life = (t - T.RAYS) * (0.9 + hash(i, 16) * 0.5) - hash(i, 17) * 0.5
			local r = 1 + (4 + 8 * hash(i, 13)) * math.min(1, life * 2)
			local y = lerp(TOP, bodyAt.Y, span(t, DROP, DROP + 0.5)) + 26 * (hash(i, 15) - 0.35) * span(t, DROP, DROP + 0.8) - 10 * math.min(1, life)
			cf, on = CFrame.new(math.cos(a) * r, y, bodyAt.Z + math.sin(a) * r) * turnBy(t * 9 + i, t * 7, i), if life > 0 and y > 0 then 1 else 0
		else
			local life = (t * (0.22 + hash(i, 16) * 0.12) + hash(i, 17)) % 1
			cf, on = CFrame.new((hash(i, 13) - 0.5) * 56, 30 * (1 - life) - 1, 9 + hash(i, 14) * 20) * turnBy(t * 4 + i, t * 3, i), math.min(1, math.sin(life * math.pi) * 4)
		end
		K.put(p, cf, V3(0.28, size1, size1), nil, if flying then on * clear(view.Eye, cf.Position, 5, 9) else on)
	end

	-- fireworks over the city, two at a time
	for i, p in s.Fire do
		local which = i % 2
		local time = t * 0.9 + which * 0.5
		local life, round = time % 1, math.floor(time)
		local side = if (round + which) % 2 == 0 then 1 else -1
		local spread = 26 * outCubic(life)
		local dir = V3(hash(i, 51) - 0.5, hash(i, 52) - 0.5, hash(i, 53) - 0.5).Unit
		local low = if landed or t < T.LAUNCH then 48 else math.max(48, view.Eye.Y)
		local pos = V3(side * (58 + 26 * hash(round, 54)), low + 26 * hash(round, 55), 105) + dir * spread - V3(0, 9 * life * life, 0)
		local d = 4.5 * (1 - life)
		K.put(p, CFrame.new(pos), V3(d, d, d), PARTY[(round + which) % #PARTY + 1], if life < 0.95 then 1 else 0)
	end

	-- somebody falls out, turns over in the air and comes down feet first
	local falling = t >= T.RAYS and not landed
	local out = outBack(span(t, T.RAYS + 0.02, T.RAYS + 0.3))
	local u = span(t, DROP, T.IMPACT)
	local scale = 1.7 * out
	local pose = CFrame.new(bodyAt) * turnBy(math.rad(-70) - math.rad(290) * smooth(math.min(1, u * 1.15)), math.sin(t * 5) * 0.4 * (1 - u), math.sin(t * 7) * 0.35 * (1 - u))
	for i, b in s.Body do
		local cf = pose * CFrame.new(b.Joint * scale)
		if i >= 3 then -- limbs flail
			local arm = i <= 4
			cf = cf * turnBy(math.sin(t * 17 + i * 2) * 0.7, 0, (if i % 2 == 1 then -1 else 1) * (if arm then -0.7 else 0.35)) * CFrame.new(0, (if arm then 0.7 else -1) * scale, 0)
		end
		K.put(b.Part, cf, b.Size * math.max(scale, 0.05), nil, if falling then 1 else 0)
	end
	local eye = view.Eye - bodyAt
	local toEye = if eye.Magnitude > 0.1 then eye.Unit else V3(0, 0, -1)
	-- light behind the body, the question mark in front of it
	K.glow(s.BodyGlow, view.Cam, bodyAt - toEye * 4, 21 * out, 21 * out, magic:Lerp(CREAM, 0.15), if falling then 0.8 else 0)
	local face = K.Origin:Inverse() * CFrame.lookAt((K.Origin * CFrame.new(bodyAt + toEye * 2.4)).Position, view.Cam.Position)
	K.placeText(s.BodyText, face, 1.6 * scale, 2 * scale, if falling then 1 else 0)
	local hole = (frame * CFrame.new(0, R * 0.6, FACE)).Position
	K.softLine(s.Light, view.Cam, hole, hole - V3(0, 230 * out + 0.2, 0), 15, magic:Lerp(CREAM, 0.3), if falling then 0.6 * (1 - span(t, T.IMPACT - 0.8, T.IMPACT - 0.3)) else 0)

	-- searchlights of the city
	for i, c in s.Lights do
		local a = (i - 0.5) / #s.Lights * TAU
		local foot = V3(math.sin(a) * 92, -3, math.cos(a) * 92)
		local lean = math.sin(t * 0.8 + i * 1.9) * 60
		K.softLine(c, view.Cam, foot, V3(foot.X * 1.5 + math.cos(a) * lean, 190, foot.Z * 1.5 - math.sin(a) * lean), 26, PARTY[i % #PARTY + 1]:Lerp(K.WHITE, 0.2), 0.38)
	end
	for i, p in s.PodiumBulbs do
		local a = (i + 0.5) / #s.PodiumBulbs * TAU
		K.put(p, CFrame.new(math.sin(a) * 10.6, -0.1, math.cos(a) * 10.6), V3(0.9, 0.9, 0.9), if (i + math.floor(t * 6)) % 2 == 0 then CREAM else rgb(255, 120, 40), if landed and math.cos(a) < 0.1 then 0 else 1) -- none under the name plate
	end
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
function Theme.Camera(stage: any, t: number, aspect: number): (Vector3, Vector3, number, number)
	local k = far(aspect)
	local wheel = wheelAt(t - 0.04, aspect)
	-- up: once around the tumbling wheel, from below it to above it and under it again
	local turn = smooth(span(t, T.LAUNCH + 0.2, T.APEX - 0.35)) * TAU
	local under = smooth(span(t, T.APEX - 1.3, T.APEX - 0.2))
	local r = lerp(30, 13, under) * k
	local h = lerp(lerp(-14, 11, smooth(span(t, T.LAUNCH + 0.4, T.LAUNCH + 1.6))), -32 * k, under)
	local pos = V3(0, 1.6, -13):Lerp(wheel + V3(-math.sin(turn) * r, h, -math.cos(turn) * r), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.7)))
	local look = V3(0, 5.4, 0):Lerp(wheel + V3(0, 5 * (1 - under), -6.5 * under), smooth(span(t, T.LAUNCH, T.LAUNCH + 0.45)))
	-- closer to the winning field while the world holds its breath
	local close = smooth(span(t, T.APEX + 0.5, T.RAYS))
	pos = pos:Lerp(V3(0, TOP - 23 * math.min(k, 1.15), -17), close)
	look = look:Lerp(V3(0, TOP, -4.5), close)
	-- down behind the falling body, level with it at the end
	local go = smooth(span(t, T.RAYS + 0.35, T.RAYS + 0.95))
	local level = smooth(span(t, T.IMPACT - 0.65, T.IMPACT))
	local body = fallAt(t - 0.03)
	pos = pos:Lerp(V3(0, math.max(1.5, body.Y + lerp(10.5, -1.8, level)), body.Z - lerp(9, 19, level)), go)
	pos -= V3(0, 0, 11 * k * math.sin(go * math.pi)) -- swings out, so nobody flies into the lens
	look = look:Lerp(fallAt(t) - V3(0, 3 * (1 - level) * go, 0), smooth(span(t, T.RAYS + 0.1, T.RAYS + 0.58)))
	local fov = lerp(lerp(46, 68, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.5))), 60, under)
	fov = lerp(fov, 76, go) - 20 * level
	return pos, look, fov, math.sin(span(t, T.LAUNCH, T.APEX - 0.2) * TAU) * 0.22 + math.sin(span(t, T.RAYS + 0.3, T.IMPACT) * TAU) * 0.15
end

return Theme
