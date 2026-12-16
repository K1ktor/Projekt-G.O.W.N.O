-- PlotService (agent C): plot assignment, tycoon buttons & buildings, slots, lock gate, shield,
-- collector, turret. Everything is built from parts at runtime.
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

local okModelLib, ModelLibrary = pcall(function()
	return require(ReplicatedStorage.Shared.Models.ModelLibrary)
end)
if not okModelLib then
	warn("[PlotService] ModelLibrary unavailable: " .. tostring(ModelLibrary))
	ModelLibrary = nil
end

local PlotService = {}
PlotService.PlotAssigned = Signal.new() -- (player, plot)
PlotService.SlotsChanged = Signal.new() -- (player)
PlotService.UnboxPadsChanged = Signal.new() -- (player)

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------
local EXTRA_SLOTS = 5
local COLLECT_RANGE = 30
local FENCE_HEIGHT = 9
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
	Owner: Player?,
}

type PlayerState = {
	Player: Player,
	Info: PlotInfo,
	LockedUntil: number,
	LockReadyAt: number,
	LockVisual: boolean,
	Buttons: { [string]: BasePart },
	Buildings: { [string]: Model },
	Walkway: Model?,
	TurretHead: BasePart?,
	BillboardLabel: TextLabel?,
	Slots: { CFrame },
	HasExtra: boolean,
	CharConn: RBXScriptConnection?,
	LastToggle: number,
	LastCollect: number,
	LastNeedMsg: number,
	BuyBusy: { [string]: boolean },
	TurretCooldown: { [Player]: number },
	Tick: number,
}

