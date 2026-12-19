-- PlotService: plot assignment, the tiered base building (BasePlan + BaseBuilder), slots, lock gate,
-- shield, collector, turret, build terminal. Everything is built from parts at runtime.
-- The base is ONE building upgraded piece by piece (Wood -> Stone -> Steel -> Neon); players buy
-- upgrades in the BUILD menu (client UI/BaseBuild -> remote BaseUpgrade) or at the BuildTerminal.
--
-- Plot-local space: origin = Base top center, +Z = towards the plot front / entrance (plaza).
-- All public functions accept both `PlotService.X(player)` and `PlotService:X(player)`.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local BasePlan = Config.BasePlan
local BaseBuilder = require(script.Parent.Parent.BaseBuilder)


local PlotService = {}
PlotService.PlotAssigned = Signal.new() -- (player, plot)
PlotService.SlotsChanged = Signal.new() -- (player)
PlotService.UnboxPadsChanged = Signal.new() -- (player)

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local EXTRA_SLOTS = 5
local COLLECT_RANGE = 30
local GATE_OPENING = 24
local RISE_TIME = 0.75

local NEON = Enum.Material.Neon
local SMOOTH = Enum.Material.SmoothPlastic
local FRONT_FACE = Enum.NormalId.Back -- the face whose normal points to local +Z (plot front)

local COL_OK = Color3.fromRGB(80, 255, 120)
local COL_BAD = Color3.fromRGB(255, 80, 80)
local COL_INFO = Color3.fromRGB(120, 200, 255)
local COL_GOLD = Color3.fromRGB(255, 200, 40)
local COL_CYAN = Color3.fromRGB(0, 220, 255)
local COL_PINK = Color3.fromRGB(255, 60, 200)

----------------------------------------------------------------------
-- Types / state
----------------------------------------------------------------------
type PlotInfo = {
	Plot: Model,
	Index: number,
	Base: BasePart,
	Frame: CFrame,
	HalfX: number,
	HalfZ: number,
	EntranceZ: number,
	Decor: Folder,
	Owned: Folder,
	Barrier: BasePart,
	HeaderLabel: TextLabel?,
	StatusLabel: TextLabel?,
	Avatar: ImageLabel?,
	CollectorLabel: TextLabel?,
	Shield: BasePart,
	BasePads: { BasePart },
	VipPads: { BasePart },
	VipLabel: TextLabel?,
	CrateDropZone: BasePart,
	UnboxPads: { BasePart },
	Terminal: BasePart?,
	ThemeTiles: { { Part: BasePart, Odd: boolean, Color: Color3, Material: Enum.Material } },
	ThemeAccents: { { Part: BasePart, Color: Color3, Material: Enum.Material } },
	ThemeTier: number,
	Owner: Player?,
}

type PlayerState = {
	Player: Player,
	Info: PlotInfo,
	LockedUntil: number,
	LockReadyAt: number,
	LockVisual: boolean,
	Buildings: { [string]: Model },
	TurretHead: BasePart?,
	TurretBarrel: BasePart?,
	BillboardLabel: TextLabel?,
	Slots: { CFrame },
	HasExtra: boolean,
	CharConn: RBXScriptConnection?,
	LastToggle: number,
	LastCollect: number,
	LastNeedMsg: number,
	BuyBusy: boolean,
	TurretCooldown: { [Player]: number },
	Tick: number,
}

local plotInfos: { PlotInfo } = {}
local infoByPlot: { [Model]: PlotInfo } = {}
local states: { [Player]: PlayerState } = {}
local padTarget: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local barrierDebounce: { [Player]: number } = {}
local collectDebounce: { [Player]: number } = {}

----------------------------------------------------------------------
-- Generic helpers
----------------------------------------------------------------------
local function norm(...: any): ...any
	if (...) == PlotService then
		return select(2, ...)
	end
	return ...
end

-- Calls another service's function regardless of whether it was defined with `.` or `:`.
local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local svc = Registry[svcName]
	if type(svc) ~= "table" then
		return false, nil
	end
	local fn = svc[fnName]
	if type(fn) ~= "function" then
		return false, nil
	end
	local n = select("#", ...)
	local useSelf = false
	local okInfo, nparams, variadic = pcall(debug.info, fn, "a")
	if okInfo and type(nparams) == "number" then
		if nparams == 0 and variadic then
			useSelf = false -- vararg functions normalise self themselves
		elseif nparams > n then
			useSelf = true
		end
	end
	local ok, res
	if useSelf then
		ok, res = pcall(fn, svc, ...)
	else
		ok, res = pcall(fn, ...)
	end
	if not ok then
		warn(string.format("[PlotService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function getData(player: Player): any
	local ok, data = call("DataService", "Get", player)
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

local function push(player: Player)
	if player.Parent == Players then
		call("DataService", "Push", player)
	end
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if player.Parent ~= Players then
		return
	end
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function hasPass(player: Player, key: string): boolean
	local ok, v = call("MonetizationService", "HasPass", player, key)
	return ok and v == true
end

local function isPlayer(p: any): boolean
	return typeof(p) == "Instance" and p:IsA("Player")
end

local function fmtTime(s: number): string
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function playerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	while model do
		local p = Players:GetPlayerFromCharacter(model)
		if p then
			return p
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function aliveRoot(player: Player): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or hum.Health <= 0 or not root then
		return nil
	end
	return root
end

----------------------------------------------------------------------
-- Part factory
----------------------------------------------------------------------
local function mk(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if material == NEON then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

local function ghost(p: BasePart): BasePart
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, color: Color3, bg: Color3?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 30
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = bg and 0 or 1
	if bg then
		tl.BackgroundColor3 = bg
	end
	tl.Text = text
	tl.TextColor3 = color
	tl.TextScaled = true
	tl.Font = Enum.Font.GothamBlack
	tl.TextStrokeTransparency = 0.3
	tl.TextStrokeColor3 = Color3.new(0, 0, 0)
	tl.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = tl
	return tl
end

local function billboard(adornee: BasePart, parent: Instance, sizeStuds: Vector2, offsetY: number, maxDist: number?): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Adornee = adornee
	bb.Size = UDim2.fromScale(sizeStuds.X, sizeStuds.Y)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.MaxDistance = maxDist or 90
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.Parent = parent
	return bb
end

local function label(parent: Instance, text: string, color: Color3, pos: UDim2, size: UDim2): TextLabel
	local tl = Instance.new("TextLabel")
	tl.BackgroundTransparency = 1
	tl.Position = pos
	tl.Size = size
	tl.Text = text
	tl.TextColor3 = color
	tl.TextScaled = true
	tl.Font = Enum.Font.GothamBlack
	tl.TextStrokeTransparency = 0.2
	tl.Parent = parent
	return tl
end

-- Vertical ring (circle in the local XY plane of `center`) made from neon segments.
local function ring(parent: Instance, center: CFrame, radius: number, thick: number, color: Color3, segments: number)
	local seg = (2 * math.pi * radius / segments) * 1.08
	for i = 0, segments - 1 do
		local a = (i / segments) * 2 * math.pi
		local cf = center * CFrame.new(radius * math.cos(a), radius * math.sin(a), 0) * CFrame.Angles(0, 0, a + math.pi / 2)
		mk(parent, "Ring", Vector3.new(seg, thick, thick), cf, color, NEON)
	end
end

local function cylinderUp(parent: Instance, name: string, diameter: number, height: number, cf: CFrame, color: Color3, material: Enum.Material?): Part
	-- Cylinder axis is X; rotate so it stands upright. cf = bottom center.
	return mk(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		Enum.PartType.Cylinder
	)
end

local function light(part: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------
local function burst(at: CFrame, color: Color3)
	local p = ghost(mk(workspace, "BuildFX", Vector3.new(1, 1, 1), at, color))
	p.Transparency = 1
	local att = Instance.new("Attachment")
	att.Parent = p
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.Speed = NumberRange.new(18, 38)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Lifetime = NumberRange.new(0.8, 1.6)
	pe.Acceleration = Vector3.new(0, -35, 0)
	pe.Drag = 1.5
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.5, COL_GOLD),
		ColorSequenceKeypoint.new(1, COL_PINK),
	})
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-200, 200)
	pe.Parent = att
	local sparkle = pe:Clone()
	sparkle.Speed = NumberRange.new(4, 10)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Acceleration = Vector3.new(0, 6, 0)
	sparkle.Color = ColorSequence.new(Color3.new(1, 1, 1))
	sparkle.Parent = att
	local snd = Instance.new("Sound")
	snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	snd.Volume = 0.6
	snd.Parent = p
	task.defer(function()
		pe:Emit(90)
		sparkle:Emit(40)
		snd:Play()
	end)
	Debris:AddItem(p, 3)
end

