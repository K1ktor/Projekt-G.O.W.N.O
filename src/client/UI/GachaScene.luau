-- GachaScene: anime "summon" cutscene for a mega drop (for now only the test capsule in the showroom uses it).
--
--   IDLE     0.0  the capsule waits on an altar above the clouds
--   CHARGE   1.6  it shakes, the magic circle spins up, its colour climbs blue -> purple -> gold
--   LAUNCH   3.4  a giant beam shoots into the sky and the camera flies after its head through the clouds
--   APEX     6.5  the head bursts into a huge magic circle, the colour turns into the rarity colour
--   RAYS     7.9  rays strike down from the circle, the camera dives with them
--   IMPACT   9.8  white flash: a black silhouette stands in the pillar of light, then three quick close-ups
--   REVEAL  12.2  the silhouette turns into the influencer, name + stars slam in, tap to leave
--
-- The picture depends only on the time t: Stage:Update(t) places every part, the camera and the UI. That makes
-- SKIP a plain jump to REVEAL and lets the scene be rendered outside Roblox. Everything is local and temporary.
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Models = Shared:WaitForChild("Models")
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local GachaCapsule = require(Models:WaitForChild("GachaCapsule"))
local Theme = require(script.Parent.Theme)

local GachaScene = {}

----------------------------------------------------------------------
-- Timeline and look
----------------------------------------------------------------------
local T = { CHARGE = 1.6, PURPLE = 2.2, GOLD = 2.8, LAUNCH = 3.4, APEX = 6.5, RAYS = 7.9, IMPACT = 9.8, CLOSE = 10.6, REVEAL = 12.2 }
GachaScene.Times = T
local CLOSE_LEN = (T.REVEAL - T.CLOSE) / 3

local ORIGIN = CFrame.new(9000, 1500, -9000) -- far from the map; stage top at y = 0, camera looks along +Z
local SKY = 700 -- height where the beam bursts
local SKY_R = 120 -- radius of the circle in the sky
local GROUND_R = 15

local BLUE = Color3.fromRGB(70, 170, 255)
local PURPLE = Color3.fromRGB(180, 80, 255)
local GOLD = Color3.fromRGB(255, 200, 60)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local FONT = Enum.Font.LuckiestGuy
local SINK = "GachaScene_InputSink"
local STEP = "GachaSceneStep"

-- { time, sound, volume, pitch }
local SOUNDS = {
	{ 0.1, "Whoosh", 0.5, 0.6 },
	{ T.CHARGE, "BeamCharge", 0.7, 0.8 },
	{ T.CHARGE + 0.05, "Unlock", 0.4, 0.8 },
	{ T.PURPLE, "WinRare", 0.5, 0.95 },
	{ T.GOLD, "WinEpic", 0.6, 1.1 },
	{ T.LAUNCH, "BeamFire", 1, 1 },
	{ T.LAUNCH + 0.05, "Explosion", 0.8, 0.8 },
	{ T.LAUNCH + 0.9, "Whoosh", 0.7, 0.7 },
	{ T.LAUNCH + 1.6, "Whoosh", 0.7, 0.9 },
	{ T.LAUNCH + 2.2, "Whoosh", 0.7, 1.1 },
	{ T.APEX, "Firework", 1, 0.8 },
	{ T.APEX + 0.1, "WinEpic", 0.7, 0.8 },
	{ T.RAYS, "Zap", 0.6, 0.8 },
	{ T.RAYS + 0.3, "Zap", 0.5, 1 },
	{ T.RAYS + 0.6, "Zap", 0.5, 1.2 },
	{ T.RAYS + 0.9, "JumpLaunch", 0.8, 0.8 },
	{ T.IMPACT, "RebirthBoom", 0.7, 1.1 },
	{ T.CLOSE, "HeavyHit", 0.7, 0.8 },
	{ T.CLOSE + CLOSE_LEN, "HeavyHit", 0.7, 0.95 },
	{ T.CLOSE + 2 * CLOSE_LEN, "HeavyHit", 0.8, 1.1 },
	{ T.REVEAL, "WinLegendary", 0.9, 1 },
	{ T.REVEAL + 0.02, "Explosion", 0.6, 1 },
	{ T.REVEAL + 0.3, "Boom", 0.6, 1 },
}

----------------------------------------------------------------------
-- Math
----------------------------------------------------------------------
-- 0..1 progress of t between a and b
local function span(t: number, a: number, b: number): number
	return math.clamp((t - a) / (b - a), 0, 1)
end
local function smooth(u: number): number
	return u * u * (3 - 2 * u)
end
local function outCubic(u: number): number
	return 1 - (1 - u) ^ 3
end
local function outBack(u: number): number
	return 1 + 2.7 * (u - 1) ^ 3 + 1.7 * (u - 1) ^ 2
end
local function lerp(a: number, b: number, u: number): number
	return a + (b - a) * u
end
-- repeatable "random" number 0..1, so every frame agrees on where things are
local function hash(i: number, salt: number): number
	local x = math.sin(i * 127.1 + salt * 311.7) * 43758.5453
	return x - math.floor(x)
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cylinders point along X

-- height of the beam head
local function headY(t: number): number
	local u = span(t, T.LAUNCH, T.APEX)
	return lerp(GachaCapsule.Center, SKY, u * u * (1.9 - 0.9 * u))
end

local function starsFor(order: number): number
	return math.clamp(order - 1, 3, 6)
end

----------------------------------------------------------------------
-- Stage: all parts of the scene + the UI
----------------------------------------------------------------------
local Stage = {}
Stage.__index = Stage

local function newPart(parent: Instance, name: string, shape: string, color: Color3, material: Enum.Material?): any
	local p = Instance.new("Part")
	p.Name = name
	if shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "Ellipsoid" then
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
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

local HIDDEN = CFrame.new(0, -400, 0)
local function hide(p: any)
	if p.Transparency < 1 then
		p.Transparency = 1
		p.CFrame = ORIGIN * HIDDEN
	end
end

