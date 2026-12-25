-- WeirdFood.client: draws everybody who ate something from a food truck (character attributes FoodEffect / FoodAt, FoodService).
--   * Everything exists only on this client: a few parts welded to the head or the torso, particles, and an offset on the
--     joint that holds the body to the root (float, waddle, upside down). The root and with it walking, jumping and being
--     hit stay where they were, so a dish is never an advantage and there is nothing to repair on the server.
--   * LOOKS[id](s) builds the parts once and may return
--       Body(t, dt) -> CFrame   offset of the body from its root
--       Tick(t, dt)             anything else per frame; t = seconds since the first bite
--   * Settings "Effects": Low = half of the particles, Off = only the parts, no particles, words or lights.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared:WaitForChild("Sounds"))
local WeirdFood = require(Shared:WaitForChild("WeirdFood"))
local Feel = require(script.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local me = Players.LocalPlayer
local SEE = 220 -- studs from the camera
local NEAR_CAMERA = 2.5 -- first person: the inside of a melon would fill the screen
local WHITE, INK = Color3.new(1, 1, 1), Color3.fromRGB(27, 26, 34)
local FIRE, SMOKE, SPARKLE = "rbxasset://textures/particles/fire_main.dds", "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/sparkles_main.dds"

type Look = { Body: ((number, number) -> CFrame)?, Tick: ((number, number) -> ())? }
type Eater = {
	Char: Model, Id: string, At: number, Head: BasePart, Torso: BasePart, Root: BasePart, Hum: Humanoid?,
	Folder: Folder, Parts: { BasePart }, Look: Look, Hidden: boolean?,
	Joint: any?, Base: CFrame?, Written: CFrame?,
	Speed: number, Moving: boolean, Grounded: boolean, Mine: boolean,
}
local eaters: { [Player]: Eater } = {}
local failedAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any -- body not complete yet: when to look again

local holder = Instance.new("Folder")
holder.Name = "WeirdFoodFX"
holder.Parent = workspace

local rng = Random.new()

local function quality(): string
	local q = me:GetAttribute("FxQuality")
	return if type(q) == "string" then q else "Full"
end

----------------------------------------------------------------------
-- Building blocks
----------------------------------------------------------------------
local function newPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = parent
	return p
end

-- a part that rides on the head or the torso. Its weld can be moved later (Weld.C0)
local function stick(s: Eater, name: string, shape: Enum.PartType, size: Vector3, on: BasePart, offset: CFrame, color: Color3, material: Enum.Material?): (Part, Weld)
	local p = newPart(name, shape, size, color, s.Folder)
	p.CFrame = on.CFrame * offset
	if material then
		p.Material = material
	end
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = on, p, offset
	w.Parent = p
	table.insert(s.Parts, p)
	return p, w
end

type Puff = { Texture: string, Colors: { Color3 }, Size: { number }, Life: number, Speed: number, Spread: number?, Rise: number?, Rate: number?, Glow: number?, Face: Enum.NormalId?, Clear: number? }
local function emitter(on: BasePart, o: Puff): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = o.Texture
	e.Color = ColorSequence.new(o.Colors[1], o.Colors[2] or o.Colors[1])
	e.Size = NumberSequence.new(o.Size[1], o.Size[2])
	e.Transparency = NumberSequence.new(o.Clear or 0.2, 1)
	e.Lifetime = NumberRange.new(o.Life * 0.7, o.Life)
	e.Speed = NumberRange.new(o.Speed * 0.7, o.Speed)
	e.SpreadAngle = Vector2.new(o.Spread or 15, o.Spread or 15)
	e.Acceleration = Vector3.new(0, o.Rise or 0, 0)
	e.EmissionDirection = o.Face or Enum.NormalId.Top
	e.LightEmission = o.Glow or 0
	local q = quality()
	e.Rate = (o.Rate or 0) * (if q == "Full" then 1 elseif q == "Off" then 0 else 0.5)
	e.Enabled = o.Rate ~= nil and q ~= "Off"
	e.Parent = on
	return e
end

local function burst(e: ParticleEmitter, n: number)
	local q = quality()
	if q ~= "Off" then
		e:Emit(if q == "Full" then n else math.ceil(n / 2))
	end
end

local function word(at: Vector3, text: string, color: Color3, size: number?)
	if quality() ~= "Off" then
		Feel.Word(at, text, color, size or 1.8)
	end
end

local function headSize(s: Eater): number
	local z = s.Head.Size
	return math.clamp(math.max(z.X, z.Y, z.Z), 1, 3)
end

local function mouth(s: Eater): CFrame
	return CFrame.new(0, -s.Head.Size.Y * 0.18, -s.Head.Size.Z / 2)
end

-- true once every `gap` seconds
local function timer(gap: number, first: number?): (number) -> boolean
	local at = first or gap
	return function(t: number): boolean
		if t < at then
			return false
		end
		at = t + gap
		return true
	end
end

local function feetY(s: Eater): number -- below the root
	local hum = s.Hum
	return if hum and hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + s.Root.Size.Y / 2 else 3
end

-- how fast the legs go: a phase that runs while walking
local function walker(s: Eater): (number) -> (number, number)
	local phase, weight = 0, 0
	return function(dt: number): (number, number)
		weight = math.clamp(weight + (if s.Moving then dt else -dt) / 0.2, 0, 1)
		phase += dt * (5 + math.min(s.Speed, 40) * 0.25) * weight
		return phase, weight
	end
end

----------------------------------------------------------------------
-- Little things that live on their own: eggs with chicks, flying popcorn
----------------------------------------------------------------------
type Critter = { T: number, Life: number, Parts: { BasePart }, Step: (number, number) -> () }
local critters: { Critter } = {}
local MAX_CRITTERS = 60

local function critter(life: number, parts: { BasePart }, step: (number, number) -> ())
	for _, p in parts do
		p.Anchored = true
	end
	if #critters >= MAX_CRITTERS then
		for _, p in table.remove(critters, 1).Parts do
			p:Destroy()
		end
	end
	table.insert(critters, { T = 0, Life = life, Parts = parts, Step = step })
	step(0, 0)
end

local function layEgg(s: Eater)
	local back = s.Root.CFrame * CFrame.new(0, 0, 1.6)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { s.Char, holder }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(back.Position, Vector3.new(0, -(feetY(s) + 2), 0), params)
	if not hit then
		return -- in the air or over an edge
	end
	local ground = hit.Position
	local a = rng:NextNumber(0, math.pi * 2)
	local yellow = Color3.fromRGB(255, 215, 70)
	local ball, block = Enum.PartType.Ball, Enum.PartType.Block
	local egg = newPart("Egg", ball, Vector3.one * 0.9, Color3.fromRGB(255, 246, 225), holder)
	local body = newPart("Chick", ball, Vector3.one * 0.9, yellow, holder)
	local head = newPart("ChickHead", ball, Vector3.one * 0.62, yellow, holder)
	local beak = newPart("Beak", block, Vector3.new(0.2, 0.16, 0.3), Color3.fromRGB(255, 130, 40), holder)
	local hatched = false
	Sounds.PlayAt("FoodBawk", s.Root, { Volume = 0.7 })
	word(s.Head.Position + Vector3.new(0, 2, 0), "BAWK!", yellow, 1.6)
	critter(5, { egg, body, head, beak }, function(t: number)
		local out = t >= 1.8
		if out and not hatched then
			hatched = true
			egg.Transparency = 1
			if not Feel.Far(ground) then
				Feel.Impact(ground + Vector3.new(0, 0.5, 0), 0.1, WHITE)
				Sounds.PlayAt("Notify", ground, { Pitch = 2.2, Volume = 0.3, MaxDistance = 50 })
			end
		end
		egg.CFrame = CFrame.new(ground + Vector3.new(0, 0.45, 0)) * CFrame.Angles(0, 0, math.sin(t * 16) * 0.12 * t)
		for _, p in { body, head, beak } do
			p.Transparency = if out then 0 else 1
		end
		local run = math.max(0, t - 2.2)
		local at = CFrame.new(ground) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.45 + math.abs(math.sin(run * 11)) * 0.5, -run * 3)
		body.CFrame = at
		head.CFrame = at * CFrame.new(0, 0.55, -0.25)
		beak.CFrame = at * CFrame.new(0, 0.52, -0.65)
	end)
