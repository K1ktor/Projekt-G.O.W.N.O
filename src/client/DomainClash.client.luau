-- DomainClash.client: visuals + UI for Domain Clash (DomainClashService decides everything).
--   * DOMAIN button / Q key: expand or close your domain. Every player with attribute DomainOpen gets
--     a big dome in their title colour (ForceField shell, neon ground ring, pulse waves, sparkles).
--   * While my domain is open, a CHALLENGE button appears for the nearest player inside it.
--     A challenged player gets an ACCEPT / NO card.
--   * Clash (Remotes "DomainClashState", sent to everyone): both domes push against each other, a
--     flickering clash wall with lightning and sparks moves along the bar, flashes and camera shake.
--     Participants get a tug-of-war bar and TAP (click / tap / Space / gamepad A) to push.
--   * End: WON / LOST / DRAW banner with rewards. Loser loses nothing.
--   * Follows Settings "Effects" (attribute FxQuality): Off = only my own clash/dome, Low = fewer particles.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Keys = require(script.Parent:WaitForChild("UI"):WaitForChild("Keys"))
local okSounds, Sounds = pcall(require, Shared:WaitForChild("Sounds"))
local DomainBots = require(Shared:WaitForChild("DomainBots")) -- showroom test bots act like players here

local D = Config.DomainClash
local localPlayer = Players.LocalPlayer

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 40)
local RED = Color3.fromRGB(255, 60, 80)
local GREEN = Color3.fromRGB(60, 220, 90)
local DARK = Color3.fromRGB(15, 10, 28)
local FULL_DIST, LOW_DIST = 260, 140
local TAP_LIMIT = 15 -- local taps/s sent (server counts at most D.TapsPerSecondCap)

local actionRemote = Remotes.Event("DomainAction")

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function quality(): number
	local q = localPlayer:GetAttribute("FxQuality")
	return if q == "Off" then 0 elseif q == "Low" then 1 else 2
end

local function sfx(key: string, opts: any?)
	if okSounds then
		pcall(Sounds.Play, key, opts)
	end
end

local function sfxAt(key: string, where: any, opts: any?)
	if okSounds then
		pcall(Sounds.PlayAt, key, where, opts)
	end
end

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local function colorOf(p: Player?): Color3
	local level = p and tonumber(p:GetAttribute("Level")) or 1
	local _, c = Config.TitleFor(level)
	-- push towards a saturated, bright version so domes pop
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.max(s, 0.55), math.max(v, 0.9))
end

local function rootOf(p: Player?): BasePart?
	local char = p and p.Character
	local r = char and char:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return nil
end

local function fmt(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local fxFolder = new("Folder", { Name = "DomainClashFX" }, Workspace.CurrentCamera or Workspace)

local function fxPart(props: { [string]: any }): Part
	local p = new("Part", {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	})
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = fxFolder
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local rayRefresh = 0
local function groundUnder(root: BasePart): Vector3
	local t = os.clock()
	if t - rayRefresh > 1 then
		rayRefresh = t
		local list: { Instance } = { fxFolder }
		for _, p in DomainBots.Fighters() do
			if p.Character then
				table.insert(list, p.Character)
			end
		end
		rayParams.FilterDescendantsInstances = list
	end
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -14, 0), rayParams)
	if hit then
		return hit.Position
	end
	return root.Position - Vector3.new(0, 3, 0)
end

----------------------------------------------------------------------
-- Screen flash / colour correction / camera shake
----------------------------------------------------------------------
local cc = Lighting:FindFirstChild("DomainClashCC") :: ColorCorrectionEffect?
if not cc then
	cc = new("ColorCorrectionEffect", { Name = "DomainClashCC", Enabled = true }, Lighting)
end
local ccFx = cc :: ColorCorrectionEffect

local flashAmt = 0
local flashColor = WHITE
local saturateTarget = 0
local function flash(amount: number, color: Color3?)
	if quality() == 0 then
		amount *= 0.4
	end
	flashAmt = math.max(flashAmt, amount)
	flashColor = color or WHITE
end

local shakeBase = 0 -- continuous (clash)
local shakeKick = 0 -- decaying spikes
local function kick(n: number)
	shakeKick = math.max(shakeKick, n)
end

RunService:BindToRenderStep("DomainClashShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	-- colour correction
	flashAmt = math.max(0, flashAmt - dt * 2.2)
	ccFx.Brightness = flashAmt * 0.45
	ccFx.Contrast = flashAmt * 0.3
	ccFx.TintColor = WHITE:Lerp(flashColor, math.clamp(flashAmt, 0, 0.6))
	ccFx.Saturation += (saturateTarget - ccFx.Saturation) * math.clamp(dt * 4, 0, 1)
	-- shake
	shakeKick = math.max(0, shakeKick - dt * 2.5)
	local amt = shakeBase + shakeKick
	if amt <= 0.001 or quality() == 0 then
		return
	end
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	local t = os.clock() * 38
	local ox = math.noise(t, 0.3) * amt
	local oy = math.noise(0.7, t) * amt
	local rz = math.noise(t, 4.1) * amt * 0.03
	cam.CFrame = cam.CFrame * CFrame.new(ox, oy, 0) * CFrame.Angles(0, 0, rz)
end)

