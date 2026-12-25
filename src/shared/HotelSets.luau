-- HotelSets: what the floors of the Meow Palace look like. UI/VipHotel builds a floor while the elevator doors are
-- shut and throws it away before the next one, so only one floor exists at a time and only for people in the ride.
--   Sets.Build(floorId, room) -> Model          room = CFrame of the room frame (Shared/HotelPlan)
--   Sets.Hazard(floorId, index, parent) -> draw(hazard, room, t)   one visible trap, moved every frame
--   Sets.Loot(loot, room, parent) -> Model
-- Pure Instance.new, nothing here decides anything: rules are in HotelPlan.
local Plan = require(script.Parent.HotelPlan)

local Sets = {}

local rgb = Color3.fromRGB
local v3 = Vector3.new
local cfn = CFrame.new
local M = Enum.Material
local function rot(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local WHITE, DARK = rgb(250, 248, 242), rgb(36, 36, 48)
local GOLD, GOLD_L = rgb(255, 196, 55), rgb(255, 226, 130)
local RED, PINK, TEAL = rgb(215, 40, 60), rgb(255, 110, 180), rgb(64, 224, 208)
local PURPLE, GREEN, ORANGE = rgb(150, 90, 240), rgb(80, 195, 95), rgb(255, 150, 50)
local BROWN = rgb(130, 82, 50)
local FUR, FUR_L = rgb(255, 170, 70), rgb(255, 236, 205)

local W, D, H = Plan.RoomHalfX, Plan.RoomDepth, Plan.RoomHeight

type Opts = { mat: Enum.Material?, solid: boolean?, alpha: number?, mesh: boolean? }

local Builder = {}
Builder.__index = Builder
local function new(name: string, cf: CFrame): any
	local m = Instance.new("Model")
	m.Name = name
	return setmetatable({ Model = m, CF = cf }, Builder)
end
function Builder:part(shape: Enum.PartType?, size: Vector3, cf: CFrame, color: Color3, o: Opts?): Part
	local opts: Opts = o or {}
	local p = Instance.new("Part")
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = self.CF * cf
	p.Color = color
	p.Material = opts.mat or M.SmoothPlastic
	p.Transparency = opts.alpha or 0
	p.CanCollide = opts.solid == true
	p.CanQuery = opts.solid == true
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts.mesh then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = self.Model
	return p
end
function Builder:box(size: Vector3, cf: CFrame, color: Color3, o: Opts?): Part
	return self:part(nil, size, cf, color, o)
end
function Builder:ball(d: number, at: Vector3, color: Color3, o: Opts?): Part
	return self:part(Enum.PartType.Ball, v3(d, d, d), cfn(at), color, o)
end
function Builder:cyl(h: number, d: number, cf: CFrame, color: Color3, o: Opts?): Part
	return self:part(Enum.PartType.Cylinder, v3(h, d, d), cf * CFrame.Angles(0, 0, math.pi / 2), color, o)
end
function Builder:egg(size: Vector3, cf: CFrame, color: Color3, o: Opts?): Part
	local opts: any = table.clone((o or {}) :: any)
	opts.mesh = true
	return self:part(nil, size, cf, color, opts)
end

local NEON: Opts = { mat = M.Neon }
local FOIL: Opts = { mat = M.Foil }
local GLASS: Opts = { mat = M.Glass, alpha = 0.35 }

local function text(part: BasePart, face: Enum.NormalId, msg: string, color: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 16
	sg.LightInfluence = 0
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = msg
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = color
	tl.Parent = sg
end

-- floor, coloured walls and the big name on the back wall
local function room(b: any, floor: Color3, floorMat: Enum.Material, wall: Color3, trim: Color3, title: string?)
	b:box(v3(W * 2, 0.2, D), cfn(0, 0.05, D / 2), floor, { mat = floorMat })
	for _, s in { -1, 1 } do
		b:box(v3(0.4, H, D), cfn(s * (W - 0.3), H / 2, D / 2), wall)
		b:box(v3(0.8, 1.6, D), cfn(s * (W - 0.4), 0.8, D / 2), trim)
		b:box(v3(0.8, 0.8, D), cfn(s * (W - 0.4), 16, D / 2), trim, NEON)
	end
	b:box(v3(W * 2, H, 0.4), cfn(0, H / 2, D - 0.3), wall)
	b:box(v3(W * 2, 1.6, 0.8), cfn(0, 0.8, D - 0.4), trim)
	if title then
		local board = b:box(v3(52, 8, 0.8), cfn(0, 23, D - 1), DARK)
		b:box(v3(54, 0.8, 1), cfn(0, 27.4, D - 1), trim, NEON)
		b:box(v3(54, 0.8, 1), cfn(0, 18.6, D - 1), trim, NEON)
		text(board, Enum.NormalId.Front, title, trim)
	end
end

----------------------------------------------------------------------
-- Floors
----------------------------------------------------------------------
local BUILD: { [string]: (any) -> () } = {}

local function suitcase(b: any, cf: CFrame, color: Color3, s: number)
	b:box(v3(5, 6, 2.6) * s, cf * cfn(0, 3.6 * s, 0), color)
	b:box(v3(5.2, 0.5, 2.8) * s, cf * cfn(0, 3.6 * s, 0), GOLD, FOIL)
	b:box(v3(2, 1.6, 0.5) * s, cf * cfn(0, 7.2 * s, 0), DARK)
end
function BUILD.luggage(b)
	room(b, rgb(196, 170, 140), M.WoodPlanks, rgb(120, 60, 70), GOLD_L, "🧳 LOST & NEVER FOUND")
	for _, z in { 15, 30, 45, 60 } do -- conveyor lanes
		b:box(v3(W * 2 - 1, 0.24, 8), cfn(0, 0.1, z), rgb(70, 70, 82), { mat = M.DiamondPlate })
		for k = -3, 3 do
			b:box(v3(3, 0.28, 0.8), cfn(k * 12, 0.12, z) * rot(0, 45, 0), GOLD_L)
		end
		for _, s in { -1, 1 } do -- hatches they come from
			b:box(v3(1, 11, 11), cfn(s * (W - 0.8), 5.5, z), DARK)
			b:box(v3(1.2, 1, 12), cfn(s * (W - 0.9), 11.4, z), RED, NEON)
		end
	end
	for i = 0, 7 do -- a mountain of lost bags on the shelves
		suitcase(b, cfn(-31 + i * 9, 14 + (i % 2) * 0.6, D - 4) * rot(0, i * 17, 0), ({ PINK, TEAL, PURPLE, ORANGE })[i % 4 + 1], 0.9)
	end
	b:box(v3(76, 1, 6), cfn(0, 13.6, D - 4), BROWN, { mat = M.Wood })
end

function BUILD.golf(b)
	room(b, rgb(95, 200, 95), M.Grass, rgb(150, 215, 250), WHITE, "⛳ 1 HOLE, 1000 BALLS")
	for i, x in { -34, -17, 0, 17, 34 } do -- lanes and the pipes the balls roll out of
		b:box(v3(11, 0.24, D - 6), cfn(x, 0.1, D / 2), if i % 2 == 0 then rgb(120, 220, 110) else rgb(80, 180, 85), { mat = M.Grass })
		b:cyl(3, 14, cfn(x, 6, D - 2) * rot(90, 0, 0), DARK)
		b:cyl(3.4, 12, cfn(x, 6, D - 2.4) * rot(90, 0, 0), rgb(18, 18, 24))
	end
	for _, s in { -1, 1 } do
		b:cyl(16, 0.5, cfn(s * 41, 8, 12), WHITE)
		b:box(v3(0.3, 4, 6), cfn(s * 41, 14, 15), RED)
		for k = 0, 4 do -- painted hills
			b:egg(v3(0.8, 14, 20), cfn(s * (W - 0.7), 3, 8 + k * 15), rgb(70, 170, 80))
		end
	end
	b:egg(v3(10, 4, 8), cfn(-38, 1, 66), rgb(240, 220, 160), { mat = M.Sand })
end

function BUILD.vacuum(b)
	room(b, rgb(170, 130, 200), M.Fabric, rgb(245, 225, 205), PURPLE, "🤖 PLEASE DO NOT FEED")
	for i = 0, 5 do -- a carpet with crumbs
		b:cyl(0.22, 12 - i, cfn(-34 + i * 13.6, 0.1, 18 + (i % 3) * 18), if i % 2 == 0 then PINK else GOLD_L, { mat = M.Fabric })
	end
	for i = 0, 25 do
		b:box(v3(0.8, 0.4, 0.8), cfn(-39 + (i * 29) % 79, 0.3, 7 + (i * 17) % 60) * rot(0, i * 33, 0), rgb(220, 170, 90))
	end
	-- giant furniture along the walls: everybody is a mouse here
	for _, s in { -1, 1 } do
		b:box(v3(4, 12, 26), cfn(s * 41.5, 6, 40), rgb(90, 130, 220), { mat = M.Fabric })
		b:box(v3(7, 4, 26), cfn(s * 39.5, 2, 40), rgb(110, 150, 235), { mat = M.Fabric, solid = true })
		b:cyl(20, 1, cfn(s * 40, 10, 14), GOLD, FOIL)
		b:cyl(6, 8, cfn(s * 40, 21, 14), GOLD_L, NEON)
	end
end

function BUILD.steam(b)
	room(b, rgb(200, 235, 235), M.Marble, rgb(110, 175, 180), TEAL, "♨️ RELAX OR ELSE")
	for row = 0, 3 do -- a grate on every vent
		for col = 0, 4 do
			b:cyl(0.3, 9, cfn(-35 + col * 17.5, 0.1, 14 + row * 16), rgb(90, 100, 115), { mat = M.DiamondPlate })
		end
	end
	for _, s in { -1, 1 } do
		b:cyl(6, 11, cfn(s * 36, 0, 8), BROWN, { mat = M.Wood }) -- hot tubs
		b:cyl(6.2, 9.6, cfn(s * 36, 0, 8), rgb(120, 235, 250), NEON)
		b:cyl(24, 2.4, cfn(s * 42, 12, 30), GOLD, FOIL)
		b:cyl(24, 2.4, cfn(s * 42, 12, 52), GOLD, FOIL)
	end
	for i = 0, 3 do -- cucumber slices and a stack of towels
		b:cyl(0.6, 6, cfn(-24 + i * 16, 14 + (i % 2) * 3, D - 1.2) * rot(90, 0, 0), rgb(150, 220, 120))
		b:cyl(0.7, 4.6, cfn(-24 + i * 16, 14 + (i % 2) * 3, D - 1.3) * rot(90, 0, 0), rgb(215, 245, 190))
	end
end

function BUILD.paparazzi(b)
	room(b, rgb(45, 40, 60), M.Marble, rgb(60, 40, 90), PINK, "📸 SMILE! NO, REALLY")
	b:box(v3(12, 0.24, D - 2), cfn(0, 0.12, D / 2), RED, { mat = M.Fabric })
	for _, s in { -1, 1 } do
		b:box(v3(0.8, 0.3, D - 2), cfn(s * 6.4, 0.14, D / 2), GOLD, FOIL)
		for i = 0, 4 do -- a wall of cameras
			local cf = cfn(s * 41, 9 + (i % 2) * 5, 10 + i * 13) * rot(0, s * 90, 0)
			b:box(v3(5, 4, 3), cf, DARK)
			b:cyl(3, 3, cf * cfn(0, 0, -2.6) * rot(90, 0, 0), rgb(80, 80, 100))
			b:cyl(0.4, 2.4, cf * cfn(0, 0, -4.2) * rot(90, 0, 0), TEAL, NEON)
			b:box(v3(2, 1.4, 1), cf * cfn(0, 2.8, 0), WHITE, NEON)
		end
	end
	for i = 0, 4 do -- posters of the owner
		local at = cfn(-32 + i * 16, 11, D - 1)
		b:box(v3(10, 12, 0.4), at, ({ PINK, TEAL, GOLD_L, PURPLE, ORANGE })[i + 1])
		b:cyl(0.5, 7, at * cfn(0, -1, -0.2) * rot(90, 0, 0), FUR)
		for _, s in { -1, 1 } do
			b:box(v3(2.4, 2.4, 0.5), at * cfn(s * 2.4, 2.6, -0.2) * rot(0, 0, 45), FUR)
			b:box(v3(1.8, 0.6, 0.6), at * cfn(s * 1.4, -0.6, -0.4), DARK)
		end
	end
end

function BUILD.soda(b)
	room(b, rgb(120, 60, 40), M.SmoothPlastic, rgb(255, 205, 120), RED, "🥤 FREE REFILLS")
	b:box(v3(W * 2, 0.5, Plan.SodaEdge), cfn(0, 0.1, Plan.SodaEdge / 2), rgb(250, 240, 220), { mat = M.Marble })
	local depth = D - Plan.SodaEdge
	local pool = b:box(v3(W * 2 - 1, 0.9, depth), cfn(0, 0.45, Plan.SodaEdge + depth / 2), rgb(150, 70, 35), { mat = M.Glass, alpha = 0.1 })
	local fizz = Instance.new("ParticleEmitter")
	fizz.Rate = 40
	fizz.Lifetime = NumberRange.new(0.6, 1.2)
	fizz.Speed = NumberRange.new(2, 5)
	fizz.Size = NumberSequence.new(0.7, 0.1)
	fizz.Color = ColorSequence.new(rgb(255, 235, 200))
	fizz.EmissionDirection = Enum.NormalId.Top
	fizz.Parent = pool
	for i, p in Plan.SodaPads do -- floating donuts: flat enough to walk on
		local icing = ({ PINK, rgb(110, 60, 40), TEAL, GOLD_L, PURPLE })[i % 5 + 1]
		b:cyl(p.Y - 0.1, Plan.PadRadius * 2, cfn(p.X, (p.Y - 0.1) / 2, p.Z), rgb(225, 165, 95), { solid = true })
		b:cyl(0.3, Plan.PadRadius * 2 - 1.2, cfn(p.X, p.Y - 0.1, p.Z), icing)
		b:cyl(0.34, 2.6, cfn(p.X, p.Y - 0.08, p.Z), rgb(225, 165, 95))
		for k = 0, 2 do
			local a = k * 2.1 + i
			b:box(v3(1, 0.2, 0.35), cfn(p.X + math.cos(a) * 3.2, p.Y + 0.1, p.Z + math.sin(a) * 3.2) * CFrame.Angles(0, a, 0), WHITE)
		end
	end
	for _, s in { -1, 1 } do -- broken soda cans still pouring
		b:cyl(16, 9, cfn(s * 36, 17, 68) * rot(0, 0, s * 60), RED, FOIL)
		b:box(v3(3, 16, 2), cfn(s * 29, 8, 68), rgb(170, 85, 45), { mat = M.Glass, alpha = 0.1 })
	end
end

function BUILD.disco(b)
	room(b, rgb(40, 30, 70), M.SmoothPlastic, rgb(50, 30, 90), PINK, "🪩 NO SITTING")
	for i = 0, 6 do
		for j = 0, 4 do
			if (i + j) % 2 == 0 then
				b:box(v3(11, 0.24, 13), cfn(-36 + i * 12, 0.12, 8 + j * 14), ({ PINK, TEAL, PURPLE, GOLD_L })[(i + j * 2) % 4 + 1], { mat = M.Neon, alpha = 0.45 })
			end
		end
	end
	b:cyl(3, 9, cfn(0, 1.5, 38), DARK, { solid = true })
	b:cyl(22, 1.2, cfn(0, 11, 38), rgb(180, 185, 200), { mat = M.Metal })
	b:ball(9, v3(0, 21, 38), rgb(215, 225, 245), { mat = M.DiamondPlate })
	for _, s in { -1, 1 } do -- towers of speakers
		for k = 0, 1 do
			b:box(v3(7, 9, 5), cfn(s * 38, 4.6 + k * 9.2, 67), DARK)
			b:cyl(0.6, 5.4, cfn(s * 38, 4.6 + k * 9.2, 64.4) * rot(90, 0, 0), if k == 0 then TEAL else PINK, NEON)
		end
	end
end

local function cake(b: any, cf: CFrame, s: number, icing: Color3)
	b:cyl(3.4 * s, 10 * s, cf * cfn(0, 1.7 * s, 0), rgb(250, 225, 180))
	b:cyl(1.2 * s, 10.6 * s, cf * cfn(0, 3.6 * s, 0), icing)
	b:cyl(2.8 * s, 6.4 * s, cf * cfn(0, 5.4 * s, 0), rgb(255, 240, 215))
	b:cyl(1 * s, 6.9 * s, cf * cfn(0, 7 * s, 0), icing)
	b:part(Enum.PartType.Ball, v3(1.8, 1.8, 1.8) * s, cf * cfn(0, 8.3 * s, 0), RED)
end
function BUILD.cakes(b)
	room(b, rgb(255, 245, 235), M.SmoothPlastic, rgb(255, 190, 210), rgb(255, 90, 150), "🎂 IT'S SOMEBODY'S BIRTHDAY")
	for i = 0, 6 do
		for j = 0, 5 do
			if (i + j) % 2 == 0 then
				b:box(v3(12, 0.22, 12), cfn(-36 + i * 12, 0.1, 6 + j * 12), rgb(255, 170, 195))
			end
		end
	end
	for _, s in { -1, 1 } do
		b:box(v3(6, 5, 40), cfn(s * 40.5, 2.5, 40), WHITE, { mat = M.Marble })
		for k = 0, 2 do
			cake(b, cfn(s * 40.5, 5, 26 + k * 14), 0.5, ({ PINK, TEAL, PURPLE })[k + 1])
		end
		b:cyl(12, 4, cfn(s * 34, 6, 69), if s < 0 then PINK else TEAL) -- candles
		b:egg(v3(2, 4, 2), cfn(s * 34, 14, 69), ORANGE, NEON)
	end
end

function BUILD.gallery(b)
	room(b, rgb(225, 215, 200), M.Marble, rgb(70, 90, 110), RED, "🖼️ PRICELESS. PROBABLY")
	for _, z in { 17, 36, 55 } do
		b:box(v3(W * 2 - 2, 0.24, 1.4), cfn(0, 0.12, z), RED, { mat = M.Neon, alpha = 0.6 })
		for _, s in { -1, 1 } do
			b:box(v3(1.6, 15, 3), cfn(s * (W - 1.2), 7.5, z), DARK)
		end
	end
	local art = { { "🍌", GOLD_L }, { "🐟", TEAL }, { "🧦", PINK }, { "🚽", WHITE }, { "🍕", ORANGE }, { "🐈", PURPLE } }
	for i, a in art do
		local side = if i <= 3 then -1 else 1
		local cf = cfn(side * (W - 1), 10, 8 + ((i - 1) % 3) * 19 + 1) * rot(0, side * 90, 0)
		b:box(v3(10, 10, 0.6), cf, GOLD, FOIL)
		text(b:box(v3(8.4, 8.4, 0.5), cf * cfn(0, 0, -0.2), a[2] :: Color3), Enum.NormalId.Front, a[1] :: string, DARK)
	end
	for _, x in { -30, 30 } do -- statues of the owner
		b:box(v3(5, 5, 5), cfn(x, 2.5, 67), WHITE, { mat = M.Marble })
		b:egg(v3(4.4, 6, 4), cfn(x, 7.6, 67), GOLD, FOIL)
		b:ball(4, v3(x, 11.6, 67), GOLD, FOIL)
		for _, s in { -1, 1 } do
			b:box(v3(1.4, 1.4, 0.8), cfn(x + s * 1.3, 13.2, 67) * rot(0, 0, 45), GOLD, FOIL)
		end
	end
end

function BUILD.penthouse(b)
	room(b, rgb(120, 20, 45), M.Fabric, rgb(70, 25, 85), GOLD, nil)
	b:cyl(0.3, 30, cfn(0, 0.1, 62), GOLD, FOIL)
	b:cyl(0.34, 26, cfn(0, 0.1, 62), rgb(90, 20, 60), { mat = M.Fabric })
	-- throne
	b:box(v3(40, 26, 1), cfn(0, 13, D - 1), GOLD, FOIL)
	b:box(v3(34, 22, 1), cfn(0, 12, D - 1.5), RED, { mat = M.Fabric })
	-- Lord Meowsworth, the richest cat in the world
	b:egg(v3(26, 20, 12), cfn(0, 9, D - 5), FUR)
	b:egg(v3(17, 14, 4), cfn(0, 8.5, D - 10), FUR_L)
	b:egg(v3(24, 18, 14), cfn(0, 21, D - 6), FUR)
	for _, s in { -1, 1 } do
		b:box(v3(7, 7, 3), cfn(s * 7.4, 28, D - 5) * rot(0, 0, 45 + s * 12), FUR)
		b:box(v3(4, 4, 3.2), cfn(s * 7.2, 27.6, D - 5.2) * rot(0, 0, 45 + s * 12), PINK)
		b:egg(v3(5.4, 3.6, 2), cfn(s * 4.8, 22.4, D - 12.4), rgb(180, 240, 90), NEON) -- grumpy eyes
		b:box(v3(1.1, 3.4, 1), cfn(s * 4.8, 22.4, D - 13.4), DARK)
		b:box(v3(6.4, 1.6, 2), cfn(s * 4.8, 24.6, D - 12.8) * rot(0, 0, s * 14), FUR)
		b:egg(v3(6, 4.4, 4), cfn(s * 2.2, 17.6, D - 12.6), FUR_L)
		for k = -1, 1 do
			b:box(v3(8, 0.3, 0.3), cfn(s * 9, 17.8 + k, D - 13) * rot(0, 0, s * k * 9), WHITE)
		end
		b:box(v3(9, 1.6, 2), cfn(s * 6, 13.6, D - 11) * rot(0, 0, s * -20), GOLD, FOIL) -- chain
	end
	b:egg(v3(2.6, 1.8, 1.6), cfn(0, 19.4, D - 14), PINK)
	b:cyl(1.4, 5, cfn(0, 11, D - 12) * rot(90, 0, 0), GOLD_L, NEON)
	b:cyl(0.6, 4.4, cfn(4.8, 22.4, D - 14) * rot(90, 0, 0), rgb(210, 240, 255), { mat = M.Glass, alpha = 0.6 }) -- monocle
	for _, s in { -1, 1 } do -- piles of money and fish
		for k = 0, 2 do
			b:box(v3(9 - k * 2, 3, 8 - k * 2), cfn(s * 34, 1.5 + k * 3, 64), if k % 2 == 0 then rgb(105, 190, 110) else rgb(130, 210, 130))
		end
		b:cyl(4, 5, cfn(s * 24, 2, 68), GOLD, FOIL)
		b:egg(v3(5, 2.6, 1.6), cfn(s * 24, 5.4, 68) * rot(0, 0, s * 60), TEAL)
		b:cyl(22, 2.4, cfn(s * 40, 11, 20), GOLD, FOIL)
		b:cyl(22, 2.4, cfn(s * 40, 11, 44), GOLD, FOIL)
	end
end

function Sets.Build(floorId: string, roomCF: CFrame): Model
	local b = new("HotelFloor", roomCF)
	BUILD[floorId](b)
	return b.Model
end

----------------------------------------------------------------------
-- Traps
----------------------------------------------------------------------
type Piece = { Part: BasePart, Offset: CFrame }
local function pieces(b: any): { Piece }
	local out = {}
	for _, p in b.Model:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(out, { Part = p, Offset = p.CFrame })
		end
	end
	return out
end
local FAR = cfn(0, -400, 0)
local function put(list: { Piece }, cf: CFrame)
	for _, p in list do
		p.Part.CFrame = cf * p.Offset
	end
end

-- red disc on the floor that fills up until it hurts
local function warning(b: any, r: number): (any, any)
	local ring = b:cyl(0.16, r * 2, cfn(), rgb(255, 70, 70), { mat = M.Neon, alpha = 0.72 })
	local fill = b:cyl(0.2, r * 2, cfn(), rgb(255, 60, 60), { mat = M.Neon, alpha = 0.35 })
	return ring, fill
end
local LIE = CFrame.Angles(0, 0, math.pi / 2)
local function drawWarning(ring: any, fill: any, h: any, roomCF: CFrame)
	if not h.Shown then
		ring.CFrame, fill.CFrame = FAR, FAR
		return
	end
	local at = roomCF * cfn(h.X, 0.35, h.Z) * LIE
	local d = math.max(0.4, h.R * 2 * h.Warn)
	ring.CFrame, fill.CFrame = at, at
	fill.Size = v3(0.2, d, d)
end

local HAZARD: { [string]: (any, number) -> (any, CFrame, number) -> () } = {}

function HAZARD.luggage(b, i)
	local c = ({ PINK, TEAL, PURPLE, ORANGE, rgb(90, 140, 255), GREEN })[i % 6 + 1]
	b:box(v3(10, 1, 6), cfn(0, 1.4, 0), GOLD, FOIL)
	b:box(v3(8, 5, 5), cfn(-0.4, 4.4, 0), c)
	b:box(v3(8.2, 0.7, 5.2), cfn(-0.4, 4.4, 0), GOLD_L)
	b:box(v3(5, 3, 4), cfn(-1, 8.4, 0), BROWN)
	b:box(v3(0.6, 8, 5), cfn(4.6, 5, 0), GOLD, FOIL)
	for _, x in { -3.6, 3.6 } do
		b:cyl(6.4, 1.6, cfn(x, 0.8, 0) * rot(90, 0, 0), DARK)
	end
	local list = pieces(b)
	return function(h, roomCF)
		put(list, roomCF * cfn(h.X, 0, h.Z))
	end
end
function HAZARD.golf(b, _)
	b:ball(10, v3(), WHITE)
	for k = 0, 7 do -- dimples, so that you see it roll
		local a = CFrame.Angles(k * 0.8, k * 2.4, 0)
		b:part(Enum.PartType.Ball, v3(2, 2, 2), a * cfn(0, 0, 4.3), rgb(205, 210, 220))
	end
	local list = pieces(b)
	return function(h, roomCF)
		put(list, if h.Shown then roomCF * cfn(h.X, 5, h.Z) * CFrame.Angles(h.Z / 5, 0, 0) else FAR)
	end
end
function HAZARD.vacuum(b, i)
	b:cyl(1.8, 10, cfn(0, 1.1, 0), DARK)
	b:cyl(2, 7, cfn(0, 1.2, 0), rgb(70, 75, 95))
	b:cyl(2.2, 2, cfn(0, 1.2, 0), if i % 2 == 0 then TEAL else PINK, NEON)
	for _, s in { -1, 1 } do
		b:box(v3(1.6, 0.6, 0.4), cfn(s * 1.8, 1.7, -4.4) * rot(0, 0, s * -20), RED, NEON) -- angry eyes
		b:box(v3(1.4, 0.5, 3), cfn(s * 3.4, 0.4, -4) * rot(0, s * 40, 0), GOLD_L)
	end
	local list = pieces(b)
	local last: Vector3? = nil
	local face = 0
	return function(h, roomCF)
		local at = v3(h.X, 0, h.Z)
		if last and (at - last).Magnitude > 0.02 then
			face = math.atan2(-(at.X - last.X), -(at.Z - last.Z))
		end
		last = at
		put(list, roomCF * cfn(at) * CFrame.Angles(0, face, 0))
	end
end
function HAZARD.steam(b, _)
	local ring, fill = warning(b, 8.4)
	local puffs = {}
	for k = 0, 2 do
		table.insert(puffs, b:cyl(1, 13 - k * 3, cfn(), WHITE, { mat = M.SmoothPlastic, alpha = 0.35 + k * 0.1 }))
	end
	return function(h, roomCF, t)
		drawWarning(ring, fill, h, roomCF)
		for k, p in puffs do
			if h.Shown and h.Hot then
				local tall = 5 + k * 5
				p.Size = v3(tall, p.Size.Y, p.Size.Z)
				p.CFrame = roomCF * cfn(h.X + math.sin(t * 20 + k) * 0.4, tall / 2, h.Z) * LIE
			else
				p.CFrame = FAR
			end
		end
	end
end
function HAZARD.paparazzi(b, i)
	local color = if i % 2 == 0 then rgb(255, 245, 190) else rgb(255, 190, 225)
	local spot = b:cyl(0.2, 14, cfn(), color, { mat = M.Neon, alpha = 0.25 })
	local beam = b:cyl(H, 7, cfn(), color, { mat = M.Neon, alpha = 0.86 })
	return function(h, roomCF)
		spot.CFrame = roomCF * cfn(h.X, 0.3, h.Z) * LIE
		-- from a lamp under the ceiling
		local from, to = v3(h.X * 0.4, H, h.Z * 0.6 + 14), v3(h.X, 0, h.Z)
		local mid = CFrame.lookAt(from:Lerp(to, 0.5), to, Vector3.xAxis)
		beam.Size = v3((to - from).Magnitude, 7, 7)
		beam.CFrame = roomCF * mid * CFrame.Angles(0, math.pi / 2, 0)
	end
end
function HAZARD.soda(_b, _i)
	return function() end -- the pool is part of the floor
end
function HAZARD.disco(b, i)
	local c = if i == 1 then rgb(255, 60, 120) else rgb(60, 230, 255)
	local arm = b:box(v3(68, 0.7, 0.7), cfn(), c, NEON)
	local glow = b:box(v3(68, 1.6, 1.6), cfn(), c, { mat = M.Neon, alpha = 0.75 })
	return function(h, roomCF)
		local cf = roomCF * cfn(h.X, 1.2, h.Z) * CFrame.Angles(0, h.A, 0)
		arm.CFrame, glow.CFrame = cf, cf
	end
end
function HAZARD.cakes(b, i)
	local ring, fill = warning(b, 7)
	local c = new("Cake", cfn())
	cake(c, cfn(), 1.1, ({ PINK, TEAL, PURPLE, GOLD_L })[i % 4 + 1])
	c.Model.Parent = b.Model
	local list = pieces(c)
	return function(h, roomCF)
		drawWarning(ring, fill, h, roomCF)
		-- hangs under the ceiling, falls in the last third
		local down = math.clamp((h.Warn - 0.65) / 0.35, 0, 1)
		put(list, if h.Shown then roomCF * cfn(h.X, 24 * (1 - down * down), h.Z) else FAR)
	end
end
function HAZARD.gallery(b, _)
	local bars = {}
	for k = 0, 4 do
		table.insert(bars, b:box(v3(1, 0.5, 0.5), cfn(), rgb(255, 50, 60), NEON))
	end
	local sheet = b:box(v3(1, 13, 0.2), cfn(), rgb(255, 60, 70), { mat = M.Neon, alpha = 0.8 })
	return function(h, roomCF)
		local wide = math.max(0.2, h.HX * 2)
		for k, bar in bars do
			bar.Size = v3(wide, 0.5, 0.5)
			bar.CFrame = roomCF * cfn(h.X, k * 2.6 - 1, h.Z)
		end
		sheet.Size = v3(wide, 13, 0.2)
		sheet.CFrame = roomCF * cfn(h.X, 6.5, h.Z)
	end
end
function HAZARD.penthouse(b, i)
	-- the last one is the tail, the others are paws from above
	local ring, fill = warning(b, 9)
	local paw = new("Paw", cfn())
	paw:egg(v3(17, 9, 17), cfn(0, 4, 0), FUR)
	paw:cyl(34, 11, cfn(0, 22, 3), FUR)
	for k = -1, 1 do
		paw:egg(v3(5.4, 5, 5), cfn(k * 5, 2.6, -7), FUR_L)
		paw:box(v3(0.8, 0.8, 2.6), cfn(k * 5, 1.4, -9.8), WHITE)
	end
	paw.Model.Parent = b.Model
	local list = pieces(paw)
	local tail = b:box(v3(2.4, 2.4, 28), cfn(), FUR)
	local tip = b:egg(v3(4.6, 3.6, 8), cfn(), FUR_L)
	local _ = i
	return function(h, roomCF)
		if h.HX then
			local cf = roomCF * cfn(h.X, 1.4, h.Z) * CFrame.Angles(0, h.A, 0)
			tail.CFrame, tip.CFrame = cf, cf * cfn(0, 0.2, -14)
			ring.CFrame, fill.CFrame = FAR, FAR
			put(list, FAR)
			return
		end
		tail.CFrame, tip.CFrame = FAR, FAR
		drawWarning(ring, fill, h, roomCF)
		local down = math.clamp((h.Warn - 0.75) / 0.25, 0, 1)
		put(list, if h.Shown then roomCF * cfn(h.X, 40 * (1 - down), h.Z) else FAR)
	end
end

function Sets.Hazard(floorId: string, index: number, parent: Instance): (any, CFrame, number) -> ()
	local b = new("Trap", cfn())
	local draw = HAZARD[floorId](b, index)
	b.Model.Parent = parent
	return draw
end

----------------------------------------------------------------------
-- Gold
----------------------------------------------------------------------
function Sets.Loot(l: any, roomCF: CFrame, parent: Instance): Model
	local b = new("HotelLoot", roomCF * cfn(l.X, l.Y, l.Z))
	local core
	if l.Kind == "Coin" then
		core = b:cyl(0.7, 4, cfn(0, 3, 0) * rot(90, 0, 0), GOLD, FOIL)
		b:cyl(0.8, 2.6, cfn(0, 3, 0) * rot(90, 0, 0), GOLD_L, NEON)
	elseif l.Kind == "Bar" then
		core = b:box(v3(4.4, 1.5, 2.2), cfn(-0.6, 2.2, 0) * rot(0, 10, 0), GOLD, FOIL)
		b:box(v3(4.4, 1.5, 2.2), cfn(0.8, 2.2, 1.6) * rot(0, -14, 0), GOLD, FOIL)
		b:box(v3(4.4, 1.5, 2.2), cfn(0, 3.8, 0.6) * rot(0, 4, 0), GOLD_L, NEON)
	elseif l.Kind == "Gem" then
		core = b:box(v3(3.4, 3.4, 3.4), cfn(0, 4, 0) * rot(45, 0, 35.26), rgb(120, 235, 255), NEON)
		b:box(v3(4.4, 4.4, 4.4), cfn(0, 4, 0) * rot(45, 0, 35.26), WHITE, { mat = M.Glass, alpha = 0.55 })
		b:cyl(24, 1, cfn(0, 14, 0), rgb(120, 235, 255), { mat = M.Neon, alpha = 0.7 })
	else -- the crown on its cushion
		b:box(v3(7, 2, 7), cfn(0, 1, 0), PURPLE, { mat = M.Fabric })
		core = b:cyl(1.8, 5.4, cfn(0, 3.2, 0), GOLD, FOIL)
		for k = 0, 4 do
			local a = k * math.pi * 2 / 5
			b:box(v3(1.3, 2.6, 0.8), cfn(math.cos(a) * 2.3, 4.8, math.sin(a) * 2.3) * CFrame.Angles(0, math.pi / 2 - a, 0), GOLD, FOIL)
			b:ball(1.1, v3(math.cos(a) * 2.3, 6.4, math.sin(a) * 2.3), if k % 2 == 0 then RED else TEAL, NEON)
		end
		b:cyl(24, 1.6, cfn(0, 16, 0), GOLD_L, { mat = M.Neon, alpha = 0.65 })
	end
	b.Model.PrimaryPart = core
	b.Model.Parent = parent
	return b.Model
end

return Sets