-- Parts rise from below into place, lower parts first.
local function riseAnimate(model: Instance, height: number)
	local parts = {}
	local minY = math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			minY = math.min(minY, d.Position.Y)
		end
	end
	local drop = math.max(height, 4) + 2
	for _, p in parts do
		local target = p.CFrame
		p.CFrame = target - Vector3.new(0, drop, 0)
		local delay = math.clamp((target.Position.Y - minY) / math.max(height, 1), 0, 1) * 0.45
		task.delay(delay, function()
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(RISE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = target }):Play()
			end
		end)
	end
end

local function laser(from: Vector3, to: Vector3)
	local dist = (to - from).Magnitude
	local beam = ghost(mk(workspace, "TurretLaser", Vector3.new(0.35, 0.35, dist), CFrame.lookAt((from + to) / 2, to), COL_BAD, NEON))
	light(beam, COL_BAD, 10, 1.5)
	TweenService:Create(beam, TweenInfo.new(0.35), { Transparency = 1, Size = Vector3.new(0.05, 0.05, dist) }):Play()
	Debris:AddItem(beam, 0.4)
	local hit = ghost(mk(workspace, "LaserHit", Vector3.new(1, 1, 1), CFrame.new(to), COL_BAD, NEON, Enum.PartType.Ball))
	TweenService:Create(hit, TweenInfo.new(0.35), { Transparency = 1, Size = Vector3.new(5, 5, 5) }):Play()
	Debris:AddItem(hit, 0.4)
end

----------------------------------------------------------------------
-- Building definitions helpers
----------------------------------------------------------------------
local function owns(data: any, id: string): boolean
	return BasePlan.Tier(data, id) > 0
end