end

local function popcorn(from: Vector3)
	local p = newPart("Popcorn", Enum.PartType.Ball, Vector3.one * rng:NextNumber(0.35, 0.55), if rng:NextNumber() < 0.7 then Color3.fromRGB(255, 248, 220) else Color3.fromRGB(255, 220, 120), holder)
	local v = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(16, 26), rng:NextNumber(-9, 9))
	critter(1.1, { p }, function(t: number)
		p.CFrame = CFrame.new(from + v * t - Vector3.new(0, 32 * t * t, 0))
	end)
end

----------------------------------------------------------------------
-- Dishes
----------------------------------------------------------------------
local BALL, BLOCK, CYLINDER = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
local UP = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder standing up
local LOOKS: { [string]: (Eater) -> Look } = {}

-- floats above their own feet, held by three balloons
function LOOKS.soda(s: Eater): Look
	for i, c in { Color3.fromRGB(255, 80, 110), Color3.fromRGB(80, 190, 255), Color3.fromRGB(255, 215, 70) } do
		local x, y = (i - 2) * 1.5, 3.4 + (i % 2) * -0.7
		stick(s, "Balloon", BALL, Vector3.one * 1.7, s.Torso, CFrame.new(x, y + 0.6, 1.2), c)
		stick(s, "String", BLOCK, Vector3.new(0.06, y, 0.06), s.Torso, CFrame.new(x / 2, y / 2, 0.9) * CFrame.Angles(0, 0, -math.atan2(x, y)), WHITE)
	end
	emitter(s.Torso, { Texture = SPARKLE, Colors = { Color3.fromRGB(150, 225, 255) }, Size = { 0.35, 0.1 }, Life = 1.4, Speed = 3, Spread = 60, Rise = 3, Rate = 9, Glow = 0.4 })
	return { Body = function(t: number)
		local up = math.min(t / 1.2, 1)
		return CFrame.new(0, up * (1.5 + math.sin(t * 2.1) * 0.3), 0) * CFrame.Angles(math.sin(t * 1.3) * 0.1 * up, 0, math.sin(t * 1.7) * 0.14 * up)
	end }