-- Magic circle in its own XZ plane: three rings, a star and small runes. Unit radius, scaled in placeCircle.
local function newCircle(parent: Instance): any
	local bars = {}
	local function bar(x: number, z: number, yaw: number, len: number, w: number, layer: number)
		table.insert(bars, { Part = newPart(parent, "Circle", "Block", WHITE), X = x, Z = z, Yaw = yaw, Len = len, W = w, Layer = layer })
	end
	for layer, ring in { { 1, 40, 0.022 }, { 0.86, 32, 0.012 }, { 0.42, 20, 0.02 } } do
		local r, n = ring[1], ring[2]
		for i = 1, n do
			local a = i / n * math.pi * 2
			bar(math.cos(a) * r, math.sin(a) * r, -a, 2 * r * math.tan(math.pi / n) * 1.03, ring[3], layer)
		end
	end
	for i = 0, 6 do -- seven-pointed star between the rings
		local a, b = i / 7 * math.pi * 2, (i + 3) / 7 * math.pi * 2
		local x1, z1, x2, z2 = math.cos(a) * 0.84, math.sin(a) * 0.84, math.cos(b) * 0.84, math.sin(b) * 0.84
		bar((x1 + x2) / 2, (z1 + z2) / 2, math.atan2(x2 - x1, z2 - z1), math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2), 0.011, 2)
	end
	for i = 1, 14 do -- runes between the outer rings
		local a = i / 14 * math.pi * 2
		bar(math.cos(a) * 0.93, math.sin(a) * 0.93, -a + math.rad(if i % 2 == 0 then 45 else 90), if i % 2 == 0 then 0.06 else 0.09, 0.016, 1)
	end
	return { Bars = bars, Shown = false }
end

local function placeCircle(c: any, cf: CFrame, radius: number, spin: number, color: Color3, alpha: number)
	if alpha <= 0.01 or radius <= 0.05 then
		if c.Shown then
			c.Shown = false
			for _, b in c.Bars do
				hide(b.Part)
			end
		end
		return
	end
	c.Shown = true
	local layers = { cf * CFrame.Angles(0, spin, 0), cf * CFrame.Angles(0, -spin * 0.7, 0), cf * CFrame.Angles(0, spin * 1.8, 0) }
	local thick = math.max(0.06, radius * 0.006)
	for _, b in c.Bars do
		local p = b.Part
		p.Size = Vector3.new(b.W * radius, thick, b.Len * radius)
		p.CFrame = layers[b.Layer] * CFrame.new(b.X * radius, 0, b.Z * radius) * CFrame.Angles(0, b.Yaw, 0)
		p.Color = color
		p.Transparency = 1 - alpha
	end
end

-- upright beam between two heights at stage point (x, z)
local function placeBeam(p: any, x: number, z: number, y0: number, y1: number, width: number, color: Color3, alpha: number)
	if alpha <= 0.01 or width <= 0.05 or y1 - y0 <= 0.05 then
		hide(p)
		return
	end
	p.Size = Vector3.new(y1 - y0, width, width)
	p.CFrame = ORIGIN * CFrame.new(x, (y0 + y1) / 2, z) * UPRIGHT
	p.Color = color
	p.Transparency = 1 - alpha
end

