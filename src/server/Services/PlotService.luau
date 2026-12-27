-- PlotService: plot assignment, the player base (BasePlan + BaseBuilder), buy circles, slots, lock
-- gate, shield, collector, turret. Everything is built from parts at runtime.
-- The base is built with tycoon BUY CIRCLES on the floor (v2, 2026-12-19): every level of every
-- upgrade is its own circle ("BuyButton_<id>" models in Tycoon/Circles) on a fixed station; the
-- owner steps in, pays, and the model rises next to the circle (never on it). BasePlan.Offered
-- decides which circles show (progression window), BaseBuilder builds the neon geometry.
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
local WorldText = require(ReplicatedStorage.Shared.WorldText)
local BasePlan = Config.BasePlan
local BaseBuilder = require(script.Parent.Parent.BaseBuilder)
local S = BasePlan.Scale -- the whole base is S times bigger than its design units (BasePlan / BaseBuilder)


local PlotService = {}
PlotService.PlotAssigned = Signal.new() -- (player, plot)
PlotService.SlotsChanged = Signal.new() -- (player)
PlotService.UnboxPadsChanged = Signal.new() -- (player)

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local EXTRA_SLOTS = 5
local COLLECT_RANGE = 30
local GATE_OPENING = 24 * S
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
	Circles: Folder,
	Expansion: number, -- owner's Base Expansion level (extra land counts as plot area)
	Owner: Player?,
}

type CircleRec = {
	Station: string,
	Id: string,
	Level: number,
	Price: number,
	Model: Model,
	Ring: BasePart,
	CF: CFrame,
	PriceLabel: TextLabel,
	Armed: boolean,
	Crew: { [Player]: number }, -- crew mate -> os.clock() when they stepped in (0 = outside, armed)
	Afford: boolean?,
}