end

-- a dragon's breath every few seconds, steam from both ears
function LOOKS.chili(s: Eater): Look
	local gap, len = 3.4, 1.2
	local jaw = stick(s, "Mouth", BLOCK, Vector3.new(0.5, 0.3, 0.2), s.Head, mouth(s) * CFrame.new(0, 0, -0.05), WHITE)
	jaw.Transparency = 1
	local full = quality() == "Full"
	local flames = emitter(jaw, { Texture = FIRE, Colors = { Color3.fromRGB(255, 225, 90), Color3.fromRGB(255, 60, 20) }, Size = { 0.6, 2.8 }, Life = 0.55, Speed = 22, Spread = 9, Rise = 6, Rate = 70, Glow = 0.9, Face = Enum.NormalId.Front })
	flames.Enabled = false
	for _, side in { -1, 1 } do
		local ear = stick(s, "Ear", BALL, Vector3.one * 0.3, s.Head, CFrame.new(side * s.Head.Size.X / 2, 0, 0), WHITE)
		ear.Transparency = 1
		emitter(ear, { Texture = SMOKE, Colors = { WHITE }, Size = { 0.3, 1.2 }, Life = 0.8, Speed = 5, Spread = 12, Rise = 4, Rate = 8, Clear = 0.5, Face = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right })
	end
	local cheeks = {}
	for _, side in { -1, 1 } do
		table.insert(cheeks, (stick(s, "Cheek", BALL, Vector3.one * s.Head.Size.Y * 0.36, s.Head, CFrame.new(side * s.Head.Size.Z * 0.34, -s.Head.Size.Y * 0.14, -s.Head.Size.Z * 0.4), Color3.fromRGB(255, 70, 50), Enum.Material.Neon)))
	end
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Enabled = Color3.fromRGB(255, 130, 40), 12, 3, false
	light.Parent = jaw
	local on = false
	return { Tick = function(t: number)
		local fire = t > 0.8 and (t - 0.8) % gap < len
		if fire ~= on then
			on = fire
			flames.Enabled = fire and quality() ~= "Off"
			light.Enabled = fire and full
			if fire then
				Sounds.PlayAt("FoodFire", s.Head)
				if t < 2 then
					word(s.Head.Position + Vector3.new(0, 2, 0), "HOT HOT HOT!", Color3.fromRGB(255, 120, 50))
				end
			end
		end
	end }
end