function GachaScene.NewStage(influencerId: string, gui: any): any
	local self = setmetatable({}, Stage) :: any
	local inf = Config.Influencers[influencerId]
	local rarity = Config.Rarities[inf.Rarity]
	self.Inf, self.Rarity = inf, rarity
	self.Color = if rarity.Name == "Secret" then Color3.fromRGB(255, 40, 230) else rarity.Color
	self.Stars = starsFor(rarity.Order)
	local folder = Instance.new("Folder")
	folder.Name = "LocalGachaScene"
	self.Folder = folder

	-- altar
	local function solid(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?): any
		local p = newPart(folder, name, shape, color, mat or Enum.Material.SmoothPlastic)
		p.Size = size
		p.CFrame = ORIGIN * cf
		return p
	end
	local stone, stone2, gold = Color3.fromRGB(58, 48, 98), Color3.fromRGB(38, 31, 70), Color3.fromRGB(255, 205, 90)
	for i, d in { { 1, 40, stone }, { 1.4, 44, stone2 }, { 5, 36, stone2 }, { 7, 25, Color3.fromRGB(30, 24, 56) }, { 9, 12, Color3.fromRGB(24, 19, 46) } } do
		local y = ({ -0.5, -1.7, -4.9, -10.9, -18.9 })[i]
		solid("Altar", "Cylinder", Vector3.new(d[1], d[2], d[2]), CFrame.new(0, y, 0) * UPRIGHT, d[3] :: any)
	end
	solid("AltarRim", "Cylinder", Vector3.new(0.25, 41, 41), CFrame.new(0, -0.62, 0) * UPRIGHT, gold, Enum.Material.Neon)
	for i = 0, 7 do
		local a = math.rad(22.5 + i * 45)
		local x, z = math.cos(a) * 18, math.sin(a) * 18
		local h = 7 + (i % 2) * 3
		solid("Pillar", "Block", Vector3.new(2, h, 2), CFrame.new(x, h / 2, z) * CFrame.Angles(0, -a, 0), stone)
		solid("PillarCap", "Block", Vector3.new(2.7, 0.6, 2.7), CFrame.new(x, h, z) * CFrame.Angles(0, -a, 0), gold, Enum.Material.Metal)
	end
	self.Crystals = {}
	for i = 0, 7 do
		local a = math.rad(22.5 + i * 45)
		table.insert(self.Crystals, { Part = newPart(folder, "Crystal", "Block", WHITE), X = math.cos(a) * 18, Z = math.sin(a) * 18, Y = 9.4 + (i % 2) * 3, I = i })
	end

	-- clouds: a sea below the altar and two layers the beam tears open
	self.Clouds = {}
	for i = 1, 26 do
		local a, r = hash(i, 1) * math.pi * 2, 60 + hash(i, 2) * 260
		local s = 60 + hash(i, 3) * 80
		local c = newPart(folder, "SeaCloud", "Ellipsoid", Color3.fromRGB(96, 78, 158):Lerp(Color3.fromRGB(176, 128, 204), hash(i, 4)), Enum.Material.SmoothPlastic)
		c.Size = Vector3.new(s, s * 0.24, s * 0.8)
		c.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, -34 - hash(i, 5) * 16, math.sin(a) * r)
	end
	for layer, y in { 170, 370 } do
		for i = 1, 26 do
			local c = newPart(folder, "Cloud", "Ellipsoid", Color3.fromRGB(178, 160, 228), Enum.Material.SmoothPlastic)
			local s = 34 + hash(i, layer + 6) * 34
			c.Size = Vector3.new(s, s * 0.2, s * 0.7)
			c.Transparency = 0.25
			table.insert(self.Clouds, { Part = c, A = i / 26 * math.pi * 2 + hash(i, 9), R = 26 + hash(i, layer + 12) * 75, Y = y + hash(i, 14) * 20 })
		end
	end
	-- stars of our own next to the flight path, so the climb has something to rush past
	for i = 1, 110 do
		local a, r = hash(i, 21) * math.pi * 2, 70 + hash(i, 22) * 330
		local s = 0.7 + hash(i, 23) * 1.8
		local p = newPart(folder, "Star", "Ball", if i % 4 == 0 then GOLD else Color3.fromRGB(215, 225, 255))
		p.Size = Vector3.new(s, s, s)
		p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, 40 + hash(i, 24) * 1000, math.sin(a) * r)
	end

	self.Streaks = {}
	for i = 1, 60 do
		local p = newPart(folder, "Streak", "Block", if i % 3 == 0 then GOLD else WHITE)
		local w = 0.25 + hash(i, 26) * 0.4
		p.Size = Vector3.new(w, 26 + hash(i, 27) * 50, w)
		table.insert(self.Streaks, p)
	end

	-- capsule
	local capsule, groups = ModelSpec.Build(GachaCapsule.build(), { origin = ORIGIN, anchored = true, name = "Capsule" })
	for _, p in capsule:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = false
		end
	end
	capsule.Parent = folder
	self.Capsule = {}
	for g, list in groups do
		for _, p in list do
			table.insert(self.Capsule, { Part = p, Group = g, Rel = ORIGIN:ToObjectSpace(p.CFrame), Transparency = p.Transparency })
		end
	end
	self.Shards = {}
	for i = 1, 16 do
		table.insert(self.Shards, newPart(folder, "Shard", "Block", if i % 3 == 0 then gold else Color3.fromRGB(207, 230, 255), Enum.Material.Neon))
	end

	self.Ground = newCircle(folder)
	self.Sky = newCircle(folder)
	self.Core = newPart(folder, "BeamCore", "Cylinder", WHITE)
	self.Glow = newPart(folder, "BeamGlow", "Cylinder", GOLD)
	self.Haze = newPart(folder, "BeamHaze", "Cylinder", GOLD)
	self.Head = newPart(folder, "Head", "Ball", WHITE)
	self.HeadGlow = newPart(folder, "HeadGlow", "Ball", GOLD)
	self.Flare = {}
	for i = 1, 4 do
		self.Flare[i] = newPart(folder, "Flare", "Ellipsoid", WHITE)
	end
	self.Helix = {}
	for i = 1, 44 do
		self.Helix[i] = newPart(folder, "Helix", "Ball", WHITE)
	end
	self.Motes = {}
	for i = 1, 36 do
		self.Motes[i] = newPart(folder, "Mote", "Ball", WHITE)
	end
	self.Rays = {}
	for i = 1, 16 do
		self.Rays[i] = { Outer = newPart(folder, "Ray", "Cylinder", WHITE), Inner = newPart(folder, "RayCore", "Cylinder", WHITE) }
	end
	self.Waves = {}
	for i = 1, 3 do
		self.Waves[i] = newPart(folder, "Wave", "Cylinder", WHITE)
	end
	self.Burst = {}
	for i = 1, 48 do
		self.Burst[i] = newPart(folder, "Burst", "Block", WHITE)
	end
	self.Back = {}
	for i = 1, 18 do
		self.Back[i] = newPart(folder, "BackRay", "Block", WHITE)
	end

	-- influencer without its podium
	local model = ModelLibrary.Influencer(influencerId, { origin = ORIGIN })
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p:GetAttribute("Group") == "set" then
			p:Destroy()
		end
	end
	local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
	self.Figure = {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Root" then
			p.CastShadow = false
			local rel = ORIGIN:ToObjectSpace(p.CFrame)
			local s = p.Size
			local rx, ry, rz = rel.RightVector * (s.X / 2), rel.UpVector * (s.Y / 2), rel.LookVector * (s.Z / 2)
			local h = Vector3.new(math.abs(rx.X) + math.abs(ry.X) + math.abs(rz.X), math.abs(rx.Y) + math.abs(ry.Y) + math.abs(rz.Y), math.abs(rx.Z) + math.abs(ry.Z) + math.abs(rz.Z))
			lo = lo:Min(rel.Position - h)
			hi = hi:Max(rel.Position + h)
			table.insert(self.Figure, { Part = p, Rel = rel })
		end
	end
	for _, f in self.Figure do -- feet on the altar
		f.Rel = CFrame.new(-(lo.X + hi.X) / 2, -lo.Y, 0) * f.Rel
	end
	self.FigSize = hi - lo
	model.Parent = folder
	self.Model = model
	local hl = Instance.new("Highlight")
	hl.Name = "Silhouette"
	hl.FillColor = BLACK
	hl.OutlineColor = self.Color
	hl.FillTransparency = 1
	hl.OutlineTransparency = 1
	hl.Adornee = model
	hl.Parent = model
	self.Silhouette = hl

	self.Light = Instance.new("PointLight")
	self.Light.Range = 60
	self.Light.Brightness = 0
	self.Light.Shadows = false
	local lamp = newPart(folder, "Lamp", "Block", WHITE)
	lamp.Transparency = 1
	lamp.Size = Vector3.new(1, 1, 1)
	lamp.CFrame = ORIGIN * CFrame.new(0, 8, -14)
	self.Light.Parent = lamp

	self:BuildUI(gui)
	return self
end

----------------------------------------------------------------------
-- UI (flat list of scale-only elements, all placed by Update)
----------------------------------------------------------------------
function Stage.BuildUI(self: any, gui: any)
	local function frame(name: string, color: Color3, z: number): any
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = z
		f.Parent = gui
		return f
	end
	local function label(name: string, text: string, color: Color3, z: number, stroke: number): any
		local l = Instance.new("TextLabel")
		l.Name = name
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.BackgroundTransparency = 1
		l.Font = FONT
		l.Text = text
		l.TextScaled = true
		l.TextColor3 = color
		l.TextTransparency = 1
		l.ZIndex = z
		l.Parent = gui
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(22, 12, 44)
		s.Thickness = stroke
		s.Transparency = 1
		s.Parent = l
		return l
	end
	local ui: any = { Lines = {}, Stars = {} }
	self.UI = ui
	for i = 1, 36 do -- anime speed lines around the close-ups
		ui.Lines[i] = frame("SpeedLine", WHITE, 2)
	end
	ui.BannerEdge = frame("BannerEdge", WHITE, 4)
	ui.Banner = frame("Banner", self.Color:Lerp(BLACK, 0.45), 5)
	ui.Name = label("InfluencerName", string.upper(self.Inf.Name), WHITE, 7, 4)
	ui.Rarity = label("Rarity", string.upper(self.Rarity.Name), self.Color:Lerp(WHITE, 0.3), 7, 3)
	ui.Quote = label("Quote", '"' .. tostring(self.Inf.Quote or "") .. '"', Color3.fromRGB(235, 228, 255), 11, 2)
	for i = 1, self.Stars do
		ui.Stars[i] = label("Star" .. i, "★", GOLD, 8, 3)
	end
	ui.Tap = label("Tap", if Theme.IsTouch() then "TAP TO CONTINUE" else "CLICK TO CONTINUE", WHITE, 11, 2)
	ui.Test = label("TestNote", "TEST DROP: nothing is added to your collection", Color3.fromRGB(205, 200, 230), 11, 2)
	ui.Top = frame("LetterTop", BLACK, 10)
	ui.Bottom = frame("LetterBottom", BLACK, 10)
	ui.Flash = frame("Flash", WHITE, 20)
end

local function showLabel(l: any, x: number, y: number, w: number, h: number, alpha: number, rot: number?)
	l.Visible = alpha > 0.01
	l.Position = UDim2.fromScale(x, y)
	l.Size = UDim2.fromScale(w, h)
	l.TextTransparency = 1 - alpha
	l.Rotation = rot or 0
	local s = l:FindFirstChildOfClass("UIStroke")
	if s then
		s.Transparency = 1 - alpha
	end
end

local function showFrame(f: any, x: number, y: number, w: number, h: number, alpha: number, rot: number?)
	f.Visible = alpha > 0.01
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundTransparency = 1 - alpha
	f.Rotation = rot or 0
end

function Stage.UpdateUI(self: any, t: number, aspect: number)
	local ui = self.UI
	local s = t - T.REVEAL

	local flash = math.max(
		1 - span(t, 0, 0.7),
		0.85 * (1 - span(t, T.LAUNCH, T.LAUNCH + 0.35)) * (if t >= T.LAUNCH then 1 else 0),
		0.6 * (1 - span(t, T.APEX, T.APEX + 0.5)) * (if t >= T.APEX then 1 else 0),
		if t >= T.IMPACT then 1 - span(t, T.IMPACT + 0.08, T.IMPACT + 0.6) else smooth(span(t, T.IMPACT - 0.22, T.IMPACT)),
		0.9 * (1 - span(t, T.REVEAL, T.REVEAL + 0.55)) * (if s >= 0 then 1 else 0)
	)
	showFrame(ui.Flash, 0.5, 0.5, 1.02, 1.02, flash)

	local bars = 0.085 * smooth(span(t, 0.3, 1)) * (1 - 0.35 * smooth(span(s, 0, 0.4)))
	showFrame(ui.Top, 0.5, bars / 2, 1.02, bars, 1)
	showFrame(ui.Bottom, 0.5, 1 - bars / 2, 1.02, bars, 1)

	-- speed lines: thin wedges pointing at the middle, redrawn 14 times a second
	local close = t >= T.CLOSE and s < 0
	local kick = s >= 0 and s < 0.35
	local tick = math.floor(t * 14)
	for i, f in ui.Lines do
		if close or kick then
			local a = (i + hash(i + tick, 31) * 0.8) / #ui.Lines * math.pi * 2
			local len = 0.18 + hash(i + tick, 32) * 0.22
			local r = 0.62 - len / 2 + hash(i + tick, 33) * 0.06
			-- radii in screen heights, x squeezed by the aspect ratio but stretched to reach the corners
			local x, y = math.cos(a) * r * math.max(aspect, 1), math.sin(a) * r
			showFrame(f, 0.5 + x / aspect, 0.5 + y, len * 1.5 / aspect, 0.004 + hash(i + tick, 34) * 0.008, if kick then 0.6 * (1 - s / 0.35) else 0.55, math.deg(math.atan2(y, x)))
		else
			f.Visible = false
		end
	end

	-- name plate
	local slide = outCubic(span(s, 0.15, 0.5))
	local on = if s >= 0.15 then 1 else 0
	showFrame(ui.BannerEdge, lerp(-0.7, 0.5, slide), 0.775, 1.3, 0.158, on, -3)
	showFrame(ui.Banner, lerp(1.7, 0.5, slide), 0.775, 1.3, 0.14, on * 0.96, -3)
	local pop = span(s, 0.4, 0.62)
	local k = lerp(2.4, 1, outCubic(pop))
	showLabel(ui.Name, 0.5, 0.775, 0.8 * k, 0.12 * k, pop, -3)
	local rp = outCubic(span(s, 0.6, 0.85))
	showLabel(ui.Rarity, lerp(0.2, 0.5, rp), 0.89, 0.5, 0.054, rp, -3)
	showLabel(ui.Quote, 0.5, 0.931, 0.7, 0.026, span(s, 1.6, 1.9))
	local n = #ui.Stars
	for i, l in ui.Stars do
		local u = span(s, 0.8 + i * 0.13, 1.02 + i * 0.13)
		local size = 0.07 * math.min(1, aspect) * lerp(2.6, 1, outCubic(u))
		showLabel(l, 0.5 + (i - (n + 1) / 2) * 0.066 * math.min(1, aspect) / aspect, 0.648 - (i - (n + 1) / 2) * 0.0035, size / aspect, size, u, (1 - u) * 160)
	end
	showLabel(ui.Tap, 0.5, 0.976, 0.4, 0.03, span(s, 2, 2.3) * (0.7 + 0.3 * math.sin(t * 5)))
	showLabel(ui.Test, 0.5, 0.028, 0.6, 0.028, span(s, 1.2, 1.5) * 0.9)
end

----------------------------------------------------------------------
-- 3D
----------------------------------------------------------------------
function Stage.Camera(self: any, t: number, aspect: number): (CFrame, number)
	local pos, look, fov
	local figH = self.FigSize.Y
	if t < T.LAUNCH then
		local a = smooth(span(t, 0, T.CHARGE))
		local b = smooth(span(t, T.CHARGE, T.LAUNCH))
		pos = Vector3.new(2.5, 10, -44):Lerp(Vector3.new(2, 3, -20), a):Lerp(Vector3.new(0, 1.6, -13), b)
		look = Vector3.new(0, 4.4, 0):Lerp(Vector3.new(0, 5.4, 0), b)
		fov = lerp(55, 46, b)
	elseif t < T.IMPACT then
		-- one flowing move: up behind the beam head, around it, then down again with the rays
		local up = span(t, T.LAUNCH, T.APEX)
		local down = span(t, T.RAYS + 0.1, T.IMPACT)
		local turn = smooth(span(t, T.LAUNCH, T.IMPACT)) * math.pi * 2
		local hold = smooth(span(t, T.APEX - 0.6, T.RAYS))
		local h = headY(t - 0.06 * smooth(up))
		local y = lerp(lerp(1.6, h - 26 - 16 * smooth(up), smooth(math.min(1, up * 3))), SKY - 96, hold)
		local r = lerp(lerp(13, 46, smooth(math.min(1, up * 2))), 128, hold)
		local lookY = lerp(math.max(5.4, h), SKY - 4, hold)
		local fall = down * down * (3 - 2 * down)
		y = lerp(y, 5, fall ^ 1.15)
		r = lerp(r, 25, fall)
		lookY = lerp(lookY, 5, smooth(math.min(1, down * 1.9)))
		pos = Vector3.new(-math.sin(turn) * r, y, -math.cos(turn) * r)
		look = Vector3.new(0, lookY, 0)
		fov = lerp(46, 78, outCubic(span(t, T.LAUNCH, T.LAUNCH + 0.35)))
	elseif t < T.CLOSE then
		local u = span(t, T.IMPACT, T.CLOSE)
		pos = Vector3.new(0, 1.3, lerp(-21, -18, outCubic(u)))
		look = Vector3.new(0, figH * 0.6, 0)
		fov = 52
	elseif t < T.REVEAL then
		-- three close-ups: legs from the side, chest from the other side, face
		local i = math.min(2, math.floor((t - T.CLOSE) / CLOSE_LEN))
		local u = (t - T.CLOSE) / CLOSE_LEN - i
		local shot = ({
			{ Vector3.new(6.5, 0.8, -4.5), Vector3.new(0, figH * 0.24, 0), Vector3.new(-0.9, 0.2, 0) },
			{ Vector3.new(-6.2, figH * 0.75, -5), Vector3.new(0, figH * 0.52, 0), Vector3.new(0.9, 0, 0) },
			{ Vector3.new(0.8, figH * 0.72, -7.2), Vector3.new(0, figH * 0.8, 0), Vector3.new(0, 0, 1.1) },
		})[i + 1]
		pos = shot[1] + shot[3] * u
		look = shot[2]
		fov = 46
	else
		-- hero shot: the whole influencer above the name plate on every screen shape
		local s = t - T.REVEAL
		fov = 50
		local tan = math.tan(math.rad(fov / 2))
		local d = math.max(figH / (2 * tan * 0.51), math.max(self.FigSize.X, 5) / (2 * tan * math.max(aspect, 0.4) * 0.8)) + self.FigSize.Z / 2
		d *= lerp(0.78, 1, outCubic(span(s, 0, 0.7)))
		local yaw = math.sin(s * 0.45) * 0.2
		local mid = figH / 2 - 2 * d * tan * 0.155 -- the figure sits in the upper part of the picture
		pos = Vector3.new(math.sin(yaw) * d, math.max(0.7, mid - 0.6), -math.cos(yaw) * d)
		look = Vector3.new(0, mid, 0)
	end
	-- shake: rising while it charges, hard kicks on every hit
	local shake = 0.16 * span(t, T.CHARGE, T.LAUNCH) * (if t < T.LAUNCH then 1 else 0)
	for _, hit in { { T.LAUNCH, 0.9, 0.9 }, { T.APEX, 1.6, 0.6 }, { T.IMPACT, 0.8, 0.8 }, { T.REVEAL, 0.35, 0.5 } } do
		if t >= hit[1] then
			shake += hit[2] * (1 - span(t, hit[1], hit[1] + hit[3])) ^ 2
		end
	end
	local jx = (math.sin(t * 71) + math.sin(t * 113 + 1)) * 0.5 * shake
	local jy = (math.sin(t * 83 + 2) + math.sin(t * 131)) * 0.5 * shake
	local cf = CFrame.lookAt((ORIGIN * CFrame.new(pos)).Position, (ORIGIN * CFrame.new(look)).Position)
	return cf * CFrame.new(jx * 0.5, jy * 0.5, 0) * CFrame.Angles(math.rad(jy), math.rad(jx), 0), fov
end

-- colour of the magic at time t
function Stage.Magic(self: any, t: number): Color3
	if t >= T.APEX then
		return GOLD:Lerp(self.Color, span(t, T.APEX, T.APEX + 0.25))
	elseif t >= T.PURPLE then
		return BLUE:Lerp(PURPLE, span(t, T.PURPLE, T.PURPLE + 0.12)):Lerp(GOLD, span(t, T.GOLD, T.GOLD + 0.12))
	end
	return BLUE
end

function Stage.Update(self: any, t: number, aspect: number): (CFrame, number)
	local camCF, fov = self:Camera(t, aspect)
	local magic = self:Magic(t)
	local charge = span(t, T.CHARGE, T.LAUNCH)
	local launched = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local reveal = t - T.REVEAL

	-- capsule: hovers, shakes, loses its glass half at launch, is gone after the impact
	local jit = charge * 0.14
	local shakeCF = CFrame.new(math.sin(t * 90) * jit, math.sin(t * 2.4) * 0.08 + charge * 0.5, math.cos(t * 77) * jit) * CFrame.Angles(0, 0, math.sin(t * 60) * jit * 0.5)
	for _, c in self.Capsule do
		local p = c.Part
		if landed or launched and c.Group == "top" then
			hide(p)
		else
			p.CFrame = ORIGIN * (if c.Group == "base" then CFrame.identity else shakeCF) * c.Rel
			p.Transparency = c.Transparency
			if c.Group == "core" then
				p.Color = magic:Lerp(WHITE, 0.35)
			end
		end
	end
	for i, p in self.Shards do
		local u = t - T.LAUNCH
		if u >= 0 and u < 1.2 then
			local a = i / #self.Shards * math.pi * 2
			local v = 14 + hash(i, 41) * 14
			p.Size = Vector3.new(0.9, 0.12, 0.6)
			p.CFrame = ORIGIN * CFrame.new(math.cos(a) * v * u, 5 + (10 + hash(i, 42) * 14) * u - 16 * u * u, math.sin(a) * v * u) * CFrame.Angles(u * 9 + i, u * 7, i)
			p.Transparency = 0.2 + 0.8 * u / 1.2
		else
			hide(p)
		end
	end

	-- crystals on the pillars take the colour of the magic
	for _, c in self.Crystals do
		c.Part.Size = Vector3.new(0.9, 0.9, 0.9) * (1 + charge * 0.3)
		c.Part.CFrame = ORIGIN * CFrame.new(c.X, c.Y + math.sin(t * 2 + c.I) * 0.3, c.Z) * CFrame.Angles(math.rad(45), t * 2 + c.I, math.rad(45))
		c.Part.Color = magic
	end

	-- magic circle on the altar; after the reveal it stands up behind the influencer
	local spin = t * 0.5 + charge * charge * 6
	placeCircle(self.Ground, ORIGIN * CFrame.new(0, 0.12, 0), GROUND_R * (0.75 + 0.25 * smooth(charge)), spin, magic, 0.35 + 0.6 * math.max(charge, if landed then 1 else 0))
	local skyIn = outBack(span(t, T.APEX, T.APEX + 0.7))
	if reveal >= 0 then
		local r = self.FigSize.Y * 0.95 * outBack(span(reveal, 0, 0.5))
		placeCircle(self.Sky, ORIGIN * CFrame.new(0, self.FigSize.Y * 0.55, 7) * CFrame.Angles(math.rad(90), 0, 0), r, t * 0.35, magic:Lerp(WHITE, 0.25), 0.85)
	else
		placeCircle(self.Sky, ORIGIN * CFrame.new(0, SKY, 0), SKY_R * skyIn, t * 0.6, magic, if t >= T.APEX and not landed then 0.95 else 0)
	end

	-- the beam and its head
	local h = headY(t)
	local thin = 1 - smooth(span(t, T.APEX + 0.15, T.APEX + 0.9))
	local grow = outBack(span(t, T.LAUNCH, T.LAUNCH + 0.3))
	local throb = 1 + math.sin(t * 38) * 0.07
	local beamOn = if launched and not landed then thin else 0
	placeBeam(self.Core, 0, 0, 2, h, 5 * grow * throb * thin, WHITE, beamOn)
	placeBeam(self.Glow, 0, 0, 2, h, 9.5 * grow * throb * thin, magic, beamOn * 0.5)
	placeBeam(self.Haze, 0, 0, 2, h, 17 * grow * thin, magic, beamOn * 0.2)
	-- pillar of light the influencer stands in
	if landed and reveal < 0.6 then
		local w = (1 - smooth(span(reveal, 0, 0.6))) * outBack(span(t, T.IMPACT, T.IMPACT + 0.3))
		placeBeam(self.Glow, 0, 14, 0, 600, 14 * w * throb, magic, 0.35)
		placeBeam(self.Haze, 0, 14, 0, 600, 23 * w, magic, 0.18)
		placeBeam(self.Core, 0, 14, 0, 600, 9 * w * throb, WHITE, 0.55)
	end

	local headR = if launched then 5 + 5 * smooth(span(t, T.LAUNCH, T.APEX)) else charge * charge * 2.2
	local boom = span(t, T.APEX, T.APEX + 0.6)
	if t > T.CHARGE and boom < 1 then
		headR *= 1 + 9 * outCubic(boom)
		local a = 1 - boom
		local at = ORIGIN * CFrame.new(0, if launched then h else GachaCapsule.Center + 0.9, 0)
		self.Head.Size = Vector3.new(1, 1, 1) * headR
		self.Head.CFrame = at
		self.Head.Transparency = 1 - a
		self.HeadGlow.Size = Vector3.new(1, 1, 1) * headR * 1.7
		self.HeadGlow.CFrame = at
		self.HeadGlow.Color = magic
		self.HeadGlow.Transparency = 1 - 0.35 * a
		-- four-pointed anime sparkle that always faces the camera
		local face = camCF.Rotation + at.Position
		for i, p in self.Flare do
			local long = i <= 2
			local len = headR * (if long then 7 else 3.4) * (1 + math.sin(t * 30 + i) * 0.12)
			p.Size = Vector3.new(len, headR * (if long then 0.34 else 0.22), 0.1)
			p.CFrame = face * CFrame.new(0, 0, headR * 0.9) * CFrame.Angles(0, 0, math.rad(({ 0, 90, 45, 135 })[i]))
			p.Color = WHITE:Lerp(magic, 0.2)
			p.Transparency = 1 - a * a * 0.9
		end
	else
		hide(self.Head)
		hide(self.HeadGlow)
		for _, p in self.Flare do
			hide(p)
		end
	end
	-- two ribbons of sparks winding around the beam behind its head
	for i, p in self.Helix do
		local back = math.ceil(i / 2) * 5.5
		local y = h - back
		if launched and thin > 0.02 and not landed and y > 3 then
			local a = back * 0.16 - t * 9 + (i % 2) * math.pi
			local r = 11 + back * 0.06
			local s = (2.6 - back * 0.014) * thin
			p.Size = Vector3.new(s, s, s)
			p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, y, math.sin(a) * r)
			p.Color = if i % 2 == 0 then WHITE else magic
			p.Transparency = 0.1
		else
			hide(p)
		end
	end

	-- motes: drift up while idle, get sucked into the capsule while it charges
	for i, p in self.Motes do
		if t < T.LAUNCH then
			local life = (t * (0.35 + charge * 1.1) + hash(i, 51)) % 1
			local a = hash(i, 52) * math.pi * 2 + t * (0.3 + charge * 2)
			local r0, r = 5 + hash(i, 53) * 12, 0
			local y
			if t < T.CHARGE then
				r, y = r0, life * 11
			else
				r, y = r0 * (1 - life) + 0.4, lerp(hash(i, 54) * 9, GachaCapsule.Center + 0.8, life)
			end
			local s = 0.16 + hash(i, 55) * 0.22
			p.Size = Vector3.new(s, s, s)
			p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, y, math.sin(a) * r)
			p.Color = magic:Lerp(WHITE, 0.4)
			p.Transparency = 1 - math.sin(life * math.pi) * 0.95
		elseif t >= T.IMPACT then
			local life = (t * 0.22 + hash(i, 51)) % 1
			local a, r = hash(i, 52) * math.pi * 2, 4 + hash(i, 53) * 10
			local s = 0.14 + hash(i, 55) * 0.2
			p.Size = Vector3.new(s, s, s)
			p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, life * 14, math.sin(a) * r)
			p.Color = if i % 3 == 0 then GOLD else magic:Lerp(WHITE, 0.4)
			p.Transparency = 1 - math.sin(life * math.pi) * 0.9
		else
			hide(p)
		end
	end

	-- vertical streaks fall past the camera during the climb and rise past it during the dive
	local climb = span(t, T.LAUNCH + 0.3, T.LAUNCH + 0.9) * (1 - span(t, T.APEX - 0.35, T.APEX))
	local dive = span(t, T.RAYS + 0.45, T.RAYS + 0.8) * (1 - span(t, T.IMPACT - 0.4, T.IMPACT - 0.1))
	local camY = ORIGIN:PointToObjectSpace(camCF.Position).Y
	for i, p in self.Streaks do
		local a = math.max(climb, dive) * 0.55
		if a > 0.01 then
			local ang, r = hash(i, 28) * math.pi * 2, 16 + hash(i, 29) * 60
			local flow = if climb > 0 then -t * 260 else t * 200
			local y = camY - 110 + (hash(i, 30) * 260 + flow) % 260
			p.CFrame = ORIGIN * CFrame.new(math.cos(ang) * r, y, math.sin(ang) * r)
			p.Transparency = 1 - a
		else
			hide(p)
		end
	end

	-- cloud layers open when the head tears through them
	for _, c in self.Clouds do
		local passed = span(h, c.Y - 12, c.Y + 190)
		local r = c.R + 50 * outCubic(passed)
		c.Part.CFrame = ORIGIN * CFrame.new(math.cos(c.A) * r, c.Y, math.sin(c.A) * r) * CFrame.Angles(0, -c.A, 0)
		c.Part.Color = Color3.fromRGB(178, 160, 228):Lerp(magic, 0.45 * passed * (1 - 0.5 * span(t, T.APEX, T.IMPACT)))
	end

	-- rays from the sky circle: one after another around the altar, the biggest one last in the middle
	for i, ray in self.Rays do
		local last = i == #self.Rays
		local start = if last then T.IMPACT - 0.55 else T.RAYS - 0.25 + (i - 1) * 0.085
		local u = span(t, start, start + 0.45)
		if u <= 0 or landed then
			hide(ray.Outer)
			hide(ray.Inner)
		else
			local a = i * 2.399 -- golden angle: neighbours never strike side by side
			local r = if last then 0 else 7 + 62 * hash(i, 61)
			local bottom = lerp(SKY, 0, u * u)
			local w = (if last then 9 else 2.4 + hash(i, 62) * 2.4) * (0.75 + 0.25 * math.sin(t * 40 + i))
			local col = if last then magic elseif i % 3 == 0 then GOLD elseif i % 3 == 1 then magic else WHITE
			placeBeam(ray.Outer, math.cos(a) * r, math.sin(a) * r, bottom, SKY, w, col, 0.42)
			placeBeam(ray.Inner, math.cos(a) * r, math.sin(a) * r, bottom, SKY, w * 0.42, WHITE, 0.95)
		end
	end

	-- shock waves: launch, impact, reveal
	for i, w in self.Waves do
		local at = ({ T.LAUNCH, T.IMPACT, T.REVEAL })[i]
		local u = span(t, at, at + 0.9)
		if t >= at and u < 1 then
			local d = lerp(4, 90, outCubic(u))
			w.Size = Vector3.new(0.2, d, d)
			w.CFrame = ORIGIN * CFrame.new(0, 0.3 + i * 0.05, 0) * UPRIGHT
			w.Color = magic:Lerp(WHITE, 0.4)
			w.Transparency = 0.45 + 0.55 * u
		else
			hide(w)
		end
	end
	-- sparks thrown out by the impact and again by the reveal
	local t0 = if reveal >= 0 then T.REVEAL else T.IMPACT
	for i, p in self.Burst do
		local u = t - t0
		if u >= 0 and u < 1.5 then
			local a, v = hash(i, 71) * math.pi * 2, 9 + hash(i, 72) * 20
			local e = outCubic(u / 1.5) * 1.5
			local pos = Vector3.new(math.cos(a) * v * e, 3.5 + (6 + hash(i, 73) * 13) * e - 7 * u * u, math.sin(a) * v * e + 2)
			local s = (0.3 + hash(i, 74) * 0.4) * (1 - u / 1.5)
			p.Size = Vector3.new(s, s, s)
			p.CFrame = ORIGIN * CFrame.new(pos) * CFrame.Angles(u * 8 + i, u * 6, i)
			p.Color = ({ WHITE, GOLD, magic })[i % 3 + 1]
			p.Transparency = 0
		else
			hide(p)
		end
	end
	-- turning rays behind the influencer
	for i, p in self.Back do
		if reveal >= 0 then
			local a = i / #self.Back * math.pi * 2 + t * 0.22
			local len = 46 * outCubic(span(reveal, 0, 0.45))
			p.Size = Vector3.new(if i % 2 == 0 then 2.6 else 1.2, math.max(0.1, len), 0.1)
			p.CFrame = ORIGIN * CFrame.new(0, self.FigSize.Y * 0.55, 11) * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2, 0)
			p.Color = if i % 2 == 0 then self.Color else GOLD
			p.Transparency = 0.62
		else
			hide(p)
		end
	end

	-- the influencer: floats down as a silhouette, lands on the reveal
	local floatY = 1.4 * (1 - smooth(span(t, T.IMPACT, T.CLOSE)))
	local figCF = ORIGIN * CFrame.new(0, (if landed then floatY else -300) + (if reveal > 0 then math.abs(math.sin(reveal * 2.2)) * 0.12 else 0), 0) * CFrame.Angles(0, if reveal > 0 then math.sin(reveal * 0.9) * 0.16 else 0, 0)
	for _, f in self.Figure do
		f.Part.CFrame = figCF * f.Rel
	end
	local open = span(reveal, 0, 0.3)
	self.Silhouette.Enabled = landed and open < 1
	self.Silhouette.FillColor = if reveal >= 0 then WHITE else BLACK
	self.Silhouette.FillTransparency = open
	self.Silhouette.OutlineTransparency = open
	self.Light.Color = if reveal >= 0 then Color3.fromRGB(255, 244, 230) else magic
	self.Light.Brightness = if reveal >= 0 then 2.2 else 0.6 + charge * 2

	self:UpdateUI(t, aspect)
	return camCF, fov
