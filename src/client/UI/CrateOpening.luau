-- CrateOpening: Dramatic FIFA-Style Pack Walkout Cutscene (Ochne Pixel)
-- Locks controls/camera, hides HUD temporarily, builds a local cyber spotlight walkout stage,
-- runs a 3-phase reveal (~4.8s max, skippable after 1.6s via Space/Click), queues sequential drops,
-- and guarantees softlock-proof cleanup via restoreAndCleanup().
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CrateModels = require(Shared:WaitForChild("CrateModels"))
local Theme = require(script.Parent.Theme)

local CrateOpening = {}

local player = Players.LocalPlayer
local ctx: any

type Entry = { crateId: string, result: any, reelIds: { string }?, padPos: Vector3? }
local queue: { Entry } = {}
local busy = false
local worldFolder: Folder

local CRATE_SIZE = 4.0
local WALKOUT_DIST = 14
local PAD_REVEAL_RANGE = 50

local PHASE1_END = 1.0
local SKIP_ENABLE_AT = 1.6
local PHASE2_END = 2.1
local PHASE3_END = 4.8

local CAS_SINK_ACTION = "FIFA_CrateCutsceneInputSink"
local HUD_FRAME_NAMES = { "TopBar", "Menu", "RightButtons" }

local COL_GOLD = Color3.fromRGB(255, 208, 64)
local COL_DARK_CARD = Color3.fromRGB(16, 18, 28)
local COL_DARK_CARD2 = Color3.fromRGB(28, 24, 44)

-- Cutscene UI elements (created in Init)
local overlayRoot: Frame
local edgeGlowTop: Frame
local edgeGlowBot: Frame
local teaserBanner: Frame
local teaserScale: UIScale
local teaserStroke: UIStroke
local teaserTitle: TextLabel
local teaserSub: TextLabel
local resultCard: Frame
local resultStroke: UIStroke
local resultBody: Frame
local continueBtn: TextButton

function CrateOpening.IsBusy(): boolean
	return busy
end

----------------------------------------------------------------------
-- Helpers & Odds Math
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

local function rarityHeadline(r: any): string
	local name = string.upper(r and r.Name or "COMMON")
	local order = r and r.Order or 1
	if order >= 8 then
		return "🔮 " .. name .. " 🔮"
	elseif order == 7 then
		return "⚡ " .. name .. " ⚡"
	elseif order == 6 then
		return "👑 " .. name .. " 👑"
	elseif order == 5 then
		return "★ " .. name .. " ★"
	elseif order == 4 then
		return "✨ " .. name .. " ✨"
	end
	return "★ " .. name .. " ★"
end

local function hasTag(inf: any, tags: { string }): boolean
	for _, t in tags do
		if inf.Tags and table.find(inf.Tags, t) then
			return true
		end
	end
	return false
end

function CrateOpening.Chance(crate: any, influencerId: string, mutation: string?): number
	local inf = Config.Influencers[influencerId]
	if not inf or not crate or type(crate.Odds) ~= "table" then
		return 0
	end
	local s = ctx and ctx.Snapshot
	local luck = s and s.Passes and s.Passes.Luck
	local total, mine = 0, 0
	for rarityName, w in crate.Odds do
		local r = Config.Rarities[rarityName]
		if r then
			local weight = w * (if luck and r.Order >= 4 then (Config.LuckPassMult or 1) else 1)
			total += weight
			if rarityName == inf.Rarity then
				mine = weight
			end
		end
	end
	if total <= 0 or mine <= 0 then
		return 0
	end
	local pool, tagged = 0, 0
	for _, other in Config.InfluencerList do
		if other.Rarity == inf.Rarity then
			pool += 1
			if crate.Tags and #crate.Tags > 0 and hasTag(other, crate.Tags) then
				tagged += 1
			end
		end
	end
	local pickChance
	if tagged > 0 then
		pickChance = if hasTag(inf, crate.Tags) then 1 / tagged else 0
	else
		pickChance = 1 / math.max(pool, 1)
	end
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
	local key = if order >= 5 then "WinLegendary" elseif order == 4 then "WinEpic" elseif order == 3 then "WinRare" else "Ping"
	Theme.PlaySound(key, volume)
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

local function setCharLocalHidden(char: Model?, hidden: boolean)
	if not char or not char.Parent then
		return
	end
	local mod = if hidden then 1 else 0
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = mod
		end
	end
end

local function placeStageCFrame(padPos: Vector3?): (CFrame?, boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, false
	end

	local cam = workspace.CurrentCamera
	local look = if cam then cam.CFrame.LookVector else root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.05 then
		flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if flatLook.Magnitude < 0.05 then
		flatLook = Vector3.new(0, 0, -1)
	else
		flatLook = flatLook.Unit
	end

	local stagePos: Vector3
	local onPad = false
	if typeof(padPos) == "Vector3" and (root.Position - padPos).Magnitude <= PAD_REVEAL_RANGE then
		stagePos = padPos
		onPad = true
	else
		local probe = root.Position + flatLook * WALKOUT_DIST
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { char, worldFolder }
		local vf = workspace:FindFirstChild("Vehicles")
		if vf then
			table.insert(exclude, vf)
		end
		local mf = workspace:FindFirstChild("MapCrates")
		if mf then
			table.insert(exclude, mf)
		end
		params.FilterDescendantsInstances = exclude
		params.IgnoreWater = true
		local hit = workspace:Raycast(probe + Vector3.new(0, 16, 0), Vector3.new(0, -50, 0), params)
		stagePos = if hit then hit.Position else Vector3.new(probe.X, root.Position.Y - 3, probe.Z)
	end

	local toPlayer = Vector3.new(root.Position.X - stagePos.X, 0, root.Position.Z - stagePos.Z)
	local frontDir = if toPlayer.Magnitude > 2.0 then toPlayer.Unit else -flatLook
	return CFrame.lookAt(stagePos, stagePos + frontDir), onPad
end

----------------------------------------------------------------------
-- 3D VFX & Stage Builders
----------------------------------------------------------------------
local function makeStagePart(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?): Part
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

local function burstParticles(at: CFrame, color: Color3, count: number, speed: number)
	local holder = makeStagePart(worldFolder, "Burst", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at, color, Enum.Material.Neon, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.55, 1.25)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -18, 0)
	pe.Drag = 2
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-220, 220)
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit(count)
	Debris:AddItem(holder, 2)
