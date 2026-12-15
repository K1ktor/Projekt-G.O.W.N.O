-- MapService (map / islands / lighting)
-- Builds the whole SKY-ISLAND world from code at Init. Everything floats above a sea of clouds:
--   * Creator Island (hub, centre): spawn plaza, 8 player plots, ring roads, avenues. Players only.
--   * Crate Market (lvl 1): the CRATE SHOP with display pedestals.
--   * PvP Arena (lvl 5): colosseum with two summoning pads for influencer battles.
--   * Neon Desert (lvl 10): stunt park, mesas, cacti, kickers.
--   * Frost Peaks (lvl 20): pines, ice lake, ski jump.
--   * Lava Rift (lvl 35): volcano, lava pools (hurt on foot).
--   * Cloud Kingdom (lvl 50): golden temple + VIRALO HQ tower.
-- Islands are linked by wide drivable bridges. Gated islands have a level gate at the bridge end.
-- All walkable island tops sit at world Y = 0 (roads at 0.3), so other services can keep assuming a
-- flat ground at Y ~ 0. Falling into the void rescues players back to the spawn plaza.
--
-- Level gating contract: player:GetAttribute("Level") (integer, set by the level system).
-- While a player has no "Level" attribute the gates are OPEN (so nothing breaks before the
-- level system exists). Client side: src/client/ZoneGates.client.luau makes the gate solid for
-- players below the level and shows a banner when you enter a new island.
--
-- Breakable props (trees, lamps, cacti, pines, snowmen, benches...): cars drive THROUGH them and
-- the prop flies away with fireworks, then respawns. Implemented with collision groups:
-- "MapBreakables" does not collide with "MapVehicles"; MapService puts every part under
-- workspace.Vehicles (and seated drivers/passengers) into "MapVehicles" at runtime.
--
-- Public API (works with both "." and ":" calls):
--   MapService.GetPlotModels() -> {Model}          -- Plot1..Plot8 in index order (all on Creator Island)
--   MapService.GetCrateSpawnPoints() -> {Vector3}  -- ground points (y = 0.3) on islands, never inside plots
--   MapService.GetRandomRoadPoint() -> Vector3     -- random road point on the ungated islands (hub + market)
--   MapService.GetPlazaCFrame() -> CFrame          -- safe standing CFrame above the hub SpawnLocation
--   MapService.GetPlotCFrame(index) -> CFrame?     -- Base CFrame of plot <index>
--   MapService.GetZones() -> {Zone}                -- {Id, Name, MinLevel, Center, Radius, Color}
--   MapService.GetZoneAt(position) -> Zone?        -- island under that XZ position (nil on bridges / void)
--   MapService.CanEnter(player, zoneId) -> boolean
--   MapService.GetArenaInfo() -> {Center: CFrame, Radius: number, PadA: CFrame, PadB: CFrame, Floor: BasePart}
--
-- Plot geometry (unchanged contract):
--   Plot i (1..8) center = (220*cos((i-1)*45deg), 0.5, 220*sin((i-1)*45deg)).
--   Base = 80x1x80, CFrame = CFrame.lookAt(center, center + outwardDir) -> local +Z points to the plaza.
--   Base top surface at world Y = 1.0.
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local MapService = {}

----------------------------------------------------------------------
-- Layout constants
----------------------------------------------------------------------
local PLOT_COUNT = 8
local PLOT_RADIUS = 220
local PLOT_SIZE = 80
local PLOT_HALF = PLOT_SIZE / 2
local BASE_Y = 0.5 -- Base center Y (Base spans 0..1)
local WALL_HEIGHT = 9

local HUB_RADIUS = 318
local PLAZA_RADIUS = 75
local INNER_A = 125 -- inner ring road apothem (octagon)
local OUTER_A = 276 -- outer ring road apothem (runs behind the plots, inside the island edge)
local RING_W = 24
local OUTER_W = 18
local AVENUE_W = 24
local DRIVE_W = 24
local AVENUE_START = 70
local ROAD_TOP = 0.3
local SIDEWALK_TOP = 0.2
local SIDEWALK_EXTRA = 6
local BRIDGE_W = 30

local VOID_RESCUE_Y = -110
local FALLEN_HEIGHT = -260

local TAN225 = math.tan(math.rad(22.5))
local COS225 = math.cos(math.rad(22.5))

local SPAWN_POS = Vector3.new(0, 1, 30)

----------------------------------------------------------------------
-- Palette
----------------------------------------------------------------------
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local GRASS = rgb(110, 200, 95)
local ROAD = rgb(52, 54, 66)
local SIDEWALK = rgb(205, 205, 215)
local DASH = rgb(255, 215, 60)
local WHITE = rgb(245, 245, 250)
local GLASS = rgb(130, 210, 255)
local TRUNK = rgb(120, 80, 50)
local LAMP_POLE = rgb(60, 62, 75)
local LAMP_HEAD = rgb(255, 240, 190)
local RAMP = rgb(255, 150, 40)
local RAMP2 = rgb(255, 80, 140)
local BARREL = rgb(220, 40, 30)
local ROCK = rgb(105, 92, 88)
local ROCK_DARK = rgb(70, 62, 62)
local GOLD = rgb(255, 205, 60)

local PLOT_COLORS = {
	rgb(255, 105, 140),
	rgb(255, 165, 60),
	rgb(255, 220, 70),
	rgb(90, 210, 110),
	rgb(70, 200, 230),
	rgb(90, 130, 255),
	rgb(170, 100, 255),
	rgb(240, 100, 220),
}

local BUILDING_COLORS = {
	rgb(255, 170, 190),
	rgb(255, 205, 140),
	rgb(170, 235, 180),
	rgb(160, 220, 255),
	rgb(190, 180, 255),
	rgb(240, 180, 255),
}

local TREE_COLORS = { rgb(70, 170, 70), rgb(90, 190, 80), rgb(60, 150, 90), rgb(120, 200, 70) }

local TRENDING = {
	"#1 TRENDING: CRATE SEASON",
	"GO VIRAL TODAY!",
	"1M SUBS CLUB",
	"LIKE & SUBSCRIBE",
	"STREAMFEST 2026",
	"NEW: VIRAL CRATE",
	"SMASH THAT BELL",
	"LIVE NOW",
	"#AURA +1000",
	"RING LIGHTS 50% OFF",
	"CLOUT COFFEE",
	"TRENDING UP 420%",
	"STAY HYDRATED, CHAT",
	"VIEWS = MONEY",
	"STEAL THE SPOTLIGHT",
	"COLLAB HOUSE FOR RENT",
	"WHO STOLE MY STREAMER?",
	"DROP A FOLLOW",
}

----------------------------------------------------------------------
-- Islands (zones). `From` = island the bridge comes from. Angle/Dist are relative to the world
-- centre unless `FromOffset` is used (chained islands are placed relative to their parent).
----------------------------------------------------------------------
export type Zone = {
	Id: string,
	Name: string,
	MinLevel: number,
	Center: Vector3,
	Radius: number,
	Color: Color3,
	Biome: string,
	From: string?,
	InDir: Vector3, -- unit XZ vector from the centre towards the arrival bridge (+Z of the island frame)
	Frame: CFrame, -- centre at Y=0, local +Z faces the arrival bridge
	GateBack: CFrame?, -- where under-levelled players are pushed back to (on the bridge, facing away)
}

local ISLAND_DEFS = {
	{ Id = "hub", Name = "Creator Island", MinLevel = 0, Angle = 0, Dist = 0, Radius = HUB_RADIUS, Color = rgb(120, 220, 120), Biome = "hub" },
	{ Id = "shop", Name = "Crate Market", MinLevel = 1, Angle = 292.5, Dist = 640, Radius = 150, Color = rgb(190, 120, 255), Biome = "shop", From = "hub" },
	{ Id = "arena", Name = "PvP Arena", MinLevel = 5, Angle = 22.5, Dist = 690, Radius = 175, Color = rgb(255, 70, 90), Biome = "arena", From = "hub" },
	{ Id = "desert", Name = "Neon Desert", MinLevel = 10, Angle = 112.5, Dist = 740, Radius = 225, Color = rgb(255, 170, 60), Biome = "desert", From = "hub" },
	{ Id = "frost", Name = "Frost Peaks", MinLevel = 20, Angle = 202.5, Dist = 720, Radius = 205, Color = rgb(130, 220, 255), Biome = "frost", From = "hub" },
	{ Id = "lava", Name = "Lava Rift", MinLevel = 35, Angle = 145, Dist = 1120, Radius = 200, Color = rgb(255, 80, 20), Biome = "lava", From = "desert" },
	{ Id = "cloud", Name = "Cloud Kingdom", MinLevel = 50, Angle = 236, Dist = 1080, Radius = 195, Color = rgb(255, 225, 120), Biome = "cloud", From = "frost" },
}

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------
local folders: { [string]: Instance } = {}
local plotsFolder: Folder? = nil
local plotModels: { Model } = {}
local plotCFrames: { CFrame } = {}
local crateSpawnPoints: { Vector3 } = {}
local roadSegments: { any } = {} -- {A, B, W, Kind, Dashes}
local randomRoadSegs: { any } = {}
local randomRoadTotal = 0
local extraRandomPoints: { Vector3 } = {}
local rampSpots: { Vector3 } = {}
local barrelSpots: { Vector3 } = {}
local dashSkip: { any } = {}
local blockers: { { P: Vector3, R: number } } = {} -- XZ circles where nothing random may spawn
local zones: { Zone } = {}
local zoneById: { [string]: Zone } = {}
local lavaPools: { { P: Vector3, R: number } } = {}
local arenaInfo: any = nil
local plazaCFrame = CFrame.new(0, 5, 30)
local built = false
local partCount = 0
local rng = Random.new(20261215)
local trendIndex = 0

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function polar(r: number, deg: number, y: number?): Vector3
	local a = math.rad(deg)
	return Vector3.new(r * math.cos(a), y or 0, r * math.sin(a))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function newPart(className: string, parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	local p = Instance.new(className) :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if opts and opts.Shape then
		p.Shape = opts.Shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	if opts then
		for k, v in opts do
			if k ~= "Shape" then
				p[k] = v
			end
		end
	end
	if p.Material == Enum.Material.Neon then
		p.CastShadow = false
	end
	p.Parent = parent
	partCount += 1
	return p
end

local function P(parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	return newPart("Part", parent, size, cf, color, opts)
end

local function Wedge(parent: Instance, size: Vector3, cf: CFrame, color: Color3, opts: { [string]: any }?): BasePart
	return newPart("WedgePart", parent, size, cf, color, opts)
end

-- upright cylinder; pos = center
local function Cyl(parent: Instance, pos: Vector3, height: number, diameter: number, color: Color3, opts: { [string]: any }?): BasePart
	local o = opts or {}
	o.Shape = Enum.PartType.Cylinder
	return P(parent, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), color, o)
end

local function Ball(parent: Instance, pos: Vector3, d: number, color: Color3, opts: { [string]: any }?): BasePart
	local o = opts or {}
	o.Shape = Enum.PartType.Ball
	return P(parent, Vector3.new(d, d, d), CFrame.new(pos), color, o)
end

local function decorOpts(extra: { [string]: any }?): { [string]: any }
	local o = { CanCollide = false, CanQuery = false, CanTouch = false }
	if extra then
		for k, v in extra do
			o[k] = v
		end
	end
	return o
end

local function surfaceText(part: Instance, face: Enum.NormalId, text: string, textColor: Color3, bg: Color3?, ppsOverride: number?): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = ppsOverride or 20
	sg.LightInfluence = 0
	sg.MaxDistance = 700
	sg.Parent = part
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	tl.BackgroundTransparency = if bg then 0 else 1
	tl.BorderSizePixel = 0
	tl.Text = text
	tl.TextScaled = true
	tl.Font = Enum.Font.FredokaOne
	tl.TextColor3 = textColor
	tl.TextStrokeTransparency = 0.6
	tl.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = tl
	return tl
end

local function bigBillboardText(adornee: BasePart, text: string, color: Color3, stroke: Color3, sizeStuds: Vector2, offsetY: number, maxDist: number)
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromScale(sizeStuds.X, sizeStuds.Y)
	g.StudsOffset = Vector3.new(0, offsetY, 0)
	g.LightInfluence = 0
	g.MaxDistance = maxDist
	g.Parent = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = color
	t.Parent = g
	local st = Instance.new("UIStroke")
	st.Thickness = 3
	st.Color = stroke
	st.Parent = t
	return t
end

local function nextTrending(): string
	trendIndex = trendIndex % #TRENDING + 1
	return TRENDING[trendIndex]
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function isInsidePlot(p: Vector3, margin: number): boolean
	for _, cf in plotCFrames do
		local l = cf:PointToObjectSpace(Vector3.new(p.X, cf.Position.Y, p.Z))
		if math.abs(l.X) < PLOT_HALF + margin and math.abs(l.Z) < PLOT_HALF + margin then
			return true
		end
	end
	return false
end

local function nearAny(p: Vector3, list: { Vector3 }, r: number): boolean
	local fp = flat(p)
	for _, q in list do
		if (flat(q) - fp).Magnitude < r then
			return true
		end
	end
	return false
end

local function block(p: Vector3, r: number)
	table.insert(blockers, { P = flat(p), R = r })
end

local function isBlocked(p: Vector3, margin: number): boolean
	local fp = flat(p)
	for _, b in blockers do
		if (b.P - fp).Magnitude < b.R + margin then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Breakable props (cars send them flying)
----------------------------------------------------------------------
local GROUP_BREAK = "MapBreakables"
local GROUP_VEH = "MapVehicles"

type Breakable = {
	Model: Model,
	Template: Model,
	Center: Vector3,
	Radius: number,
	Broken: boolean,
	Parent: Instance,
}
local breakables: { Breakable } = {}

local function setupCollisionGroups()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(GROUP_BREAK)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(GROUP_VEH)
	end)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable(GROUP_BREAK, GROUP_VEH, false)
	end)
end