end

----------------------------------------------------------------------
-- Night sky while the scene runs (client only, everything is put back)
----------------------------------------------------------------------
local function setNight(): () -> ()
	local saved: { { any } } = {}
	local temp: { Instance } = {}
	local parked: { Instance } = {}
	local function set(inst: any, props: { [string]: any })
		if not inst then
			return
		end
		for k, v in props do
			table.insert(saved, { inst, k, inst[k] })
			inst[k] = v
		end
	end
	set(Lighting, {
		ClockTime = 0,
		Brightness = 1.4,
		Ambient = Color3.fromRGB(128, 112, 170),
		OutdoorAmbient = Color3.fromRGB(120, 104, 168),
		GlobalShadows = false,
	})
	set(Lighting:FindFirstChildOfClass("Atmosphere"), { Density = 0.12, Haze = 0, Glare = 0, Color = Color3.fromRGB(120, 90, 200), Decay = Color3.fromRGB(60, 40, 120) })
	set(Lighting:FindFirstChildOfClass("BloomEffect"), { Intensity = 0.9, Size = 30, Threshold = 1.1 })
	set(Workspace.Terrain:FindFirstChildOfClass("Clouds"), { Enabled = false })
	for _, inst in Lighting:GetChildren() do
		if inst:IsA("Sky") then
			inst.Parent = nil
			table.insert(parked, inst)
		end
	end
	local sky = Instance.new("Sky")
	sky.Name = "GachaSky"
	sky.StarCount = 5000
	sky.CelestialBodiesShown = false
	sky.Parent = Lighting
	table.insert(temp, sky)

	local music = SoundService:FindFirstChild("Music")
	if music then -- same way as the other scenes: an own equalizer, the volume belongs to Music.client
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "GachaSceneCut"
		eq.LowGain, eq.MidGain, eq.HighGain = -80, -80, -80
		eq.Parent = music
		table.insert(temp, eq)
	end
	return function()
		for i = #saved, 1, -1 do
			local s = saved[i]
			pcall(function()
				s[1][s[2]] = s[3]
			end)
		end
		for _, inst in temp do
			inst:Destroy()
		end
		for _, inst in parked do
			inst.Parent = Lighting
		end
	end
