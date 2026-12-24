-- GachaScene: anime "summon" cutscene for a mega drop.
--
-- With a host (UI/CrateOpening) it starts from the smashed crate in the hammer room, see GachaScene.Play. Every crate
-- has its own course of the scene between LAUNCH and IMPACT and its own world: UI/GachaThemes/<crate id>, contract in
-- UI/GachaThemes/README.md. Without a theme (the showroom capsule) it is the beam described here:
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
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Models = Shared:WaitForChild("Models")
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local GachaCapsule = require(Models:WaitForChild("GachaCapsule"))
local ModelLibrary = require(Models:WaitForChild("ModelLibrary"))
local Kit = require(script.Parent.GachaKit)
local SceneLight = require(script.Parent.SceneLight)
local Theme = require(script.Parent.Theme)
local Sounds = require(Shared:WaitForChild("Sounds"))

local GachaScene = {}

----------------------------------------------------------------------
-- Timeline and look
----------------------------------------------------------------------
local T = Kit.Times
GachaScene.Times = T
local STAR_AT = 1.15 -- first star after the reveal
local CLOSE_LEN = (T.REVEAL - T.CLOSE) / 3

local FAR_ORIGIN = CFrame.new(9000, 1500, -9000) -- far from the map; stage top at y = 0, camera looks along +Z
local ORIGIN = FAR_ORIGIN -- of the stage being updated (same as Kit.Origin)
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
	{ T.CLOSE + 2 * CLOSE_LEN + 0.12, "Unlock", 0.5, 1.6 },
	{ T.REVEAL + 0.02, "Explosion", 0.6, 1 },
	{ T.REVEAL + 0.55, "Whoosh", 0.7, 1.1 },
	{ T.REVEAL + 0.85, "Boom", 0.7, 1 },
}

local span, smooth, outCubic, outBack, lerp, hash, UPRIGHT = Kit.span, Kit.smooth, Kit.outCubic, Kit.outBack, Kit.lerp, Kit.hash, Kit.UPRIGHT
local newPart, newCard, placeCard, placeShaft, placeBeam = Kit.newPart, Kit.newCard, Kit.placeCard, Kit.placeShaft, Kit.placeBeam
local newCircle, placeCircle, hide = Kit.newCircle, Kit.placeCircle, Kit.hide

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

-- What the scene shows by itself. A theme gets only the second list and can switch single things with theme.Use.
local FLIGHT_THINGS = { "Beam", "SkyCircle", "Rays", "Streaks", "Clouds", "Sea", "Stars", "Nebula", "Moon" }
local LANDING_THINGS = { "Circle", "Motes", "Mist", "Pillar", "Halo", "Back", "Confetti" }

local themes: { [string]: any } = {}
-- the animation of a crate: UI/GachaThemes/<crateId>, nil = the plain beam
function GachaScene.ThemeFor(crateId: string?): any
	if not crateId then
		return nil
	end
	if themes[crateId] == nil then
		themes[crateId] = false
		local folder = script.Parent:FindFirstChild("GachaThemes")
		local module = folder and folder:FindFirstChild(crateId)
		if module then
			local ok, theme = pcall(require, module)
			if ok and type(theme) == "table" then
				themes[crateId] = theme
			else
				warn("[GachaScene] theme " .. crateId .. " failed to load:", theme)
			end
		end
	end
	return themes[crateId] or nil
end

-- A broken theme must never cost the player the reveal: it is dropped and the plain scene goes on.
function Stage.CallTheme(self: any, name: string, ...): (any, any, any, any)
	local fn = self.Theme and self.Theme[name]
	if not fn then
		return nil
	end
	local ok, a, b, c, d = pcall(fn, self, ...)
	if not ok then
		self.ThemeError = tostring(a)
		self.Theme = nil
		if self.ThemeFolder then
			self.ThemeFolder:ClearAllChildren()
		end
		warn("[GachaScene] theme failed in " .. name .. ":", a)
		return nil
	end
	return a, b, c, d
end