-- Turns a freshly built prop model into a breakable: same group, welded together, remembered.
local function registerBreakable(model: Model, parent: Instance, template: Model?)
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = GROUP_BREAK
			d.Anchored = true
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return
	end
	model.PrimaryPart = model.PrimaryPart or parts[1]
	for i = 2, #parts do
		if not parts[i]:FindFirstChild("BreakWeld") then
			local w = Instance.new("WeldConstraint")
			w.Name = "BreakWeld"
			w.Part0 = parts[1]
			w.Part1 = parts[i]
			w.Parent = parts[i]
		end
	end
	local cf, size = model:GetBoundingBox()
	local tpl = template or model:Clone()
	model:SetAttribute("Breakable", true)
	model.Parent = parent
	table.insert(breakables, {
		Model = model,
		Template = tpl,
		Center = cf.Position,
		Radius = math.max(size.X, size.Z) / 2,
		Broken = false,
		Parent = parent,
	})
end

local function newProp(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	return m
end

local FIREWORK_COLORS = {
	rgb(255, 60, 120),
	rgb(255, 210, 40),
	rgb(60, 220, 255),
	rgb(130, 255, 90),
	rgb(200, 90, 255),
}

local function fireworks(pos: Vector3, power: number)
	local holder = Instance.new("Part")
	holder.Name = "PropFX"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.CFrame = CFrame.new(pos)
	holder.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = holder
	local c1 = FIREWORK_COLORS[rng:NextInteger(1, #FIREWORK_COLORS)]
	local c2 = FIREWORK_COLORS[rng:NextInteger(1, #FIREWORK_COLORS)]
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.Speed = NumberRange.new(25, 55)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(0.6, 1.3)
	pe.Drag = 2
	pe.Acceleration = Vector3.new(0, -20, 0)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	pe.Color = ColorSequence.new(c1, c2)
	pe.Parent = att
	local smoke = Instance.new("ParticleEmitter")
	smoke.Rate = 0
	smoke.Speed = NumberRange.new(4, 10)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Lifetime = NumberRange.new(0.8, 1.4)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(rgb(240, 240, 240))
	smoke.Parent = att
	local boom = Instance.new("Sound")
	boom.SoundId = "rbxasset://sounds/collide.wav"
	boom.Volume = 0.8
	boom.PlaybackSpeed = rng:NextNumber(0.8, 1.1)
	boom.RollOffMaxDistance = 250
	boom.Parent = holder
	task.defer(function()
		pe:Emit(math.floor(50 * power))
		smoke:Emit(10)
		boom:Play()
	end)
	-- a couple of firework rockets that pop in the air
	for _ = 1, 2 do
		local rocket = Instance.new("Part")
		rocket.Name = "PropRocket"
		rocket.Shape = Enum.PartType.Ball
		rocket.Size = Vector3.new(0.8, 0.8, 0.8)
		rocket.Material = Enum.Material.Neon
		rocket.Color = FIREWORK_COLORS[rng:NextInteger(1, #FIREWORK_COLORS)]
		rocket.CanCollide = false
		rocket.CanQuery = false
		rocket.CanTouch = false
		rocket.CastShadow = false
		rocket.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0))
		rocket.Parent = Workspace
		rocket.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-25, 25), rng:NextNumber(70, 100), rng:NextNumber(-25, 25))
		local ra = Instance.new("Attachment")
		ra.Parent = rocket
		local trail = pe:Clone()
		trail.Rate = 40
		trail.Speed = NumberRange.new(1, 3)
		trail.Lifetime = NumberRange.new(0.3, 0.5)
		trail.Color = ColorSequence.new(rocket.Color)
		trail.Parent = ra
		local pop = pe:Clone()
		pop.Speed = NumberRange.new(30, 45)
		pop.Color = ColorSequence.new(rocket.Color, WHITE)
		pop.Acceleration = Vector3.new(0, -8, 0)
		pop.Parent = ra
		task.delay(0.9, function()
			if rocket.Parent then
				trail.Enabled = false
				rocket.Anchored = true
				rocket.Transparency = 1
				pop:Emit(60)
			end
		end)
		Debris:AddItem(rocket, 3)
	end
	Debris:AddItem(holder, 3)
end

local function knockProp(b: Breakable, carVel: Vector3, carPos: Vector3)
	if b.Broken or not b.Model.Parent then
		return
	end
	b.Broken = true
	local model = b.Model
	local speed = flat(carVel).Magnitude
	local away = flat(b.Center - carPos)
	away = if away.Magnitude > 0.01 then away.Unit else Vector3.new(0, 0, 1)
	local push = flat(carVel) * 1.25 + away * 25 + Vector3.new(0, 45 + speed * 0.7, 0)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanQuery = false -- debris keeps colliding with players/ground but never with cars (collision groups)
			d.Anchored = false
		end
	end
	local root = model.PrimaryPart
	if root then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
		root.AssemblyLinearVelocity = push
		root.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-14, 14), rng:NextNumber(-14, 14))
		local sp = Instance.new("Sparkles")
		sp.SparkleColor = FIREWORK_COLORS[rng:NextInteger(1, #FIREWORK_COLORS)]
		sp.Parent = root
	end
	fireworks(b.Center + Vector3.new(0, 3, 0), math.clamp(speed / 40, 0.6, 1.6))
	-- respawn: fade out the flying debris, then rebuild from the template at home
	task.delay(10, function()
		if model.Parent then
			model:Destroy()
		end
		local fresh = b.Template:Clone()
		for _, d in fresh:GetDescendants() do
			if d:IsA("BasePart") then
				d.Transparency = math.max(d.Transparency, 0)
			end
		end
		fresh.Parent = b.Parent
		b.Model = fresh
		b.Broken = false
	end)
end

local vehiclesWatched: Folder? = nil
local function tagVehicleParts(inst: Instance)
	if inst:IsA("BasePart") then
		inst.CollisionGroup = GROUP_VEH
	end
end

local function watchVehicles()
	local vf = Workspace:FindFirstChild("Vehicles")
	if not vf or vf == vehiclesWatched then
		return
	end
	vehiclesWatched = vf :: Folder
	for _, d in vf:GetDescendants() do
		tagVehicleParts(d)
	end
	vf.DescendantAdded:Connect(tagVehicleParts)
end

local function vehicleOf(seat: Instance?): Model?
	local vf = Workspace:FindFirstChild("Vehicles")
	if not seat or not vf or not seat:IsDescendantOf(vf) then
		return nil
	end
	local m = seat
	while m and m.Parent ~= vf do
		m = m.Parent
	end
	return if m and m:IsA("Model") then m else nil
end

-- seated characters ride "inside" the vehicle group so props don't snag on the driver's legs
local function hookCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	hum.Seated:Connect(function(active: boolean, seat: Instance?)
		local inCar = active and vehicleOf(seat) ~= nil
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") then
				d.CollisionGroup = if inCar then GROUP_VEH else "Default"
			end
		end
	end)
end

local breakAcc = 0
local function breakStep(dt: number)
	breakAcc += dt
	if breakAcc < 0.05 then
		return
	end
	breakAcc = 0
	local vf = Workspace:FindFirstChild("Vehicles")
	if not vf then
		return
	end
	if vf ~= vehiclesWatched then
		watchVehicles()
	end
	for _, veh in vf:GetChildren() do
		if not veh:IsA("Model") then
			continue
		end
		local root = veh.PrimaryPart or veh:FindFirstChildWhichIsA("VehicleSeat", true)
		if not root then
			continue
		end
		local vel = root.AssemblyLinearVelocity
		if flat(vel).Magnitude < 10 then
			continue
		end
		local pos = root.Position
		local reach = 7 + flat(vel).Magnitude * 0.06
		for _, b in breakables do
			if not b.Broken then
				local d = flat(b.Center - pos).Magnitude
				if d < b.Radius + reach and math.abs(b.Center.Y - pos.Y) < 30 then
					knockProp(b, vel, pos)
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Roads
----------------------------------------------------------------------
-- horizontal strip from a to b (XZ), top at topY
local function strip(parent: Instance, a: Vector3, b: Vector3, width: number, thick: number, topY: number, color: Color3, opts: { [string]: any }?): BasePart
	local y = topY - thick / 2
	local fa = Vector3.new(a.X, y, a.Z)
	local fb = Vector3.new(b.X, y, b.Z)
	local len = (fb - fa).Magnitude
	return P(parent, Vector3.new(width, thick, len), CFrame.lookAt((fa + fb) / 2, fb), color, opts)
end

local function road(a: Vector3, b: Vector3, width: number, kind: string, dashes: boolean, withSidewalk: boolean?)
	if withSidewalk ~= false then
		strip(folders.Sidewalks, a, b, width + SIDEWALK_EXTRA * 2, 0.4, SIDEWALK_TOP, SIDEWALK, { Name = "Sidewalk" })
	end
	strip(folders.Roads, a, b, width, 0.5, ROAD_TOP, ROAD, { Name = "Road" })
	table.insert(roadSegments, { A = flat(a), B = flat(b), W = width, Kind = kind, Dashes = dashes })
end

local function isDashSkipped(p: Vector3): boolean
	if flat(p).Magnitude < PLAZA_RADIUS + 6 then
		return true
	end
	for _, s in dashSkip do
		if (flat(s.P) - flat(p)).Magnitude < s.R then
			return true
		end
	end
	return false
end

local function buildDashes()
	for _, seg in roadSegments do
		if seg.Dashes then
			local dir = seg.B - seg.A
			local len = dir.Magnitude
			local u = dir.Unit
			local d = 8
			while d < len - 4 do
				local p = seg.A + u * d
				if not isDashSkipped(p) then
					strip(folders.Markings, p - u * 3, p + u * 3, 0.8, 0.1, ROAD_TOP + 0.06, DASH, decorOpts({ Name = "LaneDash" }))
				end
				d += 16
			end
		end
	end
end

local function crosswalk(center: Vector3, dir: Vector3, width: number)
	local u = flat(dir).Unit
	local perp = Vector3.new(-u.Z, 0, u.X)
	local n = math.floor(width / 4.5)
	for i = 0, n - 1 do
		local off = (i - (n - 1) / 2) * 4.5
		local c = center + perp * off
		strip(folders.Markings, c - u * 3.5, c + u * 3.5, 2.2, 0.1, ROAD_TOP + 0.09, WHITE, decorOpts({ Name = "Crosswalk" }))
	end
end

local function ringRoad(apothem: number, width: number, withDriveSkip: boolean, kind: string)
	for k = 0, 7 do
		local th = k * 45
		local c = polar(apothem, th)
		local a = math.rad(th)
		local t = Vector3.new(-math.sin(a), 0, math.cos(a))
		local hl = apothem * TAN225 + width / 2 + 1
		road(c - t * hl, c + t * hl, width, kind, true)
		table.insert(dashSkip, { P = polar(apothem / COS225, th + 22.5), R = width })
		if withDriveSkip then
			table.insert(dashSkip, { P = c, R = DRIVE_W / 2 + 4 })
		end
	end
end

-- simple round loop road (for biome islands): n straight segments around `center`
local function loopRoad(center: Vector3, radius: number, width: number, n: number, color: Color3, kind: string)
	for k = 0, n - 1 do
		local a = center + polar(radius, k * 360 / n)
		local b = center + polar(radius, (k + 1) * 360 / n)
		local d = (b - a).Unit
		strip(folders.Roads, a - d * (width / 2), b + d * (width / 2), width, 0.5, ROAD_TOP, color, { Name = "Road" })
		table.insert(roadSegments, { A = flat(a), B = flat(b), W = width, Kind = kind, Dashes = false })
	end
end

----------------------------------------------------------------------
-- Props (breakable ones go to folders.Breakables)
----------------------------------------------------------------------
local function tree(pos: Vector3, scale: number?)
	local s = scale or rng:NextNumber(0.9, 1.3)
	local m = newProp("Tree")
	local trunk = Cyl(m, pos + Vector3.new(0, 3 * s, 0), 6 * s, 1.6 * s, TRUNK, { Name = "TreeTrunk", Material = Enum.Material.Wood })
	m.PrimaryPart = trunk
	Ball(m, pos + Vector3.new(0, 9.5 * s, 0), 9 * s, TREE_COLORS[rng:NextInteger(1, #TREE_COLORS)], { Name = "TreeTop", Material = Enum.Material.Grass })
	registerBreakable(m, folders.Breakables)
	block(pos, 5 * s)
end

local function pine(pos: Vector3, scale: number?)
	local s = scale or rng:NextNumber(0.9, 1.4)
	local m = newProp("Pine")
	local trunk = Cyl(m, pos + Vector3.new(0, 2.5 * s, 0), 5 * s, 1.4 * s, rgb(95, 65, 45), { Name = "Trunk", Material = Enum.Material.Wood })
	m.PrimaryPart = trunk
	local green = rgb(40, 110, 80)
	for i, layer in { { 10, 4 }, { 7.5, 7.5 }, { 5, 10.5 }, { 2.6, 13 } } do
		Cyl(m, pos + Vector3.new(0, layer[2] * s, 0), 2.6 * s, layer[1] * s, green:Lerp(WHITE, 0.08 * i), { Name = "Needles", Material = Enum.Material.Grass })
		Cyl(m, pos + Vector3.new(0, (layer[2] + 1.35) * s, 0), 0.25 * s, layer[1] * s * 0.85, WHITE, { Name = "Snow", Material = Enum.Material.Snow, CanCollide = false })
	end
	registerBreakable(m, folders.Breakables)
	block(pos, 5 * s)
end

local function cactus(pos: Vector3, scale: number?)
	local s = scale or rng:NextNumber(0.9, 1.4)
	local m = newProp("Cactus")
	local green = rgb(70, 160, 80)
	local body = Cyl(m, pos + Vector3.new(0, 5 * s, 0), 10 * s, 2.2 * s, green, { Name = "Body", Material = Enum.Material.Grass })
	m.PrimaryPart = body
	Ball(m, pos + Vector3.new(0, 10 * s, 0), 2.2 * s, green, { Name = "Top", Material = Enum.Material.Grass })
	for _, sx in { -1, 1 } do
		local h = (if sx > 0 then 4.5 else 6) * s
		P(m, Vector3.new(2.6 * s, 1.4 * s, 1.4 * s), CFrame.new(pos + Vector3.new(sx * 1.8 * s, h, 0)), green, { Name = "ArmBase", Material = Enum.Material.Grass })
		Cyl(m, pos + Vector3.new(sx * 2.8 * s, h + 1.8 * s, 0), 3.6 * s, 1.4 * s, green, { Name = "Arm", Material = Enum.Material.Grass })
	end
	Ball(m, pos + Vector3.new(0, 10.8 * s, 0), 0.9 * s, rgb(255, 90, 160), { Name = "Flower", Material = Enum.Material.Neon, CanCollide = false })
	registerBreakable(m, folders.Breakables)
	block(pos, 4 * s)
end

local function snowman(pos: Vector3)
	local m = newProp("Snowman")
	local b = Ball(m, pos + Vector3.new(0, 2.4, 0), 5, WHITE, { Name = "Bottom", Material = Enum.Material.Snow })
	m.PrimaryPart = b
	Ball(m, pos + Vector3.new(0, 5.8, 0), 3.6, WHITE, { Name = "Middle", Material = Enum.Material.Snow })
	Ball(m, pos + Vector3.new(0, 8.4, 0), 2.6, WHITE, { Name = "Head", Material = Enum.Material.Snow })
	P(m, Vector3.new(0.4, 0.4, 1.4), CFrame.new(pos + Vector3.new(0, 8.4, 1.6)), rgb(255, 140, 30), { Name = "Nose" })
	Cyl(m, pos + Vector3.new(0, 10, 0), 1.4, 2, rgb(30, 30, 35), { Name = "Hat" })
	registerBreakable(m, folders.Breakables)
	block(pos, 4)
end

-- arm points along `toward` (flat direction)
local function lamp(pos: Vector3, toward: Vector3, withLight: boolean?, headColor: Color3?)
	local u = flat(toward).Unit
	local h = 14
	local m = newProp("Lamp")
	local pole = Cyl(m, pos + Vector3.new(0, h / 2, 0), h, 0.8, LAMP_POLE, { Name = "LampPole", Material = Enum.Material.Metal })
	m.PrimaryPart = pole
	local armCenter = pos + Vector3.new(0, h - 0.3, 0) + u * 2
	P(m, Vector3.new(0.5, 0.5, 4.5), CFrame.lookAt(armCenter, armCenter + u), LAMP_POLE, { Name = "LampArm", CanCollide = false })
	local headPos = pos + Vector3.new(0, h - 0.8, 0) + u * 4
	local head = P(m, Vector3.new(1.8, 0.6, 2.4), CFrame.lookAt(headPos, headPos + u), headColor or LAMP_HEAD, { Name = "LampHead", Material = Enum.Material.Neon, CanCollide = false })
	if withLight then
		local l = Instance.new("PointLight")
		l.Range = 18
		l.Brightness = 0.6
		l.Color = headColor or LAMP_HEAD
		l.Parent = head
	end
	registerBreakable(m, folders.Breakables)
	block(pos, 2)
end

local function bench(pos: Vector3, faceTo: Vector3)
	local cf = CFrame.lookAt(Vector3.new(pos.X, pos.Y, pos.Z), Vector3.new(faceTo.X, pos.Y, faceTo.Z))
	local m = newProp("Bench")
	local seat = P(m, Vector3.new(7, 0.6, 2.4), cf * CFrame.new(0, 1.6, 0), rgb(170, 110, 70), { Name = "BenchSeat", Material = Enum.Material.WoodPlanks })
	m.PrimaryPart = seat
	P(m, Vector3.new(7, 2, 0.5), cf * CFrame.new(0, 2.6, 1.2), rgb(170, 110, 70), { Name = "BenchBack", Material = Enum.Material.WoodPlanks, CanCollide = false })
	for _, sx in { -1, 1 } do
		P(m, Vector3.new(0.5, 1.3, 2), cf * CFrame.new(sx * 3, 0.65, 0), LAMP_POLE, { Name = "BenchLeg", Material = Enum.Material.Metal })
	end
	registerBreakable(m, folders.Breakables)
	block(pos, 4)
end

local function crateStack(pos: Vector3)
	local m = newProp("CrateStack")
	local c = rgb(170, 120, 70)
	local b = P(m, Vector3.new(3, 3, 3), CFrame.new(pos + Vector3.new(0, 1.5, 0)), c, { Name = "Box", Material = Enum.Material.WoodPlanks })
	m.PrimaryPart = b
	P(m, Vector3.new(3, 3, 3), CFrame.new(pos + Vector3.new(3.1, 1.5, 0.4)) * CFrame.Angles(0, 0.3, 0), c, { Name = "Box", Material = Enum.Material.WoodPlanks })
	P(m, Vector3.new(2.6, 2.6, 2.6), CFrame.new(pos + Vector3.new(1.4, 4.3, 0.2)) * CFrame.Angles(0, -0.4, 0), c:Lerp(WHITE, 0.15), { Name = "Box", Material = Enum.Material.WoodPlanks })
	registerBreakable(m, folders.Breakables)
	block(pos, 4)
end

-- standalone billboard facing `faceTo`
local function billboard(pos: Vector3, faceTo: Vector3, w: number, h: number, poleH: number, color: Color3)
	local cf = CFrame.lookAt(Vector3.new(pos.X, pos.Y, pos.Z), Vector3.new(faceTo.X, pos.Y, faceTo.Z))
	for _, x in { -w / 2 + 2, w / 2 - 2 } do
		P(folders.Props, Vector3.new(1, poleH, 1), cf * CFrame.new(x, poleH / 2, 0), LAMP_POLE, { Name = "BillboardPole" })
	end
	local board = P(folders.Props, Vector3.new(w, h, 1), cf * CFrame.new(0, poleH + h / 2, 0), color, { Name = "Billboard" })
	surfaceText(board, Enum.NormalId.Front, nextTrending(), WHITE, color:Lerp(Color3.new(0, 0, 0), 0.25))
	surfaceText(board, Enum.NormalId.Back, nextTrending(), WHITE, color:Lerp(Color3.new(0, 0, 0), 0.4))
	block(pos, w / 2)
end

local function barrel(groundPos: Vector3)
	if isInsidePlot(groundPos, 2) then
		return
	end
	local b = Cyl(folders.Barrels, groundPos + Vector3.new(0, 2, 0), 4, 3, BARREL, { Name = "ExplosiveBarrel" })
	b:SetAttribute("HomeCFrame", b.CFrame)
	table.insert(barrelSpots, groundPos)
	block(groundPos, 3)
end

-- plain wedge ramp; groundPos at the road surface, travelDir = direction you drive to go UP
local function ramp(groundPos: Vector3, travelDir: Vector3, width: number, height: number, length: number, color: Color3, name: string?): BasePart
	local d = flat(travelDir).Unit
	local center = Vector3.new(groundPos.X, groundPos.Y + height / 2, groundPos.Z)
	-- WedgePart: high edge is at local +Z, so +Z must equal travel direction
	local w = Wedge(folders.Ramps, Vector3.new(width, height, length), CFrame.lookAt(center, center - d), color, { Name = name or "Ramp" })
	table.insert(rampSpots, groundPos)
	block(groundPos, length / 2 + 2)
	return w
end

-- Curved kicker that actually launches cars: the deck gets steeper towards the lip
-- (5 deg -> 34 deg), so the car leaves the lip pointing up instead of just rolling over a wedge.
-- groundPos = centre of the kicker footprint at road level, travelDir = driving direction.
local function kicker(groundPos: Vector3, travelDir: Vector3, width: number, length: number, color: Color3, name: string?)
	local d = flat(travelDir).Unit
	local angles = { 5, 12, 20, 27, 34 }
	local seg = length / #angles
	local start = groundPos - d * (length / 2)
	local p = Vector3.new(start.X, groundPos.Y - 0.02, start.Z)
	local model = Instance.new("Model")
	model.Name = name or "Kicker"
	local thick = 1.2
	for i, deg in angles do
		local a = math.rad(deg)
		local run = seg
		local rise = math.tan(a) * run
		local q = p + d * run + Vector3.new(0, rise, 0)
		local len = (q - p).Magnitude + 0.15
		local mid = (p + q) / 2
		local cf = CFrame.lookAt(mid, mid + (q - p).Unit) * CFrame.new(0, -thick / 2, 0)
		P(model, Vector3.new(width, thick, len), cf, if i % 2 == 0 then color else color:Lerp(WHITE, 0.25), { Name = "KickerDeck", Material = Enum.Material.DiamondPlate })
		-- support block under each segment (visual, no collision so wheels never catch an edge)
		local supH = math.max(p.Y, q.Y) - groundPos.Y
		if supH > 0.4 then
			P(model, Vector3.new(width - 0.4, supH, run), CFrame.new(Vector3.new(mid.X, groundPos.Y + supH / 2 - 0.6, mid.Z)) * CFrame.lookAt(Vector3.zero, d).Rotation, rgb(60, 60, 70), { Name = "KickerSupport", CanCollide = false, CanQuery = false })
		end
		p = q
	end
	-- neon lip so you can see the launch edge
	local lip = p - Vector3.new(0, 0.3, 0)
	P(model, Vector3.new(width, 0.35, 0.5), CFrame.lookAt(lip, lip + d), rgb(255, 240, 80), decorOpts({ Name = "KickerLip", Material = Enum.Material.Neon }))
	-- arrows painted on the approach
	for k = 1, 2 do
		local ap = groundPos - d * (length / 2 + 6 * k)
		strip(folders.Markings, ap - d * 1.5, ap + d * 1.5, width * 0.5, 0.1, ROAD_TOP + 0.08, rgb(255, 240, 80), decorOpts({ Name = "KickerArrow", Material = Enum.Material.Neon }))
	end
	model.Parent = folders.Ramps
	table.insert(rampSpots, groundPos)
	block(groundPos, length / 2 + 6)
end

----------------------------------------------------------------------
-- Islands
----------------------------------------------------------------------
local BIOME_TOP: { [string]: { Color: Color3, Material: Enum.Material, Rim: Color3 } } = {
	hub = { Color = GRASS, Material = Enum.Material.Grass, Rim = rgb(90, 160, 80) },
	shop = { Color = rgb(235, 215, 245), Material = Enum.Material.Pavement, Rim = rgb(190, 120, 255) },
	arena = { Color = rgb(150, 145, 160), Material = Enum.Material.Concrete, Rim = rgb(255, 70, 90) },
	desert = { Color = rgb(235, 200, 130), Material = Enum.Material.Sand, Rim = rgb(255, 150, 60) },
	frost = { Color = rgb(240, 248, 255), Material = Enum.Material.Snow, Rim = rgb(130, 220, 255) },
	lava = { Color = rgb(55, 45, 45), Material = Enum.Material.Basalt, Rim = rgb(255, 90, 20) },
	cloud = { Color = rgb(250, 250, 255), Material = Enum.Material.SmoothPlastic, Rim = GOLD },
}

-- floating island body: top disc (top at Y=0), rocky underside cone, hanging rocks, neon rim,
-- edge fence with openings towards the bridges
local function islandBody(z: Zone, openings: { Vector3 })
	local f = folder("Island_" .. z.Id, folders.Islands)
	local style = BIOME_TOP[z.Biome] or BIOME_TOP.hub
	local c = z.Center
	local R = z.Radius
	Cyl(f, c + Vector3.new(0, -2, 0), 4, R * 2, style.Color, { Name = "Top", Material = style.Material })
	Cyl(f, c + Vector3.new(0, -5.5, 0), 3.2, R * 2 + 3, style.Rim:Lerp(ROCK, 0.55), { Name = "Rim", Material = Enum.Material.Ground })
	-- underside: stacked rock layers shrinking downwards
	local layers = 5
	for k = 1, layers do
		local frac = 1 - k / (layers + 1)
		local h = 14 + k * 2
		local y = -7 - (k - 1) * 13 - h / 2
		Cyl(f, c + Vector3.new(0, y, 0), h, math.max(16, R * 2 * frac), if k % 2 == 0 then ROCK else ROCK_DARK, { Name = "Underside", Material = Enum.Material.Rock, CanQuery = false })
	end
	-- hanging rock chunks + glowing crystals
	local chunks = math.floor(R / 18)
	for i = 1, chunks do
		local ang = rng:NextNumber(0, 360)
		local r = rng:NextNumber(0.25, 0.85) * R
		local depth = 10 + (1 - r / R) * 55 + rng:NextNumber(0, 12)
		local size = rng:NextNumber(10, 26)
		local pos = c + polar(r, ang, -depth)
		P(f, Vector3.new(size, size * 1.3, size), CFrame.new(pos) * CFrame.Angles(rng:NextNumber(0, 1), rng:NextNumber(0, 6), rng:NextNumber(0, 1)), if i % 2 == 0 then ROCK else ROCK_DARK, decorOpts({ Name = "HangingRock", Material = Enum.Material.Rock }))
		if i % 3 == 0 then
			P(f, Vector3.new(2.5, 7, 2.5), CFrame.new(pos + Vector3.new(0, -size * 0.75, 0)) * CFrame.Angles(0, ang, 0.2), style.Rim, decorOpts({ Name = "Crystal", Material = Enum.Material.Neon }))
		end
	end
	-- neon rim ring just under the top edge
	local segs = math.max(24, math.floor(2 * math.pi * R / 22))
	local segLen = 2 * math.pi * (R + 0.6) / segs + 0.4
	for i = 0, segs - 1 do
		local a = (i + 0.5) / segs * 360
		local pos = c + polar(R + 0.6, a, -1.2)
		P(f, Vector3.new(1, 0.5, segLen), CFrame.lookAt(pos, c + Vector3.new(0, -1.2, 0)) * CFrame.Angles(0, math.pi / 2, 0), style.Rim, decorOpts({ Name = "RimNeon", Material = Enum.Material.Neon }))
	end
	-- edge fence (stops cars/players flying off), with gaps where bridges arrive
	local fenceR = R - 1.5
	local fsegs = math.max(24, math.floor(2 * math.pi * fenceR / 16))
	local fLen = 2 * math.pi * fenceR / fsegs + 0.2
	for i = 0, fsegs - 1 do
		local a = (i + 0.5) / fsegs * 360
		local dir = polar(1, a)
		local skip = false
		for _, o in openings do
			if dir:Dot(o) > math.cos((BRIDGE_W / 2 + 10) / fenceR) then
				skip = true
				break
			end
		end
		if not skip then
			local pos = c + dir * fenceR
			local cf = CFrame.lookAt(pos, c) * CFrame.Angles(0, math.pi / 2, 0)
			P(f, Vector3.new(fLen, 2.6, 1.2), cf * CFrame.new(0, 1.3, 0), style.Rim:Lerp(Color3.new(0, 0, 0), 0.45), { Name = "EdgeFence", Material = Enum.Material.Metal })
			P(f, Vector3.new(fLen, 0.3, 1.3), cf * CFrame.new(0, 2.75, 0), style.Rim, decorOpts({ Name = "EdgeFenceNeon", Material = Enum.Material.Neon }))
		end
	end
	return f
end

-- a few small floating rocks drifting around an island (decor only)
local function islets(z: Zone, n: number)
	for _ = 1, n do
		local ang = rng:NextNumber(0, 360)
		local r = z.Radius + rng:NextNumber(40, 120)
		local pos = z.Center + polar(r, ang, rng:NextNumber(-40, 30))
		local s = rng:NextNumber(8, 20)
		Cyl(folders.Clouds, pos, 3, s * 1.6, (BIOME_TOP[z.Biome] or BIOME_TOP.hub).Color, decorOpts({ Name = "IsletTop", Material = (BIOME_TOP[z.Biome] or BIOME_TOP.hub).Material }))
		P(folders.Clouds, Vector3.new(s, s * 1.2, s), CFrame.new(pos - Vector3.new(0, s * 0.6 + 1.5, 0)) * CFrame.Angles(0, ang, 0.3), ROCK, decorOpts({ Name = "IsletRock", Material = Enum.Material.Rock }))
	end
end

local function cloudPuff(pos: Vector3, scale: number)
	for i = 1, 4 do
		local off = Vector3.new(rng:NextNumber(-1, 1) * 14, rng:NextNumber(-0.3, 0.5) * 6, rng:NextNumber(-1, 1) * 10) * scale
		Ball(folders.Clouds, pos + off, rng:NextNumber(14, 26) * scale, WHITE, decorOpts({ Name = "Cloud", Transparency = 0.15, CastShadow = false }))
	end
end

----------------------------------------------------------------------
-- Bridges + level gates
----------------------------------------------------------------------
local function levelGate(z: Zone, pos: Vector3, outDir: Vector3)
	-- outDir points AWAY from the gated island (towards the parent)
	local cf = CFrame.lookAt(pos, pos + outDir) -- local -Z = outDir
	local g = Instance.new("Model")
	g.Name = "Gate_" .. z.Id
	local W = BRIDGE_W + 4
	local col = z.Color
	for _, sx in { -1, 1 } do
		P(g, Vector3.new(3, 22, 3), cf * CFrame.new(sx * (W / 2), 11 + ROAD_TOP, 0), rgb(40, 40, 50), { Name = "GatePillar", Material = Enum.Material.Metal })
		P(g, Vector3.new(0.5, 20, 3.2), cf * CFrame.new(sx * (W / 2 - 1.6), 11 + ROAD_TOP, 0), col, decorOpts({ Name = "GatePillarNeon", Material = Enum.Material.Neon }))
	end
	local beam = P(g, Vector3.new(W + 3, 5, 2.5), cf * CFrame.new(0, 22 + ROAD_TOP, 0), rgb(25, 25, 35), { Name = "GateBeam", Material = Enum.Material.Metal })
	local text = string.format("%s\nLEVEL %d", string.upper(z.Name), z.MinLevel)
	local l1 = surfaceText(beam, Enum.NormalId.Front, text, col, nil, 12) -- faces outDir (arrivals)
	l1.Name = "GateLabel"
	local l2 = surfaceText(beam, Enum.NormalId.Back, string.upper(z.Name), col, nil, 12)
	l2.Name = "GateLabelInside"
	-- force field: non-colliding on the server; the client makes it solid if you are under-levelled
	local field = P(g, Vector3.new(W - 3, 19.5, 0.6), cf * CFrame.new(0, 10 + ROAD_TOP, 0), col, {
		Name = "LevelField",
		Material = Enum.Material.ForceField,
		Transparency = 0.2,
		CanCollide = false,
		CanQuery = false,
		CanTouch = true, -- UI ZoneLock popup reacts to touching a part with MinLevel
		CastShadow = false,
	})
	field:SetAttribute("ZoneId", z.Id)
	field:SetAttribute("ZoneName", z.Name)
	field:SetAttribute("MinLevel", z.MinLevel)
	g:SetAttribute("ZoneId", z.Id)
	g:SetAttribute("MinLevel", z.MinLevel)
	g.Parent = folders.Gates
	z.GateBack = CFrame.lookAt(pos + outDir * 18 + Vector3.new(0, 4, 0), pos + outDir * 40 + Vector3.new(0, 4, 0))
end

local function bridge(fromZ: Zone, toZ: Zone)
	local d = flat(toZ.Center - fromZ.Center).Unit
	local a = fromZ.Center + d * (fromZ.Radius - 10)
	local b = toZ.Center - d * (toZ.Radius - 10)
	local len = (b - a).Magnitude
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, 0, mid.Z), Vector3.new(b.X, 0, b.Z))
	local f = folder("Bridge_" .. fromZ.Id .. "_" .. toZ.Id, folders.Bridges)
	-- deck: road on top of a thicker girder
	P(f, Vector3.new(BRIDGE_W + 8, 2.5, len), cf * CFrame.new(0, ROAD_TOP - 0.5 - 1.25, 0), rgb(85, 85, 100), { Name = "BridgeGirder", Material = Enum.Material.Metal })
	P(f, Vector3.new(BRIDGE_W, 0.5, len), cf * CFrame.new(0, ROAD_TOP - 0.25, 0), ROAD, { Name = "BridgeDeck", Material = Enum.Material.Asphalt })
	table.insert(roadSegments, { A = flat(a), B = flat(b), W = BRIDGE_W, Kind = "Bridge", Dashes = true, From = fromZ.Id, To = toZ.Id })
	-- curbs + rails + neon (both colours of the two islands)
	for _, sx in { -1, 1 } do
		local col = if sx < 0 then fromZ.Color else toZ.Color
		P(f, Vector3.new(4, 1, len), cf * CFrame.new(sx * (BRIDGE_W / 2 + 2), ROAD_TOP + 0.5 - 0.5, 0), SIDEWALK, { Name = "BridgeWalk", Material = Enum.Material.Concrete })
		P(f, Vector3.new(0.8, 4, len), cf * CFrame.new(sx * (BRIDGE_W / 2 + 3.6), ROAD_TOP + 2.5, 0), GLASS, { Name = "BridgeRail", Material = Enum.Material.Glass, Transparency = 0.55 })
		P(f, Vector3.new(0.5, 0.5, len), cf * CFrame.new(sx * (BRIDGE_W / 2 + 3.6), ROAD_TOP + 4.7, 0), col, decorOpts({ Name = "BridgeNeon", Material = Enum.Material.Neon }))
		P(f, Vector3.new(0.4, 0.3, len), cf * CFrame.new(sx * (BRIDGE_W / 2 + 4.15), ROAD_TOP - 1.9, 0), col, decorOpts({ Name = "BridgeUnderNeon", Material = Enum.Material.Neon }))
	end
	-- suspension towers every ~90 studs + cables
	local towers = math.max(2, math.floor(len / 90) + 1)
	local towerZ = {}
	for i = 0, towers - 1 do
		table.insert(towerZ, -len / 2 + 12 + (len - 24) * i / (towers - 1))
	end
	for i, tz in towerZ do
		for _, sx in { -1, 1 } do
			P(f, Vector3.new(2, 26, 2), cf * CFrame.new(sx * (BRIDGE_W / 2 + 5.5), ROAD_TOP + 12, tz), rgb(220, 220, 230), { Name = "BridgeTower", Material = Enum.Material.Metal })
			Ball(f, (cf * CFrame.new(sx * (BRIDGE_W / 2 + 5.5), ROAD_TOP + 25.5, tz)).Position, 2.4, if i % 2 == 0 then fromZ.Color else toZ.Color, decorOpts({ Name = "TowerLight", Material = Enum.Material.Neon }))
		end
		-- underside arch support
		P(f, Vector3.new(4, 30, 4), cf * CFrame.new(0, -18, tz), ROCK_DARK, decorOpts({ Name = "BridgePier", Material = Enum.Material.Rock }))
		P(f, Vector3.new(BRIDGE_W + 6, 3, 4), cf * CFrame.new(0, -3.2, tz), rgb(70, 70, 85), decorOpts({ Name = "BridgeCross", Material = Enum.Material.Metal }))
	end
	for i = 1, #towerZ - 1 do
		local z0, z1 = towerZ[i], towerZ[i + 1]
		local n = 6
		for _, sx in { -1, 1 } do
			local prev: Vector3? = nil
			for k = 0, n do
				local t = k / n
				local zz = z0 + (z1 - z0) * t
				local sag = 4 * t * (1 - t) * 15
				local pnt = (cf * CFrame.new(sx * (BRIDGE_W / 2 + 5.5), ROAD_TOP + 24 - sag, zz)).Position
				if prev then
					local m = (prev + pnt) / 2
					P(f, Vector3.new(0.35, 0.35, (pnt - prev).Magnitude + 0.2), CFrame.lookAt(m, pnt), toZ.Color:Lerp(WHITE, 0.3), decorOpts({ Name = "Cable", Material = Enum.Material.Neon }))
				end
				prev = pnt
			end
		end
	end
	-- direction signs at both ends
	local function endSign(at: Vector3, facing: Vector3, target: Zone)
		local scf = CFrame.lookAt(at, at + facing)
		local s = P(f, Vector3.new(16, 4, 0.6), scf * CFrame.new(BRIDGE_W / 2 + 12, 8, 0), rgb(20, 20, 30), { Name = "BridgeSign" })
		local txt = if target.MinLevel > 1 then string.format("→ %s  (LVL %d)", string.upper(target.Name), target.MinLevel) else "→ " .. string.upper(target.Name)
		surfaceText(s, Enum.NormalId.Front, txt, target.Color, nil, 14)
		P(f, Vector3.new(0.8, 8, 0.8), scf * CFrame.new(BRIDGE_W / 2 + 12, 3, 0.6), LAMP_POLE, { Name = "BridgeSignPole" })
	end
	endSign(a + d * 4 + Vector3.new(0, ROAD_TOP, 0), -d, toZ)
	endSign(b - d * 4 + Vector3.new(0, ROAD_TOP, 0), d, fromZ)
	-- level gate at the far end (just before the gated island)
	if toZ.MinLevel > 1 then
		levelGate(toZ, Vector3.new(b.X, ROAD_TOP, b.Z) - d * 18, -d) -- just outside the island edge
	end
	-- a few crate spawn points on long bridges
	local step = 70
	local dd = step
	while dd < len - step / 2 do
		table.insert(crateSpawnPoints, Vector3.new(a.X, ROAD_TOP, a.Z) + d * dd)
		dd += step
	end
end

----------------------------------------------------------------------
-- Buildings (decor)
----------------------------------------------------------------------
local function building(parent: Instance, pos: Vector3, faceTo: Vector3, w: number, d: number, h: number, color: Color3)
	local model = Instance.new("Model")
	model.Name = "Building"
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(faceTo.X, 0, faceTo.Z))
	P(model, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), color, { Name = "Body" })
	local dark = color:Lerp(Color3.new(0, 0, 0), 0.35)
	P(model, Vector3.new(w + 1.5, 1.2, d + 1.5), base * CFrame.new(0, h + 0.6, 0), dark, decorOpts({ Name = "RoofTrim" }))
	local strips = if w >= 24 then 3 else 2
	local stripH = h - 12
	if stripH > 2 then
		for i = 1, strips do
			local x = (i - (strips + 1) / 2) * (w / strips)
			local sw = w / strips * 0.6
			for _, z in { -d / 2 - 0.2, d / 2 + 0.2 } do
				P(model, Vector3.new(sw, stripH, 0.5), base * CFrame.new(x, 9 + stripH / 2, z), GLASS, decorOpts({ Name = "Windows", Material = Enum.Material.Glass, Reflectance = 0.15, Transparency = 0.1 }))
			end
		end
	end
	P(model, Vector3.new(6, 7, 0.5), base * CFrame.new(0, 3.5, -d / 2 - 0.2), dark, decorOpts({ Name = "Door" }))
	P(model, Vector3.new(10, 0.6, 3), base * CFrame.new(0, 7.6, -d / 2 - 1.5), PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)], decorOpts({ Name = "Awning" }))
	local bw = math.min(w - 2, 22)
	local board = P(model, Vector3.new(bw, 7, 0.8), base * CFrame.new(0, h + 1.2 + 4.5, -d / 4), PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)], decorOpts({ Name = "RoofBillboard" }))
	surfaceText(board, Enum.NormalId.Front, nextTrending(), WHITE, nil)
	model.Parent = parent
	block(pos, math.max(w, d) / 2 + 3)