type PlayerState = {
	Player: Player,
	Info: PlotInfo,
	LockedUntil: number,
	LockReadyAt: number,
	LockVisual: boolean,
	Layers: { [string]: { [number]: Model } },
	LayerPads: { [string]: { [number]: { BasePart } } },
	Composites: { [string]: Model },
	Circles: { [string]: CircleRec },
	TurretHead: BasePart?,
	TurretBarrel: BasePart?,
	BillboardLabel: TextLabel?,
	Slots: { CFrame },
	HasExtra: boolean,
	CharConn: RBXScriptConnection?,
	StatusConns: { RBXScriptConnection },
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

-- Players of the crew that shares `owner`'s base (CoopService); empty when they play solo.
local function partnersOf(owner: Player): { Player }
	local ok, list = call("CoopService", "GetPartners", owner)
	return if ok and type(list) == "table" then list else {}
end

local function isPartner(owner: Player, p: Player?): boolean
	return p ~= nil and table.find(partnersOf(owner), p) ~= nil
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

local function surfaceText(part: BasePart, face: Enum.NormalId, text: string, color: Color3, bg: Color3?, reach: number?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 30
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.Parent = part
	WorldText.Sign(sg, text, reach)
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

local function billboard(adornee: BasePart, parent: Instance, sizeStuds: Vector2, offsetY: number, maxDist: number, priority: number): BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Adornee = adornee
	bb.Size = UDim2.fromScale(sizeStuds.X, sizeStuds.Y)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.MaxDistance = maxDist
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	WorldText.Label(bb, priority)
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
	return BasePlan.Level(data, id) > 0
end

local function catColor(id: string): Color3
	local u = BasePlan.ById[id]
	local cat = u and BasePlan.CategoryById[u.Cat]
	return cat and cat.Color or COL_CYAN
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
	local ez = 30 * S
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

	-- dark checkerboard floor (the Neon Floors upgrade adds glowing lines on top)
	local tile = 10
	local nx, nz = math.floor(base.Size.X / tile), math.floor(base.Size.Z / tile)
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local x = -hx + tile / 2 + ix * tile
			local z = -hz + tile / 2 + iz * tile
			local c = ((ix + iz) % 2 == 0) and Color3.fromRGB(34, 31, 54) or Color3.fromRGB(42, 38, 64)
			local t = mk(decor, "Tile", Vector3.new(tile - 0.15, 0.1, tile - 0.15), L(x, 0.05, z), c, Enum.Material.Slate)
			t.CanQuery = false
		end
	end

	-- glowing paths: main path from the entrance to the base slots, cross path in front of the studios.
	-- Every overlapping flat layer has its own top height (local Y above the Base top), >= 0.04 apart,
	-- so no two visible faces are coplanar (that was the flickering):
	--   tiles 0.10 | CrossPath 0.18 | Path 0.22 | CrossGlow 0.26 | PathArrow 0.27 | PathGlow 0.30 | CrateDropZone 0.30
	--   BaseStageGlow 0.34 | DropZoneGuides 0.34 | DropZoneTrim 0.36/0.42 | BaseStage 0.40 | Map spawn pad 0.40 | button rims 0.40
	local pathLen = hz + 6
	local pz = (hz + (-6)) / 2
	local dropZ = 37.5 * S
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
	local archH = 22 * S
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
	local headerLabel = surfaceText(header, FRONT_FACE, "FREE PLOT", Color3.new(1, 1, 1), nil, 2)
	ghost(mk(decor, "ArchNeon", Vector3.new(GATE_OPENING + 4.4, 0.35, 0.35), L(0, archH + 0.2, ez + 0.4), COL_PINK, NEON))

	local statusAnchor = ghost(mk(decor, "StatusAnchor", Vector3.new(1, 1, 1), L(0, archH + 2.5, ez), Color3.new(1, 1, 1)))
	statusAnchor.Transparency = 1
	local sbb = billboard(statusAnchor, statusAnchor, Vector2.new(16, 4), 0, 100, WorldText.Priority.Player)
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
	local barrier = mk(decor, "LockBarrier", Vector3.new(GATE_OPENING, 14 * S, 0.6), L(0, 7 * S, ez), Color3.fromRGB(255, 40, 80), Enum.Material.ForceField)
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
	local stageZ = 6 * S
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
	local vx, vz = -33 * S, 8 * S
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
		local cbb = billboard(collector, collector, Vector2.new(8, 3), 4, 50, WorldText.Priority.Place)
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
	local dbb = billboard(crateDropZone, crateDropZone, Vector2.new(11, 2), 3.6, 80, WorldText.Priority.Place)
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
	local dLbl = label(dPanel, "📦 CRATE DROP-OFF", Color3.fromRGB(150, 245, 255), UDim2.fromScale(0.04, 0.06), UDim2.fromScale(0.92, 0.88))
	dLbl.Name = "DropZoneLabel"

	-- 6 physical unboxing pads (1..4 unlocked at start, 5 via studio2, 6 via studio4)
	local unboxFolder = Instance.new("Folder")
	unboxFolder.Name = "UnboxPads"
	unboxFolder.Parent = plot
	local unboxPositions = {
		Vector3.new(-9 * S, 0.2, 22.5 * S),
		Vector3.new(-15 * S, 0.2, 22.5 * S),
		Vector3.new(9 * S, 0.2, 22.5 * S),
		Vector3.new(15 * S, 0.2, 22.5 * S),
		Vector3.new(-9 * S, 0.2, 15.5 * S),
		Vector3.new(9 * S, 0.2, 15.5 * S),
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
			local lbb = billboard(pad, pad, Vector2.new(5.4, 1.9), 1.8, 25, WorldText.Priority.Ambient)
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
			local lockText = "🔒 UNBOX PAD #" .. i .. "\n" .. (i == 5 and "Unboxing Machine Lv.1" or "Unboxing Machine Lv.3")
			local lLbl = label(lPanel, lockText, Color3.fromRGB(165, 172, 195), UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84))
			lLbl.Name = "LockLabel"
			lLbl.TextTransparency = 0.2
		end

		table.insert(unboxPads, pad)
	end

	-- buy circles live here (one per offered upgrade step)
	local circles = Instance.new("Folder")
	circles.Name = "Circles"
	circles.Parent = root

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
		Circles = circles,
		Expansion = 0,
		Owner = nil,
	}

	-- collector touch
	if collector and collector:IsA("BasePart") then
		collector.Touched:Connect(function(hit)
			local owner = info.Owner
			if not owner then
				return
			end
			local p = playerFromHit(hit)
			if not p or (p ~= owner and not isPartner(owner, p)) then
				return
			end
			local now = os.clock()
			if (collectDebounce[p] or 0) > now then
				return
			end
			collectDebounce[p] = now + 1.5
			if p ~= owner then
				-- a crew mate collects for both: the base's money goes to the owner, their own to them
				local od = getData(owner)
				if od and (tonumber(od.Pending) or 0) > 0 then
					call("InfluencerService", "Collect", owner)
				end
			end
			local data = getData(p)
			if data and (tonumber(data.Pending) or 0) > 0 then
				call("InfluencerService", "Collect", p)
			end
		end)
	end

	-- owner and crew pass through the locked barrier
	barrier.Touched:Connect(function(hit)
		local owner = info.Owner
		if not owner or not barrier.CanCollide then
			return
		end
		local p = playerFromHit(hit)
		if not p or (p ~= owner and not isPartner(owner, p)) then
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
-- the avatar moves to the middle while there is nothing to say next to it
local function setStatus(info: PlotInfo, text: string)
	(info.StatusLabel :: TextLabel).Text = text
	if info.Avatar then
		info.Avatar.Position = UDim2.fromScale(if text == "" then 0.39 else 0, 0.05)
	end
end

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
		setStatus(info, "")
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
	-- studio pads, in upgrade order, level by level
	for _, u in BasePlan.Upgrades do
		local byLevel = state.LayerPads[u.Id]
		if u.Kind == "Slot" and byLevel then
			for lvl = 1, u.Max do
				local pads = byLevel[lvl]
				if pads then
					for _, pad in pads do
						if pad.Parent then
							idx += 1
							setPadActive(pad, true, idx)
							table.insert(list, slotCFrameOfPad(pad))
						end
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
	updateUnboxPads(info, getData(state.Player))
end

----------------------------------------------------------------------
-- Building the base (layers + composites)
----------------------------------------------------------------------
-- new parts rise from below, then a burst of sparks over them
local function showBuild(state: PlayerState, model: Model, color: Color3)
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if not ok then
		return
	end
	riseAnimate(model, math.min(size.Y, 45))
	burst(CFrame.new(cf.Position + Vector3.new(0, size.Y / 2 + 1, 0)), color)
end

-- "status" on the owner's Airship: rebirths, level and the title over the head (a worn one instead of the level title)
local function updateAirship(state: PlayerState)
	local layers = state.Layers.airship
	local model = layers and layers[1]
	if not model then
		return
	end
	local player = state.Player
	local level = tonumber(player:GetAttribute("Level")) or 1
	local rebirths = tonumber(player:GetAttribute("Rebirths")) or 0
	local title, color = Config.TitleFor(level)
	local _, look = call("TitleService", "Current", player)
	if look then
		title, color = look.Name, look.Colors[1]
	end
	local text = (if rebirths > 0 then string.format("♻️%d · ", rebirths) else "") .. string.format("Lv %d · %s", level, title)
	for _, d in model:GetDescendants() do
		if d.Name == "AirshipStatus" and d:IsA("TextLabel") then
			d.Text = text
			d.TextColor3 = color
		end
	end
end

local function buildLayer(state: PlayerState, id: string, level: number, animate: boolean)
	local info = state.Info
	local data = getData(state.Player)
	local ok, built = pcall(BaseBuilder.BuildLevel, id, level, info.Frame, data and data.Base, state.Player.DisplayName)
	if not ok or type(built) ~= "table" then
		warn(string.format("[PlotService] base %s lv%d failed: %s", id, level, tostring(built)))
		return
	end
	local model = built.Model
	model:SetAttribute("OwnerUserId", state.Player.UserId)
	if #built.Pads > 0 then
		local list = {}
		for _, rec in built.Pads do
			padTarget[rec.Part] = rec.CF
			rec.Part.Name = "Slot"
			table.insert(list, rec.Part)
		end
		state.LayerPads[id] = state.LayerPads[id] or {}
		state.LayerPads[id][level] = list
	end
	state.Layers[id] = state.Layers[id] or {}
	local old = state.Layers[id][level]
	if old then
		old:Destroy()
	end
	if #model:GetChildren() == 0 then
		model:Destroy()
		return
	end
	model.Parent = info.Owned
	state.Layers[id][level] = model
	if id == "airship" then
		updateAirship(state)
	end
	if animate then
		showBuild(state, model, catColor(id))
	end
end

-- walls/towers/lasers, street lamps, neon floors: rebuilt whole (they follow the land size)
local function buildComposite(state: PlayerState, key: string, animate: boolean)
	local info = state.Info
	local old = state.Composites[key]
	if old then
		old:Destroy()
		state.Composites[key] = nil
	end
	if key == "defense" then
		state.TurretHead = nil
		state.TurretBarrel = nil
	end
	local data = getData(state.Player)
	local ok, built = pcall(BaseBuilder.BuildComposite, key, info.Frame, data and data.Base, state.Player.DisplayName)
	if not ok or type(built) ~= "table" then
		warn(string.format("[PlotService] base composite %s failed: %s", key, tostring(built)))
		return
	end
	local model = built.Model
	if #model:GetChildren() == 0 then
		model:Destroy()
		return
	end
	model:SetAttribute("OwnerUserId", state.Player.UserId)
	model.Parent = info.Owned
	state.Composites[key] = model
	if built.TurretHead then
		state.TurretHead = built.TurretHead
		state.TurretBarrel = built.TurretBarrel
	end
	if animate then
		showBuild(state, model, if key == "defense" then COL_BAD else COL_PINK)
	end
end

----------------------------------------------------------------------
-- Buy circles
----------------------------------------------------------------------
local CIRCLE_R = 2.2 * S
local tryBuy: (PlayerState, string, Player?) -> ()

local function destroyCircle(state: PlayerState, station: string)
	local rec = state.Circles[station]
	if rec then
		state.Circles[station] = nil
		rec.Model:Destroy()
	end
end

local function makeCircle(state: PlayerState, step: any): CircleRec?
	local info = state.Info
	local st = BasePlan.Stations[step.Station]
	local u = BasePlan.ById[step.Id]
	if not st or not u then
		return nil
	end
	local col = catColor(step.Id)
	local base = info.Frame * CFrame.new(st.X * S, 0, st.Z * S)
	local model = Instance.new("Model")
	model.Name = "BuyButton_" .. step.Id
	model:SetAttribute("UpgradeId", step.Id)
	model:SetAttribute("Level", step.Level)
	model:SetAttribute("Price", step.Price)
	model:SetAttribute("Station", step.Station)

	local ring = cylinderUp(model, "Ring", CIRCLE_R * 2, 0.3, base * CFrame.new(0, 0.1, 0), COL_BAD, NEON)
	ghost(ring)
	local rim = cylinderUp(model, "Rim", CIRCLE_R * 2 + 0.5, 0.2, base * CFrame.new(0, 0.08, 0), col, NEON)
	ghost(rim)
	local padPart = cylinderUp(model, "Pad", CIRCLE_R * 2 - 0.8, 0.36, base * CFrame.new(0, 0.1, 0), Color3.fromRGB(16, 14, 28), SMOOTH)
	ghost(padPart)
	-- category emoji painted on the pad (the cylinder's +X end faces up)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Right
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0
	sg.Parent = padPart
	local em = Instance.new("TextLabel")
	em.BackgroundTransparency = 1
	em.Size = UDim2.fromScale(1, 1)
	em.Text = u.Emoji
	em.TextScaled = true
	em.Parent = sg

	-- invisible touch volume (players walk INTO the circle)
	local hitbox = cylinderUp(model, "Hitbox", CIRCLE_R * 2 - 0.4, 4, base, Color3.new(1, 1, 1), SMOOTH)
	hitbox.Transparency = 1
	hitbox.CanCollide = false
	hitbox.CanQuery = false
	hitbox.CastShadow = false
	model.PrimaryPart = hitbox

	-- pulse ring
	local pulse = cylinderUp(model, "Pulse", CIRCLE_R * 2, 0.08, base * CFrame.new(0, 0.3, 0), col, NEON)
	ghost(pulse)
	pulse.Transparency = 0.3
	pulse:SetAttribute("PulseTo", CIRCLE_R * 3.4)
	pulse:AddTag("AnimPulse") -- every client animates the rings near it (client/IdleAnims)
	light(ring, col, 9, 0.7)

	-- billboard: name, level, price, perk
	local bb = billboard(hitbox, model, Vector2.new(9, 4.4), 4.2, 45, WorldText.Priority.Place)
	bb.Name = "BuyGui"
	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Color3.fromRGB(14, 12, 26)
	panel.BackgroundTransparency = 0.25
	panel.Parent = bb
	local pc = Instance.new("UICorner")
	pc.CornerRadius = UDim.new(0.18, 0)
	pc.Parent = panel
	local ps = Instance.new("UIStroke")
	ps.Thickness = 2.5
	ps.Color = col
	ps.Parent = panel
	local lvlText = if u.Max > 1 and not u.LevelNames then string.format("  LV %d/%d", step.Level, u.Max) else ""
	local title = if u.LevelNames then u.Name .. ": " .. u.LevelNames[step.Level] else u.Name
	label(panel, u.Emoji .. " " .. title .. lvlText, col, UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.92, 0.3))
	local priceLbl = label(panel, "$" .. Config.FormatNumber(step.Price), COL_BAD, UDim2.fromScale(0.04, 0.34), UDim2.fromScale(0.92, 0.36))
	label(panel, BasePlan.Describe(step.Id, step.Level), Color3.fromRGB(220, 225, 255), UDim2.fromScale(0.04, 0.7), UDim2.fromScale(0.92, 0.26))

	model.Parent = info.Circles

	-- pop in
	local full = ring.Size
	ring.Size = Vector3.new(full.X, 0.2, 0.2)
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = full }):Play()

	local rec: CircleRec = {
		Station = step.Station,
		Id = step.Id,
		Level = step.Level,
		Price = step.Price,
		Model = model,
		Ring = ring,
		CF = base,
		PriceLabel = priceLbl,
		Armed = false,
		Crew = {},
		Afford = nil,
	}
	hitbox.Touched:Connect(function(hit)
		local p = playerFromHit(hit)
		if p ~= state.Player or state.Circles[rec.Station] ~= rec or not rec.Armed then
			return
		end
		tryBuy(state, rec.Id)
	end)
	return rec
