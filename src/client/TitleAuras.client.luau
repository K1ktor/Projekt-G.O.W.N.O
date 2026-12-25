-- TitleAuras: every player gets a ground aura at their feet based on their level title
-- (Config.Levels.Titles, player attribute "Title" set by LevelService; falls back to "Level").
-- Higher title = more epic aura: Nobody gets a faint grey ring, The Algorithm gets rainbow rings,
-- spinning arcs, orbiting comets, light pillars, fire, glow and a light.
--
-- Purely cosmetic and client-side: every client draws the auras of ALL players itself, so everyone
-- sees everyone's aura and the server sends nothing. Rebuilt on respawn and when the title changes
-- (with a burst + shockwave on a title-up).
--
-- Performance (phones / tablets):
--   * rings are HandleAdornments (no physics parts); particles live on Attachments in the root part
--   * quality follows Settings "Effects" (local player attribute FxQuality set by UI/Juice):
--       Full = full auras for the 12 nearest players (<160 studs), simplified for the next 12
--       Low  = simplified auras (rings + few particles, no beams / lights) for the 8 nearest (<100)
--       Off  = no auras at all
--   * FPS under 30 drops one quality step automatically; at most 4 lights at once
--
-- Placement: the aura lives on its own invisible anchored part (in the camera, local only) that is
-- moved every frame to the ground under the player (raycast down, ignoring characters and the
-- vehicle they sit in) with NO rotation: it stays flat even when the player / scooter tilts or jumps.
-- Rings sit a hair above the floor so the floor never hides them, but they are not AlwaysOnTop,
-- so buildings and objects above / in front still cover them normally.
--
-- Size grows with EVERY level (not only per title): the outermost ring radius follows
-- auraRadius(level), from ~1.8 studs at Lv 1 to 7.5x the player's height at MaxLevel
-- (diameter = 15x player height, ~75 studs). The tier design is scaled to that radius.
-- Rebirths (player attribute): the Lv 100 size grows with Config.Rebirth.AuraSize, lines get thicker and
-- every rebirth adds a gold ring outside the design (up to MAX_REBIRTH_RINGS). At Lv 1 it is small for everybody.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local BattlePass = require(Shared:WaitForChild("BattlePass"))

local localPlayer = Players.LocalPlayer
local TITLES = Config.Levels.Titles
local NT = #TITLES

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local FLAT = CFrame.Angles(math.rad(90), 0, 0) -- cylinder adornments point along Z -> lay them flat
local WHITE = Color3.new(1, 1, 1)
local TAU = math.pi * 2

local FULL_COUNT, FULL_DIST = 12, 160
local LOW_COUNT_FULLQ, LOW_DIST_FULLQ = 24, 220
local LOW_COUNT_LOWQ, LOW_DIST_LOWQ = 8, 100
local MAX_LIGHTS = 4
local GROUND_LIFT = 0.12 -- rings float this far above the floor (no z-fighting with it)
local RAY_EXTRA = 40 -- how far below the feet we look for ground
local MIN_RADIUS = 1.8 -- outer ring radius at Lv 1
local MAX_DIAMETER_HEIGHTS = 15 -- outer ring diameter at MaxLevel, in player heights
local MAX_REBIRTH_RINGS = 5
local REBIRTH_COLOR = Color3.fromRGB(255, 200, 60)
local GROWTH_EXP = 1.15 -- >1 = a bit slower early, faster late (still visible every level)

----------------------------------------------------------------------
-- Tier designs, from the lowest title to the highest (12 steps).
-- Ring = main ground ring { radius, width, transparency }; Disc = glow pool transparency;
-- Rings2 = extra rings { radius, width, transparency, spin }; Arcs = spinning arc segments;
-- Sparks / Rise / Fire = particles per second (Full quality); Orbit = orbiting comets;
-- Pillars = light beams rising from the ring; Light = { range, brightness }; Pulse = ring breathing.
----------------------------------------------------------------------
type Tier = {
	Ring: { number },
	Disc: number?,
	Rings2: { { number } }?,
	Arcs: { Count: number, Angle: number, Radius: number, Speed: number }?,
	Sparks: number?,
	Rise: number?,
	Fire: number?,
	Orbit: { Count: number, Radius: number, Speed: number }?,
	Pillars: { Count: number, Height: number, Width: number }?,
	Light: { number }?,
	Pulse: number?,
	Rainbow: boolean?,
}