end

local function hqTower(parent: Instance, pos: Vector3, faceTo: Vector3)
	local model = Instance.new("Model")
	model.Name = "ViraloHQ"
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Z), Vector3.new(faceTo.X, 0, faceTo.Z))
	local tiers = {
		{ s = Vector3.new(64, 14, 64), c = rgb(255, 250, 235) },
		{ s = Vector3.new(46, 70, 46), c = rgb(60, 50, 40) },
		{ s = Vector3.new(36, 50, 36), c = rgb(85, 70, 50) },
		{ s = Vector3.new(26, 30, 26), c = rgb(120, 95, 55) },
	}
	local y = 0
	for i, t in tiers do
		P(model, t.s, base * CFrame.new(0, y + t.s.Y / 2, 0), t.c, { Name = "Tier" .. i })
		if i >= 2 then
			for _, sx in { -1, 1 } do
				for _, sz in { -1, 1 } do
					P(model, Vector3.new(1.2, t.s.Y, 1.2), base * CFrame.new(sx * (t.s.X / 2 + 0.2), y + t.s.Y / 2, sz * (t.s.Z / 2 + 0.2)), if (sx * sz) > 0 then GOLD else rgb(255, 255, 255), decorOpts({ Name = "Neon", Material = Enum.Material.Neon }))
				end
			end
			P(model, Vector3.new(t.s.X + 1, 1, t.s.Z + 1), base * CFrame.new(0, y + t.s.Y, 0), GOLD, decorOpts({ Name = "NeonCap", Material = Enum.Material.Neon }))
		end
		y += t.s.Y
	end
	Cyl(model, (base * CFrame.new(0, y + 20, 0)).Position, 40, 2.5, rgb(255, 230, 150), { Name = "Spire", Material = Enum.Material.Metal })
	Ball(model, (base * CFrame.new(0, y + 42, 0)).Position, 4, GOLD, decorOpts({ Name = "SpireTip", Material = Enum.Material.Neon }))
	local screen = P(model, Vector3.new(40, 26, 1), base * CFrame.new(0, 14 + 40, -23.8), rgb(15, 15, 25), decorOpts({ Name = "Screen" }))
	surfaceText(screen, Enum.NormalId.Front, "VIRALO HQ", rgb(255, 255, 255), rgb(200, 140, 0), 12)
	local screen2 = P(model, Vector3.new(30, 18, 1), base * CFrame.new(0, 14 + 70 + 25, -18.8), rgb(15, 15, 25), decorOpts({ Name = "Screen2" }))
	surfaceText(screen2, Enum.NormalId.Front, "HALL OF FAME", rgb(255, 240, 120), rgb(20, 20, 40), 12)
	local logo = P(model, Vector3.new(30, 10, 1), base * CFrame.new(0, 7, -32.6), GOLD, { Name = "Logo" })
	surfaceText(logo, Enum.NormalId.Front, "▶ VIRALO  - 10B views served", rgb(60, 40, 0), GOLD)
	model.Parent = parent
	block(pos, 40)