local plotInfos: { PlotInfo } = {}
local infoByPlot: { [Model]: PlotInfo } = {}
local states: { [Player]: PlayerState } = {}
local padTarget: { [BasePart]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local barrierDebounce: { [Player]: number } = {}
local collectDebounce: { [Player]: number } = {}
local liftDebounce: { [Player]: number } = {}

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
	return type(data) == "table" and type(data.Buildings) == "table" and data.Buildings[id] == true
end

local function requiresMet(data: any, def: any): boolean
	return def.Requires == nil or owns(data, def.Requires)
end

local function bestGateId(data: any): string?
	local best, bestDur = nil, -1
	for _, def in Config.BuildingList do
		if def.Kind == "Lock" and owns(data, def.Id) then
			local d = def.LockDuration or Config.Game.LockDuration
			if d >= bestDur then
				best, bestDur = def.Id, d
			end
		end
	end
	return best
end

local function bestFenceId(data: any): string?
	if owns(data, "fence2") then
		return "fence2"
	elseif owns(data, "fence1") then
		return "fence1"
	end
	return nil
end

local function hasUpperStudio(data: any): boolean
	for _, def in Config.BuildingList do
		if def.Kind == "Slot" and def.Offset.Y > 0 and owns(data, def.Id) then
			return true
		end
	end
	return false
end

local UPPER_TO_LOWER: { [string]: string } = {
	studio4 = "studio1",
	studio5 = "studio2",
	studio6 = "studio3",
	studio_left2 = "studio_left1",
	studio_right2 = "studio_right1",
	studio_sky = "studio5",
}

local LOWER_TO_UPPER: { [string]: string } = {}
for upperId, lowerId in UPPER_TO_LOWER do
	LOWER_TO_UPPER[lowerId] = upperId
end

local STUDIO_TIER: { [string]: number } = {
	studio1 = 1,
	studio2 = 2,
	studio3 = 3,
	studio4 = 4,
	studio5 = 5,
	studio6 = 6,
	studio_left1 = 2,
	studio_left2 = 4,
	studio_right1 = 4,
	studio_right2 = 5,
	studio_sky = 6,
}

----------------------------------------------------------------------
-- Building constructors. `at(x,y,z)` = building origin (floor center) space.
----------------------------------------------------------------------
type Built = { Model: Model, Pads: { BasePart }, TurretHead: BasePart?, BillboardLabel: TextLabel? }

local function addPad(model: Model, pads: { BasePart }, cf: CFrame, color: Color3, padSize: number?, glowSize: number?)
	local ps = padSize or 2.8
	local gs = glowSize or (ps + 0.4)
	local pad = mk(model, "SlotPad", Vector3.new(ps, 0.25, ps), cf * CFrame.new(0, 0.125, 0), Color3.fromRGB(35, 35, 45))
	local glow = ghost(mk(model, "SlotGlow", Vector3.new(gs, 0.12, gs), cf * CFrame.new(0, 0.06, 0), color, NEON))
	glow.Parent = pad
	table.insert(pads, pad)
end

-- Per-studio facade palette (outside look). Falls back to a darkened def colour.
local STUDIO_STYLE: { [string]: { Facade: Color3, Accent: Color3, Material: Enum.Material } } = {
	studio1 = { Facade = Color3.fromRGB(52, 40, 72), Accent = COL_PINK, Material = Enum.Material.Brick },
	studio2 = { Facade = Color3.fromRGB(30, 48, 70), Accent = COL_CYAN, Material = Enum.Material.Brick },
	studio3 = { Facade = Color3.fromRGB(72, 40, 38), Accent = Color3.fromRGB(255, 140, 40), Material = Enum.Material.Brick },
	studio4 = { Facade = Color3.fromRGB(40, 34, 82), Accent = Color3.fromRGB(170, 90, 255), Material = Enum.Material.Concrete },
	studio5 = { Facade = Color3.fromRGB(24, 58, 60), Accent = Color3.fromRGB(60, 255, 170), Material = Enum.Material.Concrete },
	studio6 = { Facade = Color3.fromRGB(28, 26, 24), Accent = COL_GOLD, Material = Enum.Material.Marble },
}

local function studioStyle(def: any): { Facade: Color3, Accent: Color3, Material: Enum.Material }
	return STUDIO_STYLE[def.Id]
		or {
			Facade = def.Color:Lerp(Color3.fromRGB(20, 18, 30), 0.75),
			Accent = def.Offset.Y > 0 and COL_CYAN or COL_PINK,
			Material = Enum.Material.Concrete,
		}
end

-- Outer skin of a studio: coloured cladding on back + sides, a window grid with neon sills,
-- a neon cornice, a plinth and a lit name sign on the back. Everything sits >= 0.01 outside the
-- structural walls so no faces are coplanar (no z-fighting). The open front is left untouched.
local function studioFacade(model: Model, def: any, origin: CFrame, W: number, H: number, D: number, style: any)
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local facade, accent, mat = style.Facade, style.Accent, style.Material
	local CT = 0.25 -- cladding thickness
	local cladH = H - 0.58
	local cladY = 0.02 + cladH / 2
	local backZ = -D / 2 - 0.02 - CT / 2
	local sideX = W / 2 + 0.02 + CT / 2
	local outBack = -D / 2 - 0.02 - CT -- outer face of the back cladding
	local outSide = W / 2 + 0.02 + CT -- outer face of the side cladding
	mk(model, "CladBack", Vector3.new(W + 0.04 + 2 * CT, cladH, CT), at(0, cladY, backZ), facade, mat)
	for _, sx in { -1, 1 } do
		mk(model, "CladSide", Vector3.new(CT, cladH, D), at(sx * sideX, cladY, 0), facade, mat)
	end

	-- plinth (dark base band) and neon cornice, both hugging the cladding
	local plinthCol = facade:Lerp(Color3.new(0, 0, 0), 0.5)
	local band = 0.2
	mk(model, "PlinthBack", Vector3.new(W + 2 * CT + 0.44, 0.9, band), at(0, 0.47, outBack - 0.01 - band / 2), plinthCol, Enum.Material.Concrete)
	for _, sx in { -1, 1 } do
		mk(model, "PlinthSide", Vector3.new(band, 0.9, D), at(sx * (outSide + 0.01 + band / 2), 0.47, 0), plinthCol, Enum.Material.Concrete)
	end
	local cy = H - 1.0
	ghost(mk(model, "CorniceBack", Vector3.new(W + 2 * CT + 0.44, 0.22, band), at(0, cy, outBack - 0.01 - band / 2), accent, NEON))
	for _, sx in { -1, 1 } do
		ghost(mk(model, "CorniceSide", Vector3.new(band, 0.22, D), at(sx * (outSide + 0.01 + band / 2), cy, 0), accent, NEON))
	end

	-- windows: dark reflective glass with a neon sill and a dark frame header
	local glass = Color3.fromRGB(28, 36, 56)
	local winH = math.min(3.2, H * 0.32)
	local winY = 1.4 + winH / 2
	local function window(cf: CFrame, w: number)
		-- cf: window centre on the outer cladding face, looking outwards (+Z = outwards)
		local g = mk(model, "Window", Vector3.new(w, winH, 0.12), cf * CFrame.new(0, 0, 0.07), glass, Enum.Material.Glass)
		g.Reflectance = 0.25
		mk(model, "WindowHead", Vector3.new(w + 0.5, 0.3, 0.3), cf * CFrame.new(0, winH / 2 + 0.15, 0.16), plinthCol, SMOOTH)
		ghost(mk(model, "WindowSill", Vector3.new(w + 0.5, 0.18, 0.34), cf * CFrame.new(0, -winH / 2 - 0.09, 0.18), accent, NEON))
	end
	local nBack = W >= 12 and 3 or 2
	local bw = math.min(2.8, (W - 2) / nBack - 1)
	for i = 1, nBack do
		local x = (i - (nBack + 1) / 2) * ((W - 1) / nBack)
		window(at(x, winY, outBack) * CFrame.Angles(0, math.pi, 0), bw)
	end
	local nSide = D >= 9 and 2 or 1
	local sw = math.min(2.6, (D - 2) / nSide - 0.8)
	for _, sx in { -1, 1 } do
		for i = 1, nSide do
			local z = (i - (nSide + 1) / 2) * ((D - 1) / nSide)
			window(at(sx * outSide, winY, z) * CFrame.Angles(0, sx * math.pi / 2, 0), sw)
		end
	end

	-- lit name sign on the back facade (seen from the street behind the plot)
	local signW = math.min(W - 2, 10)
	local signH = 1.7
	local signY = math.min(H - 2.2, winY + winH / 2 + 1.5)
	local signZ = outBack - 0.01 - 0.15
	local s = mk(model, "NameSign", Vector3.new(signW, signH, 0.3), at(0, signY, signZ), Color3.fromRGB(14, 12, 20))
	surfaceText(s, Enum.NormalId.Front, string.upper(def.Name), accent)
	local fz = signZ - 0.2
	ghost(mk(model, "SignFrameT", Vector3.new(signW + 0.3, 0.15, 0.12), at(0, signY + signH / 2 + 0.08, fz), accent, NEON))
	ghost(mk(model, "SignFrameB", Vector3.new(signW + 0.3, 0.15, 0.12), at(0, signY - signH / 2 - 0.08, fz), accent, NEON))
	for _, sx in { -1, 1 } do
		ghost(mk(model, "SignFrameS", Vector3.new(0.15, signH, 0.12), at(sx * (signW / 2 + 0.08), signY, fz), accent, NEON))
	end

	-- front corner fins: dark columns with a vertical neon strip, frame the open front from outside
	for _, sx in { -1, 1 } do
		mk(model, "Fin", Vector3.new(0.5, H - 0.6, 0.9), at(sx * (outSide - 0.25), (H - 0.6) / 2 + 0.02, D / 2 + 0.47), plinthCol, Enum.Material.Metal)
		ghost(mk(model, "FinNeon", Vector3.new(0.16, H - 1.6, 0.16), at(sx * (outSide - 0.25), (H - 0.6) / 2 + 0.02, D / 2 + 0.95), accent, NEON))
		-- wall sconce on each side
		local sc = ghost(mk(model, "Sconce", Vector3.new(0.3, 0.7, 0.5), at(sx * (outSide + 0.16), H * 0.62, D / 2 - 1.3), Color3.fromRGB(255, 235, 200), NEON))
		sc.Transparency = 0.1
	end
end

-- Roof dressing for studios that can never get another floor on top (upper floor / penthouse).
local function studioRoof(model: Model, def: any, origin: CFrame, W: number, H: number, D: number, style: any)
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local top = H + 0.08
	local accent = style.Accent
	local dark = style.Facade:Lerp(Color3.new(0, 0, 0), 0.5)
	-- low parapet around the roof edge, neon cap
	local pw, ph = 0.4, 0.8
	local ex, ez = W / 2 + 0.3, D / 2 + 0.3
	for _, sz in { -1, 1 } do
		mk(model, "Parapet", Vector3.new(2 * ex, ph, pw), at(0, top + ph / 2, sz * (ez - pw / 2)), dark, Enum.Material.Concrete)
		ghost(mk(model, "ParapetNeon", Vector3.new(2 * ex, 0.12, pw + 0.04), at(0, top + ph + 0.06, sz * (ez - pw / 2)), accent, NEON))
	end
	for _, sx in { -1, 1 } do
		mk(model, "Parapet", Vector3.new(pw, ph, 2 * ez - 2 * pw), at(sx * (ex - pw / 2), top + ph / 2, 0), dark, Enum.Material.Concrete)
		ghost(mk(model, "ParapetNeon", Vector3.new(pw + 0.04, 0.12, 2 * ez - 2 * pw), at(sx * (ex - pw / 2), top + ph + 0.06, 0), accent, NEON))
	end
	-- AC unit + antenna with a blinking-red tip
	mk(model, "AC", Vector3.new(2.6, 1.4, 1.8), at(-W / 4, top + 0.7, -D / 4), Color3.fromRGB(170, 172, 182), Enum.Material.DiamondPlate)
	mk(model, "ACFan", Vector3.new(1.4, 0.1, 1.4), at(-W / 4, top + 1.45, -D / 4), Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
	cylinderUp(model, "Antenna", 0.25, 5, at(W / 3, top, -D / 4), Color3.fromRGB(50, 50, 55), Enum.Material.Metal)
	ghost(mk(model, "AntennaTip", Vector3.new(0.6, 0.6, 0.6), at(W / 3, top + 5.2, -D / 4), COL_BAD, NEON, Enum.PartType.Ball))
	-- big rooftop sign facing the plaza
	local label = def.Id == "studio6" and "★ PENTHOUSE ★" or "● ON AIR"
	local signCol = def.Id == "studio6" and COL_GOLD or Color3.fromRGB(255, 50, 60)
	local sW = math.min(W - 3, 9)
	local postH = 1.2
	for _, sx in { -1, 1 } do
		mk(model, "SignPost", Vector3.new(0.3, postH, 0.3), at(sx * (sW / 2 - 0.6), top + postH / 2, D / 2 - 1.6), dark, Enum.Material.Metal)
	end
	local box = mk(model, "RoofSign", Vector3.new(sW, 2, 0.5), at(0, top + postH + 1, D / 2 - 1.6), Color3.fromRGB(16, 14, 20))
	surfaceText(box, FRONT_FACE, label, signCol)
	ghost(mk(model, "RoofSignGlow", Vector3.new(sW + 0.3, 0.18, 0.18), at(0, top + postH + 2.1, D / 2 - 1.6 + 0.2), signCol, NEON))
	ghost(mk(model, "RoofSignGlowB", Vector3.new(sW + 0.3, 0.18, 0.18), at(0, top + postH - 0.1, D / 2 - 1.6 + 0.2), signCol, NEON))
end

local function buildLegacyStudio(def: any, origin: CFrame, model: Model): Built
	local W, H, D = def.Size.X, def.Size.Y, def.Size.Z
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	local style = studioStyle(def)
	-- interior walls: soft muted tone (studio feel, never blown-out white)
	local wall = def.Color:Lerp(Color3.fromRGB(58, 54, 78), 0.62)
	local trim = style.Accent
	mk(model, "Floor", Vector3.new(W, 0.4, D), at(0, 0.2, 0), Color3.fromRGB(60, 55, 75), Enum.Material.WoodPlanks)
	mk(model, "BackWall", Vector3.new(W, H, 0.6), at(0, H / 2, -D / 2 + 0.3), wall)
	-- side walls start behind the back wall's inner face (no overlapping coplanar faces)
	mk(model, "LeftWall", Vector3.new(0.6, H, D - 0.6), at(-W / 2 + 0.3, H / 2, 0.3), wall)
	mk(model, "RightWall", Vector3.new(0.6, H, D - 0.6), at(W / 2 - 0.3, H / 2, 0.3), wall)
	-- roof top sits 0.08 above the wall tops (was exactly coplanar -> flicker)
	mk(model, "Roof", Vector3.new(W + 0.6, 0.6, D + 0.6), at(0, H - 0.22, 0), style.Facade:Lerp(Color3.new(0, 0, 0), 0.4), Enum.Material.Concrete)
	local header = mk(model, "Header", Vector3.new(W - 1.2, 1.6, 0.6), at(0, H - 1.4, D / 2 - 0.3), Color3.fromRGB(18, 16, 24))
	surfaceText(header, FRONT_FACE, "● ON AIR  " .. string.upper(def.Name), Color3.fromRGB(255, 70, 70))
	-- neon frame around the open front
	mk(model, "TrimL", Vector3.new(0.35, H, 0.35), at(-W / 2 + 0.2, H / 2, D / 2 + 0.1), trim, NEON)
	mk(model, "TrimR", Vector3.new(0.35, H, 0.35), at(W / 2 - 0.2, H / 2, D / 2 + 0.1), trim, NEON)
	mk(model, "TrimT", Vector3.new(W, 0.35, 0.35), at(0, H - 0.2, D / 2 + 0.1), trim, NEON)
	-- acoustic panels on the back wall
	for i = -2, 2 do
		local c = (i % 2 == 0) and Color3.fromRGB(40, 40, 50) or Color3.fromRGB(70, 40, 90)
		ghost(mk(model, "Panel", Vector3.new(1.6, 2.4, 0.2), at(i * 2.2, H * 0.55, -D / 2 + 0.7), c, Enum.Material.Fabric))
	end
	-- thin LED strip along the top of the back wall (inside), accent colour
	ghost(mk(model, "LedStrip", Vector3.new(W - 1.4, 0.12, 0.12), at(0, H - 0.9, -D / 2 + 0.67), trim, NEON))
	-- desk + monitor + mic
	mk(model, "Desk", Vector3.new(W * 0.45, 0.3, 1.4), at(0, 2.6, -D / 2 + 1.6), Color3.fromRGB(30, 30, 35))
	mk(model, "DeskLeg", Vector3.new(W * 0.45, 2.3, 0.3), at(0, 1.35, -D / 2 + 1.1), Color3.fromRGB(30, 30, 35))
	local screen = mk(model, "Monitor", Vector3.new(2.6, 1.6, 0.2), at(-1.2, 3.6, -D / 2 + 1.2), Color3.fromRGB(70, 150, 230), SMOOTH)
	surfaceText(screen, FRONT_FACE, "LIVE", Color3.new(1, 1, 1))
	mk(model, "Monitor2", Vector3.new(2.6, 1.6, 0.2), at(1.6, 3.6, -D / 2 + 1.2), Color3.fromRGB(220, 90, 160), SMOOTH)
	-- two mini ring lights
	for _, sx in { -1, 1 } do
		local base = at(sx * (W / 2 - 1.5), 0.4, -D / 2 + 2)
		cylinderUp(model, "RLPole", 0.25, 4.2, base, Color3.fromRGB(30, 30, 30))
		ring(model, base * CFrame.new(0, 5, 0) * CFrame.Angles(0, sx * -0.5, 0), 0.9, 0.2, Color3.fromRGB(255, 250, 220), 10)
	end
	-- ceiling lamp: dim warm light, enough to read the room without washing it out
	local lamp = ghost(mk(model, "Lamp", Vector3.new(2, 0.2, 2), at(0, H - 0.65, 0), Color3.fromRGB(235, 230, 215), SMOOTH))
	light(lamp, Color3.fromRGB(255, 236, 210), 12, 0.45)

	studioFacade(model, def, origin, W, H, D, style)
	if def.Offset.Y > 0 then
		studioRoof(model, def, origin, W, H, D, style)
	end

	local pads = {}
	local n = def.Slots or 0
	local spacing = math.min(3.3, (W - 2.5) / math.max(n - 1, 1))
	for i = 1, n do
		local x = (i - (n + 1) / 2) * spacing
		addPad(model, pads, at(x, 0.4, 0.8), trim)
	end
	return { Model = model, Pads = pads }
end

local function buildStudio(def: any, origin: CFrame, model: Model, state: PlayerState?): Built
	local data = state and getData(state.Player) or nil
	local isUpperFloor = def.Offset.Y > 0
	local upperId = LOWER_TO_UPPER[def.Id]
	local hasAbove = upperId ~= nil and owns(data, upperId)
	local tierIndex = STUDIO_TIER[def.Id] or (if def.Offset.Y >= 20 then 6 elseif isUpperFloor then 4 else 1)

	if ModelLibrary and type(ModelLibrary.StudioSpec) == "function" and type(ModelLibrary.Build) == "function" then
		local okCyber, spec, cyberModel = pcall(function()
			local s = ModelLibrary.StudioSpec({
				tier = tierIndex,
				includeSteps = not isUpperFloor,
				includeRoofHolo = not hasAbove,
				includeDoor = false,
				includeInterior = false,
				supportToY = if hasAbove then 10 else nil,
			})
			local m = ModelLibrary.Build(s, {
				origin = origin * CFrame.Angles(0, math.pi, 0),
				anchored = true,
				parent = model,
				name = "StudioCyber",
			})
			return s, m
		end)
		if okCyber and spec and cyberModel then
			local meta = spec.meta or {}
			local floorTopY = tonumber(meta.floorTopY) or 0.5
			local slotZ = tonumber(meta.slotZ) or 0.4
			local interiorW = tonumber(meta.interiorWidth) or 12.6
			local style = studioStyle(def)
			local pads = {}
			local n = def.Slots or 0
			if n > 0 then
				local padSize = if n >= 5 then 2.0 elseif n == 4 then 2.4 else 2.8
				local glowSize = if n >= 5 then 2.3 elseif n == 4 then 2.7 else 3.2
				local maxSpan = math.max(interiorW - glowSize - 0.3, 1)
				local spacing = if n > 1 then math.min(if n >= 5 then 2.45 elseif n == 4 then 3.1 else 3.8, maxSpan / (n - 1)) else 0
				for i = 1, n do
					local x = (i - (n + 1) / 2) * spacing
					-- Keep pad CFrame aligned with `origin` (so slotCFrameOfPad faces +Z plot front), at Z = -slotZ (rotated studio's +slotZ).
					addPad(model, pads, origin * CFrame.new(x, floorTopY, -slotZ), style.Accent, padSize, glowSize)
				end
			end
			return { Model = model, Pads = pads }
		else
			warn("[PlotService] StudioCyber failed for " .. tostring(def.Id) .. ": " .. tostring(spec))
			local stray = model:FindFirstChild("StudioCyber")
			if stray then
				stray:Destroy()
			end
		end
	end

	return buildLegacyStudio(def, origin, model)
end

local function buildRingLight(def: any, origin: CFrame, model: Model): Built
	local H = def.Size.Y
	local R = def.Size.X * 0.9
	local col = def.Color
	cylinderUp(model, "Base", def.Size.X + 2, 0.8, origin, Color3.fromRGB(40, 40, 50))
	cylinderUp(model, "BaseGlow", def.Size.X + 2.3, 0.25, origin * CFrame.new(0, 0.3, 0), col, NEON)
	local ringCenterY = H - R
	cylinderUp(model, "Pole", 0.7, ringCenterY - R + 0.3, origin * CFrame.new(0, 0.8, 0), Color3.fromRGB(30, 30, 35), Enum.Material.Metal)
	local center = origin * CFrame.new(0, ringCenterY, 0)
	ring(model, center, R, 0.7, col, 20)
	ring(model, center, R - 0.6, 0.25, Color3.new(1, 1, 1), 18)
	local core = ghost(mk(model, "Core", Vector3.new(0.6, 0.6, 0.6), center, col, NEON, Enum.PartType.Ball))
	core.Transparency = 0.4
	local spot = Instance.new("SpotLight")
	spot.Face = FRONT_FACE
	spot.Range = 22
	spot.Angle = 60
	spot.Brightness = 0.9
	spot.Color = col
	spot.Parent = core
	light(core, col, 12, 0.6)
	local tag = billboard(core, model, Vector2.new(6, 1.5), R + 2.5, 70)
	label(tag, string.format("+%d%% INCOME", math.floor((def.IncomeBonus or 0) * 100 + 0.5)), COL_OK, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return { Model = model, Pads = {} }
end

local function buildGate(def: any, origin: CFrame, model: Model): Built
	local W, H = def.Size.X, def.Size.Y
	local D = math.max(def.Size.Z, 2) + 0.5
	local col = def.Color
	local accent = (def.Id == "gate3") and Color3.fromRGB(255, 0, 60) or (def.Id == "gate2" and COL_CYAN or COL_GOLD)
	for _, sx in { -1, 1 } do
		mk(model, "Pillar", Vector3.new(2, H, D), origin * CFrame.new(sx * (W / 2 - 1), H / 2, 0), col, Enum.Material.Metal)
		mk(model, "PillarNeon", Vector3.new(0.4, H - 1, 0.4), origin * CFrame.new(sx * (W / 2 - 1), H / 2, D / 2 + 0.1), accent, NEON)
		local cap = mk(model, "Cap", Vector3.new(1.4, 1.4, 1.4), origin * CFrame.new(sx * (W / 2 - 1), H + 0.7, 0), accent, NEON, Enum.PartType.Ball)
		light(cap, accent, 10, 0.7)
	end
	-- beam spans only between the pillars (sharing their outer/top faces caused z-fighting)
	local beam = mk(model, "Beam", Vector3.new(W - 4, 1.8, D - 0.2), origin * CFrame.new(0, H - 1, 0), col, Enum.Material.Metal)
	surfaceText(beam, FRONT_FACE, "🔒 " .. string.upper(def.Name), accent)
	if def.Id == "gate3" then
		for i = 1, 5 do
			ghost(mk(model, "LaserEmitter", Vector3.new(W - 4, 0.15, 0.15), origin * CFrame.new(0, i * (H - 2) / 6, D / 2), accent, NEON))
		end
	elseif def.Id == "gate2" then
		for _, sx in { -1, 1 } do
			mk(model, "Brace", Vector3.new(0.6, H, 0.6), origin * CFrame.new(sx * (W / 2 - 2.6), H / 2, -D / 2), col, Enum.Material.DiamondPlate)
		end
	end
	return { Model = model, Pads = {} }
end

local function shell(model: Model, origin: CFrame, W: number, H: number, D: number, color: Color3, doorW: number, doorH: number, material: Enum.Material?)
	local function at(x: number, y: number, z: number): CFrame
		return origin * CFrame.new(x, y, z)
	end
	mk(model, "Floor", Vector3.new(W, 0.4, D), at(0, 0.2, 0), Color3.fromRGB(50, 50, 55), Enum.Material.Concrete)
	mk(model, "BackWall", Vector3.new(W, H, 0.6), at(0, H / 2, -D / 2 + 0.3), color, material)
	-- side walls fit between the back wall and the front pieces (no overlapping coplanar faces)
	mk(model, "LeftWall", Vector3.new(0.6, H, D - 1.2), at(-W / 2 + 0.3, H / 2, 0), color, material)
	mk(model, "RightWall", Vector3.new(0.6, H, D - 1.2), at(W / 2 - 0.3, H / 2, 0), color, material)
	-- roof top 0.08 above the wall tops (was coplanar)
	mk(model, "Roof", Vector3.new(W + 0.8, 0.6, D + 0.8), at(0, H - 0.22, 0), color:Lerp(Color3.new(0, 0, 0), 0.35), material)
	local side = (W - doorW) / 2
	if side > 0.05 then
		mk(model, "FrontL", Vector3.new(side, H, 0.6), at(-W / 2 + side / 2, H / 2, D / 2 - 0.3), color, material)
		mk(model, "FrontR", Vector3.new(side, H, 0.6), at(W / 2 - side / 2, H / 2, D / 2 - 0.3), color, material)
	end
	local topH = H - doorH
	if topH > 0.05 then
		mk(model, "FrontTop", Vector3.new(doorW, topH, 0.6), at(0, H - topH / 2, D / 2 - 0.3), color, material)
	end
end

local function sign(model: Model, origin: CFrame, W: number, y: number, z: number, text: string, color: Color3)
	local s = mk(model, "Sign", Vector3.new(W, 1.8, 0.3), origin * CFrame.new(0, y, z), Color3.fromRGB(20, 20, 25))
	surfaceText(s, FRONT_FACE, text, color)
	ghost(mk(model, "SignGlow", Vector3.new(W + 0.4, 0.2, 0.2), origin * CFrame.new(0, y - 1, z + 0.1), color, NEON))
end

local function buildGarage(def: any, origin: CFrame, model: Model): Built
	local W, H, D = def.Size.X, def.Size.Y, def.Size.Z
	shell(model, origin, W, H, D, def.Color, W - 3, H - 2.5, Enum.Material.Metal)
	sign(model, origin, W - 2, H - 1.25, D / 2 + 0.1, "🚗 GARAGE", COL_GOLD)
	-- hazard stripes on the floor at the door
	for i = -4, 4 do
		local c = (i % 2 == 0) and COL_GOLD or Color3.fromRGB(20, 20, 20)
		ghost(mk(model, "Stripe", Vector3.new((W - 3) / 9, 0.06, 1), origin * CFrame.new(i * (W - 3) / 9, 0.45, D / 2 - 1), c))
	end
	local lamp = ghost(mk(model, "Lamp", Vector3.new(W - 4, 0.2, 0.5), origin * CFrame.new(0, H - 0.7, 0), Color3.new(1, 1, 1), NEON))
	light(lamp, Color3.new(1, 1, 1), 12, 0.6)
	mk(model, "Toolbox", Vector3.new(2, 2.5, 1.2), origin * CFrame.new(-W / 2 + 1.6, 1.65, -D / 2 + 1.2), Color3.fromRGB(200, 30, 30))
	mk(model, "Tire", Vector3.new(1, 2.4, 2.4), origin * CFrame.new(W / 2 - 1.6, 1.6, -D / 2 + 1.8), Color3.fromRGB(25, 25, 25), SMOOTH, Enum.PartType.Cylinder)
	return { Model = model, Pads = {} }
end

local function buildArmory(def: any, origin: CFrame, model: Model): Built
	local W, H, D = def.Size.X, def.Size.Y, def.Size.Z
	shell(model, origin, W, H, D, def.Color, 4, 6, Enum.Material.Brick)
	sign(model, origin, W - 1, H - 1.2, D / 2 + 0.1, "⚔️ ARMORY", COL_BAD)
	-- weapon rack on the back wall
	mk(model, "Rack", Vector3.new(W - 2, 0.3, 0.6), origin * CFrame.new(0, 4, -D / 2 + 0.9), Color3.fromRGB(70, 50, 30), Enum.Material.Wood)
	for i = -2, 2 do
		ghost(mk(model, "Weapon", Vector3.new(0.3, 3, 0.3), origin * CFrame.new(i * 1.4, 4.6, -D / 2 + 0.9) * CFrame.Angles(0, 0, 0.2), Color3.fromRGB(150, 150, 160), Enum.Material.Metal))
	end
	for _, sx in { -1, 1 } do
		mk(model, "Crate", Vector3.new(1.8, 1.8, 1.8), origin * CFrame.new(sx * (W / 2 - 1.6), 1.3, D / 2 - 2.5), Color3.fromRGB(90, 110, 60), Enum.Material.Wood)
	end
	local lamp = ghost(mk(model, "Lamp", Vector3.new(1.4, 0.2, 1.4), origin * CFrame.new(0, H - 0.7, 0), Color3.fromRGB(255, 120, 80), NEON))
	light(lamp, Color3.fromRGB(255, 140, 100), 10, 0.6)
	return { Model = model, Pads = {} }
end

local function buildServerRoom(def: any, origin: CFrame, model: Model): Built
	local W, H, D = def.Size.X, def.Size.Y, def.Size.Z
	shell(model, origin, W, H, D, def.Color, 3, 6, Enum.Material.Metal)
	sign(model, origin, W - 1, H - 1, D / 2 + 0.1, "🖥️ ALGORITHM", COL_CYAN)
	for _, sx in { -1, 1 } do
		local rx = sx * (W / 2 - 1.6)
		mk(model, "Rack", Vector3.new(1.8, H - 2, D - 2.5), origin * CFrame.new(rx, (H - 2) / 2 + 0.4, -0.4), Color3.fromRGB(15, 15, 20), Enum.Material.Metal)
		for row = 1, 6 do
			local c = (row % 2 == 0) and COL_OK or COL_CYAN
			ghost(mk(model, "Led", Vector3.new(0.15, 0.15, D - 3), origin * CFrame.new(rx - sx * 0.95, row * (H - 2.5) / 7 + 0.5, -0.4), c, NEON))
		end
	end
	-- outside light strip
	for _, sx in { -1, 1 } do
		ghost(mk(model, "Strip", Vector3.new(0.25, H - 1, 0.25), origin * CFrame.new(sx * (W / 2 + 0.05), H / 2, D / 2 + 0.05), COL_CYAN, NEON))
	end
	return { Model = model, Pads = {} }
end

local function buildCloud(def: any, origin: CFrame, model: Model): Built
	local W, H = def.Size.X, def.Size.Y
	cylinderUp(model, "Pedestal", W * 0.7, 2, origin, Color3.fromRGB(60, 60, 80), Enum.Material.Metal)
	cylinderUp(model, "PedGlow", W * 0.72, 0.3, origin * CFrame.new(0, 1.6, 0), COL_CYAN, NEON)
	cylinderUp(model, "Beam", 0.5, H * 0.35, origin * CFrame.new(0, 2, 0), COL_CYAN, NEON)
	local cy = 2 + H * 0.5
	local blobs = {
		{ 0, 0, 0, 3.6 },
		{ -2.2, -0.5, 0.3, 2.8 },
		{ 2.3, -0.4, -0.2, 3 },
		{ 0.8, 1.2, 0.5, 2.6 },
		{ -1, 1, -0.6, 2.4 },
	}
	for _, b in blobs do
		ghost(mk(model, "Cloud", Vector3.new(b[4], b[4], b[4]), origin * CFrame.new(b[1], cy + b[2], b[3]), Color3.fromRGB(245, 248, 255), SMOOTH, Enum.PartType.Ball))
	end
	local core = ghost(mk(model, "Core", Vector3.new(1, 1, 1), origin * CFrame.new(0, cy, 0), COL_CYAN, NEON, Enum.PartType.Ball))
	light(core, COL_CYAN, 12, 0.8)
	local tag = billboard(core, model, Vector2.new(6, 1.5), 3.5, 70)
	label(tag, "☁️ CLOUD BACKUP", COL_CYAN, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return { Model = model, Pads = {} }
end

local function buildBillboard(def: any, origin: CFrame, model: Model): Built
	local W, BH = def.Size.X, def.Size.Y
	local bottom = 21
	local top = bottom + BH
	for _, sx in { -1, 1 } do
		cylinderUp(model, "Post", 1.2, top, origin * CFrame.new(sx * (W / 2 - 3), 0, -0.8), Color3.fromRGB(60, 60, 65), Enum.Material.Metal)
	end
	local frame = mk(model, "Frame", Vector3.new(W + 1, BH + 1, 0.8), origin * CFrame.new(0, bottom + BH / 2, -0.4), Color3.fromRGB(20, 20, 25), Enum.Material.Metal)
	frame.Name = "Frame"
	local board = mk(model, "Board", Vector3.new(W, BH, def.Size.Z), origin * CFrame.new(0, bottom + BH / 2, 0.1), Color3.fromRGB(10, 10, 15))
	local sg = Instance.new("SurfaceGui")
	sg.Face = FRONT_FACE
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.Brightness = 1.1
	sg.Parent = board
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(25, 10, 40)
	bg.Parent = sg
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(255, 100, 0), Color3.fromRGB(160, 0, 200))
	grad.Rotation = 30
	grad.Parent = bg
	label(bg, "🔥 NOW TRENDING 🔥", Color3.new(1, 1, 1), UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.9, 0.25))
	local nameLabel = label(bg, "...", COL_GOLD, UDim2.fromScale(0.05, 0.33), UDim2.fromScale(0.9, 0.42))
	label(bg, "SUBSCRIBE • LIKE • STEAL", Color3.fromRGB(255, 220, 255), UDim2.fromScale(0.1, 0.78), UDim2.fromScale(0.8, 0.17))
	for _, sx in { -1, 1 } do
		local spot = ghost(mk(model, "Spot", Vector3.new(1, 1, 1), origin * CFrame.new(sx * W / 3, bottom - 0.5, 3), Color3.new(1, 1, 1), NEON, Enum.PartType.Ball))
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Top
		sl.Range = 16
		sl.Angle = 55
		sl.Brightness = 1
		sl.Parent = spot
	end
	ghost(mk(model, "TopNeon", Vector3.new(W + 1, 0.4, 0.4), origin * CFrame.new(0, top + 0.7, 0.1), COL_PINK, NEON))
	return { Model = model, Pads = {}, BillboardLabel = nameLabel }
end

local function buildTurret(def: any, origin: CFrame, model: Model): Built
	local H = def.Size.Y
	cylinderUp(model, "Base", def.Size.X + 1, 1, origin, Color3.fromRGB(40, 40, 45), Enum.Material.DiamondPlate)
	cylinderUp(model, "Glow", def.Size.X + 1.3, 0.3, origin * CFrame.new(0, 0.55, 0), COL_BAD, NEON)
	cylinderUp(model, "Column", 1.6, H - 2.5, origin * CFrame.new(0, 1, 0), def.Color, Enum.Material.Metal)
	local head = mk(model, "Head", Vector3.new(3, 3, 3), origin * CFrame.new(0, H - 1, 0), Color3.fromRGB(50, 50, 55), Enum.Material.Metal, Enum.PartType.Ball)
	mk(model, "Barrel", Vector3.new(0.6, 0.6, 3), origin * CFrame.new(0, H - 1, 2), Color3.fromRGB(30, 30, 30), Enum.Material.Metal)
	local eye = ghost(mk(model, "Eye", Vector3.new(0.7, 0.7, 0.7), origin * CFrame.new(0, H - 0.6, 1.4), COL_BAD, NEON, Enum.PartType.Ball))
	light(eye, COL_BAD, 8, 0.8)
	local tag = billboard(head, model, Vector2.new(6, 1.2), 2.8, 60)
	label(tag, "🛡️ ANTI-THIEF TURRET", COL_BAD, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	return { Model = model, Pads = {}, TurretHead = head }
end

local function buildGeneric(def: any, origin: CFrame, model: Model): Built
	local W, H, D = def.Size.X, def.Size.Y, def.Size.Z
	mk(model, "Body", Vector3.new(W, H, D), origin * CFrame.new(0, H / 2, 0), def.Color)
	sign(model, origin, W, H - 1, D / 2 + 0.2, string.upper(def.Name), COL_GOLD)
	return { Model = model, Pads = {} }
end

local function buildFence(def: any, _origin: CFrame, model: Model, state: PlayerState?): Built
	local info = state and state.Info
	local data = state and getData(state.Player)
	if not info then
		return { Model = model, Pads = {} }
	end
	local frame = info.Frame
	local ez = info.EntranceZ
	local hz = info.HalfZ
	local minX = owns(data, "wing_left") and -(info.HalfX + 36) or -info.HalfX
	local maxX = owns(data, "wing_right") and (info.HalfX + 36) or info.HalfX
	local isLaser = def.Id == "fence2"
	local H = isLaser and 11 or 9
	local postCol = isLaser and Color3.fromRGB(22, 24, 36) or Color3.fromRGB(28, 32, 44)
	local railCol = isLaser and Color3.fromRGB(255, 40, 140) or COL_CYAN
	local panelCol = isLaser and Color3.fromRGB(255, 40, 140) or Color3.fromRGB(16, 44, 68)
	local panelMat = isLaser and Enum.Material.ForceField or Enum.Material.Glass
	local panelTrans = isLaser and 0.78 or 0.42
	local gateGapHalf = 14

	local function L(x: number, y: number, z: number): CFrame
		return frame * CFrame.new(x, y, z)
	end

	local function addPost(x: number, z: number)
		local pw = isLaser and 1.35 or 1.05
		mk(model, "FencePost", Vector3.new(pw, H + 0.5, pw), L(x, (H + 0.5) / 2, z), postCol, Enum.Material.Metal)
		ghost(mk(model, "FenceCap", Vector3.new(pw + 0.25, 0.35, pw + 0.25), L(x, H + 0.55, z), railCol, NEON))
	end

	local function addSegment(a: Vector3, b: Vector3)
		local delta = b - a
		local len = delta.Magnitude
		if len < 0.5 then
			return
		end
		local mid = (a + b) / 2
		local look = CFrame.lookAt(mid, b)
		local segCF = frame * look

		-- Solid protective barrier panel (kept slightly above BoundaryCurb at 0.32 so faces never z-fight)
		local plinth = mk(model, "FencePlinth", Vector3.new(0.9, 0.35, len), segCF * CFrame.new(0, 0.45, 0), postCol, Enum.Material.Metal)
		plinth.CanCollide = true
		local panel = mk(model, "FencePanel", Vector3.new(0.45, H - 0.65, len), segCF * CFrame.new(0, 0.65 + (H - 0.65) / 2, 0), panelCol, panelMat)
		panel.Transparency = panelTrans
		panel.CanCollide = true
		panel.CastShadow = false

		-- Top neon rail
		ghost(mk(model, "FenceTopRail", Vector3.new(0.65, 0.28, len), segCF * CFrame.new(0, H + 0.14, 0), railCol, NEON))

		if isLaser then
			for _, barY in { 2.3, 4.6, 6.9, 9.2 } do
				ghost(mk(model, "LaserBar", Vector3.new(0.22, 0.18, len), segCF * CFrame.new(0, barY, 0), railCol, NEON))
			end
		end

		local nSpans = math.max(1, math.floor(len / 14))
		for i = 0, nSpans do
			local p = a + delta * (i / nSpans)
			addPost(p.X, p.Z)
		end
	end

	local leftX = minX + 0.55
	local rightX = maxX - 0.55
	local backZ = -hz + 0.55
	-- Left side, Back side, Right side, and Front segments leaving X = -14..+14 at Z = 30 clear for Gate
	addSegment(Vector3.new(leftX, 0, ez), Vector3.new(leftX, 0, backZ))
	addSegment(Vector3.new(leftX, 0, backZ), Vector3.new(rightX, 0, backZ))
	addSegment(Vector3.new(rightX, 0, backZ), Vector3.new(rightX, 0, ez))
	if -gateGapHalf > leftX + 0.5 then
		addSegment(Vector3.new(leftX, 0, ez), Vector3.new(-gateGapHalf, 0, ez))
	end
	if rightX - 0.5 > gateGapHalf then
		addSegment(Vector3.new(gateGapHalf, 0, ez), Vector3.new(rightX, 0, ez))
	end

	return { Model = model, Pads = {} }
end

local function buildExpansion(def: any, _origin: CFrame, model: Model, state: PlayerState?): Built
	local info = state and state.Info
	if not info then
		return { Model = model, Pads = {} }
	end
	local isLeft = def.Side == "Left"
	local sideSign = isLeft and -1 or 1
	local W = def.Size.X -- 36
	local D = def.Size.Z -- 84
	local centerX = sideSign * (info.HalfX + W / 2) -- ±66
	local frame = info.Frame
	local accent = isLeft and COL_CYAN or COL_PINK

	local function L(x: number, y: number, z: number): CFrame
		return frame * CFrame.new(x, y, z)
	end

	-- Main walkable platform deck flush with Base (top at local Y = 0, world Y = 1.0)
	local deck = mk(model, "WingDeck", Vector3.new(W, 1, D), L(centerX, -0.5, 0), Color3.fromRGB(34, 38, 52), Enum.Material.Slate)
	deck.CanCollide = true

	-- Under-hull & subtle cyber underglow
	mk(model, "WingHull", Vector3.new(W - 3, 0.8, D - 3), L(centerX, -1.4, 0), Color3.fromRGB(20, 24, 34), Enum.Material.Metal)
	local under = ghost(mk(model, "WingUnderglow", Vector3.new(W - 1.5, 0.22, D - 1.5), L(centerX, -1.12, 0), accent, NEON))
	under.Transparency = 0.35

	-- Checkerboard cyber floor tiles matching Base (top at Y = 0.10)
	local tile = 10
	local cols = 3
	local rows = 8
	for ix = 0, cols - 1 do
		for iz = 0, rows - 1 do
			local tx = centerX - (cols - 1) * tile / 2 + ix * tile
			local tz = -D / 2 + 7 + iz * tile
			local tc = ((ix + iz) % 2 == 0) and Color3.fromRGB(40, 44, 58) or Color3.fromRGB(52, 52, 70)
			local t = mk(model, "WingTile", Vector3.new(tile - 0.2, 0.1, tile - 0.2), L(tx, 0.05, tz), tc, Enum.Material.Slate)
			t.CanQuery = false
		end
	end

	-- Glowing connector path across from Base cross-path (Z = -4) to wing studio center
	local pathW = W - 6
	local pathCenterX = centerX - sideSign * 2
	mk(model, "WingPath", Vector3.new(pathW, 0.12, 3.6), L(pathCenterX, 0.12, -4), Color3.fromRGB(28, 28, 36), Enum.Material.Slate).CanQuery = false
	for _, sz in { -1, 1 } do
		ghost(mk(model, "WingPathGlow", Vector3.new(pathW, 0.16, 0.3), L(pathCenterX, 0.18, -4 + sz * 1.9), accent, NEON))
	end

	-- Cyber edge curbs on the 3 outer edges (outer side, back, front)
	local curbCol = Color3.fromRGB(26, 30, 44)
	local outerX = centerX + sideSign * (W / 2 - 0.35)
	ghost(mk(model, "WingCurbSide", Vector3.new(0.7, 0.25, D), L(outerX, 0.125, 0), curbCol, Enum.Material.Metal))
	ghost(mk(model, "WingCurbSideGlow", Vector3.new(0.18, 0.08, D - 0.6), L(outerX, 0.29, 0), accent, NEON))
	for _, sz in { -1, 1 } do
		local cz = sz * (D / 2 - 0.35)
		ghost(mk(model, "WingCurbEnd", Vector3.new(W, 0.25, 0.7), L(centerX, 0.125, cz), curbCol, Enum.Material.Metal))
		ghost(mk(model, "WingCurbEndGlow", Vector3.new(W - 0.6, 0.08, 0.18), L(centerX, 0.29, cz), accent, NEON))
	end

	return { Model = model, Pads = {} }
end

local function buildSpeedStation(def: any, origin: CFrame, model: Model): Built
	local col = def.Color
	local H = def.Size.Y
	-- Compact 4.4x4.4 cyber boost pad (clear of walkway ramp at X=-38.2 and Armory at X=-27)
	local base = mk(model, "PadBase", Vector3.new(4.4, 0.32, 4.4), origin * CFrame.new(0, 0.16, 0), Color3.fromRGB(24, 28, 40), Enum.Material.Metal)
	base.CanCollide = true
	ghost(mk(model, "PadRim", Vector3.new(4.8, 0.12, 4.8), origin * CFrame.new(0, 0.06, 0), col, NEON))

	-- Neon speed chevrons on the pad surface
	for _, sz in { -0.9, 0.2, 1.3 } do
		for _, sx in { -1, 1 } do
			local chevCF = origin * CFrame.new(sx * 0.65, 0.36, sz) * CFrame.Angles(0, sx * math.rad(28), 0)
			ghost(mk(model, "Chevron", Vector3.new(1.4, 0.08, 0.26), chevCF, col, NEON))
		end
	end

	-- Sleek cyber kiosk pylon on the outer (-X) edge of the pad
	mk(model, "KioskPost", Vector3.new(0.85, H, 1.4), origin * CFrame.new(-1.85, H / 2, 0), Color3.fromRGB(26, 28, 38), Enum.Material.Metal)
	ghost(mk(model, "KioskNeon", Vector3.new(0.22, H - 0.8, 0.22), origin * CFrame.new(-1.38, H / 2, 0), col, NEON))
	local orb = ghost(mk(model, "KioskOrb", Vector3.new(1.1, 1.1, 1.1), origin * CFrame.new(-1.85, H + 0.7, 0), col, NEON, Enum.PartType.Ball))
	light(orb, col, 10, 0.8)

	local bb = billboard(orb, model, Vector2.new(6.8, 2.2), 2.1, 70)
	label(bb, string.format("⚡ +%d SPEED", def.SpeedBonus or 0), col, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.58))
	label(bb, string.format("+%d JUMP", def.JumpBonus or 0), Color3.new(1, 1, 1), UDim2.fromScale(0, 0.58), UDim2.fromScale(1, 0.42))

	return { Model = model, Pads = {} }
end

local BUILDERS: { [string]: (any, CFrame, Model, PlayerState?) -> Built } = {
	Slot = buildStudio,
	Income = function(def, origin, model)
		if def.Id == "server_room" then
			return buildServerRoom(def, origin, model)
		end
		return buildRingLight(def, origin, model)
	end,
	Lock = buildGate,
	Fence = buildFence,
	Expansion = buildExpansion,
	Speed = buildSpeedStation,
	Garage = buildGarage,
	Armory = buildArmory,
	Offline = buildCloud,
	Turret = buildTurret,
	Decor = function(def, origin, model)
		if def.Id == "billboard" then
			return buildBillboard(def, origin, model)
		end
		return buildGeneric(def, origin, model)
	end,
}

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

	-- checkerboard floor
	local tile = 10
	local nx, nz = math.floor(base.Size.X / tile), math.floor(base.Size.Z / tile)
	for ix = 0, nx - 1 do
		for iz = 0, nz - 1 do
			local x = -hx + tile / 2 + ix * tile
			local z = -hz + tile / 2 + iz * tile
			local c = ((ix + iz) % 2 == 0) and Color3.fromRGB(48, 48, 60) or Color3.fromRGB(62, 60, 78)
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
	flat("CrossPath", Vector3.new(60, 0.12, 3.6), 0, 0.18, -4, Color3.fromRGB(28, 28, 36), Enum.Material.Slate).CanQuery = false
	for _, sz in { -1, 1 } do
		ghost(flat("CrossGlow", Vector3.new(60, 0.16, 0.3), 0, 0.26, -4 + sz * 1.9, COL_PINK, NEON))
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
	local baseStage = flat("BaseStage", Vector3.new(nb * 6 + 2, 0.4, 6), 0, 0.4, 1, Color3.fromRGB(30, 30, 40), Enum.Material.Metal)
	baseStage.CanQuery = false
	ghost(flat("BaseStageGlow", Vector3.new(nb * 6 + 2.4, 0.3, 6.4), 0, 0.34, 1, COL_PINK, NEON))
	for i = 1, nb do
		local x = (i - (nb + 1) / 2) * 6
		local cf = L(x, 0.4, 1)
		local pad = mk(decor, "BaseSlot", Vector3.new(3.4, 0.25, 3.4), cf * CFrame.new(0, 0.125, 0), Color3.fromRGB(45, 45, 60))
		ghost(mk(pad, "Glow", Vector3.new(3.8, 0.1, 3.8), cf * CFrame.new(0, 0.05, 0), COL_CYAN, NEON))
		padTarget[pad] = cf * CFrame.new(0, 0.25, 0)
		table.insert(basePads, pad)
	end

	-- VIP stage (ExtraSlots pass slots), back-left corner
	local vipPads = {}
	local vx, vz = -hx + 16, -hz + 6.5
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

	-- corner lamp posts
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local x = c[1] * (hx - 3)
		local z = (c[2] > 0) and (ez - 3) or (-hz + 3)
		cylinderUp(decor, "LampPost", 0.6, 11, L(x, 0, z), Color3.fromRGB(30, 30, 35), Enum.Material.Metal)
		local bulb = ghost(mk(decor, "LampBulb", Vector3.new(1.6, 1.6, 1.6), L(x, 11.5, z), Color3.fromRGB(255, 240, 200), NEON, Enum.PartType.Ball))
		light(bulb, Color3.fromRGB(255, 230, 190), 20, 0.7)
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
			local lockText = "🔒 UNBOX PAD #" .. i .. "\nBuild " .. (i == 5 and "Studio #2" or "Studio Floor 2")
			local lLbl = label(lPanel, lockText, Color3.fromRGB(165, 172, 195), UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.84))
			lLbl.Name = "LockLabel"
			lLbl.TextTransparency = 0.2
		end

		table.insert(unboxPads, pad)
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
	if index <= (Config.Game.BaseUnboxPads or 4) then
		return true
	end
	if index == 5 then
		return owns(data, "studio2")
	end
	if index == 6 then
		return owns(data, "studio4")
	end
	return false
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
	for _, def in Config.BuildingList do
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

local function buildWalkway(state: PlayerState, animate: boolean)
	local hadWalkway = state.Walkway ~= nil and state.Walkway.Parent ~= nil
	if state.Walkway then
		state.Walkway:Destroy()
		state.Walkway = nil
	end
	local info = state.Info
	local frame = info.Frame
	local data = getData(state.Player)
	local hasLeft2 = owns(data, "studio_left2")
	local hasRight2 = owns(data, "studio_right2")
	local hasSky = owns(data, "studio_sky")

	local model = Instance.new("Model")
	model.Name = "Walkway"
	local floorY = 10

	local x0 = hasLeft2 and -74 or -40.5
	local x1 = hasRight2 and 74 or 28
	local bw = x1 - x0
	mk(model, "Balcony", Vector3.new(bw, 0.6, 4), frame * CFrame.new((x0 + x1) / 2, floorY - 0.3, -7), Color3.fromRGB(45, 45, 55), Enum.Material.DiamondPlate)

	-- Ramp up from ground at X = -38.2 (clear of speed_pad1..3 at X=-32 and wing_left button at X=-43.8)
	local rampX = -38.2
	local rampW = 3.6
	local rampGapMin, rampGapMax = rampX - rampW / 2 - 0.3, rampX + rampW / 2 + 0.3
	local liftGapMin, liftGapMax = if hasSky then -2.3 else 999, if hasSky then 2.3 else -999

	local function addRailSpan(rx0: number, rx1: number)
		if rx1 - rx0 < 0.8 then
			return
		end
		local rlen = rx1 - rx0
		local rcx = (rx0 + rx1) / 2
		mk(model, "Rail", Vector3.new(rlen, 0.3, 0.3), frame * CFrame.new(rcx, floorY + 3, -5.15), COL_CYAN, NEON)
		mk(model, "RailGlass", Vector3.new(rlen, 3, 0.15), frame * CFrame.new(rcx, floorY + 1.5, -5.15), Color3.fromRGB(180, 220, 255), Enum.Material.Glass).Transparency = 0.6
		local x = rx0
		while x <= rx1 do
			mk(model, "RailPost", Vector3.new(0.3, 3, 0.3), frame * CFrame.new(x, floorY + 1.5, -5.15), Color3.fromRGB(40, 40, 40), Enum.Material.Metal)
			x += 6
		end
	end

	-- Front glass railings with clean openings at the ramp and (when built) the Floor-3 Jump Lift Pad
	local railStart = hasLeft2 and -74 or -36.1
	local gaps = { { rampGapMin, rampGapMax } }
	if hasSky then
		table.insert(gaps, { liftGapMin, liftGapMax })
	end
	table.sort(gaps, function(a, b)
		return a[1] < b[1]
	end)
	local cursor = railStart
	for _, gap in gaps do
		if gap[1] > cursor then
			addRailSpan(cursor, math.min(gap[1], x1))
		end
		cursor = math.max(cursor, gap[2])
	end
	if cursor < x1 then
		addRailSpan(cursor, x1)
	end

	-- Wing end-cap railings
	if hasLeft2 then
		mk(model, "EndRailL", Vector3.new(0.3, 0.3, 4), frame * CFrame.new(-73.85, floorY + 3, -7), COL_CYAN, NEON)
		mk(model, "EndGlassL", Vector3.new(0.15, 3, 4), frame * CFrame.new(-73.85, floorY + 1.5, -7), Color3.fromRGB(180, 220, 255), Enum.Material.Glass).Transparency = 0.6
	end
	if hasRight2 then
		mk(model, "EndRailR", Vector3.new(0.3, 0.3, 4), frame * CFrame.new(73.85, floorY + 3, -7), COL_PINK, NEON)
		mk(model, "EndGlassR", Vector3.new(0.15, 3, 4), frame * CFrame.new(73.85, floorY + 1.5, -7), Color3.fromRGB(180, 220, 255), Enum.Material.Glass).Transparency = 0.6
	end

	-- Ground-to-Floor-2 ramp
	local bottom = Vector3.new(rampX, 0, 14)
	local top = Vector3.new(rampX, floorY, -5)
	local mid = (bottom + top) / 2
	local len = (top - bottom).Magnitude
	local rampCF = frame * CFrame.lookAt(mid, top) * CFrame.new(0, -0.3, 0)
	mk(model, "Ramp", Vector3.new(rampW, 0.6, len + 0.6), rampCF, Color3.fromRGB(45, 45, 55), Enum.Material.DiamondPlate)
	for _, sx in { -1, 1 } do
		ghost(mk(model, "RampGlow", Vector3.new(0.25, 0.2, len), rampCF * CFrame.new(sx * (rampW / 2 + 0.05), 0.35, 0), COL_PINK, NEON))
	end

	-- Support pillars (positioned along Z=-8.4 so ground buttons/pads stay unobstructed)
	local pillars = { -26, -9, 9, 26 }
	if hasLeft2 then
		table.insert(pillars, -56)
		table.insert(pillars, -73)
	end
	if hasRight2 then
		table.insert(pillars, 46)
		table.insert(pillars, 66)
		table.insert(pillars, 73)
	end
	for _, px in pillars do
		mk(model, "Support", Vector3.new(0.8, floorY - 0.6, 0.8), frame * CFrame.new(px, (floorY - 0.6) / 2, -8.4), Color3.fromRGB(40, 40, 45), Enum.Material.Metal)
	end

	-- Floor-3 Jump Lift Pad & Floor-3 Balcony (Y = 20) in front of studio_sky
	if hasSky then
		local skyY = 20
		-- Floor-2 lift alcove at (0, 10, -4.2)
		mk(model, "LiftAlcove", Vector3.new(4.8, 0.6, 3.6), frame * CFrame.new(0, floorY - 0.3, -4.2), Color3.fromRGB(35, 38, 52), Enum.Material.DiamondPlate)
		local upPad = cylinderUp(model, "Floor3LiftUp", 3.8, 0.28, frame * CFrame.new(0, floorY, -4.0), Color3.fromRGB(16, 40, 58), Enum.Material.Metal)
		ghost(cylinderUp(model, "Floor3LiftRing", 4.2, 0.14, frame * CFrame.new(0, floorY, -4.0), COL_CYAN, NEON))
		local upBeam = ghost(cylinderUp(model, "Floor3LiftBeam", 2.6, 9.4, frame * CFrame.new(0, floorY + 0.28, -4.0), COL_CYAN, NEON))
		upBeam.Transparency = 0.78
		light(upPad, COL_CYAN, 14, 0.9)
		local ubb = billboard(upPad, model, Vector2.new(7, 2.2), 3.4, 80)
		label(ubb, "⬆ FLOOR 3 LIFT", COL_CYAN, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

		-- Floor-3 balcony in front of studio_sky (X = -10..+10, Z = -9.5..-3.5)
		mk(model, "SkyBalcony", Vector3.new(20, 0.6, 6), frame * CFrame.new(0, skyY - 0.3, -6.5), Color3.fromRGB(38, 36, 48), Enum.Material.DiamondPlate)
		ghost(mk(model, "SkyBalconyTrimF", Vector3.new(20.4, 0.2, 0.24), frame * CFrame.new(0, skyY - 0.05, -3.45), COL_GOLD, NEON))
		for _, sx in { -1, 1 } do
			ghost(mk(model, "SkyBalconyTrimS", Vector3.new(0.24, 0.2, 6.2), frame * CFrame.new(sx * 10.1, skyY - 0.05, -6.5), COL_CYAN, NEON))
			mk(model, "SkySupport", Vector3.new(0.75, skyY - floorY - 0.6, 0.75), frame * CFrame.new(sx * 9.2, floorY + (skyY - floorY - 0.6) / 2, -5.6), Color3.fromRGB(38, 38, 48), Enum.Material.Metal)
			mk(model, "SkyRailS", Vector3.new(0.28, 0.28, 6), frame * CFrame.new(sx * 9.85, skyY + 3, -6.5), COL_GOLD, NEON)
			mk(model, "SkyGlassS", Vector3.new(0.15, 3, 6), frame * CFrame.new(sx * 9.85, skyY + 1.5, -6.5), Color3.fromRGB(180, 220, 255), Enum.Material.Glass).Transparency = 0.6
		end
		mk(model, "SkyRailF", Vector3.new(20, 0.28, 0.28), frame * CFrame.new(0, skyY + 3, -3.65), COL_GOLD, NEON)
		mk(model, "SkyGlassF", Vector3.new(20, 3, 0.15), frame * CFrame.new(0, skyY + 1.5, -3.65), Color3.fromRGB(180, 220, 255), Enum.Material.Glass).Transparency = 0.6

		-- Convenience Floor-3 -> Floor-2 return pad
		local downPad = cylinderUp(model, "Floor3LiftDown", 3.2, 0.24, frame * CFrame.new(7.2, skyY, -5.6), Color3.fromRGB(48, 24, 44), Enum.Material.Metal)
		ghost(cylinderUp(model, "Floor3LiftDownRing", 3.5, 0.12, frame * CFrame.new(7.2, skyY, -5.6), COL_PINK, NEON))
		local dbb = billboard(downPad, model, Vector2.new(6, 1.8), 2.8, 70)
		label(dbb, "⬇ FLOOR 2", COL_PINK, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

		local function wireLift(pad: BasePart, destLocal: Vector3, glowCol: Color3)
			pad.Touched:Connect(function(hit)
				local p = playerFromHit(hit)
				if not p then
					return
				end
				local root = aliveRoot(p)
				if not root then
					return
				end
				local now = os.clock()
				if (liftDebounce[p] or 0) > now then
					return
				end
				liftDebounce[p] = now + 0.85
				local targetPos = frame:PointToWorldSpace(destLocal)
				local look = frame:VectorToWorldSpace(Vector3.new(0, 0, -1))
				local char = p.Character
				if char then
					pcall(function()
						CollectionService:AddTag(pad, "SFX:JumpLaunch")
					end)
					burst(pad.CFrame, glowCol)
					root.AssemblyLinearVelocity = Vector3.zero
					char:PivotTo(CFrame.lookAt(targetPos, targetPos + look))
					burst(CFrame.new(targetPos), glowCol)
				end
			end)
		end
		wireLift(upPad, Vector3.new(0, skyY + 3.2, -6.2), COL_CYAN)
		wireLift(downPad, Vector3.new(7.2, floorY + 3.2, -7.0), COL_PINK)
	end

	model.Parent = info.Owned
	state.Walkway = model
	if animate and not hadWalkway then
		riseAnimate(model, floorY)
	end
end

local function buildBuilding(state: PlayerState, def: any, animate: boolean)
	local info = state.Info
	local existing = state.Buildings[def.Id]
	if existing then
		existing:Destroy()
	end
	local origin = info.Frame * CFrame.new(def.Offset)
	local model = Instance.new("Model")
	model.Name = "Building_" .. def.Id
	model:SetAttribute("BuildingId", def.Id)
	model:SetAttribute("Kind", def.Kind)
	model:SetAttribute("OwnerUserId", state.Player.UserId)
	local builder = BUILDERS[def.Kind] or buildGeneric
	local ok, built = pcall(builder, def, origin, model, state)
	if not ok then
		warn("[PlotService] building " .. def.Id .. " failed: " .. tostring(built))
		model:ClearAllChildren()
		built = buildGeneric(def, origin, model)
	end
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
	end
	if built.BillboardLabel then
		state.BillboardLabel = built.BillboardLabel
	end
	model.Parent = info.Owned
	state.Buildings[def.Id] = model
	if animate then
		local animOrigin = origin
		if def.Kind == "Expansion" then
			local sideSign = (def.Side == "Left") and -1 or 1
			animOrigin = info.Frame * CFrame.new(sideSign * (info.HalfX + def.Size.X / 2), 0, 0)
		end
		riseAnimate(model, def.Size.Y)
		burst(animOrigin * CFrame.new(0, 1, 0), def.Color)
	end
end

local function buttonLocal(info: PlotInfo, def: any): Vector3
	if def.Kind == "Lock" then
		return Vector3.new(28.5, 0, info.EntranceZ - 4.2)
	end
	if def.Kind == "Fence" then
		return Vector3.new(-35.5, 0, info.EntranceZ - 4.5)
	end
	if def.Kind == "Expansion" then
		local sideSign = (def.Side == "Left") and -1 or 1
		return Vector3.new(sideSign * 43.8, 0, 0)
	end
	if def.Offset.Y > 0 then
		return Vector3.new(def.Offset.X, 0, def.Offset.Z + def.Size.Z / 2 + 4)
	end
	return Vector3.new(def.Offset.X, 0, def.Offset.Z)
end

local tryBuy: (PlayerState, string) -> ()

local function createButton(state: PlayerState, def: any): BasePart
	local info = state.Info
	local pos = buttonLocal(info, def)
	local cf = info.Frame * CFrame.new(pos)
	local btn = mk(info.Owned, "BuyButton_" .. def.Id, Vector3.new(5, 0.5, 5), cf * CFrame.new(0, 0.35, 0), COL_BAD, NEON)
	btn.CanCollide = false
	btn:SetAttribute("BuildingId", def.Id)
	btn:SetAttribute("Price", def.Price)
	-- rim top at 0.40: above every floor/path/glow layer (max 0.30), below the button top (0.60)
	local rim = ghost(mk(btn, "Rim", Vector3.new(5.8, 0.4, 5.8), cf * CFrame.new(0, 0.2, 0), Color3.fromRGB(25, 25, 30), Enum.Material.Metal))
	rim.Name = "Rim"
	light(btn, Color3.new(1, 1, 1), 7, 0.4)
	local bb = billboard(btn, btn, Vector2.new(8, 3.2), 3.6, 70)
	bb.Name = "ButtonGui"
	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
	panel.BackgroundTransparency = 0.2
	panel.Parent = bb
	local uc = Instance.new("UICorner")
	uc.CornerRadius = UDim.new(0.2, 0)
	uc.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Thickness = 2
	stroke.Color = COL_BAD
	stroke.Parent = panel
	label(panel, def.Name, Color3.new(1, 1, 1), UDim2.fromScale(0.05, 0.06), UDim2.fromScale(0.9, 0.46)).Name = "NameLabel"
	local price = label(panel, "$" .. Config.FormatNumber(def.Price), COL_BAD, UDim2.fromScale(0.05, 0.52), UDim2.fromScale(0.9, 0.42))
	price.Name = "PriceLabel"
	btn.Touched:Connect(function(hit)
		local p = playerFromHit(hit)
		if p ~= state.Player or states[p] ~= state then
			return
		end
		if not aliveRoot(p) then
			return
		end
		tryBuy(state, def.Id)
	end)
	return btn
end

local function updateButtonColor(btn: BasePart, affordable: boolean)
	local col = affordable and COL_OK or COL_BAD
	if btn.Color ~= col then
		btn.Color = col
		local gui = btn:FindFirstChild("ButtonGui")
		local panel = gui and gui:FindFirstChildOfClass("Frame")
		if panel then
			local stroke = panel:FindFirstChild("Stroke") :: UIStroke?
			if stroke then
				stroke.Color = col
			end
			local price = panel:FindFirstChild("PriceLabel") :: TextLabel?
			if price then
				price.TextColor3 = col
			end
		end
	end
end

local function refreshButtons(state: PlayerState)
	local data = getData(state.Player)
	if not data then
		return
	end
	for _, def in Config.BuildingList do
		local want = (not owns(data, def.Id)) and requiresMet(data, def)
		local btn = state.Buttons[def.Id]
		if want and not (btn and btn.Parent) then
			state.Buttons[def.Id] = createButton(state, def)
		elseif not want and btn then
			btn:Destroy()
			state.Buttons[def.Id] = nil
		end
	end
	local cash = tonumber(data.Cash) or 0
	for id, btn in state.Buttons do
		local def = Config.Buildings[id]
		if def then
			updateButtonColor(btn, cash >= def.Price)
		end
	end
end

local function clearOwned(state: PlayerState)
	state.Info.Owned:ClearAllChildren()
	state.Buttons = {}
	state.Buildings = {}
	state.Walkway = nil
	state.TurretHead = nil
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
	local gate = bestGateId(data)
	local fence = bestFenceId(data)
	for _, def in Config.BuildingList do
		if owns(data, def.Id) and (def.Kind ~= "Lock" or def.Id == gate) and (def.Kind ~= "Fence" or def.Id == fence) then
			buildBuilding(state, def, false)
		end
	end
	if hasUpperStudio(data) then
		buildWalkway(state, false)
	end
	refreshButtons(state)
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
tryBuy = function(state: PlayerState, id: string)
	local player = state.Player
	local def = Config.Buildings[id]
	if not def or state.BuyBusy[id] then
		return
	end
	local data = getData(player)
	if not data or owns(data, id) or not requiresMet(data, def) then
		return
	end
	state.BuyBusy[id] = true
	local ok, spent = call("DataService", "SpendCash", player, def.Price)
	if not ok or spent ~= true then
		local now = os.clock()
		if now - state.LastNeedMsg > 2 then
			state.LastNeedMsg = now
			local need = def.Price - (tonumber(data.Cash) or 0)
			notify(player, string.format("You need $%s more for %s!", Config.FormatNumber(math.max(need, 0)), def.Name), COL_BAD, 3)
		end
		task.delay(1, function()
			state.BuyBusy[id] = nil
		end)
		return
	end
	if type(data.Buildings) ~= "table" then
		data.Buildings = {}
	end
	data.Buildings[id] = true

	local btn = state.Buttons[id]
	if btn then
		btn:Destroy()
		state.Buttons[id] = nil
	end
	if states[player] ~= state then
		return -- player left during purchase
	end

	if def.Kind == "Lock" then
		local best = bestGateId(data)
		for gid, model in state.Buildings do
			local gdef = Config.Buildings[gid]
			if gdef and gdef.Kind == "Lock" and gid ~= best then
				model:Destroy()
				state.Buildings[gid] = nil
			end
		end
		if best == id then
			buildBuilding(state, def, true)
		end
	elseif def.Kind == "Fence" then
		local best = bestFenceId(data)
		for fid, model in state.Buildings do
			local fdef = Config.Buildings[fid]
			if fdef and fdef.Kind == "Fence" and fid ~= best then
				model:Destroy()
				state.Buildings[fid] = nil
			end
		end
		if best == id then
			buildBuilding(state, def, true)
		end
	else
		buildBuilding(state, def, true)
		if def.Kind == "Expansion" then
			local activeFence = bestFenceId(data)
			if activeFence and Config.Buildings[activeFence] then
				buildBuilding(state, Config.Buildings[activeFence], false)
			end
		end
	end

	-- Rebuild lower studio seamlessly (no holo, support pillars to floor above) when upper studio is built
	local lowerId = UPPER_TO_LOWER[id]
	if lowerId and owns(data, lowerId) and Config.Buildings[lowerId] then
		buildBuilding(state, Config.Buildings[lowerId], false)
	end

	if def.Kind == "Slot" and def.Offset.Y > 0 then
		buildWalkway(state, true)
	end
	if def.Kind == "Speed" then
		applySpeedAndJump(player)
	end
	refreshButtons(state)
	state.BuyBusy[id] = nil

	local msg = "Built " .. def.Name .. "!"
	if def.Kind == "Slot" then
		msg ..= string.format(" +%d influencer slots", def.Slots or 0)
	elseif def.Kind == "Income" then
		msg ..= string.format(" +%d%% income", math.floor((def.IncomeBonus or 0) * 100 + 0.5))
	elseif def.Kind == "Lock" then
		msg ..= " Use the Lock button to lock your base."
	elseif def.Kind == "Fence" then
		msg ..= " Perimeter security walls online!"
	elseif def.Kind == "Expansion" then
		msg ..= " Base expanded!"
	elseif def.Kind == "Speed" then
		msg ..= string.format(" +%d Speed, +%d Jump!", def.SpeedBonus or 0, def.JumpBonus or 0)
	elseif def.Kind == "Garage" then
		msg ..= " You can now buy cars."
	elseif def.Kind == "Armory" then
		msg ..= " You can now buy weapons."
	elseif def.Kind == "Turret" then
		msg ..= " Thieves in your base will get zapped!"
	end
	notify(player, msg, COL_OK, 4)

	if def.Kind == "Slot" then
		refreshSlots(state)
		if id == "studio2" or id == "studio4" then
			PlotService.UnboxPadsChanged:Fire(player)
		end
		task.delay(RISE_TIME + 0.6, function()
			if states[player] == state then
				PlotService.SlotsChanged:Fire(player)
				push(player)
			end
		end)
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
		Buttons = {},
		Buildings = {},
		Walkway = nil,
		TurretHead = nil,
		BillboardLabel = nil,
		Slots = {},
		HasExtra = false,
		CharConn = nil,
		LastToggle = 0,
		LastCollect = 0,
		LastNeedMsg = 0,
		BuyBusy = {},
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
	notify(player, "Welcome! This is your studio. Buy buildings by stepping on the buttons.", COL_INFO, 6)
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
	setOwnerLabels(info, nil)
	barrierDebounce[player] = nil
	collectDebounce[player] = nil
	liftDebounce[player] = nil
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
	for _, def in Config.BuildingList do
		if def.Kind == "Slot" and owns(data, def.Id) then
			n += def.Slots or 0
		end
	end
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
	local minX = -info.HalfX
	local maxX = info.HalfX
	if info.Owner then
		local data = getData(info.Owner)
		if owns(data, "wing_left") then
			minX = -(info.HalfX + 36)
		end
		if owns(data, "wing_right") then
			maxX = info.HalfX + 36
		end
	end
	return lp.X >= minX and lp.X <= maxX and math.abs(lp.Z) <= info.HalfZ and lp.Y > -9 and lp.Y < 120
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
	local count = baseCount
	if owns(data, "studio2") then
		count += 1
	end
	if owns(data, "studio4") then
		count += 1
	end
	return math.min(count, maxPads)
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
	local data = getData(player)
	local bonus = 0
	for _, def in Config.BuildingList do
		if def.Kind == "Income" and owns(data, def.Id) then
			bonus += def.IncomeBonus or 0
		end
	end
	return bonus
end

function PlotService.GetOfflineBonus(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	local data = getData(player)
	local bonus = 0
	for _, def in Config.BuildingList do
		if def.Kind == "Offline" and owns(data, def.Id) then
			bonus += def.OfflineBonus or 0
		end
	end
	return bonus
end

function PlotService.GetLockDuration(...: any): number
	local player = norm(...)
	if not isPlayer(player) then
		return 0
	end
	local data = getData(player)
	local best = 0
	for _, def in Config.BuildingList do
		if def.Kind == "Lock" and owns(data, def.Id) then
			best = math.max(best, def.LockDuration or Config.Game.LockDuration)
		end
	end
	return best
end

function PlotService.HasBuildingKind(...: any): boolean
	local player, kind = norm(...)
	if not isPlayer(player) then
		return false
	end
	local data = getData(player)
	for _, def in Config.BuildingList do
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
	local data = getData(player)
	local walkBonus, jumpBonus = 0, 0
	for _, def in Config.BuildingList do
		if def.Kind == "Speed" and owns(data, def.Id) then
			walkBonus += def.SpeedBonus or 0
			jumpBonus += def.JumpBonus or 0
		end
	end
	return walkBonus, jumpBonus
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
		notify(player, "Buy a Gate + Lock first!", COL_BAD, 3)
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
	local plot = state.Info.Plot
	local now = os.clock()
	for _, p in Players:GetPlayers() do
		if p ~= owner then
			local root = aliveRoot(p)
			if root and (state.TurretCooldown[p] or 0) <= now then
				local inPlot = PlotService.GetPlotAt(root.Position)
				if inPlot == plot then
					local okC, carrying = call("StealService", "IsCarrying", p)
					if okC and carrying == true then
						state.TurretCooldown[p] = now + 2
						local from = head.Position + Vector3.new(0, 0.5, 0)
						head.CFrame = CFrame.lookAt(head.Position, Vector3.new(root.Position.X, head.Position.Y, root.Position.Z))
						laser(from, root.Position)
						call("CombatService", "Knock", p, owner)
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

	-- buttons & collector
	local data = getData(player)
	if data then
		local cash = tonumber(data.Cash) or 0
		for id, btn in state.Buttons do
			local def = Config.Buildings[id]
			if def and btn.Parent then
				updateButtonColor(btn, cash >= def.Price)
			end
		end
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