local TIERS: { Tier } = {
	-- 1 Nobody: barely there
	{ Ring = { 1.6, 0.12, 0.8 } },
	-- 2 Lurker: faint ring + a little dust
	{ Ring = { 1.7, 0.15, 0.7 }, Sparks = 1.5 },
	-- 3 Newbie Streamer
	{ Ring = { 1.8, 0.18, 0.55 }, Disc = 0.92, Sparks = 3 },
	-- 4 Micro Influencer
	{ Ring = { 1.9, 0.2, 0.5 }, Disc = 0.9, Rings2 = { { 1.3, 0.1, 0.6, 0 } }, Sparks = 5, Pulse = 0.08 },
	-- 5 Rising Creator: first spinning arcs
	{
		Ring = { 2, 0.2, 0.45 },
		Disc = 0.88,
		Arcs = { Count = 2, Angle = 70, Radius = 2.5, Speed = 1.2 },
		Sparks = 6,
		Rise = 3,
		Pulse = 0.1,
	},
	-- 6 Trending
	{
		Ring = { 2.1, 0.22, 0.4 },
		Disc = 0.86,
		Rings2 = { { 1.4, 0.1, 0.55, -0.6 } },
		Arcs = { Count = 3, Angle = 60, Radius = 2.7, Speed = 1.5 },
		Sparks = 8,
		Rise = 5,
		Light = { 6, 0.6 },
		Pulse = 0.12,
	},
	-- 7 Viral: orbiting comets
	{
		Ring = { 2.2, 0.25, 0.35 },
		Disc = 0.84,
		Rings2 = { { 1.5, 0.12, 0.5, -0.8 } },
		Arcs = { Count = 3, Angle = 80, Radius = 2.9, Speed = 1.8 },
		Sparks = 10,
		Rise = 8,
		Orbit = { Count = 2, Radius = 2.4, Speed = 2.2 },
		Light = { 7, 0.8 },
		Pulse = 0.14,
	},
	-- 8 Verified: first light pillars
	{
		Ring = { 2.3, 0.26, 0.3 },
		Disc = 0.82,
		Rings2 = { { 1.5, 0.12, 0.45, -0.9 }, { 3.2, 0.08, 0.6, 0.4 } },
		Arcs = { Count = 3, Angle = 80, Radius = 2.9, Speed = 2 },
		Sparks = 12,
		Rise = 10,
		Orbit = { Count = 2, Radius = 2.6, Speed = 2.4 },
		Pillars = { Count = 2, Height = 7, Width = 0.35 },
		Light = { 8, 1 },
		Pulse = 0.16,
	},
	-- 9 Celebrity: gold, more of everything
	{
		Ring = { 2.4, 0.28, 0.25 },
		Disc = 0.8,
		Rings2 = { { 1.6, 0.14, 0.4, -1 }, { 3.4, 0.1, 0.55, 0.5 } },
		Arcs = { Count = 4, Angle = 70, Radius = 3, Speed = 2.2 },
		Sparks = 16,
		Rise = 12,
		Orbit = { Count = 3, Radius = 2.7, Speed = 2.6 },
		Pillars = { Count = 3, Height = 8, Width = 0.4 },
		Light = { 9, 1.2 },
		Pulse = 0.18,
	},
	-- 10 Megastar: fire
	{
		Ring = { 2.5, 0.3, 0.2 },
		Disc = 0.78,
		Rings2 = { { 1.7, 0.15, 0.35, -1.2 }, { 3.6, 0.12, 0.5, 0.6 } },
		Arcs = { Count = 4, Angle = 80, Radius = 3.1, Speed = 2.5 },
		Sparks = 18,
		Rise = 14,
		Fire = 10,
		Orbit = { Count = 3, Radius = 2.8, Speed = 3 },
		Pillars = { Count = 4, Height = 9, Width = 0.45 },
		Light = { 10, 1.4 },
		Pulse = 0.2,
	},
	-- 11 Living Legend
	{
		Ring = { 2.6, 0.32, 0.15 },
		Disc = 0.75,
		Rings2 = { { 1.8, 0.16, 0.3, -1.4 }, { 3.8, 0.14, 0.45, 0.7 }, { 4.4, 0.06, 0.6, -0.3 } },
		Arcs = { Count = 5, Angle = 60, Radius = 3.2, Speed = 2.8 },
		Sparks = 22,
		Rise = 18,
		Fire = 16,
		Orbit = { Count = 4, Radius = 3, Speed = 3.2 },
		Pillars = { Count = 6, Height = 11, Width = 0.5 },
		Light = { 12, 1.7 },
		Pulse = 0.22,
	},
	-- 12 The Algorithm: rainbow everything
	{
		Ring = { 2.8, 0.35, 0.1 },
		Disc = 0.72,
		Rings2 = { { 1.9, 0.18, 0.25, -1.6 }, { 4, 0.16, 0.35, 0.8 }, { 4.8, 0.08, 0.5, -0.4 } },
		Arcs = { Count = 6, Angle = 50, Radius = 3.4, Speed = 3.2 },
		Sparks = 28,
		Rise = 22,
		Fire = 20,
		Orbit = { Count = 5, Radius = 3.2, Speed = 3.6 },
		Pillars = { Count = 8, Height = 14, Width = 0.55 },
		Light = { 14, 2 },
		Pulse = 0.25,
		Rainbow = true,
	},
}