end

----------------------------------------------------------------------
-- Creator Island (hub): plaza + plots + roads
----------------------------------------------------------------------
local function buildPlaza()
	local f = folders.Plaza
	local function disc(diameter: number, top: number, thick: number, color: Color3, name: string, opts: { [string]: any }?)
		local o = opts or {}
		o.Name = name
		Cyl(f, Vector3.new(0, top - thick / 2, 0), thick, diameter, color, o)
	end
	disc(PLAZA_RADIUS * 2 + 6, 0.45, 1, rgb(255, 120, 170), "PlazaTrim")
	disc(PLAZA_RADIUS * 2, 0.5, 1, rgb(250, 235, 215), "PlazaFloor")
	disc(64, 0.55, 1, rgb(190, 160, 255), "PlazaInner")
	disc(20, 0.6, 1, rgb(255, 210, 90), "PlazaCenter")

	-- monument: pedestal + giant play button screen
	Cyl(f, Vector3.new(0, 2.1, 0), 3, 14, rgb(255, 255, 255), { Name = "MonumentBase" })
	P(f, Vector3.new(2, 10, 2), CFrame.new(0, 8.6, 0), LAMP_POLE, { Name = "MonumentPole" })
	local screen = P(f, Vector3.new(24, 14, 2), CFrame.new(0, 20.6, 0), rgb(255, 30, 70), { Name = "MonumentScreen" })
	surfaceText(screen, Enum.NormalId.Front, "▶", WHITE, nil)
	surfaceText(screen, Enum.NormalId.Back, "▶", WHITE, nil)
	surfaceText(screen, Enum.NormalId.Left, "LIVE", WHITE, rgb(200, 0, 50))
	surfaceText(screen, Enum.NormalId.Right, "LIVE", WHITE, rgb(200, 0, 50))
	bigBillboardText(screen, "CREATOR ISLAND", rgb(255, 230, 90), rgb(120, 0, 80), Vector2.new(40, 8), 13, 400)
	block(Vector3.zero, 12)

	-- direction posts towards the islands
	for _, z in zones do
		if z.Id ~= "hub" and z.From == "hub" then
			local dir = flat(z.Center).Unit
			local at = dir * 30 + Vector3.new(0, 0.6, 0)
			local s = P(f, Vector3.new(10, 2.4, 0.5), CFrame.lookAt(at + Vector3.new(0, 7, 0), at + Vector3.new(0, 7, 0) - Vector3.new(-dir.Z, 0, dir.X)), rgb(25, 25, 35), { Name = "Signpost" })
			local txt = if z.MinLevel > 1 then string.format("%s ➜  LVL %d", string.upper(z.Name), z.MinLevel) else string.upper(z.Name) .. " ➜"
			surfaceText(s, Enum.NormalId.Front, txt, z.Color, nil, 16)
			surfaceText(s, Enum.NormalId.Back, txt, z.Color, nil, 16)
			P(f, Vector3.new(0.6, 7, 0.6), CFrame.new(at + Vector3.new(0, 3, 0)), LAMP_POLE, { Name = "SignpostPole" })
		end
	end

	-- spawn
	for _, child in Workspace:GetChildren() do
		if child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end
	local spawn = newPart("SpawnLocation", f, Vector3.new(12, 1, 12), CFrame.new(SPAWN_POS), rgb(120, 230, 255), { Name = "PlazaSpawn" }) :: any
	spawn.Neutral = true
	spawn.Duration = 3
	spawn.AllowTeamChangeOnTouch = false
	plazaCFrame = CFrame.lookAt(SPAWN_POS + Vector3.new(0, 4, 0), Vector3.new(0, SPAWN_POS.Y + 4, 0))
	block(SPAWN_POS, 10)

	-- benches + plaza trees + plaza lamps (breakable)
	for k = 0, 7 do
		local th = k * 45
		tree(polar(58, th, 0.5), 1.2)
		local bp = polar(48, th + 22.5, 0.5)
		bench(bp, Vector3.new(0, 0.5, 0))
		for _, s in { -1, 1 } do
			local lp = polar(PLAZA_RADIUS - 3, th + 22.5 + s * 11, 0.5)
			lamp(lp, Vector3.new(0, 0, 0) - lp, k % 2 == 0)
		end
	end