end

-- show exactly the circles BasePlan offers right now
local function refreshCircles(state: PlayerState)
	local data = getData(state.Player)
	if not data then
		return
	end
	local want: { [string]: any } = {}
	for _, step in BasePlan.Offered(data) do
		want[step.Station] = step
	end
	for station, rec in state.Circles do
		local w = want[station]
		if not w or w.Id ~= rec.Id or w.Level ~= rec.Level then
			destroyCircle(state, station)
		end
	end
	for station, step in want do
		if not state.Circles[station] then
			local rec = makeCircle(state, step)
			if rec then
				state.Circles[station] = rec
			end
		end
	end
end

-- arming (the owner must step out and back in for the next level) + affordability colours
-- crew mates build the shared base with their own cash: step out of a new circle once, then stand in it
local function crewCircleTick(state: PlayerState): boolean
	for _, p in partnersOf(state.Player) do
		local okChip, chip = call("CoopService", "ChipsIn", p)
		local root = okChip and chip == true and aliveRoot(p)
		if not root then
			continue
		end
		for _, rec in state.Circles do
			local lp = rec.CF:PointToObjectSpace(root.Position)
			local inside = (lp.X * lp.X + lp.Z * lp.Z) < CIRCLE_R ^ 2 and lp.Y > -2 and lp.Y < 8
			local since = rec.Crew[p]
			if not inside then
				rec.Crew[p] = 0
			elseif since == 0 then
				rec.Crew[p] = os.clock()
			elseif since and os.clock() - since >= Config.Coop.BuyDwell and not state.BuyBusy then
				tryBuy(state, rec.Id, p)
				if state.Circles[rec.Station] ~= rec then
					return true -- bought: the list of circles changed
				end
			end
		end
	end
	return false