-- Title index -> design (works even if the title list length changes)
local function tierDesign(idx: number): Tier
	if NT <= 1 then
		return TIERS[1]
	end
	local k = 1 + math.floor((idx - 1) / (NT - 1) * (#TIERS - 1) + 0.5)
	return TIERS[math.clamp(k, 1, #TIERS)]
end

local function titleIndex(p: Player): number
	local title = p:GetAttribute("Title")
	if type(title) == "string" then
		for i, t in TITLES do
			if t.Name == title then
				return i
			end
		end
	end
	local level = tonumber(p:GetAttribute("Level")) or 1
	local idx = 1
	for i, t in TITLES do
		if level >= t.Level then
			idx = i
		end
	end
	return idx
end

local function levelOf(p: Player): number
	return math.clamp(tonumber(p:GetAttribute("Level")) or 1, 1, Config.Levels.MaxLevel)
end

local function rebirthsOf(p: Player): number
	return tonumber(p:GetAttribute("Rebirths")) or 0
end

-- outermost ring radius for a level, given the player's height in studs
local function auraRadius(level: number, height: number, rebirths: number): number
	local maxL = math.max(2, Config.Levels.MaxLevel)
	local t = math.clamp((level - 1) / (maxL - 1), 0, 1)
	local maxR = height * MAX_DIAMETER_HEIGHTS / 2 * Config.RebirthBonus(rebirths).AuraSize
	return MIN_RADIUS + (maxR - MIN_RADIUS) * t ^ GROWTH_EXP
end

-- outermost radius a tier design draws at scale 1
local function designRadius(d: Tier): number
	local r = d.Ring[1]
	for _, r2 in d.Rings2 or {} do
		r = math.max(r, r2[1])
	end
	if d.Arcs then
		r = math.max(r, d.Arcs.Radius)
	end
	if d.Orbit then
		r = math.max(r, d.Orbit.Radius)
	end
	return r
end

----------------------------------------------------------------------
-- Quality
----------------------------------------------------------------------
local fpsLow = false
local function qualityLevel(): number -- 0 off, 1 low, 2 full
	local q = localPlayer:GetAttribute("FxQuality")
	local n = if q == "Off" then 0 elseif q == "Low" then 1 else 2
	if fpsLow and n > 0 then
		n -= 1
	end
	return n
end

----------------------------------------------------------------------
-- Aura objects
----------------------------------------------------------------------
type Ring = { Fixed: boolean?, Inst: CylinderHandleAdornment, Y: number, Spin: number, Phase: number, Alpha: number, Pulse: boolean }
type Aura = {
	Player: Player,
	Root: BasePart,
	Anchor: BasePart, -- invisible, anchored, always upright, on the ground under the player
	Drop: number, -- root centre -> feet (fallback when no ground is found)
	Ray: RaycastParams,
	Idx: number,
	Level: number,
	Rebirths: number,
	Design: Tier,
	Color: Color3,
	Rings: { Ring },
	Emitters: { { Pe: ParticleEmitter, Rate: number, Detail: boolean } },
	Beams: { Beam },
	Orbiters: { { Att: Attachment, Radius: number, Speed: number, Phase: number, Y: number } },
	PillarAtts: { { A0: Attachment, A1: Attachment, Radius: number, Phase: number } },
	Light: PointLight?,
	Instances: { Instance },
	FootY: number,
	Mode: number, -- 0 hidden, 1 simplified, 2 full
}

local auras: { [Player]: Aura } = {}
local holder: Instance = Workspace.CurrentCamera or Workspace

local function footOffset(char: Model, root: BasePart): number
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.RigType == Enum.HumanoidRigType.R6 then
		return root.Size.Y / 2 + 2
	end
	local hip = hum and hum.HipHeight or 2
	return root.Size.Y / 2 + hip
end

local function charHeight(char: Model): number
	local ok, size = pcall(function()
		return char:GetExtentsSize()
	end)
	return math.clamp(if ok then size.Y else 5, 4, 7)
end

local function seq(color: Color3, rainbow: boolean?): ColorSequence
	if rainbow then
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(80, 255, 140)),
			ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 160, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 90, 255)),
		})
	end
	return ColorSequence.new(color:Lerp(WHITE, 0.45), color)