end

local function buildPlot(i: number)
	local theta = (i - 1) * 360 / PLOT_COUNT
	local a = math.rad(theta)
	local outward = Vector3.new(math.cos(a), 0, math.sin(a))
	local center = Vector3.new(PLOT_RADIUS * outward.X, BASE_Y, PLOT_RADIUS * outward.Z)
	local cf = CFrame.lookAt(center, center + outward) -- local +Z = towards plaza
	local accent = PLOT_COLORS[(i - 1) % #PLOT_COLORS + 1]

	local model = Instance.new("Model")
	model.Name = "Plot" .. i
	model:SetAttribute("Index", i)
	model:SetAttribute("PlotColor", accent)

	local base = P(model, Vector3.new(PLOT_SIZE, 1, PLOT_SIZE), cf, accent:Lerp(WHITE, 0.75), { Name = "Base" })
	model.PrimaryPart = base

	-- walls with gate opening at the front (local Z = 30)
	local walls = folder("Walls", model)
	local wy = 0.5 + WALL_HEIGHT / 2
	local wallOpts = function()
		return { Name = "Wall", Transparency = 0.35, Material = Enum.Material.SmoothPlastic }
	end
	local wallColor = accent:Lerp(WHITE, 0.2)
	P(walls, Vector3.new(PLOT_SIZE, WALL_HEIGHT, 1), cf * CFrame.new(0, wy, -PLOT_HALF + 0.5), wallColor, wallOpts())
	for _, sx in { -1, 1 } do
		-- side walls from Z=-39 to Z=30.5 (fit between back wall and the front walls' ends -> no coplanar faces)
		P(walls, Vector3.new(1, WALL_HEIGHT, 69.5), cf * CFrame.new(sx * (PLOT_HALF - 0.5), wy, -4.25), wallColor, wallOpts())
		-- front walls from |X|=15 to 39 at Z=30
		P(walls, Vector3.new(24, WALL_HEIGHT, 1), cf * CFrame.new(sx * 27, wy, 30), wallColor, wallOpts())
		-- neon rails (side rails slightly lower than back/front rails so overlapping corners never share a face)
		P(walls, Vector3.new(1.2, 0.6, 70), cf * CFrame.new(sx * (PLOT_HALF - 0.5), 0.5 + WALL_HEIGHT + 0.25, -5), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))
		P(walls, Vector3.new(24, 0.6, 1.2), cf * CFrame.new(sx * 27, 0.5 + WALL_HEIGHT + 0.3, 30), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))
		-- arch pillars (X = +-13.5, 3 wide) so the gate opening is X in [-12, 12]
		P(walls, Vector3.new(3, 22, 3), cf * CFrame.new(sx * 13.5, 0.5 + 11, 30), accent:Lerp(Color3.new(0, 0, 0), 0.2), { Name = "Pillar" })
	end
	P(walls, Vector3.new(PLOT_SIZE, 0.6, 1.2), cf * CFrame.new(0, 0.5 + WALL_HEIGHT + 0.3, -PLOT_HALF + 0.5), accent, decorOpts({ Name = "Rail", Material = Enum.Material.Neon }))

	-- sign on top of the arch, readable from the plaza side (+Z face = Back)
	local sign = P(model, Vector3.new(24, 5, 1), cf * CFrame.new(0, 20.5, 30), rgb(30, 30, 45), { Name = "Sign" })
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SurfaceGui"
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	sg.LightInfluence = 0
	sg.MaxDistance = 500
	sg.Parent = sign
	local owner = Instance.new("TextLabel")
	owner.Name = "OwnerLabel"
	owner.Size = UDim2.fromScale(1, 1)
	owner.BackgroundColor3 = accent:Lerp(Color3.new(0, 0, 0), 0.3)
	owner.BorderSizePixel = 0
	owner.Text = "Empty Plot"
	owner.TextScaled = true
	owner.Font = Enum.Font.FredokaOne
	owner.TextColor3 = WHITE
	owner.TextStrokeTransparency = 0.4
	owner.Parent = sg
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.05, 0)
	pad.PaddingRight = UDim.new(0.05, 0)
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.Parent = owner

	-- owner spawn pad (between collector and gate)
	P(model, Vector3.new(6, 0.2, 4), cf * CFrame.new(0, 0.8, 26), WHITE, { Name = "Spawn", Transparency = 0.6, CanCollide = false, CanQuery = false, CanTouch = false })

	-- cash collector pad
	P(model, Vector3.new(6, 1, 6), cf * CFrame.new(0, 0.5, 20), rgb(40, 220, 90), { Name = "Collector", Material = Enum.Material.Neon })

	-- entrance zone at gate line
	P(model, Vector3.new(24, 12, 2), cf * CFrame.new(0, 6.5, 30), rgb(255, 255, 255), { Name = "Entrance", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })

	model.Parent = plotsFolder
	plotModels[i] = model
	plotCFrames[i] = cf
	block(center, PLOT_HALF * 1.42)

	-- entrance ramp from driveway (road top 0.3) up to base top (1.0); outside the plot (local Z 40..44)
	local rampCF = cf * CFrame.new(0, (ROAD_TOP + 0.35) - BASE_Y, PLOT_HALF + 2) * CFrame.Angles(0, math.pi, 0)
	Wedge(folders.Roads, Vector3.new(DRIVE_W, 0.7, 4), rampCF, ROAD, { Name = "PlotRamp" })

	-- driveway from inner ring to the plot front
	road(polar(INNER_A + 4, theta), polar(PLOT_RADIUS - PLOT_HALF + 1, theta), DRIVE_W, "Drive", false)
end

local function buildHub(z: Zone)
	for i = 1, PLOT_COUNT do
		buildPlot(i)
	end
	ringRoad(INNER_A, RING_W, true, "Ring")
	ringRoad(OUTER_A, OUTER_W, false, "Ring")

	local bridgeAngles: { [number]: boolean } = {}
	for _, oz in zones do
		if oz.From == "hub" then
			local ang = math.deg(math.atan2(oz.Center.Z, oz.Center.X)) % 360
			bridgeAngles[math.floor(ang + 0.5) % 360] = true
		end
	end

	for j = 0, 7 do
		local phi = 22.5 + j * 45
		local isBridge = bridgeAngles[math.floor(phi + 0.5) % 360] == true
		local endR = if isBridge then HUB_RADIUS - 6 else OUTER_A - OUTER_W / 2
		local a = polar(AVENUE_START, phi)
		local b = polar(endR, phi)
		road(a, b, AVENUE_W, "Avenue", true)
		local u = flat(b - a).Unit
		crosswalk(polar(PLAZA_RADIUS + 7, phi, 0), u, AVENUE_W)
		local perp = Vector3.new(-u.Z, 0, u.X)
		if not isBridge then
			-- launch kicker + landing between plots
			kicker(polar(196, phi, ROAD_TOP), u, 14, 20, RAMP)
			ramp(polar(254, phi, ROAD_TOP), -u, 14, 3.5, 18, RAMP, "Landing")
			table.insert(dashSkip, { P = polar(225, phi), R = 40 })
			-- viewpoint: billboard on the edge behind the outer ring
			billboard(polar(HUB_RADIUS - 14, phi, 0), Vector3.zero, 22, 9, 10, PLOT_COLORS[j + 1])
		end
		-- lamps along the avenue
		local idx = 0
		for _, r in { 150, 172, 240, 262 } do
			idx += 1
			local side = if idx % 2 == 0 then 1 else -1
			local p = u * r + perp * side * (AVENUE_W / 2 + 3)
			lamp(Vector3.new(p.X, SIDEWALK_TOP, p.Z), -perp * side, idx % 2 == 0)
		end
		local side = if j % 2 == 0 then 1 else -1
		local bpos = u * 140 + perp * side * (AVENUE_W / 2 + 3.5)
		barrel(Vector3.new(bpos.X, SIDEWALK_TOP, bpos.Z))
	end

	-- trees between plaza and inner ring + behind plots
	for k = 0, 7 do
		local th = k * 45
		for _, off in { -8, 8 } do
			tree(polar(94, th + off, 0))
		end
		for _, off in { -8, 8 } do
			tree(polar(300, th + off, 0), 1)
		end
	end
	islets(z, 10)
end