----------------------------------------------------------------------
-- Plot decor (built once for every plot)
----------------------------------------------------------------------
local function setupPlot(plot: Model): PlotInfo?
	local base = (plot.PrimaryPart or plot:FindFirstChild("Base")) :: BasePart?
	if not base or not base:IsA("BasePart") then
		warn("[PlotService] plot without Base: " .. plot:GetFullName())
		return nil
	end
	local frame = base.CFrame * CFrame.new(0, base.Size.Y / 2, 0)
	local ref = plot:FindFirstChild("Entrance") or plot:FindFirstChild("Collector")
	if ref and ref:IsA("BasePart") then
		if frame:PointToObjectSpace(ref.Position).Z < -1 then
			frame = frame * CFrame.Angles(0, math.pi, 0) -- make +Z point to the front
		end
	end
	local hx, hz = base.Size.X / 2, base.Size.Z / 2
	local ez = 30
	local ent = plot:FindFirstChild("Entrance")
	if ent and ent:IsA("BasePart") then
		ez = math.clamp(frame:PointToObjectSpace(ent.Position).Z, 10, hz - 2)
	end
	local index = tonumber(plot:GetAttribute("Index")) or tonumber(string.match(plot.Name, "%d+")) or (#plotInfos + 1)

	local old = plot:FindFirstChild("Tycoon")
	if old then
		old:Destroy()
	end
	local oldDrop = plot:FindFirstChild("CrateDropZone")
	if oldDrop then
		oldDrop:Destroy()
	end
	local oldUnbox = plot:FindFirstChild("UnboxPads")
	if oldUnbox then
		oldUnbox:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Tycoon"
	root.Parent = plot
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = root
	local owned = Instance.new("Folder")
	owned.Name = "Owned"
	owned.Parent = root
	if not plot:FindFirstChild("Influencers") then
		local f = Instance.new("Folder")
		f.Name = "Influencers"
		f.Parent = plot
	end

	local function L(x: number, y: number, z: number): CFrame
		return frame * CFrame.new(x, y, z)
	end

	-- checkerboard floor (re-skinned per building tier by applyTheme)
	local themeTiles = {}
	local themeAccents = {}
	local tile = 10
	local nx, nz = math.floor(base.Size.X / tile), math.floor(base.Size.Z / tile)
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local x = -hx + tile / 2 + ix * tile
			local z = -hz + tile / 2 + iz * tile
			local c = ((ix + iz) % 2 == 0) and Color3.fromRGB(48, 48, 60) or Color3.fromRGB(62, 60, 78)
			local t = mk(decor, "Tile", Vector3.new(tile - 0.15, 0.1, tile - 0.15), L(x, 0.05, z), c, Enum.Material.Slate)
			t.CanQuery = false
			table.insert(themeTiles, { Part = t, Odd = (ix + iz) % 2 == 1, Color = c, Material = Enum.Material.Slate })
		end
	end

	-- glowing paths: main path from the entrance to the base slots, cross path in front of the studios.
	-- Every overlapping flat layer has its own top height (local Y above the Base top), >= 0.04 apart,
	-- so no two visible faces are coplanar (that was the flickering):
	--   tiles 0.10 | CrossPath 0.18 | Path 0.22 | CrossGlow 0.26 | PathArrow 0.27 | PathGlow 0.30 | CrateDropZone 0.30
	--   BaseStageGlow 0.34 | DropZoneGuides 0.34 | DropZoneTrim 0.36/0.42 | BaseStage 0.40 | Map spawn pad 0.40 | button rims 0.40
	local pathLen = hz + 6
	local pz = (hz + (-6)) / 2
	local dropZ = 37.5
	local dropHalfD = 3
	local dropGapBack = dropZ - dropHalfD - 0.36
	local dropGapFront = dropZ + dropHalfD + 0.36
	local function flat(name: string, size: Vector3, x: number, top: number, z: number, color: Color3, material: Enum.Material): BasePart
		return mk(decor, name, size, L(x, top - size.Y / 2, z), color, material)
	end
	flat("Path", Vector3.new(8, 0.14, pathLen), 0, 0.22, pz, Color3.fromRGB(28, 28, 36), Enum.Material.Slate).CanQuery = false
	for _, sx in { -1, 1 } do
		local backEnd = math.min(hz, dropGapBack)
		if backEnd > -6 then
			local len = backEnd - (-6)
			ghost(flat("PathGlow", Vector3.new(0.35, 0.18, len), sx * 4.1, 0.30, (-6 + backEnd) / 2, COL_CYAN, NEON))
		end
		if hz > dropGapFront then
			local len = hz - dropGapFront
			ghost(flat("PathGlow", Vector3.new(0.35, 0.18, len), sx * 4.1, 0.30, (dropGapFront + hz) / 2, COL_CYAN, NEON))
		end
	end
	for i = 0, math.floor(pathLen / 6) - 1 do
		local az = hz - 3 - i * 6
		if az < dropGapBack - 0.2 or az > dropGapFront + 0.2 then
			ghost(flat("PathArrow", Vector3.new(2.4, 0.14, 0.5), 0, 0.27, az, COL_PINK, NEON))
		end
	end

	-- entrance arch with owner name (starting perimeter walls removed; Fence buildings are buyable)
	local archH = 22
	-- MapService builds EntranceArch/EntrancePillar at X = +-13.5; reuse those pillars when they exist so nothing overlaps.
	local mapWalls = plot:FindFirstChild("Walls") or plot:FindFirstChild("EntranceArch")
	local mapPillar = mapWalls and (mapWalls:FindFirstChild("Pillar") or mapWalls:FindFirstChild("EntrancePillar"))
	local postX = GATE_OPENING / 2 + 1
	local postD = 2
	if mapPillar and mapPillar:IsA("BasePart") then
		postX = math.abs(frame:PointToObjectSpace(mapPillar.Position).X)
		postD = mapPillar.Size.Z
	end
	for _, sx in { -1, 1 } do
		if not (mapPillar and mapPillar:IsA("BasePart")) then
			mk(decor, "ArchPost", Vector3.new(2, archH, 2), L(sx * postX, archH / 2, ez), Color3.fromRGB(25, 25, 32), Enum.Material.Metal)
		end
		ghost(mk(decor, "ArchGlow", Vector3.new(0.4, archH - 1, 0.4), L(sx * postX, archH / 2, ez + postD / 2 + 0.05), COL_CYAN, NEON))
	end
	-- top at archH - 0.1 so it does not share the top face with the arch pillars
	local header = mk(decor, "ArchSign", Vector3.new(GATE_OPENING + 4, 3.5, 1.2), L(0, archH - 1.85, ez), Color3.fromRGB(20, 15, 30), Enum.Material.Metal)
	-- the map's own owner sign sits inside this arch sign (faces 0.1 apart -> flicker); hide it,
	-- the ArchSign header shows the owner name instead.
	local mapSign = plot:FindFirstChild("Sign")
	if mapSign and mapSign:IsA("BasePart") then
		mapSign.Transparency = 1
		mapSign.CastShadow = false
		for _, g in mapSign:GetChildren() do
			if g:IsA("SurfaceGui") then
				g.Enabled = false
			end
		end
	end
	local headerLabel = surfaceText(header, FRONT_FACE, "FREE PLOT", Color3.new(1, 1, 1))
	ghost(mk(decor, "ArchNeon", Vector3.new(GATE_OPENING + 4.4, 0.35, 0.35), L(0, archH + 0.2, ez + 0.4), COL_PINK, NEON))

	local statusAnchor = ghost(mk(decor, "StatusAnchor", Vector3.new(1, 1, 1), L(0, archH + 2.5, ez), Color3.new(1, 1, 1)))
	statusAnchor.Transparency = 1
	local sbb = billboard(statusAnchor, statusAnchor, Vector2.new(16, 4), 0, 160)
	local avatar = Instance.new("ImageLabel")
	avatar.BackgroundTransparency = 1
	avatar.Size = UDim2.fromScale(0.22, 0.9)
	avatar.Position = UDim2.fromScale(0, 0.05)
	avatar.Image = ""
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.Parent = avatar
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = avatar
	avatar.Parent = sbb
	local statusLabel = label(sbb, "", Color3.new(1, 1, 1), UDim2.fromScale(0.24, 0.15), UDim2.fromScale(0.76, 0.7))
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- lock barrier (force field in the gate opening)
	local barrier = mk(decor, "LockBarrier", Vector3.new(GATE_OPENING, 14, 0.6), L(0, 7, ez), Color3.fromRGB(255, 40, 80), Enum.Material.ForceField)
	barrier.Transparency = 1
	barrier.CanCollide = false
	barrier.CanQuery = false
	barrier.CastShadow = false

	-- shield bubble (visual only)
	local diag = math.sqrt(base.Size.X ^ 2 + base.Size.Z ^ 2) + 6
	local shield = ghost(mk(decor, "ShieldBubble", Vector3.new(diag, diag, diag), L(0, 0, 0), Color3.fromRGB(80, 200, 255), Enum.Material.ForceField, Enum.PartType.Ball))
	shield.Transparency = 1

	-- base slots: row on the bare floor at the end of the main path
	local basePads = {}
	local nb = Config.Game.BaseSlots
	local stageZ = BaseBuilder.Layout.BaseStage.Z
	local baseStage = flat("BaseStage", Vector3.new(nb * 6 + 2, 0.4, 6), 0, 0.4, stageZ, Color3.fromRGB(30, 30, 40), Enum.Material.Metal)
	baseStage.CanQuery = false
	ghost(flat("BaseStageGlow", Vector3.new(nb * 6 + 2.4, 0.3, 6.4), 0, 0.34, stageZ, COL_PINK, NEON))
	for i = 1, nb do
		local x = (i - (nb + 1) / 2) * 6
		local cf = L(x, 0.4, stageZ)
		local pad = mk(decor, "BaseSlot", Vector3.new(3.4, 0.25, 3.4), cf * CFrame.new(0, 0.125, 0), Color3.fromRGB(45, 45, 60))
		ghost(mk(pad, "Glow", Vector3.new(3.8, 0.1, 3.8), cf * CFrame.new(0, 0.05, 0), COL_CYAN, NEON))
		padTarget[pad] = cf * CFrame.new(0, 0.25, 0)
		table.insert(basePads, pad)
	end

	-- VIP stage (ExtraSlots pass slots), left yard (the building fills the back of the plot)
	local vipPads = {}
	local vx, vz = BaseBuilder.Layout.VipStage.X, BaseBuilder.Layout.VipStage.Z
	local stageW = EXTRA_SLOTS * 4 + 2
	mk(decor, "VipStage", Vector3.new(stageW, 1.2, 8), L(vx, 0.6, vz), Color3.fromRGB(40, 30, 10), Enum.Material.Marble)
	-- trim band just below the stage top (it used to cover the whole stage top with neon)
	ghost(mk(decor, "VipTrim", Vector3.new(stageW + 0.3, 0.25, 8.3), L(vx, 1.0, vz), COL_GOLD, NEON))
	local vipBack = mk(decor, "VipBack", Vector3.new(stageW, 7, 0.6), L(vx, 4.7, vz - 4.3), Color3.fromRGB(25, 20, 10), Enum.Material.Metal)
	local vipLabel = surfaceText(vipBack, FRONT_FACE, "👑 VIP STAGE\n🔒 +5 Slots Pass", COL_GOLD)
	for i = 1, EXTRA_SLOTS do
		local x = vx + (i - (EXTRA_SLOTS + 1) / 2) * 4
		local cf = L(x, 1.2, vz + 0.5)
		local pad = mk(decor, "VipSlot", Vector3.new(3, 0.25, 3), cf * CFrame.new(0, 0.125, 0), Color3.fromRGB(60, 60, 60))
		padTarget[pad] = cf * CFrame.new(0, 0.25, 0)
		table.insert(vipPads, pad)
	end
	for _, sx in { -1, 1 } do
		local post = mk(decor, "VipPillar", Vector3.new(1, 8, 1), L(vx + sx * (stageW / 2 - 0.5), 4.5, vz - 3.5), COL_GOLD, NEON)
		light(post, COL_GOLD, 10, 0.5)
	end

	-- collector decor
	local collectorLabel: TextLabel? = nil
	local collector = plot:FindFirstChild("Collector")
	if collector and collector:IsA("BasePart") then
		local ccf = collector.CFrame * CFrame.new(0, collector.Size.Y / 2, 0)
		-- rim just below the collector top (it used to cover the collector top 0.04 above it -> flicker)
		ghost(mk(decor, "CollectorRing", Vector3.new(collector.Size.X + 1.2, 0.3, collector.Size.Z + 1.2), ccf * CFrame.new(0, -0.23, 0), COL_OK, NEON))
		local cbb = billboard(collector, collector, Vector2.new(8, 3), 4, 80)
		cbb.Name = "CollectorGui"
		label(cbb, "💰 COLLECT", COL_OK, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.4))
		collectorLabel = label(cbb, "$0", Color3.new(1, 1, 1), UDim2.fromScale(0, 0.4), UDim2.fromScale(1, 0.6))
	end

	-- drive-in crate drop-off bay (front driveway apron, outside the gate at z = 30)
	local crateDropZone = ghost(mk(plot, "CrateDropZone", Vector3.new(18, 0.3, 6), L(0, 0.15, dropZ), Color3.fromRGB(10, 48, 62), NEON))
	light(crateDropZone, COL_CYAN, 16, 0.65)
	for _, sz in { -1, 1 } do
		ghost(mk(decor, "DropZoneTrimFB", Vector3.new(18, 0.22, 0.35), L(0, 0.25, dropZ + sz * 3.18), COL_CYAN, NEON))
	end
	for _, sx in { -1, 1 } do
		ghost(mk(decor, "DropZoneTrimLR", Vector3.new(0.35, 0.22, 6), L(sx * 9.18, 0.25, dropZ), COL_CYAN, NEON))
		ghost(mk(decor, "DropZoneGuideGold", Vector3.new(0.32, 0.08, 4.2), L(sx * 6.8, 0.30, dropZ), COL_GOLD, NEON))
		ghost(mk(decor, "DropZoneGuideCyan", Vector3.new(0.24, 0.08, 4.2), L(sx * 4.5, 0.30, dropZ), COL_CYAN, NEON))
		for _, sz in { -1, 1 } do
			ghost(mk(decor, "DropZoneCorner", Vector3.new(0.65, 0.28, 0.65), L(sx * 9.18, 0.28, dropZ + sz * 3.18), COL_GOLD, NEON))
		end
	end
	local dbb = billboard(crateDropZone, crateDropZone, Vector2.new(11, 3.2), 4.2, 120)
	dbb.Name = "DropZoneGui"
	local dPanel = Instance.new("Frame")
	dPanel.Size = UDim2.fromScale(1, 1)
	dPanel.BackgroundColor3 = Color3.fromRGB(10, 18, 28)
	dPanel.BackgroundTransparency = 0.22
	dPanel.Parent = dbb
	local dCorner = Instance.new("UICorner")
	dCorner.CornerRadius = UDim.new(0.22, 0)
	dCorner.Parent = dPanel
	local dStroke = Instance.new("UIStroke")
	dStroke.Thickness = 2.5
	dStroke.Color = COL_CYAN
	dStroke.Parent = dPanel
	local dLbl = label(dPanel, "📦 CRATE DROP-OFF\nDrive or Walk Here", Color3.fromRGB(150, 245, 255), UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.88))
	dLbl.Name = "DropZoneLabel"

	-- 6 physical unboxing pads (1..4 unlocked at start, 5 via studio2, 6 via studio4)
	local unboxFolder = Instance.new("Folder")
	unboxFolder.Name = "UnboxPads"
	unboxFolder.Parent = plot
	local unboxPositions = {
		Vector3.new(-9, 0.2, 22.5),
		Vector3.new(-15, 0.2, 22.5),
		Vector3.new(9, 0.2, 22.5),
		Vector3.new(15, 0.2, 22.5),
		Vector3.new(-9, 0.2, 15.5),
		Vector3.new(9, 0.2, 15.5),
	}
	local unboxPads: { BasePart } = {}
	for i, pos in unboxPositions do
		local unlocked = i <= (Config.Game.BaseUnboxPads or 4)
		local pad = mk(
			unboxFolder,
			"UnboxPad_" .. i,
			Vector3.new(4.6, 0.35, 4.6),
			L(pos.X, pos.Y, pos.Z),
			unlocked and Color3.fromRGB(32, 38, 52) or Color3.fromRGB(24, 24, 30),
			Enum.Material.Metal
		)
		pad.CanCollide = true
		pad.Anchored = true
		pad:SetAttribute("UnboxPadIndex", i)
		pad:SetAttribute("Unlocked", unlocked)

		local rim = ghost(mk(
			pad,
			"Rim",
			Vector3.new(5.0, 0.12, 5.0),
			L(pos.X, pos.Y - 0.03, pos.Z),
			unlocked and COL_CYAN or Color3.fromRGB(60, 64, 78),
			unlocked and NEON or SMOOTH
		))
		rim.Name = "Rim"

		local pl = Instance.new("PointLight")
		pl.Name = "PadLight"
		pl.Color = COL_CYAN
		pl.Range = 8
		pl.Brightness = 0.5
		pl.Shadows = false
		pl.Enabled = unlocked
		pl.Parent = pad

		local sg = Instance.new("SurfaceGui")
		sg.Name = "PadSurfaceGui"
		sg.Face = Enum.NormalId.Top
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 35
		sg.LightInfluence = 0.15
		sg.Brightness = 1
		sg.Parent = pad

		local glowFrame = Instance.new("Frame")
		glowFrame.Name = "GlowSurface"
		glowFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		glowFrame.Position = UDim2.fromScale(0.5, 0.5)
		glowFrame.Size = UDim2.fromScale(0.84, 0.84)
		glowFrame.BackgroundColor3 = Color3.fromRGB(10, 82, 108)
		glowFrame.BackgroundTransparency = 0.62
		glowFrame.BorderSizePixel = 0
		glowFrame.Visible = unlocked
		glowFrame.Parent = sg
		local gCorner = Instance.new("UICorner")
		gCorner.CornerRadius = UDim.new(0.14, 0)
		gCorner.Parent = glowFrame
		local gStroke = Instance.new("UIStroke")
		gStroke.Thickness = 3
		gStroke.Color = COL_CYAN
		gStroke.Transparency = 0.22
		gStroke.Parent = glowFrame
		local innerRing = Instance.new("Frame")
		innerRing.Name = "InnerReticle"
		innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
		innerRing.Position = UDim2.fromScale(0.5, 0.5)
		innerRing.Size = UDim2.fromScale(0.42, 0.42)
		innerRing.BackgroundColor3 = COL_CYAN
		innerRing.BackgroundTransparency = 0.85
		innerRing.BorderSizePixel = 0
		innerRing.Parent = glowFrame
		local iCorner = Instance.new("UICorner")
		iCorner.CornerRadius = UDim.new(0.2, 0)
		iCorner.Parent = innerRing
		local iStroke = Instance.new("UIStroke")
		iStroke.Thickness = 2
		iStroke.Color = COL_CYAN
		iStroke.Transparency = 0.3
		iStroke.Parent = innerRing

		if i == 5 or i == 6 then
			local lbb = billboard(pad, pad, Vector2.new(5.4, 1.9), 1.8, 55)
			lbb.Name = "LockGui"
			lbb.Enabled = not unlocked
			local lPanel = Instance.new("Frame")
			lPanel.Size = UDim2.fromScale(1, 1)
			lPanel.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
			lPanel.BackgroundTransparency = 0.45
			lPanel.Parent = lbb
			local lCorner = Instance.new("UICorner")
			lCorner.CornerRadius = UDim.new(0.2, 0)
			lCorner.Parent = lPanel
			local lockText = "🔒 UNBOX PAD #" .. i .. "\n" .. (i == 5 and "Build Loading Bay" or "Steel Loading Bay")
			local lLbl = label(lPanel, lockText, Color3.fromRGB(165, 172, 195), UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84))
			lLbl.Name = "LockLabel"
			lLbl.TextTransparency = 0.2
		end

		table.insert(unboxPads, pad)
	end

	-- build terminal: opens the BUILD menu for the owner
	local tpos = BaseBuilder.Layout.Terminal
	mk(decor, "TerminalBase", Vector3.new(2.6, 0.5, 2), L(tpos.X, 0.25, tpos.Z), Color3.fromRGB(30, 30, 40), Enum.Material.Metal)
	local terminal = mk(decor, "BuildTerminal", Vector3.new(1.8, 3.6, 1.2), L(tpos.X, 2.3, tpos.Z), Color3.fromRGB(40, 40, 52), Enum.Material.Metal)
	local screen = ghost(mk(decor, "TerminalScreen", Vector3.new(1.5, 1.6, 0.1), L(tpos.X, 3.1, tpos.Z + 0.62), COL_GOLD, NEON))
	surfaceText(screen, FRONT_FACE, "🔨 BUILD", Color3.fromRGB(40, 20, 0))
	light(screen, COL_GOLD, 10, 0.6)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuildPrompt"
	prompt.ActionText = "Build & Upgrade"
	prompt.ObjectText = "Base"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = terminal
	local tbb = billboard(terminal, terminal, Vector2.new(7, 1.6), 3.4, 60)
	tbb.Name = "TerminalGui"
	label(tbb, "🔨 BUILD YOUR BASE", COL_GOLD, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

	-- neon decor that becomes wood/stone/steel coloured on lower building tiers
	for _, d in decor:GetChildren() do
		if d:IsA("BasePart") and d.Material == NEON and (string.find(d.Name, "Path") or string.find(d.Name, "Arch") or string.find(d.Name, "BaseStage")) then
			table.insert(themeAccents, { Part = d, Color = d.Color, Material = d.Material })
		end
	end

	local info: PlotInfo = {
		Plot = plot,
		Index = index,
		Base = base,
		Frame = frame,
		HalfX = hx,
		HalfZ = hz,
		EntranceZ = ez,
		Decor = decor,
		Owned = owned,
		Barrier = barrier,
		HeaderLabel = headerLabel,
		StatusLabel = statusLabel,
		Avatar = avatar,
		CollectorLabel = collectorLabel,
		Shield = shield,
		BasePads = basePads,
		VipPads = vipPads,
		VipLabel = vipLabel,
		CrateDropZone = crateDropZone,
		UnboxPads = unboxPads,
		Terminal = terminal,
		ThemeTiles = themeTiles,
		ThemeAccents = themeAccents,
		ThemeTier = 4,
		Owner = nil,
	}

	prompt.Triggered:Connect(function(p)
		if p == info.Owner then
			Remotes.Event("OpenBaseBuild"):FireClient(p)
		else
			local ownerName = info.Owner and info.Owner.DisplayName or "nobody"
			notify(p, "This base belongs to " .. ownerName .. ". Build in your own base!", COL_BAD, 3)
		end
	end)

	-- collector touch
	if collector and collector:IsA("BasePart") then
		collector.Touched:Connect(function(hit)
			local owner = info.Owner
			if not owner then
				return
			end
			local p = playerFromHit(hit)
			if p ~= owner then
				return
			end
			local now = os.clock()
			if (collectDebounce[p] or 0) > now then
				return
			end
			collectDebounce[p] = now + 1.5
			local data = getData(p)
			if data and (tonumber(data.Pending) or 0) > 0 then
				call("InfluencerService", "Collect", p)
			end
		end)
	end

	-- owner passes through the locked barrier
	barrier.Touched:Connect(function(hit)
		local owner = info.Owner
		if not owner or not barrier.CanCollide then
			return
		end
		local p = playerFromHit(hit)
		if p ~= owner then
			return
		end
		local now = os.clock()
		if (barrierDebounce[p] or 0) > now then
			return
		end
		barrierDebounce[p] = now + 0.8
		local root = aliveRoot(p)
		if not root then
			return
		end
		local lp = info.Frame:PointToObjectSpace(root.Position)
		local targetZ = (lp.Z > info.EntranceZ) and (info.EntranceZ - 5) or (info.EntranceZ + 5)
		local look = info.Frame:VectorToWorldSpace(Vector3.new(0, 0, (targetZ < info.EntranceZ) and -1 or 1))
		local pos = info.Frame:PointToWorldSpace(Vector3.new(math.clamp(lp.X, -GATE_OPENING / 2 + 2, GATE_OPENING / 2 - 2), 3.5, targetZ))
		p.Character:PivotTo(CFrame.lookAt(pos, pos + look))
	end)

	return info
end

----------------------------------------------------------------------
-- Per-player plot building
----------------------------------------------------------------------
local function setOwnerLabels(info: PlotInfo, player: Player?)
	local plot = info.Plot
	local text = player and (player.DisplayName .. "'s Studio") or "Empty Plot"
	local sign = plot:FindFirstChild("Sign")
	if sign then
		local ol = sign:FindFirstChild("OwnerLabel", true)
		if ol and ol:IsA("TextLabel") then
			ol.Text = text
		end
	end
	if info.HeaderLabel then
		info.HeaderLabel.Text = player and ("📺 " .. string.upper(player.DisplayName) .. "'S STUDIO") or "FREE PLOT"
	end
	if info.Avatar then
		info.Avatar.Image = player and string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", player.UserId) or ""
	end
	if info.StatusLabel then
		info.StatusLabel.Text = player and player.DisplayName or ""
	end
end

local function slotCFrameOfPad(pad: BasePart): CFrame
	local cf = padTarget[pad] or (pad.CFrame * CFrame.new(0, pad.Size.Y / 2, 0))
	-- face the plot front (+Z local). Pads are axis-aligned with the plot frame, whose LookVector is -Z.
	return cf * CFrame.Angles(0, math.pi, 0)
end

local function setPadActive(pad: BasePart, active: boolean, index: number?)
	if active then
		pad.Name = "Slot"
		pad:SetAttribute("SlotIndex", index)
	else
		pad:SetAttribute("SlotIndex", nil)
	end
end

local function unboxPadCFrame(pad: BasePart): CFrame
	-- top center of the pad, oriented facing local +Z (plot front)
	return pad.CFrame * CFrame.new(0, pad.Size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0)
end

local function isUnboxPadUnlocked(index: number, data: any?): boolean
	local maxPads = Config.Game.MaxUnboxPads or 6
	if index < 1 or index > maxPads then
		return false
	end
	local base = Config.Game.BaseUnboxPads or 4
	if index <= base then
		return true
	end
	return data ~= nil and index <= base + BasePlan.Totals(data).UnboxPads
end

local function setUnboxPadVisual(pad: BasePart, unlocked: boolean)
	pad:SetAttribute("Unlocked", unlocked)
	pad.Color = unlocked and Color3.fromRGB(32, 38, 52) or Color3.fromRGB(24, 24, 30)
	local rim = pad:FindFirstChild("Rim")
	if rim and rim:IsA("BasePart") then
		rim.Color = unlocked and COL_CYAN or Color3.fromRGB(60, 64, 78)
		rim.Material = unlocked and NEON or SMOOTH
	end
	local pl = pad:FindFirstChild("PadLight")
	if pl and pl:IsA("PointLight") then
		pl.Enabled = unlocked
	end
	local sg = pad:FindFirstChild("PadSurfaceGui")
	if sg then
		local glow = sg:FindFirstChild("GlowSurface")
		if glow and glow:IsA("GuiObject") then
			glow.Visible = unlocked
		end
	end
	local lockGui = pad:FindFirstChild("LockGui")
	if lockGui and lockGui:IsA("BillboardGui") then
		lockGui.Enabled = not unlocked
	end
end

local function updateUnboxPads(info: PlotInfo, data: any?)
	for i, pad in info.UnboxPads do
		setUnboxPadVisual(pad, isUnboxPadUnlocked(i, data))
	end
end

local function refreshSlots(state: PlayerState)
	local info = state.Info
	local list: { CFrame } = {}
	local idx = 0
	for _, pad in info.BasePads do
		idx += 1
		setPadActive(pad, true, idx)
		table.insert(list, slotCFrameOfPad(pad))
	end
	local data = getData(state.Player)
	for _, def in BasePlan.Pieces do
		if def.Kind == "Slot" and owns(data, def.Id) then
			local model = state.Buildings[def.Id]
			local pads = model and (model:GetAttribute("HasPads") and model:FindFirstChild("Pads")) or nil
			if pads then
				local ordered = pads:GetChildren()
				table.sort(ordered, function(a, b)
					return (a:GetAttribute("Order") or 0) < (b:GetAttribute("Order") or 0)
				end)
				for _, pad in ordered do
					if pad:IsA("BasePart") then
						idx += 1
						setPadActive(pad, true, idx)
						table.insert(list, slotCFrameOfPad(pad))
					end
				end
			end
		end
	end
	local extra = hasPass(state.Player, "ExtraSlots")
	state.HasExtra = extra
	for _, pad in info.VipPads do
		if extra then
			idx += 1
			setPadActive(pad, true, idx)
			pad.Color = COL_GOLD
			pad.Material = NEON
			table.insert(list, slotCFrameOfPad(pad))
		else
			pad.Name = "VipSlot"
			setPadActive(pad, false)
			pad.Color = Color3.fromRGB(60, 60, 60)
			pad.Material = SMOOTH
		end
	end
	if info.VipLabel then
		info.VipLabel.Text = extra and "👑 VIP STAGE" or "👑 VIP STAGE\n🔒 +5 Slots Pass"
	end
	state.Slots = list
	updateUnboxPads(info, data)
end

-- Re-skin the plot ground and neon decor to match the building tier (0/1 Wood .. 4 Neon).
local GROUND_THEME: { [number]: { A: Color3, B: Color3, Mat: Enum.Material } } = {
	[1] = { A = Color3.fromRGB(96, 138, 70), B = Color3.fromRGB(86, 126, 62), Mat = Enum.Material.Grass },
	[2] = { A = Color3.fromRGB(138, 134, 126), B = Color3.fromRGB(120, 116, 110), Mat = Enum.Material.Cobblestone },
	[3] = { A = Color3.fromRGB(150, 152, 156), B = Color3.fromRGB(132, 134, 138), Mat = Enum.Material.Concrete },
}

local function applyTheme(info: PlotInfo, tier: number)
	tier = math.clamp(tier, 1, 4)
	if info.ThemeTier == tier then
		return
	end
	info.ThemeTier = tier
	local g = GROUND_THEME[tier]
	for _, t in info.ThemeTiles do
		if g then
			t.Part.Color = if t.Odd then g.B else g.A
			t.Part.Material = g.Mat
		else
			t.Part.Color = t.Color
			t.Part.Material = t.Material
		end
	end
	local style = BaseBuilder.Styles[tier]
	for _, a in info.ThemeAccents do
		if tier >= 4 then
			a.Part.Color = a.Color
			a.Part.Material = a.Material
		else
			a.Part.Color = style.Accent
			a.Part.Material = style.AccentMat
		end
	end
end

-- (Re)builds one base piece at the player's current tier for it.
local function buildPiece(state: PlayerState, id: string, animate: boolean)
	local info = state.Info
	local existing = state.Buildings[id]
	if existing then
		existing:Destroy()
		state.Buildings[id] = nil
	end
	local data = getData(state.Player)
	local tier = BasePlan.Tier(data, id)
	local piece = BasePlan.ById[id]
	if tier <= 0 or not piece then
		return
	end
	local ok, built = pcall(BaseBuilder.Build, piece, tier, info.Frame, state.Player.DisplayName)
	if not ok or type(built) ~= "table" then
		warn("[PlotService] base piece " .. id .. " failed: " .. tostring(built))
		return
	end
	local model = built.Model
	model:SetAttribute("OwnerUserId", state.Player.UserId)
	model:SetAttribute("Kind", piece.Kind)
	if #built.Pads > 0 then
		local padsFolder = Instance.new("Folder")
		padsFolder.Name = "Pads"
		padsFolder.Parent = model
		for i, pad in built.Pads do
			padTarget[pad] = pad.CFrame * CFrame.new(0, pad.Size.Y / 2, 0)
			pad:SetAttribute("Order", i)
			pad.Name = "Slot"
			pad.Parent = padsFolder
		end
		model:SetAttribute("HasPads", true)
	end
	if built.TurretHead then
		state.TurretHead = built.TurretHead
		state.TurretBarrel = built.TurretBarrel
	end
	if built.SignLabel then
		state.BillboardLabel = built.SignLabel
	end
	model.Parent = info.Owned
	state.Buildings[id] = model
	if animate then
		riseAnimate(model, built.Height)
		burst(info.Frame * CFrame.new(built.Center), BasePlan.Tiers[tier].Color)
	end
end

local function clearOwned(state: PlayerState)
	state.Info.Owned:ClearAllChildren()
	state.Buildings = {}
	state.TurretHead = nil
	state.TurretBarrel = nil
	state.BillboardLabel = nil
end

local function applySpeedAndJump(player: Player)
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local walkBonus, jumpBonus = PlotService.GetSpeedBonus(player)
	hum.UseJumpPower = true
	hum.JumpPower = 50 + jumpBonus

	local okC, carrying = call("StealService", "IsCarrying", player)
	if not (okC and carrying == true) then
		hum.WalkSpeed = Config.Game.NormalWalkSpeed + walkBonus
	end

	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local existing = root:FindFirstChild("SpeedTrail")
		if walkBonus > 0 then
			if not existing then
				local a0 = Instance.new("Attachment")
				a0.Name = "SpeedTrailA0"
				a0.Position = Vector3.new(0, 0.9, 0.35)
				a0.Parent = root
				local a1 = Instance.new("Attachment")
				a1.Name = "SpeedTrailA1"
				a1.Position = Vector3.new(0, -0.9, 0.35)
				a1.Parent = root
				local tr = Instance.new("Trail")
				tr.Name = "SpeedTrail"
				tr.Attachment0 = a0
				tr.Attachment1 = a1
				tr.Color = ColorSequence.new(COL_CYAN, COL_PINK)
				tr.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.45),
					NumberSequenceKeypoint.new(1, 1),
				})
				tr.Lifetime = 0.28
				tr.MinLength = 0.15
				tr.WidthScale = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.8),
					NumberSequenceKeypoint.new(1, 0.05),
				})
				tr.LightEmission = 0.9
				tr.FaceCamera = true
				tr.Parent = root
			end
		else
			if existing then
				existing:Destroy()
			end
			local a0 = root:FindFirstChild("SpeedTrailA0")
			if a0 then
				a0:Destroy()
			end
			local a1 = root:FindFirstChild("SpeedTrailA1")
			if a1 then
				a1:Destroy()
			end
		end
	end