end

local function destroyAura(a: Aura?)
	if not a then
		return
	end
	for _, inst in a.Instances do
		inst:Destroy()
	end
	table.clear(a.Instances)
end

local function addRing(a: Aura, radius: number, width: number, alpha: number, spin: number, angle: number?, phase: number?, pulse: boolean?)
	local r = Instance.new("CylinderHandleAdornment")
	r.Name = "TitleAuraRing"
	r.Adornee = a.Anchor
	r.Radius = radius
	r.InnerRadius = math.max(0, radius - width)
	r.Height = 0.06
	r.Angle = angle or 360
	r.Color3 = a.Color
	r.Transparency = alpha
	r.AlwaysOnTop = false
	r.ZIndex = 0
	-- each ring a hair higher than the previous one so overlapping rings do not flicker
	local ry = a.FootY + #a.Rings * 0.012
	r.CFrame = CFrame.new(0, ry, 0) * FLAT
	r.Parent = holder
	table.insert(a.Instances, r)
	table.insert(a.Rings, { Inst = r, Y = ry, Spin = spin, Phase = phase or 0, Alpha = alpha, Pulse = pulse == true })
	return r
end

local function addAttachment(a: Aura, name: string, offset: Vector3): Attachment
	local att = Instance.new("Attachment")
	att.Name = name
	att.Position = offset
	att.Parent = a.Anchor
	table.insert(a.Instances, att)
	return att
end

local function addEmitter(a: Aura, att: Attachment, rate: number, detail: boolean, props: { [string]: any }): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "TitleAuraFx"
	pe.Texture = SPARKLE
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Rate = rate
	for k, v in props do
		(pe :: any)[k] = v
	end
	pe.Parent = att
	table.insert(a.Emitters, { Pe = pe, Rate = rate, Detail = detail })
	return pe
end