----------------------------------------------------------------------
-- Crate Market island
----------------------------------------------------------------------
local function buildShop(z: Zone)
	local f = folders.Shop
	local F = z.Frame * CFrame.new(0, 0.5, -20) -- shop centre; +Z faces the arriving bridge
	local function at(x: number, y: number, zz: number): CFrame
		return F * CFrame.new(x, y, zz)
	end
	P(f, Vector3.new(46, 0.3, 30), at(0, -0.35, -2), rgb(150, 90, 255), { Name = "ShopFloor" })
	local wall = P(f, Vector3.new(46, 15, 2), at(0, 7.5, -16), rgb(60, 30, 110), { Name = "ShopWall" })
	surfaceText(wall, Enum.NormalId.Back, "CRATE SHOP", rgb(255, 230, 80), nil, 14)
	for i = 0, 5 do
		local x = -23 + 46 / 12 + i * 46 / 6
		P(f, Vector3.new(46 / 6, 0.5, 10), at(x, 14, -11) * CFrame.Angles(math.rad(-18), 0, 0), if i % 2 == 0 then rgb(255, 80, 150) else WHITE, decorOpts({ Name = "Awning" }))
	end
	P(f, Vector3.new(22, 3.4, 3), at(0, 1.7, -8), rgb(255, 200, 60), { Name = "Counter" })
	P(f, Vector3.new(23, 0.4, 3.6), at(0, 3.6, -8), WHITE, { Name = "CounterTop" })
	block(F.Position, 34)

	local sorted = table.clone(Config.CrateList)
	table.sort(sorted, function(x, y)
		return x.Order < y.Order
	end)
	local angles = { 140, 156, 172, 188, 204, 220, 40, 24, 8, -8, -24, -40 }
	for i, crate in sorted do
		local ang = angles[i]
		if not ang then
			break
		end
		local rel = polar(30, ang)
		local gp = (F * CFrame.new(rel.X, 0, rel.Z)).Position
		Cyl(f, gp + Vector3.new(0, 1.5 - 0.5, 0), 3, 6, rgb(245, 245, 255), { Name = "Pedestal" })
		Cyl(f, gp + Vector3.new(0, 3.1 - 0.5, 0), 0.2, 6.4, crate.Color, decorOpts({ Name = "PedestalRing", Material = Enum.Material.Neon }))
		local box = P(f, Vector3.new(3.6, 3.6, 3.6), CFrame.new(gp + Vector3.new(0, 4.7, 0)) * CFrame.Angles(0, math.rad(45), 0), crate.Color, { Name = "DisplayCrate", Material = Enum.Material.SmoothPlastic, Reflectance = if crate.Order >= 5 then 0.15 else 0 })
		box:SetAttribute("CrateId", crate.Id)
		local g = Instance.new("BillboardGui")
		g.Size = UDim2.fromScale(8, 2.6)
		g.StudsOffset = Vector3.new(0, 3.6, 0)
		g.LightInfluence = 0
		g.MaxDistance = 90
		g.Parent = box
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = WHITE
		t.TextStrokeTransparency = 0.2
		local price = if crate.RobuxProduct then "ROBUX" else ("$" .. Config.FormatNumber(crate.Price))
		t.Text = crate.Name .. "\n" .. price
		t.Parent = g
		block(gp, 4)
	end

	local zone = P(f, Vector3.new(40, 10, 20), at(0, 4.5, 2), rgb(255, 230, 80), { Name = "ShopZone", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })
	local tl = bigBillboardText(zone, "📦 CRATE SHOP", rgb(255, 230, 80), rgb(90, 0, 140), Vector2.new(30, 7), 15, 500)
	tl.Parent.Name = "ShopBillboard"

	-- market plaza: loop road, stalls, fountain, lamps, trees
	loopRoad(z.Center, z.Radius - 32, 18, 16, ROAD, "MarketLoop")
	local fountain = (z.Frame * CFrame.new(0, 0, 45)).Position
	Cyl(f, fountain + Vector3.new(0, 0.8, 0), 1.6, 22, rgb(230, 230, 240), { Name = "FountainRim", Material = Enum.Material.Marble })
	Cyl(f, fountain + Vector3.new(0, 1.3, 0), 0.6, 19, rgb(80, 180, 255), decorOpts({ Name = "FountainWater", Material = Enum.Material.Glass, Transparency = 0.3 }))
	Cyl(f, fountain + Vector3.new(0, 4, 0), 6, 2, rgb(230, 230, 240), { Name = "FountainPillar", Material = Enum.Material.Marble })
	local top = Ball(f, fountain + Vector3.new(0, 8, 0), 3.4, rgb(190, 120, 255), decorOpts({ Name = "FountainGem", Material = Enum.Material.Neon }))
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Rate = 25
	sparkle.Speed = NumberRange.new(10, 16)
	sparkle.SpreadAngle = Vector2.new(25, 25)
	sparkle.Acceleration = Vector3.new(0, -30, 0)
	sparkle.Lifetime = NumberRange.new(0.8, 1.2)
	sparkle.Color = ColorSequence.new(rgb(140, 210, 255), WHITE)
	sparkle.Size = NumberSequence.new(0.5, 0.1)
	sparkle.EmissionDirection = Enum.NormalId.Top
	sparkle.Parent = top
	block(fountain, 13)
	for k = 0, 5 do
		local ang = -60 + k * 24 + (if k >= 3 then 48 else 0)
		local sp = z.Center + polar(z.Radius - 62, ang + math.deg(math.atan2(z.InDir.Z, z.InDir.X)) + 180)
		building(f, sp, z.Center, 18, 14, rng:NextInteger(16, 26), BUILDING_COLORS[rng:NextInteger(1, #BUILDING_COLORS)])
	end
	for k = 0, 11 do
		local ang = k * 30 + 15
		lamp(z.Center + polar(z.Radius - 20, ang), -polar(1, ang), k % 2 == 0, rgb(220, 170, 255))
		if k % 3 == 0 then
			tree(z.Center + polar(z.Radius - 48, ang + 10))
		end
		if k % 4 == 1 then
			crateStack(z.Center + polar(z.Radius - 46, ang - 8))
		end
	end
	islets(z, 6)
end

----------------------------------------------------------------------
-- PvP Arena island
----------------------------------------------------------------------
local function buildArena(z: Zone)
	local f = folders.Arena
	local F = z.Frame * CFrame.new(0, 0, -15)
	local c = F.Position
	local floorR = 55
	local floor = Cyl(f, c + Vector3.new(0, 0.25, 0), 0.5, floorR * 2, rgb(70, 60, 90), { Name = "ArenaFloor", Material = Enum.Material.Slate })
	floor:SetAttribute("Radius", floorR)
	Cyl(f, c + Vector3.new(0, 0.3, 0), 0.5, 30, rgb(255, 70, 90), decorOpts({ Name = "ArenaCenterRing", Material = Enum.Material.Neon }))
	Cyl(f, c + Vector3.new(0, 0.35, 0), 0.5, 27, rgb(70, 60, 90), decorOpts({ Name = "ArenaCenter", Material = Enum.Material.Slate }))
	local padA = F * CFrame.new(-34, 0.6, 0)
	local padB = F * CFrame.new(34, 0.6, 0)
	for i, pcf in { padA, padB } do
		local col = if i == 1 then rgb(70, 160, 255) else rgb(255, 70, 90)
		local pad = Cyl(f, pcf.Position, 0.6, 12, col, { Name = if i == 1 then "ArenaPadA" else "ArenaPadB", Material = Enum.Material.Neon })
		pad:SetAttribute("Side", if i == 1 then "A" else "B")
		bigBillboardText(pad, if i == 1 then "BLUE CORNER" else "RED CORNER", col, rgb(20, 0, 30), Vector2.new(16, 3), 6, 150)
	end
	-- low wall around the fighting floor with two entrances (front/back)
	local segs = 36
	for i = 0, segs - 1 do
		local ang = (i + 0.5) / segs * 360
		local dir = (F * CFrame.new(polar(1, ang))).Position - c
		dir = flat(dir).Unit
		local front = math.abs(dir:Dot(flat(F.LookVector))) > 0.97
		if not front then
			local pos = c + dir * (floorR + 1)
			local wcf = CFrame.lookAt(pos, c) * CFrame.Angles(0, math.pi / 2, 0)
			P(f, Vector3.new(2 * math.pi * (floorR + 1) / segs + 0.3, 4, 1.5), wcf * CFrame.new(0, 2, 0), rgb(40, 35, 55), { Name = "ArenaWall", Material = Enum.Material.Metal })
			P(f, Vector3.new(2 * math.pi * (floorR + 1) / segs + 0.3, 0.35, 1.6), wcf * CFrame.new(0, 4.1, 0), if i % 2 == 0 then rgb(255, 70, 90) else rgb(70, 160, 255), decorOpts({ Name = "ArenaWallNeon", Material = Enum.Material.Neon }))
		end
	end
	-- stands: stepped tiers around, open at the front entrance
	local tiers = 4
	local standSegs = 28
	for i = 0, standSegs - 1 do
		local ang = (i + 0.5) / standSegs * 360
		local dir = flat((F * CFrame.new(polar(1, ang))).Position - c).Unit
		if dir:Dot(flat(F.LookVector)) > -0.93 then -- leave a gap towards the bridge (local +Z = -LookVector)
			for t = 1, tiers do
				local r = floorR + 6 + t * 5
				local h = t * 3
				local pos = c + dir * r
				local wcf = CFrame.lookAt(pos, c) * CFrame.Angles(0, math.pi / 2, 0)
				local len = 2 * math.pi * r / standSegs + 0.4
				P(f, Vector3.new(len, h, 5), wcf * CFrame.new(0, h / 2, 0), if t % 2 == 0 then rgb(90, 85, 110) else rgb(110, 105, 130), { Name = "Stand", Material = Enum.Material.Concrete })
				if t == 1 and i % 2 == 0 then
					P(f, Vector3.new(len * 0.8, 0.8, 1.2), wcf * CFrame.new(0, h + 0.4, -1.5), if (i / 2) % 2 == 0 then rgb(255, 70, 90) else rgb(70, 160, 255), { Name = "Seat" })
				end
			end
		end
	end
	-- light towers
	for k = 0, 3 do
		local ang = 45 + k * 90
		local pos = c + flat((F * CFrame.new(polar(floorR + 34, ang))).Position - c)
		P(f, Vector3.new(2.5, 40, 2.5), CFrame.new(pos + Vector3.new(0, 20, 0)), rgb(60, 60, 70), { Name = "LightTower", Material = Enum.Material.Metal })
		local head = P(f, Vector3.new(8, 4, 1.5), CFrame.lookAt(pos + Vector3.new(0, 41, 0), c + Vector3.new(0, 0, 0)), rgb(255, 250, 230), decorOpts({ Name = "Floodlight", Material = Enum.Material.Neon }))
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Front
		sl.Range = 60
		sl.Angle = 50
		sl.Brightness = 1.2
		sl.Parent = head
		block(pos, 4)
	end
	-- big sign over the entrance
	local signPos = c + flat(-F.LookVector) * (floorR + 30)
	local scf = CFrame.lookAt(signPos, signPos + flat(-F.LookVector))
	for _, sx in { -1, 1 } do
		P(f, Vector3.new(3, 26, 3), scf * CFrame.new(sx * 16, 13, 0), rgb(40, 35, 55), { Name = "ArenaArchPillar", Material = Enum.Material.Metal })
	end
	local sign = P(f, Vector3.new(36, 7, 2), scf * CFrame.new(0, 26, 0), rgb(255, 70, 90), { Name = "ArenaSign" })
	surfaceText(sign, Enum.NormalId.Back, "⚔ INFLUENCER ARENA ⚔", WHITE, rgb(200, 30, 60), 12)
	surfaceText(sign, Enum.NormalId.Front, "⚔ INFLUENCER ARENA ⚔", WHITE, rgb(200, 30, 60), 12)
	block(c, floorR + 30)

	arenaInfo = {
		Center = CFrame.lookAt(c + Vector3.new(0, 0.5, 0), c + Vector3.new(0, 0.5, 0) + F.LookVector),
		Radius = floorR,
		PadA = CFrame.lookAt(padA.Position + Vector3.new(0, 0.4, 0), c + Vector3.new(0, 1, 0)),
		PadB = CFrame.lookAt(padB.Position + Vector3.new(0, 0.4, 0), c + Vector3.new(0, 1, 0)),
		Floor = floor,
	}
	f:SetAttribute("Center", c)
	f:SetAttribute("Radius", floorR)

	for k = 0, 9 do
		local ang = k * 36 + 18
		lamp(z.Center + polar(z.Radius - 14, ang), -polar(1, ang), k % 2 == 0, rgb(255, 120, 140))
	end
	islets(z, 6)
end

----------------------------------------------------------------------
-- Neon Desert
----------------------------------------------------------------------
local function mesa(parent: Instance, pos: Vector3, w: number, h: number)
	local cols = { rgb(205, 110, 60), rgb(225, 140, 80), rgb(190, 95, 55) }
	local y = 0
	local cw = w
	for i = 1, 3 do
		local hh = h / 3
		P(parent, Vector3.new(cw, hh, cw * 0.85), CFrame.new(pos + Vector3.new(0, y + hh / 2, 0)) * CFrame.Angles(0, rng:NextNumber(0, 1), 0), cols[i], { Name = "Mesa", Material = Enum.Material.Sandstone })
		y += hh
		cw *= 0.75
	end
	block(pos, w * 0.7)
end

local function buildDesert(z: Zone)
	local f = folder("Desert", folders.Biomes)
	local F = z.Frame
	loopRoad(z.Center, z.Radius - 30, 22, 18, rgb(150, 110, 80), "DesertLoop")
	-- stunt park in the middle
	local S = F * CFrame.new(0, 0, -10)
	P(f, Vector3.new(110, 0.4, 120), S * CFrame.new(0, 0.1, 0), rgb(180, 180, 190), { Name = "StuntFloor", Material = Enum.Material.Concrete })
	P(f, Vector3.new(22, 24, 20), S * CFrame.new(0, 12, -50), rgb(90, 90, 110), { Name = "RampTower" })
	Wedge(f, Vector3.new(22, 24, 60), S * CFrame.new(0, 12, -10) * CFrame.Angles(0, math.pi, 0), RAMP2, { Name = "MegaRamp" })
	local sign = P(f, Vector3.new(30, 8, 1), S * CFrame.new(0, 32, -59), rgb(255, 0, 140), { Name = "StuntSign" })
	surfaceText(sign, Enum.NormalId.Back, "STUNT PARK", WHITE, rgb(255, 0, 140))
	block(S.Position, 66)
	-- kicker pairs (gap jumps) across the stunt floor
	for _, sx in { -1, 1 } do
		local p1 = (S * CFrame.new(sx * 40, 0, 40)).Position
		kicker(Vector3.new(p1.X, ROAD_TOP, p1.Z), -flat(S.LookVector) * -1, 16, 22, RAMP, "Kicker")
		local p2 = (S * CFrame.new(sx * 40, 0, -5)).Position
		ramp(Vector3.new(p2.X, ROAD_TOP, p2.Z), -flat(S.LookVector), 16, 5, 18, RAMP, "Landing")
	end
	-- kickers on the loop road
	for k = 0, 3 do
		local ang = k * 90 + 30
		local p = z.Center + polar(z.Radius - 30, ang, ROAD_TOP)
		local tangent = Vector3.new(-math.sin(math.rad(ang)), 0, math.cos(math.rad(ang)))
		kicker(p, tangent, 16, 22, RAMP2, "LoopKicker")
	end
	for _, off in { Vector3.new(-25, 0, 40), Vector3.new(25, 0, 40), Vector3.new(-48, 0, -40), Vector3.new(48, 0, -40) } do
		local p = (S * CFrame.new(off)).Position
		barrel(Vector3.new(p.X, ROAD_TOP, p.Z))
	end
	-- mesas + cacti + bones
	for k = 0, 6 do
		local ang = k * 51 + 10
		local p = z.Center + polar(z.Radius - 58 - rng:NextNumber(0, 20), ang)
		if not isBlocked(p, 10) then
			mesa(f, p, rng:NextNumber(18, 30), rng:NextNumber(20, 40))
		end
	end
	for _ = 1, 40 do
		local p = z.Center + polar(rng:NextNumber(20, z.Radius - 12), rng:NextNumber(0, 360))
		if not isBlocked(p, 6) then
			cactus(p)
		end
	end
	-- neon signs
	billboard(z.Center + polar(z.Radius - 12, 200), z.Center, 22, 9, 10, rgb(255, 150, 40))
	islets(z, 7)
end

----------------------------------------------------------------------
-- Frost Peaks
----------------------------------------------------------------------
local function buildFrost(z: Zone)
	local f = folder("Frost", folders.Biomes)
	local F = z.Frame
	loopRoad(z.Center, z.Radius - 28, 20, 18, rgb(170, 190, 215), "FrostLoop")
	-- frozen lake
	local lake = (F * CFrame.new(-30, 0, 10)).Position
	Cyl(f, lake + Vector3.new(0, 0.15, 0), 0.4, 80, rgb(170, 220, 255), { Name = "FrozenLake", Material = Enum.Material.Ice, Reflectance = 0.2 })
	table.insert(crateSpawnPoints, Vector3.new(lake.X, ROAD_TOP, lake.Z))
	-- ski jump: tall wooden tower with a curved in-run that ends in a kicker lip
	local J = F * CFrame.new(50, 0, -50)
	local d = flat(-J.LookVector) -- jump towards the island's front
	local base = J.Position
	P(f, Vector3.new(18, 30, 14), CFrame.lookAt(base - d * 40 + Vector3.new(0, 15, 0), base + Vector3.new(0, 15, 0)), rgb(120, 85, 60), { Name = "JumpTower", Material = Enum.Material.WoodPlanks })
	Wedge(f, Vector3.new(16, 30, 40), CFrame.lookAt(base - d * 13 + Vector3.new(0, 15, 0), base - d * 13 + Vector3.new(0, 15, 0) + d) * CFrame.Angles(0, math.pi, 0), rgb(230, 240, 255), { Name = "InRun", Material = Enum.Material.Ice })
	kicker(Vector3.new(base.X, ROAD_TOP, base.Z) + d * 15, d, 16, 18, rgb(130, 220, 255), "SkiKicker")
	block(base - d * 20, 30)
	-- ice spikes, pines, snowmen
	for _ = 1, 14 do
		local p = z.Center + polar(rng:NextNumber(30, z.Radius - 20), rng:NextNumber(0, 360))
		if not isBlocked(p, 8) then
			local h = rng:NextNumber(10, 26)
			P(f, Vector3.new(3, h, 3), CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)), rgb(160, 230, 255), { Name = "IceSpike", Material = Enum.Material.Ice, Transparency = 0.15 })
			block(p, 3)
		end
	end
	for _ = 1, 40 do
		local p = z.Center + polar(rng:NextNumber(20, z.Radius - 12), rng:NextNumber(0, 360))
		if not isBlocked(p, 6) and (flat(p - lake)).Magnitude > 44 then
			pine(p)
		end
	end
	for _ = 1, 8 do
		local p = z.Center + polar(rng:NextNumber(20, z.Radius - 25), rng:NextNumber(0, 360))
		if not isBlocked(p, 5) then
			snowman(p)
		end
	end
	-- falling snow over the island
	local emitter = P(f, Vector3.new(z.Radius * 1.6, 1, z.Radius * 1.6), CFrame.new(z.Center + Vector3.new(0, 70, 0)), WHITE, decorOpts({ Name = "SnowEmitter", Transparency = 1 }))
	local snow = Instance.new("ParticleEmitter")
	snow.Rate = 60
	snow.Lifetime = NumberRange.new(8, 10)
	snow.Speed = NumberRange.new(5, 9)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.SpreadAngle = Vector2.new(15, 15)
	snow.Size = NumberSequence.new(0.35)
	snow.Color = ColorSequence.new(WHITE)
	snow.Parent = emitter
	islets(z, 7)
end

----------------------------------------------------------------------
-- Lava Rift
----------------------------------------------------------------------
local function buildLava(z: Zone)
	local f = folder("Lava", folders.Biomes)
	local F = z.Frame
	loopRoad(z.Center, z.Radius - 28, 20, 18, rgb(40, 35, 35), "LavaLoop")
	-- volcano
	local V = (F * CFrame.new(0, 0, -30)).Position
	local layers = { { 90, 10 }, { 70, 10 }, { 52, 10 }, { 38, 9 }, { 28, 8 } }
	local y = 0
	for i, l in layers do
		Cyl(f, V + Vector3.new(0, y + l[2] / 2, 0), l[2], l[1], if i % 2 == 0 then rgb(60, 45, 40) else rgb(45, 35, 32), { Name = "Volcano", Material = Enum.Material.Basalt })
		y += l[2]
	end
	local crater = Cyl(f, V + Vector3.new(0, y + 0.3, 0), 0.6, 22, rgb(255, 90, 20), decorOpts({ Name = "Crater", Material = Enum.Material.Neon }))
	local fire = Instance.new("Fire")
	fire.Size = 18
	fire.Heat = 20
	fire.Parent = crater
	local smoke = Instance.new("Smoke")
	smoke.RiseVelocity = 12
	smoke.Size = 30
	smoke.Color = rgb(60, 55, 55)
	smoke.Opacity = 0.25
	smoke.Parent = crater
	local glow = Instance.new("PointLight")
	glow.Color = rgb(255, 120, 40)
	glow.Range = 40
	glow.Brightness = 1.5
	glow.Parent = crater
	block(V, 50)
	-- lava pools (hurt on foot) + lava cracks
	for k = 0, 5 do
		local p = z.Center + polar(rng:NextNumber(70, z.Radius - 60), k * 60 + rng:NextNumber(-12, 12))
		if not isBlocked(p, 14) then
			local r = rng:NextNumber(8, 14)
			local pool = Cyl(f, p + Vector3.new(0, 0.12, 0), 0.3, r * 2, rgb(255, 100, 20), decorOpts({ Name = "LavaPool", Material = Enum.Material.CrackedLava }))
			local l = Instance.new("PointLight")
			l.Color = rgb(255, 110, 30)
			l.Range = 20
			l.Brightness = 0.9
			l.Parent = pool
			table.insert(lavaPools, { P = flat(p), R = r })
			block(p, r + 2)
		end
	end
	for _ = 1, 30 do
		local p = z.Center + polar(rng:NextNumber(15, z.Radius - 10), rng:NextNumber(0, 360))
		local len = rng:NextNumber(8, 22)
		P(f, Vector3.new(0.8, 0.1, len), CFrame.new(p + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rgb(255, 110, 20), decorOpts({ Name = "LavaCrack", Material = Enum.Material.Neon }))
	end
	-- obsidian spikes (solid) + breakable rock piles
	for _ = 1, 16 do
		local p = z.Center + polar(rng:NextNumber(25, z.Radius - 18), rng:NextNumber(0, 360))
		if not isBlocked(p, 6) then
			local h = rng:NextNumber(8, 22)
			P(f, Vector3.new(4, h, 4), CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6), 0), rgb(25, 20, 35), { Name = "Obsidian", Material = Enum.Material.Glass })
			block(p, 4)
		end
	end
	for _ = 1, 18 do
		local p = z.Center + polar(rng:NextNumber(20, z.Radius - 14), rng:NextNumber(0, 360))
		if not isBlocked(p, 5) then
			local m = newProp("RockPile")
			local b = Ball(m, p + Vector3.new(0, 1.6, 0), 4, rgb(70, 55, 50), { Name = "Rock", Material = Enum.Material.Basalt })
			m.PrimaryPart = b
			Ball(m, p + Vector3.new(2, 1.1, 1), 2.8, rgb(90, 70, 60), { Name = "Rock", Material = Enum.Material.Basalt })
			Ball(m, p + Vector3.new(0.5, 3, -0.5), 1.2, rgb(255, 110, 20), { Name = "Ember", Material = Enum.Material.Neon, CanCollide = false })
			registerBreakable(m, folders.Breakables)
			block(p, 3)
		end
	end
	for _, k in { 0, 2, 4 } do
		local ang = k * 60 + 15
		local p = z.Center + polar(z.Radius - 28, ang, ROAD_TOP)
		kicker(p, Vector3.new(-math.sin(math.rad(ang)), 0, math.cos(math.rad(ang))), 16, 22, rgb(255, 90, 20), "LavaKicker")
	end
	islets(z, 6)