-- host = { Origin, Crate?, Words?, Odds?, Info? }: no altar and no capsule, the owner of the room at Origin shows its own crate
function GachaScene.NewStage(influencerId: string, gui: any, host: any?): any
	local self = setmetatable({}, Stage) :: any
	self.From = if host then T.CHARGE else 0
	self.Origin = if host then host.Origin else FAR_ORIGIN
	self.Host = host
	ORIGIN, Kit.Origin = self.Origin, self.Origin
	local inf = Config.Influencers[influencerId]
	local rarity = Config.Rarities[inf.Rarity]
	self.Inf, self.Rarity = inf, rarity
	self.Color = if rarity.Name == "Secret" then Color3.fromRGB(255, 40, 230) else rarity.Color
	self.Stars = starsFor(rarity.Order)
	local folder = Instance.new("Folder")
	folder.Name = "LocalGachaScene"
	self.Folder = folder
	local theme = GachaScene.ThemeFor(host and host.Crate)
	self.Theme = theme
	local look = theme or {}
	self.Look = look
	local use: { [string]: boolean } = {}
	for _, name in FLIGHT_THINGS do
		use[name] = theme == nil
	end
	for _, name in LANDING_THINGS do
		use[name] = true
	end
	for name, on in look.Use or {} do
		use[name] = on
	end
	self.Use = use

	-- altar
	local function solid(name: string, shape: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?): any
		local p = newPart(folder, name, shape, color, mat or Enum.Material.SmoothPlastic)
		p.Size = size
		p.CFrame = ORIGIN * cf
		return p
	end
	local stone, stone2, gold = Color3.fromRGB(58, 48, 98), Color3.fromRGB(38, 31, 70), Color3.fromRGB(255, 205, 90)
	for i, d in if host then {} else { { 1, 40, stone }, { 1.4, 44, stone2 }, { 5, 36, stone2 }, { 7, 25, Color3.fromRGB(30, 24, 56) }, { 9, 12, Color3.fromRGB(24, 19, 46) } } do
		local y = ({ -0.5, -1.7, -4.9, -10.9, -18.9 })[i]
		solid("Altar", "Cylinder", Vector3.new(d[1], d[2], d[2]), CFrame.new(0, y, 0) * UPRIGHT, d[3] :: any)
	end
	if not host then
		solid("AltarRim", "Cylinder", Vector3.new(0.25, 41, 41), CFrame.new(0, -0.62, 0) * UPRIGHT, gold, Enum.Material.Neon)
	end
	self.BackPillars = {} -- out of the picture once the influencer stands there
	for i = 0, if host then -1 else 7 do
		local a = math.rad(22.5 + i * 45)
		local x, z = math.cos(a) * 18, math.sin(a) * 18
		local h = 7 + (i % 2) * 3
		local pillar = solid("Pillar", "Block", Vector3.new(2, h, 2), CFrame.new(x, h / 2, z) * CFrame.Angles(0, -a, 0), stone)
		local cap = solid("PillarCap", "Block", Vector3.new(2.7, 0.6, 2.7), CFrame.new(x, h, z) * CFrame.Angles(0, -a, 0), gold, Enum.Material.Metal)
		if z > 0 then
			table.insert(self.BackPillars, pillar)
			table.insert(self.BackPillars, cap)
		end
	end
	self.Crystals = {}
	for i = 0, if host then -1 else 7 do
		local a = math.rad(22.5 + i * 45)
		table.insert(self.Crystals, { Part = newPart(folder, "Crystal", "Block", WHITE), X = math.cos(a) * 18, Z = math.sin(a) * 18, Y = 9.4 + (i % 2) * 3, I = i })
	end

	-- sky: a ring of tall panels and a tilted ring above it that closes towards the zenith
	local top, high, mid, low = Color3.fromRGB(7, 6, 26), Color3.fromRGB(17, 13, 54), Color3.fromRGB(52, 27, 104), Color3.fromRGB(146, 62, 150)
	local wallColors = look.SkyWall or { high, high:Lerp(mid, 0.35), mid, low, mid, high }
	local roofColors = look.SkyRoof or { top, top, high }
	for i = 0, 11 do
		local turn = CFrame.Angles(0, math.rad(i * 30), 0)
		local wall = newCard(folder, "sky", 1, wallColors)
		wall.Part.Size = Vector3.new(850, 1900, 1)
		wall.Part.CFrame = ORIGIN * CFrame.new(0, 150, 0) * turn * CFrame.new(0, 0, 1550)
		local roof = newCard(folder, "sky", 1, roofColors)
		roof.Part.Size = Vector3.new(850, 1750, 1)
		roof.Part.CFrame = ORIGIN * CFrame.new(0, 1090, 0) * turn * CFrame.new(0, 0, 1550) * CFrame.Angles(math.rad(-62), 0, 0) * CFrame.new(0, 870, 0)
	end
	for x = -1, 1, 2 do -- and a bottom, for the scenes that look down from high above
		for z = -1, 1, 2 do
			solid("SkyFloor", "Block", Vector3.new(1700, 1, 1700), CFrame.new(x * 850, -790, z * 850), wallColors[#wallColors], Enum.Material.Neon)
		end
	end
	-- nebulae: big round lights in front of the panels
	local tints = look.Nebula or { Color3.fromRGB(255, 90, 200), Color3.fromRGB(90, 120, 255), Color3.fromRGB(150, 70, 255), Color3.fromRGB(70, 210, 255) }
	for i = 1, if use.Nebula then 16 else 0 do
		local a, y = i / 16 * math.pi * 2 + hash(i, 81), 150 + hash(i, 82) * 560
		local at = (ORIGIN * CFrame.new(math.cos(a) * 1250, y, math.sin(a) * 1250)).Position
		local size = 420 + hash(i, 83) * 620
		placeCard(newCard(folder, "glow", 1), CFrame.lookAt(at, (ORIGIN * CFrame.new(0, 450, 0)).Position), size * 1.5, size, tints[i % #tints + 1], 0.2)
	end
	-- the moon stands exactly behind the influencer in the last shot
	self.MoonGlow = newCard(folder, "glow", 1)
	self.Moon = newPart(folder, "Moon", "Ball", Color3.fromRGB(236, 206, 246))
	self.Moon.Size = Vector3.new(400, 400, 400)
	self.Moon.CFrame = ORIGIN * CFrame.new(0, 95, 1050)

	-- clouds are heaps of solid puffs
	local function puff(name: string, size: Vector3, cf: CFrame, color: Color3): any
		local c = newPart(folder, name, "Ellipsoid", color, Enum.Material.SmoothPlastic)
		c.Size = size
		c.CFrame = ORIGIN * cf
		return c
	end
	-- mist under the clouds, so no hole ever shows the void
	for i, c in if use.Mist then look.Mist or { Color3.fromRGB(62, 34, 116), Color3.fromRGB(84, 44, 134), Color3.fromRGB(108, 54, 146) } else {} do
		solid("Mist", "Cylinder", Vector3.new(1, 700 + i * 420, 700 + i * 420), CFrame.new(0, -52 - i * 3, 0) * UPRIGHT, c)
	end
	local sea = look.Sea or { Color3.fromRGB(108, 70, 172), Color3.fromRGB(222, 140, 214) }
	for i = 1, if use.Sea then 60 else 0 do -- sea of clouds around the altar
		local a, r = i * 2.399, 42 + (i / 60) ^ 0.8 * 520
		local s = 34 + hash(i, 3) * 40 + r * 0.16
		local far = r / 560
		local at = CFrame.new(math.cos(a) * r, -34 - hash(i, 6) * 8, math.sin(a) * r) * CFrame.Angles(0, hash(i, 15) * 6.3, 0)
		local tint = sea[1]:Lerp(sea[2], 0.15 + 0.7 * far * hash(i, 4))
		puff("SeaCloud", Vector3.new(s * 1.7, s * 0.5, s * 1.1), at, tint)
		puff("SeaCloud", Vector3.new(s * 0.95, s * 0.62, s * 0.9), at * CFrame.new(s * 0.3, s * 0.12, s * 0.2), tint:Lerp(WHITE, 0.12))
		puff("SeaCloud", Vector3.new(s * 0.8, s * 0.5, s * 0.8), at * CFrame.new(-s * 0.5, s * 0.06, -s * 0.22), tint:Lerp(WHITE, 0.06))
	end
	self.Clouds = {}
	local cloud = look.Cloud or { Color3.fromRGB(168, 130, 228), Color3.fromRGB(255, 214, 244) }
	for layer, y in if use.Clouds then { 170, 370 } else {} do
		for heap = 1, 11 do
			local a, r = heap / 11 * math.pi * 2 + layer, 30 + hash(heap, layer + 12) * 62
			for k = 1, 4 do
				local id = heap * 10 + k + layer * 200
				local s = (24 + hash(id, 7) * 16) * (if k == 1 then 1.35 else 1)
				local part = puff("Cloud", Vector3.new(s, s * 0.5, s * 0.8), CFrame.new(), WHITE)
				table.insert(self.Clouds, {
					Part = part,
					A = a,
					R = r,
					Y = y + hash(heap, 14) * 26,
					Off = CFrame.new((k - 2.5) * 13, (if k == 1 then 5 else 0) + hash(id, 8) * 5, (hash(id, 9) - 0.5) * 18),
					Tint = cloud[1]:Lerp(cloud[2], hash(id, 10)),
				})
			end
		end
	end
	-- stars of our own next to the flight path, so the climb has something to rush past
	for i = 1, if use.Stars then 110 else 0 do
		local a, r = hash(i, 21) * math.pi * 2, 70 + hash(i, 22) * 330
		local s = 0.7 + hash(i, 23) * 1.8
		local p = newPart(folder, "Star", "Ball", if i % 4 == 0 then GOLD else Color3.fromRGB(215, 225, 255))
		p.Size = Vector3.new(s, s, s)
		p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r, 40 + hash(i, 24) * 1000, math.sin(a) * r)
	end

	self.Streaks = {}
	for i = 1, if use.Streaks then 60 else 0 do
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
			if host then
				p:Destroy()
			else
				table.insert(self.Capsule, { Part = p, Group = g, Rel = ORIGIN:ToObjectSpace(p.CFrame), Transparency = p.Transparency })
			end
		end
	end
	self.Shards = {}
	for i = 1, 16 do
		table.insert(self.Shards, newPart(folder, "Shard", "Block", if i % 3 == 0 then gold else Color3.fromRGB(207, 230, 255), Enum.Material.Neon))
	end

	self.Ground = newCircle(folder)
	self.Sky = newCircle(folder)
	self.Sky2 = newCircle(folder)
	self.SkyGlow = newCard(folder, "glow", 2)
	self.Orb = newPart(folder, "Orb", "Ball", WHITE)
	self.OrbGlow = newCard(folder, "glow", 2)
	self.SkyRays = {}
	for i = 1, if use.SkyCircle then 14 else 0 do
		self.SkyRays[i] = newCard(folder, "ray", 2)
	end
	self.Core = newPart(folder, "BeamCore", "Cylinder", WHITE)
	self.Glow = newPart(folder, "BeamGlow", "Cylinder", GOLD)
	self.Shaft = newCard(folder, "shaft", 2)
	self.ShaftWide = newCard(folder, "shaft", 1.5)
	self.HeadSoft = newCard(folder, "glow", 2)
	self.Head = newPart(folder, "Head", "Ball", WHITE)
	self.HeadGlow = newPart(folder, "HeadGlow", "Ball", GOLD)
	self.Flare = {}
	for i = 1, 4 do
		self.Flare[i] = newPart(folder, "Flare", "Ellipsoid", WHITE)
	end
	self.Helix = {}
	for i = 1, if use.Beam then 44 else 0 do
		self.Helix[i] = newPart(folder, "Helix", "Ball", WHITE)
	end
	self.Motes = {}
	for i = 1, if use.Motes then 36 else 0 do
		self.Motes[i] = newPart(folder, "Mote", "Ball", WHITE)
	end
	self.Rays = {}
	for i = 1, if use.Rays then 16 else 0 do
		self.Rays[i] = { Outer = newCard(folder, "shaft", 2), Inner = newPart(folder, "RayCore", "Cylinder", WHITE) }
	end
	self.Waves = {}
	for i = 1, 3 do
		self.Waves[i] = newPart(folder, "Wave", "Cylinder", WHITE)
	end
	self.Burst = {}
	for i = 1, 48 do
		self.Burst[i] = newPart(folder, "Burst", "Block", WHITE)
	end
	self.Confetti = {}
	local glitter = look.Confetti or { GOLD, WHITE, self.Color }
	for i = 1, if use.Confetti then 70 else 0 do
		local p = newPart(folder, "Confetti", "Block", glitter[i % #glitter + 1])
		p.Size = Vector3.new(0.34, 0.03, 0.2)
		self.Confetti[i] = p
	end
	self.Back = {}
	for i = 1, if use.Back then 18 else 0 do
		self.Back[i] = newCard(folder, "ray", 2)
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
	-- white and pale influencers get less light, or the bloom turns them into a white blob
	local area, bright = 0, 0
	for _, f in self.Figure do
		local s, c = f.Part.Size, f.Part.Color
		local a = s.X * s.Y
		area += a
		bright += a * (0.3 * c.R + 0.6 * c.G + 0.1 * c.B)
	end
	self.HeroLight = lerp(0.5, 0.15, bright / math.max(area, 0.01))
	for _, f in self.Figure do -- feet on the altar
		f.Rel = CFrame.new(-(lo.X + hi.X) / 2, -lo.Y, 0) * f.Rel
	end
	self.FigSize = hi - lo
	-- where the eye is: on the front of the head, a bit to the side
	local w = self.FigSize.X
	self.Eye = Vector3.new(0.08 * w, self.FigSize.Y * 0.78, -1.5)
	for _, f in self.Figure do
		if f.Part.Name == "Head" and f.Part:GetAttribute("Group") == "head" then
			local s = f.Part.Size
			self.Eye = f.Rel.Position + Vector3.new(s.X * 0.22, s.Y * 0.05, -s.Z / 2 - 0.35)
			break
		end
	end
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
	-- the mutation glows the same way as on the influencers in the base
	local mutation = host and host.Info and host.Info.Mutation
	if mutation and mutation.Color then
		local glow = Instance.new("Highlight")
		glow.Name = "MutationHighlight"
		glow.FillColor = mutation.Color
		glow.OutlineColor = mutation.Color
		glow.FillTransparency = 0.65
		glow.OutlineTransparency = 0.1
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Enabled = false
		glow.Adornee = model
		glow.Parent = model
		self.MutationGlow = glow
	end

	self.Light = Instance.new("PointLight")
	self.Light.Range = 60
	self.Light.Brightness = 0
	self.Light.Shadows = false
	local lamp = newPart(folder, "Lamp", "Block", WHITE)
	lamp.Transparency = 1
	lamp.Size = Vector3.new(1, 1, 1)
	lamp.CFrame = ORIGIN * CFrame.new(0, 8, -14)
	self.Light.Parent = lamp

	if theme then
		self.ThemeFolder = Instance.new("Folder")
		self.ThemeFolder.Name = "Theme"
		self.ThemeFolder.Parent = folder
		self.ThemeState = self:CallTheme("Build", self.ThemeFolder)
	end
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
	-- suspense words of the crate scene, then the rarity letter by letter when the beam bursts
	ui.Words, ui.Letters = {}, {}
	if self.Host and self.Host.Words then
		for i, w in self.Host.Words do
			ui.Words[i] = label("Word" .. i, w.Text, w.Color, 9, 5)
		end
		for i, ch in string.split(string.upper(self.Rarity.Name) .. "!", "") do
			ui.Letters[i] = label("Letter" .. i, ch, if ch == "!" then GOLD else self.Color:Lerp(WHITE, 0.15), 9, 5)
		end
		ui.Odds = label("Odds", self.Host.Odds or "", GOLD, 9, 3)
	end
	-- a real drop shows the stars the player's copies are worth, a test one shows how big the drop is
	local info = self.Host and self.Host.Info
	self.LitStars = if info then info.Stars else self.Stars
	for i = 1, if info then info.MaxStars else self.Stars do
		ui.Stars[i] = label("Star" .. i, "★", if i <= self.LitStars then GOLD else Color3.fromRGB(92, 84, 118), 8, 3)
	end
	-- stickers beside the influencer: new in the index / duplicate, mutation
	ui.Stickers = {}
	for i, s in if info then info.Stickers else {} do
		ui.Stickers[i] = label("Sticker" .. i, s.Text, s.Color, 9, 4)
	end
	if info and info.Income then
		ui.Income = label("Income", info.Income, Color3.fromRGB(110, 255, 130), 7, 3)
	end
	ui.Tap = label("Tap", if Theme.IsTouch() then "TAP TO CONTINUE" else "CLICK TO CONTINUE", WHITE, 11, 2)
	ui.Test = if info then nil else label("TestNote", "TEST DROP: nothing is added to your collection", Color3.fromRGB(205, 200, 230), 11, 2)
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

-- when word i of n slams in and when it falls out
function GachaScene.WordTime(i: number, n: number): (number, number)
	local step = (T.APEX - 0.25 - (T.LAUNCH + 0.3)) / n
	local at = T.LAUNCH + 0.3 + (i - 1) * step
	return at, at + step - 0.13
end

function Stage.UpdateUI(self: any, t: number, aspect: number)
	local ui, look = self.UI, self.Look
	local s = t - T.REVEAL

	local flash = math.max(
		if self.Host then 0 else 1 - span(t, 0, 0.7),
		(look.LaunchFlash or 0.85) * (1 - span(t, T.LAUNCH, T.LAUNCH + 0.35)) * (if t >= T.LAUNCH then 1 else 0),
		(look.ApexFlash or 0.6) * (1 - span(t, T.APEX, T.APEX + 0.5)) * (if t >= T.APEX then 1 else 0),
		if t >= T.IMPACT then 1 - span(t, T.IMPACT + 0.08, T.IMPACT + 0.6) else smooth(span(t, T.IMPACT - 0.22, T.IMPACT)),
		0.9 * (1 - span(t, T.REVEAL, T.REVEAL + 0.55)) * (if s >= 0 then 1 else 0)
	)
	showFrame(ui.Flash, 0.5, 0.5, 1.02, 1.02, flash)

	local bars = 0.085 * smooth(span(t, self.From + 0.3, self.From + 1)) * (1 - 0.35 * smooth(span(s, 0, 0.4)))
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

	-- words: each one slams in while the beam climbs, then falls out of the picture
	for i, l in ui.Words do
		local at, out = GachaScene.WordTime(i, #ui.Words)
		local pop, fall = span(t, at, at + 0.2), span(t, out, out + 0.3)
		local k = lerp(2.6, 1, outBack(pop)) * (0.85 + 0.15 * i / #ui.Words)
		local tilt = (hash(i, 101) - 0.5) * 14
		showLabel(l, 0.5 + (hash(i, 102) - 0.5) * 0.3 * fall, 0.28 + 0.6 * fall * fall, 0.86 * k, 0.21 * k, if t >= at then math.min(1, pop * 3) * (1 - fall * fall) else 0, tilt + fall * (if i % 2 == 0 then 45 else -45))
	end
	local letters = #ui.Letters
	if letters > 0 then
		local w = math.min(0.085, 0.92 * aspect / letters) -- in screen heights, so it fits on phones
		local gone = 1 - span(t, T.RAYS + 0.1, T.RAYS + 0.4)
		for i, l in ui.Letters do
			local at = T.APEX + 0.1 + (i - 1) * 0.09
			local pop = span(t, at, at + 0.18)
			local k = lerp(2.4, 1, outBack(pop))
			local wave = math.sin(t * 9 - i * 0.7) * 0.012 * pop
			showLabel(l, 0.5 + (i - (letters + 1) / 2) * w / aspect, 0.72 + wave, w * 1.5 * k / aspect, w * 1.75 * k, math.min(1, pop * 3) * gone, math.sin(t * 7 + i) * 4)
		end
		local at = T.APEX + 0.35 + letters * 0.09
		local pop = span(t, at, at + 0.2)
		local k = lerp(2, 1, outCubic(pop))
		showLabel(ui.Odds, 0.5, 0.72 + w * 1.5, 0.86 * k, 0.045 * k, pop * gone)
	end

	-- name plate
	local slide = outCubic(span(s, 0.55, 0.9))
	local on = if s >= 0.55 then 1 else 0
	showFrame(ui.BannerEdge, lerp(-0.7, 0.5, slide), 0.775, 1.3, 0.158, on, -3)
	showFrame(ui.Banner, lerp(1.7, 0.5, slide), 0.775, 1.3, 0.14, on * 0.96, -3)
	local pop = span(s, 0.8, 1.02)
	local k = lerp(2.4, 1, outCubic(pop))
	showLabel(ui.Name, 0.5, 0.775, 0.8 * k, 0.12 * k, pop, -3)
	local rp = outCubic(span(s, 1, 1.25))
	if ui.Income then
		showLabel(ui.Rarity, lerp(0.1, 0.33, rp), 0.89, 0.34, 0.054, rp, -3)
		showLabel(ui.Income, lerp(0.9, 0.67, rp), 0.89, 0.34, 0.054, rp, -3)
	else
		showLabel(ui.Rarity, lerp(0.2, 0.5, rp), 0.89, 0.5, 0.054, rp, -3)
	end
	for i, l in ui.Stickers do
		local at = 1.5 + i * 0.25
		local u = span(s, at, at + 0.2)
		local w = math.min(0.26, 0.36 * math.max(aspect, 0.9) / aspect)
		local kk = lerp(2.2, 1, outBack(u)) * (1 + 0.03 * math.sin(t * 5 + i))
		showLabel(l, if i % 2 == 1 then 0.04 + w / 2 else 0.96 - w / 2, if aspect < 1 then 0.12 else 0.2 + 0.02 * i, w * kk, 0.085 * kk, math.min(1, u * 3), if i % 2 == 1 then -9 else 9)
	end
	showLabel(ui.Quote, 0.5, 0.931, 0.7, 0.026, if self.HideQuote then 0 else span(s, 2, 2.3))
	local n = #ui.Stars
	for i, l in ui.Stars do
		local u = span(s, STAR_AT + i * 0.13, STAR_AT + 0.22 + i * 0.13)
		local size = 0.07 * math.min(1, aspect) * lerp(2.6, 1, outCubic(u))
		showLabel(l, 0.5 + (i - (n + 1) / 2) * 0.066 * math.min(1, aspect) / aspect, 0.648 - (i - (n + 1) / 2) * 0.0035, size / aspect, size, u, (1 - u) * 160)
	end
	showLabel(ui.Tap, 0.5, 0.976, 0.4, 0.03, span(s, 2.4, 2.7) * (0.7 + 0.3 * math.sin(t * 5)))
	if ui.Test then
		showLabel(ui.Test, 0.5, 0.028, 0.6, 0.028, span(s, 1.2, 1.5) * 0.9)
	end
end

----------------------------------------------------------------------
-- 3D
----------------------------------------------------------------------
function Stage.Camera(self: any, t: number, aspect: number): (CFrame, number)
	local pos, look, fov
	local roll = 0
	local figH = self.FigSize.Y
	if t < T.LAUNCH then
		local a = smooth(span(t, 0, T.CHARGE))
		local b = smooth(span(t, T.CHARGE, T.LAUNCH))
		pos = Vector3.new(2.5, 10, -44):Lerp(Vector3.new(2, 3, -20), a):Lerp(Vector3.new(0, 1.6, -13), b)
		look = Vector3.new(0, 4.4, 0):Lerp(Vector3.new(0, 5.4, 0), b)
		fov = lerp(55, 46, b)
	elseif t < T.IMPACT and self.Theme and self.Theme.Camera then
		local r
		pos, look, fov, r = self:CallTheme("Camera", t, aspect)
		if not pos then
			return self:Camera(t, aspect) -- it broke: the plain flight takes over
		end
		roll = r or 0
	elseif t < T.IMPACT then
		-- one flowing move: up behind the beam head, around it, then down again with the rays
		local up = span(t, T.LAUNCH, T.APEX)
		local down = span(t, T.RAYS + 0.1, T.IMPACT)
		local turn = smooth(span(t, T.LAUNCH, T.IMPACT)) * math.pi * 2
		local hold = smooth(span(t, T.APEX - 0.6, T.RAYS))
		local h = headY(t - 0.05 * smooth(up))
		-- below the head, level with it in the middle of the climb, below it again before it bursts
		local side = smooth(span(t, T.LAUNCH + 0.7, T.LAUNCH + 1.6)) * (1 - smooth(span(t, T.APEX - 1.1, T.APEX - 0.1)))
		local y = lerp(lerp(1.6, h - lerp(30, 4, side), smooth(math.min(1, up * 3))), SKY - 96, hold)
		local r = lerp(lerp(13, lerp(40, 62, side), smooth(math.min(1, up * 2))), 128, hold)
		local lookY = lerp(math.max(5.4, h - 9 * side), SKY - 4, hold)
		y = math.max(y, 1.6) -- never under the altar
		roll = math.sin(span(t, T.LAUNCH, T.IMPACT) * math.pi * 3) * 0.2
		local fall = down * down * (3 - 2 * down)
		y = lerp(y, 5, fall ^ 1.15)
		r = lerp(r, 25, fall)
		lookY = lerp(lookY, 5, smooth(math.min(1, down * 1.5)))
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
			{ self.Eye + Vector3.new(0.6, -0.5, -5.6), self.Eye + Vector3.new(-0.3, -0.35, 0), Vector3.new(0, 0, 1.2) },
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
		local yaw = math.sin(s * 0.45) * 0.2
		local mid = figH / 2 - 2 * d * tan * 0.155 -- the figure sits in the upper part of the picture
		pos = Vector3.new(math.sin(yaw) * d, math.max(0.7, mid - 0.6), -math.cos(yaw) * d)
		look = Vector3.new(0, mid, 0)
		local out = smooth(span(s, 0.25, 0.95))
		if out < 1 then
			pos = (self.Eye * Vector3.new(0, 1, 1) + Vector3.new(-1.6 + s * 1.5, -0.7, -6)):Lerp(pos, out)
			look = (self.Eye * Vector3.new(0, 1, 0) + Vector3.new(0, -0.5, 0)):Lerp(look, out)
			roll = -0.14 * (1 - out)
		end
	end
	-- shake: rising while it charges, hard kicks on every hit
	local shake = 0.16 * span(t, T.CHARGE, T.LAUNCH) * (if t < T.LAUNCH then 1 else 0)
	for _, hit in self.Look.Shakes or { { T.LAUNCH, 0.9, 0.9 }, { T.APEX, 1.6, 0.6 } } do
		if t >= hit[1] and t < T.IMPACT then
			shake += hit[2] * (1 - span(t, hit[1], hit[1] + hit[3])) ^ 2
		end
	end
	for _, hit in { { T.IMPACT, 0.8, 0.8 }, { T.REVEAL, 0.35, 0.5 } } do
		if t >= hit[1] then
			shake += hit[2] * (1 - span(t, hit[1], hit[1] + hit[3])) ^ 2
		end
	end
	local jx = (math.sin(t * 71) + math.sin(t * 113 + 1)) * 0.5 * shake
	local jy = (math.sin(t * 83 + 2) + math.sin(t * 131)) * 0.5 * shake
	local cf = CFrame.lookAt((ORIGIN * CFrame.new(pos)).Position, (ORIGIN * CFrame.new(look)).Position)
	cf = cf * CFrame.new(jx * 0.5, jy * 0.5, 0) * CFrame.Angles(math.rad(jy), math.rad(jx), roll)
	-- the host's camera glides into ours, no cut
	local host = self.Host
	if host and host.Cam and t < self.From + 1.2 then
		local u = smooth(span(t, self.From, self.From + 1.2))
		return host.Cam:Lerp(cf, u), lerp(host.Fov, fov, u)
	end
	return cf, fov
end

-- colour of the magic at time t
function Stage.Magic(self: any, t: number): Color3
	if t >= T.APEX then
		return (if self.Look.Magic then self.Look.Magic[3] else GOLD):Lerp(self.Color, span(t, T.APEX, T.APEX + 0.25))
	end
	local steps = self.Look.Magic or { BLUE, PURPLE, GOLD }
	if t >= T.PURPLE then
		return steps[1]:Lerp(steps[2], span(t, T.PURPLE, T.PURPLE + 0.12)):Lerp(steps[3], span(t, T.GOLD, T.GOLD + 0.12))
	end
	return steps[1]
end

function Stage.Update(self: any, t: number, aspect: number): (CFrame, number)
	ORIGIN, Kit.Origin = self.Origin, self.Origin
	-- in a host's room our things fade in instead of popping up
	local intro = if self.Host then span(t, self.From, self.From + 0.5) else 1
	local camCF, fov = self:Camera(t, aspect)
	local magic = self:Magic(t)
	local charge = span(t, T.CHARGE, T.LAUNCH)
	local launched = t >= T.LAUNCH
	local landed = t >= T.IMPACT
	local use, look = self.Use, self.Look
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
		c.Part.Transparency = if landed and c.Z > 0 then 1 else 0
	end

	-- magic circle on the altar; after the reveal it stands up behind the influencer
	local spin = t * 0.5 + charge * charge * 6
	placeCircle(self.Ground, ORIGIN * CFrame.new(0, 0.12, 0), GROUND_R * (0.75 + 0.25 * smooth(charge)), spin, magic, if use.Circle and (not self.Theme or not launched or landed) then (0.35 + 0.6 * (if landed then 0.3 else charge)) * intro else 0)
	local skyIn = outBack(span(t, T.APEX, T.APEX + 0.7))
	if reveal >= 0 then
		local r = self.FigSize.Y * 0.95 * outBack(span(reveal, 0, 0.5))
		placeCircle(self.Sky, ORIGIN * CFrame.new(0, self.FigSize.Y * 0.55, 7) * CFrame.Angles(math.rad(90), 0, 0), r, t * 0.35, magic:Lerp(WHITE, 0.25), if use.Halo then 0.85 else 0)
	else
		placeCircle(self.Sky, ORIGIN * CFrame.new(0, SKY, 0), SKY_R * skyIn, t * 0.6, magic, if use.SkyCircle and t >= T.APEX and not landed then 0.95 else 0)
	end

	-- in the sky: a second gold circle turning above the first, rays fanning out and an orb that swells
	-- until the rays strike down
	local up = if use.SkyCircle and t >= T.APEX and not landed then 1 else 0
	local ringIn = outBack(span(t, T.APEX + 0.25, T.APEX + 0.95))
	if reveal < 0 then
		placeCircle(self.Sky2, ORIGIN * CFrame.new(0, SKY + 34, 0), SKY_R * 1.5 * ringIn, -t * 0.4, GOLD, up * 0.9)
	else
		placeCircle(self.Sky2, ORIGIN * CFrame.new(0, self.FigSize.Y * 0.55, 8) * CFrame.Angles(math.rad(90), 0, 0), self.FigSize.Y * 1.5 * outBack(span(reveal, 0.12, 0.7)), -t * 0.25, look.HaloColor or GOLD, if use.Halo then 0.7 else 0)
	end
	local skyCF = ORIGIN * CFrame.new(0, SKY + 50, 0) * CFrame.Angles(math.rad(-90), 0, 0) -- front side down
	placeCard(self.SkyGlow, skyCF, 520 * skyIn, 520 * skyIn, magic, up * 0.6)
	for i, c in self.SkyRays do
		local len = 420 * outCubic(span(t, T.APEX + 0.1, T.APEX + 0.9))
		placeCard(c, skyCF * CFrame.new(0, 0, 4) * CFrame.Angles(0, 0, i / #self.SkyRays * math.pi * 2 + t * 0.25) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 90 else 48, len, if i % 2 == 0 then magic else GOLD, up * 0.8)
	end
	local gather = span(t, T.APEX + 0.5, T.RAYS)
	if up > 0 and gather > 0 then
		local d = (12 + 22 * gather ^ 3 + math.sin(t * 44) * 1.2) * (1 - smooth(span(t, T.RAYS, T.RAYS + 0.5)) * 0.7)
		self.Orb.Size = Vector3.new(d, d, d)
		self.Orb.CFrame = ORIGIN * CFrame.new(0, SKY - 6, 0)
		self.Orb.Transparency = 0
		placeCard(self.OrbGlow, CFrame.lookAt((ORIGIN * CFrame.new(0, SKY - 6, 0)).Position, camCF.Position), d * 5, d * 5, magic:Lerp(WHITE, 0.3), 0.9)
	else
		hide(self.Orb)
		placeCard(self.OrbGlow, ORIGIN, 0, 0, WHITE, 0)
	end

	-- the beam and its head
	local h = headY(t)
	local thin = 1 - smooth(span(t, T.APEX + 0.15, T.APEX + 0.9))
	local grow = outBack(span(t, T.LAUNCH, T.LAUNCH + 0.3))
	local throb = 1 + math.sin(t * 38) * 0.07
	local beamOn = if use.Beam and launched and not landed then thin else 0
	placeBeam(self.Core, 0, 0, 2, h, 5 * grow * throb * thin, WHITE, beamOn)
	placeBeam(self.Glow, 0, 0, 2, h, 8 * grow * throb * thin, magic, beamOn * 0.45)
	placeShaft(self.Shaft, camCF, 0, 0, 2, h, 34 * grow * throb * thin, magic, beamOn)
	placeShaft(self.ShaftWide, camCF, 0, 0, 2, h, 90 * grow * thin, magic, beamOn * 0.5)
	-- pillar of light the influencer stands in
	if use.Pillar and landed and reveal < 0.6 then
		local w = (1 - smooth(span(reveal, 0, 0.6))) * outBack(span(t, T.IMPACT, T.IMPACT + 0.3))
		placeShaft(self.ShaftWide, camCF, 0, 14, -4, 600, 74 * w, magic, 0.9)
		placeShaft(self.Shaft, camCF, 0, 13, -4, 600, 30 * w * throb, WHITE:Lerp(magic, 0.25), 1)
	end

	local headR = if launched then 4.5 + 3.5 * smooth(span(t, T.LAUNCH, T.APEX)) else charge * charge * 1.6
	local boom = span(t, T.APEX, T.APEX + 0.6)
	if t > T.CHARGE and boom < 1 and (use.Beam or not launched) then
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
		placeCard(self.HeadSoft, CFrame.lookAt(at.Position, camCF.Position), headR * 8.5, headR * 8.5, magic, a * 0.8)
	else
		hide(self.Head)
		hide(self.HeadGlow)
		-- the same sparkle flashes on the eye of the silhouette in the last close-up
		local g = span(t, T.REVEAL - CLOSE_LEN + 0.12, T.REVEAL)
		local size = if g > 0 and g < 1 then math.sin(g * math.pi) else 0
		local eye = ORIGIN * CFrame.new(self.Eye)
		placeCard(self.HeadSoft, CFrame.lookAt(eye.Position, camCF.Position), 3 * size, 3 * size, self.Color, 0.55)
		for i, p in self.Flare do
			if size > 0.02 then
				local long = i <= 2
				p.Size = Vector3.new((if long then 3.4 else 1.4) * size, 0.13 * size, 0.05)
				p.CFrame = (camCF.Rotation + eye.Position) * CFrame.Angles(0, 0, g * 0.8 + math.rad(({ 0, 90, 45, 135 })[i]))
				p.Color = WHITE
				p.Transparency = 0
			else
				hide(p)
			end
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
			p.Transparency = 1 - math.sin(life * math.pi) * 0.95 * intro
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
	local cloudKey = if h <= GachaCapsule.Center then 0 elseif t >= T.APEX + 0.3 then 1 else t
	for _, c in if self.CloudKey == cloudKey then {} else self.Clouds do
		local passed = span(h, c.Y - 30, c.Y + 160)
		local r = c.R + 46 * outCubic(passed)
		c.Part.CFrame = ORIGIN * CFrame.new(math.cos(c.A) * r, c.Y + 14 * passed, math.sin(c.A) * r) * CFrame.Angles(0, -c.A + math.pi / 2, 0) * c.Off
		c.Part.Color = c.Tint:Lerp(magic, 0.5 * (1 - math.abs(2 * span(h, c.Y - 140, c.Y + 260) - 1)) + (if t >= T.APEX then 0.2 else 0))
	end
	self.CloudKey = cloudKey
	-- from the reveal on, the moon stands right behind the influencer as a big dark disc, so the figure pops
	local moonAt = ORIGIN * CFrame.new(0, 95, 1050)
	if reveal >= 0 then
		local chest = (ORIGIN * CFrame.new(0, self.FigSize.Y * 0.62, 0)).Position
		moonAt = CFrame.new(chest + (chest - camCF.Position).Unit * 1050)
	end
	local moonOn = use.Moon or reveal >= 0
	self.Moon.CFrame = moonAt
	self.Moon.Transparency = if moonOn then 0 else 1
	self.Moon.Color = if reveal >= 0 then (look.Disc or Color3.fromRGB(70, 34, 128)):Lerp(self.Color, 0.12) else Color3.fromRGB(236, 206, 246):Lerp(magic, 0.05)
	local glowAt = moonAt.Position:Lerp(camCF.Position, if reveal >= 0 then -0.1 else 0.2)
	placeCard(self.MoonGlow, CFrame.lookAt(glowAt, camCF.Position), 860, 860, magic:Lerp(look.DiscGlow or Color3.fromRGB(220, 150, 255), 0.6), if reveal >= 0 then 0.6 elseif moonOn then 0.32 else 0)

	-- rays from the sky circle: one after another around the altar, the biggest one last in the middle
	for i, ray in self.Rays do
		local last = i == #self.Rays
		local start = if last then T.IMPACT - 0.55 else T.RAYS - 0.25 + (i - 1) * 0.085
		local u = span(t, start, start + 0.45)
		if u <= 0 or landed then
			placeCard(ray.Outer, ORIGIN, 0, 0, WHITE, 0)
			hide(ray.Inner)
		else
			local a = i * 2.399 -- golden angle: neighbours never strike side by side
			local r = if last then 0 else 7 + 62 * hash(i, 61)
			local bottom = lerp(SKY, 0, u * u)
			local w = (if last then 9 else 2.4 + hash(i, 62) * 2.4) * (0.75 + 0.25 * math.sin(t * 40 + i))
			local col = if last then magic elseif i % 3 == 0 then GOLD elseif i % 3 == 1 then magic else WHITE
			placeShaft(ray.Outer, camCF, math.cos(a) * r, math.sin(a) * r, bottom, SKY, w * 5, col, 0.95)
			placeBeam(ray.Inner, math.cos(a) * r, math.sin(a) * r, bottom, SKY, w * 0.5, WHITE:Lerp(col, 0.15), 1)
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
	-- glitter raining around the influencer
	for i, p in self.Confetti do
		if reveal >= 0.1 then
			local life = ((reveal - 0.1) * (0.16 + hash(i, 91) * 0.1) + hash(i, 92)) % 1
			local a, r = hash(i, 93) * math.pi * 2, 2.5 + hash(i, 94) * 9
			p.CFrame = ORIGIN * CFrame.new(math.cos(a) * r + math.sin(t * 1.3 + i) * 0.5, 13 * (1 - life), math.max(math.sin(a) * r, -math.sin(a) * r * 0.4)) * CFrame.Angles(t * 3 + i, t * 2.2 + i * 2, 0)
			p.Transparency = 1 - math.min(1, math.sin(life * math.pi) * 3) * span(reveal, 0.1, 0.4)
		else
			hide(p)
		end
	end
	-- turning rays behind the influencer
	local back = look.Back or { self.Color:Lerp(Color3.fromRGB(90, 40, 170), 0.45), GOLD }
	for i, c in self.Back do
		local a = i / #self.Back * math.pi * 2 + t * 0.2
		local len = 44 * outCubic(span(reveal, 0, 0.45))
		placeCard(c, ORIGIN * CFrame.new(0, self.FigSize.Y * 0.55, 11) * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2, 0), if i % 2 == 0 then 9 else 5, len, back[i % 2 + 1], if reveal >= 0 then 0.4 else 0)
	end
	for _, p in self.BackPillars do
		p.Transparency = if landed then 1 else 0
	end

	-- the influencer: floats down as a silhouette, lands on the reveal
	local floatY = 1.4 * (1 - smooth(span(t, T.IMPACT, T.CLOSE)))
	local figCF = ORIGIN * CFrame.new(0, (if landed then floatY else -300) + (if reveal > 0 then math.abs(math.sin(reveal * 2.2)) * 0.12 else 0), 0) * CFrame.Angles(0, if reveal > 0 then math.sin(reveal * 0.9) * 0.16 + (1 - outCubic(span(reveal, 0, 0.45))) * math.pi * 2 else 0, 0)
	for _, f in self.Figure do
		f.Part.CFrame = figCF * f.Rel
	end
	local open = span(reveal, 0, 0.3)
	self.Silhouette.Enabled = landed and open < 1
	self.Silhouette.FillColor = if reveal >= 0 then WHITE else BLACK
	self.Silhouette.FillTransparency = open
	self.Silhouette.OutlineTransparency = open
	if self.MutationGlow then
		self.MutationGlow.Enabled = open >= 1
	end
	self.Light.Color = if reveal >= 0 then Color3.fromRGB(255, 244, 230) else magic
	self.Light.Brightness = if reveal >= 0 then self.HeroLight else (0.6 + charge * 2) * intro

	-- impact frames: two instants of hard black and white right before the big flashes
	if self.Theme then
		self:CallTheme("Update", self.ThemeState, t, {
			Cam = camCF, -- in the world, for the cards that turn to the camera
			Eye = ORIGIN:PointToObjectSpace(camCF.Position), -- the same point in stage coordinates
			Aspect = aspect,
			Magic = magic, -- colour of the magic now: charge steps, then the rarity colour from APEX on
			Charge = charge,
			Intro = intro,
			Reveal = reveal, -- seconds since the influencer is shown, negative before
		})
	end
	self.Grade = t >= T.LAUNCH - 0.09 and not launched or t >= T.REVEAL - 0.09 and reveal < 0

	self:UpdateUI(t, aspect)
	return camCF, fov
end

----------------------------------------------------------------------
-- Night sky while the scene runs (client only, everything is put back)
----------------------------------------------------------------------
-- The scene has its full light from the first frame (UI/SceneLight); night(1, t) swaps the sky and sets the bloom when the room is gone.
local AMBIENT = 178 / 255 -- brightest channel of the ambient light: it has to light the scene on its own
local SUN = 0.55 -- the sun only shapes things, the ambient light already does most of the work

-- the theme's Ambient gives the hue, the strength is the same for every theme (a dark one says Glow = 0.85)
function GachaScene.AmbientFor(look: any): Color3
	local c = look.Ambient or Color3.fromRGB(128, 112, 170)
	local k = AMBIENT * (look.Glow or 1) / math.max(c.R, c.G, c.B)
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- Bloom: strong while the camera flies, so everything bright glows. Gone when the influencer is on screen, or pale ones
-- turn into a white blob.
local BLOOM_FLY = { Intensity = 0.6, Size = 30, Threshold = 0.95 }
local BLOOM_HERO = { Intensity = 0.25, Size = 14, Threshold = 2 }

local function setNight(look: any, fade: number): ((number, number) -> (), () -> (), ColorCorrectionEffect)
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
	SceneLight.Begin("Gacha")
	SceneLight.Set("Gacha", GachaScene.AmbientFor(look), (look.Sun or 2) * SUN, fade)
	local impact = Instance.new("ColorCorrectionEffect")
	local dark = false
	local bloom: any = Lighting:FindFirstChildOfClass("BloomEffect")
	local function night(u: number, t: number)
		if dark and bloom then
			local k = span(t, T.LAUNCH, T.LAUNCH + 0.4) * (1 - span(t, T.IMPACT - 0.3, T.IMPACT))
			for name, v in BLOOM_HERO do
				bloom[name] = lerp(v, (BLOOM_FLY :: any)[name], k)
			end
		end
		if dark or u < 1 then
			return
		end
		dark = true
		SceneLight.FrontLight(false) -- under the launch flash
		-- no haze, it washes the colours out of everything a few hundred studs away
		set(Lighting:FindFirstChildOfClass("Atmosphere"), { Density = 0, Haze = 0, Glare = 0 })
		set(bloom, BLOOM_HERO)
		set(Workspace.Terrain:FindFirstChildOfClass("Clouds"), { Enabled = false })
		for _, inst in Lighting:GetChildren() do
			if inst:IsA("Sky") then
				inst.Parent = nil
				table.insert(parked, inst)
			end
		end
		local sky = Instance.new("Sky")
		sky.Name = "GachaSky"
		sky.StarCount = if look.SkyWall then 0 else 5000
		sky.CelestialBodiesShown = false
		sky.Parent = Lighting
		table.insert(temp, sky)
	end

	impact.Name = "GachaImpactFrame"
	impact.Saturation = -1
	impact.Contrast = 1
	impact.Enabled = false
	impact.Parent = Lighting
	table.insert(temp, impact)

	return night, function()
		SceneLight.End("Gacha")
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
	end, impact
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
-- host (UI/CrateOpening): { Origin, Crate, Cam, Fov, Words?, Odds?, Info?, Again?, Parent, OnFrame(t, magic) }.
-- Crate = whose theme it is. Info = result of a real drop: { Stars, MaxStars, Stickers = { { Text, Color } }, Income,
-- Mutation }; without it the scene says it was only a test. Failed is set when the scene broke before its end. The beam then starts from
-- the host's own crate, in its room and from its camera; the host gets the camera back at the end. OnFrame moves the
-- crate and the room and has to depend on t only. Call GachaScene.Prepare(id, host) early to avoid a hitch.
function GachaScene.Prepare(influencerId: string, host: any)
	local gui = Instance.new("ScreenGui")
	host.Gui = gui
	host.Stage = GachaScene.NewStage(influencerId, gui, host)
	host.Stage:Update(host.Stage.From, 1.78) -- everything that is not on yet hides itself
	host.Stage.Folder.Parent = host.Parent
end

function GachaScene.Play(influencerId: string, host: any?): boolean
	local embedded = host ~= nil
	local function taken(): boolean
		return not embedded and otherBusy ~= nil and otherBusy() == true
	end
	local player = Players.LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if running or not playerGui or not Config.Influencers[influencerId] or not player.Character then
		return false
	end
	if taken() or Lighting:FindFirstChild("ServerMomentCC") or not embedded and SceneLight.WorldBusy() then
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
		if host and not host.Stage then
			GachaScene.Prepare(influencerId, host)
		end
		local gui = if host then host.Gui else Instance.new("ScreenGui")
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

		local stage = if host then host.Stage else GachaScene.NewStage(influencerId, gui)
		table.insert(undo, function()
			stage.Folder:Destroy()
		end)
		if not host then
			stage.Folder.Parent = Workspace
		end
		gui.Parent = playerGui
		local night, day, impact = setNight(stage.Look, if SceneLight.IsActive() then 0.3 else 0)
		table.insert(undo, day)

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

		local sounds = {}
		for _, s in SOUNDS do -- the theme brings its own sounds for the flight
			if not (stage.Theme and stage.Theme.Sounds) or s[1] < T.LAUNCH or s[1] >= T.IMPACT then
				table.insert(sounds, s)
			end
		end
		for _, s in if stage.Theme and stage.Theme.Sounds then stage.Theme.Sounds else {} do
			table.insert(sounds, s)
		end
		-- the win jingle follows the rarity of the drop
		table.insert(sounds, { T.REVEAL, Sounds.DropKey(stage.Rarity.Order) or "WinRare", 0.9, 1 })
		for i = 1, stage.LitStars do
			table.insert(sounds, { T.REVEAL + STAR_AT + 0.2 + i * 0.13, "Coins", 0.45, 0.9 + i * 0.12 })
		end
		for i, w in if host and host.Words then host.Words else {} do
			local at = GachaScene.WordTime(i, #host.Words)
			table.insert(sounds, { at, "Boom", 0.6, 0.9 + i * 0.05 })
			table.insert(sounds, { at, "HeavyHit", 0.5, 1.2 + i * 0.06 })
		end
		for i = 1, #stage.UI.Letters do
			table.insert(sounds, { T.APEX + 0.1 + (i - 1) * 0.09, "Notify", 0.4, 0.8 * 2 ^ ((i - 1) * 2 / 12) })
		end
		table.sort(sounds, function(a, b)
			return a[1] < b[1]
		end)
		local t, cue = stage.From, 1
		while sounds[cue] and sounds[cue][1] < t do
			cue += 1
		end
		local again = host and host.Again
		stage.HideQuote = again ~= nil
		local function tap()
			if t < T.REVEAL then
				if t > stage.From + 0.5 then -- skip
					t = T.REVEAL
					while sounds[cue] and sounds[cue][1] < T.REVEAL do
						cue += 1
					end
				end
			elseif t > T.REVEAL + 1.6 then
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
		-- OPEN AGAIN of a crate bought in the shop: { Text, CanUse, Use() }
		local againButton: any = nil
		local function useAgain()
			if t < T.REVEAL + 1.6 then
				return
			elseif again.CanUse then
				again.Use()
				finish()
			else
				Theme.PlaySound("Error", 0.4)
			end
		end
		if again then
			local b = Instance.new("TextButton")
			againButton = b
			b.Name = "OpenAgain"
			b.AnchorPoint = Vector2.new(0.5, 0.5)
			b.Position = UDim2.fromScale(0.5, 0.936)
			b.Size = UDim2.new(0.34, 60, 0.05, 0)
			b.BackgroundColor3 = if again.CanUse then Color3.fromRGB(255, 140, 40) else Color3.fromRGB(96, 96, 110)
			b.Font = FONT
			b.Text = again.Text
			b.TextScaled = true
			b.TextColor3 = WHITE
			b.ZIndex = 31
			b.Visible = false
			b.Parent = gui
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.3, 0)
			corner.Parent = b
			b.Activated:Connect(useAgain)
		end
		ContextActionService:BindActionAtPriority(SINK, function(_: string, state: Enum.UserInputState, input: InputObject)
			if state == Enum.UserInputState.Begin then
				if input.KeyCode == Enum.KeyCode.R then
					if again then
						useAgain()
					end
				else
					tap()
				end
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.Space, Enum.KeyCode.Return, Enum.KeyCode.E, Enum.KeyCode.R, Enum.KeyCode.ButtonA)
		table.insert(undo, function()
			ContextActionService:UnbindAction(SINK)
		end)
		local died = player.CharacterRemoving:Connect(finish)
		table.insert(undo, function()
			died:Disconnect()
		end)

		RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, function(dt: number)
			if taken() then
				finish()
				return
			end
			t += math.min(dt, 0.1)
			while sounds[cue] and sounds[cue][1] <= t do
				local s = sounds[cue]
				cue += 1
				Theme.PlaySound(s[2] :: string, s[3] :: number, s[4] :: number)
			end
			local c = Workspace.CurrentCamera
			local vp = c.ViewportSize
			local okFrame, cf, fov = pcall(function()
				local a, b = stage:Update(t, math.max(vp.X, 1) / math.max(vp.Y, 1))
				if host then
					host.OnFrame(t, stage:Magic(t))
				end
				return a, b
			end)
			night(if host then span(t, stage.From, T.LAUNCH) else 1, t)
			if not okFrame then
				warn("[GachaScene] frame failed:", cf)
				if host then
					host.Failed = true
				end
				finish()
				return
			end
			c.CameraType = Enum.CameraType.Scriptable
			c.CFrame = cf
			c.FieldOfView = fov
			impact.Enabled = stage.Grade == true
			skip.Visible = t < T.REVEAL
			if againButton then
				againButton.Visible = t > T.REVEAL + 1.6
			end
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