----------------------------------------------------------------------
-- Domes
----------------------------------------------------------------------
type Dome = {
	Player: Player,
	Color: Color3,
	Radius: number,
	Scale: number, -- animated 0..1
	Push: number, -- clash push multiplier (1 = normal)
	Closing: boolean,
	Shell: Part,
	Inner: Part,
	Ring: Part,
	Wave: Part,
	WavePhase: number,
	Emitter: ParticleEmitter?,
	Light: PointLight?,
	Center: Vector3,
}

local domes: { [Player]: Dome } = {}
local clash: any = nil -- latest DomainClashState snapshot (not End)

local function inClashIds(p: Player): boolean
	return clash ~= nil and (clash.A.UserId == p.UserId or clash.B.UserId == p.UserId)
end

local function wantsDome(p: Player): boolean
	if p:GetAttribute("DomainOpen") ~= true then
		return false
	end
	local root = rootOf(p)
	if not root then
		return false
	end
	if p == localPlayer or inClashIds(p) then
		return true
	end
	local q = quality()
	if q == 0 then
		return false
	end
	local me = rootOf(localPlayer)
	local cam = Workspace.CurrentCamera
	local from = if me then me.Position elseif cam then cam.CFrame.Position else root.Position
	return (root.Position - from).Magnitude <= (if q == 1 then LOW_DIST else FULL_DIST)
end

local function destroyDome(d: Dome)
	for _, inst in { d.Shell, d.Inner, d.Ring, d.Wave } do
		inst:Destroy()
	end
	domes[d.Player] = nil
end

local function burstRing(center: Vector3, color: Color3, radius: number)
	local ring = fxPart({
		Name = "DomainBurst",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.1,
		Size = Vector3.new(0.4, 2, 2),
		CFrame = CFrame.new(center + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
	})
	local tw = TweenService:Create(ring, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.2, radius * 2.6, radius * 2.6),
		Transparency = 1,
	})
	tw:Play()
	task.delay(0.6, function()
		ring:Destroy()
	end)
end

local function buildDome(p: Player): Dome?
	local root = rootOf(p)
	if not root then
		return nil
	end
	local color = colorOf(p)
	local radius = tonumber(p:GetAttribute("DomainRadius")) or Config.DomainRadius(tonumber(p:GetAttribute("Level")) or 1)
	local center = groundUnder(root)
	local shell = fxPart({
		Name = "DomainShell",
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.ForceField,
		Color = color,
		Transparency = 0.05,
		Size = Vector3.one,
		CFrame = CFrame.new(center),
	})
	local inner = fxPart({
		Name = "DomainInner",
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.Neon,
		Color = color:Lerp(DARK, 0.35),
		Transparency = 0.93,
		Size = Vector3.one,
		CFrame = CFrame.new(center),
	})
	local ring = fxPart({
		Name = "DomainRing",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.15,
		Size = Vector3.new(0.25, 1, 1),
	})
	local wave = fxPart({
		Name = "DomainWave",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Neon,
		Color = color:Lerp(WHITE, 0.3),
		Transparency = 0.5,
		Size = Vector3.new(0.15, 1, 1),
	})
	local d: Dome = {
		Player = p,
		Color = color,
		Radius = radius,
		Scale = 0,
		Push = 1,
		Closing = false,
		Shell = shell,
		Inner = inner,
		Ring = ring,
		Wave = wave,
		WavePhase = 0,
		Center = center,
	}
	local q = quality()
	if q >= 1 then
		d.Emitter = new("ParticleEmitter", {
			Name = "DomainSparkles",
			Texture = SPARKLE,
			Color = ColorSequence.new(color, WHITE),
			LightEmission = 1,
			LightInfluence = 0,
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
			Rate = if q == 2 then 45 else 15,
			Lifetime = NumberRange.new(0.8, 1.6),
			Speed = NumberRange.new(2, 6),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0.1, 1),
		}, shell)
		if q == 2 and (p == localPlayer or inClashIds(p)) then
			d.Light = new("PointLight", { Color = color, Brightness = 2, Range = math.min(60, radius * 1.5), Shadows = false }, inner)
		end
	end
	domes[p] = d
	-- opening burst
	burstRing(center, color, radius)
	sfxAt("Summon", center, { Volume = 0.7 })
	if p == localPlayer then
		flash(0.5, color)
		kick(0.6)
	end
	return d
end

