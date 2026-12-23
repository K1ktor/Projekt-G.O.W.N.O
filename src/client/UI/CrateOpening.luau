-- CrateOpening: interactive "hammer" crate scene (Ochne Pixel)
--
-- Opening a crate cuts to a separate local 3D scene (an enclosed studio pre-built far away from the map at
-- Init, so nothing in the world - players, buildings - can cover the crate and nothing lags when it opens):
--   1. the crate drops from the sky onto a pedestal,
--   2. the player taps / clicks it Config.CrateUpgrade.Hits (4) times (any tap on the screen counts, tablet-friendly); each tap swings a
--      hammer into the crate (sparks, cracks, shake),
--   3. on any hit the crate may UPGRADE to a better one (decided by the SERVER up front:
--      result.Upgrades = { {Hit, CrateId} }, result.CrateId = final crate; the client only animates),
--   4. after the 3rd hit the crate bursts open and the influencer jumps out.
--      Below Config.CrateUpgrade.CutsceneFromOrder (Legendary): quick reveal.
--      Legendary and up: suspense cutscene (dim lights, rising hum + drumroll, words slam in and fall out
--      SUPER! -> MEGA! -> ..., then the rarity is spelled letter by letter (each letter waves), "!",
--      real "1 in N" odds, the letters blow apart, the influencer jumps out as a black silhouette, its name
--      pops in piece by piece, then the silhouette transforms into the real model).
--   Faster tapping = faster hammer swings (up to 2.8x); every hit throws sparks + a light pop.
-- The camera always frames the whole influencer between the top title and the result card (any aspect).
-- Softlock-proof: restoreAndCleanup() always restores camera/HUD/controls and fires CrateCutsceneDone.
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CrateModels = require(Shared:WaitForChild("CrateModels"))
local SoundsLib = require(Shared:WaitForChild("Sounds"))
local GachaScene = require(script.Parent.GachaScene)
local SceneLight = require(script.Parent.SceneLight)
local Theme = require(script.Parent.Theme)

local CrateOpening = {}

local player = Players.LocalPlayer
local ctx: any

type Entry = { crateId: string, result: any, reelIds: { string }?, padPos: Vector3? }
local queue: { Entry } = {}
local busy = false

----------------------------------------------------------------------
-- Tunables
----------------------------------------------------------------------
-- The scene lives far away from the map (local parts only, enclosed room).
local SCENE_POS = Vector3.new(-9000, 1600, -9000)
-- Stage space: crate at origin, camera on the -Z side looking +Z (same convention as the old walkout:
-- models face their LookVector = -Z = towards the camera). Stage +X shows on the LEFT of the screen.
local STAGE_CF = CFrame.new(SCENE_POS)
local PEDESTAL_TOP = 0.6
local CRATE_SIZE = 4.4
local HITS = math.clamp(math.floor(tonumber(Config.CrateUpgrade and Config.CrateUpgrade.Hits) or 4), 1, 8)
local IDLE_AUTO_HIT = 12 -- s without a tap -> the hammer swings by itself (AFK safety)
local FOV = 50
local CAM_SMOOTH = 7

local CAS_SINK_ACTION = "CrateScene_InputSink"
local HUD_FRAME_NAMES = { "TopBar", "Menu", "RightButtons", "ActionBar" }

local COL_GOLD = Color3.fromRGB(255, 208, 64)
local COL_DARK_CARD = Color3.fromRGB(16, 18, 28)
local COL_DARK_CARD2 = Color3.fromRGB(28, 24, 44)
local COL_WALL = Color3.fromRGB(22, 20, 38)
local COL_FLOOR = Color3.fromRGB(18, 18, 30)

-- Suspense words per rarity order (the rarity name + "1 in N" follow automatically)
local HYPE_WORDS: { [number]: { string } } = {
	[3] = { "NICE!", "SUPER!" }, -- 3 and 4 only for the jackpots of the cheapest crates
	[4] = { "SUPER!", "MEGA!" },
	[5] = { "SUPER!", "MEGA!", "RARE!" },
	[6] = { "SUPER!", "MEGA!", "ULTRA!", "RARE!" },
	[7] = { "SUPER!", "MEGA!", "ULTRA!", "INSANE!", "RARE!" },
	[8] = { "SUPER!", "MEGA!", "ULTRA!", "INSANE!", "IMPOSSIBLE!", "SECRET?!" },
}
local HYPE_COLORS = {
	Color3.fromRGB(110, 255, 120),
	Color3.fromRGB(60, 200, 255),
	Color3.fromRGB(190, 90, 255),
	Color3.fromRGB(255, 90, 200),
	Color3.fromRGB(255, 160, 40),
	Color3.fromRGB(255, 60, 80),
}

----------------------------------------------------------------------
-- Scene (built once at Init, kept in memory)
----------------------------------------------------------------------
local sceneFolder: Folder
local dynFolder: Folder
local accentParts: { BasePart } = {}
local accentLights: { Light } = {}
local roomLights: { { Light: Light, Base: number } } = {}
-- animated decor (LED wall rays, moving-head beams, marquee bulbs, twinkling stars)
local ledGradients: { UIGradient } = {}
local ledRays: Frame? = nil
local movingHeads: { { Target: Attachment, Beam: Beam, Phase: number, Side: number } } = {}
local bulbs: { BasePart } = {}
-- Scene tiers 1..5 (shabby garage -> mega show). Decor lives in group folders that are parented to the
-- room only when the current tier is inside [Min, Max]; everything is built once at Init.
type SceneGroup = { Folder: Folder, Min: number, Max: number }
local sceneGroups: { [string]: SceneGroup } = {}
local sceneRoom: Model? = nil
local shell: { [string]: BasePart } = {}
local tierLightMult = 1
local LAMPS = 0.6 -- of their old strength, the ambient light does the rest
local ROOM_LIGHT = Color3.fromRGB(200, 196, 208)
local ROOM_DARK = Color3.fromRGB(130, 124, 150) -- suspense moments: darker, but everything stays visible
local currentSceneTier = 0
local GROUP_RANGE: { [string]: { number } } = {
	gT1 = { 1, 1 }, -- garage junk
	gT2 = { 2, 2 }, -- small curtain studio
	gPed = { 2, 5 },
	gShaft = { 2, 5 },
	gHalo = { 3, 5 },
	gFloorNeon = { 3, 5 },
	gLed = { 3, 5 },
	gSpeak = { 3, 5 },
	gShow = { 4, 5 },
	gT5 = { 5, 5 }, -- gold mega show extras
}
local function G(key: string): Folder
	local g = sceneGroups[key]
	if g then
		return g.Folder
	end
	local f = Instance.new("Folder")
	f.Name = key
	f.Parent = sceneRoom
	local range = GROUP_RANGE[key] or { 1, 5 }
	sceneGroups[key] = { Folder = f, Min = range[1], Max = range[2] }
	return f
end
local stars: { BasePart } = {}

-- UI (created in Init)
local overlayRoot: Frame
local fader: Frame
local dimmer: Frame
local tapCatcher: TextButton
local titleLabel: TextLabel
local titleScale: UIScale
local hintFrame: Frame
local hintLabel: TextLabel
local hintPips: { Frame } = {}
local hintPulse: UIScale
local wordLayer: Frame
local oddsLabel: TextLabel
local resultCard: Frame
local resultStroke: UIStroke
local resultBody: Frame
local resultScale: UIScale
local continueBtn: TextButton
local againBtn: TextButton
local btnRow: Frame

function CrateOpening.IsBusy(): boolean
	return busy
end

----------------------------------------------------------------------
-- Helpers & odds math
----------------------------------------------------------------------
local function rarityOf(result: any): (any, number)
	local inf = Config.Influencers[result and result.Id or ""]
	local r = inf and Config.Rarities[inf.Rarity] or Config.Rarities.Common
	return r, r.Order or 1
end

local function rarityColor(r: any): Color3
	if r and r.Name == "Secret" then
		return Color3.fromRGB(255, 0, 255)
	end
	return (r and r.Color) or Color3.fromRGB(190, 190, 190)
end

-- luck = the multiplier the server rolled with (result.Luck); falls back to the player's current Luck
function CrateOpening.Chance(crate: any, influencerId: string, mutation: string?, luck: number?): number
	local inf = Config.Influencers[influencerId]
	if not inf or not crate or type(crate.Odds) ~= "table" then
		return 0
	end
	if type(luck) ~= "number" then
		local lp = game:GetService("Players").LocalPlayer
		luck = tonumber(lp and lp:GetAttribute("Luck")) or 1
	end
	local total, mine = 0, 0
	for rarityName, w in crate.Odds do
		local r = Config.Rarities[rarityName]
		if r then
			local weight = w * Config.LuckWeightMult(r.Order, luck)
			total += weight
			if rarityName == inf.Rarity then
				mine = weight
			end
		end
	end
	if total <= 0 or mine <= 0 then
		return 0
	end
	local pool = Config.CratePool(crate.Id, inf.Rarity)
	if not table.find(pool, inf) then
		return 0
	end
	local pickChance = 1 / #pool
	local mutTotal, mutMine = 0, 0
	for _, m in Config.Mutations do
		if crate.NoNormalMutation and m.Name == "Normal" then
			continue
		end
		local w = m.Weight * (if m.Name ~= "Normal" then (crate.MutationBoost or 1) else 1)
		mutTotal += w
		if m.Name == (mutation or "Normal") then
			mutMine = w
		end
	end
	local mutChance = if mutTotal > 0 then mutMine / mutTotal else 1
	return (mine / total) * pickChance * mutChance
end

local function commas(n: number): string
	local str = tostring(math.floor(n + 0.5))
	local out = str:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function CrateOpening.OddsText(chance: number): string
	if chance <= 0 then
		return ""
	end
	local n = 1 / chance
	if n < 1.5 then
		return "Very common drop"
	end
	return "1 in " .. commas(n)
end

local function playRevealSound(order: number, volume: number)
	Theme.PlaySound(SoundsLib.DropKey(order) or "Ping", volume)
end

local function setControlsEnabled(enabled: boolean)
	pcall(function()
		local ps = player:FindFirstChild("PlayerScripts") or player:WaitForChild("PlayerScripts", 1)
		local pm = ps and (ps:FindFirstChild("PlayerModule") or ps:WaitForChild("PlayerModule", 1))
		if pm then
			local mod = require(pm) :: any
			local controls = mod and mod.GetControls and mod:GetControls()
			if controls then
				if enabled then
					controls:Enable()
				else
					controls:Disable()
				end
			end
		end
	end)
end

local function at(x: number, y: number, z: number): CFrame
	return STAGE_CF * CFrame.new(x, y, z)
end

local function easeOutBack(t: number): number
	local c1 = 1.70158
	return 1 + (c1 + 1) * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

local function easeOutCubic(t: number): number
	return 1 - (1 - t) ^ 3
end

----------------------------------------------------------------------
-- Part builders
----------------------------------------------------------------------
local function makePart(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function burstParticles(cf: CFrame, color: Color3, count: number, speed: number)
	local holder = makePart(dynFolder, "Burst", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), cf, color, Enum.Material.Neon, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.45, 1.1)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -22, 0)
	pe.Drag = 2
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-220, 220)
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(count)
	Debris:AddItem(holder, 2)
end

local function confetti3D(cf: CFrame, count: number, colors: { Color3 })
	local holder = makePart(dynFolder, "Confetti3D", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), cf, colors[1], Enum.Material.Neon, 1)
	for _, c in colors do
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(c)
		pe.LightEmission = 0.4
		pe.Size = NumberSequence.new(0.26)
		pe.Squash = NumberSequence.new(0.6)
		pe.Lifetime = NumberRange.new(1.4, 2.4)
		pe.Speed = NumberRange.new(16, 30)
		pe.SpreadAngle = Vector2.new(45, 45)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Acceleration = Vector3.new(0, -24, 0)
		pe.Drag = 1.5
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-400, 400)
		pe.Rate = 0
		pe.Parent = holder
		pe:Emit(math.max(4, math.floor(count / #colors)))
	end
	Debris:AddItem(holder, 3)
end

local function shockwave(cf: CFrame, color: Color3, radius: number, dur: number)
	local ring = makePart(dynFolder, "Shockwave", Enum.PartType.Cylinder, Vector3.new(0.18, 1.2, 1.2), cf * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.15)
	TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.18, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, dur + 0.1)
end

local function flashBall(cf: CFrame, color: Color3, size: number, dur: number)
	local ball = makePart(dynFolder, "FlashBall", Enum.PartType.Ball, Vector3.new(1.2, 1.2, 1.2), cf, color, Enum.Material.Neon, 0.1)
	TweenService:Create(ball, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(size, size, size),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ball, dur + 0.1)
end

----------------------------------------------------------------------
-- Per-rarity reveal effects
----------------------------------------------------------------------
local function lightningBolt(from: Vector3, to: Vector3, color: Color3)
	local segs = 7
	local prev = from
	local dir = to - from
	for i = 1, segs do
		local pt = if i == segs then to else from + dir * (i / segs) + Vector3.new((math.random() - 0.5) * 2.6, 0, (math.random() - 0.5) * 2.6)
		local len = (pt - prev).Magnitude
		if len > 0.05 then
			local part = makePart(dynFolder, "Bolt", Enum.PartType.Block, Vector3.new(0.24, 0.24, len), CFrame.lookAt((prev + pt) / 2, pt), color, Enum.Material.Neon, 0)
			TweenService:Create(part, TweenInfo.new(0.35), { Transparency = 1 }):Play()
			Debris:AddItem(part, 0.4)
		end
		prev = pt
	end
end

local function lightPillar(pos: Vector3, color: Color3, height: number, width: number, dur: number)
	local pl = makePart(dynFolder, "Pillar", Enum.PartType.Cylinder, Vector3.new(height, 0.3, 0.3), CFrame.new(pos + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.25)
	TweenService:Create(pl, TweenInfo.new(dur * 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(height, width, width) }):Play()
	TweenService:Create(pl, TweenInfo.new(dur * 0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, dur * 0.25), { Transparency = 1 }):Play()
	Debris:AddItem(pl, dur + 0.1)
end

-- spinning rays behind a point (Godly)
local function sunburst(center: CFrame, color: Color3, n: number, length: number, dur: number)
	local rays: { BasePart } = {}
	for i = 1, n do
		rays[i] = makePart(dynFolder, "Ray", Enum.PartType.Block, Vector3.new(0.5, length, 0.05), center, color, Enum.Material.Neon, 0.35)
	end
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		local alpha = math.clamp(t / dur, 0, 1)
		for i, r in rays do
			if r.Parent then
				local a = (i / n) * math.pi * 2 + t * 0.9
				r.CFrame = center * CFrame.Angles(0, 0, a) * CFrame.new(0, length / 2 + 1.5, 0)
				r.Transparency = 0.35 + 0.65 * alpha * alpha
			end
		end
		if alpha >= 1 then
			conn:Disconnect()
			for _, r in rays do
				r:Destroy()
			end
		end
	end)
end

-- ring of fireballs on the floor (Mythic)
local function ringOfFire(center: CFrame, radius: number)
	local cols = { Color3.fromRGB(255, 70, 40), Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 220, 90) }
	for i = 1, 12 do
		local a = i / 12 * math.pi * 2
		local cf = center * CFrame.new(math.cos(a) * radius, 0.5, math.sin(a) * radius)
		flashBall(cf, cols[(i % 3) + 1], 3.2, 0.7)
		burstParticles(cf, cols[((i + 1) % 3) + 1], 10, 12)
	end
end

-- everything gets sucked into a black dot (Secret)
local function implosion(cf: CFrame, color: Color3, size: number, dur: number)
	local ball = makePart(dynFolder, "Void", Enum.PartType.Ball, Vector3.new(size, size, size), cf, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, 0.7)
	TweenService:Create(ball, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.3, 0.3, 0.3), Transparency = 0 }):Play()
	local ring = makePart(dynFolder, "VoidRing", Enum.PartType.Cylinder, Vector3.new(0.18, size * 1.4, size * 1.4), cf * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.Neon, 0.15)
	TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.18, 0.4, 0.4) }):Play()
	Debris:AddItem(ball, dur + 0.05)
	Debris:AddItem(ring, dur + 0.05)
end

-- the lowest rarity a crate can drop (bait for the fake drop)
local function lowestRarity(crate: any): any
	if not crate or type(crate.Odds) ~= "table" then
		return nil
	end
	local best = nil
	for name, w in crate.Odds do
		local r = Config.Rarities[name]
		if r and type(w) == "number" and w > 0 then
			local okPool, pool = pcall(Config.CratePool, crate.Id, name)
			if okPool and type(pool) == "table" and #pool > 0 and (not best or (r.Order or 1) < (best.Order or 1)) then
				best = r
			end
		end
	end
	return best
end

-- Hard cut of the soundtrack for the fake drop: an equalizer on the Music group (own instance, so it never
-- fights the volume / mute / duck state of Music.client or the server-moment cut).
local fakeCutEq: EqualizerSoundEffect? = nil
local function setFakeMusicCut(on: boolean)
	if not fakeCutEq then
		local group = game:GetService("SoundService"):FindFirstChild("Music")
		if not group then
			return
		end
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "CrateFakeDropCut"
		eq.LowGain = -80
		eq.MidGain = -80
		eq.HighGain = -80
		eq.Enabled = false
		eq.Parent = group
		fakeCutEq = eq
	end
	(fakeCutEq :: EqualizerSoundEffect).Enabled = on
end

-- fake drop: roughly every 5th big drop (client-side, purely visual)
local bigDropCount = 0
local nextFakeAt = math.random(4, 6)

local function setModelTransparency(model: Instance, alpha: number)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local base = d:GetAttribute("BaseT")
			if base == nil then
				base = d.Transparency
				d:SetAttribute("BaseT", base)
			end
			d.Transparency = base + (1 - base) * alpha
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = alpha
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = alpha < 0.5
		end
	end
end

----------------------------------------------------------------------
-- The studio room (enclosed, so the outside world never shows)
----------------------------------------------------------------------
local function accentPart(p: BasePart): BasePart
	table.insert(accentParts, p)
	return p