local function buildAura(p: Player, burstOnBuild: boolean?)
	destroyAura(auras[p])
	auras[p] = nil
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (char and root and root:IsA("BasePart")) then
		return
	end
	local idx = titleIndex(p)
	local d = tierDesign(idx)
	local skin = BattlePass.Cosmetics[p:GetAttribute("AuraSkin") or ""] -- Battle Pass aura color
	local color = if skin then skin.Colors[1] else TITLES[idx].Color
	local level = levelOf(p)
	-- S scales every radius of the design so the outer ring hits auraRadius(level)
	local rebirths = rebirthsOf(p)
	local inner = designRadius(d)
	local goldRings = math.min(rebirths, MAX_REBIRTH_RINGS)
	local gap = inner * 0.09
	local S = math.max(1, auraRadius(level, charHeight(char), rebirths) / (inner + gap * goldRings))
	local thick = Config.RebirthBonus(rebirths).AuraSize
	local sq = math.sqrt(S)
	local rateMul = math.min(S, 2.5)
	local anchor = Instance.new("Part")
	anchor.Name = "TitleAuraAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	local drop = footOffset(char, root)
	anchor.CFrame = CFrame.new(root.Position - Vector3.new(0, drop, 0))
	anchor.Parent = holder
	local a: Aura = {
		Player = p,
		Root = root,
		Anchor = anchor,
		Drop = drop,
		Ray = RaycastParams.new(),
		Idx = idx,
		Level = level,
		Rebirths = rebirths,
		Skin = p:GetAttribute("AuraSkin"),
		Design = d,
		Color = color,
		Rings = {},
		Emitters = {},
		Beams = {},
		Orbiters = {},
		PillarAtts = {},
		Light = nil,
		Instances = {},
		FootY = GROUND_LIFT,
		Mode = -1, -- forces the first setMode to apply
	}
	table.insert(a.Instances, anchor)
	a.Ray.FilterType = Enum.RaycastFilterType.Exclude
	a.Ray.RespectCanCollide = true
	a.Ray.IgnoreWater = false
	local y = a.FootY
	local cs = seq(color, d.Rainbow and not skin)

	-- ground: glow pool + main ring + extra rings + arcs
	if d.Disc then
		local dr = (d.Ring[1] + 0.2) * S
		local disc = addRing(a, dr, dr, d.Disc, 0)
		disc.Height = 0.03
	end
	-- big rings spin slower so their edge does not whip around
	addRing(a, d.Ring[1] * S, d.Ring[2] * S * thick, d.Ring[3], 0, nil, nil, (d.Pulse or 0) > 0)
	for _, r2 in d.Rings2 or {} do
		addRing(a, r2[1] * S, r2[2] * S * thick, r2[3], r2[4] / sq)
	end
	if d.Arcs then
		for i = 1, d.Arcs.Count do
			addRing(a, d.Arcs.Radius * S, 0.18 * S * thick, 0.25, d.Arcs.Speed / sq, d.Arcs.Angle, (i - 1) / d.Arcs.Count * TAU)
		end
	end

	-- one gold ring per rebirth, broken into two spinning halves
	for i = 1, goldRings do
		for half = 0, 1 do
			local r = addRing(a, (inner + gap * i) * S, 0.05 * inner * S, 0.2, (if i % 2 == 0 then -0.5 else 0.5) / sq, 150, half * math.pi)
			r.Color3 = REBIRTH_COLOR
			a.Rings[#a.Rings].Fixed = true
		end
	end

	-- particles at the feet
	local feet = addAttachment(a, "TitleAuraFeet", Vector3.new(0, y + 0.1, 0))
	if d.Sparks then
		addEmitter(a, feet, d.Sparks * rateMul, false, {
			Color = cs,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35 * sq), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.1, 1),
			Lifetime = NumberRange.new(0.8, 1.4),
			Speed = NumberRange.new(4 * S, 6 * S),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 6,
			Acceleration = Vector3.new(0, 2.5, 0),
			EmissionDirection = Enum.NormalId.Top,
		})
	end
	if d.Rise then
		addEmitter(a, feet, d.Rise * rateMul, true, {
			Color = cs,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25 * sq), NumberSequenceKeypoint.new(0.5, 0.4 * sq), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.2, 1),
			Lifetime = NumberRange.new(1.2, 2),
			Speed = NumberRange.new(5 * S, 7 * S),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 5,
			Acceleration = Vector3.new(0, 4, 0),
			EmissionDirection = Enum.NormalId.Top,
			LockedToPart = true,
		})
	end
	if d.Fire then
		addEmitter(a, feet, d.Fire * rateMul, true, {
			Texture = FIRE,
			Color = cs,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2 * sq), NumberSequenceKeypoint.new(1, 0.2 * sq) }),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.5), NumberSequenceKeypoint.new(1, 1) }),
			Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(7 * S, 9 * S),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 8,
			Acceleration = Vector3.new(0, 7, 0),
			EmissionDirection = Enum.NormalId.Top,
			RotSpeed = NumberRange.new(-90, 90),
			Rotation = NumberRange.new(0, 360),
		})
	end

	-- big auras: sparkles rising from points along the main ring so the whole area lives
	local ringPoints = if d.Sparks then math.clamp(math.floor((S - 1) * 1.5), 0, 10) else 0
	for i = 1, ringPoints do
		local ang = (i - 1) / ringPoints * TAU
		local rr = d.Ring[1] * S
		local att = addAttachment(a, "TitleAuraRingFx", Vector3.new(math.cos(ang) * rr, y + 0.1, math.sin(ang) * rr))
		addEmitter(a, att, math.max(2, (d.Sparks :: number) * 0.5), true, {
			Color = cs,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * sq), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.1, 1),
			Lifetime = NumberRange.new(1, 1.6),
			Speed = NumberRange.new(2, 4),
			SpreadAngle = Vector2.new(25, 25),
			Acceleration = Vector3.new(0, 2, 0),
			EmissionDirection = Enum.NormalId.Top,
		})
	end

	-- orbiting comets (leave sparkle trails)
	if d.Orbit then
		for i = 1, d.Orbit.Count do
			local att = addAttachment(a, "TitleAuraOrbit", Vector3.new(d.Orbit.Radius * S, y + 0.4, 0))
			addEmitter(a, att, 30, true, {
				Color = cs,
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45 * sq), NumberSequenceKeypoint.new(1, 0) }),
				Transparency = NumberSequence.new(0, 1),
				Lifetime = NumberRange.new(0.35, 0.5),
				Speed = NumberRange.new(0, 0.5),
			})
			table.insert(a.Orbiters, { Att = att, Radius = d.Orbit.Radius * S, Speed = d.Orbit.Speed / sq, Phase = (i - 1) / d.Orbit.Count * TAU, Y = y + 0.4 + (i % 2) * 0.5 })
		end
	end

	-- light pillars rising from the ring
	if d.Pillars then
		for i = 1, d.Pillars.Count do
			local phase = (i - 1) / d.Pillars.Count * TAU
			local r = (d.Ring[1] - 0.1) * S
			local a0 = addAttachment(a, "TitleAuraPillar0", Vector3.new(math.cos(phase) * r, y, math.sin(phase) * r))
			local a1 = addAttachment(a, "TitleAuraPillar1", Vector3.new(math.cos(phase) * r, y + d.Pillars.Height * sq, math.sin(phase) * r))
			local b = Instance.new("Beam")
			b.Name = "TitleAuraBeam"
			b.Attachment0 = a0
			b.Attachment1 = a1
			b.FaceCamera = true
			b.Width0 = d.Pillars.Width * sq
			b.Width1 = 0.02
			b.LightEmission = 1
			b.LightInfluence = 0
			b.Color = cs
			b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
			b.Texture = SPARKLE
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = 2
			b.TextureSpeed = 1.5
			b.Segments = 2
			b.Parent = a0
			table.insert(a.Beams, b)
			table.insert(a.PillarAtts, { A0 = a0, A1 = a1, Radius = r, Phase = phase })
		end
	end

	-- light
	if d.Light then
		local l = Instance.new("PointLight")
		l.Name = "TitleAuraLight"
		l.Color = color
		l.Range = math.min(60, d.Light[1] * S ^ 0.7)
		l.Brightness = d.Light[2]
		l.Shadows = false
		l.Enabled = false
		l.Parent = feet
		a.Light = l
	end

	auras[p] = a

	-- title-up burst + shockwave (only when it is on screen-ish)
	if burstOnBuild and qualityLevel() > 0 then
		local burst = addAttachment(a, "TitleAuraBurst", Vector3.new(0, y + 1, 0))
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = SPARKLE
		pe.Color = cs
		pe.LightEmission = 1
		pe.Size = NumberSequence.new(0.7, 0)
		pe.Speed = NumberRange.new(14 * sq, 24 * sq)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Drag = 3
		pe.Rate = 0
		pe.Parent = burst
		pe:Emit(if qualityLevel() >= 2 then 50 + idx * 8 else 25)
		local wave = Instance.new("CylinderHandleAdornment")
		wave.Adornee = anchor
		wave.Radius = 0.5
		wave.InnerRadius = 0.2
		wave.Height = 0.06
		wave.Color3 = color:Lerp(WHITE, 0.3)
		wave.Transparency = 0.1
		wave.CFrame = CFrame.new(0, y + 0.05, 0) * FLAT
		wave.Parent = holder
		local info = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(wave, info, { Radius = 9 * S, InnerRadius = 8.4 * S, Transparency = 1 }):Play()
		task.delay(2, function()
			burst:Destroy()
			wave:Destroy()
		end)
	end