end

----------------------------------------------------------------------
-- Cloud Kingdom
----------------------------------------------------------------------
local function buildCloudKingdom(z: Zone)
	local f = folder("CloudKingdom", folders.Biomes)
	local F = z.Frame
	loopRoad(z.Center, z.Radius - 28, 20, 18, rgb(255, 220, 120), "GoldLoop")
	-- golden temple near the front
	local T = F * CFrame.new(0, 0, 35)
	P(f, Vector3.new(60, 2, 40), T * CFrame.new(0, 1, 0), rgb(255, 250, 240), { Name = "TempleStep", Material = Enum.Material.Marble })
	P(f, Vector3.new(54, 1.5, 34), T * CFrame.new(0, 2.75, 0), rgb(250, 245, 230), { Name = "TempleStep", Material = Enum.Material.Marble })
	for ix = -2, 2 do
		for _, iz in { -1, 1 } do
			Cyl(f, (T * CFrame.new(ix * 11, 3.5 + 9, iz * 13)).Position, 18, 2.6, rgb(255, 252, 245), { Name = "Column", Material = Enum.Material.Marble })
		end
	end
	P(f, Vector3.new(58, 2.5, 34), T * CFrame.new(0, 22.75, 0), GOLD, { Name = "TempleRoof", Material = Enum.Material.Foil })
	Wedge(f, Vector3.new(58, 8, 17), T * CFrame.new(0, 28, 8.5) * CFrame.Angles(0, math.pi, 0), GOLD, { Name = "TempleGable", Material = Enum.Material.Foil })
	Wedge(f, Vector3.new(58, 8, 17), T * CFrame.new(0, 28, -8.5), GOLD, { Name = "TempleGable", Material = Enum.Material.Foil })
	local throne = P(f, Vector3.new(8, 6, 4), T * CFrame.new(0, 6.5, -8), GOLD, { Name = "Throne", Material = Enum.Material.Foil })
	bigBillboardText(throne, "👑 TOP CREATOR", GOLD, rgb(90, 60, 0), Vector2.new(18, 3), 7, 200)
	block(T.Position, 36)
	-- HQ tower at the back
	hqTower(f, (F * CFrame.new(0, 0, -70)).Position, z.Center + flat(-F.LookVector) * 500)
	-- rainbow arcs
	local rainbow = { rgb(255, 70, 70), rgb(255, 160, 40), rgb(255, 230, 60), rgb(80, 220, 90), rgb(70, 160, 255), rgb(160, 90, 255) }
	for side = -1, 1, 2 do
		local center = F * CFrame.new(side * 90, 0, -10) * CFrame.Angles(0, math.pi / 2, 0)
		for i, col in rainbow do
			local R = 30 - i * 1.2
			local segs = 14
			for s = 0, segs - 1 do
				local a = math.pi * (s + 0.5) / segs
				local cf = center * CFrame.new(R * math.cos(a), R * math.sin(a), 0) * CFrame.Angles(0, 0, a + math.pi / 2)
				P(f, Vector3.new(math.pi * R / segs + 0.3, 1.2, 1.2), cf, col, decorOpts({ Name = "Rainbow", Material = Enum.Material.Neon }))
			end
		end
	end
	-- fluffy cloud bushes (breakable) + gold lamps
	for _ = 1, 26 do
		local p = z.Center + polar(rng:NextNumber(20, z.Radius - 14), rng:NextNumber(0, 360))
		if not isBlocked(p, 6) then
			local m = newProp("CloudBush")
			local b = Ball(m, p + Vector3.new(0, 2.5, 0), 6, WHITE, { Name = "Puff", Material = Enum.Material.SmoothPlastic })
			m.PrimaryPart = b
			Ball(m, p + Vector3.new(2.6, 2, 1), 4.4, rgb(250, 250, 255), { Name = "Puff" })
			Ball(m, p + Vector3.new(-2.4, 2.2, -0.8), 4.8, rgb(248, 248, 255), { Name = "Puff" })
			registerBreakable(m, folders.Breakables)
			block(p, 5)
		end
	end
	for k = 0, 9 do
		local ang = k * 36
		lamp(z.Center + polar(z.Radius - 14, ang), -polar(1, ang), k % 2 == 0, GOLD)
	end
	islets(z, 6)
end

----------------------------------------------------------------------
-- Lighting / sky
----------------------------------------------------------------------
local function findOrCreate(className: string, parent: Instance): any
	local inst = parent:FindFirstChildOfClass(className)
	if not inst then
		inst = Instance.new(className)
		inst.Parent = parent
	end
	return inst
end