local function updateDome(d: Dome, dt: number)
	local root = rootOf(d.Player)
	if root then
		d.Center = groundUnder(root)
	end
	if d.Closing then
		d.Scale = math.max(0, d.Scale - dt * 3)
		if d.Scale <= 0 then
			destroyDome(d)
			return
		end
	else
		-- overshoot pop-in
		d.Scale = math.min(1, d.Scale + dt * 2.4)
	end
	local s = d.Scale
	local pop = if d.Closing then s else 1 + math.sin(math.min(s, 1) * math.pi) * 0.12
	local r = d.Radius * pop * d.Push * math.min(1, s * 1.15)
	local t = os.clock()
	local breathe = 1 + math.sin(t * 2.2 + d.Player.UserId % 7) * 0.012
	local dia = math.max(0.2, r * 2 * breathe)
	d.Shell.Size = Vector3.new(dia, dia, dia)
	d.Shell.CFrame = CFrame.new(d.Center) * CFrame.Angles(0, t * 0.4, 0)
	d.Inner.Size = Vector3.new(dia * 0.97, dia * 0.97, dia * 0.97)
	d.Inner.CFrame = CFrame.new(d.Center)
	local flat = CFrame.new(d.Center + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	d.Ring.Size = Vector3.new(0.25, dia, dia)
	d.Ring.CFrame = flat
	d.Ring.Transparency = 0.15 + (1 - s) * 0.85
	d.WavePhase = (d.WavePhase + dt * 0.7) % 1
	local wd = math.max(0.2, dia * d.WavePhase)
	d.Wave.Size = Vector3.new(0.15, wd, wd)
	d.Wave.CFrame = flat * CFrame.new(0.05, 0, 0)
	d.Wave.Transparency = 0.35 + 0.65 * d.WavePhase
	d.Shell.Transparency = 0.05 + (1 - s) * 0.9
end

----------------------------------------------------------------------
-- Clash world visuals
----------------------------------------------------------------------
type ClashFx = {
	Id: number,
	Wall: Part,
	Core: Part,
	Light: PointLight,
	WallAtt: Attachment,
	Sparks: ParticleEmitter?,
	BeamA: Beam?,
	BeamB: Beam?,
	AttA: Attachment?,
	AttB: Attachment?,
	Bar: number, -- smoothed
	NextBolt: number,
	ColorA: Color3,
	ColorB: Color3,
}

local cfx: ClashFx? = nil

local function destroyClashFx()
	if not cfx then
		return
	end
	for _, inst in { cfx.Wall, cfx.Core, cfx.AttA, cfx.AttB, cfx.BeamA, cfx.BeamB } do
		if inst then
			inst:Destroy()
		end
	end
	cfx = nil
end

local function beamTo(root: BasePart, wallAtt: Attachment, color: Color3): (Attachment, Beam)
	local a = new("Attachment", { Name = "DomainClashBeamAtt", Position = Vector3.new(0, 0.5, 0) }, root)
	local b = new("Beam", {
		Name = "DomainClashBeam",
		Attachment0 = a,
		Attachment1 = wallAtt,
		Color = ColorSequence.new(color:Lerp(WHITE, 0.4), color),
		LightEmission = 1,
		LightInfluence = 0,
		Width0 = 1.2,
		Width1 = 2.6,
		Segments = 12,
		FaceCamera = true,
		Transparency = NumberSequence.new(0.1, 0.25),
	}, root)
	return a, b
end

local function buildClashFx(state: any): ClashFx
	local pa = DomainBots.ById(state.A.UserId)
	local pb = DomainBots.ById(state.B.UserId)
	local colorA, colorB = colorOf(pa), colorOf(pb)
	local wall = fxPart({
		Name = "ClashWall",
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Neon,
		Color = colorA:Lerp(colorB, 0.5):Lerp(WHITE, 0.5),
		Transparency = 0.3,
		Size = Vector3.new(0.6, 10, 10),
	})
	local core = fxPart({
		Name = "ClashCore",
		Shape = Enum.PartType.Ball,
		Material = Enum.Material.Neon,
		Color = WHITE,
		Transparency = 0.1,
		Size = Vector3.new(4, 4, 4),
	})
	local light = new("PointLight", { Color = WHITE, Brightness = 3, Range = 40, Shadows = false }, core)
	local att = new("Attachment", { Name = "ClashAtt" }, core)
	local f: ClashFx = {
		Id = state.Id,
		Wall = wall,
		Core = core,
		Light = light,
		WallAtt = att,
		Bar = state.Bar or 0,
		NextBolt = 0,
		ColorA = colorA,
		ColorB = colorB,
	}
	local q = quality()
	if q >= 1 then
		f.Sparks = new("ParticleEmitter", {
			Name = "ClashSparks",
			Texture = SPARKLE,
			Color = ColorSequence.new(colorA, colorB),
			LightEmission = 1,
			LightInfluence = 0,
			Rate = if q == 2 then 90 else 30,
			Lifetime = NumberRange.new(0.25, 0.6),
			Speed = NumberRange.new(18, 40),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -40, 0),
			Drag = 2,
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) }),
			Transparency = NumberSequence.new(0, 1),
		}, att)
		local ra, rb = rootOf(pa), rootOf(pb)
		if ra then
			f.AttA, f.BeamA = beamTo(ra, att, colorA)
		end
		if rb then
			f.AttB, f.BeamB = beamTo(rb, att, colorB)
		end
	end
	return f