-- a belly like a beach ball and a waddle that shakes the street
function LOOKS.burger(s: Eater): Look
	local z = s.Torso.Size
	local d = math.clamp(z.X * 2.1, 2.5, 5)
	local belly, weld = stick(s, "Belly", BALL, Vector3.one * d, s.Torso, CFrame.new(0, -z.Y * 0.3, -d * 0.12), s.Torso.Color)
	stick(s, "BellyButton", BALL, Vector3.one * 0.35, belly, CFrame.new(0, -d * 0.08, -d * 0.48), s.Torso.Color:Lerp(INK, 0.45))
	for _, side in { -1, 1 } do
		stick(s, "Cheek", BALL, Vector3.one * s.Head.Size.Y * 0.5, s.Head, CFrame.new(side * s.Head.Size.Z * 0.42, -s.Head.Size.Y * 0.18, -s.Head.Size.Z * 0.3), s.Head.Color)
	end
	-- the last bite stays on top
	local top = s.Head.Size.Y / 2
	for i, l in { { 0.35, 1.7, "#E8A24C" }, { 0.2, 1.8, "#F2495C" }, { 0.16, 1.95, "#7BC950" }, { 0.5, 1.7, "#D98B36" } } do
		stick(s, "Burger", CYLINDER, Vector3.new(l[1] :: number, l[2] :: number, l[2] :: number), s.Head, CFrame.new(0, top + 0.05 + i * 0.27, 0) * UP, Color3.fromHex(l[3] :: string))
	end
	local rest = weld.C0
	local walk = walker(s)
	local step = 0
	return { Body = function(t: number, dt: number)
		local phase, w = walk(dt)
		weld.C0 = rest * CFrame.new(0, math.sin(phase * 2) * 0.16 * w + math.sin(t * 2) * 0.04, 0)
		local n = math.floor(phase / math.pi)
		if n ~= step then
			step = n
			if s.Grounded then
				Sounds.PlayAt("Land", s.Root, { Volume = 0.35, Pitch = 0.8, MaxDistance = 60 })
				if s.Mine and quality() ~= "Off" then
					Feel.Kick(0.12)
				end
			end
		end
		return CFrame.Angles(0, 0, math.sin(phase) * 0.17 * w)
	end }
end

-- the head sits in an ice cube and the rest shivers
function LOOKS.slushie(s: Eater): Look
	local d = headSize(s) * 1.75
	local ice = stick(s, "IceCube", BLOCK, Vector3.one * d, s.Head, CFrame.new(0, d * 0.08, 0), Color3.fromRGB(150, 220, 255), Enum.Material.Ice)
	ice.Transparency = 0.42
	for i, x in { -0.32, 0.02, 0.3 } do -- icicles
		stick(s, "Icicle", CYLINDER, Vector3.new(0.4 + i * 0.12, 0.16, 0.16), s.Head, CFrame.new(x * d, -d * 0.42 - 0.2 - i * 0.05, -d * 0.44) * UP, Color3.fromRGB(205, 240, 255))
	end
	stick(s, "Straw", CYLINDER, Vector3.new(1.8, 0.22, 0.22), s.Head, CFrame.new(d * 0.22, d * 0.8, 0) * CFrame.Angles(0, 0, math.rad(75)), Color3.fromRGB(255, 90, 120))
	emitter(ice, { Texture = SMOKE, Colors = { Color3.fromRGB(215, 240, 255) }, Size = { 0.6, 1.8 }, Life = 1.3, Speed = 1.5, Spread = 180, Rise = -2, Rate = 7, Clear = 0.65 })
	local brr = timer(6, 1)
	return {
		Body = function(t: number)
			return CFrame.new(math.sin(t * 47) * 0.05, 0, math.sin(t * 39) * 0.03) * CFrame.Angles(0, math.sin(t * 43) * 0.04, 0)
		end,
		Tick = function(t: number)
			if brr(t) then
				word(s.Head.Position + Vector3.new(0, 2.4, 0), "BRRRR!", Color3.fromRGB(150, 220, 255))
				Sounds.PlayAt("IceHit", s.Head, { Volume = 0.4 })
			end
		end,
	}
end