end

local function roomLight(l: Light): Light
	table.insert(roomLights, { Light = l, Base = l.Brightness })
	return l
end


-- Crate -> scene tier (1 = shabby garage ... 5 = gold mega show). Upgrades raise the scene with the crate.
local SCENE_TIER: { [string]: number } = {
	cardboard = 1,
	basic = 1,
	silver = 2,
	gold = 2,
	neon = 3,
	brainrot = 3,
	bedrock = 3,
	diamond = 3,
	galaxy = 4,
	influencer = 4,
	void = 4,
	celebrity = 4,
	squad = 4,
	vip = 4,
	algorithm = 5,
	golden_button = 5,
	ultra_squad = 5,
	viral = 5,
	turbo = 5,
	turbo_op = 5,
}
local function sceneTierFor(crateId: string): number
	local t = SCENE_TIER[crateId]
	if t then
		return t
	end
	local c = Config.Crates[crateId]
	if not c then
		return 3
	end
	if c.RobuxProduct then
		return 5
	end
	local price = tonumber(c.Price) or 0
	if price <= 500 then
		return 1
	elseif price <= 20_000 then
		return 2
	elseif price <= 1_000_000 then
		return 3
	elseif price <= 60_000_000 then
		return 4
	end
	return 5
end

-- tier-specific animated bits
local t1Lights: { { Light: PointLight, Base: number, Seed: number } } = {}
local t1Flicker: { BasePart } = {}
local t5Lasers: { { Target: Attachment, Seed: number } } = {}
local t5Fireworks: { ParticleEmitter } = {}
local lastFirework = 0

local function trySetMaterial(p: BasePart, matName: string, fallback: Enum.Material)
	local ok = pcall(function()
		p.Material = (Enum.Material :: any)[matName]
	end)
	if not ok then
		p.Material = fallback
	end
end

-- Tier 1: a dusty garage. Pallet instead of a stage, cardboard piles, one bare flickering bulb.
local function buildTier1(room: Model)
	local f = G("gT1")
	local wood = Color3.fromRGB(150, 110, 70)
	for i = -1, 1 do
		makePart(f, "PalletSlat", Enum.PartType.Block, Vector3.new(9, 0.18, 1.7), at(0, PEDESTAL_TOP - 0.09, i * 2.6), wood, Enum.Material.WoodPlanks)
		makePart(f, "PalletBlock", Enum.PartType.Block, Vector3.new(1.2, PEDESTAL_TOP - 0.18, 1.2), at(i * 3.6, (PEDESTAL_TOP - 0.18) / 2, 0), wood:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Wood)
	end
	makePart(f, "PalletRunner", Enum.PartType.Block, Vector3.new(9, 0.18, 1), at(0, PEDESTAL_TOP - 0.27, -3.6), wood, Enum.Material.WoodPlanks)
	-- cardboard piles
	local cb = Color3.fromRGB(176, 136, 86)
	local rnd = Random.new(7)
	for _, sx in { -1, 1 } do
		local y = 0
		for k = 1, 5 do
			local sz = 2 + rnd:NextNumber() * 2
			local x = sx * (9 + rnd:NextNumber() * 7)
			local z = 6 + rnd:NextNumber() * 12
			if k == 3 then
				y = 0
			end
			local box = makePart(f, "Box", Enum.PartType.Block, Vector3.new(sz, sz * 0.8, sz), at(x, y + sz * 0.4, z) * CFrame.Angles(0, math.rad(rnd:NextInteger(-30, 30)), 0), cb, Enum.Material.SmoothPlastic)
			trySetMaterial(box, "Cardboard", Enum.Material.SmoothPlastic)
			makePart(f, "Tape", Enum.PartType.Block, Vector3.new(sz * 0.25, 0.05, sz + 0.02), box.CFrame * CFrame.new(0, sz * 0.4 + 0.02, 0), Color3.fromRGB(205, 180, 120), Enum.Material.SmoothPlastic)
			y += sz * 0.8
		end
	end
	-- old tyres
	for k = 0, 2 do
		makePart(f, "Tyre", Enum.PartType.Cylinder, Vector3.new(1.1, 3.4, 3.4), at(-17, 0.55 + k * 1.1, 4) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(28, 28, 30), Enum.Material.Rubber)
	end
	-- oil puddle
	makePart(f, "Puddle", Enum.PartType.Cylinder, Vector3.new(0.04, 7, 5), at(7, 0.02, -5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(14, 14, 18), Enum.Material.Glass, 0.2)
	-- bare bulb on a cable
	makePart(f, "Cable", Enum.PartType.Block, Vector3.new(0.08, 30, 0.08), at(0, 31, -1), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic)
	local bulb = makePart(f, "BareBulb", Enum.PartType.Ball, Vector3.new(0.9, 1.1, 0.9), at(0, 15.6, -1), Color3.fromRGB(255, 220, 150), Enum.Material.Neon)
	local bl = Instance.new("PointLight")
	bl.Color = Color3.fromRGB(255, 200, 130)
	bl.Range = 34
	bl.Brightness = 2.6
	bl.Shadows = true
	bl.Parent = bulb
	table.insert(t1Lights, { Light = bl, Base = bl.Brightness, Seed = 1 })
	table.insert(t1Flicker, bulb)
	-- broken fluorescent tube
	local tube = makePart(f, "Tube", Enum.PartType.Block, Vector3.new(8, 0.35, 0.35), at(-12, 30, 10), Color3.fromRGB(220, 255, 240), Enum.Material.Neon)
	local tl = Instance.new("PointLight")
	tl.Color = Color3.fromRGB(200, 255, 230)
	tl.Range = 24
	tl.Brightness = 1.2
	tl.Parent = tube
	table.insert(t1Lights, { Light = tl, Base = tl.Brightness, Seed = 9 })
	table.insert(t1Flicker, tube)
	-- faded painted sign on the back wall
	local sign = makePart(f, "Sign", Enum.PartType.Block, Vector3.new(22, 5, 0.05), at(0, 22, 23.45), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, 1)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.PixelsPerStud = 20
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = sign
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = "CRATES 4 CHEAP"
	lbl.Font = Enum.Font.Arcade
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(170, 60, 50)
	lbl.TextTransparency = 0.35
	lbl.Rotation = -3
	lbl.Parent = sg
end

-- Tier 2: small studio: red curtain, ring light, fairy lights, rug.
local function buildTier2(room: Model)
	local f = G("gT2")
	local red = Color3.fromRGB(150, 20, 40)
	for i = -10, 10 do
		local fold = makePart(f, "Curtain", Enum.PartType.Cylinder, Vector3.new(34, 2.6, 2.6), at(i * 2.1, 17, 22 - (i % 2) * 0.7) * CFrame.Angles(0, 0, math.rad(90)), if i % 2 == 0 then red else red:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Fabric)
		local _ = fold
	end
	accentPart(makePart(f, "Valance", Enum.PartType.Block, Vector3.new(46, 1.6, 1), at(0, 33.5, 20.8), COL_GOLD, Enum.Material.Metal))
	makePart(f, "Rug", Enum.PartType.Cylinder, Vector3.new(0.06, 15, 15), at(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 25, 40), Enum.Material.Fabric)
	-- ring light on a stand
	for _, sx in { -1, 1 } do
		local x = sx * 9.5
		makePart(f, "Stand", Enum.PartType.Block, Vector3.new(0.25, 8, 0.25), at(x, 4, 4), Color3.fromRGB(30, 30, 36), Enum.Material.Metal)
		local ringCF = CFrame.lookAt(at(x, 8.5, 4).Position, at(0, 3, -6).Position) * CFrame.Angles(0, math.rad(90), 0)
		makePart(f, "RingLight", Enum.PartType.Cylinder, Vector3.new(0.2, 3.4, 3.4), ringCF, Color3.new(1, 1, 1), Enum.Material.Neon)
		local inner = makePart(f, "RingInner", Enum.PartType.Cylinder, Vector3.new(0.25, 2.6, 2.6), ringCF, Color3.fromRGB(25, 25, 30), Enum.Material.SmoothPlastic)
		local rl = Instance.new("SpotLight")
		rl.Face = Enum.NormalId.Right
		rl.Range = 22
		rl.Brightness = 1.5
		rl.Angle = 70
		rl.Parent = inner
	end
	-- fairy lights
	for i = 0, 22 do
		local u = i / 22
		local x = -22 + u * 44
		local y = 28 - math.sin(u * math.pi) * 4
		local b = makePart(f, "Fairy", Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45), at(x, y, 20.5), if i % 3 == 0 then COL_GOLD elseif i % 3 == 1 then Color3.fromRGB(255, 120, 160) else Color3.fromRGB(140, 220, 255), Enum.Material.Neon)
		table.insert(stars, b)
		b:SetAttribute("Phase", i * 0.7)
	end
end

-- Tier 5: gold mega show: crown, gold steps, sparkler fountains, laser fan, fireworks.
local function buildTier5(room: Model)
	local f = G("gT5")
	local gold = Color3.fromRGB(255, 200, 60)
	makePart(f, "GoldStep", Enum.PartType.Cylinder, Vector3.new(0.3, 14, 14), at(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Foil)
	makePart(f, "GoldTrim", Enum.PartType.Cylinder, Vector3.new(0.08, 22, 22), at(0, 0.04, 0) * CFrame.Angles(0, 0, math.rad(90)), gold, Enum.Material.Neon, 0.3)
	-- crown above the halo
	makePart(f, "CrownBand", Enum.PartType.Block, Vector3.new(12, 2, 0.6), at(0, 26, 22.6), gold, Enum.Material.Neon)
	for i = -2, 2 do
		local spike = makePart(f, "CrownSpike", Enum.PartType.Block, Vector3.new(1.6, 4 - math.abs(i) * 0.5, 0.6), at(i * 2.6, 28.6 - math.abs(i) * 0.25, 22.6) * CFrame.Angles(0, 0, math.rad(45)), gold, Enum.Material.Neon)
		local _ = spike
		makePart(f, "CrownGem", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), at(i * 2.6, 26, 22.2), if i == 0 then Color3.fromRGB(255, 40, 80) else Color3.fromRGB(60, 200, 255), Enum.Material.Neon)
	end
	-- sparkler fountains
	for _, sx in { -1, 1 } do
		local base = makePart(f, "Fountain", Enum.PartType.Cylinder, Vector3.new(1, 1.4, 1.4), at(sx * 7.5, 0.5, -1.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(30, 30, 36), Enum.Material.Metal)
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0.5, 0, 0) -- top of the rotated cylinder
		att.Parent = base
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(255, 190, 60))
		pe.LightEmission = 1
		pe.Orientation = Enum.ParticleOrientation.VelocityParallel
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0.02) })
		pe.Squash = NumberSequence.new(1.6)
		pe.Lifetime = NumberRange.new(0.6, 1.1)
		pe.Rate = 70
		pe.Speed = NumberRange.new(12, 20)
		pe.SpreadAngle = Vector2.new(12, 12)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Acceleration = Vector3.new(0, -26, 0)
		pe.Parent = att
	end
	-- laser fan from behind the halo
	local origin = makePart(f, "LaserOrigin", Enum.PartType.Ball, Vector3.new(0.8, 0.8, 0.8), at(0, 9, 22.4), Color3.fromRGB(255, 60, 80), Enum.Material.Neon)
	local floor = shell.Floor
	local cols = { Color3.fromRGB(255, 40, 60), Color3.fromRGB(60, 255, 120), Color3.fromRGB(60, 200, 255), Color3.fromRGB(255, 220, 60) }
	for i = 1, 8 do
		local a0 = Instance.new("Attachment")
		a0.Parent = origin
		local target = Instance.new("Attachment")
		target.Parent = floor or origin
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = target
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = 0.12
		beam.Width1 = 0.35
		beam.Segments = 1
		beam.Color = ColorSequence.new(cols[(i - 1) % #cols + 1])
		beam.Transparency = NumberSequence.new(0.25)
		beam.Parent = origin
		table.insert(t5Lasers, { Target = target, Seed = i * 0.8 })
	end
	-- fireworks under the ceiling
	for _, sx in { -1, 1 } do
		local fw = makePart(f, "Firework", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at(sx * 16, 32, 12), Color3.new(1, 1, 1), Enum.Material.Neon, 1)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(if sx < 0 then Color3.fromRGB(255, 90, 200) else Color3.fromRGB(80, 220, 255), Color3.new(1, 1, 1))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Speed = NumberRange.new(10, 16)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Acceleration = Vector3.new(0, -8, 0)
		pe.Drag = 2
		pe.Rate = 0
		pe.Parent = fw
		table.insert(t5Fireworks, pe)
	end
end

-- Bright enough to be seen in plain ambient light.
local SHELL_LOOK: { [number]: { Wall: Color3, WallMat: string, Floor: Color3, FloorMat: string, Refl: number, Light: number } } = {
	[1] = { Wall = Color3.fromRGB(138, 104, 88), WallMat = "Brick", Floor = Color3.fromRGB(130, 126, 120), FloorMat = "Concrete", Refl = 0, Light = 0.5 },
	[2] = { Wall = Color3.fromRGB(96, 56, 70), WallMat = "SmoothPlastic", Floor = Color3.fromRGB(158, 108, 68), FloorMat = "WoodPlanks", Refl = 0, Light = 0.8 },
	[3] = { Wall = Color3.fromRGB(70, 58, 130), WallMat = "SmoothPlastic", Floor = Color3.fromRGB(66, 58, 118), FloorMat = "SmoothPlastic", Refl = 0.15, Light = 1 },
	[4] = { Wall = Color3.fromRGB(70, 58, 130), WallMat = "SmoothPlastic", Floor = Color3.fromRGB(66, 58, 118), FloorMat = "SmoothPlastic", Refl = 0.28, Light = 1 },
	[5] = { Wall = Color3.fromRGB(58, 38, 98), WallMat = "SmoothPlastic", Floor = Color3.fromRGB(50, 38, 84), FloorMat = "Glass", Refl = 0.4, Light = 1.1 },
}

-- Extra detail so the studio feels like a live show, not an empty box.
local function decorateRoom(room: Model)
	table.clear(ledGradients)
	table.clear(movingHeads)
	table.clear(bulbs)
	table.clear(stars)
	ledRays = nil

	local floor = room:FindFirstChild("Floor") :: BasePart?

	-- LED video wall behind the halo: gradient + slowly spinning sunburst
	local screen = makePart(G("gLed"), "LEDWall", Enum.PartType.Block, Vector3.new(70, 32, 0.05), at(0, 17, 23.45), Color3.fromRGB(80, 44, 150), Enum.Material.SmoothPlastic)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.LightInfluence = 0
	sg.MaxDistance = 0
	sg.Brightness = 1.6
	sg.PixelsPerStud = 12
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.Parent = screen
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.BorderSizePixel = 0
	bg.ClipsDescendants = true
	bg.Parent = sg
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(Color3.fromRGB(110, 55, 200), Color3.fromRGB(62, 36, 120))
	g.Parent = bg
	table.insert(ledGradients, g)
	local rays = Instance.new("Frame")
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.45)
	rays.Size = UDim2.fromOffset(1400, 1400)
	rays.BackgroundTransparency = 1
	rays.Parent = bg
	for i = 0, 11 do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Position = UDim2.fromScale(0.5, 0.5)
		ray.Size = UDim2.new(0, 70, 1, 0)
		ray.Rotation = i * 15
		ray.BackgroundColor3 = Color3.new(1, 1, 1)
		ray.BackgroundTransparency = 0.86
		ray.BorderSizePixel = 0
		ray.Parent = rays
		local rg = Instance.new("UIGradient")
		rg.Rotation = 90
		rg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
		rg.Parent = ray
	end
	ledRays = rays
	-- dotted LED pixel grid on top
	local grid = Instance.new("Frame")
	grid.Size = UDim2.fromScale(1, 1)
	grid.BackgroundTransparency = 1
	grid.Parent = bg
	for y = 0, 31, 4 do
		local line = Instance.new("Frame")
		line.Position = UDim2.fromOffset(0, y * 12)
		line.Size = UDim2.new(1, 0, 0, 3)
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BackgroundTransparency = 0.6
		line.BorderSizePixel = 0
		line.Parent = grid
	end

	-- marquee bulbs around the LED wall (chase animation)
	local function bulbAt(x: number, y: number)
		local b = makePart(G("gLed"), "Bulb", Enum.PartType.Ball, Vector3.new(0.7, 0.7, 0.7), at(x, y, 23.1), COL_GOLD, Enum.Material.Neon)
		table.insert(bulbs, b)
	end
	for x = -34, 34, 2.6 do
		bulbAt(x, 33.4)
		bulbAt(x, 0.9)
	end
	for y = 3.5, 31, 2.6 do
		bulbAt(-35.4, y)
		bulbAt(35.4, y)
	end

	-- twinkling stars on the ceiling edge / upper wall
	for _ = 1, 26 do
		local st = makePart(G("gLed"), "Star", Enum.PartType.Ball, Vector3.new(0.35, 0.35, 0.35), at((math.random() - 0.5) * 80, 34 + math.random() * 10, 23.2), Color3.new(1, 1, 1), Enum.Material.Neon)
		st:SetAttribute("Phase", math.random() * 6.28)
		table.insert(stars, st)
	end

	-- trusses left/right + top bar with moving-head lights
	local metal = Color3.fromRGB(70, 74, 92)
	for _, sx in { -1, 1 } do
		local x = sx * 22
		for _, dz in { -0.8, 0.8 } do
			for _, dx in { -0.8, 0.8 } do
				makePart(G("gShow"), "TrussPole", Enum.PartType.Block, Vector3.new(0.25, 30, 0.25), at(x + dx, 15, 4 + dz), metal, Enum.Material.Metal)
			end
		end
		for y = 2, 28, 3 do
			makePart(G("gShow"), "TrussRung", Enum.PartType.Block, Vector3.new(1.8, 0.18, 0.18), at(x, y, 3.2) * CFrame.Angles(0, 0, math.rad(35)), metal, Enum.Material.Metal)
		end
		accentPart(makePart(G("gShow"), "TrussNeon", Enum.PartType.Block, Vector3.new(0.2, 28, 0.2), at(x - sx * 0.9, 15, 3.1), COL_GOLD, Enum.Material.Neon, 0.2))
		-- speaker stack
		for k = 0, 2 do
			local box = makePart(G("gSpeak"), "Speaker", Enum.PartType.Block, Vector3.new(4, 3.6, 3), at(sx * 15.5, 1.8 + k * 3.7, 9), Color3.fromRGB(46, 46, 66), Enum.Material.SmoothPlastic)
			makePart(G("gSpeak"), "Cone", Enum.PartType.Cylinder, Vector3.new(0.3, 2.6, 2.6), box.CFrame * CFrame.new(0, 0, -1.5) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(40, 40, 52), Enum.Material.Metal)
			accentPart(makePart(G("gSpeak"), "ConeRim", Enum.PartType.Cylinder, Vector3.new(0.2, 2.9, 2.9), box.CFrame * CFrame.new(0, 0, -1.45) * CFrame.Angles(0, math.rad(90), 0), COL_GOLD, Enum.Material.Neon, 0.3))
		end
	end
	makePart(G("gShow"), "TrussTop", Enum.PartType.Block, Vector3.new(46, 1.4, 1.4), at(0, 30.5, 4), metal, Enum.Material.Metal)
	for i, x in { -15, -5, 5, 15 } do
		local head = makePart(G("gShow"), "MovingHead", Enum.PartType.Block, Vector3.new(1.4, 1.4, 1.4), at(x, 29.2, 4), Color3.fromRGB(18, 18, 26), Enum.Material.Metal)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, -0.7, 0)
		a0.Parent = head
		local target = Instance.new("Attachment")
		target.Parent = floor or head
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = target
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = 0.6
		beam.Width1 = 5
		beam.Segments = 1
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.9) })
		beam.Color = ColorSequence.new(COL_GOLD)
		beam.Parent = head
		table.insert(movingHeads, { Target = target, Beam = beam, Phase = i * 1.7, Side = if x < 0 then -1 else 1 })
	end

	-- prize crates stacked in the background
	local decoIds = { "gold", "neon", "diamond", "galaxy", "silver", "void" }
	local spots = {
		{ -11, 0, 15, 3.2 }, { -14.5, 0, 16, 3.2 }, { -12.6, 3.2, 15.5, 2.6 },
		{ 11, 0, 15, 3.2 }, { 14.5, 0, 16, 3.2 }, { 12.8, 3.2, 15.5, 2.6 },
	}
	for i, sp in spots do
		local ok, m = pcall(CrateModels.Build, decoIds[i] or "gold", sp[4])
		if ok and m then
			local _, size = m:GetBoundingBox()
			m:PivotTo(at(sp[1], sp[2] + size.Y / 2, sp[3]) * CFrame.Angles(0, math.rad(math.random(-25, 25)), 0))
			m.Parent = G("gShow")
		end
	end

	-- slow confetti drifting from the ceiling
	local conf = makePart(G("gShow"), "ConfettiCeiling", Enum.PartType.Block, Vector3.new(60, 0.2, 30), at(0, 40, 2), Color3.new(1, 1, 1), Enum.Material.Neon, 1)
	for _, c in { COL_GOLD, Color3.fromRGB(255, 80, 200), Color3.fromRGB(60, 220, 255) } do
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(c)
		pe.LightEmission = 0.3
		pe.Size = NumberSequence.new(0.22)
		pe.Squash = NumberSequence.new(0.5)
		pe.Lifetime = NumberRange.new(7, 10)
		pe.Rate = 4
		pe.Speed = NumberRange.new(2, 4)
		pe.EmissionDirection = Enum.NormalId.Bottom
		pe.SpreadAngle = Vector2.new(20, 20)
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-200, 200)
		pe.Parent = conf
	end