end

local function updateClashFx(dt: number)
	if not clash then
		return
	end
	local pa = DomainBots.ById(clash.A.UserId)
	local pb = DomainBots.ById(clash.B.UserId)
	local ra, rb = rootOf(pa), rootOf(pb)
	if not ra or not rb then
		return
	end
	if not cfx or cfx.Id ~= clash.Id then
		destroyClashFx()
		cfx = buildClashFx(clash)
	end
	local f = cfx :: ClashFx
	f.Bar += ((clash.Bar or 0) - f.Bar) * math.clamp(dt * 10, 0, 1)
	local bar = f.Bar
	local A, B = ra.Position, rb.Position
	local dir = B - A
	if dir.Magnitude < 0.1 then
		dir = Vector3.new(0, 0, 1)
	end
	local frac = 0.5 + 0.42 * bar
	local point = A + dir * frac + Vector3.new(0, 1.5, 0)
	local t = os.clock()
	local jitter = Vector3.new(math.noise(t * 9, 1), math.noise(t * 9, 2), math.noise(t * 9, 3)) * 0.6
	local look = CFrame.lookAt(point, point + Vector3.new(dir.X, 0, dir.Z).Unit)
	local da, db = domes[pa :: Player], domes[pb :: Player]
	local ra_, rb_ = (da and da.Radius) or 15, (db and db.Radius) or 15
	local h = math.clamp(math.min(ra_, rb_) * 1.6, 10, 46) * (1 + math.sin(t * 25) * 0.05)
	f.Wall.Size = Vector3.new(0.6 + math.abs(math.sin(t * 31)) * 0.6, h, h)
	f.Wall.CFrame = look * CFrame.new(jitter) * CFrame.Angles(0, math.pi / 2, 0)
	f.Wall.Color = f.ColorA:Lerp(f.ColorB, 1 - frac):Lerp(WHITE, 0.45)
	f.Wall.Transparency = 0.25 + math.abs(math.sin(t * 17)) * 0.35
	local core = 3.5 + math.abs(math.sin(t * 13)) * 2.5 + math.abs(bar) * 2
	f.Core.Size = Vector3.new(core, core, core)
	f.Core.CFrame = CFrame.new(point + jitter)
	-- domes push: winner swells, loser gets squeezed
	if da then
		da.Push = 1 + 0.14 * bar
	end
	if db then
		db.Push = 1 - 0.14 * bar
	end
	-- lightning: random curves every frame
	for _, beam in { f.BeamA, f.BeamB } do
		if beam then
			beam.CurveSize0 = (math.random() - 0.5) * 10
			beam.CurveSize1 = (math.random() - 0.5) * 10
		end
	end
	-- periodic bolts: flash + light spike + zap
	if t >= f.NextBolt then
		f.NextBolt = t + 0.35 + math.random() * 0.5
		f.Light.Brightness = 8
		local me = localPlayer.UserId == clash.A.UserId or localPlayer.UserId == clash.B.UserId
		local mine = rootOf(localPlayer)
		local near = mine and (mine.Position - point).Magnitude < 90
		if me or near then
			sfxAt("Zap", point, { Volume = 0.45 })
			kick(if me then 0.35 else 0.15)
			if me and math.random() < 0.35 then
				flash(0.25, f.Wall.Color)
			end
		end
	end
	f.Light.Brightness = math.max(2.5, f.Light.Brightness - dt * 18)
end

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "DomainClashGui",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 15,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, localPlayer:WaitForChild("PlayerGui"))

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local function corner(parent: Instance, r: UDim?)
	new("UICorner", { CornerRadius = r or UDim.new(0, 12) }, parent)
end

local function stroke(parent: Instance, color: Color3, th: number): UIStroke
	return new("UIStroke", { Color = color, Thickness = th, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.FredokaOne,
		TextColor3 = WHITE,
		TextScaled = true,
	}, nil)
	for k, v in props do
		(l :: any)[k] = v
	end
	new("UIStroke", { Color = DARK, Thickness = 2 }, l)
	l.Parent = parent
	return l
end

-- DOMAIN button
local domainBtn = new("TextButton", {
	Name = "DomainButton",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromOffset(80, 80),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.15,
	Text = "",
	AutoButtonColor = true,
}, nil)
task.spawn(function() -- in the HUD under DANCE: scaled, hidden in scenes and on seats together with it
	local hud = localPlayer:WaitForChild("PlayerGui"):WaitForChild("InfluencerCratesUI")
	domainBtn.Parent = hud:WaitForChild("SideActions"):WaitForChild("Inner")
end)
corner(domainBtn, UDim.new(1, 0))
local domainStroke = stroke(domainBtn, GOLD, 3)
local domainGrad = new("UIGradient", { Rotation = 0 }, domainStroke)
local domainTitle = label(domainBtn, {
	Size = UDim2.new(0.86, 0, 0.32, 0),
	Position = UDim2.new(0.07, 0, 0.26, 0),
	Text = "DOMAIN",
})
local domainSub = label(domainBtn, {
	Size = UDim2.new(0.7, 0, 0.2, 0),
	Position = UDim2.new(0.15, 0, 0.6, 0),
	Text = if isTouch then "" else "[" .. Keys.Label("Domain") .. "]",
	TextColor3 = Color3.fromRGB(200, 190, 235),
})