end

local function buildAllOwned(state: PlayerState)
	local data = getData(state.Player)
	for _, def in BasePlan.Pieces do
		if owns(data, def.Id) then
			buildPiece(state, def.Id, false)
		end
	end
	applyTheme(state.Info, BasePlan.BuildingTier(data))
	refreshSlots(state)
end

----------------------------------------------------------------------
-- Lock / shield visuals
----------------------------------------------------------------------
local function setLockVisual(info: PlotInfo, locked: boolean)
	local b = info.Barrier
	b.CanCollide = locked
	b.CanTouch = true
	b.Transparency = locked and 0 or 1
	if locked then
		if not b:FindFirstChild("LockLight") then
			local l = Instance.new("PointLight")
			l.Name = "LockLight"
			l.Color = Color3.fromRGB(255, 40, 80)
			l.Range = 14
			l.Brightness = 0.9
			l.Parent = b
		end
	else
		local l = b:FindFirstChild("LockLight")
		if l then
			l:Destroy()
		end
	end
end

local function updateLockAttributes(state: PlayerState)
	local plot = state.Info.Plot
	plot:SetAttribute("LockedUntil", state.LockedUntil)
	plot:SetAttribute("LockReadyAt", state.LockReadyAt)
	plot:SetAttribute("Locked", os.time() < state.LockedUntil)