end

local function animateRoom(t: number)
	if currentSceneTier == 1 then
		for _, e in t1Lights do
			if e.Light.Parent then
				local n = math.noise(t * 7, e.Seed)
				e.Light.Brightness = if n > 0.32 then e.Base * 0.15 else e.Base
			end
		end
		for i, p in t1Flicker do
			if p.Parent then
				p.Transparency = if math.noise(t * 7, if i == 1 then 1 else 9) > 0.32 then 0.6 else 0
			end
		end
	elseif currentSceneTier == 5 then
		for _, l in t5Lasers do
			if l.Target.Parent then
				l.Target.WorldPosition = at(math.sin(t * 0.9 + l.Seed) * 34, 0.1, -30 + math.cos(t * 0.6 + l.Seed) * 8).Position
			end
		end
		if t - lastFirework > 1.3 or t < lastFirework then
			lastFirework = t
			local pe = t5Fireworks[math.random(1, math.max(#t5Fireworks, 1))]
			if pe and pe.Parent then
				pe:Emit(40)
			end
		end
	end
	if ledRays and ledRays.Parent then
		(ledRays :: Frame).Rotation = (t * 8) % 360
	end
	for _, mh in movingHeads do
		if mh.Target.Parent then
			local ang = t * 0.9 + mh.Phase
			local wp = at(mh.Side * 4 + math.sin(ang) * 9, 0.05, -4 + math.cos(ang * 1.3) * 7).Position
			mh.Target.WorldPosition = wp
		end
	end
	local step = math.floor(t * 8)
	for i, b in bulbs do
		if b.Parent then
			b.Transparency = if (i + step) % 3 == 0 then 0 else 0.55
		end
	end
	for _, st in stars do
		if st.Parent then
			st.Transparency = 0.2 + 0.8 * (0.5 + 0.5 * math.sin(t * 3 + (st:GetAttribute("Phase") or 0)))
		end
	end
end

local function buildRoom()
	sceneFolder:ClearAllChildren()
	table.clear(accentParts)
	table.clear(accentLights)
	table.clear(roomLights)

	local room = Instance.new("Model")
	room.Name = "Room"
	room.Parent = sceneFolder
	sceneRoom = room
	table.clear(sceneGroups)
	table.clear(shell)
	table.clear(t1Lights)
	table.clear(t1Flicker)
	table.clear(t5Lasers)
	table.clear(t5Fireworks)
	currentSceneTier = 0

	-- shell: floor, ceiling, 4 walls (camera sits around z = -12..-30)
	shell.Floor = makePart(room, "Floor", Enum.PartType.Block, Vector3.new(120, 1, 120), at(0, -0.5, -10), COL_FLOOR, Enum.Material.SmoothPlastic)
	shell.Ceiling = makePart(room, "Ceiling", Enum.PartType.Block, Vector3.new(120, 1, 120), at(0, 46, -10), COL_WALL, Enum.Material.SmoothPlastic)
	shell.BackWall = makePart(room, "BackWall", Enum.PartType.Block, Vector3.new(120, 48, 1), at(0, 22, 24), COL_WALL, Enum.Material.SmoothPlastic)
	shell.FrontWall = makePart(room, "FrontWall", Enum.PartType.Block, Vector3.new(120, 48, 1), at(0, 22, -60), COL_WALL, Enum.Material.SmoothPlastic)
	shell.WallL = makePart(room, "WallL", Enum.PartType.Block, Vector3.new(1, 48, 90), at(42, 22, -18), COL_WALL, Enum.Material.SmoothPlastic)
	shell.WallR = makePart(room, "WallR", Enum.PartType.Block, Vector3.new(1, 48, 90), at(-42, 22, -18), COL_WALL, Enum.Material.SmoothPlastic)

	-- backdrop: big neon halo ring + horizontal light strips
	local haloCF = at(0, 9, 23) * CFrame.Angles(0, math.rad(90), 0)
	accentPart(makePart(G("gHalo"), "HaloOuter", Enum.PartType.Cylinder, Vector3.new(0.2, 26, 26), haloCF, COL_GOLD, Enum.Material.Neon, 0.05))
	makePart(G("gHalo"), "HaloInner", Enum.PartType.Cylinder, Vector3.new(0.3, 24.6, 24.6), haloCF * CFrame.new(-0.12, 0, 0), Color3.fromRGB(30, 24, 56), Enum.Material.SmoothPlastic)
	accentPart(makePart(G("gHalo"), "HaloCore", Enum.PartType.Cylinder, Vector3.new(0.35, 12, 12), haloCF * CFrame.new(-0.2, 0, 0), COL_GOLD, Enum.Material.Neon, 0.65))
	for i, y in { 2.5, 17, 24 } do
		accentPart(makePart(G("gHalo"), "Strip" .. i, Enum.PartType.Block, Vector3.new(84, 0.35, 0.3), at(0, y, 23.2), COL_GOLD, Enum.Material.Neon, 0.1))
	end
	for _, sx in { -1, 1 } do
		for k = 0, 3 do
			accentPart(makePart(G("gHalo"), "Bar", Enum.PartType.Block, Vector3.new(0.4, 20, 0.3), at(sx * (17 + k * 4.5), 12, 23.2), COL_GOLD, Enum.Material.Neon, 0.25 + k * 0.15))
		end
	end

	-- floor: pedestal + neon rings + grid lines
	makePart(G("gPed"), "Pedestal", Enum.PartType.Cylinder, Vector3.new(PEDESTAL_TOP, 11, 11), at(0, PEDESTAL_TOP / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(34, 36, 58), Enum.Material.Metal)
	accentPart(makePart(G("gPed"), "PedestalRim", Enum.PartType.Cylinder, Vector3.new(PEDESTAL_TOP - 0.1, 11.5, 11.5), at(0, PEDESTAL_TOP / 2 - 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), COL_GOLD, Enum.Material.Neon))
	accentPart(makePart(G("gFloorNeon"), "FloorRing", Enum.PartType.Cylinder, Vector3.new(0.05, 20, 20), at(0, 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), COL_GOLD, Enum.Material.Neon, 0.55))
	makePart(G("gFloorNeon"), "FloorRingIn", Enum.PartType.Cylinder, Vector3.new(0.06, 19, 19), at(0, 0.04, 0) * CFrame.Angles(0, 0, math.rad(90)), COL_FLOOR, Enum.Material.SmoothPlastic)
	for i = -4, 4 do
		makePart(G("gFloorNeon"), "GridX", Enum.PartType.Block, Vector3.new(0.12, 0.02, 80), at(i * 9, 0.01, -10), Color3.fromRGB(60, 50, 110), Enum.Material.Neon, 0.7)
	end

	-- lights: key light near the camera, top spots on the crate, coloured rim lights
	local key = makePart(room, "KeyLight", Enum.PartType.Block, Vector3.new(0.5, 0.5, 0.5), at(0, 14, -16), Color3.new(1, 1, 1), Enum.Material.Neon, 1)
	local kl = Instance.new("PointLight")
	kl.Range = 60
	kl.Brightness = 2.4
	kl.Color = Color3.fromRGB(255, 246, 235)
	kl.Shadows = false
	kl.Parent = key
	roomLight(kl)
	for _, sx in { -1, 1 } do
		local head = makePart(room, "Spot", Enum.PartType.Block, Vector3.new(1, 1, 1), CFrame.lookAt(at(sx * 14, 30, -6).Position, at(0, 2, 0).Position), Color3.fromRGB(16, 18, 28), Enum.Material.Metal)
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Front
		sl.Range = 50
		sl.Angle = 40
		sl.Brightness = 4
		sl.Shadows = true
		sl.Color = Color3.new(1, 1, 1)
		sl.Parent = head
		roomLight(sl)
		local rim = makePart(room, "Rim", Enum.PartType.Block, Vector3.new(0.5, 0.5, 0.5), at(sx * 9, 6, 8), COL_GOLD, Enum.Material.Neon, 1)
		local rl = Instance.new("PointLight")
		rl.Range = 26
		rl.Brightness = 2.2
		rl.Color = COL_GOLD
		rl.Shadows = false
		rl.Parent = rim
		roomLight(rl)
		table.insert(accentLights, rl)
	end
	local fill = makePart(room, "Fill", Enum.PartType.Block, Vector3.new(0.5, 0.5, 0.5), at(0, 30, 0), Color3.new(1, 1, 1), Enum.Material.Neon, 1)
	local fl = Instance.new("PointLight")
	fl.Range = 60
	fl.Brightness = 1.2
	fl.Color = Color3.fromRGB(190, 180, 255)
	fl.Shadows = false
	fl.Parent = fill
	roomLight(fl)

	-- light shafts from the ceiling onto the pedestal
	for _, sx in { -1, 1 } do
		local top = makePart(G("gShaft"), "ShaftTop", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at(sx * 14, 30, -6), COL_GOLD, Enum.Material.Neon, 1)
		local bottom = makePart(G("gShaft"), "ShaftBottom", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at(0, 0.7, 0), COL_GOLD, Enum.Material.Neon, 1)
		local a0 = Instance.new("Attachment")
		a0.Parent = top
		local a1 = Instance.new("Attachment")
		a1.Parent = bottom
		local beam = Instance.new("Beam")
		beam.Attachment0 = a0
		beam.Attachment1 = a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = 1.2
		beam.Width1 = 9
		beam.Segments = 1
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.93) })
		beam.Color = ColorSequence.new(Color3.fromRGB(255, 245, 220))
		beam.Parent = top
	end

	pcall(function()
		decorateRoom(room)
	end)
	for _, fn in { buildTier1, buildTier2, buildTier5 } do
		local ok, err = pcall(fn, room)
		if not ok then
			warn("[CrateOpening] scene tier build failed:", err)
		end
	end

	-- floating dust in the light
	local dust = makePart(room, "Dust", Enum.PartType.Block, Vector3.new(30, 16, 14), at(0, 10, 0), Color3.new(1, 1, 1), Enum.Material.Neon, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 210))
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new(0.08)
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.4), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(4, 7)
	pe.Rate = 10
	pe.Speed = NumberRange.new(0.2, 0.6)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = dust
end

-- GACHA: the beam blows the studio apart. Floor, pedestal and everything else lying low stay as the stage.
-- blastRoom(u) places every piece u seconds after the blast, restoreRoom() puts the studio back together.
type Debris3D = { Part: BasePart, CF: CFrame, Vel: Vector3, Spin: Vector3, Mine: boolean }
local blasted: { Debris3D }? = nil
local blastBeams: { Beam | Light } = {} -- switched off until the studio is back
local blastCleared = false
local floorWas: { Size: Vector3, CF: CFrame, Color: Color3 }? = nil
local stageHidden: { { Part: BasePart, CF: CFrame } }? = nil

-- floor, pedestal and torn walls out of the way, for a gacha scene that goes down through them; call it after the blast
local function hideStage(on: boolean)
	if on == (stageHidden ~= nil) then
		return
	end
	if not on then
		for _, h in stageHidden or {} do
			h.Part.CFrame = h.CF
		end
		stageHidden = nil
		return
	end
	local list = {}
	stageHidden = list
	local function hideIn(from: Instance, only: string?)
		for _, d in from:GetDescendants() do
			if d:IsA("BasePart") and (not only or d.Name == only) and STAGE_CF:PointToObjectSpace(d.CFrame.Position).Magnitude < 5000 then
				table.insert(list, { Part = d, CF = d.CFrame })
			end
		end
	end
	if sceneRoom then
		for _, d in blasted or {} do -- flying debris is placed every frame, so leave it alone
			d.Part:SetAttribute("Flying", true)
		end
		hideIn(sceneRoom)
		for i = #list, 1, -1 do
			if list[i].Part:GetAttribute("Flying") then
				table.remove(list, i)
			end
		end
		for _, d in blasted or {} do
			d.Part:SetAttribute("Flying", nil)
		end
	end
	hideIn(dynFolder, "Stump")
	for _, h in list do
		h.Part.CFrame = h.CF + Vector3.new(0, 0, 20000)
	end
end

local function restoreRoom()
	hideStage(false)
	for _, d in blasted or {} do
		if d.Mine then
			d.Part:Destroy()
		else
			d.Part.CFrame = d.CF
		end
	end
	for _, b in blastBeams do
		b.Enabled = true
	end
	table.clear(blastBeams)
	if floorWas and shell.Floor then
		shell.Floor.Size, shell.Floor.CFrame, shell.Floor.Color = floorWas.Size, floorWas.CF, floorWas.Color
	end
	floorWas = nil
	blasted = nil
	blastCleared = false
end