-- jet power
function LOOKS.burrito(s: Eater): Look
	local tail = stick(s, "Tail", BLOCK, Vector3.new(0.6, 0.4, 0.2), s.Torso, CFrame.new(0, -s.Torso.Size.Y * 0.75, s.Torso.Size.Z * 0.6), WHITE)
	tail.Transparency = 1
	local green = Color3.fromRGB(150, 210, 70)
	local gas = emitter(tail, { Texture = SMOKE, Colors = { green, Color3.fromRGB(110, 150, 50) }, Size = { 0.6, 2.6 }, Life = 1.2, Speed = 9, Spread = 22, Rise = 3, Clear = 0.35, Face = Enum.NormalId.Back })
	emitter(tail, { Texture = SMOKE, Colors = { green }, Size = { 0.4, 1.2 }, Life = 1.5, Speed = 1.5, Spread = 60, Rise = 1, Rate = 4, Clear = 0.6, Face = Enum.NormalId.Back })
	-- the burrito itself, tucked behind the ear like a pencil
	local h = s.Head.Size
	stick(s, "Burrito", CYLINDER, Vector3.new(1.5, 0.55, 0.55), s.Head, CFrame.new(h.X / 2 + 0.15, h.Y * 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0.25), Color3.fromRGB(235, 205, 150))
	stick(s, "Foil", CYLINDER, Vector3.new(0.7, 0.6, 0.6), s.Head, CFrame.new(h.X / 2 + 0.15, h.Y * 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0.25) * CFrame.new(-0.45, 0, 0), Color3.fromRGB(200, 205, 215), Enum.Material.Metal)
	local nextAt, kick, n = 0.8, 0, 0
	return {
		Tick = function(t: number, dt: number)
			kick = math.max(0, kick - dt * 3)
			if t >= nextAt then
				nextAt = t + (if s.Moving then rng:NextNumber(1, 2) else rng:NextNumber(2.5, 4))
				kick, n = 1, n + 1
				burst(gas, 14)
				Sounds.PlayAt("ToyFart", s.Root, { Pitch = rng:NextNumber(0.8, 1.6), Volume = 0.6 })
				if n % 3 == 1 then
					word(tail.Position + Vector3.new(0, 1, 0), "PFFFT!", green, 1.5)
				end
			end
		end,
		Body = function()
			return CFrame.new(0, kick * 0.35, -kick * 0.3) * CFrame.Angles(-kick * 0.22, 0, 0)
		end,
	}
end

-- you are what you eat
function LOOKS.melon(s: Eater): Look
	local d = headSize(s) * 1.9
	local at = CFrame.new(0, d * 0.12, 0)
	local melon = stick(s, "Melon", BALL, Vector3.one * d, s.Head, at, Color3.fromRGB(70, 170, 70))
	for i = 0, 3 do
		stick(s, "Stripe", CYLINDER, Vector3.new(0.22, d * 1.012, d * 1.012), s.Head, at * CFrame.Angles(0, i * math.pi / 4 + math.pi / 8, 0), Color3.fromRGB(30, 100, 45))
	end
	stick(s, "Stem", CYLINDER, Vector3.new(0.5, 0.2, 0.2), s.Head, at * CFrame.new(0.05, d / 2 + 0.15, 0) * CFrame.Angles(0, 0, math.rad(70)), Color3.fromRGB(110, 85, 45))
	for _, side in { -1, 1 } do
		local eye = at * CFrame.new(side * d * 0.17, d * 0.1, -d * 0.45)
		stick(s, "Eye", BALL, Vector3.one * d * 0.2, s.Head, eye, WHITE)
		stick(s, "Pupil", BALL, Vector3.one * d * 0.1, s.Head, eye * CFrame.new(0, 0, -d * 0.07), INK)
	end
	local lips = stick(s, "Bite", BALL, Vector3.one * d * 0.36, s.Head, at * CFrame.new(0, -d * 0.18, -d * 0.36), Color3.fromRGB(245, 65, 80))
	local seeds = emitter(lips, { Texture = SPARKLE, Colors = { INK }, Size = { 0.35, 0.3 }, Life = 0.9, Speed = 20, Spread = 14, Rise = -35, Clear = 0, Face = Enum.NormalId.Front })
	local spit = timer(3.5, 1.5)
	local n = 0
	return { Tick = function(t: number)
		if spit(t) then
			burst(seeds, 12)
			n += 1
			Sounds.PlayAt("Notify", s.Head, { Pitch = 1.9, Volume = 0.45, MaxDistance = 60 })
			if n % 2 == 1 then
				word(melon.Position + Vector3.new(0, 2, 0), "PTOO!", Color3.fromRGB(255, 90, 110), 1.6)
			end
		end
	end }
end

-- a bubble grows out of the mouth until it can't
function LOOKS.gum(s: Eater): Look
	local pink = Color3.fromRGB(255, 130, 195)
	local gap, max = 4.6, headSize(s) * 2.3
	local at = mouth(s)
	local bubble, weld = stick(s, "Bubble", BALL, Vector3.one * 0.3, s.Head, at, pink)
	bubble.Transparency = 0.18
	bubble.Reflectance = 0.12
	local splat = stick(s, "Splat", BALL, Vector3.one * s.Head.Size.Y * 0.62, s.Head, at * CFrame.new(0, 0, s.Head.Size.Z * 0.12), pink)
	local bits = emitter(splat, { Texture = SPARKLE, Colors = { pink }, Size = { 0.6, 0.2 }, Life = 0.7, Speed = 14, Spread = 180, Rise = -20, Clear = 0 })
	local round = 0
	return { Tick = function(t: number)
		local n = math.floor(t / gap)
		if n ~= round then
			round = n
			burst(bits, 22)
			Sounds.PlayAt("PrankPop", s.Head, { Volume = 0.4 })
			word(s.Head.Position + Vector3.new(0, 2, 0), "POP!", pink, 2.4)
		end
		local k = t % gap / gap
		local d = 0.3 + (max - 0.3) * k ^ 1.4 + math.sin(t * 18) * 0.05 * k
		bubble.Size = Vector3.one * d
		weld.C0 = at * CFrame.new(0, 0, -d / 2 + 0.1)
	end }