end

----------------------------------------------------------------------
-- Visibility / detail modes
----------------------------------------------------------------------
local function setMode(a: Aura, mode: number)
	if a.Mode == mode then
		return
	end
	a.Mode = mode
	for _, r in a.Rings do
		r.Inst.Visible = mode > 0
	end
	for _, e in a.Emitters do
		e.Pe.Enabled = mode == 2 or (mode == 1 and not e.Detail)
		e.Pe.Rate = if mode == 2 then e.Rate else math.max(1, e.Rate * 0.35)
	end
	for _, b in a.Beams do
		b.Enabled = mode == 2
	end
	if mode < 2 and a.Light then
		a.Light.Enabled = false
	end
end

local function refreshModes()
	local q = qualityLevel()
	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	-- ground raycasts ignore every character, our own anchors and the vehicle each player sits in
	local ignore: { Instance } = { holder }
	for _, pl in Players:GetPlayers() do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	local list = {}
	for p, a in auras do
		if not a.Root.Parent or p.Parent ~= Players then
			continue
		end
		local filter = table.clone(ignore)
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		local seat = hum and hum.SeatPart
		if seat then
			table.insert(filter, seat:FindFirstAncestorWhichIsA("Model") or seat)
		end
		a.Ray.FilterDescendantsInstances = filter
		table.insert(list, { A = a, D = (a.Root.Position - camPos).Magnitude, Me = p == localPlayer, Away = p:GetAttribute("InRocket") ~= nil })
	end
	table.sort(list, function(x, y)
		if x.Me ~= y.Me then
			return x.Me
		end
		return x.D < y.D
	end)
	local lights = 0
	for i, e in list do
		local mode = 0
		if q == 2 then
			if i <= FULL_COUNT and e.D <= FULL_DIST then
				mode = 2
			elseif i <= LOW_COUNT_FULLQ and e.D <= LOW_DIST_FULLQ then
				mode = 1
			end
		elseif q == 1 then
			if i <= LOW_COUNT_LOWQ and e.D <= LOW_DIST_LOWQ then
				mode = 1
			end
		end
		if e.Away or (e.A.Root.Parent and e.A.Root.Parent:GetAttribute("Disguise")) then
			mode = 0 -- up in the rocket; and a glowing trash can fools nobody
		end
		setMode(e.A, mode)
		if e.A.Light then
			local on = mode == 2 and lights < MAX_LIGHTS
			if on then
				lights += 1
			end
			e.A.Light.Enabled = on
		end
	end