local function blastRoom(u: number)
	if u < 0 or not sceneRoom then
		return
	end
	if not blasted then
		local rnd = Random.new(11)
		local list: { Debris3D } = {}
		blasted = list
		local function add(part: BasePart, mine: boolean)
			local pos = STAGE_CF:PointToObjectSpace(part.CFrame.Position)
			local flat = Vector3.new(pos.X, 0, pos.Z)
			local dir = if flat.Magnitude > 1 then flat.Unit else Vector3.new(0, 0, 1)
			local speed = 45 + rnd:NextNumber() * 55
			table.insert(list, {
				Part = part,
				CF = part.CFrame,
				Vel = dir * speed + Vector3.new(0, 12 + rnd:NextNumber() * 40, 0),
				Spin = Vector3.new(rnd:NextNumber() - 0.5, rnd:NextNumber() - 0.5, rnd:NextNumber() - 0.5) * 9,
				Mine = mine,
			})
		end
		for _, d in sceneRoom:GetDescendants() do
			-- the lights too: with all the spotlights on, the influencer who lands here would burn out to plain white
			if (d:IsA("Beam") or d:IsA("Light")) and d.Enabled then
				d.Enabled = false
				table.insert(blastBeams, d)
			elseif d:IsA("BasePart") and d.Transparency < 1 then
				local y = STAGE_CF:PointToObjectSpace(d.CFrame.Position).Y
				if y > PEDESTAL_TOP then
					add(d, false)
					local s = d.Size
					if math.max(s.X, s.Y, s.Z) > 20 then
						list[#list].Vel = Vector3.new(0, 0, 1e6) -- walls, halo and long bars: gone at once, the chunks take over
					end
				end
			end
		end
		local wall = if shell.BackWall then shell.BackWall.Color else COL_WALL
		local function chunk(x: number, y: number, z: number, size: Vector3)
			local c = makePart(dynFolder, "Chunk", Enum.PartType.Block, size, at(x, y, z), wall:Lerp(Color3.new(1, 1, 1), rnd:NextNumber() * 0.18), Enum.Material.SmoothPlastic)
			add(c, true)
		end
		-- the floor breaks off along the walls, torn stumps of them stay standing on its edge
		local floor = shell.Floor
		if floor then
			floorWas = { Size = floor.Size, CF = floor.CFrame, Color = floor.Color }
			floor.Size = Vector3.new(86, 1, 86)
			floor.CFrame = at(0, -0.5, -18)
			floor.Color = floor.Color:Lerp(Color3.fromRGB(90, 66, 150), 0.45)
		end
		for i = 0, 20 do
			for side = 0, 3 do
				local h = 0.6 + rnd:NextNumber() ^ 2 * 5
				local along = -40 + i * 4
				local cf = if side == 0 then at(along, h / 2, 24) elseif side == 1 then at(along, h / 2, -60) else at(if side == 2 then 42 else -42, h / 2, -18 + along)
				makePart(dynFolder, "Stump", Enum.PartType.Block, if side < 2 then Vector3.new(4, h, 1) else Vector3.new(1, h, 4), cf, wall:Lerp(Color3.fromRGB(120, 90, 190), 0.25 + rnd:NextNumber() * 0.15), Enum.Material.SmoothPlastic)
			end
		end
		for i = 0, 5 do
			for k = 0, 2 do
				local y = 7 + k * 15
				chunk(-35 + i * 14, y, 24, Vector3.new(12, 13, 1))
				chunk(-35 + i * 14, y, -60, Vector3.new(12, 13, 1))
				chunk(42, y, -53 + i * 14, Vector3.new(1, 13, 12))
				chunk(-42, y, -53 + i * 14, Vector3.new(1, 13, 12))
			end
			for k = 0, 5 do
				local x, z = -35 + i * 14, -53 + k * 14
				if x * x + z * z > 300 then -- the beam burns a hole in the middle of the ceiling
					chunk(x, 45, z, Vector3.new(12, 1, 12))
				end
			end
		end
	end
	if blastCleared then
		return
	end
	blastCleared = u > 0.9
	for _, d in blasted :: { Debris3D } do
		if blastCleared or d.Vel.Z > 1e5 then
			d.Part.CFrame = d.CF + Vector3.new(0, 0, 20000)
		else
			local e = u * (1.25 - 0.15 * u) + 9 * math.max(0, u - 0.4) ^ 2 -- speeds up, so nothing tumbles around in front of the camera
			d.Part.CFrame = CFrame.new(d.CF.Position + STAGE_CF:VectorToWorldSpace(d.Vel * e - Vector3.new(0, 22 * u * u, 0))) * CFrame.Angles(d.Spin.X * u, d.Spin.Y * u, d.Spin.Z * u) * d.CF.Rotation
		end
	end
end

local function setAccent(color: Color3)
	for _, g in ledGradients do
		if g.Parent then
			g.Color = ColorSequence.new(color:Lerp(Color3.fromRGB(80, 35, 150), 0.45), Color3.fromRGB(58, 34, 112))
		end
	end
	for i, mh in movingHeads do
		if mh.Beam.Parent then
			mh.Beam.Color = ColorSequence.new(if i % 2 == 0 then color else color:Lerp(Color3.new(1, 1, 1), 0.5))
		end
	end
	for i, b in bulbs do
		if b.Parent then
			b.Color = if i % 2 == 0 then color else COL_GOLD
		end
	end
	for _, p in accentParts do
		if p.Parent then
			p.Color = color
		end
	end
	for _, l in accentLights do
		if l.Parent then
			l.Color = color
		end
	end
end

-- The ambient light lights the room (it is there from the first frame, lamps load late), the lamps add colour and shine.
local function setRoomDim(k: number, time: number)
	SceneLight.Set("Room", ROOM_DARK:Lerp(ROOM_LIGHT, math.clamp(k, 0, 1)), 0.9 * k, time)
	for _, e in roomLights do
		if e.Light.Parent then
			TweenService:Create(e.Light, TweenInfo.new(time), { Brightness = e.Base * k * tierLightMult * LAMPS }):Play()
		end
	end
	if dimmer then
		Theme.Tween(dimmer, time, { BackgroundTransparency = 1 - (1 - k) * 0.3 })
	end
end

-- Shows the decor of one scene tier (1 garage .. 5 mega show) and restyles the shell.
local function applySceneTier(t: number)
	t = math.clamp(math.floor(t), 1, 5)
	if t == currentSceneTier or not sceneRoom then
		return
	end
	currentSceneTier = t
	for _, g in sceneGroups do
		g.Folder.Parent = if t >= g.Min and t <= g.Max then sceneRoom else nil
	end
	local look = SHELL_LOOK[t] or SHELL_LOOK[3]
	for name, part in shell do
		if part.Parent then
			if name == "Floor" then
				part.Color = look.Floor
				trySetMaterial(part, look.FloorMat, Enum.Material.SmoothPlastic)
				part.Reflectance = look.Refl
				part.Transparency = 0
			else
				part.Color = look.Wall
				trySetMaterial(part, look.WallMat, Enum.Material.SmoothPlastic)
			end
		end
	end
	tierLightMult = look.Light
	setRoomDim(1, 0)
end

----------------------------------------------------------------------
-- Hammer: pivot at the grip end, handle along +Y, striking face +X.
-- Rotation about stage Z: theta = 0 upright, -90 deg = head on the crate.
----------------------------------------------------------------------
local function buildHammer(): Model
	local m = Instance.new("Model")
	m.Name = "Hammer"
	local root = makePart(m, "Pivot", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), CFrame.new(), Color3.new(), Enum.Material.SmoothPlastic, 1)
	m.PrimaryPart = root
	makePart(m, "Handle", Enum.PartType.Cylinder, Vector3.new(5, 0.42, 0.42), CFrame.new(0, 2.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 78, 40), Enum.Material.Wood)
	makePart(m, "Grip", Enum.PartType.Cylinder, Vector3.new(1.5, 0.52, 0.52), CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(230, 40, 60), Enum.Material.SmoothPlastic)
	makePart(m, "Head", Enum.PartType.Block, Vector3.new(2.6, 1.5, 1.5), CFrame.new(0, 5, 0), Color3.fromRGB(80, 84, 96), Enum.Material.Metal)
	makePart(m, "Face", Enum.PartType.Cylinder, Vector3.new(0.3, 1.6, 1.6), CFrame.new(1.38, 5, 0), Color3.fromRGB(190, 195, 205), Enum.Material.Metal)
	makePart(m, "Back", Enum.PartType.Cylinder, Vector3.new(0.3, 1.6, 1.6), CFrame.new(-1.38, 5, 0), Color3.fromRGB(190, 195, 205), Enum.Material.Metal)
	local band = makePart(m, "Band", Enum.PartType.Block, Vector3.new(0.3, 1.56, 1.56), CFrame.new(0, 5, 0), COL_GOLD, Enum.Material.Neon)
	band:SetAttribute("Accent", true)
	return m
end

----------------------------------------------------------------------
-- Camera framing: fits a box between the top title and the bottom card on any screen
----------------------------------------------------------------------
local function screenReserve(): (number, number)
	local cam = workspace.CurrentCamera
	local vpY = if cam then math.max(cam.ViewportSize.Y, 1) else 720
	local inset = GuiService:GetGuiInset().Y
	local topPx = inset + 70 * (if titleScale then titleScale.Scale else 1)
	local botPx = 200 * (if resultScale then resultScale.Scale else 1)
	return math.clamp(topPx / vpY, 0.06, 0.3), math.clamp(botPx / vpY, 0.12, 0.42)
end

-- Returns camera CFrame (world) that fits a stage-space box (center, size) into the usable screen area.
local function frameBox(center: Vector3, size: Vector3, reserveBottom: boolean): CFrame
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local aspect = math.max(vp.X, 1) / math.max(vp.Y, 1)
	local topF, botF = screenReserve()
	if not reserveBottom then
		botF = 0.14 -- hint text only
	end
	local usableH = math.max(1 - topF - botF, 0.35)
	local tanV = math.tan(math.rad(FOV) / 2)
	local tanH = tanV * aspect
	local h = size.Y * 1.15
	local w = math.max(size.X, size.Z) * 1.15
	local dV = (h / 2) / (tanV * usableH)
	local dH = (w / 2) / (tanH * 0.92)
	local d = math.max(dV, dH, 6) + size.Z / 2
	-- put the box's center at screen-y fraction c (from top) inside the usable band
	local c = topF + usableH / 2
	local lookY = center.Y + (c - 0.5) * 2 * (d * tanV)
	local look = Vector3.new(center.X, lookY, center.Z)
	local pos = Vector3.new(center.X, lookY + d * 0.08, center.Z - d)
	return CFrame.lookAt((STAGE_CF * CFrame.new(pos)).Position, (STAGE_CF * CFrame.new(look)).Position)
end

local function boxOf(model: Model): (Vector3, Vector3)
	local cf, size = model:GetBoundingBox()
	local localCF = STAGE_CF:ToObjectSpace(cf)
	return localCF.Position, size
end

----------------------------------------------------------------------
-- UI pieces
----------------------------------------------------------------------
local function updateTopSafeInset()
	local inset = GuiService:GetGuiInset()
	titleLabel.Position = UDim2.new(0.5, 0, 0, math.max(10, math.ceil(inset.Y) + 8))
end

local function setHint(text: string?, hits: number?)
	if not text then
		hintFrame.Visible = false
		return
	end
	hintFrame.Visible = true
	hintLabel.Text = text
	for i, pip in hintPips do
		pip.Visible = hits ~= nil
		pip.BackgroundColor3 = if hits and i <= hits then COL_GOLD else Color3.fromRGB(60, 56, 90)
	end
end

local function slamWord(text: string, color: Color3, size: number, yScale: number, stay: boolean?): TextLabel
	local lbl = Theme.Label({
		Text = text,
		Font = Theme.Font,
		TextSize = size,
		TextColor3 = color,
		TextStrokeTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, yScale),
		Size = UDim2.new(1, -20, 0, size + 16),
		TextScaled = true,
		Rotation = math.random(-6, 6),
		ZIndex = 52,
		Parent = wordLayer,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 12, Parent = lbl })
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(16, 10, 30)
	st.Thickness = math.max(3, size / 12)
	st.Parent = lbl
	local sc = Instance.new("UIScale")
	sc.Scale = 2.6
	sc.Parent = lbl
	Theme.Tween(sc, 0.22, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	if not stay then
		lbl:SetAttribute("Falls", true)
	end
	return lbl
end

-- "words fall out": previous word drops off the screen while spinning
local function dropWord(lbl: TextLabel)
	if not lbl.Parent then
		return
	end
	local rot = (if math.random() < 0.5 then -1 else 1) * math.random(25, 60)
	Theme.Tween(lbl, 0.7, { Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.3, 1.25), Rotation = rot }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Debris:AddItem(lbl, 0.8)
end

local function clearWords()
	for _, ch in wordLayer:GetChildren() do
		if ch:IsA("GuiObject") and ch ~= oddsLabel then
			ch:Destroy()
		end
	end
	oddsLabel.Visible = false
end

local function showResultCard(crate: any, result: any, isNew: boolean)
	for _, ch in resultBody:GetChildren() do
		ch:Destroy()
	end

	local inf = Config.Influencers[result.Id or ""]
	local r = rarityOf(result)
	local rc = rarityColor(r)
	local mut = Theme.Mutation(result.Mutation)
	local chance = if crate then CrateOpening.Chance(crate, result.Id or "", result.Mutation, tonumber(result.Luck)) else 0
	local nOdds = if chance > 0 then (1 / chance) else 0

	resultStroke.Color = if (r.Order or 1) >= 5 then COL_GOLD else rc

	local avFrame = Theme.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(26, 28, 44),
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(74, 86),
		Parent = resultBody,
	})
	Theme.Corner(avFrame, 12)
	Theme.Stroke(avFrame, rc, 2.5)
	pcall(function()
		local av = Theme.Avatar(avFrame, result.Id, UDim2.fromOffset(64, 74), result.Mutation)
		av.AnchorPoint = Vector2.new(0.5, 0.5)
		av.Position = UDim2.fromScale(0.5, 0.5)
	end)

	local badgeRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(94, 8),
		Size = UDim2.new(1, -104, 0, 22),
		Parent = resultBody,
	})
	Theme.List(badgeRow, 6, true, Enum.HorizontalAlignment.Left)

	local function pill(text: string, bg: Color3, stroke: Color3, fg: Color3, order: number)
		local p = Theme.new("Frame", {
			BackgroundColor3 = bg,
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			Parent = badgeRow,
		})
		Theme.Corner(p, 6)
		Theme.Stroke(p, stroke, 1.5)
		Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = p })
		Theme.Label({
			Text = text,
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = fg,
			TextStrokeTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			Parent = p,
		})
	end
	pill(string.upper(r.Name), Theme.RarityBg(r.Name), rc, if r.Name == "Secret" then Color3.new(1, 1, 1) else Color3.fromRGB(16, 16, 22), 1)
	if mut and mut.Name ~= "Normal" then
		local mutCol = mut.Color or COL_GOLD
		pill(string.format("%s %dx", string.upper(mut.Name), mut.Mult or 1), Theme.Darken(mutCol, 0.55), mutCol, mutCol, 2)
	end
	if isNew then
		pill("NEW IN INDEX!", COL_GOLD, Color3.new(0, 0, 0), Color3.fromRGB(16, 16, 22), 3)
	end
	local stars = Config.StarsFromCopies(result.Copies)
	if type(result.Dupe) == "table" then
		pill("DUPLICATE " .. Config.StarText(stars), Color3.fromRGB(60, 45, 10), Config.Stars.Color, Config.Stars.Color, 4)
	elseif stars > 1 then
		pill(Config.StarText(stars), Color3.fromRGB(60, 45, 10), Config.Stars.Color, Config.Stars.Color, 4)
	end

	-- Name: scaled to fit (never cut off)
	local nameLbl = Theme.Label({
		Text = inf and inf.Name or tostring(result.Id),
		TextSize = 28,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(94, 33),
		Size = UDim2.new(1, -104, 0, 34),
		Parent = resultBody,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 10, Parent = nameLbl })

	local incomeTxt = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s"
	local oddsTxt = if nOdds >= 100 then ("   •   " .. CrateOpening.OddsText(chance)) else ""
	local incLbl = Theme.Label({
		Text = incomeTxt .. oddsTxt,
		TextSize = 16,
		TextScaled = true,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Cash,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(94, 70),
		Size = UDim2.new(1, -104, 0, 24),
		Parent = resultBody,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 8, Parent = incLbl })

	resultCard.Visible = true
	resultCard.Position = UDim2.new(0.5, 0, 1, 160)
	Theme.Tween(resultCard, 0.34, { Position = UDim2.new(0.5, 0, 1, -72) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- what the gacha cutscene shows about a real drop (see GachaScene.Play)
local function gachaInfo(result: any, isNew: boolean): any
	local stickers = {}
	local dupe = result.Dupe
	if type(dupe) == "table" then
		local text
		if (tonumber(dupe.OverflowCash) or 0) > 0 then
			text = "MAX ★! +" .. Theme.Money(tonumber(dupe.OverflowCash) or 0)
		elseif dupe.StarUp then
			text = string.format("DUPLICATE! %d★ UP", tonumber(dupe.Stars) or 1)
		else
			text = string.format("DUPLICATE! %d/%d TO %d★", tonumber(dupe.Progress) or 0, tonumber(dupe.Need) or 0, (tonumber(dupe.Stars) or 1) + 1)
		end
		table.insert(stickers, { Text = text, Color = Config.Stars.Color })
	elseif isNew then
		table.insert(stickers, { Text = "NEW IN INDEX!", Color = COL_GOLD })
	end
	local mut = Theme.Mutation(result.Mutation)
	local mutated = mut ~= nil and mut.Name ~= "Normal"
	if mutated then
		table.insert(stickers, { Text = string.format("%s %dx", string.upper(mut.Name), mut.Mult or 1), Color = mut.Color or COL_GOLD })
	end
	return {
		Stars = Config.StarsFromCopies(result.Copies),
		MaxStars = Config.Stars.Max,
		Stickers = stickers,
		Income = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s",
		Mutation = if mutated then mut else nil,
	}
end

local function againText(price: number, canAfford: boolean): string
	return if canAfford
		then ("OPEN AGAIN  " .. Theme.Money(price) .. (if Theme.IsTouch() then "" else "  [R]"))
		else ("NEED " .. Theme.Money(price))
end

-- againCrate: shop crate that can be bought + opened again (nil = only OK). Returns whether OPEN AGAIN is usable.
local function setContinueEnabled(enabled: boolean, againCrate: any?): boolean
	local touch = Theme.IsTouch()
	if not enabled then
		btnRow.Visible = false
		return false
	end
	btnRow.Visible = true
	continueBtn.Visible = true
	continueBtn.Text = if touch then "OK" else "OK  [SPACE]"
	if not againCrate then
		againBtn.Visible = false
		continueBtn.AnchorPoint = Vector2.new(0.5, 0)
		continueBtn.Position = UDim2.fromScale(0.5, 0)
		return false
	end
	local snap = ctx and ctx.Snapshot
	local cash = if snap then tonumber(snap.Cash) or 0 else 0
	local price = tonumber(againCrate.Price) or 0
	local canAfford = cash >= price
	againBtn.Visible = true
	againBtn.Text = againText(price, canAfford)
	Theme.SetButtonColor(againBtn, if canAfford then Theme.Colors.Orange else Theme.Colors.Grey)
	againBtn:SetAttribute("CanUse", canAfford)
	againBtn.AnchorPoint = Vector2.new(1, 0)
	againBtn.Position = UDim2.new(0.5, -6, 0, 0)
	continueBtn.AnchorPoint = Vector2.new(0, 0)
	continueBtn.Position = UDim2.new(0.5, 6, 0, 0)
	return canAfford
end

----------------------------------------------------------------------
-- Juice helpers: hammer sparks, letter-by-letter rarity, name words, silhouette
----------------------------------------------------------------------
-- Hot streak sparks + a quick light pop at the impact point. power 1..3
local function impactSparks(cf: CFrame, power: number)
	local holder = makePart(dynFolder, "Sparks", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), cf, Color3.new(1, 1, 1), Enum.Material.Neon, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 220, 90)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 20)),
	})
	pe.LightEmission = 1
	pe.LightInfluence = 0
	pe.Orientation = Enum.ParticleOrientation.VelocityParallel
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.02) })
	pe.Squash = NumberSequence.new(2.2)
	pe.Lifetime = NumberRange.new(0.18, 0.45)
	pe.Speed = NumberRange.new(28, 46 + power * 8)
	pe.SpreadAngle = Vector2.new(75, 75)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Acceleration = Vector3.new(0, -70, 0)
	pe.Drag = 1.5
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(math.floor(22 + power * 14))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 140)
	light.Range = 14 + power * 4
	light.Brightness = 6 + power * 2
	light.Shadows = false
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	flashBall(cf, Color3.fromRGB(255, 245, 200), 2.2 + power * 0.8, 0.12)
	Debris:AddItem(holder, 1)