end

-- a full bucket on the head, still very hot
function LOOKS.popcorn(s: Eater): Look
	local d = headSize(s) * 1.25
	local top = s.Head.Size.Y / 2
	stick(s, "Bucket", CYLINDER, Vector3.new(1.3, d, d), s.Head, CFrame.new(0, top + 0.6, 0) * UP, WHITE)
	for i = 0, 3 do -- red stripes: blocks through the bucket
		stick(s, "Stripe", BLOCK, Vector3.new(d * 0.2, 1.28, d * 1.01), s.Head, CFrame.new(0, top + 0.6, 0) * CFrame.Angles(0, i * math.pi / 4, 0), Color3.fromRGB(225, 50, 60))
	end
	for i = 0, 5 do
		local a = i * math.pi / 3
		stick(s, "Corn", BALL, Vector3.one * d * 0.42, s.Head, CFrame.new(math.cos(a) * d * 0.28, top + 1.3 + (i % 2) * 0.12, math.sin(a) * d * 0.28), if i % 2 == 0 then Color3.fromRGB(255, 248, 220) else Color3.fromRGB(255, 226, 140))
	end
	local nextAt, hop = 0.5, 0
	return {
		Tick = function(t: number, dt: number)
			hop = math.max(0, hop - dt * 7)
			if t >= nextAt then
				nextAt = t + rng:NextNumber(0.12, if s.Moving then 0.45 else 0.8)
				hop = 1
				if quality() ~= "Off" then
					popcorn((s.Head.CFrame * CFrame.new(0, top + 1.5, 0)).Position)
				end
				Sounds.PlayAt("Notify", s.Head, { Pitch = rng:NextNumber(1.6, 2.4), Volume = 0.22, MaxDistance = 50 })
			end
		end,
		Body = function()
			return CFrame.new(0, hop * 0.12, 0)
		end,
	}
end

-- an egg every few seconds, and what is in it
function LOOKS.egg(s: Eater): Look
	local top = s.Head.Size.Y / 2
	for i = 0, 2 do -- comb
		stick(s, "Comb", BALL, Vector3.one * (0.75 - math.abs(i - 1) * 0.15), s.Head, CFrame.new(0, top + 0.2 - math.abs(i - 1) * 0.1, (i - 1) * 0.5), Color3.fromRGB(235, 50, 60))
	end
	stick(s, "Beak", BLOCK, Vector3.new(0.42, 0.3, 0.7), s.Head, mouth(s) * CFrame.new(0, 0.12, -0.25), Color3.fromRGB(255, 150, 40))
	for i = -1, 1 do -- tail feathers
		stick(s, "Feather", BLOCK, Vector3.new(0.45, 1.5, 0.15), s.Torso, CFrame.new(i * 0.4, -s.Torso.Size.Y * 0.35, s.Torso.Size.Z / 2) * CFrame.Angles(math.rad(50), 0, i * -0.4) * CFrame.new(0, 0.6, 0), if i == 0 then WHITE else Color3.fromRGB(240, 225, 195))
	end
	local lay = timer(4, 1.2)
	local squat = 0
	return {
		Tick = function(t: number, dt: number)
			squat = math.max(0, squat - dt * 2.5)
			if lay(t) then
				squat = 1
				layEgg(s)
			end
		end,
		Body = function()
			return CFrame.new(0, -math.sin(squat * math.pi) * 0.35, 0)
		end,
	}
end