local challengeBtn = new("TextButton", {
	Name = "ChallengeButton",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(0, -12, 0.5, 0), -- left of DOMAIN: below it is the thumb zone of FIRE / ALT
	Size = UDim2.fromOffset(160, 62),
	BackgroundColor3 = RED,
	Text = "",
	Visible = false,
	AutoButtonColor = true,
}, domainBtn)
corner(challengeBtn)
stroke(challengeBtn, WHITE, 2)
label(challengeBtn, { Size = UDim2.new(0.9, 0, 0.5, 0), Position = UDim2.new(0.05, 0, 0.06, 0), Text = "CHALLENGE" })
local challengeName = label(challengeBtn, {
	Size = UDim2.new(0.9, 0, 0.34, 0),
	Position = UDim2.new(0.05, 0, 0.58, 0),
	Text = "",
	TextColor3 = Color3.fromRGB(255, 235, 200),
})
local challengeTarget: Player? = nil

local function toggleDomain()
	if localPlayer:GetAttribute("InDomainClash") == true then
		return
	end
	sfx("Click")
	actionRemote:FireServer("Toggle")
end

domainBtn.Activated:Connect(toggleDomain)
challengeBtn.Activated:Connect(function()
	if challengeTarget then
		sfx("Select")
		actionRemote:FireServer("Challenge", challengeTarget.UserId)
		challengeBtn.Visible = false
	end
end)

Keys.OnPress("Domain", toggleDomain)

-- Challenge received card
local inviteCard = new("Frame", {
	Name = "ChallengeCard",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 96),
	Size = UDim2.fromOffset(360, 128),
	BackgroundColor3 = DARK,
	BackgroundTransparency = 0.08,
	Visible = false,
}, gui)
corner(inviteCard)
stroke(inviteCard, RED, 3)
local inviteText = label(inviteCard, {
	Size = UDim2.new(0.92, 0, 0.38, 0),
	Position = UDim2.new(0.04, 0, 0.06, 0),
	Text = "",
})
local function cardButton(text: string, color: Color3, x: number): TextButton
	local b = new("TextButton", {
		Size = UDim2.new(0.42, 0, 0.32, 0),
		Position = UDim2.new(x, 0, 0.5, 0),
		BackgroundColor3 = color,
		Text = "",
		AutoButtonColor = true,
	}, inviteCard)
	corner(b)
	label(b, { Size = UDim2.new(0.9, 0, 0.8, 0), Position = UDim2.new(0.05, 0, 0.1, 0), Text = text })
	return b
end
local acceptBtn = cardButton("ACCEPT", GREEN, 0.05)
local declineBtn = cardButton("NO", RED, 0.53)
local inviteTimer = new("Frame", {
	Size = UDim2.new(1, 0, 0, 5),
	Position = UDim2.new(0, 0, 1, -5),
	BackgroundColor3 = GOLD,
	BorderSizePixel = 0,
}, inviteCard)
local inviteFrom: number? = nil
local inviteToken = 0

local function closeInvite(accept: boolean?)
	if inviteFrom and accept ~= nil then
		actionRemote:FireServer("Respond", inviteFrom, accept)
	end
	inviteFrom = nil
	inviteCard.Visible = false
end
acceptBtn.Activated:Connect(function()
	sfx("Select")
	closeInvite(true)
end)
declineBtn.Activated:Connect(function()
	sfx("Back")
	closeInvite(false)
end)

Remotes.Event("DomainChallenge").OnClientEvent:Connect(function(fromUserId, fromName, expiresIn)
	if type(fromUserId) ~= "number" or localPlayer:GetAttribute("InDomainClash") == true then
		return
	end
	inviteToken += 1
	local token = inviteToken
	inviteFrom = fromUserId
	inviteText.Text = tostring(fromName) .. " challenges you to a DOMAIN CLASH!"
	inviteCard.Visible = true
	inviteCard.Size = UDim2.fromOffset(300, 106)
	TweenService:Create(inviteCard, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(360, 128) }):Play()
	inviteTimer.Size = UDim2.new(1, 0, 0, 5)
	local life = tonumber(expiresIn) or D.ChallengeExpire
	TweenService:Create(inviteTimer, TweenInfo.new(life, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 5) }):Play()
	sfx("AlarmBeep")
	task.delay(life, function()
		if inviteToken == token and inviteFrom == fromUserId then
			closeInvite(nil)
		end
	end)