end

----------------------------------------------------------------------
-- Player
----------------------------------------------------------------------
local ctx: any
local running = false
local otherBusy: (() -> boolean)? = nil -- crate scene / trade-up wheel

function GachaScene.IsPlaying(): boolean
	return running
end

local function setControls(on: boolean)
	pcall(function()
		local module = Players.LocalPlayer.PlayerScripts:FindFirstChild("PlayerModule")
		local controls = module and (require(module) :: any):GetControls()
		if controls then
			if on then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
end

-- Plays the whole scene. Returns false when something else owns the camera or the sky right now.
function GachaScene.Play(influencerId: string): boolean
	local player = Players.LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if running or not playerGui or not Config.Influencers[influencerId] or not player.Character then
		return false
	end
	if otherBusy and otherBusy() or Lighting:FindFirstChild("ServerMomentCC") then
		return false
	end
	running = true
	ctx.CloseAll()

	local undo: { () -> () } = {}
	local function finish()
		if not running then
			return
		end
		for i = #undo, 1, -1 do
			local ok, err = pcall(undo[i])
			if not ok then
				warn("[GachaScene] cleanup:", err)
			end
		end
		running = false
	end

	local ok, err = pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "GachaSceneUI"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 200
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		table.insert(undo, function()
			gui:Destroy()
		end)

		-- hide every other screen (HUD, music widget, showroom buttons)
		local hidden = {}
		table.insert(undo, function()
			for _, g in hidden do
				g.Enabled = true
			end
		end)
		for _, g in playerGui:GetChildren() do
			if g:IsA("ScreenGui") and g.Enabled then
				g.Enabled = false
				table.insert(hidden, g)
			end
		end

		local stage = GachaScene.NewStage(influencerId, gui)
		table.insert(undo, function()
			stage.Folder:Destroy()
		end)
		stage.Folder.Parent = Workspace
		gui.Parent = playerGui
		table.insert(undo, setNight())

		local cam = Workspace.CurrentCamera
		local camType, camFov, camCF = cam.CameraType, cam.FieldOfView, cam.CFrame
		table.insert(undo, function()
			local c = Workspace.CurrentCamera
			-- a crate scene that started meanwhile keeps the camera
			if c and not (otherBusy and otherBusy()) then
				c.CameraType = if camType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else camType
				c.FieldOfView = camFov
				c.CFrame = camCF
			end
		end)
		setControls(false)
		table.insert(undo, function()
			if not (otherBusy and otherBusy()) then
				setControls(true)
			end
		end)

		local t, cue = 0, 1
		local function tap()
			if t < T.REVEAL then
				if t > 0.5 then -- skip
					t = T.REVEAL
					while SOUNDS[cue] and SOUNDS[cue][1] < T.REVEAL do
						cue += 1
					end
				end
			elseif t > T.REVEAL + 1.2 then
				finish()
			end
		end
		local catcher = Instance.new("TextButton")
		catcher.Name = "TapCatcher"
		catcher.Text = ""
		catcher.AutoButtonColor = false
		catcher.BackgroundTransparency = 1
		catcher.Size = UDim2.fromScale(1, 1)
		catcher.Modal = true
		catcher.ZIndex = 30
		catcher.Parent = gui
		catcher.Activated:Connect(tap)
		local skip = Instance.new("TextLabel")
		skip.Name = "Skip"
		skip.BackgroundTransparency = 1
		skip.AnchorPoint = Vector2.new(1, 0.5)
		skip.Position = UDim2.fromScale(0.97, 0.957)
		skip.Size = UDim2.fromScale(0.3, 0.035)
		skip.Font = FONT
		skip.TextScaled = true
		skip.TextXAlignment = Enum.TextXAlignment.Right
		skip.TextColor3 = Color3.fromRGB(190, 185, 215)
		skip.Text = "SKIP >>"
		skip.ZIndex = 12
		skip.Parent = gui
		ContextActionService:BindActionAtPriority(SINK, function(_: string, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				tap()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.E, Enum.KeyCode.ButtonA)
		table.insert(undo, function()
			ContextActionService:UnbindAction(SINK)
		end)
		local died = player.CharacterRemoving:Connect(finish)
		table.insert(undo, function()
			died:Disconnect()
		end)

		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, function(dt: number)
			if otherBusy and otherBusy() then
				finish()
				return
			end
			t += math.min(dt, 0.1)
			while SOUNDS[cue] and SOUNDS[cue][1] <= t do
				local s = SOUNDS[cue]
				cue += 1
				Theme.PlaySound(s[2] :: string, s[3] :: number, s[4] :: number)
			end
			local c = Workspace.CurrentCamera
			local vp = c.ViewportSize
			local okFrame, cf, fov = pcall(stage.Update, stage, t, math.max(vp.X, 1) / math.max(vp.Y, 1))
			if not okFrame then
				warn("[GachaScene] frame failed:", cf)
				finish()
				return
			end
			c.CameraType = Enum.CameraType.Scriptable
			c.CFrame = cf
			c.FieldOfView = fov
			skip.Visible = t < T.REVEAL
		end)
		table.insert(undo, function()
			RunService:UnbindFromRenderStep(STEP)
		end)
	end)
	if not ok then
		warn("[GachaScene] could not start:", err)
		finish()
		return false
	end
	return true
end

function GachaScene.Init(c: any)
	ctx = c
	-- panels, popups and server moments wait for this scene like they wait for a crate scene
	otherBusy = ctx.IsOpeningCrate
	ctx.IsOpeningCrate = function(): boolean
		return running or (otherBusy ~= nil and otherBusy() == true)
	end
end

return GachaScene