-- disco ball, moving lights, and a body that can't stand still
function LOOKS.donut(s: Eater): Look
	local top = s.Head.Size.Y / 2
	local at = CFrame.new(0, top + 1.9, 0)
	local ball, spin = stick(s, "DiscoBall", BALL, Vector3.one * 1.8, s.Head, at, Color3.fromRGB(215, 220, 235), Enum.Material.Foil)
	ball.Reflectance = 0.35
	-- a frosted donut under it
	for i = 0, 7 do
		local a = i * math.pi / 4
		stick(s, "Donut", BALL, Vector3.one * 0.85, s.Head, CFrame.new(math.cos(a) * 0.95, top + 0.35, math.sin(a) * 0.95), if i % 2 == 0 then Color3.fromRGB(255, 130, 190) else Color3.fromRGB(255, 150, 205))
	end
	local lights, welds = {}, {}
	for i = 1, 4 do
		lights[i], welds[i] = stick(s, "Spot", BALL, Vector3.one * 0.5, s.Head, at, WHITE, Enum.Material.Neon)
	end
	local lamp: PointLight? = nil
	if quality() == "Full" then
		local l = Instance.new("PointLight")
		l.Range, l.Brightness = 14, 2.5
		l.Parent = ball
		lamp = l
	end
	emitter(ball, { Texture = SPARKLE, Colors = { WHITE }, Size = { 0.5, 0 }, Life = 0.8, Speed = 7, Spread = 180, Rate = 8, Glow = 1 })
	return {
		Tick = function(t: number)
			spin.C0 = at * CFrame.Angles(0, t * 2, 0)
			for i, p in lights do
				local a = t * 2.6 + i * math.pi / 2
				welds[i].C0 = at * CFrame.new(math.cos(a) * 2, math.sin(t * 3 + i) * 0.5, math.sin(a) * 2)
				p.Color = Color3.fromHSV((t * 0.25 + i / 4) % 1, 0.75, 1)
			end
			if lamp then
				lamp.Color = Color3.fromHSV(t * 0.35 % 1, 0.8, 1)
			end
		end,
		Body = function(t: number)
			local beat = t * math.pi * 2 -- 120 bpm
			return CFrame.new(math.sin(beat / 2) * 0.22, math.abs(math.sin(beat)) * 0.28, 0) * CFrame.Angles(0, math.sin(beat / 2) * 0.35, math.sin(beat / 2) * 0.08)
		end,
	}
end

-- walks on the head
function LOOKS.cake(s: Eater): Look
	-- feet go where the head was. Measured now, while the body still hangs normally
	local above = s.Root.CFrame:PointToObjectSpace(s.Head.Position).Y + s.Head.Size.Y / 2
	local lift = above - feetY(s) + 0.3
	local sole = CFrame.new(0, -s.Torso.Size.Y / 2 - 0.4, s.Torso.Size.Z / 2 + 0.7) * CFrame.Angles(math.pi, 0, 0)
	stick(s, "Plate", CYLINDER, Vector3.new(0.15, 2.4, 2.4), s.Torso, sole * CFrame.new(0, -0.1, 0) * UP, WHITE)
	stick(s, "Cake", CYLINDER, Vector3.new(0.8, 1.7, 1.7), s.Torso, sole * CFrame.new(0, 0.35, 0) * UP, Color3.fromRGB(255, 190, 110))
	stick(s, "Icing", CYLINDER, Vector3.new(0.25, 1.8, 1.8), s.Torso, sole * CFrame.new(0, 0.8, 0) * UP, Color3.fromRGB(255, 140, 180))
	stick(s, "Cherry", BALL, Vector3.one * 0.45, s.Torso, sole * CFrame.new(0, 1.1, 0), Color3.fromRGB(220, 25, 50))
	local walk = walker(s)
	local step = 0
	return { Body = function(t: number, dt: number)
		local phase, w = walk(dt)
		local n = math.floor(phase / math.pi)
		if n ~= step then
			step = n
			if s.Grounded then
				Sounds.PlayAt("NpcBonk", s.Root, { Volume = 0.35 })
			end
		end
		local k = math.min(t / 0.6, 1)
		k = k * k * (3 - 2 * k)
		return CFrame.new(0, lift * k + math.sin(k * math.pi) + math.abs(math.sin(phase)) * 0.4 * w, 0) * CFrame.Angles(0, 0, math.pi * k + math.sin(t * 2) * 0.05)
	end }
end

----------------------------------------------------------------------
-- The joint between the root and the body. C0 is not touched by animations and emotes, so they go on as always.
----------------------------------------------------------------------
local function rootJoint(char: Model, root: BasePart): any?
	for _, d in char:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 == root and (d.Name == "Root" or d.Name == "RootJoint") then
			return d
		elseif d.ClassName == "AnimationConstraint" and d.Name == "Root" then -- upgraded avatars
			local a = (d :: any).Attachment0
			return if a and a.Parent == root then a else nil
		end
	end
	return nil
end