end)

-- Clash HUD (participants)
local clashHud = new("Frame", {
	Name = "ClashHud",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 70),
	Size = UDim2.new(0.6, 0, 0, 110),
	BackgroundTransparency = 1,
	Visible = false,
}, gui)
new("UISizeConstraint", { MaxSize = Vector2.new(620, 110) }, clashHud)
local vsText = label(clashHud, {
	Size = UDim2.new(1, 0, 0, 30),
	Text = "DOMAIN CLASH",
	TextColor3 = GOLD,
})
local barBack = new("Frame", {
	Position = UDim2.new(0, 0, 0, 38),
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundColor3 = RED,
	BorderSizePixel = 0,
}, clashHud)
corner(barBack, UDim.new(0, 10))
stroke(barBack, WHITE, 3)
local barFill = new("Frame", {
	Size = UDim2.new(0.5, 0, 1, 0),
	BackgroundColor3 = GOLD,
	BorderSizePixel = 0,
}, barBack)
corner(barFill, UDim.new(0, 10))
local barSpark = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.fromOffset(16, 52),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	ZIndex = 3,
}, barBack)
corner(barSpark, UDim.new(1, 0))
local myName = label(barBack, {
	Size = UDim2.new(0.45, 0, 0.7, 0),
	Position = UDim2.new(0.02, 0, 0.15, 0),
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "YOU",
	ZIndex = 4,
})
local oppName = label(barBack, {
	Size = UDim2.new(0.45, 0, 0.7, 0),
	Position = UDim2.new(0.53, 0, 0.15, 0),
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = "",
	ZIndex = 4,
})
local timerText = label(clashHud, {
	Size = UDim2.new(0.3, 0, 0, 28),
	Position = UDim2.new(0.35, 0, 0, 78),
	Text = "",
})

local tapLayer = new("TextButton", {
	Name = "TapLayer",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	Visible = false,
	ZIndex = 0,
}, gui)
local tapText = label(gui, {
	Name = "TapText",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.72, 0),
	Size = UDim2.fromOffset(420, 90),
	Text = "",
	TextColor3 = GOLD,
	Visible = false,
})
local bigText = label(gui, {
	Name = "BigText",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.42, 0),
	Size = UDim2.fromOffset(640, 120),
	Text = "",
	Visible = false,
})
local rewardText = label(gui, {
	Name = "RewardText",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.53, 0),
	Size = UDim2.fromOffset(520, 46),
	Text = "",
	TextColor3 = GOLD,
	Visible = false,
})

local tapTimes: { number } = {}
local tapCombo = 0
local lastTapAt = 0
local function doTap()
	if not clash or clash.Phase ~= "Fight" then
		return
	end
	if localPlayer.UserId ~= clash.A.UserId and localPlayer.UserId ~= clash.B.UserId then
		return
	end
	local t = os.clock()
	while tapTimes[1] and t - tapTimes[1] > 1 do
		table.remove(tapTimes, 1)
	end
	if #tapTimes >= TAP_LIMIT then
		return
	end
	table.insert(tapTimes, t)
	actionRemote:FireServer("Tap")
	tapCombo = if t - lastTapAt < 0.35 then tapCombo + 1 else 1
	lastTapAt = t
	sfx("Tick", { Pitch = 0.9 + math.min(tapCombo, 30) * 0.03, Volume = 0.3 })
	tapText.Rotation = (math.random() - 0.5) * 14
	tapText.Size = UDim2.fromOffset(500, 110)
	TweenService:Create(tapText, TweenInfo.new(0.12), { Size = UDim2.fromOffset(420, 90) }):Play()
	barSpark.Size = UDim2.fromOffset(24, 66)
	TweenService:Create(barSpark, TweenInfo.new(0.12), { Size = UDim2.fromOffset(16, 52) }):Play()
	kick(0.12)
end
tapLayer.Activated:Connect(doTap)

local tapBound = false
local function setTapBinding(on: boolean)
	if on == tapBound then
		return
	end
	tapBound = on
	if on then
		ContextActionService:BindActionAtPriority("DomainClashTap", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				doTap()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 50, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonR2)
	else
		ContextActionService:UnbindAction("DomainClashTap")
	end
end