end

type Spelled = { Container: Frame, Labels: { TextLabel }, Conn: RBXScriptConnection? }

-- Big word built letter by letter; every letter waves on its own.
local function newSpelled(maxLetters: number, yScale: number): Spelled
	local container = Theme.new("Frame", {
		Name = "Spelled",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, yScale),
		Size = UDim2.new(0.94, 0, 0, 150),
		ZIndex = 53,
		Parent = wordLayer,
	})
	Theme.List(container, 0, true, Enum.HorizontalAlignment.Center)
	local sp: Spelled = { Container = container, Labels = {}, Conn = nil }
	local slotW = math.min(1 / math.max(maxLetters, 1), 0.105)
	sp.Container:SetAttribute("SlotW", slotW)
	local t0 = os.clock()
	sp.Conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		for i, lbl in sp.Labels do
			lbl.Position = UDim2.new(0.5, 0, 0.5, math.sin(t * 5 + i * 0.75) * 12)
			lbl.Rotation = math.sin(t * 3.2 + i * 1.3) * 9
		end
	end)
	return sp
end

local function spellAdd(sp: Spelled, ch: string, color: Color3)
	local slotW = sp.Container:GetAttribute("SlotW") or 0.1
	local holder = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(slotW, 0, 1, 0),
		LayoutOrder = #sp.Labels + 1,
		ZIndex = 53,
		Parent = sp.Container,
	})
	local lbl = Theme.Label({
		Text = ch,
		Font = Theme.Font,
		TextSize = 120,
		TextScaled = true,
		TextColor3 = color,
		TextStrokeTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.25, 1),
		ZIndex = 54,
		Parent = holder,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 130, MinTextSize = 14, Parent = lbl })
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(16, 10, 30)
	st.Thickness = 5
	st.Parent = lbl
	local sc = Instance.new("UIScale")
	sc.Scale = 3
	sc.Parent = lbl
	Theme.Tween(sc, 0.2, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	table.insert(sp.Labels, lbl)
end

-- All letters blow apart in every direction.
local function spellExplode(sp: Spelled)
	if sp.Conn then
		sp.Conn:Disconnect()
		sp.Conn = nil
	end
	local n = #sp.Labels
	for i, lbl in sp.Labels do
		local dx = (i - (n + 1) / 2) * 2.2 + (math.random() - 0.5) * 3
		local dy = (math.random() - 0.5) * 7
		Theme.Tween(lbl, 0.65, {
			Position = UDim2.fromScale(0.5 + dx, 0.5 + dy),
			Rotation = math.random(-540, 540),
			TextTransparency = 1,
		}, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		local st = lbl:FindFirstChildOfClass("UIStroke")
		if st then
			Theme.Tween(st, 0.5, { Transparency = 1 })
		end
		local sc = lbl:FindFirstChildOfClass("UIScale")
		if sc then
			Theme.Tween(sc, 0.65, { Scale = 2.2 })
		end
	end
	Debris:AddItem(sp.Container, 0.8)
end

-- Splits a name into the pieces that pop in one by one: words, or ~3-letter chunks for one long word.
local function namePieces(name: string): ({ string }, boolean)
	local words = {}
	for w in string.gmatch(name, "%S+") do
		table.insert(words, w)
	end
	if #words >= 2 then
		return words, true
	end
	local one = words[1] or name
	local len = utf8.len(one) or #one
	if len <= 4 then
		return { one }, true
	end
	local parts = math.clamp(math.ceil(len / 3), 2, 4)
	local per = math.ceil(len / parts)
	local chunks = {}
	local buf, count = "", 0
	for _, code in utf8.codes(one) do
		buf ..= utf8.char(code)
		count += 1
		if count >= per then
			table.insert(chunks, buf)
			buf, count = "", 0
		end
	end
	if buf ~= "" then
		table.insert(chunks, buf)
	end
	return chunks, false
end

local function newNameLine(yScale: number, spaced: boolean): Frame
	local line = Theme.new("Frame", {
		Name = "NameLine",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, yScale),
		Size = UDim2.new(0.94, 0, 0, 70),
		ZIndex = 53,
		Parent = wordLayer,
	})
	Theme.List(line, if spaced then 14 else 0, true, Enum.HorizontalAlignment.Center)
	return line
end

local function nameLineAdd(line: Frame, piece: string, color: Color3, index: number)
	local lbl = Theme.Label({
		Text = string.upper(piece),
		Font = Theme.Font,
		TextSize = 62,
		TextColor3 = color,
		TextStrokeTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, 0),
		LayoutOrder = index,
		ZIndex = 54,
		Parent = line,
	})
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(16, 10, 30)
	st.Thickness = 4
	st.Parent = lbl
	local sc = Instance.new("UIScale")
	sc.Scale = 2.4
	sc.Parent = lbl
	Theme.Tween(sc, 0.22, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- keep the whole line inside the screen
	task.defer(function()
		local w = line.AbsoluteSize.X
		local layout = line:FindFirstChildOfClass("UIListLayout")
		local content = if layout then layout.AbsoluteContentSize.X else 0
		local fit = line:FindFirstChild("Fit") :: UIScale?
		if not fit then
			fit = Instance.new("UIScale")
			fit.Name = "Fit"
			fit.Parent = line
		end
		if content > 0 and w > 0 then
			(fit :: UIScale).Scale = math.min(1, w / content)
		end
	end)
end

-- Black silhouette with a rarity-coloured outline (Highlight), revealed later.
local function makeSilhouette(model: Model, outline: Color3): Highlight
	local hl = Instance.new("Highlight")
	hl.Name = "Silhouette"
	hl.FillColor = Color3.new(0, 0, 0)
	hl.FillTransparency = 0
	hl.OutlineColor = outline
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	return hl
end

----------------------------------------------------------------------
-- Session runner
----------------------------------------------------------------------
local function runSession(firstEntry: Entry)
	busy = true
	local cam = workspace.CurrentCamera
	local prevCamType = if cam then cam.CameraType else Enum.CameraType.Custom
	local prevCamFOV = if cam then cam.FieldOfView else 70
	local prevCamCF = if cam then cam.CFrame else CFrame.new()
	local savedHud: { [GuiObject]: boolean } = {}
	local sessionConns: { RBXScriptConnection } = {}
	local abortSession = false
	local cleaned = false
	local tapCount = 0 -- taps received during the current "wait for tap" window
	local lastTapInput = 0
	local tapInterval = 1 -- seconds between the player's last two taps (drives hammer speed)
	local continueRequested = false
	local againRequested = false
	local againAvailable = false
	local pendingAgain = false
	local acceptTaps = false
	local acceptContinue = false
	local tensionSound: Sound? = nil

	-- camera driver state
	local camCF: CFrame = prevCamCF
	local camGoal: CFrame = prevCamCF
	local camSnap = true
	local sceneWarmed = false -- first shot of the session waits longer for the lights

	local function restoreAndCleanup()
		if cleaned then
			return
		end
		cleaned = true
		setFakeMusicCut(false)
		restoreRoom()
		SceneLight.End("Room")
		abortSession = true
		acceptTaps = false
		acceptContinue = false

		for _, conn in sessionConns do
			conn:Disconnect()
		end
		table.clear(sessionConns)
		pcall(function()
			RunService:UnbindFromRenderStep("CrateSceneCamera")
		end)
		pcall(function()
			ContextActionService:UnbindAction(CAS_SINK_ACTION)
		end)
		if tensionSound then
			pcall(function()
				(tensionSound :: Sound):Stop()
			end)
			tensionSound = nil
		end
		setControlsEnabled(true)

		local curCam = workspace.CurrentCamera
		if curCam then
			curCam.CameraType = if prevCamType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else prevCamType
			curCam.FieldOfView = if type(prevCamFOV) == "number" and prevCamFOV > 10 then prevCamFOV else 70
			curCam.CFrame = prevCamCF
		end

		for obj, wasVisible in savedHud do
			if obj and obj.Parent then
				obj.Visible = wasVisible
			end
		end
		table.clear(savedHud)

		overlayRoot.Visible = false
		resultCard.Visible = false
		hintFrame.Visible = false
		titleLabel.Visible = false
		clearWords()
		setContinueEnabled(false)
		fader.BackgroundTransparency = 1
		dimmer.BackgroundTransparency = 1
		setRoomDim(1, 0)
		if dynFolder and dynFolder.Parent then
			dynFolder:ClearAllChildren()
		end

		busy = false
		if ctx and type(ctx.Fire) == "function" then
			ctx.Fire("CrateCutsceneDone")
		end
	end

	-- wait helper that bails out on abort
	local function waitFor(seconds: number): boolean
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			if abortSession then
				return false
			end
			RunService.RenderStepped:Wait()
		end
		return not abortSession
	end

	-- runs fn(u) every frame for `duration`, u = 0..1
	local function animate(duration: number, fn: (number) -> ()): boolean
		local t0 = os.clock()
		while true do
			if abortSession then
				return false
			end
			local u = math.clamp((os.clock() - t0) / duration, 0, 1)
			fn(u)
			if u >= 1 then
				return true
			end
			RunService.RenderStepped:Wait()
		end
	end

	-- Hide HUD, close panels, lock controls
	pcall(function()
		if ctx and type(ctx.CloseAll) == "function" then
			ctx.CloseAll()
		end
		if ctx and ctx.Gui then
			for _, hudName in HUD_FRAME_NAMES do
				local obj = ctx.Gui:FindFirstChild(hudName)
				if obj and obj:IsA("GuiObject") then
					savedHud[obj] = obj.Visible
					obj.Visible = false
				end
			end
		end
	end)
	setControlsEnabled(false)

	local function onTapInput()
		if acceptTaps then
			local now = os.clock()
			tapInterval = now - lastTapInput
			lastTapInput = now
			tapCount += 1
		elseif acceptContinue then
			continueRequested = true
		end
	end

	pcall(function()
		ContextActionService:BindActionAtPriority(
			CAS_SINK_ACTION,
			function(_name: string, state: Enum.UserInputState, inputObj: InputObject)
				if state == Enum.UserInputState.Begin and (inputObj.KeyCode == Enum.KeyCode.Space or inputObj.KeyCode == Enum.KeyCode.Return or inputObj.KeyCode == Enum.KeyCode.E) then
					onTapInput()
				elseif state == Enum.UserInputState.Begin and inputObj.KeyCode == Enum.KeyCode.R and acceptContinue and againAvailable then
					againRequested = true
					continueRequested = true
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 50,
			Enum.KeyCode.W,
			Enum.KeyCode.A,
			Enum.KeyCode.S,
			Enum.KeyCode.D,
			Enum.KeyCode.Up,
			Enum.KeyCode.Down,
			Enum.KeyCode.Left,
			Enum.KeyCode.Right,
			Enum.KeyCode.Space,
			Enum.KeyCode.Return,
			Enum.KeyCode.E,
			Enum.KeyCode.R
		)
	end)
	table.insert(sessionConns, tapCatcher.Activated:Connect(onTapInput))
	table.insert(
		sessionConns,
		againBtn.Activated:Connect(function()
			if acceptContinue and againAvailable and againBtn:GetAttribute("CanUse") then
				Theme.PlaySound("Purchase", 0.5)
				againRequested = true
				continueRequested = true
			elseif acceptContinue then
				Theme.PlaySound("Error", 0.4)
			end
		end)
	)
	-- decor animation while the scene is up
	local decorT0 = os.clock()
	table.insert(
		sessionConns,
		RunService.RenderStepped:Connect(function()
			animateRoom(os.clock() - decorT0)
		end)
	)
	table.insert(
		sessionConns,
		continueBtn.Activated:Connect(function()
			if acceptContinue then
				Theme.PlaySound("Click", 0.4)
				continueRequested = true
			end
		end)
	)
	table.insert(
		sessionConns,
		player.CharacterRemoving:Connect(function()
			table.clear(queue)
			restoreAndCleanup()
		end)
	)

	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	RunService:BindToRenderStep("CrateSceneCamera", Enum.RenderPriority.Camera.Value, function(dt: number)
		local c = workspace.CurrentCamera
		if not c then
			return
		end
		if c.CameraType ~= Enum.CameraType.Scriptable then
			c.CameraType = Enum.CameraType.Scriptable
		end
		if camSnap then
			camSnap = false
			camCF = camGoal
		else
			camCF = camCF:Lerp(camGoal, 1 - math.exp(-dt * CAM_SMOOTH))
		end
		c.CFrame = camCF
		c.FieldOfView = FOV
	end)

	overlayRoot.Visible = true
	updateTopSafeInset()

	local function fadeTo(alpha: number, time: number)
		Theme.Tween(fader, time, { BackgroundTransparency = alpha })
		waitFor(time)
	end

	------------------------------------------------------------------
	local function playOne(entry: Entry)
		continueRequested = false
		acceptTaps = false
		acceptContinue = false
		tapCount = 0
		setContinueEnabled(false)
		resultCard.Visible = false
		clearWords()
		setHint(nil)
		setRoomDim(1, 0)
		if dynFolder and dynFolder.Parent then
			dynFolder:ClearAllChildren()
		end

		local result = entry.result or {}
		local startCrate = Config.Crates[entry.crateId] or Config.CrateList[1]
		local finalCrate = Config.Crates[result.CrateId or ""] or startCrate
		local upgradeAt: { [number]: string } = {}
		if type(result.Upgrades) == "table" then
			for _, u in result.Upgrades do
				if type(u) == "table" and type(u.Hit) == "number" and Config.Crates[u.CrateId] then
					upgradeAt[u.Hit] = u.CrateId
				end
			end
		end
		local r, order = rarityOf(result)
		local rc = rarityColor(r)
		local snap = ctx and ctx.Snapshot
		local isNew = if result.IsNew ~= nil
			then result.IsNew == true
			else not (snap and type(snap.Discovered) == "table" and snap.Discovered[result.Id])
		local cutsceneFrom = (Config.CrateUpgrade and Config.CrateUpgrade.CutsceneFromOrder) or 5
		local bigCutscene = order >= cutsceneFrom
		-- OPEN AGAIN only for cash crates bought in the shop
		local againCrate = if result.Source == "shop" and not startCrate.RobuxProduct and (tonumber(startCrate.Price) or 0) > 0 then startCrate else nil
		-- the big drops of a crate turn into its own gacha cutscene (UI/GachaThemes), the others just pop out
		local gachaHost: any = nil
		if result.Gacha == true and Config.IsGachaDrop(finalCrate.Id, order) then
			-- built now, while the screen is still black, so the cutscene starts without a hitch
			local words = {}
			for i, w in HYPE_WORDS[math.clamp(order, 3, 8)] do
				words[i] = { Text = w, Color = HYPE_COLORS[((i - 1) % #HYPE_COLORS) + 1] }
			end
			local chance = CrateOpening.Chance(finalCrate, result.Id or "", result.Mutation, tonumber(result.Luck))
			gachaHost = {
				Origin = at(0, PEDESTAL_TOP, 0),
				Crate = finalCrate.Id,
				Parent = dynFolder,
				Info = if result.Test then nil else gachaInfo(result, isNew),
				Words = words,
				Odds = if chance > 0 then string.upper(CrateOpening.OddsText(chance) .. " in " .. (finalCrate.Name or "this crate")) else nil,
			}
			local okPrep, errPrep = pcall(GachaScene.Prepare, tostring(result.Id), gachaHost)
			if not okPrep then
				warn("[CrateOpening] gacha stage failed:", errPrep)
				gachaHost = nil
			end
		end

		-- end this reveal on the server (lifts the cutscene lock), then buy + open the same crate again;
		-- the new CrateOpened lands in the queue while we stay in the scene
		local function openAgain()
			if againCrate and ctx and type(ctx.Fire) == "function" then
				pendingAgain = true
				ctx.Fire("CrateCutsceneDone", tostring(result.Uid)) -- only this reveal: queued ones stay unspoiled
				ctx.Fire("BuyCrate", againCrate.Id)
			end
		end

		-- influencer model (server puts it in ReplicatedStorage.CrateReveals[uid]); fetched in the background
		local figure: Model? = nil
		task.spawn(function()
			local folder = ReplicatedStorage:FindFirstChild("CrateReveals") or ReplicatedStorage:WaitForChild("CrateReveals", 2)
			local template = folder and (folder:FindFirstChild(tostring(result.Uid)) or folder:WaitForChild(tostring(result.Uid), 3))
			if abortSession or not dynFolder.Parent then
				return
			end
			if template and template:IsA("Model") then
				local cloned = template:Clone()
				for _, d in cloned:GetDescendants() do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = false
						d.CanTouch = false
						d.CanQuery = false
					elseif d:IsA("BillboardGui") then
						d.Enabled = false
					elseif d:IsA("ProximityPrompt") then
						d:Destroy()
					end
				end
				cloned:PivotTo(at(0, -60, 0))
				cloned.Parent = dynFolder
				figure = cloned
			end
		end)

		-- crate model + its local geometry
		local curCrate = startCrate
		local built: Model
		local lid: Model?
		local orbit: Model?
		local lidRel = CFrame.new()
		local orbitRel = CFrame.new()
		local crateBottom = 0
		local crateHeight = CRATE_SIZE
		local crateFrontZ = -CRATE_SIZE / 2
		local glow: PointLight?
		local cracks = 0
		local accent = CrateModels.AccentColor(curCrate.Id)

		local function addCrack(n: number)
			for _ = 1, n do
				cracks += 1
				local len = 1.2 + math.random() * 1.6
				local x = (math.random() - 0.5) * CRATE_SIZE * 0.6
				local y = crateBottom + crateHeight * (0.3 + math.random() * 0.45)
				local p = makePart(built, "Crack", Enum.PartType.Block, Vector3.new(0.14, len, 0.05), built:GetPivot() * CFrame.new(x, y, crateFrontZ - 0.03) * CFrame.Angles(0, 0, math.rad(math.random(-70, 70))), Color3.new(1, 1, 1):Lerp(accent, 0.35), Enum.Material.Neon)
				p:SetAttribute("Crack", true)
			end
		end

		local function makeCrate(crateDef: any)
			if built then
				built:Destroy()
			end
			curCrate = crateDef
			accent = CrateModels.AccentColor(crateDef.Id)
			local style = CrateModels.Style(crateDef.Id)
			local size = if style.Tier >= 4 then CRATE_SIZE * 1.12 else CRATE_SIZE
			built = CrateModels.Build(crateDef.Id, size)
			lid = built:FindFirstChild("Lid") :: Model?
			orbit = built:FindFirstChild("Orbit") :: Model?
			local pivot = built:GetPivot()
			lidRel = if lid then pivot:ToObjectSpace(lid:GetPivot()) else CFrame.new()
			orbitRel = if orbit then pivot:ToObjectSpace(orbit:GetPivot()) else CFrame.new()
			local bcf, bsize = built:GetBoundingBox()
			local rel = pivot:ToObjectSpace(bcf)
			crateBottom = rel.Y - bsize.Y / 2
			crateHeight = bsize.Y
			crateFrontZ = rel.Z - bsize.Z / 2
			glow = built.PrimaryPart and built.PrimaryPart:FindFirstChild("Glow") :: PointLight?
			built.Parent = dynFolder
			local c = cracks
			cracks = 0
			addCrack(c)
			applySceneTier(sceneTierFor(crateDef.Id))
			setAccent(accent)
			titleLabel.Text = string.upper(crateDef.Name or "Crate")
			titleLabel.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.25)
		end

		-- crate pose: base + jolt (from hits) + jitter (suspense)
		local crateY = 0 -- extra height (drop)
		local jolt = 0
		local jitter = 0
		local spin = 0
		local lidAngle = 0
		local crateYaw = 0
		local function poseCrate(dt: number)
			if not built or not built.Parent then
				return
			end
			jolt = math.max(0, jolt - dt * 5)
			spin += dt * 0.8
			local jx = (math.random() - 0.5) * jitter
			local jz = (math.random() - 0.5) * jitter
			local cf = at(jx, PEDESTAL_TOP - crateBottom + crateY - jolt * 0.35, jz)
				* CFrame.Angles(jolt * 0.12 + (math.random() - 0.5) * jitter * 0.3, crateYaw, jolt * -0.1 + (math.random() - 0.5) * jitter * 0.3)
			built:PivotTo(cf)
			if lid and lid.Parent then
				lid:PivotTo(cf * lidRel * CFrame.Angles(lidAngle, 0, 0))
			end
			if orbit and orbit.Parent then
				orbit:PivotTo(cf * orbitRel * CFrame.new(0, math.sin(spin * 2) * 0.2, 0) * CFrame.Angles(0, spin, 0))
			end
		end
		local lastPose = os.clock()
		local poseConn = RunService.RenderStepped:Connect(function()
			local now = os.clock()
			local dt = now - lastPose
			lastPose = now
			poseCrate(dt)
		end)
		table.insert(sessionConns, poseConn)

		makeCrate(startCrate)
		crateY = 26
		titleLabel.Visible = true

		-- hammer
		local hammer = buildHammer()
		hammer.Parent = dynFolder
		for _, d in hammer:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Accent") then
				d.Color = accent
			end
		end
		local hammerTheta = math.rad(25)
		local hammerHidden = true
		local function poseHammer()
			local pivotY = PEDESTAL_TOP + crateHeight + 1.3
			if hammerHidden then
				hammer:PivotTo(at(-14, pivotY + 40, 0))
			else
				hammer:PivotTo(at(-5, pivotY, -0.2) * CFrame.Angles(0, 0, hammerTheta))
			end
		end
		poseHammer()

		-- camera: frame crate + hammer
		local function crateShot(): CFrame
			local h = crateHeight + 6.5
			return frameBox(Vector3.new(-1.2, PEDESTAL_TOP + h / 2 - 0.4, 0), Vector3.new(12, h, 6), false)
		end
		camGoal = crateShot() * CFrame.new(0, 2, 6)
		camSnap = true
		-- the screen is still black here: give the engine a few frames to light the (far away) room and the
		-- tier folders that were just parented, so the player never sees the scene unlit
		do
			local warm = if sceneWarmed then 0.15 else 0.5
			sceneWarmed = true
			local frames, wt = 0, os.clock()
			while (frames < 6 or os.clock() - wt < warm) and not abortSession do
				RunService.RenderStepped:Wait()
				frames += 1
			end
		end
		fadeTo(1, 0.3)
		camGoal = crateShot()

		-- 1) DROP
		Theme.PlaySound("Whoosh", 0.55, 0.85)
		animate(0.55, function(u)
			crateY = 26 * (1 - u * u)
		end)
		crateY = 0
		jolt = 1
		shockwave(at(0, PEDESTAL_TOP + 0.05, 0), accent, 8, 0.5)
		burstParticles(at(0, PEDESTAL_TOP + 0.3, 0), Color3.fromRGB(215, 205, 190), 18, 12)
		Theme.PlaySound("Land", 0.7, 0.95)
		if ctx and ctx.Effects and ctx.Effects.Shake then
			ctx.Effects.Shake(0.25, 1.2)
		end
		if not waitFor(0.25) then
			return
		end

		-- hammer slides in
		hammerHidden = false
		local thetaFrom = math.rad(70)
		animate(0.25, function(u)
			hammerTheta = thetaFrom + (math.rad(25) - thetaFrom) * easeOutBack(u)
			poseHammer()
		end)

		-- 2) HAMMER HITS
		local hits = 0
		local isTouch = Theme.IsTouch()
		setHint(if isTouch then "TAP THE CRATE!" else "CLICK THE CRATE!", 0)
		tapCount = 0
		acceptTaps = true
		local lastTapAt = os.clock()
		while hits < HITS and not abortSession do
			-- wait for a tap (or AFK auto-hit)
			while tapCount <= 0 and not abortSession do
				if os.clock() - lastTapAt > IDLE_AUTO_HIT then
					tapCount = 1
					break
				end
				hintPulse.Scale = 1 + math.abs(math.sin(os.clock() * 5)) * 0.08
				hammerTheta = math.rad(25) + math.sin(os.clock() * 4) * math.rad(4)
				poseHammer()
				RunService.RenderStepped:Wait()
			end
			if abortSession then
				return
			end
			tapCount = math.max(0, tapCount - 1)
			lastTapAt = os.clock()
			hits += 1

			-- faster tapping = faster hammer (1x .. 2.8x); queued taps push it to the top
			local speed = math.clamp(0.55 / math.max(tapInterval, 0.05), 1, 2.8)
			if tapCount > 0 then
				speed = math.max(speed, 2.4)
			end
			local power = 1 + (speed - 1) / 0.9 -- 1..3 for effects

			-- wind-up + swing
			Theme.PlaySound("Swing", 0.5, 1.0 + speed * 0.12)
			local th0 = hammerTheta
			local windTo = math.rad(40 + 10 / speed)
			animate(0.1 / speed, function(u)
				hammerTheta = th0 + (windTo - th0) * u
				poseHammer()
			end)
			animate(0.12 / speed, function(u)
				hammerTheta = windTo + (math.rad(-90) - windTo) * (u * u)
				poseHammer()
			end)

			-- IMPACT
			jolt = 1
			local topCF = at(0, PEDESTAL_TOP + crateHeight, 0)
			impactSparks(topCF * CFrame.new(0, 0.2, -0.3), power + hits * 0.3)
			if ctx and ctx.Effects and ctx.Effects.Flash then
				ctx.Effects.Flash(Color3.fromRGB(255, 240, 200), 0.1 + power * 0.04, 0.12)
			end
			burstParticles(topCF, Color3.fromRGB(255, 230, 150), 14 + hits * 6, 16)
			burstParticles(topCF, accent, 10, 10)
			shockwave(topCF, Color3.new(1, 1, 1), 4 + hits, 0.3)
			Theme.PlaySound("HeavyHit", 0.75, 0.95 + hits * 0.08)
			Theme.PlaySound("Build", 0.5, 1 + hits * 0.05)
			if ctx and ctx.Effects and ctx.Effects.Shake then
				ctx.Effects.Shake(0.18 + hits * 0.04, 0.9 + hits * 0.35 + power * 0.25)
			end
			addCrack(2)
			if glow then
				glow.Color = accent
				glow.Brightness = 1.5 + hits * 1.5
				glow.Range = CRATE_SIZE * (3 + hits)
			end
			setHint(if hits < HITS then (if isTouch then "TAP THE CRATE!" else "CLICK THE CRATE!") else "", hits)
			if ctx and ctx.Juice and ctx.Juice.Pop then
				local vp = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720)
				local words = { "BONK!", "SMASH!", "CRACK!", "KABOOM!", "WHAM!", "POW!", "BOOM!", "KAPOW!" }
				pcall(ctx.Juice.Pop, words[hits] or "BONK!", Color3.fromRGB(255, 230, 120), {
					Size = 44,
					Pos = Vector2.new(vp.X * (0.5 + (math.random() - 0.5) * 0.2), vp.Y * 0.3),
					Force = true,
				})
			end

			-- UPGRADE on this hit? -> big celebration; taps are blocked until it's over
			local upId = upgradeAt[hits]
			if upId and Config.Crates[upId] then
				acceptTaps = false
				tapCount = 0
				setHint(nil)
				local fromName = curCrate.Name
				local newCrate = Config.Crates[upId]
				local newAccent = CrateModels.AccentColor(upId)

				-- hammer bounces back off the crate
				animate(0.16, function(u)
					hammerTheta = math.rad(-90) + (math.rad(35) - math.rad(-90)) * easeOutCubic(u)
					poseHammer()
				end)

				-- A) the old crate lifts off, spins faster and faster, glows in the new colour
				local riseTo = 3.2
				local tickNext = 0
				local tickN = 0
				animate(0.85, function(u)
					local e = u * u
					crateY = riseTo * easeOutCubic(u)
					crateYaw += (0.05 + e * 0.55)
					jitter = e * 0.35
					if glow then
						glow.Color = accent:Lerp(newAccent, u)
						glow.Brightness = 3 + e * 10
						glow.Range = CRATE_SIZE * (4 + e * 4)
					end
					setAccent(accent:Lerp(newAccent, u))
					if u >= tickNext then
						tickN += 1
						tickNext = u + math.max(0.06, 0.16 - u * 0.12)
						Theme.PlaySound("Tick", 0.55, 0.9 * 2 ^ (tickN * 1.5 / 12))
					end
				end)
				if abortSession then
					return
				end

				-- B) BOOM: white-out, the new crate appears in the light
				jitter = 0
				if ctx and ctx.Effects then
					if ctx.Effects.Flash then
						ctx.Effects.Flash(Color3.new(1, 1, 1), 0.85, 0.5)
					end
					if ctx.Effects.Shake then
						ctx.Effects.Shake(0.45, 2.6)
					end
				end
				local midCF = at(0, PEDESTAL_TOP + crateHeight / 2 + riseTo, 0)
				flashBall(midCF, Color3.new(1, 1, 1), 16, 0.5)
				flashBall(midCF, newAccent, 22, 0.8)
				makeCrate(newCrate)
				for _, d in hammer:GetDescendants() do
					if d:IsA("BasePart") and d:GetAttribute("Accent") then
						d.Color = newAccent
					end
				end
				impactSparks(midCF, 3)
				impactSparks(midCF * CFrame.Angles(math.pi, 0, 0), 3)
				burstParticles(midCF, newAccent, 70, 30)
				confetti3D(midCF, 120, { newAccent, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Pink })
				shockwave(at(0, PEDESTAL_TOP + 0.05, 0), newAccent, 16, 0.7)
				shockwave(midCF, COL_GOLD, 12, 0.6)
				if ctx and ctx.Effects and ctx.Effects.Confetti then
					ctx.Effects.Confetti(50, { newAccent, COL_GOLD, Color3.new(1, 1, 1) })
				end
				Theme.PlaySound("LevelUp", 0.9)
				Theme.PlaySound("Firework", 0.6)
				Theme.PlaySound("Unlock", 0.6, 1.1)
				Theme.PlaySound("Coins", 0.5, 1.2)
				local w1 = slamWord("CRATE UPGRADE!", COL_GOLD, 64, 0.3)
				local w2 = slamWord(string.upper(fromName) .. "  >  " .. string.upper(newCrate.Name), newAccent:Lerp(Color3.new(1, 1, 1), 0.2), 30, 0.41)
				if ctx and ctx.Juice and ctx.Juice.Pop then
					local vp = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720)
					local pops = { { "+1 TIER!", 0.22, 0.55 }, { "+", 0.78, 0.5 }, { "+", 0.3, 0.68 }, { "+", 0.7, 0.7 }, { "UPGRADED!", 0.75, 0.58 } }
					for i, pp in pops do
						task.delay(i * 0.08, function()
							pcall(ctx.Juice.Pop, pp[1], if i % 2 == 0 then COL_GOLD else newAccent:Lerp(Color3.new(1, 1, 1), 0.3), {
								Size = if #pp[1] > 1 then 40 else 54,
								Pos = Vector2.new(vp.X * pp[2], vp.Y * pp[3]),
								Force = true,
								Life = 1.3,
							})
						end)
					end
				end

				-- C) the new crate slams back down, spin settles
				animate(0.5, function(u)
					crateY = riseTo * (1 - u * u)
					crateYaw += 0.25 * (1 - u)
				end)
				crateY = 0
				crateYaw = 0
				jolt = 1
				shockwave(at(0, PEDESTAL_TOP + 0.05, 0), newAccent, 10, 0.5)
				burstParticles(at(0, PEDESTAL_TOP + 0.3, 0), Color3.fromRGB(215, 205, 190), 20, 12)
				Theme.PlaySound("Land", 0.8, 0.9)
				if ctx and ctx.Effects and ctx.Effects.Shake then
					ctx.Effects.Shake(0.3, 1.6)
				end
				if glow then
					glow.Brightness = 2 + hits * 1.5
				end
				animate(0.25, function(u)
					hammerTheta = math.rad(35) + (math.rad(25) - math.rad(35)) * u
					poseHammer()
				end)
				waitFor(0.7) -- let it sink in before the next hit is possible
				dropWord(w1)
				dropWord(w2)
				if abortSession then
					return
				end
				tapCount = 0
				lastTapInput = 0
				if hits < HITS then
					setHint(if isTouch then "TAP THE CRATE!" else "CLICK THE CRATE!", hits)
					acceptTaps = true
					lastTapAt = os.clock()
				end
			else
				-- hammer returns (a new tap cuts the return short -> rapid-fire bonking)
				if not waitFor(0.05 / speed) then
					return
				end
				local backDur = 0.24 / speed
				local tb = os.clock()
				while not abortSession do
					local u = math.clamp((os.clock() - tb) / backDur, 0, 1)
					hammerTheta = math.rad(-90) + (math.rad(25) - math.rad(-90)) * easeOutCubic(u)
					poseHammer()
					if u >= 1 or (tapCount > 0 and u > 0.35 and hits < HITS) then
						break
					end
					RunService.RenderStepped:Wait()
				end
			end
		end
		acceptTaps = false
		setHint(nil)
		if abortSession then
			return
		end

		-- hammer flies off
		local thFly = hammerTheta
		animate(0.25, function(u)
			hammerTheta = thFly + math.rad(60) * u
			poseHammer()
			hammer:PivotTo(hammer:GetPivot() * CFrame.new(0, u * 6, 0))
		end)
		hammer:Destroy()

		-- 2a) FAKE DROP (about every 5th big drop): looks like the crate's worst rarity, everything goes
		-- silent and dark, then the lid slams shut and the crate fights back. Never fakes a mutation.
		local fakeBait: any = nil
		if bigCutscene or gachaHost then
			bigDropCount += 1
			if bigDropCount >= nextFakeAt then
				local bait = lowestRarity(finalCrate)
				if bait and (bait.Order or 1) < order then
					fakeBait = bait
					bigDropCount = 0
					nextFakeAt = math.random(4, 6)
				end
			end
		end
		if fakeBait then
			local bc = rarityColor(fakeBait)
			local baitOrder = fakeBait.Order or 1
			local topFake = at(0, PEDESTAL_TOP + crateHeight * 0.8, 0)
			setAccent(bc)
			animate(0.3, function(u)
				lidAngle = math.rad(70) * easeOutBack(u)
			end)
			burstParticles(topFake, bc, 24, 14)
			shockwave(at(0, PEDESTAL_TOP + 0.1, 0), bc, 10, 0.5)
			playRevealSound(baitOrder, 0.6)
			Theme.PlaySound("CrateOpen", 0.6, 1.0)
			titleLabel.Visible = true
			titleLabel.Text = string.upper(fakeBait.Name or "COMMON")
			titleLabel.TextColor3 = bc
			local meh = slamWord(string.upper(fakeBait.Name or "COMMON") .. "...", bc, 40, 0.3, true)
			if not waitFor(1.4) then
				return
			end
			-- silence: the music and the lights die
			Theme.PlaySound("Denied", 0.5, 0.55)
			setFakeMusicCut(true)
			setRoomDim(0.02, 0.08)
			titleLabel.Visible = false
			dropWord(meh)
			if not waitFor(0.9) then
				return
			end
			-- BANG: the lid slams shut, the crate cracks and shakes, it's not over
			animate(0.1, function(u)
				lidAngle = math.rad(70) * (1 - u)
			end)
			lidAngle = 0
			setFakeMusicCut(false)
			jolt = 1
			jitter = 0.35
			addCrack(2)
			setRoomDim(0.7, 0.1)
			flashBall(topFake, COL_GOLD, 9, 0.35)
			Theme.PlaySound("HeavyHit", 0.9, 0.6)
			Theme.PlaySound("Boom", 0.8, 0.5)
			if ctx and ctx.Effects and ctx.Effects.Shake then
				ctx.Effects.Shake(0.35, 2.2)
			end
			local waitWord = slamWord("WAIT...!", COL_GOLD, 64, 0.42)
			if not waitFor(0.9) then
				return
			end
			dropWord(waitWord)
			jitter = 0.12
		end

		-- 2b) GACHA: everything bursts out of this very crate, blows the studio apart and the camera follows.
		-- That scene has its own words, reveal, name and stars, so nothing else is shown after it.
		if gachaHost then
			titleLabel.Visible = false
			addCrack(4)
			local cracksOn: { BasePart } = {}
			for _, d in built:GetDescendants() do
				if d:IsA("BasePart") and d:GetAttribute("Crack") then
					table.insert(cracksOn, d)
				end
			end
			local TT = GachaScene.Times
			local flight = GachaScene.ThemeFor(finalCrate.Id)
			gachaHost.Cam, gachaHost.Fov = camCF, FOV
			local opened = false
			local roomColor: Color3? = nil
			gachaHost.OnFrame = function(t: number, magic: Color3)
				local charge = math.clamp((t - TT.CHARGE) / (TT.LAUNCH - TT.CHARGE), 0, 1)
				local launched = t >= TT.LAUNCH
				crateY = 0.5 * charge
				jitter = if launched then 0.12 else 0.05 + charge * 0.35
				lidAngle = if launched then math.rad(125) * easeOutBack(math.clamp((t - TT.LAUNCH) / 0.25, 0, 1)) else 0
				-- the whole room takes the colour of the magic
				local col = accent:Lerp(magic, math.clamp((t - TT.CHARGE) / 0.4, 0, 1))
				if col ~= roomColor then
					roomColor = col
					setAccent(col)
				end
				for _, p in cracksOn do
					p.Color = magic:Lerp(Color3.new(1, 1, 1), 0.35)
				end
				if glow then
					glow.Color = magic
					glow.Brightness = 3 + charge * 9
				end
				if launched and not opened then
					opened = true
					CrateModels.ShowInner(built)
				end
				if t >= TT.IMPACT and built.Parent then
					built.Parent = nil -- the influencer lands where the crate stood
				end
				if flight and flight.Crate == false then
					built.Parent = if t >= TT.LAUNCH then nil else dynFolder
				end
				blastRoom(t - TT.LAUNCH)
				hideStage(flight ~= nil and flight.Floor == false and launched and t < TT.IMPACT)
			end
			if againCrate then
				local price = tonumber(againCrate.Price) or 0
				local canAfford = (tonumber(snap and snap.Cash) or 0) >= price
				gachaHost.Again = {
					Text = againText(price, canAfford),
					CanUse = canAfford,
					Use = function()
						Theme.PlaySound("Purchase", 0.5)
						openAgain()
					end,
				}
			end
			if GachaScene.Play(tostring(result.Id), gachaHost) then
				setRoomDim(0.45, 1.5)
				fader.BackgroundTransparency = 0 -- hidden with the rest of the screen until the cutscene ends
				while GachaScene.IsPlaying() do
					RunService.RenderStepped:Wait()
				end
				restoreRoom()
				built:Destroy()
				poseConn:Disconnect()
				if gachaHost.Failed then
					error("gacha scene broke") -- the player still gets a note about the drop
				end
				return -- black until the session ends or the next crate starts
			end
			-- the cutscene can't run right now (e.g. a server moment): the normal reveal takes over
			gachaHost.Stage.Folder:Destroy()
			gachaHost.Gui:Destroy()
			jitter = 0
			crateY = 0
		end

		-- 2c) small rarities: each one gets its own little opener
		if not bigCutscene then
			if order <= 1 then
				-- Common: a lazy wobble, nothing special
				animate(0.45, function(u)
					crateYaw = math.sin(u * math.pi * 3) * 0.12 * (1 - u)
				end)
				crateYaw = 0
			elseif order == 2 then
				-- Uncommon: two happy hops
				for hop = 1, 2 do
					animate(0.28, function(u)
						crateY = math.sin(u * math.pi) * 1.3
					end)
					crateY = 0
					jolt = 0.6
					burstParticles(at(0, PEDESTAL_TOP + 0.2, 0), rc, 14, 10)
					Theme.PlaySound("Land", 0.4, 1.2 + hop * 0.15)
				end
			elseif order == 3 then
				-- Rare: blue beam, the crate floats up and spins once
				lightPillar(at(0, PEDESTAL_TOP, 0).Position, rc, 44, 5, 1.3)
				Theme.PlaySound("Whoosh", 0.5, 1.2)
				animate(0.6, function(u)
					crateY = math.sin(u * math.pi) * 2.2
					crateYaw = easeOutCubic(u) * math.pi * 2
				end)
				crateY = 0
				crateYaw = 0
				jolt = 1
				shockwave(at(0, PEDESTAL_TOP + 0.1, 0), rc, 9, 0.45)
			else
				-- Epic: lights drop, three lightning strikes into the crate
				setRoomDim(0.45, 0.2)
				jitter = 0.12
				Theme.PlaySound("BeamCharge", 0.5)
				for b = 1, 3 do
					if not waitFor(0.24) then
						return
					end
					lightningBolt(at((math.random() - 0.5) * 10, 44, (math.random() - 0.5) * 6).Position, at(0, PEDESTAL_TOP + crateHeight, 0).Position, rc)
					Theme.PlaySound("Zap", 0.6, 0.9 + b * 0.1)
					if ctx and ctx.Effects and ctx.Effects.Flash then
						ctx.Effects.Flash(rc, 0.2, 0.15)
					end
					jolt = 0.8
				end
				jitter = 0
				setRoomDim(1, 0.2)
			end
		end

		-- 3) SUSPENSE (Legendary+): dim, hum, drumroll, words slam in and fall out.
		-- Every big rarity has its own mood: Legendary gold pillars + drumroll, Mythic red alarm + heartbeat,
		-- Godly heavenly rays + floating crate + rising chimes, Secret total blackout + glitches.
		local godRays: Folder? = nil
		if bigCutscene then
			setRoomDim(if order >= 8 then 0.02 elseif order == 7 then 0.4 elseif order == 6 then 0.12 else 0.25, 0.6)
			if order == 5 then
				for _, off in { { -4, -3 }, { 4, -3 }, { -4, 3 }, { 4, 3 } } do
					lightPillar(at(off[1], PEDESTAL_TOP, off[2]).Position, COL_GOLD, 44, 1.4, 3)
				end
			elseif order == 7 then
				local f = Instance.new("Folder")
				f.Name = "GodRays"
				f.Parent = dynFolder
				godRays = f
				local target = at(0, PEDESTAL_TOP + 2, 0).Position
				for i = 1, 7 do
					local a = i / 7 * math.pi * 2
					local top = at(math.cos(a) * 9, 44, math.sin(a) * 6 + 2).Position
					local len = (top - target).Magnitude
					local ray = makePart(f, "GodRay", Enum.PartType.Block, Vector3.new(1.6, 0.1, len), CFrame.lookAt((top + target) / 2, target), Color3.fromRGB(255, 246, 200), Enum.Material.Neon, 1)
					TweenService:Create(ray, TweenInfo.new(1.2), { Transparency = 0.72 }):Play()
				end
				Theme.PlaySound("Summon", 0.5, 1.1)
			end
			titleLabel.Visible = false
			local hum = SoundsLib.Play("CrateHum", { Volume = 0.55, Pitch = 0.55, Duration = 9 })
			if typeof(hum) == "Instance" and hum:IsA("Sound") then
				tensionSound = hum
				TweenService:Create(hum, TweenInfo.new(6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { PlaybackSpeed = 1.6 }):Play()
			end
			local h = crateHeight + 3
			local closeShot = frameBox(Vector3.new(0, PEDESTAL_TOP + h / 2, 0), Vector3.new(7, h, 5), false)
			camGoal = closeShot
			local words = HYPE_WORDS[math.clamp(order, 5, 8)] or HYPE_WORDS[5]
			local prev: TextLabel? = nil
			local beatGap = 0.62
			-- drumroll in the background
			local rollStop = false
			task.spawn(function()
				local gap = 0.2
				local i = 0
				while not rollStop and not abortSession do
					i += 1
					if order == 6 then
						-- Mythic: heartbeat that speeds up + red alarm blink
						Theme.PlaySound("HeavyHit", 0.5, 0.45)
						task.wait(0.14)
						Theme.PlaySound("HeavyHit", 0.4, 0.4)
						setAccent(if i % 2 == 0 then rc else Color3.fromRGB(60, 0, 10))
						if i % 3 == 0 then
							Theme.PlaySound("AlarmBeep", 0.25, 0.8)
						end
						task.wait(math.max(0.25, 0.75 - i * 0.03))
					elseif order == 7 then
						-- Godly: rising chimes
						Theme.PlaySound("Notify", 0.3, 0.7 + (i % 12) * 0.06)
						task.wait(0.3)
					elseif order >= 8 then
						-- Secret: no drumroll, just glitches in the dark
						Theme.PlaySound("Zap", 0.3, 0.5 + math.random() * 0.6)
						setRoomDim(math.random() * 0.12, 0)
						task.wait(0.18 + math.random() * 0.35)
					else
						Theme.PlaySound("Tick", 0.35, 0.8 + math.min(i, 40) * 0.02)
						task.wait(gap)
						gap = math.max(0.05, gap * 0.95)
					end
				end
			end)
			if not waitFor(0.7) then
				rollStop = true
				return
			end
			for i, w in words do
				if prev then
					dropWord(prev)
				end
				local col = HYPE_COLORS[((i - 1) % #HYPE_COLORS) + 1]
				if order >= 8 then
					col = if i % 2 == 0 then Color3.new(1, 1, 1) else rc
				elseif order == 6 then
					col = Color3.fromRGB(255, 60 + i * 25, 60)
				end
				prev = slamWord(w, col, 64 + i * 4, 0.42)
				if order >= 8 and prev then
					-- glitch: the word jumps around for a moment
					local wl = prev :: TextLabel
					task.spawn(function()
						for _ = 1, 4 do
							if not wl.Parent then
								break
							end
							wl.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.06, 0.42 + (math.random() - 0.5) * 0.04)
							wl.TextTransparency = if math.random() < 0.3 then 0.6 else 0
							task.wait(0.05)
						end
						if wl.Parent then
							wl.Position = UDim2.fromScale(0.5, 0.42)
							wl.TextTransparency = 0
						end
					end)
				elseif order == 7 then
					crateY = 0.5 * i -- the crate floats up toward the light
				end
				jitter = 0.08 + i * 0.05
				jolt = 0.6
				if glow then
					glow.Color = col
					glow.Brightness = 3 + i
				end
				setAccent(col)
				Theme.PlaySound("Boom", 0.55, 0.9 + i * 0.05)
				Theme.PlaySound("HeavyHit", 0.4, 1.2 + i * 0.06)
				if ctx and ctx.Effects and ctx.Effects.Shake then
					ctx.Effects.Shake(0.2, 0.8 + i * 0.25)
				end
				if not waitFor(beatGap) then
					rollStop = true
					return
				end
			end
			if prev then
				dropWord(prev)
			end
			if not waitFor(0.35) then
				rollStop = true
				return
			end
			-- rarity name, letter by letter; every letter waves on its own, then "!"
			setAccent(rc)
			local rarName = string.upper(r.Name or "LEGENDARY")
			local nLetters = utf8.len(rarName) or #rarName
			local spelled = newSpelled(nLetters + 1, 0.38)
			local li = 0
			for _, code in utf8.codes(rarName) do
				li += 1
				spellAdd(spelled, utf8.char(code), rc)
				jitter = 0.1 + li * 0.04
				jolt = 0.35
				-- every next letter is clearly higher: +2 semitones per letter (a rising scale)
				local step = 2 ^ ((li - 1) * 2 / 12)
				Theme.PlaySound("HeavyHit", 0.45, 0.8 * step)
				Theme.PlaySound("Tick", 0.6, 0.9 * step)
				Theme.PlaySound("Notify", 0.35, 0.8 * step)
				if ctx and ctx.Effects and ctx.Effects.Shake then
					ctx.Effects.Shake(0.12, 0.6 + li * 0.12)
				end
				if not waitFor(0.2) then
					rollStop = true
					return
				end
			end
			if not waitFor(0.15) then
				rollStop = true
				return
			end
			spellAdd(spelled, "!", COL_GOLD)
			Theme.PlaySound("Notify", 0.5, 0.8 * 2 ^ (nLetters * 2 / 12))
			jitter = 0.45
			Theme.PlaySound("WinEpic", 0.7)
			Theme.PlaySound("Boom", 0.8, 0.7)
			if ctx and ctx.Effects then
				if ctx.Effects.Flash then
					ctx.Effects.Flash(rc, 0.35, 0.35)
				end
				if ctx.Effects.Shake then
					ctx.Effects.Shake(0.35, 2.2)
				end
			end
			if not waitFor(0.85) then
				rollStop = true
				return
			end
			-- real odds
			local chance = CrateOpening.Chance(finalCrate, result.Id or "", result.Mutation, tonumber(result.Luck))
			if chance > 0 then
				-- odds of THIS influencer (with this mutation) from the crate it came out of
				oddsLabel.Text = string.upper(CrateOpening.OddsText(chance) .. " in " .. (finalCrate.Name or "this crate"))
				oddsLabel.Visible = true
				local sc = oddsLabel:FindFirstChildOfClass("UIScale")
				if sc then
					sc.Scale = 2.4
					Theme.Tween(sc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				end
				Theme.PlaySound("Announce", 0.7, 0.9)
				Theme.PlaySound("Boom", 0.7, 0.6)
			end
			local mut = Theme.Mutation(result.Mutation)
			if mut and mut.Name ~= "Normal" then
				if not waitFor(0.6) then
					rollStop = true
					return
				end
				slamWord(string.format("+ %s MUTATION (%dx)", string.upper(mut.Name), mut.Mult or 1), mut.Color or COL_GOLD, 30, 0.66, true)
				Theme.PlaySound("WinRare", 0.6, 1.1)
			end
			-- long breath: silence before the reveal
			rollStop = true
			if not waitFor(0.9) then
				return
			end
			if tensionSound then
				(tensionSound :: Sound):Stop()
				tensionSound = nil
			end
			jitter = 0.9
			if not waitFor(0.6) then
				return
			end
			-- letters blow apart
			spellExplode(spelled)
			Theme.PlaySound("Explosion", 0.6, 1.2)
			Theme.PlaySound("Boom", 0.9, 0.6)
			if ctx and ctx.Effects then
				if ctx.Effects.Flash then
					ctx.Effects.Flash(Color3.new(1, 1, 1), 0.5, 0.3)
				end
				if ctx.Effects.Shake then
					ctx.Effects.Shake(0.4, 2.6)
				end
			end
			oddsLabel.Visible = false
			for _, ch in wordLayer:GetChildren() do
				if ch:IsA("TextLabel") and ch ~= oddsLabel then
					dropWord(ch)
				end
			end
			jitter = 0
			crateY = 0
			if godRays then
				(godRays :: Folder):Destroy()
				godRays = nil
			end
			if order >= 8 then
				implosion(at(0, PEDESTAL_TOP + crateHeight * 0.5, 0), rc, 26, 0.45)
				Theme.PlaySound("BeamCharge", 0.6, 0.6)
				waitFor(0.45)
			end
			setRoomDim(1, 0.25)
		end

		-- per-rarity flourish: small rarities at the open, big ones when the silhouette transforms
		local function rarityFlourish(center: Vector3)
			if order <= 1 then
				burstParticles(CFrame.new(center), Color3.fromRGB(170, 160, 145), 22, 6)
			elseif order == 2 then
				task.delay(0.12, function()
					if not abortSession and dynFolder.Parent then
						shockwave(at(0, PEDESTAL_TOP + 0.15, 0), rc, 11, 0.5)
					end
				end)
			elseif order == 3 then
				lightPillar(at(0, PEDESTAL_TOP, -2.2).Position, rc, 44, 4, 1.4)
			elseif order == 4 then
				for _ = 1, 2 do
					lightningBolt(at((math.random() - 0.5) * 12, 44, (math.random() - 0.5) * 6).Position, center, rc)
				end
				Theme.PlaySound("Zap", 0.6, 1.1)
			elseif order == 5 then
				confetti3D(CFrame.new(center), 80, { COL_GOLD, Color3.fromRGB(255, 240, 160), Color3.fromRGB(255, 170, 30) })
				for _, off in { { -5, -4 }, { 5, -4 }, { -5, 2 }, { 5, 2 } } do
					lightPillar(at(off[1], PEDESTAL_TOP, off[2]).Position, COL_GOLD, 44, 1.6, 2)
				end
				Theme.PlaySound("Coins", 0.6, 1.0)
			elseif order == 6 then
				ringOfFire(at(0, PEDESTAL_TOP, -2.2), 6)
				Theme.PlaySound("Explosion", 0.5, 0.9)
			elseif order == 7 then
				sunburst(at(0, PEDESTAL_TOP + 4, 1.5), Color3.fromRGB(255, 240, 170), 14, 16, 2.6)
				Theme.PlaySound("LevelUp", 0.5, 1.0)
			else
				sunburst(at(0, PEDESTAL_TOP + 4, 1.5), rc, 10, 18, 2.2)
				shockwave(at(0, PEDESTAL_TOP + 0.2, -2.2), Color3.new(1, 1, 1), 30, 0.9)
				Theme.PlaySound("Explosion", 0.7, 0.7)
			end
		end

		-- 4) OPEN + REVEAL
		CrateModels.ShowInner(built)
		local topCF = at(0, PEDESTAL_TOP + crateHeight * 0.8, 0)
		flashBall(topCF, rc, 8 + order * 1.8, 0.5)
		shockwave(at(0, PEDESTAL_TOP + 0.1, 0), rc, 12 + order * 2, 0.7)
		if order >= 5 then
			task.delay(0.15, function()
				if not abortSession and dynFolder.Parent then
					shockwave(at(0, PEDESTAL_TOP + 0.2, 0), COL_GOLD, 18 + order * 2, 0.85)
				end
			end)
		end
		burstParticles(topCF, rc, 28 + order * 12, 22 + order * 2)
		if order >= 4 then
			confetti3D(topCF, 55 + order * 16, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Pink })
		end
		setAccent(rc)
		if ctx and ctx.Effects then
			if order >= 5 and ctx.Effects.Confetti then
				ctx.Effects.Confetti(if bigCutscene then 70 else 42, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Cyan })
			end
			if ctx.Effects.Flash then
				ctx.Effects.Flash(rc, if order >= 5 then 0.6 else 0.25, 0.45)
			end
			if ctx.Effects.Shake then
				ctx.Effects.Shake(0.4 + math.max(0, order - 4) * 0.15, 1.1 + math.max(0, order - 4) * 0.4)
			end
		end
		if not bigCutscene then
			playRevealSound(order, 0.75)
		end
		Theme.PlaySound("CrateOpen", 0.6, 1.0)
		if not bigCutscene then
			rarityFlourish(topCF.Position)
		end

		-- wait (briefly) for the figure model
		local waited = 0
		while not figure and waited < 1.5 and not abortSession do
			waited += RunService.RenderStepped:Wait()
		end

		-- lid blasts open, crate slides back and fades, influencer jumps out to the front
		local figTarget = at(0, PEDESTAL_TOP, -2.2)
		local figBottom = 0
		local figSize = Vector3.new(3, 6, 2)
		if figure then
			local fig = figure :: Model
			fig:PivotTo(figTarget)
			local c0, s0 = boxOf(fig)
			figBottom = (c0.Y - s0.Y / 2) - PEDESTAL_TOP
			figSize = s0
			fig:PivotTo(at(0, PEDESTAL_TOP + crateHeight * 0.3, 0))
		end
		local silhouette: Highlight? = nil
		if bigCutscene and figure then
			silhouette = makeSilhouette(figure :: Model, rc)
		end
		local heroCenter = Vector3.new(0, PEDESTAL_TOP + figSize.Y / 2, -2.2)
		camGoal = frameBox(heroCenter, Vector3.new(math.max(figSize.X, 4), math.max(figSize.Y, 4) + 0.6, math.max(figSize.Z, 2)), true)
		titleLabel.Visible = true
		titleLabel.Text = string.upper(r.Name or "")
		titleLabel.TextColor3 = rc

		local cardShown = false
		animate(0.75, function(u)
			lidAngle = math.rad(125) * easeOutBack(math.clamp(u / 0.4, 0, 1))
			local backA = math.clamp((u - 0.25) / 0.75, 0, 1)
			if built and built.Parent then
				setModelTransparency(built, backA)
			end
			if figure and (figure :: Model).Parent then
				local walkA = easeOutCubic(u)
				local arcY = math.sin(u * math.pi) * 3
				local spinA = (1 - walkA) * math.pi * 2
				local y = PEDESTAL_TOP + crateHeight * 0.3 * (1 - walkA) + arcY - figBottom * walkA
				;(figure :: Model):PivotTo(at(0, y, -2.2 * walkA) * CFrame.Angles(0, spinA, 0))
			end
			if u > 0.5 and not cardShown and not bigCutscene then
				cardShown = true
				showResultCard(finalCrate, result, isNew)
			end
		end)

		-- Legendary+: the black silhouette stands there, its name pops in piece by piece, then it transforms
		if bigCutscene and not abortSession then
			titleLabel.Visible = false
			local inf = Config.Influencers[result.Id or ""]
			local pieces, spaced = namePieces(inf and inf.Name or "???")
			local line = newNameLine(0.74, spaced)
			if not waitFor(0.45) then
				return
			end
			for i, piece in pieces do
				nameLineAdd(line, piece, Color3.new(1, 1, 1):Lerp(rc, 0.35), i)
				Theme.PlaySound("HeavyHit", 0.55, 0.85 + i * 0.1)
				Theme.PlaySound("Boom", 0.5, 0.8 + i * 0.08)
				if ctx and ctx.Effects and ctx.Effects.Shake then
					ctx.Effects.Shake(0.15, 0.8 + i * 0.3)
				end
				if not waitFor(0.5) then
					return
				end
			end
			if not waitFor(0.35) then
				return
			end
			-- TRANSFORM
			if silhouette then
				local hl = silhouette :: Highlight
				hl.FillColor = Color3.new(1, 1, 1)
				TweenService:Create(hl, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					FillTransparency = 1,
					OutlineTransparency = 1,
				}):Play()
				Debris:AddItem(hl, 0.5)
			end
			local figCF = at(0, PEDESTAL_TOP + figSize.Y / 2, -2.2)
			flashBall(figCF, Color3.new(1, 1, 1), math.max(figSize.Y, 5) * 1.8, 0.45)
			shockwave(at(0, PEDESTAL_TOP + 0.2, -2.2), rc, 22, 0.8)
			burstParticles(figCF, rc, 60, 26)
			confetti3D(figCF, 120, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Cyan })
			if ctx and ctx.Effects then
				if ctx.Effects.Flash then
					ctx.Effects.Flash(Color3.new(1, 1, 1), 0.75, 0.5)
				end
				if ctx.Effects.Confetti then
					ctx.Effects.Confetti(80, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Pink })
				end
				if ctx.Effects.Shake then
					ctx.Effects.Shake(0.5, 2.4)
				end
			end
			playRevealSound(order, 0.8)
			Theme.PlaySound("Firework", 0.6)
			rarityFlourish(figCF.Position)
			for _, lbl in line:GetChildren() do
				if lbl:IsA("TextLabel") then
					Theme.Tween(lbl, 0.4, { TextTransparency = 1 })
				end
			end
			Debris:AddItem(line, 0.5)
			titleLabel.Visible = true
			if not waitFor(0.25) then
				return
			end
		end
		if not cardShown then
			showResultCard(finalCrate, result, isNew)
		end
		if built and built.Parent then
			built:Destroy()
		end
		if order >= 4 then
			Theme.PlaySound("Coins", 0.5, 1.2)
		end

		-- DUPLICATE: the copy merges into the one you already own (+1★ progress)
		local dupe = result.Dupe
		if type(dupe) == "table" and not abortSession then
			if waitFor(0.35) then
				local starCol = Config.Stars.Color
				local word
				if (tonumber(dupe.OverflowCash) or 0) > 0 then
					word = "MAX ★! +" .. Theme.Money(tonumber(dupe.OverflowCash) or 0)
				elseif dupe.StarUp then
					word = string.format("DUPLICATE! %d★ → %d★", tonumber(dupe.StarsBefore) or 1, tonumber(dupe.Stars) or 1)
				else
					word = string.format("DUPLICATE! +1 (%d/%d to %d★)", tonumber(dupe.Progress) or 0, tonumber(dupe.Need) or 0, (tonumber(dupe.Stars) or 1) + 1)
				end
				slamWord(word, starCol, 30, 0.2, true)
				if dupe.StarUp or (tonumber(dupe.OverflowCash) or 0) > 0 then
					slamWord(Config.StarText(tonumber(dupe.Stars) or 1) .. "  x" .. tostring(Config.Stars.Mult[tonumber(dupe.Stars) or 1] or 1) .. " INCOME", starCol, 24, 0.28, true)
					Theme.PlaySound("WinRare", 0.6, 1.25)
					if ctx and ctx.Effects and ctx.Effects.Confetti then
						ctx.Effects.Confetti(40, { starCol, Color3.new(1, 1, 1) })
					end
				else
					Theme.PlaySound("Coins", 0.5, 1.4)
				end
			end
		end

		-- showcase until OK / OPEN AGAIN
		acceptContinue = false
		continueRequested = false
		againRequested = false
		local t0 = os.clock()
		local enabled = false
		while not abortSession and not continueRequested do
			local t = os.clock() - t0
			if not enabled and t >= 0.6 then
				enabled = true
				acceptContinue = true
				againAvailable = setContinueEnabled(true, againCrate)
			end
			if figure and (figure :: Model).Parent then
				local bob = math.sin(t * 3.6) * 0.08
				local yaw = math.sin(t * 1.4) * math.rad(16)
				;(figure :: Model):PivotTo(at(0, PEDESTAL_TOP - figBottom + bob, -2.2) * CFrame.Angles(0, yaw, 0))
			end
			RunService.RenderStepped:Wait()
		end
		acceptContinue = false
		againAvailable = false
		setContinueEnabled(false)
		poseConn:Disconnect()
		if againRequested and againCrate and not abortSession then
			openAgain()
		end
		if not abortSession then
			Theme.Tween(resultCard, 0.2, { Position = UDim2.new(0.5, 0, 1, 160) })
			fadeTo(0, 0.25)
		end
		titleLabel.Visible = false
		clearWords()
	end
	------------------------------------------------------------------

	fader.BackgroundTransparency = 1
	Theme.Tween(fader, 0.18, { BackgroundTransparency = 0 })
	waitFor(0.18)
	if not abortSession then
		SceneLight.Begin("Room") -- behind the black screen
		setRoomDim(1, 0)
	end

	local okSession, errSession = pcall(function()
		local cur: Entry? = firstEntry
		while cur and not abortSession do
			local okOne, errOne = pcall(playOne, cur)
			if not okOne then
				warn("[CrateOpening] scene error:", errOne)
				local res = cur.result or {}
				local inf = Config.Influencers[res.Id or ""]
				if ctx and type(ctx.Toast) == "function" and inf then
					ctx.Toast("Opened: " .. inf.Name .. "!", nil, 4)
				end
			end
			if abortSession then
				break
			end
			cur = table.remove(queue, 1)
			if not cur and pendingAgain then
				-- wait (briefly) for the re-bought crate; no cash / error -> just leave the scene
				local tw = os.clock()
				while #queue == 0 and os.clock() - tw < 3 and not abortSession do
					RunService.RenderStepped:Wait()
				end
				cur = table.remove(queue, 1)
			end
			pendingAgain = false
		end
	end)
	if not okSession then
		warn("[CrateOpening] session error:", errSession)
	end

	if not abortSession then
		-- fade back into the game
		fader.BackgroundTransparency = 0
		local c = workspace.CurrentCamera
		pcall(function()
			RunService:UnbindFromRenderStep("CrateSceneCamera")
		end)
		if c then
			c.CameraType = if prevCamType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else prevCamType
			c.FieldOfView = if type(prevCamFOV) == "number" and prevCamFOV > 10 then prevCamFOV else 70
			c.CFrame = prevCamCF
		end
		SceneLight.End("Room")
		waitFor(0.2) -- still black: the map gets its light back
		for obj, wasVisible in savedHud do
			if obj and obj.Parent then
				obj.Visible = wasVisible
			end
		end
		resultCard.Visible = false
		titleLabel.Visible = false
		Theme.Tween(fader, 0.3, { BackgroundTransparency = 1 })
		waitFor(0.3)
	end
	restoreAndCleanup()