end

local function confetti3D(at: CFrame, count: number, colors: { Color3 })
	local holder = makeStagePart(worldFolder, "Confetti3D", Enum.PartType.Block, Vector3.new(0.2, 0.2, 0.2), at, colors[1], Enum.Material.Neon, 1)
	for _, c in colors do
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(c)
		pe.LightEmission = 0.4
		pe.Size = NumberSequence.new(0.28)
		pe.Squash = NumberSequence.new(0.6)
		pe.Lifetime = NumberRange.new(1.4, 2.4)
		pe.Speed = NumberRange.new(18, 32)
		pe.SpreadAngle = Vector2.new(40, 40)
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

local function shockwave(at: CFrame, color: Color3, radius: number, dur: number, tweens: { Tween })
	local ring = makeStagePart(worldFolder, "Shockwave", Enum.PartType.Cylinder, Vector3.new(0.18, 1.2, 1.2), at * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.15)
	local tw = TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.18, radius * 2, radius * 2),
		Transparency = 1,
	})
	table.insert(tweens, tw)
	tw:Play()
	Debris:AddItem(ring, dur + 0.1)
end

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

type WalkoutStage = {
	Model: Model,
	NeonParts: { BasePart },
	SkyBeams: { Beam },
	SpotBeams: { Beam },
	SpotLights: { SpotLight },
	CenterBeam: Beam,
	CenterLight: PointLight,
}