local function moveBody(s: Eater, offset: CFrame?)
	local j = s.Joint
	if not j or not j.Parent then
		return
	end
	local key = if j:IsA("Attachment") then "CFrame" else "C0"
	if s.Base == nil or j[key] ~= s.Written then -- first time, or the avatar was scaled meanwhile
		s.Base = j[key]
	end
	j[key] = if offset then offset * (s.Base :: CFrame) else s.Base
	s.Written = j[key]
end

----------------------------------------------------------------------
-- Everybody
----------------------------------------------------------------------
local function remove(p: Player, finished: boolean)
	local s = eaters[p]
	if not s then
		return
	end
	eaters[p] = nil
	if s.Look.Body then
		moveBody(s, nil)
	end
	s.Folder:Destroy()
	if s.Head.Parent and s.Char.Parent and not Feel.Far(s.Head.Position) then
		Feel.Impact(s.Head.Position, 0.25, WHITE)
		if finished then
			Sounds.PlayAt("FoodBurp", s.Head)
			word(s.Head.Position + Vector3.new(0, 2, 0), "BUUURP!", Color3.fromRGB(170, 225, 90), 2)
		end
	end
end

local function create(p: Player, char: Model, id: string, at: number, now: number)
	local make = LOOKS[id]
	local head, root = char:FindFirstChild("Head"), char:FindFirstChild("HumanoidRootPart")
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not make or not head or not head:IsA("BasePart") or not torso or not torso:IsA("BasePart") or not root or not root:IsA("BasePart") then
		failedAt[char] = now + 0.5
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = id
	folder.Parent = holder
	local s: Eater = {
		Char = char, Id = id, At = at, Head = head, Torso = torso, Root = root, Hum = char:FindFirstChildOfClass("Humanoid"),
		Folder = folder, Parts = {}, Look = {}, Hidden = nil,
		Joint = nil, Base = nil, Written = nil,
		Speed = 0, Moving = false, Grounded = true, Mine = p == me,
	}
	eaters[p] = s
	s.Look = make(s)
	if s.Look.Body then
		s.Joint = rootJoint(char, root)
	end
	if now - at < 1 then -- not for somebody who only came into view
		Sounds.PlayAt("FoodEat", head)
		Feel.Impact(head.Position, 0.3, WeirdFood.ById[id].Color)
		word(head.Position + Vector3.new(0, 2, 0), "NOM NOM!", WeirdFood.ById[id].Color, 2)
	end
end

local function draw(s: Eater, dt: number, now: number, eye: Vector3)
	local v = s.Root.AssemblyLinearVelocity
	s.Speed = Vector3.new(v.X, 0, v.Z).Magnitude
	s.Moving = s.Speed > 1.5
	s.Grounded = math.abs(v.Y) < 4
	local t = math.max(0, now - s.At)
	if s.Look.Tick then
		s.Look.Tick(t, dt)
	end
	if s.Look.Body then
		moveBody(s, s.Look.Body(t, dt))
	end
	local hidden = s.Mine and (eye - s.Head.Position).Magnitude < NEAR_CAMERA
	if hidden ~= s.Hidden then
		s.Hidden = hidden
		for _, part in s.Parts do
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	local eye = workspace.CurrentCamera.CFrame.Position
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local id, at = nil :: any, nil :: any
		if char and char.Parent and not char:GetAttribute("Disguise") then
			id, at = char:GetAttribute("FoodEffect"), char:GetAttribute("FoodAt")
		end
		local s = eaters[p]
		if type(id) ~= "string" or type(at) ~= "number" then
			if s then
				remove(p, s.Char == char and now - s.At >= WeirdFood.Seconds - 0.5)
			end
			continue
		end
		if s and (s.Char ~= char or s.Id ~= id or s.At ~= at or not s.Head.Parent or not s.Torso.Parent or not s.Root.Parent) then
			remove(p, false)
			s = nil
		end
		local seen = ((char :: Model):GetPivot().Position - eye).Magnitude < SEE
		if s and not seen then
			remove(p, false)
		elseif not s and seen and now >= (failedAt[char :: Model] or 0) then
			create(p, char :: Model, id, at, now)
			s = eaters[p]
		end
		if s and eaters[p] == s then
			draw(s, dt, now, eye)
		end
	end
	for i = #critters, 1, -1 do
		local c = critters[i]
		c.T += dt
		if c.T >= c.Life then
			table.remove(critters, i)
			for _, part in c.Parts do
				part:Destroy()
			end
		else
			c.Step(c.T, dt)
		end
	end
end)
Players.PlayerRemoving:Connect(function(p: Player)
	remove(p, false)
end)