end

function CrateOpening.Play(crateId: string, result: any, reelIds: { string }?, padPos: Vector3?)
	local entry: Entry = {
		crateId = crateId,
		result = result,
		reelIds = reelIds,
		padPos = if typeof(padPos) == "Vector3" then padPos else nil,
	}
	if busy then
		table.insert(queue, entry)
		return
	end
	task.spawn(runSession, entry)
end

----------------------------------------------------------------------
-- Init
----------------------------------------------------------------------
function CrateOpening.Init(c: any)
	ctx = c

	local old = workspace:FindFirstChild("LocalCrateReveal")
	if old then
		old:Destroy()
	end
	local f = workspace:FindFirstChild("LocalCrateScene")
	if not f then
		f = Instance.new("Folder")
		f.Name = "LocalCrateScene"
		f.Parent = workspace
	end
	sceneFolder = Instance.new("Folder")
	sceneFolder.Name = "Room"
	sceneFolder.Parent = f
	dynFolder = Instance.new("Folder")
	dynFolder.Name = "Dyn"
	dynFolder.Parent = f
	-- pre-build the studio once so opening a crate never hitches
	task.defer(function()
		local ok, err = pcall(buildRoom)
		if not ok then
			warn("[CrateOpening] room build failed:", err)
		end
	end)

	overlayRoot = Theme.new("Frame", {
		Name = "CrateSceneOverlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = false,
		ZIndex = 40,
		Parent = ctx.Gui,
	})

	-- full-screen tap target: any tap/click = hammer hit (big target for kids on tablets)
	tapCatcher = Theme.new("TextButton", {
		Name = "TapCatcher",
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 41,
		Parent = overlayRoot,
	})

	dimmer = Theme.new("Frame", {
		Name = "Dimmer",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Active = false,
		ZIndex = 42,
		Parent = overlayRoot,
	})
	Theme.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.6),
			NumberSequenceKeypoint.new(0.7, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = dimmer,
	})

	titleLabel = Theme.Label({
		Name = "CrateTitle",
		Text = "",
		TextSize = 34,
		TextScaled = true,
		TextColor3 = COL_GOLD,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 40),
		Size = UDim2.fromOffset(520, 48),
		Visible = false,
		ZIndex = 50,
		Parent = overlayRoot,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 34, MinTextSize = 12, Parent = titleLabel })
	titleScale = Theme.AutoScale(titleLabel, 540, 120)

	-- tap hint + 3 pips
	hintFrame = Theme.new("Frame", {
		Name = "TapHint",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -26),
		Size = UDim2.fromOffset(420, 78),
		Visible = false,
		Active = false,
		ZIndex = 50,
		Parent = overlayRoot,
	})
	Theme.AutoScale(hintFrame, 440, 140)
	hintLabel = Theme.Label({
		Text = "TAP THE CRATE!",
		TextSize = 34,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		Size = UDim2.new(1, 0, 0, 42),
		ZIndex = 51,
		Parent = hintFrame,
	})
	hintPulse = Theme.new("UIScale", { Parent = hintLabel })
	local pipRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 24),
		ZIndex = 51,
		Parent = hintFrame,
	})
	Theme.List(pipRow, 10, true, Enum.HorizontalAlignment.Center)
	for i = 1, HITS do
		local pip = Theme.new("Frame", {
			BackgroundColor3 = Color3.fromRGB(60, 56, 90),
			Size = UDim2.fromOffset(22, 22),
			LayoutOrder = i,
			ZIndex = 52,
			Parent = pipRow,
		})
		Theme.Corner(pip, 11)
		Theme.Stroke(pip, Color3.fromRGB(16, 10, 30), 2.5)
		table.insert(hintPips, pip)
	end

	-- word layer (suspense words + "1 in N")
	wordLayer = Theme.new("Frame", {
		Name = "Words",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Active = false,
		ZIndex = 52,
		Parent = overlayRoot,
	})
	Theme.AutoScale(wordLayer, nil, nil)
	oddsLabel = Theme.Label({
		Name = "Odds",
		Text = "",
		TextSize = 44,
		TextColor3 = COL_GOLD,
		TextStrokeTransparency = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -20, 0, 56),
		TextScaled = true,
		Visible = false,
		ZIndex = 53,
		Parent = wordLayer,
	})
	Theme.new("UITextSizeConstraint", { MaxTextSize = 44, MinTextSize = 12, Parent = oddsLabel })
	Theme.new("UIScale", { Parent = oddsLabel })

	-- result card (slides up at the bottom)
	resultCard = Theme.new("Frame", {
		Name = "ResultCard",
		BackgroundColor3 = COL_DARK_CARD,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 160),
		Size = UDim2.fromOffset(490, 108),
		Visible = false,
		Active = false,
		ZIndex = 55,
		Parent = overlayRoot,
	})
	Theme.Corner(resultCard, 16)
	resultStroke = Theme.Stroke(resultCard, COL_GOLD, 3.5)
	Theme.Gradient(resultCard, COL_DARK_CARD2, COL_DARK_CARD, 90)
	resultScale = Theme.AutoScale(resultCard, 510, 200)
	resultBody = Theme.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 56,
		Parent = resultCard,
	})

	btnRow = Theme.new("Frame", {
		Name = "ButtonRow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(540, 46),
		Visible = false,
		ZIndex = 58,
		Parent = overlayRoot,
	})
	Theme.AutoScale(btnRow, 560, 60)
	continueBtn = Theme.Button({
		Name = "ContinueButton",
		Text = "OK",
		Color = Theme.Colors.Green,
		TextColor = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(250, 46),
		TextSize = 18,
		Radius = 12,
		StrokeThickness = 3,
		ZIndex = 59,
		Parent = btnRow,
	})
	againBtn = Theme.Button({
		Name = "OpenAgainButton",
		Text = "OPEN AGAIN",
		Color = Theme.Colors.Orange,
		TextColor = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, -6, 0, 0),
		Size = UDim2.fromOffset(250, 46),
		TextSize = 18,
		Radius = 12,
		StrokeThickness = 3,
		ZIndex = 59,
		Visible = false,
		Parent = btnRow,
	})
	againBtn.TextWrapped = false
	Theme.new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10, Parent = againBtn })
	againBtn.TextScaled = true
	setContinueEnabled(false)

	-- black fader for scene cuts (above everything of ours)
	fader = Theme.new("Frame", {
		Name = "Fader",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Active = false,
		ZIndex = 70,
		Parent = overlayRoot,
	})

	updateTopSafeInset()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateTopSafeInset)
	end)

	ctx.IsOpeningCrate = function()
		return busy
	end
end

return CrateOpening