local function buildWalkoutStage(stageCF: CFrame, initialAccent: Color3): WalkoutStage
	local m = Instance.new("Model")
	m.Name = "WalkoutStage"
	m.Parent = worldFolder

	local neonParts: { BasePart } = {}
	local skyBeams: { Beam } = {}
	local spotBeams: { Beam } = {}
	local spotLights: { SpotLight } = {}

	-- Sleek dark cyber circular floor
	makeStagePart(m, "FloorOuter", Enum.PartType.Cylinder, Vector3.new(0.32, 13.4, 13.4), stageCF * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(14, 16, 26), Enum.Material.Metal, 0)
	makeStagePart(m, "FloorMid", Enum.PartType.Cylinder, Vector3.new(0.24, 10.0, 10.0), stageCF * CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(24, 28, 44), Enum.Material.SmoothPlastic, 0)
	makeStagePart(m, "Pedestal", Enum.PartType.Cylinder, Vector3.new(0.14, 5.4, 5.4), stageCF * CFrame.new(0, 0.27, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(32, 36, 54), Enum.Material.SmoothPlastic, 0)

	-- Glowing crate/rarity neon rings
	local outerRim = makeStagePart(m, "OuterNeonRim", Enum.PartType.Cylinder, Vector3.new(0.12, 13.8, 13.8), stageCF * CFrame.new(0, 0.10, 0) * CFrame.Angles(0, 0, math.rad(90)), initialAccent, Enum.Material.Neon, 0.1)
	local midRim = makeStagePart(m, "MidNeonRim", Enum.PartType.Cylinder, Vector3.new(0.10, 10.25, 10.25), stageCF * CFrame.new(0, 0.20, 0) * CFrame.Angles(0, 0, math.rad(90)), initialAccent, Enum.Material.Neon, 0.25)
	local innerRim = makeStagePart(m, "InnerNeonRim", Enum.PartType.Cylinder, Vector3.new(0.12, 5.7, 5.7), stageCF * CFrame.new(0, 0.28, 0) * CFrame.Angles(0, 0, math.rad(90)), initialAccent, Enum.Material.Neon, 0.1)
	table.insert(neonParts, outerRim)
	table.insert(neonParts, midRim)
	table.insert(neonParts, innerRim)

	-- Center target attachment for angled spotlight beams + vertical sky beam
	local centerCore = makeStagePart(m, "CenterCore", Enum.PartType.Block, Vector3.new(0.4, 0.4, 0.4), stageCF * CFrame.new(0, 0.35, -0.4), initialAccent, Enum.Material.Neon, 1)
	local centerLight = Instance.new("PointLight")
	centerLight.Color = initialAccent
	centerLight.Range = 22
	centerLight.Brightness = 1.4
	centerLight.Shadows = false
	centerLight.Parent = centerCore

	local cb0 = Instance.new("Attachment")
	cb0.Position = Vector3.new(0, 0, 0)
	cb0.Parent = centerCore
	local cb1 = Instance.new("Attachment")
	cb1.Position = Vector3.new(0, 90, 0)
	cb1.Parent = centerCore

	local centerBeam = Instance.new("Beam")
	centerBeam.Name = "CenterSkyBeam"
	centerBeam.Attachment0 = cb0
	centerBeam.Attachment1 = cb1
	centerBeam.FaceCamera = true
	centerBeam.LightEmission = 1
	centerBeam.LightInfluence = 0
	centerBeam.Width0 = 3.2
	centerBeam.Width1 = 1.2
	centerBeam.Segments = 1
	centerBeam.Color = ColorSequence.new(initialAccent, Color3.new(1, 1, 1))
	centerBeam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 1) })
	centerBeam.Enabled = false
	centerBeam.Parent = centerCore

	-- Twin tall dramatic side spotlight pillars + sky beams + angled spotlight cones
	for _, sx in { -1, 1 } do
		local px, pz = sx * 5.8, 2.0
		makeStagePart(m, "PillarBase_" .. sx, Enum.PartType.Block, Vector3.new(1.8, 0.7, 1.8), stageCF * CFrame.new(px, 0.35, pz), Color3.fromRGB(20, 22, 34), Enum.Material.Metal, 0)
		local colCF = stageCF * CFrame.new(px, 7.2, pz)
		makeStagePart(m, "PillarCol_" .. sx, Enum.PartType.Block, Vector3.new(0.95, 14.0, 0.95), colCF, Color3.fromRGB(28, 32, 48), Enum.Material.Metal, 0)
		local strip = makeStagePart(m, "PillarStrip_" .. sx, Enum.PartType.Block, Vector3.new(0.32, 13.4, 0.32), stageCF * CFrame.new(px - sx * 0.38, 7.2, pz - 0.38), initialAccent, Enum.Material.Neon, 0.1)
		table.insert(neonParts, strip)

		local headCF = CFrame.lookAt((stageCF * CFrame.new(px, 14.3, pz)).Position, (stageCF * CFrame.new(0, 1.2, -0.5)).Position)
		local head = makeStagePart(m, "SpotHead_" .. sx, Enum.PartType.Block, Vector3.new(1.2, 0.9, 1.4), headCF, Color3.fromRGB(16, 18, 28), Enum.Material.Metal, 0)
		local lens = makeStagePart(m, "SpotLens_" .. sx, Enum.PartType.Cylinder, Vector3.new(0.14, 0.8, 0.8), headCF * CFrame.new(0, 0, -0.72) * CFrame.Angles(0, math.rad(90), 0), initialAccent, Enum.Material.Neon, 0)
		table.insert(neonParts, lens)

		local sl = Instance.new("SpotLight")
		sl.Color = initialAccent
		sl.Face = Enum.NormalId.Front
		sl.Range = 36
		sl.Angle = 52
		sl.Brightness = 3.2
		sl.Shadows = false
		sl.Parent = head
		table.insert(spotLights, sl)

		-- Angled volumetric spotlight beam onto stage center
		local sa0 = Instance.new("Attachment")
		sa0.Position = Vector3.new(0, 0, -0.75)
		sa0.Parent = head
		local spotBeam = Instance.new("Beam")
		spotBeam.Name = "SpotCone_" .. sx
		spotBeam.Attachment0 = sa0
		spotBeam.Attachment1 = cb0
		spotBeam.FaceCamera = true
		spotBeam.LightEmission = 1
		spotBeam.LightInfluence = 0
		spotBeam.Width0 = 0.85
		spotBeam.Width1 = 5.0
		spotBeam.Segments = 1
		spotBeam.Color = ColorSequence.new(initialAccent)
		spotBeam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.94) })
		spotBeam.Parent = head
		table.insert(spotBeams, spotBeam)

		-- Vertical sky beam from pillar top
		local topPart = makeStagePart(m, "SkyEmitter_" .. sx, Enum.PartType.Block, Vector3.new(0.3, 0.3, 0.3), stageCF * CFrame.new(px, 14.6, pz), initialAccent, Enum.Material.Neon, 1)
		local sb0 = Instance.new("Attachment")
		sb0.Parent = topPart
		local sb1 = Instance.new("Attachment")
		sb1.Position = Vector3.new(0, 80, 0)
		sb1.Parent = topPart
		local skyBeam = Instance.new("Beam")
		skyBeam.Name = "SkyBeam_" .. sx
		skyBeam.Attachment0 = sb0
		skyBeam.Attachment1 = sb1
		skyBeam.FaceCamera = true
		skyBeam.LightEmission = 1
		skyBeam.LightInfluence = 0
		skyBeam.Width0 = 1.4
		skyBeam.Width1 = 0.5
		skyBeam.Segments = 1
		skyBeam.Color = ColorSequence.new(initialAccent)
		skyBeam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.65), NumberSequenceKeypoint.new(1, 1) })
		skyBeam.Parent = topPart
		table.insert(skyBeams, skyBeam)
	end

	return {
		Model = m,
		NeonParts = neonParts,
		SkyBeams = skyBeams,
		SpotBeams = spotBeams,
		SpotLights = spotLights,
		CenterBeam = centerBeam,
		CenterLight = centerLight,
	}
end

local function igniteStageRarity(stage: WalkoutStage, rc: Color3, order: number, burst: boolean)
	local epicPlus = order >= 4
	local brightCol = rc:Lerp(Color3.new(1, 1, 1), if burst then 0.25 else 0.1)
	for _, p in stage.NeonParts do
		if p.Parent then
			p.Color = rc
			p.Transparency = 0
		end
	end
	for _, sl in stage.SpotLights do
		if sl.Parent then
			sl.Color = brightCol
			sl.Brightness = if burst then (4.5 + order * 0.4) else (3.5 + order * 0.25)
		end
	end
	for _, sb in stage.SpotBeams do
		if sb.Parent then
			sb.Color = ColorSequence.new(rc)
			sb.Width1 = if epicPlus then 6.8 else 5.2
			sb.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, if burst then 0.2 else 0.35),
				NumberSequenceKeypoint.new(1, 0.92),
			})
		end
	end
	for _, sk in stage.SkyBeams do
		if sk.Parent then
			sk.Color = ColorSequence.new(rc, Color3.new(1, 1, 1))
			local w = if epicPlus then (2.6 + (order - 4) * 0.5) else 1.6
			sk.Width0 = if burst then w * 1.35 else w
			sk.Width1 = w * 0.35
			sk.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, if epicPlus then 0.12 else 0.28),
				NumberSequenceKeypoint.new(1, 1),
			})
		end
	end
	stage.CenterLight.Color = rc
	stage.CenterLight.Brightness = if burst then 3.2 else 2.0
	if burst then
		stage.CenterBeam.Enabled = true
		stage.CenterBeam.Color = ColorSequence.new(rc, Color3.new(1, 1, 1))
		stage.CenterBeam.Width0 = 2.8 + order * 0.65
		stage.CenterBeam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if epicPlus then 0.1 else 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