end

local function circleTick(state: PlayerState)
	if next(state.Circles) == nil or crewCircleTick(state) then
		return
	end
	local root = aliveRoot(state.Player)
	local data = getData(state.Player)
	local cash = data and tonumber(data.Cash) or 0
	for _, rec in state.Circles do
		local inside = false
		if root then
			local lp = rec.CF:PointToObjectSpace(root.Position)
			inside = (lp.X * lp.X + lp.Z * lp.Z) < (CIRCLE_R + 1.2) ^ 2 and lp.Y > -2 and lp.Y < 8
		end
		if not rec.Armed then
			if not inside then
				rec.Armed = true
			end
		elseif inside and cash >= rec.Price and not state.BuyBusy then
			-- standing in the circle while the money comes in: buy as soon as it is affordable
			tryBuy(state, rec.Id)
			return
		end
		local afford = cash >= rec.Price
		if afford ~= rec.Afford then
			rec.Afford = afford
			rec.Ring.Color = if afford then COL_OK else COL_BAD
			rec.PriceLabel.TextColor3 = if afford then COL_OK else COL_BAD
		end
	end
end

local function clearOwned(state: PlayerState)
	state.Info.Owned:ClearAllChildren()
	state.Info.Circles:ClearAllChildren()
	state.Layers = {}
	state.LayerPads = {}
	state.Composites = {}
	state.Circles = {}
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