local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2
	Lighting.Ambient = rgb(95, 95, 110)
	Lighting.OutdoorAmbient = rgb(135, 135, 155)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0.25
	Lighting.ExposureCompensation = -0.15
	pcall(function()
		Lighting.ShadowSoftness = 0.3
	end)

	-- airy sky: light blue haze far away, islands stay crisp up close
	local atm = findOrCreate("Atmosphere", Lighting)
	atm.Density = 0.22
	atm.Offset = 0.05
	atm.Color = rgb(190, 215, 255)
	atm.Decay = rgb(140, 175, 235)
	atm.Glare = 0.15
	atm.Haze = 1.4

	local cc = findOrCreate("ColorCorrectionEffect", Lighting)
	cc.Saturation = 0.15
	cc.Contrast = 0.04
	cc.Brightness = 0
	cc.TintColor = rgb(250, 252, 255)

	local bloom = findOrCreate("BloomEffect", Lighting)
	bloom.Intensity = 0.25
	bloom.Size = 14
	bloom.Threshold = 2

	local rays = findOrCreate("SunRaysEffect", Lighting)
	rays.Intensity = 0.03
	rays.Spread = 0.8

	pcall(function()
		local clouds = findOrCreate("Clouds", Workspace.Terrain)
		clouds.Cover = 0.45
		clouds.Density = 0.6
		clouds.Color = rgb(255, 255, 255)
	end)
end

-- the sea of clouds far below the islands
local function buildCloudSea()
	local f = folders.Clouds
	for gx = -2, 2 do
		for gz = -2, 2 do
			P(f, Vector3.new(2048, 4, 2048), CFrame.new(gx * 2040, -170, gz * 2040), rgb(245, 248, 255), decorOpts({ Name = "CloudSea", Transparency = 0.1, CastShadow = false }))
		end
	end
	for _ = 1, 70 do
		local pos = Vector3.new(rng:NextNumber(-1800, 1800), rng:NextNumber(-150, -70), rng:NextNumber(-1800, 1800))
		cloudPuff(pos, rng:NextNumber(1.2, 2.6))
	end
	for _ = 1, 25 do
		local pos = Vector3.new(rng:NextNumber(-1800, 1800), rng:NextNumber(90, 180), rng:NextNumber(-1800, 1800))
		cloudPuff(pos, rng:NextNumber(1.5, 3))
	end
end

----------------------------------------------------------------------
-- Zones setup + build
----------------------------------------------------------------------
local function setupZones()
	for _, def in ISLAND_DEFS do
		local center = if def.Dist == 0 then Vector3.zero else polar(def.Dist, def.Angle)
		local z: Zone = {
			Id = def.Id,
			Name = def.Name,
			MinLevel = def.MinLevel,
			Center = center,
			Radius = def.Radius,
			Color = def.Color,
			Biome = def.Biome,
			From = def.From,
			InDir = Vector3.new(0, 0, 1),
			Frame = CFrame.new(center),
			GateBack = nil,
		}
		table.insert(zones, z)
		zoneById[z.Id] = z
	end
	for _, z in zones do
		if z.From then
			local parent = zoneById[z.From]
			z.InDir = flat(parent.Center - z.Center).Unit
			z.Frame = CFrame.lookAt(z.Center, z.Center - z.InDir) -- local +Z = InDir
		end
	end
end

local function publishZones(map: Instance)
	local zf = folder("Zones", map)
	for _, z in zones do
		local c = Instance.new("Configuration")
		c.Name = z.Id
		c:SetAttribute("DisplayName", z.Name)
		c:SetAttribute("MinLevel", z.MinLevel)
		c:SetAttribute("Center", z.Center)
		c:SetAttribute("Radius", z.Radius)
		c:SetAttribute("Color", z.Color)
		c.Parent = zf
	end
end

local function buildWorld()
	local old = Workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end
	local oldPlots = Workspace:FindFirstChild("Plots")
	if oldPlots then
		oldPlots:Destroy()
	end
	local bp = Workspace:FindFirstChild("Baseplate")
	if bp then
		bp:Destroy()
	end
	-- FallenPartsDestroyHeight can't be written from a game script (needs PluginOrOpenCloud);
	-- it's set in default.project.json. Try anyway in case the capability is available.
	if Workspace.FallenPartsDestroyHeight ~= FALLEN_HEIGHT then
		pcall(function()
			Workspace.FallenPartsDestroyHeight = FALLEN_HEIGHT
		end)
	end

	setupCollisionGroups()
	setupZones()

	local map = Instance.new("Folder")
	map.Name = "Map"
	for _, n in { "Islands", "Bridges", "Gates", "Roads", "Sidewalks", "Markings", "Plaza", "Shop", "Arena", "Biomes", "Buildings", "Props", "Breakables", "Ramps", "Barrels", "Clouds" } do
		folders[n] = folder(n, map)
	end
	plotsFolder = Instance.new("Folder")
	;(plotsFolder :: Folder).Name = "Plots"

	-- island bodies with fence openings towards every bridge
	for _, z in zones do
		local openings = {}
		for _, o in zones do
			if o.From == z.Id then
				table.insert(openings, flat(o.Center - z.Center).Unit)
			end
		end
		if z.From then
			table.insert(openings, z.InDir)
		end
		islandBody(z, openings)
	end

	-- content (hub first: plots must exist before other placement checks)
	buildHub(zoneById.hub)
	buildPlaza()
	buildShop(zoneById.shop)
	buildArena(zoneById.arena)
	buildDesert(zoneById.desert)
	buildFrost(zoneById.frost)
	buildLava(zoneById.lava)
	buildCloudKingdom(zoneById.cloud)

	for _, z in zones do
		if z.From then
			bridge(zoneById[z.From], z)
		end
	end

	buildDashes()
	buildCloudSea()

	-- crate spawn points: hub roads (like before) ...
	for _, seg in roadSegments do
		if seg.Kind == "Ring" or seg.Kind == "Avenue" then
			local dir = seg.B - seg.A
			local len = dir.Magnitude
			local u = dir.Unit
			local perp = Vector3.new(-u.Z, 0, u.X)
			local step = 26
			local d = step / 2
			while d < len do
				local p = seg.A + u * d + perp * rng:NextNumber(-seg.W / 2 + 4, seg.W / 2 - 4)
				p = Vector3.new(p.X, ROAD_TOP, p.Z)
				if flat(p).Magnitude > PLAZA_RADIUS + 6 and flat(p).Magnitude < HUB_RADIUS - 10 and not isInsidePlot(p, 6) and not nearAny(p, rampSpots, 16) and not nearAny(p, barrelSpots, 8) then
					table.insert(crateSpawnPoints, p)
				end
				d += step
			end
		end
	end
	-- ... plus open ground on every other island
	for _, z in zones do
		if z.Id ~= "hub" then
			local want = math.floor(z.Radius / 9)
			local tries = 0
			local got = 0
			while got < want and tries < want * 12 do
				tries += 1
				local p = z.Center + polar(rng:NextNumber(15, z.Radius - 14), rng:NextNumber(0, 360), ROAD_TOP)
				if not isBlocked(p, 5) and not nearAny(p, rampSpots, 14) then
					table.insert(crateSpawnPoints, p)
					got += 1
					if z.MinLevel <= 1 then
						table.insert(extraRandomPoints, p)
					end
				end
			end
		end
	end

	-- random road point pool: ungated roads only (hub rings + avenues + market loop + hub<->market bridge)
	for _, seg in roadSegments do
		if seg.Kind == "Ring" or seg.Kind == "Avenue" or seg.Kind == "MarketLoop" or (seg.Kind == "Bridge" and seg.To == "shop") then
			local len = (seg.B - seg.A).Magnitude
			randomRoadTotal += len
			table.insert(randomRoadSegs, { Seg = seg, Cum = randomRoadTotal })
		end
	end

	publishZones(map)
	setupLighting()

	map.Parent = Workspace
	;(plotsFolder :: Folder).Parent = Workspace
	built = true
	print(string.format("[MapService] built sky islands: %d parts, %d islands, %d plots, %d crate spawn points, %d breakables", partCount, #zones, #plotModels, #crateSpawnPoints, #breakables))
end

----------------------------------------------------------------------
-- Zone queries
----------------------------------------------------------------------
local function zoneAt(pos: Vector3): Zone?
	if pos.Y < -40 then
		return nil
	end
	local fp = flat(pos)
	for _, z in zones do
		if (fp - flat(z.Center)).Magnitude <= z.Radius + 2 then
			return z
		end
	end
	return nil
end

local function playerLevel(player: Player): number?
	local lv = player:GetAttribute("Level")
	if type(lv) == "number" then
		return lv
	end
	return nil
end

local function canEnter(player: Player, z: Zone): boolean
	local lv = playerLevel(player)
	if lv == nil then
		return true -- level system not running yet -> everything open
	end
	return lv >= z.MinLevel
end

----------------------------------------------------------------------
-- Runtime: level gates, void rescue, lava, breakables
----------------------------------------------------------------------
local lastNotify: { [Player]: number } = {}
local lavaTick: { [Player]: number } = {}

local function notify(player: Player, text: string, color: Color3?)
	local now = os.clock()
	if (lastNotify[player] or 0) + 2.5 > now then
		return
	end
	lastNotify[player] = now
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, 3)
	end)
end

local function moveCharacterOrVehicle(player: Player, char: Model, hum: Humanoid, target: CFrame)
	local veh = vehicleOf(hum.SeatPart)
	if veh then
		veh:PivotTo(target + Vector3.new(0, 2, 0))
		for _, d in veh:GetDescendants() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end
	else
		char:PivotTo(target)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

local function zoneStep()
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not (char and hum and root) or hum.Health <= 0 then
			continue
		end
		local pos = root.Position
		-- fell off an island: back to the spawn plaza (cars are handled by VehicleService)
		if pos.Y < VOID_RESCUE_Y and not hum.SeatPart then
			char:PivotTo(plazaCFrame)
			root.AssemblyLinearVelocity = Vector3.zero
			notify(player, "☁️ You fell off the island! Back to Creator Island.", rgb(140, 200, 255))
			continue
		end
		local z = zoneAt(pos)
		if z and z.GateBack and not canEnter(player, z) then
			moveCharacterOrVehicle(player, char, hum, z.GateBack)
			-- UI (ZoneLock popup) + Sounds listen to these attributes
			player:SetAttribute("ZoneLockedName", z.Name)
			player:SetAttribute("ZoneLockedLevel", z.MinLevel)
			player:SetAttribute("ZoneLocked", z.Name)
			task.delay(1.5, function()
				if player.Parent and player:GetAttribute("ZoneLocked") == z.Name then
					player:SetAttribute("ZoneLocked", nil)
				end
			end)
			continue
		end
		-- lava hurts on foot
		if z and z.Biome == "lava" and not hum.SeatPart and pos.Y < 8 then
			local fp = flat(pos)
			for _, pool in lavaPools do
				if (fp - pool.P).Magnitude < pool.R then
					local now = os.clock()
					if (lavaTick[player] or 0) + 0.5 <= now then
						lavaTick[player] = now
						hum:TakeDamage(12)
						root.AssemblyLinearVelocity = Vector3.new(0, 45, 0)
					end
					break
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Service lifecycle + API
----------------------------------------------------------------------
function MapService:Init()
	if built then
		return
	end
	local ok, err = pcall(buildWorld)
	if not ok then
		warn("[MapService] map build failed: " .. tostring(err))
		built = true
	end
end

function MapService:Start()
	local function onPlayer(player: Player)
		if player.Character then
			task.spawn(hookCharacter, player.Character)
		end
		player.CharacterAdded:Connect(function(char)
			task.spawn(hookCharacter, char)
		end)
	end
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(p)
		lastNotify[p] = nil
		lavaTick[p] = nil
	end)
	watchVehicles()
	Workspace.ChildAdded:Connect(function(c)
		if c.Name == "Vehicles" then
			task.defer(watchVehicles)
		end
	end)
	RunService.Heartbeat:Connect(breakStep)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local ok, err = pcall(zoneStep)
			if not ok then
				warn("[MapService] zone step: " .. tostring(err))
			end
		end
	end)
end

function MapService.GetPlotModels(...: any): { Model }
	return table.clone(plotModels)
end

function MapService.GetCrateSpawnPoints(...: any): { Vector3 }
	return table.clone(crateSpawnPoints)
end

function MapService.GetRandomRoadPoint(...: any): Vector3
	if randomRoadTotal <= 0 then
		return Vector3.new(0, ROAD_TOP, 100)
	end
	local fallback: Vector3? = nil
	for _ = 1, 25 do
		local x = math.random() * randomRoadTotal
		local chosen = randomRoadSegs[#randomRoadSegs].Seg
		for _, e in randomRoadSegs do
			if x <= e.Cum then
				chosen = e.Seg
				break
			end
		end
		local dir = chosen.B - chosen.A
		local u = dir.Unit
		local perp = Vector3.new(-u.Z, 0, u.X)
		local p = chosen.A + dir * math.random() + perp * ((math.random() - 0.5) * chosen.W * 0.5)
		p = Vector3.new(p.X, ROAD_TOP, p.Z)
		fallback = p
		if flat(p).Magnitude > PLAZA_RADIUS + 6 and not isInsidePlot(p, 6) and not nearAny(p, rampSpots, 16) then
			return p
		end
	end
	return fallback or Vector3.new(0, ROAD_TOP, 100)
end

function MapService.GetPlazaCFrame(...: any): CFrame
	return plazaCFrame
end

-- extra helper: Base CFrame of plot index (local +Z faces the plaza)
function MapService.GetPlotCFrame(a: any, b: any): CFrame?
	local idx = if a == MapService then b else a
	return plotCFrames[idx]
end

local function publicZone(z: Zone)
	return { Id = z.Id, Name = z.Name, MinLevel = z.MinLevel, Center = z.Center, Radius = z.Radius, Color = z.Color }
end

function MapService.GetZones(...: any): { any }
	local out = {}
	for _, z in zones do
		table.insert(out, publicZone(z))
	end
	return out
end

function MapService.GetZoneAt(a: any, b: any): any
	local pos = if a == MapService then b else a
	if typeof(pos) ~= "Vector3" then
		return nil
	end
	local z = zoneAt(pos)
	return z and publicZone(z)
end

function MapService.CanEnter(a: any, b: any, c: any): boolean
	local player, zoneId = a, b
	if a == MapService then
		player, zoneId = b, c
	end
	local z = zoneById[zoneId]
	if not z or typeof(player) ~= "Instance" or not player:IsA("Player") then
		return true
	end
	return canEnter(player, z)
end

function MapService.GetArenaInfo(...: any): any
	return arenaInfo
end

return MapService