local bannerToken = 0
local function showBanner(text: string, color: Color3, reward: string?)
	bannerToken += 1
	local token = bannerToken
	bigText.Text = text
	bigText.TextColor3 = color
	bigText.Visible = true
	bigText.TextTransparency = 0
	bigText.Size = UDim2.fromOffset(900, 170)
	TweenService:Create(bigText, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(640, 120) }):Play()
	rewardText.Visible = reward ~= nil and reward ~= ""
	rewardText.Text = reward or ""
	rewardText.TextTransparency = 0
	task.delay(2.6, function()
		if bannerToken ~= token then
			return
		end
		TweenService:Create(bigText, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		TweenService:Create(rewardText, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		task.wait(0.45)
		if bannerToken == token then
			bigText.Visible = false
			rewardText.Visible = false
		end
	end)
end

----------------------------------------------------------------------
-- Clash state from the server
----------------------------------------------------------------------
local countdownShown: { [number]: boolean } = {}

local function amIn(state: any): (boolean, boolean)
	local id = localPlayer.UserId
	if state.A.UserId == id then
		return true, true
	elseif state.B.UserId == id then
		return true, false
	end
	return false, false
end

local function onEnd(state: any)
	local mine, _ = amIn(state)
	local pa = DomainBots.ById(state.A.UserId)
	local pb = DomainBots.ById(state.B.UserId)
	local where = (cfx and cfx.Core.Position) or (rootOf(pa) and (rootOf(pa) :: BasePart).Position)
	if where then
		local color = if state.Winner == state.A.UserId then colorOf(pa) elseif state.Winner == state.B.UserId then colorOf(pb) else WHITE
		burstRing(where, color, 30)
		sfxAt("Boom", where, { Volume = 0.8 })
	end
	destroyClashFx()
	for _, p in { pa, pb } do
		local d = p and domes[p]
		if d then
			d.Push = 1
		end
	end
	if clash and clash.Id == state.Id then
		clash = nil
	end
	countdownShown[state.Id] = nil
	if not mine then
		return
	end
	clashHud.Visible = false
	tapLayer.Visible = false
	tapText.Visible = false
	setTapBinding(false)
	shakeBase = 0
	saturateTarget = 0
	kick(1.2)
	local reward: string? = nil
	local r = state.Rewards and state.Rewards[tostring(localPlayer.UserId)]
	if r then
		reward = "+" .. fmt(r.Fame or 0) .. " FAME"
		if (r.Cash or 0) > 0 then
			reward ..= "   +$" .. fmt(r.Cash)
		end
	end
	if state.Winner == localPlayer.UserId then
		flash(1, GOLD)
		showBanner("DOMAIN WON!", GOLD, reward)
		sfx("BattleWin")
	elseif state.Winner == 0 then
		flash(0.6, WHITE)
		showBanner("DRAW!", WHITE, reward)
		sfx("Announce")
	else
		flash(0.5, Color3.fromRGB(160, 160, 190))
		showBanner("DOMAIN BROKEN", Color3.fromRGB(200, 190, 235), (reward or "") .. (if reward then "  -  " else "") .. "Nothing lost!")
		sfx("BattleLose")
	end
end

Remotes.Event("DomainClashState").OnClientEvent:Connect(function(state)
	if type(state) ~= "table" or type(state.A) ~= "table" or type(state.B) ~= "table" then
		return
	end
	if state.Phase == "End" then
		onEnd(state)
		return
	end
	local isNew = clash == nil or clash.Id ~= state.Id
	local mine, imA = amIn(state)
	-- several clashes can run at once on a server: keep my own, else the nearest new one
	if clash and clash.Id ~= state.Id then
		local curMine = amIn(clash)
		if curMine and not mine then
			return
		end
		if not mine then
			local me = rootOf(localPlayer)
			local ra = rootOf(DomainBots.ById(state.A.UserId))
			local rc = rootOf(DomainBots.ById(clash.A.UserId))
			if me and ra and rc and (ra.Position - me.Position).Magnitude > (rc.Position - me.Position).Magnitude then
				return
			end
		end
	end
	clash = state
	if isNew then
		local pa = DomainBots.ById(state.A.UserId)
		local ra = rootOf(pa)
		if ra then
			sfxAt("BattleStart", ra.Position, { Volume = 0.8 })
		end
		if mine then
			flash(1, WHITE)
			kick(1)
			saturateTarget = 0.35
			inviteCard.Visible = false
			inviteFrom = nil
			challengeBtn.Visible = false
			local opp = if imA then state.B else state.A
			oppName.Text = tostring(opp.Name)
			myName.Text = "YOU"
			barFill.BackgroundColor3 = colorOf(localPlayer)
			local oppPlayer = DomainBots.ById(opp.UserId)
			barBack.BackgroundColor3 = colorOf(oppPlayer):Lerp(RED, 0.35)
			vsText.Text = "DOMAIN CLASH  vs  " .. tostring(opp.Name)
			clashHud.Visible = true
			tapLayer.Visible = true
			tapText.Visible = true
			tapText.Text = "GET READY..."
			setTapBinding(true)
		end
	end
	if mine then
		local myBar = if imA then state.Bar else -state.Bar
		local share = math.clamp(0.5 + 0.5 * myBar, 0, 1)
		TweenService:Create(barFill, TweenInfo.new(0.12), { Size = UDim2.new(share, 0, 1, 0) }):Play()
		TweenService:Create(barSpark, TweenInfo.new(0.12), { Position = UDim2.new(share, 0, 0.5, 0) }):Play()
		shakeBase = if state.Phase == "Fight" then 0.06 + 0.22 * math.abs(state.Bar) else 0.04
		local tnow = serverNow()
		if state.Phase == "Intro" then
			local left = math.max(0, state.StartsAt - tnow)
			timerText.Text = ""
			tapText.Text = if left > 0.75 then "GET READY..." else "CLASH!"
		else
			if not countdownShown[state.Id] then
				countdownShown[state.Id] = true
				flash(0.6, colorOf(localPlayer))
				sfx("BattleSpecial")
			end
			timerText.Text = string.format("%.1f", math.max(0, state.EndsAt - tnow))
			tapText.Text = if isTouch then "TAP TAP TAP!" else "CLICK / SPACE!"
		end
	end
end)

----------------------------------------------------------------------
-- Per-frame: domes, button state, challenge target, clash fx
----------------------------------------------------------------------
local function findChallengeTarget(): Player?
	if localPlayer:GetAttribute("DomainOpen") ~= true or localPlayer:GetAttribute("InDomainClash") == true then
		return nil
	end
	local me = rootOf(localPlayer)
	if not me then
		return nil
	end
	local range = (tonumber(localPlayer:GetAttribute("DomainRadius")) or 15) + D.ChallengeRangeBonus
	local best, bestD = nil, math.huge
	for _, p in DomainBots.Fighters() do
		if p ~= localPlayer and p:GetAttribute("InDomainClash") ~= true and p:GetAttribute("DomainOpen") ~= true then
			local r = rootOf(p)
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if r and hum and hum.Health > 0 and not hum.SeatPart and not char:GetAttribute("Knocked") and not char:GetAttribute("Disguise") then
				local dist = (r.Position - me.Position).Magnitude
				if dist <= range and dist < bestD then
					best, bestD = p, dist
				end
			end
		end
	end
	return best
end

local scanAt, buttonAt = 0, 0
local gradColor: Color3? = nil
RunService.RenderStepped:Connect(function(dt)
	-- domes
	for _, p in DomainBots.Fighters() do
		local d = domes[p]
		local want = wantsDome(p)
		if want and (not d or d.Closing) then
			if d then
				d.Closing = false
			else
				d = buildDome(p)
			end
		elseif not want and d and not d.Closing then
			d.Closing = true
		end
	end
	for p, d in domes do
		if p.Parent ~= Players then
			destroyDome(d)
		else
			updateDome(d, dt)
		end
	end
	-- clash fx
	if clash then
		local ok, err = pcall(updateClashFx, dt)
		if not ok then
			warn("[DomainClash] fx: " .. tostring(err))
		end
	elseif cfx then
		destroyClashFx()
	end
	-- DOMAIN button. 20x a second: every change here makes the engine draw the whole HUD layer again.
	local t = os.clock()
	if t < buttonAt then
		return
	end
	buttonAt = t + 0.05
	local open = localPlayer:GetAttribute("DomainOpen") == true
	local inClash = localPlayer:GetAttribute("InDomainClash") == true
	local readyAt = tonumber(localPlayer:GetAttribute("DomainReadyAt")) or 0
	local left = readyAt - serverNow()
	local myColor = colorOf(localPlayer)
	domainGrad.Rotation = (t * 120) % 360
	if gradColor ~= myColor then
		gradColor = myColor
		domainGrad.Color = ColorSequence.new(myColor, WHITE)
	end
	if inClash then
		domainTitle.Text = "CLASH!"
		domainBtn.BackgroundColor3 = RED
	elseif open then
		local untilT = tonumber(localPlayer:GetAttribute("DomainUntil")) or 0
		domainTitle.Text = "CLOSE"
		domainSub.Text = string.format("%ds", math.max(0, math.ceil(untilT - serverNow())))
		domainBtn.BackgroundColor3 = myColor:Lerp(DARK, 0.45)
	elseif left > 0 then
		domainTitle.Text = string.format("%ds", math.ceil(left))
		domainSub.Text = ""
		domainBtn.BackgroundColor3 = DARK
	else
		domainTitle.Text = "DOMAIN"
		domainSub.Text = if isTouch then "" else "[" .. Keys.Label("Domain") .. "]"
		domainBtn.BackgroundColor3 = DARK
	end
	-- challenge target (4x a second is enough)
	if t >= scanAt then
		scanAt = t + 0.25
		challengeTarget = findChallengeTarget()
		challengeBtn.Visible = challengeTarget ~= nil
		if challengeTarget then
			challengeName.Text = challengeTarget.DisplayName
		end
	end
end)

Players.PlayerRemoving:Connect(function(p)
	local d = domes[p]
	if d then
		destroyDome(d)
	end
end)

-- respawn mid-clash: server ends it, but make sure the HUD never sticks
localPlayer.CharacterAdded:Connect(function()
	if clash and amIn(clash) then
		clashHud.Visible = false
		tapLayer.Visible = false
		tapText.Visible = false
		setTapBinding(false)
		shakeBase = 0
		saturateTarget = 0
	end
end)