-- Gravity Pad / elevator jump boost works everywhere except inside someone else's base, so a
-- boosted jump never clears another player's wall.
local function jumpGate(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end
	local _, jumpBonus = PlotService.GetSpeedBonus(player)
	if jumpBonus <= 0 or char:GetAttribute("Mount") then -- MountService: capped, and no riding in other bases
		return
	end
	local _, owner = PlotService.GetPlotAt(root.Position)
	local want = if owner ~= nil and owner ~= player and not isPartner(owner, player) then 50 else 50 + jumpBonus
	if hum.JumpPower ~= want then
		hum.UseJumpPower = true
		hum.JumpPower = want
	end
end

local function buildAllOwned(state: PlayerState)
	local data = getData(state.Player)
	state.Info.Expansion = BasePlan.Level(data, "expand")
	for _, u in BasePlan.Upgrades do
		if not BaseBuilder.IsComposite(u.Id) then
			for lvl = 1, BasePlan.Level(data, u.Id) do
				buildLayer(state, u.Id, lvl, false)
			end
		end
	end
	for _, key in BaseBuilder.Composites do
		buildComposite(state, key, false)
	end
	refreshSlots(state)
	refreshCircles(state)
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
-- Purchase (stepping into a buy circle)
----------------------------------------------------------------------
local MILESTONES = { 25, 50, 75, 100 }

-- payer = crew mate who pays instead of the owner; the upgrade always belongs to the owner's base
tryBuy = function(state: PlayerState, id: string, payer: Player?)
	local player = state.Player
	local buyer = payer or player
	local u = BasePlan.ById[id]
	if not u or state.BuyBusy then
		return
	end
	local data = getData(player)
	if not data then
		return
	end
	local offered, step = BasePlan.IsOffered(data, id)
	if not offered or not step then
		return
	end
	local level, price = step.Level, step.Price
	state.BuyBusy = true
	local okSpend, spent = call("DataService", "SpendCash", buyer, price)
	if not okSpend or spent ~= true then
		local now = os.clock()
		if now - state.LastNeedMsg > 1.5 then
			state.LastNeedMsg = now
			local wallet = getData(buyer)
			local need = price - (wallet and tonumber(wallet.Cash) or 0)
			notify(buyer, string.format("You need $%s more for %s!", Config.FormatNumber(math.max(need, 0)), BasePlan.StepName(id, level)), COL_BAD, 3)
		end
		state.BuyBusy = false
		return
	end
	if type(data.Base) ~= "table" then
		data.Base = {}
	end
	data.Base[id] = level
	if type(data.Buildings) ~= "table" then
		data.Buildings = {}
	end
	data.Buildings[id] = true
	state.BuyBusy = false
	if payer then
		call("CoopService", "AddPaid", player, payer, price, BasePlan.StepName(id, level))
	end
	if states[player] ~= state then
		return -- player left during purchase
	end

	-- the circle goes away at once, the next ones pop in after the build
	local station = BasePlan.StationOf(id, level)
	if station then
		destroyCircle(state, station)
	end
	local comp = BaseBuilder.CompositeOf[id]
	if comp then
		buildComposite(state, comp, true)
	else
		buildLayer(state, id, level, true)
	end
	if id == "expand" then
		state.Info.Expansion = level
		for _, key in BaseBuilder.Composites do
			buildComposite(state, key, key == "defense")
		end
	end

	-- XP: level 1 is rewarded by LevelService (new key in data.Buildings); higher levels here
	if level >= 2 then
		local per = (Config.Levels and Config.Levels.XP and Config.Levels.XP.BuildingPerLog) or 10
		call("LevelService", "AddXP", player, math.floor(per * math.log10(math.max(price, 10)) ^ 2), "BaseUpgrade")
	end

	notify(player, string.format("%s %s! %s", u.Emoji, BasePlan.StepName(id, level), BasePlan.Describe(id, level)), COL_OK, 3)
	if id == "gate" and level == 1 then
		notify(player, "🔒 Gate built! Press L (or the lock button) to lock your base.", COL_INFO, 5)
	end
	local done, total = BasePlan.Progress(data)
	for _, pct in MILESTONES do
		if done == math.ceil(total * pct / 100) then
			notify(player, string.format("🏆 Base %d%% built! (%d/%d)", pct, done, total), COL_GOLD, 6)
			pcall(function()
				Remotes.Event("Announce"):FireAllClients(string.format("%s built %d%% of their base! 🏗️", player.DisplayName, pct), COL_GOLD)
			end)
		end
	end

	if u.Kind == "Slot" then
		refreshSlots(state)
		task.delay(RISE_TIME + 0.6, function()
			if states[player] == state then
				PlotService.SlotsChanged:Fire(player)
				push(player)
			end
		end)
	end
	if u.UnboxPads then
		updateUnboxPads(state.Info, data)
		PlotService.UnboxPadsChanged:Fire(player)
	end
	if u.Speed or u.Jump then
		applySpeedAndJump(player)
	end
	task.delay(RISE_TIME + 0.3, function()
		if states[player] == state then
			refreshCircles(state)
		end
	end)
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
	local target = spawnCFrame(state.Info)
	task.spawn(pcall, player.RequestStreamAroundAsync, player, target.Position, 5) -- load the base first
	char:PivotTo(target)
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
		Layers = {},
		LayerPads = {},
		Composites = {},
		Circles = {},
		TurretHead = nil,
		TurretBarrel = nil,
		BillboardLabel = nil,
		Slots = {},
		HasExtra = false,
		CharConn = nil,
		StatusConns = {},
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

	for _, attr in { "Level", "Rebirths", "WornTitle" } do
		table.insert(state.StatusConns, player:GetAttributeChangedSignal(attr):Connect(function()
			updateAirship(state)
		end))
	end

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
	notify(player, "Welcome! Step into the glowing circles in your base to build it up.", COL_INFO, 6)
end

-- Crew Stage: guest places for the influencers of crew mates, only there while a crew is active.
-- Free ground between the circles of the two right studios (world studs, plot-local): X 31.2..44.8, Z -26.2..-17.2.
-- (The Fusion Machine stands right of the unboxing pads.)
local CREW_X, CREW_Z = 38, -21.7
local function crewStage(info: PlotInfo, on: boolean): Folder?
	local root = info.Decor.Parent
	local old = root and root:FindFirstChild("CrewStage")
	if not on then
		if old then
			old:Destroy()
		end
		return nil
	end
	if old then
		return old :: Folder
	end
	local f = Instance.new("Folder")
	f.Name = "CrewStage"
	local cx, cz, w, d = CREW_X, CREW_Z, 13.6, 9
	local function L(x: number, y: number, z: number): CFrame
		return info.Frame * CFrame.new(cx + x, y, cz + z)
	end
	mk(f, "Stage", Vector3.new(w, 0.6, d), L(0, 0.3, 0), Color3.fromRGB(18, 34, 52), Enum.Material.Metal)
	ghost(mk(f, "Trim", Vector3.new(w + 0.3, 0.2, d + 0.3), L(0, 0.42, 0), COL_CYAN, NEON))
	local back = mk(f, "Sign", Vector3.new(w, 2.4, 0.4), L(0, 9.4, -d / 2 + 0.2), Color3.fromRGB(12, 18, 30), Enum.Material.Metal)
	surfaceText(back, FRONT_FACE, "👥 CREW STAGE", COL_CYAN)
	for _, sx in { -1, 1 } do
		mk(f, "Post", Vector3.new(0.4, 10, 0.4), L(sx * (w / 2 - 0.2), 5.6, -d / 2 + 0.2), COL_CYAN, NEON)
	end
	f.Parent = root
	return f
end

-- Switches the Crew Stage of `owner`'s base on or off (CoopService).
function PlotService.SetCrewStage(...: any)
	local owner, on = norm(...)
	local s = isPlayer(owner) and states[owner]
	if s then
		crewStage(s.Info, on == true)
	end
end

-- Places of crew mate number `seat` (1..MaxPartners) on that stage: { Folder, CFrames }, nil = no stage.
function PlotService.GetCrewPlaces(...: any): any
	local owner, seat = norm(...)
	local s = isPlayer(owner) and states[owner]
	local root = s and s.Info.Decor.Parent
	local folder = root and root:FindFirstChild("CrewStage")
	if not s or not folder then
		return nil
	end
	local out: { CFrame } = {}
	for i = 1, Config.Coop.GuestSlots do
		-- one column per crew mate, back row first
		local cf = s.Info.Frame * CFrame.new(CREW_X + (seat - 2) * 4.4, 0.6, CREW_Z + (i - 1.5) * 4.4)
		table.insert(out, cf * CFrame.Angles(0, math.pi, 0))
	end
	return { Folder = folder, CFrames = out }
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
	for _, conn in state.StatusConns do
		conn:Disconnect()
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
	info.Circles:ClearAllChildren()
	info.Expansion = 0
	crewStage(info, false)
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

-- where the player spawns in their own plot; nil without a plot
function PlotService.GetSpawnCFrame(...: any): CFrame?
	local player = norm(...)
	local s = isPlayer(player) and states[player]
	return s and spawnCFrame(s.Info) or nil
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
	local okCrew, guests = call("CoopService", "GetGuestSlots", player)
	if okCrew and type(guests) == "number" then
		n += guests -- places on the Crew Stage of the shared base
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
	if lp.Y <= -9 or lp.Y >= 160 then
		return false
	end
	if math.abs(lp.X) <= info.HalfX and math.abs(lp.Z) <= info.HalfZ then
		return true
	end
	-- bought expansions (wings reach the plot front like the main plot)
	if info.Expansion > 0 then
		for _, r in BaseBuilder.Land(info.Expansion) do
			local z1 = if r.Name == "West" or r.Name == "East" then info.HalfZ else r.Z1 * S
			if lp.X >= r.X0 * S and lp.X <= r.X1 * S and lp.Z >= r.Z0 * S and lp.Z <= z1 then
				return true
			end
		end
	end
	return false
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

-- In their own plot, or in the shared base they help to run.
function PlotService.IsHome(...: any): boolean
	local player, position = norm(...)
	if PlotService.IsInPlot(player, position) then
		return true
	end
	local ok, host = call("CoopService", "GetHost", player)
	return ok and host ~= nil and PlotService.IsInPlot(host, position)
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
	if PlotService.IsHome(player, position) then
		return true
	end
	-- a crew mate can drop crates off at the shared base; they land on their own pads
	local okHost, host = call("CoopService", "GetHost", player)
	for _, owner in { player, if okHost then host else nil } do
		local dropZone = PlotService.GetCrateDropZone(owner)
		if dropZone then
			local dx = position.X - dropZone.Position.X
			local dz = position.Z - dropZone.Position.Z
			if (dx * dx + dz * dz) <= (18 * 18) and math.abs(position.Y - dropZone.Position.Y) <= 22 then
				return true
			end
		end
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
	for _, u in BasePlan.Upgrades do
		if u.Kind == kind and owns(data, u.Id) then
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

-- Level of one base upgrade (0 = not built); without id: number of levels built in total.
function PlotService.GetBaseLevel(...: any): number
	local player, id = norm(...)
	if not isPlayer(player) then
		return 0
	end
	local data = getData(player)
	if type(id) == "string" then
		return BasePlan.Level(data, id)
	end
	return (BasePlan.Progress(data))
end

-- Server-side purchase of the next level of `id` (only when its circle is offered).
function PlotService.UpgradeBase(...: any)
	local player, id = norm(...)
	local s = isPlayer(player) and states[player]
	if s and type(id) == "string" then
		tryBuy(s, id)
	end
end

-- DEV ONLY (DevService gates it): every base upgrade + expansion to max, free, rebuilt at once.
function PlotService.DevMaxBase(...: any): boolean
	local player = norm(...)
	local state = isPlayer(player) and states[player]
	local data = state and getData(player)
	if not state or not data then
		return false
	end
	if type(data.Base) ~= "table" then
		data.Base = {}
	end
	if type(data.Buildings) ~= "table" then
		data.Buildings = {}
	end
	for _, u in BasePlan.Upgrades do
		data.Base[u.Id] = u.Max
		data.Buildings[u.Id] = true
	end
	clearOwned(state)
	buildAllOwned(state)
	local info = state.Info
	pcall(function()
		local cf = info.Frame
		burst(cf * CFrame.new(0, 20, 0), COL_GOLD)
	end)
	PlotService.SlotsChanged:Fire(player)
	PlotService.UnboxPadsChanged:Fire(player)
	applySpeedAndJump(player)
	push(player)
	return true
end

-- Extra crate stash space and crate open-time reduction from the Crate Center.
function PlotService.GetStashBonus(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	return BasePlan.Totals(getData(player)).Stash
end

function PlotService.GetUnboxSpeedBonus(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	return BasePlan.Totals(getData(player)).UnboxSpeed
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
		notify(player, "Build the Main Gate first! Step into its circle in your base.", COL_BAD, 3)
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
	local t = BasePlan.Totals(data)
	if not t.Turret then
		return
	end
	-- range measured flat (XZ): the turret sits on top of a tall watchtower
	local range = t.TurretRange * S
	local cooldown = math.max(0.8, 3 - t.TurretRate)
	local damage = 20 + t.TurretDamage
	local plot = state.Info.Plot
	local now = os.clock()
	for _, p in Players:GetPlayers() do
		if p ~= owner and not isPartner(owner, p) then
			local root = aliveRoot(p)
			if root and (state.TurretCooldown[p] or 0) <= now and Vector2.new(root.Position.X - head.Position.X, root.Position.Z - head.Position.Z).Magnitude <= range then
				local inPlot = PlotService.GetPlotAt(root.Position)
				if inPlot == plot then
					local okC, carrying = call("StealService", "IsCarrying", p)
					if okC and carrying == true then
						state.TurretCooldown[p] = now + cooldown
						local from = head.Position + Vector3.new(0, 0.5, 0)
						head.CFrame = CFrame.lookAt(head.Position, Vector3.new(root.Position.X, head.Position.Y, root.Position.Z))
						local barrel = state.TurretBarrel
						if barrel and barrel.Parent then
							barrel.CFrame = head.CFrame * CFrame.new(0, 0, -2.8 * S)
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

	-- status line over the entrance (the sign below it has the name)
	if info.StatusLabel then
		local parts = {}
		local crew = #partnersOf(player)
		if crew > 0 then
			table.insert(parts, "👥 +" .. crew)
		end
		if locked then
			table.insert(parts, string.format("🔒 %ds", state.LockedUntil - now))
		end
		if shieldLeft > 0 then
			table.insert(parts, "🛡️ " .. fmtTime(shieldLeft))
		end
		setStatus(info, table.concat(parts, "  "))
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

	-- buy circles: arming + affordability, 5x per second (+ jump boost off inside other players' bases)
	task.spawn(function()
		while true do
			task.wait(0.2)
			for player, state in states do
				if player.Parent == Players then
					pcall(jumpGate, player)
					local ok, err = pcall(circleTick, state)
					if not ok then
						warn("[PlotService] circle tick error: " .. tostring(err))
					end
				end
			end
		end
	end)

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