end

----------------------------------------------------------------------
-- UI Cutscene Overlays (Teaser Ribbon + FIFA Gold/Dark Result Card)
----------------------------------------------------------------------
local function updateTopSafeInset()
	local inset = GuiService:GetGuiInset()
	local topY = math.max(14, math.ceil(inset.Y) + 10)
	teaserBanner.Position = UDim2.new(0.5, 0, 0, topY)
end

local function showTeaserRibbon(r: any, rc: Color3, mutation: string?)
	teaserTitle.Text = rarityHeadline(r)
	teaserTitle.TextColor3 = if r and r.Name == "Secret" then Color3.fromRGB(255, 120, 255) else rc
	teaserStroke.Color = rc

	local mut = Theme.Mutation(mutation)
	if mut and mut.Name ~= "Normal" then
		teaserSub.Visible = true
		teaserSub.Text = string.format("✨ %s MUTATION  •  %dx INCOME", string.upper(mut.Name), mut.Mult or 1)
		teaserSub.TextColor3 = mut.Color or COL_GOLD
		teaserBanner.Size = UDim2.fromOffset(480, 74)
	else
		teaserSub.Visible = false
		teaserBanner.Size = UDim2.fromOffset(440, 50)
	end

	teaserBanner.Visible = true
	teaserScale.Scale = 1.65
	Theme.Tween(teaserScale, 0.26, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local function showResultCard(crate: any, result: any, isNew: boolean)
	for _, ch in resultBody:GetChildren() do
		ch:Destroy()
	end

	local inf = Config.Influencers[result.Id or ""]
	local r = rarityOf(result)
	local rc = rarityColor(r)
	local mut = Theme.Mutation(result.Mutation)
	local chance = if crate then CrateOpening.Chance(crate, result.Id or "", result.Mutation) else 0
	local nOdds = if chance > 0 then (1 / chance) else 0

	resultStroke.Color = if (r.Order or 1) >= 5 then COL_GOLD else rc

	-- Left avatar portrait box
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

	-- Badges row (Rarity + Mutation + NEW IN INDEX!)
	local badgeRow = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(94, 8),
		Size = UDim2.new(1, -104, 0, 22),
		Parent = resultBody,
	})
	Theme.List(badgeRow, 6, true, Enum.HorizontalAlignment.Left)

	local rarPill = Theme.new("Frame", {
		BackgroundColor3 = Theme.RarityBg(r.Name),
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Parent = badgeRow,
	})
	Theme.Corner(rarPill, 6)
	Theme.Stroke(rarPill, rc, 1.5)
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = rarPill })
	Theme.Label({
		Text = string.upper(r.Name),
		TextSize = 12,
		Font = Theme.FontBold,
		TextColor3 = if r.Name == "Secret" then Color3.new(1, 1, 1) else Color3.fromRGB(16, 16, 22),
		TextStrokeTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		Parent = rarPill,
	})

	if mut and mut.Name ~= "Normal" then
		local mutCol = mut.Color or COL_GOLD
		local mutPill = Theme.new("Frame", {
			BackgroundColor3 = Theme.Darken(mutCol, 0.55),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
			Parent = badgeRow,
		})
		Theme.Corner(mutPill, 6)
		Theme.Stroke(mutPill, mutCol, 1.5)
		Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = mutPill })
		Theme.Label({
			Text = string.format("%s %dx", string.upper(mut.Name), mut.Mult or 1),
			TextSize = 12,
			Font = Theme.FontBold,
			TextColor3 = mutCol,
			TextStrokeTransparency = 0.25,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			Parent = mutPill,
		})
	end

	if isNew then
		local newPill = Theme.new("Frame", {
			BackgroundColor3 = COL_GOLD,
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 3,
			Parent = badgeRow,
		})
		Theme.Corner(newPill, 6)
		Theme.Stroke(newPill, Color3.new(0, 0, 0), 1.5)
		Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = newPill })
		Theme.Label({
			Text = "🆕 NEW IN INDEX!",
			TextSize = 11,
			Font = Theme.FontBold,
			TextColor3 = Color3.fromRGB(16, 16, 22),
			TextStrokeTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 20),
			Parent = newPill,
		})
	end

	-- Influencer Name
	Theme.Label({
		Text = inf and inf.Name or tostring(result.Id),
		TextSize = 28,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(94, 33),
		Size = UDim2.new(1, -104, 0, 34),
		Parent = resultBody,
	})

	-- Income + real 1-in-N odds (when >= 100)
	local incomeTxt = "+" .. Theme.Money(Theme.RecordIncome(result)) .. "/s"
	local oddsTxt = if nOdds >= 100 then ("   •   🎲 " .. CrateOpening.OddsText(chance)) else ""
	Theme.Label({
		Text = incomeTxt .. oddsTxt,
		TextSize = 16,
		Font = Theme.FontBold,
		TextColor3 = Theme.Colors.Cash,
		TextStrokeTransparency = 0.25,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(94, 70),
		Size = UDim2.new(1, -104, 0, 24),
		Parent = resultBody,
	})

	resultCard.Visible = true
	resultCard.Position = UDim2.new(0.5, 0, 1, 160)
	Theme.Tween(resultCard, 0.34, { Position = UDim2.new(0.5, 0, 1, -76) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

local function setContinueEnabled(enabled: boolean)
	continueBtn:SetAttribute("Disabled", not enabled)
	if enabled then
		continueBtn.Visible = true
		continueBtn.Text = if Theme.IsTouch() then "CONTINUE  [TAP]" else "CONTINUE  [SPACE / CLICK]"
		Theme.SetButtonColor(continueBtn, Theme.Colors.Green)
		continueBtn.BackgroundTransparency = 0
		continueBtn.TextTransparency = 0
	else
		continueBtn.Visible = false
	end
end

----------------------------------------------------------------------
-- Cutscene Session Runner (Protected & Softlock-Proof)
----------------------------------------------------------------------
local function runSession(firstEntry: Entry)
	busy = true
	local cam = workspace.CurrentCamera
	local prevCamType = if cam then cam.CameraType else Enum.CameraType.Custom
	local prevCamFOV = if cam then cam.FieldOfView else 70
	local savedHud: { [GuiObject]: boolean } = {}
	local hiddenChar: Model? = nil
	local tweens: { Tween } = {}
	local sessionConns: { RBXScriptConnection } = {}
	local abortSession = false
	local skipRequested = false
	local canSkip = false
	local cleaned = false

	local function restoreAndCleanup()
		if cleaned then
			return
		end
		cleaned = true
		abortSession = true
		canSkip = false

		for _, conn in sessionConns do
			conn:Disconnect()
		end
		table.clear(sessionConns)

		for _, tw in tweens do
			pcall(function()
				tw:Cancel()
			end)
		end
		table.clear(tweens)

		pcall(function()
			ContextActionService:UnbindAction(CAS_SINK_ACTION)
		end)
		setControlsEnabled(true)

		if hiddenChar then
			pcall(setCharLocalHidden, hiddenChar, false)
			hiddenChar = nil
		end

		local curCam = workspace.CurrentCamera
		if curCam then
			curCam.CameraType = if prevCamType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else prevCamType
			curCam.FieldOfView = if type(prevCamFOV) == "number" and prevCamFOV > 10 then prevCamFOV else 70
		end

		for obj, wasVisible in savedHud do
			if obj and obj.Parent then
				obj.Visible = wasVisible
			end
		end
		table.clear(savedHud)

		overlayRoot.Visible = false
		teaserBanner.Visible = false
		resultCard.Visible = false
		edgeGlowTop.Visible = false
		edgeGlowBot.Visible = false
		setContinueEnabled(false)

		if worldFolder and worldFolder.Parent then
			worldFolder:ClearAllChildren()
		end

		busy = false
		if ctx and type(ctx.Fire) == "function" then
			ctx.Fire("CrateCutsceneDone")
		end
	end

	-- Lock panels, HUD, controls, and camera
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
	pcall(function()
		ContextActionService:BindActionAtPriority(
			CAS_SINK_ACTION,
			function(_name: string, state: Enum.UserInputState, inputObj: InputObject)
				if state == Enum.UserInputState.Begin and inputObj.KeyCode == Enum.KeyCode.Space then
					if canSkip then
						skipRequested = true
					end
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
			Enum.KeyCode.Space
		)
	end)

	table.insert(
		sessionConns,
		continueBtn.Activated:Connect(function()
			if canSkip then
				Theme.PlaySound("Click", 0.4)
				skipRequested = true
			end
		end)
	)
	table.insert(
		sessionConns,
		UserInputService.InputBegan:Connect(function(input)
			if input.KeyCode == Enum.KeyCode.Space and canSkip and not UserInputService:GetFocusedTextBox() then
				skipRequested = true
			end
		end)
	)
	table.insert(
		sessionConns,
		player.CharacterRemoving:Connect(function()
			abortSession = true
			skipRequested = true
			table.clear(queue)
			restoreAndCleanup()
		end)
	)

	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	overlayRoot.Visible = true
	updateTopSafeInset()

	local function playOne(entry: Entry)
		skipRequested = false
		canSkip = false
		setContinueEnabled(false)
		teaserBanner.Visible = false
		resultCard.Visible = false
		edgeGlowTop.Visible = false
		edgeGlowBot.Visible = false

		if worldFolder and worldFolder.Parent then
			worldFolder:ClearAllChildren()
		end

		local crate = Config.Crates[entry.crateId] or Config.CrateList[1]
		local result = entry.result or {}
		local style = CrateModels.Style(crate.Id)
		local tier = style.Tier
		local r, order = rarityOf(result)
		local rc = rarityColor(r)
		local accent = CrateModels.AccentColor(crate.Id)
		local snap = ctx and ctx.Snapshot
		local isNew = if result.IsNew ~= nil
			then result.IsNew == true
			else not (snap and type(snap.Discovered) == "table" and snap.Discovered[result.Id])

		local stageCF, _onPad = placeStageCFrame(entry.padPos)
		if not stageCF then
			local inf = Config.Influencers[result.Id or ""]
			if ctx and type(ctx.Toast) == "function" then
				ctx.Toast(string.format("🎁 Opened %s: %s (+%s/s)!", crate.Name, inf and inf.Name or "Influencer", Theme.Money(Theme.RecordIncome(result))), rc, 4)
			end
			playRevealSound(order, 0.6)
			return
		end

		local char = player.Character
		local rootPart = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart and (rootPart.Position - stageCF.Position).Magnitude < 6.5 then
			hiddenChar = char
			setCharLocalHidden(char, true)
		elseif hiddenChar then
			setCharLocalHidden(hiddenChar, false)
			hiddenChar = nil
		end

		local stage = buildWalkoutStage(stageCF, accent)
		local crateSize = if tier >= 4 then CRATE_SIZE * 1.15 else CRATE_SIZE
		local built = CrateModels.Build(crate.Id, crateSize)
		local lid = built:FindFirstChild("Lid") :: Model?
		local orbit = built:FindFirstChild("Orbit") :: Model?
		local lidRel = if lid then lid:GetPivot() else CFrame.new()
		local orbitRel = if orbit then orbit:GetPivot() else CFrame.new()
		local crateHeight = built:GetExtentsSize().Y
		local glow = built.PrimaryPart and built.PrimaryPart:FindFirstChild("Glow") :: PointLight?
		built.Parent = worldFolder

		-- Async pre-clone 3D influencer model during Phase 1/2 so reveal at 2.1s is seamless
		local figure: Model? = nil
		task.spawn(function()
			local folder = ReplicatedStorage:FindFirstChild("CrateReveals") or ReplicatedStorage:WaitForChild("CrateReveals", 1.2)
			local template = folder and (folder:FindFirstChild(tostring(result.Uid)) or folder:WaitForChild(tostring(result.Uid), 1.8))
			if abortSession or cleaned or not worldFolder.Parent then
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
					elseif d:IsA("BillboardGui") and d.Name == "InfluencerBillboard" then
						d.Enabled = false
					end
				end
				cloned.Parent = worldFolder
				-- Hide offstage until explosive reveal
				cloned:PivotTo(stageCF * CFrame.new(0, -40, 0))
				figure = cloned
			end
		end)

		-- Camera key positions in stage space (-Z = towards viewer)
		local camStartPos = (stageCF * CFrame.new(3.8, 10.5, -17.5)).Position
		local camStartLook = (stageCF * CFrame.new(0, 2.8, 0)).Position
		local camP1Pos = (stageCF * CFrame.new(-3.0, 3.1, -10.4)).Position
		local camP1Look = (stageCF * CFrame.new(0, 2.2, 0)).Position
		local camP2Pos = (stageCF * CFrame.new(-1.6, 2.65, -8.2)).Position
		local camP2Look = (stageCF * CFrame.new(0, 2.2, 0)).Position
		local camHeroPos = (stageCF * CFrame.new(0.9, 3.1, -8.5)).Position
		local camHeroLook = (stageCF * CFrame.new(0, 2.25, -1.1)).Position

		local t0 = os.clock()
		local slammed = false
		local flareStarted = false
		local revealed = false
		local nextTickAt = 1.02
		local tickStep = 0
		local spinAngle = 0
		local lidAngle = 0
		local crateY = 0.34

		Theme.PlaySound("Whoosh", 0.55, 0.9)

		while not abortSession and not skipRequested do
			local elapsed = os.clock() - t0
			if elapsed >= PHASE3_END then
				break
			end

			local curCam = workspace.CurrentCamera
			if curCam and curCam.CameraType ~= Enum.CameraType.Scriptable then
				curCam.CameraType = Enum.CameraType.Scriptable
			end

			if not canSkip and elapsed >= SKIP_ENABLE_AT then
				canSkip = true
				setContinueEnabled(true)
			end

			if elapsed < PHASE1_END then
				-- Phase 1: Swoop & Slam (0.0s - 1.0s)
				local u1 = math.clamp(elapsed / PHASE1_END, 0, 1)
				local eCam = 1 - (1 - u1) ^ 3
				if curCam then
					curCam.CFrame = CFrame.lookAt(camStartPos:Lerp(camP1Pos, eCam), camStartLook:Lerp(camP1Look, eCam))
					curCam.FieldOfView = 56 - 10 * eCam
				end

				local dropA = math.clamp(elapsed / 0.56, 0, 1)
				local dropH = 24 * (1 - dropA * dropA)
				local dropSpin = (1 - dropA) * math.pi * 1.5
				local settleHop = if dropA >= 1 then math.abs(math.sin((elapsed - 0.56) * 14)) * (1 - u1) * 0.35 else 0
				local cf = stageCF * CFrame.new(0, crateY + dropH + settleHop, 0) * CFrame.Angles(0, dropSpin, 0)
				built:PivotTo(cf)
				if orbit and orbit.Parent then
					orbit:PivotTo(cf * orbitRel)
				end

				if dropA >= 1 and not slammed then
					slammed = true
					shockwave(stageCF * CFrame.new(0, 0.32, 0), accent, 6 + tier, 0.48, tweens)
					burstParticles(stageCF * CFrame.new(0, 0.45, 0), Color3.fromRGB(215, 205, 190), 16, 12)
					Theme.PlaySound("Land", 0.65, 0.95)
					if ctx and ctx.Effects and ctx.Effects.Shake then
						ctx.Effects.Shake(0.28, 1.35)
					end
				end
			elseif elapsed < PHASE2_END then
				-- Phase 2: FIFA Suspense & Rarity Flare (1.0s - 2.1s)
				local u2 = math.clamp((elapsed - PHASE1_END) / (PHASE2_END - PHASE1_END), 0, 1)
				if not flareStarted then
					flareStarted = true
					igniteStageRarity(stage, rc, order, false)
					showTeaserRibbon(r, rc, result.Mutation)
					if order >= 4 then
						edgeGlowTop.BackgroundColor3 = rc
						edgeGlowBot.BackgroundColor3 = rc
						edgeGlowTop.Visible = true
						edgeGlowBot.Visible = true
						edgeGlowTop.BackgroundTransparency = 0.86
						edgeGlowBot.BackgroundTransparency = 0.86
						table.insert(tweens, Theme.Tween(edgeGlowTop, 0.9, { BackgroundTransparency = 0.55 }))
						table.insert(tweens, Theme.Tween(edgeGlowBot, 0.9, { BackgroundTransparency = 0.55 }))
					end
				end

				if curCam then
					local ePush = u2 * u2 * (3 - 2 * u2)
					curCam.CFrame = CFrame.lookAt(camP1Pos:Lerp(camP2Pos, ePush), camP1Look:Lerp(camP2Look, ePush))
					curCam.FieldOfView = 46 - 3 * ePush
				end

				local amp = (0.06 + u2 * u2 * 0.42) * (1 + tier * 0.08)
				local jitter = CFrame.new((math.random() - 0.5) * amp, 0, (math.random() - 0.5) * amp)
					* CFrame.Angles((math.random() - 0.5) * amp * 0.35, 0, (math.random() - 0.5) * amp * 0.35)
				local hop = math.abs(math.sin(u2 * 32)) * amp * 0.5
				local cf = stageCF * CFrame.new(0, crateY + hop, 0) * jitter
				built:PivotTo(cf)
				spinAngle += 0.03 + u2 * 0.1
				if orbit and orbit.Parent then
					orbit:PivotTo(cf * orbitRel * CFrame.new(0, math.sin(spinAngle * 2) * 0.2, 0) * CFrame.Angles(0, spinAngle, 0))
				end
				if lid and lid.Parent then
					lidAngle = math.max(0, math.sin(u2 * 34)) * u2 * math.rad(16)
					lid:PivotTo(cf * lidRel * CFrame.Angles(lidAngle, 0, 0))
				end

				if elapsed >= nextTickAt then
					tickStep += 1
					nextTickAt = elapsed + math.max(0.08, 0.19 - u2 * 0.1)
					local stepOrder = math.clamp(math.floor(u2 * order) + 1, 1, order)
					local stepR = Config.Rarities[Config.RarityList[stepOrder]] or r
					local tickCol = rarityColor(stepR)
					if glow then
						glow.Color = tickCol
						glow.Brightness = 1.5 + u2 * (2.5 + tier)
						glow.Range = crateSize * (3.5 + u2 * 3)
					end
					Theme.PlaySound("Tick", 0.38, 0.9 + tickStep * 0.07)
				end
			else
				-- Phase 3: Explosive Reveal & Influencer Walkout (2.1s - 4.8s)
				local dt3 = elapsed - PHASE2_END
				local u3 = math.clamp(dt3 / (PHASE3_END - PHASE2_END), 0, 1)

				if not revealed then
					revealed = true
					built:PivotTo(stageCF * CFrame.new(0, crateY, 0))
					CrateModels.ShowInner(built)
					igniteStageRarity(stage, rc, order, true)
					if glow then
						glow.Color = rc
						glow.Brightness = 4 + tier
					end

					local topCF = stageCF * CFrame.new(0, crateY + crateHeight * 0.8, 0)
					local flashBall = makeStagePart(worldFolder, "RevealFlash", Enum.PartType.Ball, Vector3.new(1.5, 1.5, 1.5), topCF, rc, Enum.Material.Neon, 0.1)
					local flashTw = TweenService:Create(flashBall, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						Size = Vector3.new(1, 1, 1) * (8 + order * 1.6),
						Transparency = 1,
					})
					table.insert(tweens, flashTw)
					flashTw:Play()
					Debris:AddItem(flashBall, 0.5)

					shockwave(stageCF * CFrame.new(0, 0.35, 0), rc, 12 + order * 2, 0.7, tweens)
					if order >= 5 then
						task.delay(0.14, function()
							if not abortSession and not skipRequested and worldFolder.Parent then
								shockwave(stageCF * CFrame.new(0, 0.45, 0), COL_GOLD, 18 + order * 2, 0.85, tweens)
							end
						end)
					end
					burstParticles(topCF, rc, 28 + order * 12, 24 + order * 2)
					if order >= 4 then
						confetti3D(topCF, 55 + order * 16, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Pink })
					end
					if ctx and ctx.Effects then
						if order >= 5 and ctx.Effects.Confetti then
							ctx.Effects.Confetti(42, { rc, COL_GOLD, Color3.new(1, 1, 1), Theme.Colors.Cyan })
						end
						if ctx.Effects.Flash then
							ctx.Effects.Flash(rc, if order >= 5 then 0.5 else 0.25, 0.45)
						end
						if ctx.Effects.Shake then
							ctx.Effects.Shake(0.45 + math.max(0, order - 4) * 0.15, 1.1 + math.max(0, order - 4) * 0.4)
						end
					end

					playRevealSound(order, 0.72)
					Theme.PlaySound("CrateOpen", 0.55, 1.0)
					showResultCard(crate, result, isNew)
				end

				-- FOV punch (46 -> 60 -> 50) & camera glide to crisp hero close-up
				if curCam then
					local fov: number
					if dt3 < 0.12 then
						fov = 43 + 17 * (dt3 / 0.12)
					elseif dt3 < 0.60 then
						local fA = (dt3 - 0.12) / 0.48
						local fEase = 1 - (1 - fA) ^ 3
						fov = 60 - 10 * fEase
					else
						fov = 50
					end
					curCam.FieldOfView = fov

					local camA = math.clamp(dt3 / 0.9, 0, 1)
					local camEase = 1 - (1 - camA) ^ 3
					curCam.CFrame = CFrame.lookAt(camP2Pos:Lerp(camHeroPos, camEase), camP2Look:Lerp(camHeroLook, camEase))
				end

				-- Lid blasts open 125° & crate glides back / fades behind hero
				local lidA = math.clamp(dt3 / 0.30, 0, 1)
				local c1 = 1.70158
				local lidEase = 1 + (c1 + 1) * (lidA - 1) ^ 3 + c1 * (lidA - 1) ^ 2
				local backA = math.clamp((dt3 - 0.18) / 0.65, 0, 1)
				local crateCF = stageCF * CFrame.new(0, crateY - backA * 0.25, backA * 2.1)
				built:PivotTo(crateCF)
				if lid and lid.Parent then
					local curLidAng = lidAngle + (math.rad(125) - lidAngle) * lidEase
					lid:PivotTo(crateCF * lidRel * CFrame.Angles(curLidAng, 0, 0))
				end
				spinAngle += 0.04
				if orbit and orbit.Parent then
					orbit:PivotTo(crateCF * orbitRel * CFrame.new(0, math.sin(spinAngle * 2) * 0.2, 0) * CFrame.Angles(0, spinAngle, 0))
				end
				if backA > 0 and built.Parent then
					setModelTransparency(built, math.clamp(backA, 0, 1))
					if glow then
						glow.Brightness = (4 + tier) * (1 - math.clamp(backA, 0, 1))
					end
				end

				-- 3D Influencer rises heroically onto spotlight stage & rotates slowly
				if figure and (figure :: Model).Parent then
					local fig = figure :: Model
					local walkA = math.clamp(dt3 / 0.62, 0, 1)
					if walkA < 1 then
						local easeOut = 1 - (1 - walkA) ^ 3
						local arcY = math.sin(walkA * math.pi) * 2.4
						local curZ = -1.2 * easeOut
						local curSpin = (1 - easeOut) * math.pi * 2
						fig:PivotTo(stageCF * CFrame.new(0, crateY + arcY, curZ) * CFrame.Angles(0, curSpin, 0))
					else
						local showcaseT = dt3 - 0.62
						local bob = math.sin(showcaseT * 3.6) * 0.1
						local poseYaw = math.sin(showcaseT * 1.45) * math.rad(18)
						fig:PivotTo(stageCF * CFrame.new(0, crateY + bob, -1.2) * CFrame.Angles(0, poseYaw, 0))
					end
				end

				if order >= 4 then
					local pulse = 0.62 + math.sin(dt3 * 5) * 0.1
					edgeGlowTop.BackgroundTransparency = pulse
					edgeGlowBot.BackgroundTransparency = pulse
				end
			end

			RunService.RenderStepped:Wait()
		end

		-- If player clicked Continue/Skip between 1.6s and 2.1s before reveal, play reveal sound + non-blocking toast
		if skipRequested and not revealed and not abortSession then
			local inf = Config.Influencers[result.Id or ""]
			local mut = Theme.Mutation(result.Mutation)
			local mutTxt = if mut and mut.Name ~= "Normal" then (mut.Name .. " ") else ""
			playRevealSound(order, 0.65)
			if ctx and type(ctx.Toast) == "function" then
				ctx.Toast(
					string.format("🎉 %s: %s%s (+%s/s)%s", string.upper(r.Name), mutTxt, inf and inf.Name or "Influencer", Theme.Money(Theme.RecordIncome(result)), if isNew then " [NEW!]" else ""),
					rc,
					4
				)
			end
		end
	end

	local okSession, errSession = pcall(function()
		local cur: Entry? = firstEntry
		while cur and not abortSession do
			local okOne, errOne = pcall(playOne, cur)
			if not okOne then
				warn("[CrateOpening] cutscene error:", errOne)
			end
			if abortSession then
				break
			end
			cur = table.remove(queue, 1)
		end
	end)
	if not okSession then
		warn("[CrateOpening] session error:", errSession)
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
	local f = workspace:FindFirstChild("LocalCrateReveal")
	if not f then
		f = Instance.new("Folder")
		f.Name = "LocalCrateReveal"
		f.Parent = workspace
	end
	worldFolder = f :: Folder

	overlayRoot = Theme.new("Frame", {
		Name = "CrateCutsceneOverlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Active = false,
		ZIndex = 40,
		Parent = ctx.Gui,
	})

	-- Subtle cinematic edge glow bars for Epic+
	edgeGlowTop = Theme.new("Frame", {
		Name = "EdgeGlowTop",
		BackgroundColor3 = COL_GOLD,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 12),
		Visible = false,
		Active = false,
		ZIndex = 41,
		Parent = overlayRoot,
	})
	edgeGlowBot = Theme.new("Frame", {
		Name = "EdgeGlowBottom",
		BackgroundColor3 = COL_GOLD,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 12),
		Visible = false,
		Active = false,
		ZIndex = 41,
		Parent = overlayRoot,
	})

	-- Dramatic Top Teaser Ribbon
	teaserBanner = Theme.new("Frame", {
		Name = "TeaserRibbon",
		BackgroundColor3 = COL_DARK_CARD,
		BackgroundTransparency = 0.08,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 48),
		Size = UDim2.fromOffset(440, 50),
		Visible = false,
		Active = false,
		ZIndex = 45,
		Parent = overlayRoot,
	})
	Theme.Corner(teaserBanner, 14)
	teaserStroke = Theme.Stroke(teaserBanner, COL_GOLD, 3)
	Theme.Gradient(teaserBanner, COL_DARK_CARD2, COL_DARK_CARD, 90)
	teaserScale = Theme.AutoScale(teaserBanner, 480, 90)

	teaserTitle = Theme.Label({
		Name = "Title",
		Text = "★ LEGENDARY ★",
		TextSize = 30,
		TextColor3 = COL_GOLD,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 40),
		ZIndex = 46,
		Parent = teaserBanner,
	})
	teaserSub = Theme.Label({
		Name = "Sub",
		Text = "",
		TextSize = 15,
		Font = Theme.FontBold,
		TextColor3 = COL_GOLD,
		TextStrokeTransparency = 0.2,
		Position = UDim2.fromOffset(10, 46),
		Size = UDim2.new(1, -20, 0, 22),
		Visible = false,
		ZIndex = 46,
		Parent = teaserBanner,
	})

	updateTopSafeInset()
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateTopSafeInset)
	end)

	-- Sleek FIFA Gold/Dark Result Card (slides up at bottom)
	resultCard = Theme.new("Frame", {
		Name = "FIFAResultCard",
		BackgroundColor3 = COL_DARK_CARD,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 160),
		Size = UDim2.fromOffset(490, 108),
		Visible = false,
		Active = false,
		ZIndex = 45,
		Parent = overlayRoot,
	})
	Theme.Corner(resultCard, 16)
	resultStroke = Theme.Stroke(resultCard, COL_GOLD, 3.5)
	Theme.Gradient(resultCard, COL_DARK_CARD2, COL_DARK_CARD, 90)
	Theme.AutoScale(resultCard, 520, 170)

	resultBody = Theme.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 46,
		Parent = resultCard,
	})

	-- CONTINUE [SPACE / CLICK] button (enabled after 1.6s)
	continueBtn = Theme.Button({
		Name = "ContinueButton",
		Text = "CONTINUE  [SPACE / CLICK]",
		Color = Theme.Colors.Green,
		TextColor = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(310, 46),
		TextSize = 18,
		Radius = 12,
		StrokeThickness = 3,
		ZIndex = 48,
		Parent = overlayRoot,
	})
	Theme.AutoScale(continueBtn, 360, 60)
	setContinueEnabled(false)

	ctx.IsOpeningCrate = function()
		return busy
	end
end

return CrateOpening