end

----------------------------------------------------------------------
-- Purchase
----------------------------------------------------------------------
local function tryUpgrade(state: PlayerState, id: string)
	local player = state.Player
	local def = BasePlan.ById[id]
	if not def or state.BuyBusy then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local ok, reason, nextTier, price = BasePlan.CanUpgrade(data, id)
	if not ok then
		if reason ~= "MAX" then
			notify(player, "🔒 " .. tostring(reason), COL_BAD, 3)
		end
		return
	end
	state.BuyBusy = true
	local okSpend, spent = call("DataService", "SpendCash", player, price)
	if not okSpend or spent ~= true then
		local now = os.clock()
		if now - state.LastNeedMsg > 1 then
			state.LastNeedMsg = now
			local need = price - (tonumber(data.Cash) or 0)
			notify(player, string.format("You need $%s more for %s!", Config.FormatNumber(math.max(need, 0)), def.Name), COL_BAD, 3)
		end
		state.BuyBusy = false
		return
	end
	if type(data.Base) ~= "table" then
		data.Base = {}
	end
	data.Base[id] = nextTier
	if type(data.Buildings) ~= "table" then
		data.Buildings = {}
	end
	data.Buildings[id] = true
	state.BuyBusy = false
	if states[player] ~= state then
		return -- player left during purchase
	end

	buildPiece(state, id, true)
	if id == BasePlan.GatePiece then
		applyTheme(state.Info, nextTier)
	end
	if def.Kind == "Speed" then
		applySpeedAndJump(player)
	end

	-- XP: tier 1 builds are rewarded by LevelService (new key in data.Buildings); upgrades here
	if nextTier >= 2 then
		local per = (Config.Levels and Config.Levels.XP and Config.Levels.XP.BuildingPerLog) or 10
		call("LevelService", "AddXP", player, math.floor(per * math.log10(math.max(price, 10)) ^ 2), "BaseUpgrade")
	end

	local tierDef = BasePlan.Tiers[nextTier]
	local verb = if nextTier == 1 then "Built" else "Upgraded"
	local msg = string.format("%s %s %s%s! %s", tierDef.Emoji, verb, def.Name, if nextTier > 1 then " to " .. tierDef.Name else "", BasePlan.Describe(def, nextTier))
	notify(player, msg, COL_OK, 4)
	local done, total = BasePlan.TierProgress(data, nextTier)
	if done == total then
		notify(player, string.format("🏆 Your whole base is %s now! (%d/%d)", tierDef.Name, done, total), tierDef.Color, 6)
		if nextTier >= 2 then
			pcall(function()
				Remotes.Event("Announce"):FireAllClients(string.format("%s finished a %s %s!", player.DisplayName, tierDef.Emoji, tierDef.Title), tierDef.Color)
			end)
		end
	end

	if def.Kind == "Slot" then
		refreshSlots(state)
		task.delay(RISE_TIME + 0.6, function()
			if states[player] == state then
				PlotService.SlotsChanged:Fire(player)
				push(player)
			end
		end)
	end
	if def.Kind == "Unbox" then
		updateUnboxPads(state.Info, data)
		PlotService.UnboxPadsChanged:Fire(player)
	end
	push(player)