end

----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------
local frames, fpsClock, modeClock, colorClock = 0, os.clock(), 0, 0

local function placeOnGround(a: Aura)
	local pos = a.Root.Position
	local hit = Workspace:Raycast(pos, Vector3.new(0, -(a.Drop + RAY_EXTRA), 0), a.Ray)
	local y = if hit then hit.Position.Y else pos.Y - a.Drop
	-- position only, identity rotation: never tilts with the character or a vehicle
	a.Anchor.CFrame = CFrame.new(pos.X, y, pos.Z)
end

RunService.RenderStepped:Connect(function(dt)
	frames += 1
	local now = os.clock()
	if now - fpsClock >= 2 then
		local fps = frames / (now - fpsClock)
		frames, fpsClock = 0, now
		local wasLow = fpsLow
		fpsLow = if fpsLow then fps < 40 else fps < 30
		if wasLow ~= fpsLow then
			modeClock = 0
		end
	end
	modeClock -= dt
	if modeClock <= 0 then
		modeClock = 0.5
		refreshModes()
	end
	colorClock += dt
	local recolor = colorClock >= 0.1
	if recolor then
		colorClock = 0
	end
	local rainbow = Color3.fromHSV((now * 0.15) % 1, 0.75, 1)

	for _, a in auras do
		if a.Mode == 0 then
			continue
		end
		if a.Root.Parent then
			placeOnGround(a)
		end
		local d = a.Design
		local pulse = d.Pulse or 0
		local wave = math.sin(now * 3) * 0.5 + 0.5
		for _, r in a.Rings do
			if r.Spin ~= 0 then
				r.Inst.CFrame = CFrame.new(0, r.Y, 0) * CFrame.Angles(0, r.Phase + now * r.Spin, 0) * FLAT
			end
			if r.Pulse and pulse > 0 then
				r.Inst.Transparency = math.clamp(r.Alpha + pulse * wave, 0, 1)
			end
			if d.Rainbow and not a.Skin and recolor and not r.Fixed then
				r.Inst.Color3 = rainbow
			end
		end
		if a.Mode == 2 then
			for _, o in a.Orbiters do
				local ang = o.Phase + now * o.Speed
				o.Att.Position = Vector3.new(math.cos(ang) * o.Radius, o.Y + math.sin(now * 2 + o.Phase) * 0.4, math.sin(ang) * o.Radius)
			end
			for _, pa in a.PillarAtts do
				local ang = pa.Phase + now * 0.6
				local x, z = math.cos(ang) * pa.Radius, math.sin(ang) * pa.Radius
				pa.A0.Position = Vector3.new(x, pa.A0.Position.Y, z)
				pa.A1.Position = Vector3.new(x, pa.A1.Position.Y, z)
			end
			if a.Light and a.Light.Enabled and pulse > 0 then
				a.Light.Brightness = d.Light[2] * (0.75 + 0.5 * wave)
				if d.Rainbow and not a.Skin and recolor then
					a.Light.Color = rainbow
				end
			end
		end
	end
end)