end

----------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------
local function spawnCFrame(info: PlotInfo): CFrame
	local sp = info.Plot:FindFirstChild("Spawn")
	if sp and sp:IsA("BasePart") then
		local pos = sp.Position + Vector3.new(0, sp.Size.Y / 2 + 3.5, 0)
		local look = info.Frame:VectorToWorldSpace(Vector3.new(0, 0, -1)) -- face into the base
		return CFrame.lookAt(pos, pos + look)
	end
	local pos = info.Frame:PointToWorldSpace(Vector3.new(0, 3.5, info.EntranceZ - 8))
	return CFrame.lookAt(pos, pos + info.Frame:VectorToWorldSpace(Vector3.new(0, 0, -1)))
end

local function teleportHome(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	local root = char:FindFirstChild("HumanoidRootPart") or char:WaitForChild("HumanoidRootPart", 5)
	if not root or states[player] ~= state then
		return
	end
	char:PivotTo(spawnCFrame(state.Info))
end

----------------------------------------------------------------------
-- Assignment / freeing
----------------------------------------------------------------------
local function assign(player: Player)
	if states[player] or player.Parent ~= Players then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local info: PlotInfo? = nil
	for _, i in plotInfos do
		if not i.Owner then
			info = i
			break
		end
	end
	if not info then
		notify(player, "All plots are taken! You can still play, but you have no base.", COL_BAD, 8)
		return
	end
	info.Owner = player
	local plot = info.Plot
	plot:SetAttribute("OwnerUserId", player.UserId)
	plot:SetAttribute("OwnerName", player.Name)

	local state: PlayerState = {
		Player = player,
		Info = info,
		LockedUntil = 0,
		LockReadyAt = 0,
		LockVisual = false,
		Buildings = {},
		TurretHead = nil,
		TurretBarrel = nil,
		BillboardLabel = nil,
		Slots = {},
		HasExtra = false,
		CharConn = nil,
		LastToggle = 0,
		LastCollect = 0,
		LastNeedMsg = 0,
		BuyBusy = false,
		TurretCooldown = {},
		Tick = 0,
	}
	states[player] = state
	player:SetAttribute("PlotIndex", info.Index)

	setOwnerLabels(info, player)
	setLockVisual(info, false)
	updateLockAttributes(state)
	clearOwned(state)
	buildAllOwned(state)

	state.CharConn = player.CharacterAdded:Connect(function(char)
		task.wait(0.15)
		if states[player] == state then
			teleportHome(player)
			if not char:FindFirstChildOfClass("Humanoid") then
				char:WaitForChild("Humanoid", 5)
			end
			applySpeedAndJump(player)
		end
	end)
	if player.Character then
		task.spawn(function()
			teleportHome(player)
			applySpeedAndJump(player)
		end)
	end

	PlotService.PlotAssigned:Fire(player, plot)
	PlotService.UnboxPadsChanged:Fire(player)
	push(player)
	local refund = tonumber(data.BaseRefund)
	if refund and refund > 0 then
		data.BaseRefund = nil
		notify(player, string.format("🏗️ Bases were rebuilt from scratch! Your old buildings were refunded: +$%s", Config.FormatNumber(refund)), COL_GOLD, 10)
	end
	notify(player, "Welcome! Build your studio at the 🔨 BUILD terminal or with the Build button [B].", COL_INFO, 6)
end

local function free(player: Player)
	local state = states[player]
	if not state then
		return
	end
	states[player] = nil
	if state.CharConn then
		state.CharConn:Disconnect()
	end
	local info = state.Info
	info.Owner = nil
	local plot = info.Plot
	plot:SetAttribute("OwnerUserId", nil)
	plot:SetAttribute("OwnerName", nil)
	plot:SetAttribute("LockedUntil", nil)
	plot:SetAttribute("LockReadyAt", nil)
	plot:SetAttribute("Locked", nil)
	info.Owned:ClearAllChildren()
	local inf = plot:FindFirstChild("Influencers")
	if inf then
		inf:ClearAllChildren()
	end
	local unbox = plot:FindFirstChild("UnboxCrates")
	if unbox then
		unbox:ClearAllChildren()
	end
	setLockVisual(info, false)
	info.Shield.Transparency = 1
	for _, pad in info.BasePads do
		pad:SetAttribute("SlotIndex", nil)
	end
	for _, pad in info.VipPads do
		pad.Name = "VipSlot"
		pad:SetAttribute("SlotIndex", nil)
		pad.Color = Color3.fromRGB(60, 60, 60)
		pad.Material = SMOOTH
	end
	if info.VipLabel then
		info.VipLabel.Text = "👑 VIP STAGE\n🔒 +5 Slots Pass"
	end
	if info.CollectorLabel then
		info.CollectorLabel.Text = "$0"
	end
	updateUnboxPads(info, nil)
	applyTheme(info, 4)
	setOwnerLabels(info, nil)
	barrierDebounce[player] = nil
	collectDebounce[player] = nil
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function PlotService.GetPlot(...: any): Model?
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and s.Info.Plot or nil
end

function PlotService.GetPlotOwner(...: any): Player?
	local plot = norm(...)
	local info = typeof(plot) == "Instance" and infoByPlot[plot]
	return info and info.Owner or nil
end

function PlotService.GetPlotIndex(...: any): number?
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and s.Info.Index or nil
end

function PlotService.GetSlotCount(...: any): number
	local player = norm(...)
	local n = Config.Game.BaseSlots
	if not isPlayer(player) then
		return n
	end
	local data = getData(player)
	n += BasePlan.Totals(data).Slots
	if hasPass(player, "ExtraSlots") then
		n += EXTRA_SLOTS
	end
	return n
end

function PlotService.GetSlotCFrames(...: any): { CFrame }
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	if not s then
		return {}
	end
	if hasPass(player, "ExtraSlots") ~= s.HasExtra then
		refreshSlots(s)
	end
	return table.clone(s.Slots)
end

local function isPointInPlotInfo(info: PlotInfo, position: Vector3): boolean
	local lp = info.Frame:PointToObjectSpace(position)
	return math.abs(lp.X) <= info.HalfX and math.abs(lp.Z) <= info.HalfZ and lp.Y > -9 and lp.Y < 120
end

function PlotService.GetPlotAt(...: any): (Model?, Player?)
	local position = norm(...)
	if typeof(position) ~= "Vector3" then
		return nil, nil
	end
	for _, info in plotInfos do
		if isPointInPlotInfo(info, position) then
			return info.Plot, info.Owner
		end
	end
	return nil, nil
end

function PlotService.IsInPlot(...: any): boolean
	local player, position = norm(...)
	if not isPlayer(player) or typeof(position) ~= "Vector3" then
		return false
	end
	local s = states[player]
	if not s then
		return false
	end
	return isPointInPlotInfo(s.Info, position)
end

function PlotService.GetUnboxPadCount(...: any): number
	local player = norm(...)
	local baseCount = Config.Game.BaseUnboxPads or 4
	local maxPads = Config.Game.MaxUnboxPads or 6
	if not isPlayer(player) then
		return math.min(baseCount, maxPads)
	end
	local data = getData(player)
	return math.min(baseCount + BasePlan.Totals(data).UnboxPads, maxPads)
end

function PlotService.GetUnboxPadCFrames(...: any): { CFrame }
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	if not s then
		return {}
	end
	local data = getData(player)
	local count = PlotService.GetUnboxPadCount(player)
	local list: { CFrame } = {}
	for i, pad in s.Info.UnboxPads do
		if isUnboxPadUnlocked(i, data) then
			table.insert(list, unboxPadCFrame(pad))
			if #list >= count then
				break
			end
		end
	end
	return list
end

function PlotService.GetUnboxPadPart(...: any): BasePart?
	local player, padIndex = norm(...)
	local s = isPlayer(player) and states[player]
	if not s or type(padIndex) ~= "number" or padIndex ~= math.floor(padIndex) then
		return nil
	end
	return s.Info.UnboxPads[padIndex]
end

function PlotService.GetCrateDropZone(...: any): BasePart?
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and s.Info.CrateDropZone or nil
end

function PlotService.IsAtDeliveryZone(...: any): boolean
	local player, position = norm(...)
	if not isPlayer(player) or typeof(position) ~= "Vector3" then
		return false
	end
	if PlotService.IsInPlot(player, position) then
		return true
	end
	local dropZone = PlotService.GetCrateDropZone(player)
	if not dropZone then
		return false
	end
	local dx = position.X - dropZone.Position.X
	local dz = position.Z - dropZone.Position.Z
	if (dx * dx + dz * dz) <= (18 * 18) and math.abs(position.Y - dropZone.Position.Y) <= 22 then
		return true
	end
	return false
end

function PlotService.GetIncomeBonus(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	return BasePlan.Totals(getData(player)).Income
end

function PlotService.GetOfflineBonus(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	return BasePlan.Totals(getData(player)).Offline
end

function PlotService.GetLockDuration(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	return BasePlan.Totals(getData(player)).Lock
end

function PlotService.HasBuildingKind(...: any): boolean
	local player, kind = norm(...)
	if not isPlayer(player) then
		return false
	end
	local data = getData(player)
	for _, def in BasePlan.Pieces do
		if def.Kind == kind and owns(data, def.Id) then
			return true
		end
	end
	return false
end

function PlotService.GetSpeedBonus(...: any): (number, number)
	local player = norm(...)
	if not isPlayer(player) then
		return 0, 0
	end
	local t = BasePlan.Totals(getData(player))
	return t.Speed, t.Jump
end

-- Tier of one base piece (0 = not built) / whole building (Foundation tier).
function PlotService.GetBaseTier(...: any): number
	local player, id = norm(...)
	if not isPlayer(player) then
		return 0
	end
	local data = getData(player)
	if type(id) == "string" then
		return BasePlan.Tier(data, id)
	end
	return BasePlan.BuildingTier(data)
end

-- Server-side upgrade (same rules as the BaseUpgrade remote).
function PlotService.UpgradeBase(...: any)
	local player, id = norm(...)
	local s = isPlayer(player) and states[player]
	if s and type(id) == "string" then
		tryUpgrade(s, id)
	end
end

function PlotService.IsLocked(...: any): boolean
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and os.time() < s.LockedUntil or false
end

function PlotService.GetLockedUntil(...: any): number
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and s.LockedUntil or 0
end

function PlotService.GetLockReadyAt(...: any): number
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and s.LockReadyAt or 0
end

function PlotService.GetLockInfo(...: any): { LockedUntil: number, LockReadyAt: number }
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return { LockedUntil = s and s.LockedUntil or 0, LockReadyAt = s and s.LockReadyAt or 0 }
end

function PlotService.ResetLockCooldown(...: any)
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	if not s then
		return
	end
	s.LockReadyAt = 0
	updateLockAttributes(s)
	push(player)
end

function PlotService.IsShielded(...: any): boolean
	local player = norm(...)
	if not isPlayer(player) then
		return false
	end
	local data = getData(player)
	if not data then
		return false
	end
	local now = os.time()
	if (tonumber(data.ShieldUntil) or 0) > now then
		return true
	end
	local first = tonumber(data.FirstJoin)
	return first ~= nil and (now - first) < Config.Game.NewPlayerShieldSeconds
end

local function shieldRemaining(player: Player): number
	local data = getData(player)
	if not data then
		return 0
	end
	local now = os.time()
	local a = (tonumber(data.ShieldUntil) or 0) - now
	local first = tonumber(data.FirstJoin)
	local b = first and (first + Config.Game.NewPlayerShieldSeconds - now) or 0
	return math.max(a, b, 0)
end

function PlotService.RebuildPlot(...: any)
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	if not s then
		return
	end
	clearOwned(s)
	buildAllOwned(s)
	applySpeedAndJump(player)
	-- a gate may have been removed (rebirth): drop the lock
	if PlotService.GetLockDuration(player) <= 0 and os.time() < s.LockedUntil then
		s.LockedUntil = 0
		s.LockVisual = false
		setLockVisual(s.Info, false)
	end
	updateLockAttributes(s)
	PlotService.SlotsChanged:Fire(player)
	PlotService.UnboxPadsChanged:Fire(player)
	push(player)
end

function PlotService.ToggleLock(...: any)
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	if not s then
		return
	end
	local clock = os.clock()
	if clock - s.LastToggle < 0.5 then
		return
	end
	s.LastToggle = clock
	local now = os.time()
	local duration = PlotService.GetLockDuration(player)
	if duration <= 0 then
		notify(player, "Build the Front Gate first! (🔨 Build menu)", COL_BAD, 3)
		return
	end
	if now < s.LockedUntil then
		-- unlock early
		s.LockedUntil = now
		s.LockReadyAt = math.max(s.LockReadyAt, now + Config.Game.LockCooldown)
		s.LockVisual = false
		setLockVisual(s.Info, false)
		notify(player, "Base unlocked.", COL_INFO, 3)
	elseif now < s.LockReadyAt then
		notify(player, string.format("Lock ready in %ds", s.LockReadyAt - now), COL_BAD, 3)
		return
	else
		s.LockedUntil = now + duration
		s.LockReadyAt = s.LockedUntil + Config.Game.LockCooldown
		s.LockVisual = true
		setLockVisual(s.Info, true)
		notify(player, string.format("🔒 Base locked for %ds!", duration), COL_OK, 3)
	end
	updateLockAttributes(s)
	push(player)
end

----------------------------------------------------------------------
-- Periodic update
----------------------------------------------------------------------
local function updateBillboard(state: PlayerState)
	local lbl = state.BillboardLabel
	if not lbl or not lbl.Parent then
		return
	end
	local ok, placed = call("InfluencerService", "GetPlaced", state.Player)
	local bestName, bestColor, bestIncome = nil, COL_GOLD, -1
	if ok and type(placed) == "table" then
		for _, rec in placed do
			local okI, inc = call("InfluencerService", "GetRecordIncome", rec)
			local income = (okI and tonumber(inc)) or 0
			if income > bestIncome then
				local inf = Config.Influencers[rec.Id]
				if inf then
					bestIncome = income
					bestName = inf.Name
					local r = Config.Rarities[inf.Rarity]
					bestColor = r and r.Color or COL_GOLD
					if rec.Mutation and rec.Mutation ~= "Normal" then
						bestName = rec.Mutation .. " " .. bestName
					end
				end
			end
		end
	end
	lbl.Text = bestName or "Your influencer here!"
	lbl.TextColor3 = bestColor
end

local function turretTick(state: PlayerState)
	local head = state.TurretHead
	if not head or not head.Parent then
		return
	end
	local owner = state.Player
	local data = getData(owner)
	local tier = BasePlan.Tier(data, "turret")
	local piece = BasePlan.ById.turret
	if tier <= 0 or not piece then
		return
	end
	local range = BasePlan.StatAt(piece, "TurretRange", tier)
	local cooldown = BasePlan.StatAt(piece, "TurretCooldown", tier)
	local damage = BasePlan.StatAt(piece, "TurretDamage", tier)
	local plot = state.Info.Plot
	local now = os.clock()
	for _, p in Players:GetPlayers() do
		if p ~= owner then
			local root = aliveRoot(p)
			if root and (state.TurretCooldown[p] or 0) <= now and (root.Position - head.Position).Magnitude <= range then
				local inPlot = PlotService.GetPlotAt(root.Position)
				if inPlot == plot then
					local okC, carrying = call("StealService", "IsCarrying", p)
					if okC and carrying == true then
						state.TurretCooldown[p] = now + cooldown
						local from = head.Position + Vector3.new(0, 0.5, 0)
						head.CFrame = CFrame.lookAt(head.Position, Vector3.new(root.Position.X, head.Position.Y, root.Position.Z))
						local barrel = state.TurretBarrel
						if barrel and barrel.Parent then
							barrel.CFrame = head.CFrame * CFrame.new(0, 0, -1.6)
						end
						laser(from, root.Position)
						call("CombatService", "Knock", p, owner, damage)
						notify(p, "⚡ ZAPPED by an Anti-Thief Turret!", COL_BAD, 3)
					end
				end
			end
		end
	end
	for p in state.TurretCooldown do
		if p.Parent ~= Players then
			state.TurretCooldown[p] = nil
		end
	end
end

local function tickState(state: PlayerState)
	local player = state.Player
	local info = state.Info
	local now = os.time()
	state.Tick += 1

	-- lock expiry
	local locked = now < state.LockedUntil
	if state.LockVisual ~= locked then
		state.LockVisual = locked
		setLockVisual(info, locked)
		updateLockAttributes(state)
		if not locked then
			notify(player, "🔓 Your base is now unlocked!", COL_BAD, 3)
		end
		push(player)
	end

	-- shield
	local shieldLeft = shieldRemaining(player)
	info.Shield.Transparency = shieldLeft > 0 and 0.2 or 1
	info.Plot:SetAttribute("ShieldUntil", shieldLeft > 0 and (now + shieldLeft) or nil)

	-- status line over the entrance
	if info.StatusLabel then
		local parts = { player.DisplayName }
		if locked then
			table.insert(parts, string.format("🔒 %ds", state.LockedUntil - now))
		end
		if shieldLeft > 0 then
			table.insert(parts, "🛡️ " .. fmtTime(shieldLeft))
		end
		info.StatusLabel.Text = table.concat(parts, "  ")
		info.StatusLabel.TextColor3 = locked and Color3.fromRGB(255, 90, 110) or (shieldLeft > 0 and COL_CYAN or Color3.new(1, 1, 1))
	end

	-- collector
	local data = getData(player)
	if data then
		if info.CollectorLabel then
			info.CollectorLabel.Text = "$" .. Config.FormatNumber(tonumber(data.Pending) or 0)
		end
	end

	-- ExtraSlots pass may arrive asynchronously
	if state.Tick % 3 == 0 then
		local extra = hasPass(player, "ExtraSlots")
		if extra ~= state.HasExtra then
			refreshSlots(state)
			PlotService.SlotsChanged:Fire(player)
			push(player)
		end
	end
	if state.Tick % 5 == 1 then
		updateBillboard(state)
	end
	turretTick(state)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function PlotService:Init()
	Remotes.Event("ToggleLock").OnServerEvent:Connect(function(player)
		PlotService.ToggleLock(player)
	end)
	Remotes.Event("BaseUpgrade").OnServerEvent:Connect(function(player, id)
		if type(id) ~= "string" or #id > 40 then
			return
		end
		local s = states[player]
		if s then
			tryUpgrade(s, id)
		end
	end)
	Remotes.Event("CollectCash").OnServerEvent:Connect(function(player)
		local s = states[player]
		if not s then
			return
		end
		local clock = os.clock()
		if clock - s.LastCollect < 0.3 then
			return
		end
		s.LastCollect = clock
		local allowed = hasPass(player, "AutoCollect")
		if not allowed then
			local collector = s.Info.Plot:FindFirstChild("Collector")
			local root = aliveRoot(player)
			if root and collector and collector:IsA("BasePart") then
				allowed = (root.Position - collector.Position).Magnitude <= COLLECT_RANGE
			end
		end
		if allowed then
			call("InfluencerService", "Collect", player)
		else
			notify(player, "Go to the collector pad in your base to collect!", COL_BAD, 3)
		end
	end)
end

local function getPlotModels(): { Model }
	local ok, list = call("MapService", "GetPlotModels")
	if ok and type(list) == "table" and #list > 0 then
		return list
	end
	local folder = workspace:WaitForChild("Plots", 30)
	local res = {}
	if folder then
		for _, m in folder:GetChildren() do
			if m:IsA("Model") then
				table.insert(res, m)
			end
		end
	end
	return res
end

function PlotService:Start()
	local models = getPlotModels()
	for _, plot in models do
		local ok, info = pcall(setupPlot, plot)
		if ok and info then
			table.insert(plotInfos, info)
			infoByPlot[plot] = info
		elseif not ok then
			warn("[PlotService] setupPlot failed for " .. plot.Name .. ": " .. tostring(info))
		end
	end
	table.sort(plotInfos, function(a, b)
		return a.Index < b.Index
	end)
	if #plotInfos == 0 then
		warn("[PlotService] no plots found")
	end

	local ds = Registry.DataService
	if type(ds) == "table" and type(ds.Loaded) == "table" then
		ds.Loaded:Connect(function(player)
			assign(player)
		end)
	end
	Players.PlayerAdded:Connect(function(player)
		local ok, data = call("DataService", "WaitFor", player)
		if ok and data then
			assign(player)
		end
	end)
	Players.PlayerRemoving:Connect(free)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			local ok, data = call("DataService", "WaitFor", player)
			if ok and data then
				assign(player)
			end
		end)
	end

	local ms = Registry.MonetizationService
	if type(ms) == "table" and type(ms.PassGranted) == "table" then
		ms.PassGranted:Connect(function(player, key)
			local s = states[player]
			if s and key == "ExtraSlots" then
				refreshSlots(s)
				PlotService.SlotsChanged:Fire(player)
				push(player)
			end
		end)
	end

	while true do
		task.wait(1)
		for player, state in states do
			if player.Parent ~= Players then
				free(player)
			else
				local ok, err = pcall(tickState, state)
				if not ok then
					warn("[PlotService] tick error: " .. tostring(err))
				end
			end
		end
	end
end

return PlotService