----------------------------------------------------------------------
-- Player wiring
----------------------------------------------------------------------
local function watchCharacter(p: Player, char: Model)
	char:GetAttributeChangedSignal("Disguise"):Connect(function()
		modeClock = 0
	end)
	task.spawn(function()
		local root = char:WaitForChild("HumanoidRootPart", 15)
		char:WaitForChild("Humanoid", 5)
		if root and p.Character == char then
			buildAura(p, false)
			modeClock = 0
		end
	end)
end

local function watchPlayer(p: Player)
	local function onTitle()
		local a = auras[p]
		local idx = titleIndex(p)
		if a and a.Idx == idx and a.Level == levelOf(p) and a.Rebirths == rebirthsOf(p) and a.Skin == p:GetAttribute("AuraSkin") then
			return
		end
		local up = a ~= nil and idx > a.Idx
		buildAura(p, up)
		modeClock = 0
	end
	p:GetAttributeChangedSignal("Title"):Connect(onTitle)
	p:GetAttributeChangedSignal("Level"):Connect(onTitle)
	p:GetAttributeChangedSignal("Rebirths"):Connect(onTitle)
	p:GetAttributeChangedSignal("AuraSkin"):Connect(onTitle)
	p.CharacterAdded:Connect(function(char)
		watchCharacter(p, char)
	end)
	p.CharacterRemoving:Connect(function()
		destroyAura(auras[p])
		auras[p] = nil
	end)
	if p.Character then
		watchCharacter(p, p.Character)
	end
end

Players.PlayerRemoving:Connect(function(p)
	destroyAura(auras[p])
	auras[p] = nil
end)
localPlayer:GetAttributeChangedSignal("FxQuality"):Connect(function()
	modeClock = 0
end)

for _, p in Players:GetPlayers() do
	watchPlayer(p)
end
Players.PlayerAdded:Connect(watchPlayer)
