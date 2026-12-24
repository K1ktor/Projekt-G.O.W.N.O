-- MapService (map / islands / lighting)
-- Builds the whole SKY-ISLAND world from code at Init. Everything floats above a sea of clouds:
--   * Creator Island (hub, centre): spawn plaza with the CRATE MARKET (mega store, display pedestals)
--     ringed by the global leaderboards, 8 player plots, ring roads, avenues.
--   * PvP Arena (lvl 5): colosseum with two summoning pads for influencer battles.
--   * Neon Desert (lvl 10): stunt park, mesas, cacti, kickers.
--   * Frost Peaks (lvl 20): pines, ice lake, ski jump.
--   * Lava Rift (lvl 35): volcano, lava pools (hurt on foot).
--   * Cloud Kingdom (lvl 50): golden temple + VIRALO HQ tower.
--   * Viral Run (north of the hub): run track with loot and a hater wave, built by ViralRunService.
-- Islands are linked by wide drivable bridges. Gated islands have a level gate at the bridge end.
-- All walkable island tops sit at world Y = 0 (roads at 0.3), so other services can keep assuming a
-- flat ground at Y ~ 0. Falling into the void rescues players back to the spawn plaza.
--
-- Level gating contract: player:GetAttribute("Level") (integer, set by the level system).
-- One rebirth (attribute "Rebirths") opens every gate for good: Config.PlayerFameUnlocked.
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
--   MapService.GetRandomRoadPoint() -> Vector3     -- random road point on the ungated hub island
--   MapService.GetPlazaCFrame() -> CFrame          -- safe standing CFrame above the hub SpawnLocation
--   MapService.GetPlotCFrame(index) -> CFrame?     -- Base CFrame of plot <index>
--   MapService.GetZones() -> {Zone}                -- {Id, Name, MinLevel, Center, Radius, Color}
--   MapService.GetZoneAt(position) -> Zone?        -- island under that XZ position (nil on bridges / void)
--   MapService.CanEnter(player, zoneId) -> boolean
--   MapService.GetArenaInfo() -> {Center: CFrame, Radius: number, PadA: CFrame, PadB: CFrame, Floor: BasePart}
--
-- Plot geometry: 8 plots on Creator Island, 4 north / 4 south of the boulevard (Z = 0),
--   centres X = -580, -218, 218, 580, Z = +-108. Base = 144x1x126, local +Z faces the boulevard.
--   (2026-12-19: the player base is 1.5x bigger, BasePlan.Scale; wings reach 54 studs beyond the plot
--   sides and the back deck 42 studs behind it, watchtowers stick out ~8 more.)
--   Base top surface at world Y = 1.0. No starting perimeter walls (low cyber boundary curb only).
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ModelLibrary = require(ReplicatedStorage.Shared.Models.ModelLibrary)
local ViralRunPlan = require(ReplicatedStorage.Shared.ViralRunPlan)
local okCrateLib, CrateModels = pcall(function()
	return require(ReplicatedStorage.Shared.CrateModels)
end)
if not okCrateLib then
	warn("[MapService] CrateModels unavailable: " .. tostring(CrateModels))
	CrateModels = nil
end

local MapService = {}

----------------------------------------------------------------------
-- Layout constants
----------------------------------------------------------------------
local PLOT_COUNT = 8
local PLOT_W = 144
local PLOT_D = 126
local PLOT_HALF_X = PLOT_W / 2
local PLOT_HALF_Z = PLOT_D / 2
local BASE_Y = 0.5 -- Base center Y (Base spans 0..1)

local HUB_HALF_X = 900 -- Creator Island is a 1800 x 680 rounded rectangle
local HUB_HALF_Z = 340
local PLAZA_RADIUS = 75 -- (only used to keep lane dashes off the middle of the boulevard)
local BOULEVARD_W = 44 -- the straight "drag strip" along Z = 0 that crosses all east/west islands
local LOOP_HX = 780 -- hub outer loop (rounded rectangle)
local LOOP_HZ = 255
local AVE_X = 390 -- the two hub cross streets (and the market / arena bridges) at X = -AVE_X / +AVE_X
local LOOP_R = 120 -- wide corner radius so cars can take it fast
local LOOP_W = 36
local CROSS_W = 36
local DRIVE_W = 24
local ROAD_TOP = 0.3
local SIDEWALK_TOP = 0.2
local SIDEWALK_EXTRA = 6
local BRIDGE_W = 44

local VOID_RESCUE_Y = -110
local FALLEN_HEIGHT = -260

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
-- Islands (zones). Every island is an axis-aligned rounded rectangle (Center + HalfX/HalfZ).
-- `From` = island the bridge comes from. Bridges are straight and run along the X or Z axis.
----------------------------------------------------------------------
export type Zone = {
	Id: string,
	Name: string,
	MinLevel: number,
	Center: Vector3,
	HalfX: number,
	HalfZ: number,
	Radius: number, -- max(HalfX, HalfZ), kept for older callers
	Color: Color3,
	Biome: string,
	From: string?,
	InDir: Vector3, -- unit XZ vector from the centre towards the arrival bridge (+Z of the island frame)
	Frame: CFrame, -- centre at Y=0, local +Z faces the arrival bridge
	GateBack: CFrame?, -- where under-levelled players are pushed back to (on the bridge, facing away)
	Height: number, -- Y of the island top (hub = 0). Center.Y / Frame are moved to it once the map is built
}

-- Layout: one long straight "drag strip" along Z=0 runs Cloud - Frost - HUB - Desert - Lava (~5.5k studs).
-- The Crate Market stands in the middle of the hub (north of the boulevard, X = 0); Arena south (bridge at X=+AVE_X).
-- Every island floats at its own Height (hub = 0, where the plots are); bridges are smooth ramps between
-- them (cosine profile: flat at both ends, max slope ~11 deg) so cars drive up/down without snagging.
-- Builders still build every island at Y = 0; buildWorld then lifts each island's parts by its Height.
local ISLAND_DEFS = {
	{ Id = "hub", Height = 0, Name = "Creator Island", MinLevel = 0, Center = Vector3.new(0, 0, 0), Half = Vector2.new(HUB_HALF_X, HUB_HALF_Z), Color = rgb(120, 220, 120), Biome = "hub" },
	{ Id = "arena", Height = -18, Name = "PvP Arena", MinLevel = 5, Center = Vector3.new(AVE_X, 0, -850), Half = Vector2.new(300, 300), Color = rgb(255, 70, 90), Biome = "arena", From = "hub" },
	{ Id = "desert", Height = -12, Name = "Neon Desert", MinLevel = 10, Center = Vector3.new(1560, 0, 0), Half = Vector2.new(520, 380), Color = rgb(255, 170, 60), Biome = "desert", From = "hub" },
	{ Id = "frost", Height = 16, Name = "Frost Peaks", MinLevel = 20, Center = Vector3.new(-1560, 0, 0), Half = Vector2.new(520, 380), Color = rgb(130, 220, 255), Biome = "frost", From = "hub" },
	{ Id = "lava", Height = -38, Name = "Lava Rift", MinLevel = 35, Center = Vector3.new(2780, 0, 0), Half = Vector2.new(460, 340), Color = rgb(255, 80, 20), Biome = "lava", From = "desert" },
	{ Id = "cloud", Height = 44, Name = "Cloud Kingdom", MinLevel = 50, Center = Vector3.new(-2780, 0, 0), Half = Vector2.new(460, 340), Color = rgb(255, 225, 120), Biome = "cloud", From = "frost" },
	-- Viral Run: long island north of the hub. MapService builds the island, bridge and parking road;
	-- the track itself (start line at ViralRunPlan.LobbyDepth from the south edge) is ViralRunService's.
	{ Id = "viral", Height = 24, Name = "Viral Run", MinLevel = 1, Center = Vector3.new(-AVE_X, 0, HUB_HALF_Z + 200 + ViralRunPlan.IslandLength / 2), Half = Vector2.new(ViralRunPlan.IslandHalfWidth, ViralRunPlan.IslandLength / 2), Color = rgb(255, 80, 200), Biome = "viral", From = "hub" },
	-- VIP island: no bridge (no From), only the flying yacht of VipFerryService lands here
	{ Id = "vip", Height = 70, Name = "Billionaire Bay", MinLevel = 0, Center = Vector3.new(AVE_X, 0, 1000), Half = Vector2.new(170, 150), Color = rgb(255, 205, 90), Biome = "vip" },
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
local vipInfo: any = nil
local plazaCFrame = CFrame.new(0, 5, 30)
local bridgeProfiles: { any } = {} -- { A, B (flat edge points), U (unit dir), Len, HA, HB }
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

-- PLOT_BACK_EXPANSION: the player base can grow 42 studs behind the plot (PlotService Back Deck) + towers
local PLOT_BACK_EXPANSION = 50
local function isInsidePlot(p: Vector3, margin: number): boolean
	for _, cf in plotCFrames do
		local l = cf:PointToObjectSpace(Vector3.new(p.X, cf.Position.Y, p.Z))
		if math.abs(l.X) < PLOT_HALF_X + 62 + margin and l.Z < PLOT_HALF_Z + margin and l.Z > -(PLOT_HALF_Z + PLOT_BACK_EXPANSION + margin) then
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

local function distToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local l2 = ab:Dot(ab)
	if l2 < 1e-6 then
		return (p - a).Magnitude
	end
	local t = math.clamp((p - a):Dot(ab) / l2, 0, 1)
	return (p - (a + ab * t)).Magnitude
end

-- true if p is near a blocker circle or on/next to any road
local function isBlocked(p: Vector3, margin: number): boolean
	local fp = flat(p)
	for _, b in blockers do
		if (b.P - fp).Magnitude < b.R + margin then
			return true
		end
	end
	for _, seg in roadSegments do
		if seg.W > 0 and distToSegment(fp, seg.A, seg.B) < seg.W / 2 + SIDEWALK_EXTRA + margin then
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

local function road(a: Vector3, b: Vector3, width: number, kind: string, dashes: boolean, withSidewalk: boolean?, roadTop: number?, sidewalkTop: number?)
	local rTop = roadTop or ROAD_TOP
	local sTop = sidewalkTop or SIDEWALK_TOP
	if withSidewalk ~= false then
		strip(folders.Sidewalks, a, b, width + SIDEWALK_EXTRA * 2, 0.4, sTop, SIDEWALK, { Name = "Sidewalk" })
	end
	strip(folders.Roads, a, b, width, 0.5, rTop, ROAD, { Name = "Road" })
	table.insert(roadSegments, { A = flat(a), B = flat(b), W = width, Kind = kind, Dashes = dashes })
end

local function isDashSkipped(p: Vector3): boolean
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
-- Islands (rounded rectangles)
----------------------------------------------------------------------
local BIOME_TOP: { [string]: { Color: Color3, Material: Enum.Material, Rim: Color3 } } = {
	hub = { Color = GRASS, Material = Enum.Material.Grass, Rim = rgb(90, 160, 80) },
	shop = { Color = rgb(235, 215, 245), Material = Enum.Material.Pavement, Rim = rgb(190, 120, 255) },
	arena = { Color = rgb(150, 145, 160), Material = Enum.Material.Concrete, Rim = rgb(255, 70, 90) },
	desert = { Color = rgb(235, 200, 130), Material = Enum.Material.Sand, Rim = rgb(255, 150, 60) },
	frost = { Color = rgb(240, 248, 255), Material = Enum.Material.Snow, Rim = rgb(130, 220, 255) },
	lava = { Color = rgb(55, 45, 45), Material = Enum.Material.Basalt, Rim = rgb(255, 90, 20) },
	cloud = { Color = rgb(250, 250, 255), Material = Enum.Material.SmoothPlastic, Rim = GOLD },
	viral = { Color = rgb(38, 30, 62), Material = Enum.Material.Slate, Rim = rgb(255, 80, 200) },
	vip = { Color = rgb(250, 228, 178), Material = Enum.Material.Sand, Rim = rgb(64, 224, 208) },
}

-- Samples a rounded-rectangle outline (axis aligned, around `c`) every ~`step` studs.
-- Returns {P = point (y=0), T = unit tangent, N = unit outward normal}.
local function roundedRectPath(c: Vector3, hx: number, hz: number, r: number, step: number): { any }
	local out = {}
	r = math.clamp(r, 1, math.min(hx, hz) - 1)
	local function line(a: Vector3, b: Vector3, n: Vector3)
		local len = (b - a).Magnitude
		local cnt = math.max(1, math.floor(len / step + 0.5))
		local t = (b - a).Unit
		for i = 0, cnt - 1 do
			table.insert(out, { P = a + t * (len * (i + 0.5) / cnt), T = t, N = n, Len = len / cnt })
		end
	end
	local function arc(center: Vector3, a0: number, a1: number)
		local len = math.rad(math.abs(a1 - a0)) * r
		local cnt = math.max(2, math.floor(len / step + 0.5))
		for i = 0, cnt - 1 do
			local a = a0 + (a1 - a0) * (i + 0.5) / cnt
			local n = polar(1, a)
			local t = if a1 > a0 then Vector3.new(-n.Z, 0, n.X) else Vector3.new(n.Z, 0, -n.X)
			table.insert(out, { P = center + n * r, T = t, N = n, Len = len / cnt })
		end
	end
	local x0, x1, z0, z1 = c.X - hx, c.X + hx, c.Z - hz, c.Z + hz
	-- counter-clockwise when seen from above with polar(): +X -> +Z
	line(Vector3.new(x1, 0, z0 + r), Vector3.new(x1, 0, z1 - r), Vector3.new(1, 0, 0))
	arc(Vector3.new(x1 - r, 0, z1 - r), 0, 90)
	line(Vector3.new(x1 - r, 0, z1), Vector3.new(x0 + r, 0, z1), Vector3.new(0, 0, 1))
	arc(Vector3.new(x0 + r, 0, z1 - r), 90, 180)
	line(Vector3.new(x0, 0, z1 - r), Vector3.new(x0, 0, z0 + r), Vector3.new(-1, 0, 0))
	arc(Vector3.new(x0 + r, 0, z0 + r), 180, 270)
	line(Vector3.new(x0 + r, 0, z0), Vector3.new(x1 - r, 0, z0), Vector3.new(0, 0, -1))
	arc(Vector3.new(x1 - r, 0, z0 + r), 270, 360)
	return out
end

-- Rounded-rectangle loop road: long straights + wide gentle corners made of short strips.
local function loopRoadRect(c: Vector3, hx: number, hz: number, r: number, width: number, color: Color3, kind: string, dashes: boolean)
	local path = roundedRectPath(c, hx, hz, r, 14)
	for i, s in path do
		local half = s.T * (s.Len / 2 + 0.8)
		local isStraight = s.Len > 13.9 and math.abs(s.T.X) + math.abs(s.T.Z) > 0.999 and (math.abs(s.T.X) > 0.999 or math.abs(s.T.Z) > 0.999)
		-- Alternate top height by 0.005 studs between adjacent curve segments to avoid coplanar z-fighting.
		local topY = if i % 2 == 0 then ROAD_TOP - 0.015 else ROAD_TOP - 0.010
		strip(folders.Roads, s.P - half, s.P + half, width, 0.5, topY, color, { Name = "Road" })
		table.insert(roadSegments, { A = flat(s.P - half), B = flat(s.P + half), W = width, Kind = kind, Dashes = dashes and isStraight and false })
	end
	-- dashes on the straights only (one long segment per side, so markings are evenly spaced)
	if dashes then
		local x0, x1, z0, z1 = c.X - hx, c.X + hx, c.Z - hz, c.Z + hz
		for _, seg in {
			{ Vector3.new(x1, 0, z0 + r), Vector3.new(x1, 0, z1 - r) },
			{ Vector3.new(x1 - r, 0, z1), Vector3.new(x0 + r, 0, z1) },
			{ Vector3.new(x0, 0, z1 - r), Vector3.new(x0, 0, z0 + r) },
			{ Vector3.new(x0 + r, 0, z0), Vector3.new(x1 - r, 0, z0) },
		} do
			table.insert(roadSegments, { A = seg[1], B = seg[2], W = 0, Kind = "DashOnly", Dashes = true })
		end
	end
end

local function randPoint(z: Zone, margin: number): Vector3
	return z.Center + Vector3.new(rng:NextNumber(-z.HalfX + margin, z.HalfX - margin), 0, rng:NextNumber(-z.HalfZ + margin, z.HalfZ - margin))
end

local CORNER_R = 90

-- floating island body: rounded-rect top (top at Y=0), stepped rocky underside, hanging rocks,
-- neon rim and an edge fence with gaps where bridges arrive (`openings` = points on the edge)
local function islandBody(z: Zone, openings: { Vector3 })
	local f = folder("Island_" .. z.Id, folders.Islands)
	local style = BIOME_TOP[z.Biome] or BIOME_TOP.hub
	local c = z.Center
	local hx, hz = z.HalfX, z.HalfZ
	local r = CORNER_R
	local function roundedSlab(shx: number, shz: number, sr: number, y: number, h: number, color: Color3, mat: Enum.Material, name: string, opts: { [string]: any }?)
		local o = opts or {}
		local function op()
			local t = table.clone(o)
			t.Name = name
			t.Material = mat
			return t
		end
		-- a part can't be longer than 2048 studs: long islands (Viral Run) are cut into pieces along Z
		local function slab(w: number, dy: number, len: number)
			local n = math.ceil(len / 2000)
			for k = 1, n do
				P(f, Vector3.new(w, h, len / n), CFrame.new(c + Vector3.new(0, y + dy, len * ((k - 0.5) / n - 0.5))), color, op())
			end
		end
		slab(shx * 2 - sr * 2, 0, shz * 2)
		slab(shx * 2, 0.01, shz * 2 - sr * 2)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				Cyl(f, c + Vector3.new(sx * (shx - sr), y + 0.005, sz * (shz - sr)), h, sr * 2, color, op())
			end
		end
	end
	roundedSlab(hx, hz, r, -2, 4, style.Color, style.Material, "Top")
	-- Sci-fi hover platform look (art direction "Hover Platformy Sci-Fi"): a metal hull rim under the
	-- top, stepped metal underside with neon seams, thruster pods and a glowing anti-grav core.
	local HULL = rgb(58, 62, 78)
	local HULL2 = rgb(42, 45, 58)
	roundedSlab(hx + 1.5, hz + 1.5, r + 1.5, -6, 4, HULL, Enum.Material.Metal, "Hull", { CanQuery = false })
	for k = 1, 4 do
		local frac = 1 - k * 0.17
		local h = 10
		local y = -8 - (k - 1) * 11 - h / 2
		local shx, shz, sr = math.max(24, hx * frac), math.max(24, hz * frac), math.max(10, r * frac)
		roundedSlab(shx, shz, sr, y, h, if k % 2 == 0 then HULL else HULL2, if k % 2 == 0 then Enum.Material.Metal else Enum.Material.DiamondPlate, "Underside", { CanQuery = false, CanCollide = false })
		-- neon seam just outside each step
		for _, s2 in roundedRectPath(c, shx + 0.4, shz + 0.4, sr + 0.4, 40) do
			P(f, Vector3.new(0.6, 0.6, s2.Len + 0.3), CFrame.lookAt(s2.P + Vector3.new(0, y + h / 2 - 0.5, 0), s2.P + Vector3.new(0, y + h / 2 - 0.5, 0) + s2.T), style.Rim, decorOpts({ Name = "HullSeam", Material = Enum.Material.Neon }))
		end
	end
	-- anti-grav engine + crystal core (inspired by SkyIslandKit)
	local coreY = -8 - 4 * 11 - 10
	local coreD = math.max(30, math.min(hx, hz) * 0.5)
	Cyl(f, c + Vector3.new(0, coreY + 6, 0), 8, coreD + 10, HULL2, decorOpts({ Name = "CoreHousing", Material = Enum.Material.Metal }))
	Cyl(f, c + Vector3.new(0, coreY + 2, 0), 1.4, coreD + 13, style.Rim, decorOpts({ Name = "EngineRingNeon", Material = Enum.Material.Neon }))
	Cyl(f, c + Vector3.new(0, coreY + 1.8, 0), 1.6, coreD + 6, HULL, decorOpts({ Name = "EngineRingPlate", Material = Enum.Material.Metal }))
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local strutPos = c + Vector3.new(math.cos(a) * coreD * 0.36, coreY - coreD * 0.16, math.sin(a) * coreD * 0.36)
		P(f, Vector3.new(2.4, coreD * 0.45, 2.4), CFrame.new(strutPos) * CFrame.Angles(math.sin(a) * 0.52, 0, -math.cos(a) * 0.52), rgb(120, 130, 150), decorOpts({ Name = "EngineStrut", Material = Enum.Material.Metal }))
	end
	local crystalS = coreD * 0.62
	local crystalCenter = c + Vector3.new(0, coreY - 6 - crystalS * 0.45, 0)
	local core = P(f, Vector3.new(crystalS, crystalS, crystalS), CFrame.new(crystalCenter) * CFrame.Angles(math.rad(45), 0, math.rad(35.26)), style.Rim, decorOpts({ Name = "AntiGravCore", Material = Enum.Material.Neon, Transparency = 0.05 }))
	Ball(f, crystalCenter, crystalS * 1.45, style.Rim, decorOpts({ Name = "CoreAura", Material = Enum.Material.ForceField, Transparency = 0.72 }))
	P(f, Vector3.new(1, crystalS * 2.1, crystalS * 2.1), CFrame.new(crystalCenter) * CFrame.Angles(0, 0, math.rad(80)), WHITE:Lerp(style.Rim, 0.5), decorOpts({ Name = "CoreHaloRing", Material = Enum.Material.Neon, Shape = Enum.PartType.Cylinder }))
	P(f, Vector3.new(crystalS * 0.32, crystalS * 1.1, crystalS * 0.32), CFrame.new(crystalCenter - Vector3.new(0, crystalS * 0.85, 0)) * CFrame.Angles(0, math.rad(45), 0), WHITE:Lerp(style.Rim, 0.35), decorOpts({ Name = "CoreTip", Material = Enum.Material.Neon }))
	local coreLight = Instance.new("PointLight")
	coreLight.Color = style.Rim
	coreLight.Range = 75
	coreLight.Brightness = 2.2
	coreLight.Parent = core
	local beam = Instance.new("ParticleEmitter")
	beam.Rate = 12
	beam.Lifetime = NumberRange.new(2, 3)
	beam.Speed = NumberRange.new(-25, -15)
	beam.EmissionDirection = Enum.NormalId.Top
	beam.SpreadAngle = Vector2.new(10, 10)
	beam.LightEmission = 1
	beam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 1) })
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	beam.Color = ColorSequence.new(style.Rim)
	beam.Parent = core
	-- thruster pods near the corners / along the long sides
	local pods = {}
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(pods, c + Vector3.new(sx * (hx - r * 0.9), 0, sz * (hz - r * 0.9)))
			-- sci-fi corner pylons straddling the outer metal hull rim
			local cp = c + Vector3.new(sx * (hx - r * 0.29 + 1.5), 0, sz * (hz - r * 0.29 + 1.5))
			local rot = CFrame.Angles(0, math.atan2(-sx, -sz), 0)
			P(f, Vector3.new(4.6, 11, 4.6), CFrame.new(cp + Vector3.new(0, -1.5, 0)) * rot, HULL2, { Name = "CornerPylon", Material = Enum.Material.Metal })
			P(f, Vector3.new(3.2, 1.8, 3.2), CFrame.new(cp + Vector3.new(0, 4.9, 0)) * rot * CFrame.Angles(0, math.rad(45), 0), style.Rim, decorOpts({ Name = "CornerCap", Material = Enum.Material.Neon }))
		end
		if hx > 400 then
			for _, sz in { -1, 1 } do
				table.insert(pods, c + Vector3.new(sx * hx * 0.35, 0, sz * (hz - 50)))
			end
		end
	end
	for _, pp in pods do
		Cyl(f, pp + Vector3.new(0, -16, 0), 18, 16, HULL, decorOpts({ Name = "ThrusterPod", Material = Enum.Material.Metal }))
		Cyl(f, pp + Vector3.new(0, -26.5, 0), 4, 12.5, HULL2, decorOpts({ Name = "ThrusterNozzle", Material = Enum.Material.Metal }))
		Cyl(f, pp + Vector3.new(0, -28.8, 0), 1, 10.5, style.Rim, decorOpts({ Name = "ThrusterGlow", Material = Enum.Material.Neon }))
		P(f, Vector3.new(8.5, 16, 8.5), CFrame.new(pp + Vector3.new(0, -36, 0)), style.Rim, decorOpts({ Name = "ThrusterFlame", Material = Enum.Material.ForceField, Transparency = 0.15, Shape = Enum.PartType.Ball }))
		local tp = Ball(f, pp + Vector3.new(0, -29.5, 0), 1, style.Rim, decorOpts({ Name = "ThrusterFX", Transparency = 1 }))
		local jet = beam:Clone()
		jet.Rate = 18
		jet.Speed = NumberRange.new(-30, -20)
		jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 0.5) })
		jet.Lifetime = NumberRange.new(0.6, 1)
		jet.Parent = tp
	end
	-- neon light strip along the top edge of the hull
	for _, s2 in roundedRectPath(c, hx + 1.7, hz + 1.7, r + 1.7, 30) do
		P(f, Vector3.new(0.4, 0.6, s2.Len + 0.3), CFrame.lookAt(s2.P + Vector3.new(0, -4.5, 0), s2.P + Vector3.new(0, -4.5, 0) + s2.T), WHITE:Lerp(style.Rim, 0.5), decorOpts({ Name = "HullStrip", Material = Enum.Material.Neon }))
	end
	-- neon rim just under the top edge
	for _, s in roundedRectPath(c, hx + 0.6, hz + 0.6, r + 0.6, 24) do
		P(f, Vector3.new(1, 0.5, s.Len + 0.4), CFrame.lookAt(s.P + Vector3.new(0, -1.2, 0), s.P + Vector3.new(0, -1.2, 0) + s.T), style.Rim, decorOpts({ Name = "RimNeon", Material = Enum.Material.Neon }))
	end
	-- edge fence (stops cars flying off) with gaps for bridges
	for _, s in roundedRectPath(c, hx - 1.5, hz - 1.5, r - 1.5, 16) do
		local skip = false
		for _, o in openings do
			if (flat(s.P) - flat(o)).Magnitude < BRIDGE_W / 2 + 12 then
				skip = true
				break
			end
		end
		if not skip then
			local cf = CFrame.lookAt(s.P, s.P + s.T)
			P(f, Vector3.new(1.2, 2.6, s.Len + 0.2), cf * CFrame.new(0, 1.3, 0), style.Rim:Lerp(Color3.new(0, 0, 0), 0.45), { Name = "EdgeFence", Material = Enum.Material.Metal })
			P(f, Vector3.new(1.3, 0.3, s.Len + 0.2), cf * CFrame.new(0, 2.75, 0), style.Rim, decorOpts({ Name = "EdgeFenceNeon", Material = Enum.Material.Neon }))
		end
	end
	-- sci-fi portal beacons flanking every bridge entry (outside the full road + bridge walk)
	for _, o in openings do
		local onXEdge = math.abs(math.abs(o.X - c.X) - hx) < math.abs(math.abs(o.Z - c.Z) - hz)
		local tangent = if onXEdge then Vector3.new(0, 0, 1) else Vector3.new(1, 0, 0)
		local inset = if onXEdge then Vector3.new(-math.sign(o.X - c.X) * 1.5, 0, 0) else Vector3.new(0, 0, -math.sign(o.Z - c.Z) * 1.5)
		for _, side in { -1, 1 } do
			local lp = o + inset + tangent * (side * (BRIDGE_W / 2 + 7.5))
			P(f, Vector3.new(3, 3.2, 3), CFrame.new(lp + Vector3.new(0, 1.6, 0)), HULL2, { Name = "PortalPostBase", Material = Enum.Material.Metal })
			Cyl(f, lp + Vector3.new(0, 7.5, 0), 9.5, 1.4, HULL, { Name = "PortalPost", Material = Enum.Material.Metal })
			Ball(f, lp + Vector3.new(0, 13, 0), 2.8, style.Rim, decorOpts({ Name = "PortalPostOrb", Material = Enum.Material.Neon }))
		end
	end
	return f
end

-- a few small floating rocks drifting around an island (decor only)
local function islets(z: Zone, n: number)
	local style = BIOME_TOP[z.Biome] or BIOME_TOP.hub
	for _ = 1, n do
		local side = rng:NextInteger(1, 4)
		local off = rng:NextNumber(60, 160)
		local pos: Vector3
		if side == 1 then
			pos = z.Center + Vector3.new(z.HalfX + off, 0, rng:NextNumber(-z.HalfZ, z.HalfZ))
		elseif side == 2 then
			pos = z.Center + Vector3.new(-z.HalfX - off, 0, rng:NextNumber(-z.HalfZ, z.HalfZ))
		elseif side == 3 then
			pos = z.Center + Vector3.new(rng:NextNumber(-z.HalfX, z.HalfX), 0, z.HalfZ + off)
		else
			pos = z.Center + Vector3.new(rng:NextNumber(-z.HalfX, z.HalfX), 0, -z.HalfZ - off)
		end
		pos += Vector3.new(0, rng:NextNumber(-50, 40), 0)
		local s = rng:NextNumber(10, 26)
		Cyl(folders.Clouds, pos, 3, s * 1.6, style.Color, decorOpts({ Name = "IsletTop", Material = style.Material }))
		P(folders.Clouds, Vector3.new(s, s * 1.2, s), CFrame.new(pos - Vector3.new(0, s * 0.6 + 1.5, 0)) * CFrame.Angles(0, s, 0.3), ROCK, decorOpts({ Name = "IsletRock", Material = Enum.Material.Rock }))
	end
end

local function cloudPuff(pos: Vector3, scale: number)
	for _ = 1, 4 do
		local off = Vector3.new(rng:NextNumber(-1, 1) * 14, rng:NextNumber(-0.3, 0.5) * 6, rng:NextNumber(-1, 1) * 10) * scale
		Ball(folders.Clouds, pos + off, rng:NextNumber(14, 26) * scale, WHITE, decorOpts({ Name = "Cloud", Transparency = 0.15, CastShadow = false }))
	end
end

-- lamps (breakable) along both sides of a straight road a->b
local function roadLamps(a: Vector3, b: Vector3, width: number, spacing: number, color: Color3?, skipNear: { Vector3 }?)
	local d = flat(b - a)
	local len = d.Magnitude
	local u = d.Unit
	local perp = Vector3.new(-u.Z, 0, u.X)
	local k = 0
	local t = spacing / 2
	while t < len do
		local side = if k % 2 == 0 then 1 else -1
		local p = a + u * t + perp * side * (width / 2 + 4)
		if not (skipNear and nearAny(p, skipNear, width)) and not isInsidePlot(p, 4) then
			lamp(Vector3.new(p.X, SIDEWALK_TOP, p.Z), -perp * side, k % 3 == 0, color)
		end
		k += 1
		t += spacing / 2
	end
end

----------------------------------------------------------------------
-- Bridges + level gates
----------------------------------------------------------------------
local function levelGate(z: Zone, pos: Vector3, outDir: Vector3, deckAt: (number) -> CFrame)
	-- outDir points AWAY from the gated island (towards the parent)
	-- deckAt(k) = frame on the sloped deck surface k studs from the gate along outDir (local -Z = outDir)
	local cf = CFrame.lookAt(pos, pos + outDir) -- local -Z = outDir
	local g = Instance.new("Model")
	g.Name = "Gate_" .. z.Id
	local W = BRIDGE_W + 8
	local H = 24
	local col = z.Color
	local col2 = WHITE:Lerp(col, 0.45)
	local METAL_D = rgb(28, 32, 42)
	local METAL = rgb(52, 58, 72)
	local METAL_L = rgb(125, 135, 152)

	-- Flush road sill + warning chevrons (decor-only so fast cars never snag)
	P(g, Vector3.new(BRIDGE_W, 0.08, 4), deckAt(0) * CFrame.new(0, 0.03, 0), METAL, decorOpts({ Name = "GateSill", Material = Enum.Material.DiamondPlate }))
	P(g, Vector3.new(BRIDGE_W - 2, 0.1, 0.5), deckAt(2.1) * CFrame.new(0, 0.05, 0), col2, decorOpts({ Name = "SillNeon", Material = Enum.Material.Neon }))
	for k = -2, 2 do
		P(g, Vector3.new(3.6, 0.08, 1.2), deckAt(6.5) * CFrame.new(k * 7.5, 0.05, 0) * CFrame.Angles(0, math.rad(35), 0), GOLD, decorOpts({ Name = "GateChevron", Material = Enum.Material.Neon }))
	end

	for _, sx in { -1, 1 } do
		local px = sx * (W / 2)
		P(g, Vector3.new(7, 3, 7), cf * CFrame.new(px, 1.5 + ROAD_TOP, 0), METAL_D, { Name = "GatePillarBase", Material = Enum.Material.Metal })
		P(g, Vector3.new(4.4, H, 4.4), cf * CFrame.new(px, H / 2 + 1 + ROAD_TOP, 0), METAL, { Name = "GatePillar", Material = Enum.Material.Metal })
		P(g, Vector3.new(1.8, H - 4, 6.2), cf * CFrame.new(px + sx * 2.5, H / 2 + ROAD_TOP, 0), METAL_L, { Name = "GatePillarFin", Material = Enum.Material.Metal })
		P(g, Vector3.new(0.6, H - 2, 0.45), cf * CFrame.new(px - sx * 1.8, H / 2 + 1 + ROAD_TOP, -2.35), col, decorOpts({ Name = "GatePillarNeon", Material = Enum.Material.Neon }))
		P(g, Vector3.new(0.6, H - 2, 0.45), cf * CFrame.new(px - sx * 1.8, H / 2 + 1 + ROAD_TOP, 2.35), col, decorOpts({ Name = "GatePillarNeonBack", Material = Enum.Material.Neon }))
		P(g, Vector3.new(0.45, H - 6, 0.6), cf * CFrame.new(px + sx * 3.5, H / 2 + ROAD_TOP, 0), col2, decorOpts({ Name = "GatePillarNeonOuter", Material = Enum.Material.Neon }))
		P(g, Vector3.new(1.8, 2.4, 2.4), cf * CFrame.new(px - sx * 2.4, H * 0.5 + ROAD_TOP, 0), col2, decorOpts({ Name = "GateEmitter", Material = Enum.Material.Neon, Shape = Enum.PartType.Cylinder }))
		P(g, Vector3.new(5.4, 1.4, 5.4), cf * CFrame.new(px, H + 1.7 + ROAD_TOP, 0) * CFrame.Angles(0, math.rad(45), 0), col, decorOpts({ Name = "GatePillarCap", Material = Enum.Material.Neon }))
	end

	local hy = H + 5 + ROAD_TOP
	local beam = P(g, Vector3.new(W + 8, 7.2, 3.6), cf * CFrame.new(0, hy, 0), METAL_D, { Name = "GateBeam", Material = Enum.Material.Metal })
	P(g, Vector3.new(W + 8.4, 0.5, 4), cf * CFrame.new(0, hy + 3.85, 0), col, decorOpts({ Name = "HeaderFrameTop", Material = Enum.Material.Neon }))
	P(g, Vector3.new(W + 8.4, 0.5, 4), cf * CFrame.new(0, hy - 3.85, 0), col, decorOpts({ Name = "HeaderFrameBot", Material = Enum.Material.Neon }))
	for _, sx in { -1, 1 } do
		P(g, Vector3.new(5, 5, 2.6), cf * CFrame.new(sx * (W / 2 + 5.5), hy + 0.8, 0) * CFrame.Angles(0, 0, math.rad(45)), METAL, decorOpts({ Name = "HeaderWing", Material = Enum.Material.Metal }))
	end
	local text = string.format("%s\nLEVEL %d", string.upper(z.Name), z.MinLevel)
	local l1 = surfaceText(beam, Enum.NormalId.Front, text, col, rgb(14, 11, 30), 12) -- faces outDir (arrivals)
	l1.Name = "GateLabel"
	local l2 = surfaceText(beam, Enum.NormalId.Back, string.upper(z.Name), col, rgb(14, 11, 30), 12)
	l2.Name = "GateLabelInside"

	-- Holographic portal inside the arch
	P(g, Vector3.new(BRIDGE_W, 0.5, 0.5), cf * CFrame.new(0, H - 0.5 + ROAD_TOP, -0.8), col2, decorOpts({ Name = "HoloFrameTop", Material = Enum.Material.Neon }))
	for k = 1, 3 do
		P(g, Vector3.new(BRIDGE_W, 0.28, 0.25), cf * CFrame.new(0, k * (H - 1) / 4 + ROAD_TOP, -0.45), col, decorOpts({ Name = "GateScanLine", Material = Enum.Material.Neon, Transparency = 0.25 }))
	end

	-- force field: non-colliding on the server; the client makes it solid if you are under-levelled
	local field = P(g, Vector3.new(W - 4, H - 1, 0.6), cf * CFrame.new(0, (H - 1) / 2 + ROAD_TOP + 0.5, 0), col, {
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
	z.GateBack = CFrame.lookAt(pos + outDir * 22 + Vector3.new(0, 4, 0), pos + outDir * 50 + Vector3.new(0, 4, 0))
end

-- Height profile of a sloped bridge: smooth cosine ease from HA (s = 0) to HB (s = Len), so the deck
-- leaves and meets each island perfectly flat and the steepest point (middle) is pi/2 * dH / Len.
local function bridgeHeightAt(bp: any, s: number): number
	local t = math.clamp(s / bp.Len, 0, 1)
	return bp.HA + (bp.HB - bp.HA) * (1 - math.cos(math.pi * t)) / 2
end

-- Y of the walkable/drivable ground (island top or bridge deck base) under an XZ point
local function surfaceY(p: Vector3): number
	for _, z in zones do
		if math.abs(p.X - z.Center.X) <= z.HalfX + 2 and math.abs(p.Z - z.Center.Z) <= z.HalfZ + 2 then
			return z.Height
		end
	end
	for _, bp in bridgeProfiles do
		local rel = flat(p) - bp.A
		local s = rel:Dot(bp.U)
		local side = (rel - bp.U * s).Magnitude
		if s >= -2 and s <= bp.Len + 2 and side <= BRIDGE_W / 2 + 8 then
			return bridgeHeightAt(bp, s)
		end
	end
	return 0
end

-- Sloped bridge between two islands at different heights. `lane` = the X (for N/S bridges) or Z (for
-- E/W bridges) coordinate the bridge runs along. Returns the two edge points (for fence openings).
-- The deck is built from short overlapping segments that follow the cosine height profile (each
-- joint bends by only ~1-2 deg), with thick decks so cars roll over every seam without snagging.
local function bridge(fromZ: Zone, toZ: Zone, lane: number): (Vector3, Vector3)
	local dv = toZ.Center - fromZ.Center
	local alongX = math.abs(dv.X) > math.abs(dv.Z)
	local d: Vector3
	local a: Vector3
	local b: Vector3
	if alongX then
		d = Vector3.new(math.sign(dv.X), 0, 0)
		a = Vector3.new(fromZ.Center.X + d.X * fromZ.HalfX, 0, lane)
		b = Vector3.new(toZ.Center.X - d.X * toZ.HalfX, 0, lane)
	else
		d = Vector3.new(0, 0, math.sign(dv.Z))
		a = Vector3.new(lane, 0, fromZ.Center.Z + d.Z * fromZ.HalfZ)
		b = Vector3.new(lane, 0, toZ.Center.Z - d.Z * toZ.HalfZ)
	end
	local edgeA, edgeB = a, b
	local lenDeck = (edgeB - edgeA).Magnitude
	local bp = { A = flat(edgeA), B = flat(edgeB), U = d, Len = lenDeck, HA = fromZ.Height, HB = toZ.Height }
	table.insert(bridgeProfiles, bp)
	-- point on the deck centre line at distance s from edgeA, with y = profile height + dy
	local function at(s: number, dy: number?): Vector3
		return edgeA + d * s + Vector3.new(0, bridgeHeightAt(bp, s) + (dy or 0), 0)
	end
	-- frame at distance s: level sideways, pitched along the slope, local -Z = towards toZ
	local function frameAt(s: number): CFrame
		local p0 = at(s)
		local ahead = at(s + 1)
		return CFrame.lookAt(p0, ahead)
	end
	local f = folder("Bridge_" .. fromZ.Id .. "_" .. toZ.Id, folders.Bridges)
	table.insert(roadSegments, { A = flat(edgeA), B = flat(edgeB), W = BRIDGE_W, Kind = "Bridge", Dashes = false, From = fromZ.Id, To = toZ.Id })

	-- girder stubs reaching 12 studs under each island top (no underside seam at the joint)
	for _, e in { { P = edgeA, H = fromZ.Height, Dir = -d }, { P = edgeB, H = toZ.Height, Dir = d } } do
		local c = e.P + e.Dir * 6 + Vector3.new(0, e.H + ROAD_TOP - 2, 0)
		P(f, Vector3.new(BRIDGE_W + 10, 3, 12.4), CFrame.lookAt(c, c + e.Dir), rgb(58, 62, 78), { Name = "BridgeGirder", Material = Enum.Material.Metal })
	end

	-- deck segments
	local segs = math.max(4, math.ceil(lenDeck / 10))
	local segLen = lenDeck / segs
	for i = 0, segs - 1 do
		local s0, s1 = i * segLen, (i + 1) * segLen
		local p0, p1 = at(s0), at(s1)
		local len = (p1 - p0).Magnitude
		local cf = CFrame.lookAt((p0 + p1) / 2, p1)
		local over = len + 0.6 -- overlap into the neighbours so there is never a gap on a bend
		-- deck: thick slab whose top is exactly ROAD_TOP above the profile
		P(f, Vector3.new(BRIDGE_W, 2, over), cf * CFrame.new(0, ROAD_TOP - 1, 0), ROAD, { Name = "BridgeDeck", Material = Enum.Material.Asphalt })
		P(f, Vector3.new(BRIDGE_W + 10, 3, over), cf * CFrame.new(0, ROAD_TOP - 2 - 1.5, 0), rgb(58, 62, 78), { Name = "BridgeGirder", Material = Enum.Material.Metal })
		for _, sx in { -1, 1 } do
			local col = if sx < 0 then fromZ.Color else toZ.Color
			P(f, Vector3.new(5, 1, over), cf * CFrame.new(sx * (BRIDGE_W / 2 + 2.5), ROAD_TOP, 0), SIDEWALK, { Name = "BridgeWalk", Material = Enum.Material.Concrete })
			-- side barrier: solid kerb + tall glass rail, so nobody rolls off a sloped bridge
			P(f, Vector3.new(1.2, 1.6, over), cf * CFrame.new(sx * (BRIDGE_W / 2 + 4.4), ROAD_TOP + 1.3, 0), rgb(70, 75, 92), { Name = "BridgeKerb", Material = Enum.Material.Metal })
			P(f, Vector3.new(0.8, 4, over), cf * CFrame.new(sx * (BRIDGE_W / 2 + 4.6), ROAD_TOP + 2.5, 0), GLASS, { Name = "BridgeRail", Material = Enum.Material.Glass, Transparency = 0.55 })
			P(f, Vector3.new(0.5, 0.5, over), cf * CFrame.new(sx * (BRIDGE_W / 2 + 4.6), ROAD_TOP + 4.7, 0), col, decorOpts({ Name = "BridgeNeon", Material = Enum.Material.Neon }))
			P(f, Vector3.new(0.5, 0.1, over), cf * CFrame.new(sx * (BRIDGE_W / 2 - 1), ROAD_TOP + 0.05, 0), col, decorOpts({ Name = "BridgeGuide", Material = Enum.Material.Neon }))
			P(f, Vector3.new(0.4, 0.3, over), cf * CFrame.new(sx * (BRIDGE_W / 2 + 5.15), ROAD_TOP - 2.4 - 1, 0), col, decorOpts({ Name = "BridgeUnderNeon", Material = Enum.Material.Neon }))
		end
	end
	-- lane dashes: glued to the deck segments (a dash over a joint is split there, so it never floats or
	-- sinks). They live in the bridge folder, because liftIslands would move folders.Markings once more.
	do
		local s = 8
		while s < lenDeck - 4 do
			local s0, s1 = s - 3, s + 3
			for i = math.floor(s0 / segLen), math.min(segs - 1, math.ceil(s1 / segLen) - 1) do
				local a0, a1 = i * segLen, (i + 1) * segLen
				local p0, p1 = at(a0), at(a1)
				local t0, t1 = (math.max(s0, a0) - a0) / segLen, (math.min(s1, a1) - a0) / segLen
				local len = (p1 - p0).Magnitude
				local cf = CFrame.lookAt((p0 + p1) / 2, p1)
				P(f, Vector3.new(0.8, 0.1, (t1 - t0) * len), cf * CFrame.new(0, ROAD_TOP + 0.01, (0.5 - (t0 + t1) / 2) * len), DASH, decorOpts({ Name = "LaneDash" }))
			end
			s += 16
		end
	end

	local towers = math.max(2, math.floor(lenDeck / 100) + 1)
	local towerS = {}
	for i = 0, towers - 1 do
		table.insert(towerS, 20 + (lenDeck - 40) * i / (towers - 1))
	end
	for i, ts in towerS do
		local up = frameAt(ts) -- tilted with the deck, for the parts hugging its underside
		local level = CFrame.lookAt(at(ts), at(ts) + d) -- upright frame for the vertical towers
		for _, sx in { -1, 1 } do
			P(f, Vector3.new(2.5, 30, 2.5), level * CFrame.new(sx * (BRIDGE_W / 2 + 7), ROAD_TOP + 14, 0), rgb(220, 220, 230), { Name = "BridgeTower", Material = Enum.Material.Metal })
			Ball(f, (level * CFrame.new(sx * (BRIDGE_W / 2 + 7), ROAD_TOP + 29.5, 0)).Position, 2.8, if i % 2 == 0 then fromZ.Color else toZ.Color, decorOpts({ Name = "TowerLight", Material = Enum.Material.Neon }))
		end
		local keelCol = if i % 2 == 0 then fromZ.Color else toZ.Color
		P(f, Vector3.new(BRIDGE_W + 8, 3, 5), up * CFrame.new(0, -4.6, 0), rgb(70, 75, 92), decorOpts({ Name = "BridgeCross", Material = Enum.Material.Metal }))
		P(f, Vector3.new(12, 7, 8), level * CFrame.new(0, -9.5, 0), rgb(48, 52, 66), decorOpts({ Name = "HoverKeel", Material = Enum.Material.Metal }))
		for _, sx in { -1, 1 } do
			P(f, Vector3.new(5, 5, 8), level * CFrame.new(sx * 9, -7.5, 0) * CFrame.Angles(0, 0, math.rad(-sx * 30)), rgb(110, 118, 135), decorOpts({ Name = "HoverKeelWing", Material = Enum.Material.Metal }))
		end
		Cyl(f, (level * CFrame.new(0, -13.6, 0)).Position, 1.4, 11, keelCol, decorOpts({ Name = "HoverDisk", Material = Enum.Material.Neon }))
		Cyl(f, (level * CFrame.new(0, -20, 0)).Position, 12, 6, keelCol, decorOpts({ Name = "HoverBeam", Material = Enum.Material.ForceField, Transparency = 0.5 }))
	end
	for i = 1, #towerS - 1 do
		local s0, s1 = towerS[i], towerS[i + 1]
		local n = 6
		for _, sx in { -1, 1 } do
			local side = Vector3.new(d.Z, 0, -d.X) * sx * (BRIDGE_W / 2 + 7)
			local prev: Vector3? = nil
			for k = 0, n do
				local t = k / n
				local top0 = at(s0, ROAD_TOP + 28)
				local top1 = at(s1, ROAD_TOP + 28)
				local sag = 4 * t * (1 - t) * 17
				local pnt = top0:Lerp(top1, t) + side - Vector3.new(0, sag, 0)
				if prev then
					local m = (prev + pnt) / 2
					P(f, Vector3.new(0.4, 0.4, (pnt - prev).Magnitude + 0.2), CFrame.lookAt(m, pnt), toZ.Color:Lerp(WHITE, 0.3), decorOpts({ Name = "Cable", Material = Enum.Material.Neon }))
				end
				prev = pnt
			end
		end
	end
	local function endSign(atPos: Vector3, facing: Vector3, target: Zone)
		local scf = CFrame.lookAt(atPos, atPos + facing)
		local s = P(f, Vector3.new(18, 4.5, 0.6), scf * CFrame.new(BRIDGE_W / 2 + 14, 9, 0), rgb(20, 20, 30), { Name = "BridgeSign" })
		local arrow = if target.Height > (if target == toZ then fromZ.Height else toZ.Height) + 2 then "↗" elseif target.Height < (if target == toZ then fromZ.Height else toZ.Height) - 2 then "↘" else "→"
		local txt = if target.MinLevel > 1 then string.format("%s %s  (LVL %d)", arrow, string.upper(target.Name), target.MinLevel) else arrow .. " " .. string.upper(target.Name)
		surfaceText(s, Enum.NormalId.Front, txt, target.Color, nil, 14)
		P(f, Vector3.new(0.8, 9, 0.8), scf * CFrame.new(BRIDGE_W / 2 + 14, 3.5, 0.6), LAMP_POLE, { Name = "BridgeSignPole" })
	end
	endSign(edgeA - d * 20 + Vector3.new(0, fromZ.Height + ROAD_TOP, 0), -d, toZ)
	endSign(edgeB + d * 20 + Vector3.new(0, toZ.Height + ROAD_TOP, 0), d, fromZ)
	if toZ.MinLevel > 1 then
		local gateS = lenDeck - 20 -- on the deck, just outside the island edge
		levelGate(toZ, at(gateS, ROAD_TOP), -d, function(k: number): CFrame
			local i = math.floor((gateS - k) / segLen)
			local p0, p1 = at(i * segLen, ROAD_TOP), at((i + 1) * segLen, ROAD_TOP)
			local p = p0:Lerp(p1, (gateS - k) / segLen - i)
			return CFrame.lookAt(p, p + (p0 - p1))
		end)
		-- push-back spot further down the (sloped) deck, standing on the real surface
		local back, look = at(lenDeck - 42, ROAD_TOP + 4), at(lenDeck - 70, ROAD_TOP + 4)
		toZ.GateBack = CFrame.lookAt(back, Vector3.new(look.X, back.Y, look.Z))
	end
	local step = 80
	local dd = step
	while dd < lenDeck - step / 2 do
		table.insert(crateSpawnPoints, at(dd, ROAD_TOP) + Vector3.new(d.Z, 0, d.X) * rng:NextNumber(-10, 10))
		dd += step
	end
	return edgeA, edgeB
end

----------------------------------------------------------------------
-- Buildings (decor)
----------------------------------------------------------------------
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
	surfaceText(logo, Enum.NormalId.Front, "VIRALO  - 10B views served", rgb(60, 40, 0), GOLD)
	model.Parent = parent
	block(pos, 40)
end

----------------------------------------------------------------------
-- Creator Island (hub): straight boulevard + grid, plots on both sides, spawn plaza in the middle
----------------------------------------------------------------------
-- Plot layout: 4 north of the boulevard (facing -Z), 4 south (facing +Z).
local PLOT_XS = { -580, -218, 218, 580 }
local PLOT_Z = 108

local function plotCenter(i: number): (Vector3, Vector3)
	local north = i <= 4
	local x = PLOT_XS[(i - 1) % 4 + 1]
	local z = if north then PLOT_Z else -PLOT_Z
	local toRoad = Vector3.new(0, 0, if north then -1 else 1)
	return Vector3.new(x, BASE_Y, z), toRoad
end

-- Crate Market square in the middle of the hub (north of the boulevard, between the inner plots).
-- Plot wings + watchtowers reach |X| = 84, the hub loop's inner edge is Z = 237.
local MARKET_CENTER = Vector3.new(0, 0, 140) -- mega store centre; its entrance faces the boulevard (-Z)
local MARKET_SQUARE_HX = 84
local MARKET_SQUARE_Z0, MARKET_SQUARE_Z1 = 24, 234
local SPAWN_POS = Vector3.new(0, 1, 44)

local function buildPlaza()
	local f = folders.Plaza
	-- market square: one big paved floor from the boulevard sidewalk to the north loop
	local sqD = MARKET_SQUARE_Z1 - MARKET_SQUARE_Z0
	local sqC = Vector3.new(0, 0, (MARKET_SQUARE_Z0 + MARKET_SQUARE_Z1) / 2)
	P(f, Vector3.new(MARKET_SQUARE_HX * 2, 1, sqD), CFrame.new(sqC), rgb(250, 235, 215), { Name = "PlazaFloor", Material = Enum.Material.Pavement })
	P(f, Vector3.new(MARKET_SQUARE_HX * 2 + 6, 0.9, sqD + 6), CFrame.new(sqC + Vector3.new(0, -0.06, 0)), rgb(255, 120, 170), { Name = "PlazaTrim" })
	-- front signpost apron (Z = 30..60, south of plots' Z = 63..147 wing band)
	P(f, Vector3.new(184, 1, 30), CFrame.new(0, 0, 45), rgb(250, 235, 215), { Name = "PlazaFrontApron", Material = Enum.Material.Pavement })
	P(f, Vector3.new(190, 0.9, 34), CFrame.new(0, -0.06, 45), rgb(255, 120, 170), { Name = "PlazaFrontTrim" })

	-- signposts towards the islands (at the plaza's boulevard edge, left and right of the spawn)
	local slots = { -32, 32, -58, 58, -84, 84 }
	local k = 0
	for _, z in zones do
		if z.Id ~= "hub" and k < #slots then
			k += 1
			local at = Vector3.new(slots[k], 0.6, 34)
			local s = P(f, Vector3.new(24, 3, 0.5), CFrame.new(at + Vector3.new(0, 7, 0)), rgb(25, 25, 35), { Name = "Signpost" })
			local dir = flat(z.Center)
			local arrow = if math.abs(dir.X) > math.abs(dir.Z) then (if dir.X > 0 then "→" else "←") else (if dir.Z > 0 then "↓" else "↑")
			local txt = if z.MinLevel > 1 then string.format("%s %s  LVL %d", arrow, string.upper(z.Name), z.MinLevel) else arrow .. " " .. string.upper(z.Name)
			surfaceText(s, Enum.NormalId.Front, txt, z.Color, nil, 16)
			surfaceText(s, Enum.NormalId.Back, txt, z.Color, nil, 16)
			P(f, Vector3.new(0.6, 7, 0.6), CFrame.new(at + Vector3.new(0, 3, 0)), LAMP_POLE, { Name = "SignpostPole" })
		end
	end

	-- spawn: right in front of the Crate Market, facing its entrance
	for _, child in Workspace:GetChildren() do
		if child:IsA("SpawnLocation") then
			child:Destroy()
		end
	end
	local sp = SPAWN_POS
	local spawn = newPart("SpawnLocation", f, Vector3.new(12, 1, 12), CFrame.new(sp), rgb(120, 230, 255), { Name = "PlazaSpawn" }) :: any
	spawn.Neutral = true
	spawn.Duration = 3
	spawn.AllowTeamChangeOnTouch = false
	plazaCFrame = CFrame.lookAt(sp + Vector3.new(0, 4, 0), Vector3.new(MARKET_CENTER.X, sp.Y + 4, MARKET_CENTER.Z))
	block(sp, 10)
	block(MARKET_CENTER, 95) -- no random crates / props on the market square

	-- lamps on the square's corners
	for _, x in { -76, 76 } do
		for _, zz in { 40, 226 } do
			lamp(Vector3.new(x, 0.5, zz), Vector3.new(-x, 0, 0), false)
		end
	end

	-- park south of the boulevard (140 wide to keep inner plot wings clear).
	-- The Crown Clash arena stands on it (IslandDecor/CrownArena); trees come from IslandDecor/HubDecor,
	-- the tower leaderboard from Config.Leaderboards.
	local PK = Vector3.new(0, 0, -105)
	P(f, Vector3.new(140, 0.6, 140), CFrame.new(PK + Vector3.new(0, 0.05, 0)), rgb(95, 185, 90), { Name = "Park", Material = Enum.Material.Grass })
	block(PK, 60)
	block(Vector3.new(0, 0, -40), 18)
	for _, x in { -48, 48 } do
		bench(Vector3.new(x, 0.4, -42), Vector3.new(x, 0.4, 0))
	end
end

local function buildPlot(i: number)
	local center, toRoad = plotCenter(i)
	local cf = CFrame.lookAt(center, center - toRoad) -- local +Z = towards the boulevard
	local accent = PLOT_COLORS[(i - 1) % #PLOT_COLORS + 1]

	local model = Instance.new("Model")
	model.Name = "Plot" .. i
	model:SetAttribute("Index", i)
	model:SetAttribute("PlotColor", accent)

	local base = P(model, Vector3.new(PLOT_W, 1, PLOT_D), cf, accent:Lerp(WHITE, 0.75), { Name = "Base" })
	model.PrimaryPart = base

	-- Sleek low glowing cyber boundary curb (no tall starting walls; buyable Fence builds protective walls)
	local curb = folder("BoundaryCurb", model)
	local curbColor = rgb(28, 32, 46)
	local curbY = 0.5 + 0.125
	local glowY = 0.5 + 0.25 + 0.04
	local function addCurb(name: string, glowName: string, size: Vector3, glowSize: Vector3, offset: Vector3, glowOffset: Vector3)
		P(curb, size, cf * CFrame.new(offset), curbColor, decorOpts({ Name = name, Material = Enum.Material.Metal }))
		P(curb, glowSize, cf * CFrame.new(glowOffset), accent, decorOpts({ Name = glowName, Material = Enum.Material.Neon }))
	end
	addCurb("CurbBack", "CurbGlowBack", Vector3.new(PLOT_W, 0.25, 0.7), Vector3.new(PLOT_W - 0.6, 0.08, 0.18), Vector3.new(0, curbY, -PLOT_HALF_Z + 0.35), Vector3.new(0, glowY, -PLOT_HALF_Z + 0.35))
	addCurb("CurbLeft", "CurbGlowLeft", Vector3.new(0.7, 0.25, PLOT_D), Vector3.new(0.18, 0.08, PLOT_D - 0.6), Vector3.new(-PLOT_HALF_X + 0.35, curbY, 0), Vector3.new(-PLOT_HALF_X + 0.35, glowY, 0))
	addCurb("CurbRight", "CurbGlowRight", Vector3.new(0.7, 0.25, PLOT_D), Vector3.new(0.18, 0.08, PLOT_D - 0.6), Vector3.new(PLOT_HALF_X - 0.35, curbY, 0), Vector3.new(PLOT_HALF_X - 0.35, glowY, 0))
	local frontSegW = PLOT_HALF_X - DRIVE_W / 2
	for _, sx in { -1, 1 } do
		local sideTag = if sx < 0 then "L" else "R"
		local fx = sx * (DRIVE_W / 2 + frontSegW / 2)
		addCurb("CurbFront" .. sideTag, "CurbGlowFront" .. sideTag, Vector3.new(frontSegW, 0.25, 0.7), Vector3.new(frontSegW - 0.6, 0.08, 0.18), Vector3.new(fx, curbY, PLOT_HALF_Z - 0.35), Vector3.new(fx, glowY, PLOT_HALF_Z - 0.35))
	end

	-- Front entrance arch pillars flanking Entrance (Z = 45 = base gate line 30 * BasePlan.Scale)
	local arch = folder("EntranceArch", model)
	for _, sx in { -1, 1 } do
		P(arch, Vector3.new(4.5, 33, 4.5), cf * CFrame.new(sx * 20.25, 0.5 + 16.5, 45), accent:Lerp(Color3.new(0, 0, 0), 0.2), { Name = "EntrancePillar", Material = Enum.Material.Metal })
	end

	local sign = P(model, Vector3.new(36, 7.5, 1), cf * CFrame.new(0, 30.75, 45), rgb(30, 30, 45), { Name = "Sign" })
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

	P(model, Vector3.new(6, 0.2, 4), cf * CFrame.new(0, 0.6, 36.75), WHITE, { Name = "Spawn", Transparency = 0.6, CanCollide = false, CanQuery = false, CanTouch = false })
	P(model, Vector3.new(6, 1, 6), cf * CFrame.new(0, 0.5, 24), rgb(40, 220, 90), { Name = "Collector", Material = Enum.Material.Neon })
	P(model, Vector3.new(36, 18, 2), cf * CFrame.new(0, 9.5, 45), rgb(255, 255, 255), { Name = "Entrance", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })

	model.Parent = plotsFolder
	plotModels[i] = model
	plotCFrames[i] = cf
	block(center, 90)

	-- entrance ramp from the driveway up to the base top (outside the plot, local Z 42..46)
	local rampCF = cf * CFrame.new(0, (ROAD_TOP + 0.35) - BASE_Y, PLOT_HALF_Z + 2) * CFrame.Angles(0, math.pi, 0)
	Wedge(folders.Roads, Vector3.new(DRIVE_W, 0.7, 4), rampCF, ROAD, { Name = "PlotRamp" })
	-- driveway: plot front -> boulevard edge
	local front = center + toRoad * (PLOT_HALF_Z + 4)
	local roadEdge = Vector3.new(center.X, 0, toRoad.Z * -(BOULEVARD_W / 2))
	road(Vector3.new(front.X, 0, front.Z), roadEdge, DRIVE_W, "Drive", false, true, ROAD_TOP - 0.005, SIDEWALK_TOP - 0.01)
end

local function buildHub(z: Zone)
	for i = 1, PLOT_COUNT do
		buildPlot(i)
	end
	local HX, HZ = z.HalfX, z.HalfZ
	-- boulevard: one long straight from edge to edge (continues onto the desert/frost bridges)
	road(Vector3.new(-HX, 0, 0), Vector3.new(HX, 0, 0), BOULEVARD_W, "Avenue", true, true, ROAD_TOP + 0.005, SIDEWALK_TOP + 0.01)
	-- outer loop: rounded rectangle with wide gentle corners
	loopRoadRect(Vector3.zero, LOOP_HX, LOOP_HZ, LOOP_R, LOOP_W, ROAD, "Ring", true)
	-- cross streets between the blocks
	for _, x in { -AVE_X, AVE_X } do
		road(Vector3.new(x, 0, -LOOP_HZ), Vector3.new(x, 0, LOOP_HZ), CROSS_W, "Avenue", true)
		crosswalk(Vector3.new(x, 0, BOULEVARD_W / 2 + 6), Vector3.new(0, 0, 1), CROSS_W)
		crosswalk(Vector3.new(x, 0, -BOULEVARD_W / 2 - 6), Vector3.new(0, 0, 1), CROSS_W)
		table.insert(dashSkip, { P = Vector3.new(x, 0, 0), R = BOULEVARD_W })
		table.insert(dashSkip, { P = Vector3.new(x, 0, LOOP_HZ), R = LOOP_W })
		table.insert(dashSkip, { P = Vector3.new(x, 0, -LOOP_HZ), R = LOOP_W })
	end
	-- short connector from the loop to the arena bridge (south, x=+AVE_X)
	road(Vector3.new(AVE_X, 0, -LOOP_HZ), Vector3.new(AVE_X, 0, -HZ), CROSS_W, "Avenue", true)
	-- and from the loop to the Viral Run bridge (north, x=-AVE_X)
	road(Vector3.new(-AVE_X, 0, LOOP_HZ), Vector3.new(-AVE_X, 0, HZ), CROSS_W, "Avenue", true)
	-- and from the loop to the VIP yacht pier (north, x=+AVE_X)
	road(Vector3.new(AVE_X, 0, LOOP_HZ), Vector3.new(AVE_X, 0, HZ), CROSS_W, "Avenue", true)
	block(Config.ViralRun.HubPortal, 14)
	for _, x in { -LOOP_HX, LOOP_HX } do
		table.insert(dashSkip, { P = Vector3.new(x, 0, 0), R = BOULEVARD_W })
	end
	-- lamps along the boulevard (great for smashing at full speed)
	local skip = { Vector3.new(-AVE_X, 0, 0), Vector3.new(AVE_X, 0, 0), Vector3.new(-LOOP_HX, 0, 0), Vector3.new(LOOP_HX, 0, 0) }
	for _, x in PLOT_XS do
		table.insert(skip, Vector3.new(x, 0, 0)) -- keep the plot driveways clear
	end
	roadLamps(Vector3.new(-HX + 20, 0, 0), Vector3.new(HX - 20, 0, 0), BOULEVARD_W, 70, nil, skip)
	-- trees along the outer loop (inside), barrels at cross streets & outer straight grass
	for _, zz in { LOOP_HZ - LOOP_W / 2 - 16, -(LOOP_HZ - LOOP_W / 2 - 16) } do
		local x = -LOOP_HX + LOOP_R
		while x < LOOP_HX - LOOP_R do
			local p = Vector3.new(x + rng:NextNumber(-6, 6), 0, zz)
			if not isBlocked(p, 4) and not isInsidePlot(p, 6) and math.abs(p.X) > 115 then
				tree(p)
			end
			x += 38
		end
	end
	for _, p in { Vector3.new(-AVE_X - 20, SIDEWALK_TOP, 40), Vector3.new(AVE_X + 20, SIDEWALK_TOP, -40), Vector3.new(-LOOP_HX - 22, 0, 40), Vector3.new(LOOP_HX + 22, 0, -40) } do
		barrel(p)
	end
	-- kickers on the long loop straights (north and south), landing further along
	kicker(Vector3.new(-160, ROAD_TOP, LOOP_HZ - 9), Vector3.new(1, 0, 0), 16, 24, RAMP)
	ramp(Vector3.new(-90, ROAD_TOP, LOOP_HZ - 9), Vector3.new(-1, 0, 0), 16, 4, 22, RAMP, "Landing")
	kicker(Vector3.new(160, ROAD_TOP, -LOOP_HZ + 9), Vector3.new(-1, 0, 0), 16, 24, RAMP2)
	ramp(Vector3.new(90, ROAD_TOP, -LOOP_HZ + 9), Vector3.new(1, 0, 0), 16, 4, 22, RAMP2, "Landing")
	-- billboards near the island edge
	for _, x in { -560, -80, 80, 560 } do
		billboard(Vector3.new(x, 0, HZ - 22), Vector3.new(x, 0, 0), 26, 10, 12, PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)])
		billboard(Vector3.new(x + 20, 0, -HZ + 22), Vector3.new(x + 20, 0, 0), 26, 10, 12, PLOT_COLORS[rng:NextInteger(1, #PLOT_COLORS)])
	end
	islets(z, 14)
end

----------------------------------------------------------------------
-- Shared Cyber Landmark Helpers (side islands)
----------------------------------------------------------------------
local CYBER_DARK = rgb(22, 26, 38)
local CYBER_CHROME = rgb(48, 56, 74)
local CYBER_CYAN = rgb(0, 235, 255)
local CYBER_PURPLE = rgb(185, 65, 255)
local CYBER_PINK = rgb(255, 50, 175)

local function neonArch(parent: Instance, cf: CFrame, span: number, height: number, colA: Color3, colB: Color3, labelText: string?)
	local m = Instance.new("Model")
	m.Name = "CyberArch"
	local half = span / 2
	for _, sx in { -1, 1 } do
		local c = if sx < 0 then colA else colB
		P(m, Vector3.new(3.4, 2.4, 4.4), cf * CFrame.new(sx * half, 1.2, 0), CYBER_DARK, { Name = "ArchFoot", Material = Enum.Material.Metal })
		P(m, Vector3.new(2.6, height, 3.2), cf * CFrame.new(sx * half, height / 2 + 1, 0), CYBER_CHROME, { Name = "ArchPillar", Material = Enum.Material.Metal })
		P(m, Vector3.new(0.45, height - 2, 0.45), cf * CFrame.new(sx * (half - 1.35), height / 2 + 1, 1.65), c, decorOpts({ Name = "ArchNeon", Material = Enum.Material.Neon }))
		P(m, Vector3.new(0.45, height - 2, 0.45), cf * CFrame.new(sx * (half - 1.35), height / 2 + 1, -1.65), c, decorOpts({ Name = "ArchNeonBack", Material = Enum.Material.Neon }))
	end
	local beam = P(m, Vector3.new(span + 5, 3.6, 3.6), cf * CFrame.new(0, height + 2.2, 0), CYBER_DARK, { Name = "ArchBeam", Material = Enum.Material.Metal })
	P(m, Vector3.new(span + 5.4, 0.45, 3.8), cf * CFrame.new(0, height + 4.15, 0), colA, decorOpts({ Name = "ArchTopNeon", Material = Enum.Material.Neon }))
	P(m, Vector3.new(span + 5.4, 0.45, 3.8), cf * CFrame.new(0, height + 0.25, 0), colB, decorOpts({ Name = "ArchBotNeon", Material = Enum.Material.Neon }))
	if labelText then
		surfaceText(beam, Enum.NormalId.Front, labelText, colA, rgb(14, 16, 28), 16)
		surfaceText(beam, Enum.NormalId.Back, labelText, colB, rgb(14, 16, 28), 16)
	end
	m.Parent = parent
end

local function stuntRing(parent: Instance, pos: Vector3, dir: Vector3, radius: number, colA: Color3, colB: Color3)
	local m = Instance.new("Model")
	m.Name = "StuntRing"
	local cf = CFrame.lookAt(pos, pos + flat(dir))
	local segs = 16
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		local col = if i % 2 == 0 then colA else colB
		local pcf = cf * CFrame.new(radius * math.cos(a), radius * math.sin(a), 0) * CFrame.Angles(0, 0, a + math.pi / 2)
		P(m, Vector3.new(2 * math.pi * radius / segs + 0.4, 1.3, 1.4), pcf, col, decorOpts({ Name = "RingSeg", Material = Enum.Material.Neon }))
	end
	for _, sx in { -1, 1 } do
		P(m, Vector3.new(1.6, math.max(4, pos.Y - radius * 0.6), 1.6), cf * CFrame.new(sx * (radius * 0.7), -(pos.Y / 2), 0), CYBER_CHROME, decorOpts({ Name = "RingStrut", Material = Enum.Material.Metal }))
	end
	m.Parent = parent
end

local function cargoVan(parent: Instance, cf: CFrame, bodyCol: Color3, neonCol: Color3)
	local m = Instance.new("Model")
	m.Name = "CargoVan"
	P(m, Vector3.new(7, 5.2, 11.5), cf * CFrame.new(0, 4.1, 1.5), bodyCol, { Name = "CargoBox", Material = Enum.Material.Metal })
	P(m, Vector3.new(6.8, 3.6, 5.2), cf * CFrame.new(0, 3.3, -6.8), bodyCol:Lerp(WHITE, 0.15), { Name = "Cab", Material = Enum.Material.SmoothPlastic })
	P(m, Vector3.new(6.4, 1.8, 0.3), cf * CFrame.new(0, 4.0, -9.4), GLASS, decorOpts({ Name = "Windshield", Material = Enum.Material.Glass, Transparency = 0.25 }))
	P(m, Vector3.new(7.2, 0.3, 16.5), cf * CFrame.new(0, 1.8, -0.5), neonCol, decorOpts({ Name = "Trim", Material = Enum.Material.Neon }))
	for _, sx in { -1, 1 } do
		for _, sz in { -6.5, 4.5 } do
			P(m, Vector3.new(1.1, 2.8, 2.8), cf * CFrame.new(sx * 3.5, 1.4, sz), rgb(25, 25, 30), { Name = "Wheel", Shape = Enum.PartType.Cylinder })
		end
		P(m, Vector3.new(1.2, 0.7, 0.2), cf * CFrame.new(sx * 2.3, 2.2, -9.45), rgb(255, 240, 180), decorOpts({ Name = "Headlight", Material = Enum.Material.Neon }))
	end
	m.Parent = parent
end

local function palmTree(pos: Vector3, scale: number?)
	local s = scale or rng:NextNumber(0.95, 1.35)
	local m = newProp("CyberPalm")
	local trunk = Cyl(m, pos + Vector3.new(0, 6 * s, 0), 12 * s, 1.5 * s, rgb(135, 92, 58), { Name = "Trunk", Material = Enum.Material.Wood })
	m.PrimaryPart = trunk
	local crown = pos + Vector3.new(0, 12.2 * s, 0)
	Ball(m, crown, 2.2 * s, rgb(95, 70, 40), { Name = "Coconuts", Material = Enum.Material.Wood })
	for i = 0, 5 do
		local ang = math.rad(i * 60 + rng:NextNumber(-10, 10))
		local frondCF = CFrame.new(crown) * CFrame.Angles(0, ang, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, -3.5 * s)
		P(m, Vector3.new(2.2 * s, 0.45 * s, 7 * s), frondCF, if i % 2 == 0 then rgb(50, 220, 120) else rgb(80, 240, 150), { Name = "Frond", Material = Enum.Material.Grass, CanCollide = false })
	end
	registerBreakable(m, folders.Breakables)
	block(pos, 5 * s)
end

local function spawnDisplayCrateModel(parent: Instance, crate: any, topPos: Vector3, faceDir: Vector3): BasePart
	local crateModel: Model? = nil
	if CrateModels and type(CrateModels.Build) == "function" then
		local ok, built = pcall(CrateModels.Build, crate.Id, 4.2)
		if ok and typeof(built) == "Instance" and built:IsA("Model") then
			crateModel = built
		elseif not ok then
			warn("[MapService] CrateModels.Build failed for " .. tostring(crate.Id) .. ": " .. tostring(built))
		end
	end
	if crateModel then
		local cm = crateModel :: Model
		cm.Name = "DisplayCrate_" .. crate.Id
		cm:SetAttribute("CrateId", crate.Id)
		local targetCF = CFrame.lookAt(topPos, topPos + flat(faceDir))
		cm:PivotTo(targetCF)
		for _, d in cm:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
			end
		end
		cm.Parent = parent
		local anchor = (cm.PrimaryPart or cm:FindFirstChildWhichIsA("BasePart", true)) :: BasePart
		anchor:SetAttribute("CrateId", crate.Id)
		return anchor
	end
	local box = P(parent, Vector3.new(3.8, 3.8, 3.8), CFrame.lookAt(topPos + Vector3.new(0, 1.9, 0), topPos + Vector3.new(0, 1.9, 0) + flat(faceDir)), crate.Color, {
		Name = "DisplayCrate",
		CanCollide = false,
		CanTouch = false,
		CanQuery = false,
		Material = Enum.Material.SmoothPlastic,
	})
	box:SetAttribute("CrateId", crate.Id)
	return box
end

----------------------------------------------------------------------
-- Crate Market: the Crate Mega Store in the middle of Creator Island (after buildPlaza).
-- Entrance faces the boulevard (-Z world); the global leaderboards (Config.Leaderboards) stand on
-- the neon ring around it.
----------------------------------------------------------------------
local function buildMarket()
	local f = folders.Shop
	-- shop centre, standing on the plaza floor (top Y = 0.5); local +Z = the entrance side (world -Z)
	local F = CFrame.lookAt(MARKET_CENTER + Vector3.new(0, 1, 0), MARKET_CENTER + Vector3.new(0, 1, 1))
	local function at(x: number, y: number, zz: number): CFrame
		return F * CFrame.new(x, y, zz)
	end

	-- Forecourt plaza in front of the Mega-Mall
	P(f, Vector3.new(126, 0.6, 46), at(0, -0.4, 58), rgb(34, 38, 54), { Name = "Forecourt", Material = Enum.Material.Slate })
	P(f, Vector3.new(128, 0.25, 48), at(0, -0.5, 58), CYBER_PURPLE, decorOpts({ Name = "ForecourtTrim", Material = Enum.Material.Neon }))

	-- Grand Cyber Crate Mega-Mall (~112 x 28 x 78 studs)
	local mall = Instance.new("Model")
	mall.Name = "CrateMegaStore"
	local W, H, D = 112, 28, 78
	local hw, hd = W / 2, D / 2

	-- Plinth + dark showroom floor + glowing interior lanes
	P(mall, Vector3.new(W + 4, 0.8, D + 4), at(0, -0.55, 0), CYBER_DARK, { Name = "MallPlinth", Material = Enum.Material.Metal })
	P(mall, Vector3.new(W, 0.4, D), at(0, -0.15, 0), rgb(24, 28, 40), { Name = "ShowroomFloor", Material = Enum.Material.Slate })
	P(mall, Vector3.new(12, 0.12, D - 6), at(0, 0.08, 2), rgb(18, 55, 75), decorOpts({ Name = "CenterLane", Material = Enum.Material.Slate }))
	for _, sx in { -1, 1 } do
		P(mall, Vector3.new(0.45, 0.14, D - 8), at(sx * 6.2, 0.1, 2), CYBER_CYAN, decorOpts({ Name = "LaneGlow", Material = Enum.Material.Neon }))
		P(mall, Vector3.new(0.45, 0.14, D - 18), at(sx * 31, 0.1, -2), CYBER_PURPLE, decorOpts({ Name = "WingLaneGlow", Material = Enum.Material.Neon }))
		P(mall, Vector3.new(26, 0.12, 10), at(sx * 24, 0.08, 32), rgb(26, 34, 52), decorOpts({ Name = "EntryLane", Material = Enum.Material.Slate }))
	end

	-- Perimeter structural columns, knee walls & glass curtain walls
	P(mall, Vector3.new(W, H, 2.2), at(0, H / 2, -hd), CYBER_DARK, { Name = "BackWall", Material = Enum.Material.Metal })
	P(mall, Vector3.new(W - 8, 0.5, 0.4), at(0, H - 3, -hd + 1.2), CYBER_PURPLE, decorOpts({ Name = "BackWallNeon", Material = Enum.Material.Neon }))
	for _, sx in { -1, 1 } do
		-- Side walls: knee + tall glass curtain + chrome ribs + exterior neon strips
		P(mall, Vector3.new(2, 4.5, D), at(sx * hw, 2.25, 0), CYBER_CHROME, { Name = "SideKnee", Material = Enum.Material.Metal })
		P(mall, Vector3.new(0.5, H - 7, D - 4), at(sx * hw, 4.5 + (H - 7) / 2, 0), GLASS, { Name = "SideGlass", Material = Enum.Material.Glass, Transparency = 0.55 })
		P(mall, Vector3.new(2.4, 2.5, D + 0.6), at(sx * hw, H - 1.25, 0), CYBER_DARK, { Name = "SideHeader", Material = Enum.Material.Metal })
		P(mall, Vector3.new(0.35, 0.45, D + 1), at(sx * (hw + 1.3), H - 0.5, 0), if sx < 0 then CYBER_CYAN else CYBER_PURPLE, decorOpts({ Name = "SideRoofNeon", Material = Enum.Material.Neon }))
		for bz = -36, 36, 18 do
			P(mall, Vector3.new(2.6, H, 2.6), at(sx * hw, H / 2, bz), CYBER_CHROME, { Name = "SidePillar", Material = Enum.Material.Metal })
			P(mall, Vector3.new(0.35, H - 4, 0.35), at(sx * (hw + 1.35), H / 2, bz), CYBER_CYAN, decorOpts({ Name = "SidePillarNeon", Material = Enum.Material.Neon }))
		end

		-- Front twin neon entrance arches (openings at X = ±24, width 24 each)
		local archCenter = sx * 24
		for _, ax in { -13, 13 } do
			P(mall, Vector3.new(3.2, H, 3.2), at(archCenter + ax, H / 2, hd), CYBER_CHROME, { Name = "FrontArchPillar", Material = Enum.Material.Metal })
			P(mall, Vector3.new(0.45, H - 3, 0.45), at(archCenter + ax, H / 2, hd + 1.65), CYBER_CYAN, decorOpts({ Name = "FrontArchNeon", Material = Enum.Material.Neon }))
		end
		P(mall, Vector3.new(26, 6, 3.2), at(archCenter, H - 3, hd), CYBER_DARK, { Name = "FrontArchHeader", Material = Enum.Material.Metal })
		P(mall, Vector3.new(24, 0.5, 0.5), at(archCenter, H - 6.1, hd + 1.5), CYBER_PINK, decorOpts({ Name = "FrontArchUnderGlow", Material = Enum.Material.Neon }))
		-- Outer front glass curtain flanks (|X| = 38..56)
		P(mall, Vector3.new(18, 4.5, 2), at(sx * 47, 2.25, hd), CYBER_CHROME, { Name = "FrontFlankKnee", Material = Enum.Material.Metal })
		P(mall, Vector3.new(17, H - 7, 0.5), at(sx * 47, 4.5 + (H - 7) / 2, hd), GLASS, { Name = "FrontFlankGlass", Material = Enum.Material.Glass, Transparency = 0.55 })
		P(mall, Vector3.new(18, 2.5, 2.4), at(sx * 47, H - 1.25, hd), CYBER_DARK, { Name = "FrontFlankHeader", Material = Enum.Material.Metal })
	end
	-- Center front showcase glass bay (X = -10..+10)
	P(mall, Vector3.new(20, 4.5, 2), at(0, 2.25, hd), CYBER_CHROME, { Name = "FrontCenterKnee", Material = Enum.Material.Metal })
	P(mall, Vector3.new(19, H - 7, 0.5), at(0, 4.5 + (H - 7) / 2, hd), GLASS, { Name = "FrontCenterGlass", Material = Enum.Material.Glass, Transparency = 0.5 })
	P(mall, Vector3.new(20, 6, 3), at(0, H - 3, hd), CYBER_DARK, { Name = "FrontCenterHeader", Material = Enum.Material.Metal })
	surfaceText(P(mall, Vector3.new(18, 4, 0.4), at(0, H - 3, hd + 1.6), CYBER_DARK, decorOpts({ Name = "EntrySign" })), Enum.NormalId.Back, "OPEN 24/7", CYBER_CYAN, rgb(12, 16, 28), 18)

	-- Cantilevered cyber roof + overhead interior trusses & spotlights
	P(mall, Vector3.new(W + 8, 2.2, D + 8), at(0, H + 1.1, 0), CYBER_DARK, { Name = "MallRoof", Material = Enum.Material.Metal })
	P(mall, Vector3.new(W + 8.6, 0.55, 0.6), at(0, H + 2.2, hd + 4.1), CYBER_CYAN, decorOpts({ Name = "RoofFrontNeon", Material = Enum.Material.Neon }))
	P(mall, Vector3.new(W + 8.6, 0.55, 0.6), at(0, H + 2.2, -hd - 4.1), CYBER_PURPLE, decorOpts({ Name = "RoofBackNeon", Material = Enum.Material.Neon }))
	for _, tz in { -22, 0, 22 } do
		local truss = P(mall, Vector3.new(W - 8, 1.6, 2.2), at(0, H - 2.2, tz), CYBER_CHROME, decorOpts({ Name = "RoofTruss", Material = Enum.Material.Metal }))
		P(mall, Vector3.new(W - 14, 0.35, 0.8), at(0, H - 3.1, tz), if tz == 0 then CYBER_PURPLE else CYBER_CYAN, decorOpts({ Name = "TrussLightBar", Material = Enum.Material.Neon }))
		for _, sx in { -34, 0, 34 } do
			local lampPart = P(mall, Vector3.new(2, 0.6, 2), at(sx, H - 3.2, tz), WHITE, decorOpts({ Name = "SpotBulb", Material = Enum.Material.Neon }))
			local sl = Instance.new("SpotLight")
			sl.Face = Enum.NormalId.Bottom
			sl.Range = 45
			sl.Angle = 70
			sl.Brightness = 1.4
			sl.Color = rgb(210, 240, 255)
			sl.Parent = lampPart
		end
		local _ = truss
	end

	-- Giant "📦 CRATE MEGA STORE" holographic rooftop marquee facing arriving bridge (+Z)
	for _, sx in { -32, 32 } do
		P(mall, Vector3.new(2.2, 12, 2.2), at(sx, H + 8, hd - 4), CYBER_CHROME, { Name = "MarqueePost", Material = Enum.Material.Metal })
	end
	local marquee = P(mall, Vector3.new(76, 12, 2), at(0, H + 10, hd - 4), rgb(14, 14, 28), { Name = "RooftopMarquee", Material = Enum.Material.Metal })
	P(mall, Vector3.new(78, 0.6, 2.4), at(0, H + 16.3, hd - 4), CYBER_CYAN, decorOpts({ Name = "MarqueeTopNeon", Material = Enum.Material.Neon }))
	P(mall, Vector3.new(78, 0.6, 2.4), at(0, H + 3.7, hd - 4), CYBER_PINK, decorOpts({ Name = "MarqueeBotNeon", Material = Enum.Material.Neon }))
	surfaceText(marquee, Enum.NormalId.Back, "📦 CRATE MEGA STORE", CYBER_CYAN, rgb(14, 14, 28), 14)
	surfaceText(marquee, Enum.NormalId.Front, "📦 CRATE MEGA STORE", CYBER_PINK, rgb(14, 14, 28), 14)

	-- monument of the richest player on the roof, just behind the marquee (statue: MonumentService)
	require(script.Parent.Parent.IslandDecor.TopMonument).Build(f, at(0, H + 2.2, 27) * CFrame.Angles(0, math.pi, 0), 20)

	-- Raised VIP back display stage for Tier 4 crates (Orders 11..15)
	P(mall, Vector3.new(74, 1.0, 14), at(0, 0.5, -24), rgb(34, 30, 52), { Name = "VipStage", Material = Enum.Material.Marble })
	P(mall, Vector3.new(74.6, 0.25, 14.6), at(0, 0.95, -24), GOLD, decorOpts({ Name = "VipStageTrim", Material = Enum.Material.Neon }))
	-- Checkout counter tucked neatly behind the VIP stage
	P(mall, Vector3.new(28, 3.2, 3.2), at(0, 1.6, -34), rgb(38, 42, 60), { Name = "CheckoutDesk", Material = Enum.Material.Metal })
	P(mall, Vector3.new(28.6, 0.35, 3.6), at(0, 3.35, -34), CYBER_CYAN, decorOpts({ Name = "CheckoutTop", Material = Enum.Material.Neon }))

	mall.Parent = f
	block(F.Position, 64)

	-- Every crate that is sold, as a 3D CrateModel on a glowing pedestal with a buy prompt (handled on
	-- the client by UI/CrateMarket). First 10 cash crates along the side walls, the most expensive ones
	-- on the VIP stage with the Robux crates in its middle.
	local STAGE_SPACING = 11
	local sorted, robux = {}, {}
	for _, c in Config.CrateList do
		if c.RobuxProduct then
			table.insert(robux, c)
		elseif not c.RewardOnly then -- invite-only crates are not sold in the mall
			table.insert(sorted, c)
		end
	end
	local function byOrder(x, y)
		return x.Order < y.Order
	end
	table.sort(sorted, byOrder)
	table.sort(robux, byOrder)
	local robuxAt = 11 + math.floor(math.max(#sorted - 10, 0) / 2)
	for i, c in robux do
		table.insert(sorted, robuxAt + i - 1, c)
	end
	local stageMid = 10 + (#sorted - 10 + 1) / 2
	for i, crate in sorted do
		local pedLocalCF: CFrame
		local faceVec: Vector3
		local baseH = 0
		if i <= 5 then
			local zz = 18 - (i - 1) * 9.5
			pedLocalCF = at(-42, 0, zz)
			faceVec = F.RightVector -- face +X toward center showroom
		elseif i <= 10 then
			local zz = 18 - (i - 6) * 9.5
			pedLocalCF = at(42, 0, zz)
			faceVec = -F.RightVector -- face -X toward center showroom
		else
			local xx = (i - stageMid) * STAGE_SPACING
			pedLocalCF = at(xx, 1.0, -24)
			faceVec = -F.LookVector -- face +Z toward entrance
			baseH = 1.0
		end
		local gp = pedLocalCF.Position
		Cyl(f, gp + Vector3.new(0, 1.3, 0), 2.6, 6.4, CYBER_CHROME, { Name = "Pedestal", Material = Enum.Material.Metal })
		Cyl(f, gp + Vector3.new(0, 2.7, 0), 0.24, 6.8, crate.Color, decorOpts({ Name = "PedestalRing", Material = Enum.Material.Neon }))
		local crateTop = gp + Vector3.new(0, 2.82, 0)
		local anchor = spawnDisplayCrateModel(f, crate, crateTop, faceVec)
		local g = Instance.new("BillboardGui")
		g.Size = UDim2.fromScale(8.5, 2.8)
		g.StudsOffset = Vector3.new(0, 5.4 + baseH * 0.1, 0)
		g.LightInfluence = 0
		g.MaxDistance = 95
		g.Parent = anchor
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = WHITE
		t.TextStrokeTransparency = 0.15
		local price = if crate.RobuxProduct then "ROBUX" else ("$" .. Config.FormatNumber(crate.Price))
		local needRebirths = tonumber(crate.RequiresRebirths) or 0
		t.Text = crate.Name .. "\n" .. price .. (if needRebirths > 0 then string.format(" (Rebirth %d)", needRebirths) else "")
		t.Parent = g
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "MarketCratePrompt"
		prompt.ObjectText = crate.Name
		prompt.ActionText = "Buy & open: " .. price
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("CrateId", crate.Id)
		prompt.Parent = anchor
		block(gp, 4.5)
	end

	-- Interior ShopZone trigger pad & ShopBillboard
	P(f, Vector3.new(34, 0.18, 22), at(0, 0.12, 8), rgb(14, 52, 74), decorOpts({ Name = "ShopZoneDeck", Material = Enum.Material.Neon, Transparency = 0.35 }))
	local zone = P(f, Vector3.new(44, 12, 28), at(0, 5, 8), rgb(255, 230, 80), { Name = "ShopZone", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true })
	local tl = bigBillboardText(zone, "📦 CRATE MEGA STORE", CYBER_CYAN, rgb(90, 0, 150), Vector2.new(34, 8), 32, 800)
	tl.Parent.Name = "ShopBillboard"

	-- Neon arch over the walk from the spawn to the entrance
	neonArch(f, at(0, 0, 80), CROSS_W + 6, 18, CYBER_CYAN, CYBER_PURPLE, "📦 CRATE MARKET")

	-- Hall of Fame ring: neon ellipse on the floor around the store; the leaderboards stand on it
	local RA, RB, N = 80, 88.6, 64
	for i = 0, N - 1 do
		local a0 = (i / N) * math.pi * 2
		local a1 = ((i + 1) / N) * math.pi * 2
		local p0 = MARKET_CENTER + Vector3.new(RA * math.cos(a0), 0, RB * math.sin(a0))
		local p1 = MARKET_CENTER + Vector3.new(RA * math.cos(a1), 0, RB * math.sin(a1))
		local mid = (p0 + p1) / 2
		local len = (p1 - p0).Magnitude + 0.4
		local col = if i % 2 == 0 then CYBER_CYAN else CYBER_PURPLE
		local lm = F:PointToObjectSpace(Vector3.new(mid.X, F.Position.Y, mid.Z))
		local y = if math.abs(lm.X) < 64 and math.abs(lm.Z - 58) < 24 then 0.96 else 0.56 -- on the forecourt / on the square
		P(f, Vector3.new(1.4, 0.12, len), CFrame.lookAt(mid + Vector3.new(0, y, 0), p1 + Vector3.new(0, y, 0)), col, decorOpts({ Name = "HallOfFameRing", Material = Enum.Material.Neon }))
	end

	-- Giant Floating Hologram Crate Monument behind the store
	local holoPos = at(0, 0, -74).Position
	Cyl(f, holoPos + Vector3.new(0, 1.2, 0), 2.4, 24, CYBER_DARK, { Name = "HoloBase", Material = Enum.Material.Metal })
	Cyl(f, holoPos + Vector3.new(0, 2.5, 0), 0.35, 24.5, CYBER_CYAN, decorOpts({ Name = "HoloBaseRing", Material = Enum.Material.Neon }))
	local holoCrate = P(f, Vector3.new(10, 10, 10), CFrame.new(holoPos + Vector3.new(0, 14, 0)) * CFrame.Angles(math.rad(25), math.rad(40), math.rad(15)), CYBER_CYAN, decorOpts({ Name = "HoloCrate", Material = Enum.Material.ForceField, Transparency = 0.15 }))
	P(f, Vector3.new(10.6, 10.6, 10.6), holoCrate.CFrame, CYBER_PURPLE, decorOpts({ Name = "HoloCrateWire", Material = Enum.Material.Neon, Transparency = 0.72 }))
	local holoSpark = Instance.new("ParticleEmitter")
	holoSpark.Rate = 24
	holoSpark.Speed = NumberRange.new(4, 10)
	holoSpark.SpreadAngle = Vector2.new(180, 180)
	holoSpark.Lifetime = NumberRange.new(1.0, 1.8)
	holoSpark.Color = ColorSequence.new(CYBER_CYAN, CYBER_PINK)
	holoSpark.Size = NumberSequence.new(0.6, 0.1)
	holoSpark.LightEmission = 1
	holoSpark.Parent = holoCrate
	block(holoPos, 15)

	block(F.Position, 95)
end

----------------------------------------------------------------------
-- PvP Arena island ("Battle Show Live", arrivals from the north)
----------------------------------------------------------------------
local function setupArenaScreenGui(screenPart: BasePart)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "BattleShowGui"
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	sg.LightInfluence = 0
	sg.MaxDistance = 800
	sg.Parent = screenPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = rgb(11, 11, 20)
	bg.BorderSizePixel = 0
	bg.Parent = sg

	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(rgb(26, 20, 56), rgb(10, 10, 20))
	grad.Rotation = 90
	grad.Parent = bg

	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.fromScale(1, 0.38)
	topBar.BackgroundColor3 = rgb(25, 22, 46)
	topBar.BorderSizePixel = 0
	topBar.Parent = bg

	local header = Instance.new("TextLabel")
	header.Size = UDim2.fromScale(0.94, 0.88)
	header.Position = UDim2.fromScale(0.03, 0.06)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.FredokaOne
	header.TextScaled = true
	header.Text = "⚔ BATTLE SHOW LIVE ⚔"
	header.TextColor3 = rgb(255, 225, 74)
	header.TextStrokeColor3 = rgb(140, 10, 70)
	header.TextStrokeTransparency = 0.15
	header.Parent = topBar

	local mid = Instance.new("TextLabel")
	mid.Size = UDim2.fromScale(0.92, 0.34)
	mid.Position = UDim2.fromScale(0.04, 0.42)
	mid.BackgroundTransparency = 1
	mid.Font = Enum.Font.FredokaOne
	mid.TextScaled = true
	mid.Text = "● LIVE  •  BLUE VS PINK"
	mid.TextColor3 = WHITE
	mid.TextStrokeTransparency = 0.4
	mid.Parent = bg

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.fromScale(0.92, 0.2)
	sub.Position = UDim2.fromScale(0.04, 0.77)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.FredokaOne
	sub.TextScaled = true
	sub.Text = "STEP ON THE STAGE TO BATTLE  •  WIN CASH & FAME"
	sub.TextColor3 = rgb(30, 195, 255)
	sub.TextStrokeTransparency = 0.5
	sub.Parent = bg
end

local function buildArena(z: Zone)
	local f = folders.Arena
	local arenaSize = 260
	local arenaR = arenaSize / 2
	local arenaPos = z.Center + Vector3.new(0, 0.06, 0)
	-- ModelLibrary.Arena has bridge entrance at -Z and big screen at +Z; point -Z toward z.InDir (arrival bridge).
	local origin = CFrame.lookAt(arenaPos, arenaPos + z.InDir)

	-- Road from the bridge to the arena entrance + drivable loop around the island
	local arrive = Vector3.new(AVE_X, 0, z.Center.Z + z.HalfZ)
	local loopNorthZ = z.Center.Z + (z.HalfZ - 45)
	local roadEnd = arenaPos + z.InDir * (arenaR + 6)
	road(arrive, Vector3.new(arrive.X, 0, roadEnd.Z), CROSS_W, "ArenaRoad", true)
	-- Narrow apron connecting ArenaRoad seamlessly into the 12-wide EntrancePath under its 0.36 deck
	strip(folders.Roads, Vector3.new(arrive.X, 0, roadEnd.Z), Vector3.new(arrive.X, 0, (arenaPos + z.InDir * (arenaR - 1)).Z), 14, 0.5, ROAD_TOP, ROAD, { Name = "ArenaApproach" })
	loopRoadRect(z.Center, z.HalfX - 45, z.HalfZ - 45, 120, 30, ROAD, "ArenaLoop", true)
	table.insert(dashSkip, { P = Vector3.new(arrive.X, 0, loopNorthZ), R = CROSS_W })

	local arenaModel, arenaGroups = ModelLibrary.Arena(
		{ theme = "stadium", size = arenaSize, seed = 1 },
		{ origin = origin, parent = f, collide = true, name = "BattleShowArena" }
	)

	-- Trim redundant rocky island underside (PvP Arena island already has a 600x600 sci-fi hover platform)
	-- and adjust IslandRim / VFX so nothing z-fights or clips under the hull.
	for _, child in arenaModel:GetChildren() do
		if child:IsA("BasePart") then
			local n = child.Name
			if string.match(n, "^Underside") or n == "SoilBand" or string.match(n, "^Stalactite") or string.match(n, "^FloatRock") then
				child:Destroy()
			elseif n == "IslandRim" then
				child.Size = Vector3.new(0.14, arenaSize + 1.2, arenaSize + 1.2)
				child.CFrame = origin * CFrame.new(0, 0.04, 0) * CFrame.Angles(0, 0, math.pi / 2)
				child.CanCollide = false
				child.CanQuery = false
				child.CanTouch = false
			elseif string.match(n, "^PyroFlame") or string.match(n, "^Beam") or string.match(n, "^SkyBeam") then
				child.CanCollide = false
				child.CanQuery = false
				child.CanTouch = false
			end
		end
	end

	-- Expose ArenaFloor contract (Rename BattleFloor -> ArenaFloor, set Radius attribute).
	-- Rotate square floor 90 deg around Y so RightVector runs perpendicular to PadA <-> PadB for extra battle slots.
	local floor = arenaModel:FindFirstChild("BattleFloor") :: BasePart?
	local floorR = 37
	if floor and floor:IsA("BasePart") then
		floor.Name = "ArenaFloor"
		floor.CFrame = floor.CFrame * CFrame.Angles(0, math.pi / 2, 0)
		floorR = floor.Size.X / 2
		floor:SetAttribute("Radius", floorR)
	else
		floor = P(f, Vector3.new(74, 0.8, 74), origin * CFrame.new(0, 0.42, 0) * CFrame.Angles(0, math.pi / 2, 0), rgb(35, 35, 58), { Name = "ArenaFloor" })
		floor:SetAttribute("Radius", floorR)
	end
	local stageTopY = floor.Position.Y + floor.Size.Y / 2

	-- Summon pad anchor parts (ArenaPadA / ArenaPadB) flush on top of SummonPadCoreBlue / Pink
	local function makeArenaPad(padName: string, side: string, coreName: string, fallbackOffset: Vector3, labelText: string, labelCol: Color3): BasePart
		local core = arenaModel:FindFirstChild(coreName)
		local topPos: Vector3
		if core and core:IsA("BasePart") then
			-- SummonPadCore is rotated 90 deg around Z, so Size.X is its vertical height
			topPos = Vector3.new(core.Position.X, core.Position.Y + core.Size.X / 2, core.Position.Z)
		else
			topPos = (origin * CFrame.new(fallbackOffset)).Position
		end
		local pad = P(f, Vector3.new(4, 0.2, 4), CFrame.new(topPos - Vector3.new(0, 0.1, 0)), labelCol, decorOpts({ Name = padName, Transparency = 1 }))
		pad:SetAttribute("Side", side)
		bigBillboardText(pad, labelText, labelCol, rgb(15, 10, 28), Vector2.new(16, 3), 6, 180)
		return pad
	end

	local padX = floorR - 6 * (arenaSize / 140)
	local padA = makeArenaPad("ArenaPadA", "A", "SummonPadCoreBlue", Vector3.new(-padX, 1.18, 0), "BLUE CORNER", rgb(30, 155, 255))
	local padB = makeArenaPad("ArenaPadB", "B", "SummonPadCorePink", Vector3.new(padX, 1.18, 0), "PINK CORNER", rgb(255, 46, 154))

	-- Orient PadA and PadB facing each other
	local posATop = padA.Position + Vector3.new(0, padA.Size.Y / 2, 0)
	local posBTop = padB.Position + Vector3.new(0, padB.Size.Y / 2, 0)
	padA.CFrame = CFrame.lookAt(padA.Position, Vector3.new(padB.Position.X, padA.Position.Y, padB.Position.Z))
	padB.CFrame = CFrame.lookAt(padB.Position, Vector3.new(padA.Position.X, padB.Position.Y, padB.Position.Z))

	-- Crisp SurfaceGui on the big HP screen + billboard above the entrance gate
	if arenaGroups and type(arenaGroups.screen) == "table" then
		for _, scr in arenaGroups.screen do
			if scr:IsA("BasePart") then
				setupArenaScreenGui(scr)
			end
		end
	end
	local gateBeam = arenaModel:FindFirstChild("GateBeam")
	if gateBeam and gateBeam:IsA("BasePart") then
		bigBillboardText(gateBeam, "⚔ BATTLE SHOW LIVE ⚔", rgb(255, 225, 74), rgb(110, 0, 55), Vector2.new(32, 6.5), 7.5, 500)
	end

	local stageCenter = Vector3.new(arenaPos.X, stageTopY, arenaPos.Z)
	arenaInfo = {
		Center = CFrame.lookAt(stageCenter, stageCenter + z.InDir),
		Radius = floorR,
		PadA = CFrame.lookAt(posATop, Vector3.new(posBTop.X, posATop.Y, posBTop.Z)),
		PadB = CFrame.lookAt(posBTop, Vector3.new(posATop.X, posBTop.Y, posATop.Z)),
		Floor = floor,
	}
	f:SetAttribute("Center", stageCenter)
	f:SetAttribute("Radius", floorR)

	block(arenaPos, arenaR + 18)

	-- Fan promenade arches over ArenaRoad
	neonArch(f, CFrame.new(arrive.X, 0, z.Center.Z + 180), CROSS_W + 6, 17, rgb(30, 160, 255), rgb(255, 50, 160), "⚔ BATTLE SHOW")
	neonArch(f, CFrame.new(arrive.X, 0, z.Center.Z + 220), CROSS_W + 6, 17, rgb(255, 50, 160), rgb(30, 160, 255), nil)

	-- 4 Tall Hype Light Towers around the arena diagonal corners
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local tp = z.Center + Vector3.new(sx * 168, 0, sz * 168)
			local tcol = if (sx * sz) > 0 then rgb(30, 160, 255) else rgb(255, 50, 160)
			P(f, Vector3.new(8, 2.4, 8), CFrame.new(tp + Vector3.new(0, 1.2, 0)), CYBER_DARK, { Name = "LightTowerBase", Material = Enum.Material.Metal })
			P(f, Vector3.new(3.8, 42, 3.8), CFrame.new(tp + Vector3.new(0, 22, 0)), CYBER_CHROME, { Name = "LightTowerMast", Material = Enum.Material.Metal })
			P(f, Vector3.new(10, 4.5, 2.2), CFrame.lookAt(tp + Vector3.new(0, 44, 0), z.Center + Vector3.new(0, 20, 0)), CYBER_DARK, { Name = "LightBank", Material = Enum.Material.Metal })
			P(f, Vector3.new(8.5, 3.2, 0.4), CFrame.lookAt(tp + Vector3.new(0, 44, 0), z.Center + Vector3.new(0, 20, 0)) * CFrame.new(0, 0, -1.2), tcol, decorOpts({ Name = "LightFace", Material = Enum.Material.Neon }))
			block(tp, 12)
		end
	end

	-- Media Broadcast Trucks & Tents flanking the south/side promenade
	for _, sx in { -1, 1 } do
		local truckPos = z.Center + Vector3.new(sx * 185, 0, -90)
		local tcf = CFrame.lookAt(truckPos, z.Center)
		cargoVan(f, tcf, rgb(28, 32, 48), if sx < 0 then rgb(30, 160, 255) else rgb(255, 50, 160))
		Cyl(f, (tcf * CFrame.new(0, 8.2, 1.5)).Position, 0.8, 5.2, WHITE, decorOpts({ Name = "SatelliteDish", Material = Enum.Material.Metal }))
		local tentPos = z.Center + Vector3.new(sx * 185, 0, 50)
		P(f, Vector3.new(18, 0.5, 16), CFrame.new(tentPos + Vector3.new(0, 0.25, 0)), CYBER_DARK, { Name = "MediaDeck", Material = Enum.Material.Slate })
		P(f, Vector3.new(18, 1.4, 16), CFrame.new(tentPos + Vector3.new(0, 10, 0)), if sx < 0 then rgb(30, 130, 220) else rgb(210, 40, 135), { Name = "MediaCanopy" })
		for _, px in { -7.5, 7.5 } do
			for _, pz in { -6.5, 6.5 } do
				P(f, Vector3.new(0.8, 9.5, 0.8), CFrame.new(tentPos + Vector3.new(px, 5, pz)), CYBER_CHROME, { Name = "MediaPost", Material = Enum.Material.Metal })
			end
		end
		block(truckPos, 14)
		block(tentPos, 15)
	end

	-- Merch & Snack Kiosks flanking the arrival promenade
	for _, entry in {
		{ x = -90, col = rgb(30, 160, 255), text = "👕 ARENA MERCH" },
		{ x = 90, col = rgb(255, 50, 160), text = "🍿 HYPE SNACKS" },
	} do
		local kp = z.Center + Vector3.new(entry.x, 0, 185)
		local kcf = CFrame.lookAt(kp, Vector3.new(arrive.X, 0, kp.Z))
		P(f, Vector3.new(18, 8, 12), kcf * CFrame.new(0, 4, 0), CYBER_DARK, { Name = "KioskBody", Material = Enum.Material.Metal })
		P(f, Vector3.new(19, 0.8, 14), kcf * CFrame.new(0, 8.4, -0.5), entry.col, decorOpts({ Name = "KioskRoofNeon", Material = Enum.Material.Neon }))
		local ksign = P(f, Vector3.new(16, 3.2, 0.5), kcf * CFrame.new(0, 10.6, -6.2), rgb(16, 16, 28), { Name = "KioskSign" })
		surfaceText(ksign, Enum.NormalId.Front, entry.text, entry.col, nil, 16)
		block(kp, 15)
	end

	-- Outer-loop stunt kickers on west and east straights
	kicker(z.Center + Vector3.new(-(z.HalfX - 45) + 7, ROAD_TOP, 40), Vector3.new(0, 0, -1), 16, 22, rgb(30, 160, 255), "ArenaKickerW")
	ramp(z.Center + Vector3.new(-(z.HalfX - 45) + 7, ROAD_TOP, -45), Vector3.new(0, 0, 1), 16, 4.5, 20, rgb(30, 160, 255), "Landing")
	kicker(z.Center + Vector3.new((z.HalfX - 45) - 7, ROAD_TOP, -40), Vector3.new(0, 0, 1), 16, 22, rgb(255, 50, 160), "ArenaKickerE")
	ramp(z.Center + Vector3.new((z.HalfX - 45) - 7, ROAD_TOP, 45), Vector3.new(0, 0, -1), 16, 4.5, 20, rgb(255, 50, 160), "Landing")

	roadLamps(arrive, Vector3.new(arrive.X, 0, roadEnd.Z + 8), CROSS_W, 50, rgb(255, 120, 140), { Vector3.new(arrive.X, 0, loopNorthZ) })
	for _ = 1, 20 do
		local p = randPoint(z, 18)
		if not isBlocked(p, 6) then
			tree(p)
		end
	end
	islets(z, 8)
end

----------------------------------------------------------------------
-- Biome islands share a layout: the drag strip runs straight through along X (Z = 0), plus a
-- big rounded racetrack loop around the island.
----------------------------------------------------------------------
local function biomeRoads(z: Zone, color: Color3, kind: string, loopW: number)
	road(Vector3.new(z.Center.X - z.HalfX, 0, 0), Vector3.new(z.Center.X + z.HalfX, 0, 0), BOULEVARD_W, kind, true, false, ROAD_TOP + 0.005)
	loopRoadRect(z.Center, z.HalfX - 55, z.HalfZ - 55, 140, loopW, color, kind, true)
	for _, x in { z.Center.X - z.HalfX + 55, z.Center.X + z.HalfX - 55 } do
		table.insert(dashSkip, { P = Vector3.new(x, 0, 0), R = BOULEVARD_W })
	end
end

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
	local c = z.Center
	biomeRoads(z, rgb(150, 110, 80), "DesertRoad", 34)
	-- stunt park north of the drag strip
	local S = CFrame.lookAt(c + Vector3.new(0, 0, 150), c + Vector3.new(-1, 0, 150)) -- local -Z = -X
	P(f, Vector3.new(130, 0.4, 150), S * CFrame.new(0, 0.1, 0), rgb(180, 180, 190), { Name = "StuntFloor", Material = Enum.Material.Concrete })
	P(f, Vector3.new(24, 26, 22), S * CFrame.new(0, 13, -62), rgb(90, 90, 110), { Name = "RampTower" })
	Wedge(f, Vector3.new(24, 26, 64), S * CFrame.new(0, 13, -19) * CFrame.Angles(0, math.pi, 0), RAMP2, { Name = "MegaRamp" })
	local sign = P(f, Vector3.new(34, 9, 1), S * CFrame.new(0, 35, -72), rgb(255, 0, 140), { Name = "StuntSign" })
	surfaceText(sign, Enum.NormalId.Back, "STUNT PARK", WHITE, rgb(255, 0, 140))
	block(S.Position, 105)
	for _, sx in { -1, 1 } do
		local p1 = (S * CFrame.new(sx * 45, 0, 50)).Position
		kicker(Vector3.new(p1.X, ROAD_TOP, p1.Z), flat(S.LookVector), 18, 24, RAMP, "Kicker")
		local p2 = (S * CFrame.new(sx * 45, 0, 0)).Position
		ramp(Vector3.new(p2.X, ROAD_TOP, p2.Z), -flat(S.LookVector), 18, 5, 20, RAMP, "Landing")
	end
	for _, off in { Vector3.new(-30, 0, 55), Vector3.new(30, 0, 55), Vector3.new(-55, 0, -50), Vector3.new(55, 0, -50) } do
		local p = (S * CFrame.new(off)).Position
		barrel(Vector3.new(p.X, ROAD_TOP, p.Z))
	end
	-- kickers on the drag strip and on the loop straights + glowing neon stunt rings
	kicker(c + Vector3.new(-200, ROAD_TOP, 11), Vector3.new(1, 0, 0), 18, 26, RAMP2, "StripKicker")
	ramp(c + Vector3.new(-110, ROAD_TOP, 11), Vector3.new(-1, 0, 0), 18, 5, 24, RAMP2, "Landing")
	stuntRing(f, c + Vector3.new(-155, 16, 11), Vector3.new(1, 0, 0), 11, RAMP2, CYBER_CYAN)
	kicker(c + Vector3.new(0, ROAD_TOP, -(z.HalfZ - 55) + 8), Vector3.new(-1, 0, 0), 16, 24, RAMP, "LoopKicker")
	stuntRing(f, c + Vector3.new(-42, 15, -(z.HalfZ - 55) + 8), Vector3.new(-1, 0, 0), 10, RAMP, GOLD)
	kicker(c + Vector3.new(z.HalfX - 55 - 8, ROAD_TOP, -120), Vector3.new(0, 0, 1), 16, 24, RAMP, "LoopKicker")

	-- Giant Synthwave Sun Arches spanning the drag strip
	for _, sx in { -320, 180 } do
		neonArch(f, CFrame.lookAt(c + Vector3.new(sx, 0, 0), c + Vector3.new(sx + 10, 0, 0)), BOULEVARD_W + 10, 26, rgb(255, 120, 30), rgb(255, 40, 160), if sx > 0 then "☀ NEON DESERT" else nil)
	end

	-- Glowing Cyan Cyber Oasis Pool + Palm Clusters (south-west quadrant)
	local oasis = c + Vector3.new(-220, 0, -155)
	Cyl(f, oasis + Vector3.new(0, 0.25, 0), 0.6, 112, rgb(215, 175, 110), { Name = "OasisShore", Material = Enum.Material.Sand })
	Cyl(f, oasis + Vector3.new(0, 0.35, 0), 0.5, 92, CYBER_CYAN, decorOpts({ Name = "OasisWater", Material = Enum.Material.Glass, Transparency = 0.28 }))
	Cyl(f, oasis + Vector3.new(0, 0.55, 0), 0.18, 94, CYBER_CYAN, decorOpts({ Name = "OasisRimGlow", Material = Enum.Material.Neon }))
	block(oasis, 62)
	for i = 0, 7 do
		local pp = oasis + polar(58, i * 45)
		if not isBlocked(pp, 6) then
			palmTree(pp, rng:NextNumber(1.0, 1.35))
		end
	end

	-- Glowing Neon Cyber Pyramid (south-east quadrant)
	local pyr = c + Vector3.new(220, 0, -155)
	for step = 0, 6 do
		local sw = 68 - step * 8.5
		local sy = 2.8 + step * 5.6
		P(f, Vector3.new(sw, 5.6, sw), CFrame.new(pyr + Vector3.new(0, sy, 0)), rgb(24, 22, 34), { Name = "CyberPyramid", Material = Enum.Material.Basalt })
		P(f, Vector3.new(sw + 0.5, 0.45, sw + 0.5), CFrame.new(pyr + Vector3.new(0, sy + 2.6, 0)), if step % 2 == 0 then rgb(255, 170, 40) else CYBER_PINK, decorOpts({ Name = "PyramidNeon", Material = Enum.Material.Neon }))
	end
	P(f, Vector3.new(8, 8, 8), CFrame.new(pyr + Vector3.new(0, 46, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(35)), CYBER_CYAN, decorOpts({ Name = "PyramidCrystal", Material = Enum.Material.Neon }))
	block(pyr, 48)

	-- Cyber Fuel Station (north-west quadrant)
	local gas = c + Vector3.new(-250, 0, 155)
	P(f, Vector3.new(44, 0.6, 30), CFrame.new(gas + Vector3.new(0, 0.3, 0)), rgb(55, 58, 72), { Name = "FuelPad", Material = Enum.Material.Concrete })
	P(f, Vector3.new(46, 2.2, 32), CFrame.new(gas + Vector3.new(0, 14, 0)), CYBER_DARK, { Name = "FuelCanopy", Material = Enum.Material.Metal })
	P(f, Vector3.new(46.6, 0.5, 32.6), CFrame.new(gas + Vector3.new(0, 15.2, 0)), rgb(255, 150, 30), decorOpts({ Name = "FuelCanopyGlow", Material = Enum.Material.Neon }))
	local fsign = P(f, Vector3.new(30, 5, 1.2), CFrame.new(gas + Vector3.new(0, 17.5, -15.5)), CYBER_DARK, { Name = "FuelSign" })
	surfaceText(fsign, Enum.NormalId.Front, "⛽ NITRO FUEL", rgb(255, 190, 40), nil, 16)
	surfaceText(fsign, Enum.NormalId.Back, "⛽ NITRO FUEL", rgb(255, 190, 40), nil, 16)
	for _, px in { -14, 0, 14 } do
		P(f, Vector3.new(2.2, 13, 2.2), CFrame.new(gas + Vector3.new(px, 6.8, -8)), CYBER_CHROME, { Name = "FuelPost", Material = Enum.Material.Metal })
		P(f, Vector3.new(3.2, 5.5, 2.6), CFrame.new(gas + Vector3.new(px, 3.2, 4)), rgb(255, 95, 40), { Name = "FuelPump", Material = Enum.Material.Metal })
	end
	block(gas, 32)

	-- Glowing Cyber Obelisks around outer desert corners
	for _, op in { c + Vector3.new(280, 0, 165), c + Vector3.new(-350, 0, -150), c + Vector3.new(340, 0, -90) } do
		if not isBlocked(op, 10) then
			P(f, Vector3.new(8, 3, 8), CFrame.new(op + Vector3.new(0, 1.5, 0)), CYBER_DARK, { Name = "ObeliskBase", Material = Enum.Material.Basalt })
			P(f, Vector3.new(4.5, 26, 4.5), CFrame.new(op + Vector3.new(0, 16, 0)), rgb(32, 28, 44), { Name = "Obelisk", Material = Enum.Material.SmoothPlastic })
			P(f, Vector3.new(4.8, 0.5, 4.8), CFrame.new(op + Vector3.new(0, 22, 0)), rgb(255, 170, 40), decorOpts({ Name = "ObeliskRune", Material = Enum.Material.Neon }))
			P(f, Vector3.new(3.2, 3.2, 3.2), CFrame.new(op + Vector3.new(0, 31, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(45)), CYBER_CYAN, decorOpts({ Name = "ObeliskTip", Material = Enum.Material.Neon }))
			block(op, 10)
		end
	end

	-- mesas + cacti + palms
	for _ = 1, 14 do
		local p = randPoint(z, 30)
		if not isBlocked(p, 18) then
			mesa(f, p, rng:NextNumber(22, 38), rng:NextNumber(26, 54))
		end
	end
	for _ = 1, 75 do
		local p = randPoint(z, 12)
		if not isBlocked(p, 6) then
			cactus(p)
		end
	end
	roadLamps(c + Vector3.new(-z.HalfX + 20, 0, 0), c + Vector3.new(z.HalfX - 20, 0, 0), BOULEVARD_W, 80, rgb(255, 170, 60), {
		c + Vector3.new(-200, 0, 0),
		c + Vector3.new(-110, 0, 0),
		c + Vector3.new(-320, 0, 0),
		c + Vector3.new(180, 0, 0),
		c + Vector3.new(-(z.HalfX - 55), 0, 0),
		c + Vector3.new(z.HalfX - 55, 0, 0),
	})
	billboard(c + Vector3.new(-200, 0, -z.HalfZ + 22), c, 26, 10, 12, rgb(255, 150, 40))
	islets(z, 10)
end

local function buildFrost(z: Zone)
	local f = folder("Frost", folders.Biomes)
	local c = z.Center
	biomeRoads(z, rgb(170, 190, 215), "FrostRoad", 32)
	local lake = c + Vector3.new(-120, 0, 140)
	Cyl(f, lake + Vector3.new(0, 0.15, 0), 0.4, 120, rgb(170, 220, 255), { Name = "FrozenLake", Material = Enum.Material.Ice, Reflectance = 0.2 })
	block(lake, 62)
	table.insert(crateSpawnPoints, Vector3.new(lake.X, ROAD_TOP, lake.Z))
	-- ski jump (south half): wooden tower, icy in-run, kicker lip
	local d = Vector3.new(1, 0, 0)
	local base = c + Vector3.new(80, 0, -160)
	P(f, Vector3.new(14, 32, 20), CFrame.lookAt(base - d * 44 + Vector3.new(0, 16, 0), base + Vector3.new(0, 16, 0)), rgb(120, 85, 60), { Name = "JumpTower", Material = Enum.Material.WoodPlanks })
	Wedge(f, Vector3.new(18, 32, 44), CFrame.lookAt(base - d * 15 + Vector3.new(0, 16, 0), base - d * 15 + Vector3.new(0, 16, 0) + d) * CFrame.Angles(0, math.pi, 0), rgb(230, 240, 255), { Name = "InRun", Material = Enum.Material.Ice })
	kicker(Vector3.new(base.X, ROAD_TOP, base.Z) + d * 17, d, 18, 20, rgb(130, 220, 255), "SkiKicker")
	stuntRing(f, Vector3.new(base.X, 18, base.Z) + d * 42, d, 11, CYBER_CYAN, WHITE)
	block(base - d * 20, 40)

	kicker(c + Vector3.new(200, ROAD_TOP, -11), Vector3.new(-1, 0, 0), 18, 26, rgb(130, 220, 255), "StripKicker")
	ramp(c + Vector3.new(110, ROAD_TOP, -11), Vector3.new(1, 0, 0), 18, 5, 24, rgb(130, 220, 255), "Landing")
	stuntRing(f, c + Vector3.new(155, 16, -11), Vector3.new(-1, 0, 0), 11, CYBER_CYAN, rgb(120, 255, 210))

	-- Neon Aurora Sky-Arches over the drag strip
	for _, ax in { -280, 20 } do
		neonArch(f, CFrame.lookAt(c + Vector3.new(ax, 0, 0), c + Vector3.new(ax + 10, 0, 0)), BOULEVARD_W + 10, 26, CYBER_CYAN, rgb(110, 255, 200), if ax > 0 then "❄ FROST PEAKS" else nil)
	end

	-- Cyber Ski Lodge & Igloos (north-east overlooking the frozen lake)
	local lodge = c + Vector3.new(210, 0, 155)
	local lcf = CFrame.lookAt(lodge, lake)
	P(f, Vector3.new(44, 2, 34), lcf * CFrame.new(0, 1, 0), rgb(90, 62, 42), { Name = "LodgeDeck", Material = Enum.Material.WoodPlanks })
	P(f, Vector3.new(36, 16, 26), lcf * CFrame.new(0, 10, 0), rgb(115, 78, 50), { Name = "LodgeBody", Material = Enum.Material.WoodPlanks })
	Wedge(f, Vector3.new(40, 12, 14), lcf * CFrame.new(0, 24, -7) * CFrame.Angles(0, math.pi, 0), WHITE, { Name = "LodgeRoof", Material = Enum.Material.Snow })
	Wedge(f, Vector3.new(40, 12, 14), lcf * CFrame.new(0, 24, 7), WHITE, { Name = "LodgeRoof", Material = Enum.Material.Snow })
	P(f, Vector3.new(22, 8, 0.6), lcf * CFrame.new(0, 10, -13.2), rgb(255, 215, 120), decorOpts({ Name = "LodgeWindow", Material = Enum.Material.Neon, Transparency = 0.15 }))
	P(f, Vector3.new(38, 0.4, 28), lcf * CFrame.new(0, 18.2, 0), CYBER_CYAN, decorOpts({ Name = "LodgeNeon", Material = Enum.Material.Neon }))
	local lsign = P(f, Vector3.new(26, 4.5, 1), lcf * CFrame.new(0, 20.5, -13.5), CYBER_DARK, { Name = "LodgeSign" })
	surfaceText(lsign, Enum.NormalId.Front, "🏔 FROST LODGE", CYBER_CYAN, nil, 16)
	block(lodge, 32)
	for _, ioff in { Vector3.new(125, 0, 175), Vector3.new(145, 0, 130) } do
		local ig = c + ioff
		if not isBlocked(ig, 12) then
			Ball(f, ig + Vector3.new(0, 1, 0), 18, WHITE, { Name = "Igloo", Material = Enum.Material.Ice })
			P(f, Vector3.new(6, 6, 6), CFrame.lookAt(ig + Vector3.new(0, 3, 0), lake), rgb(210, 240, 255), { Name = "IglooTunnel", Material = Enum.Material.Ice })
			block(ig, 12)
		end
	end

	-- Towering Translucent Glowing Ice Crystal Spires & Frozen Cascade Cliffs
	for _, cp in { c + Vector3.new(-285, 0, 150), c + Vector3.new(275, 0, -145), c + Vector3.new(-265, 0, -155) } do
		if not isBlocked(cp, 18) then
			for j = 1, 5 do
				local h = rng:NextNumber(26, 52)
				local off = polar(rng:NextNumber(0, 11), j * 72)
				P(f, Vector3.new(6, h, 6), CFrame.new(cp + off + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(rng:NextNumber(-0.22, 0.22), j, rng:NextNumber(-0.22, 0.22)), rgb(140, 230, 255), { Name = "CrystalSpire", Material = Enum.Material.Glass, Transparency = 0.2 })
			end
			local core = Ball(f, cp + Vector3.new(0, 8, 0), 7, CYBER_CYAN, decorOpts({ Name = "CrystalCore", Material = Enum.Material.Neon }))
			local coreLight = Instance.new("PointLight")
			coreLight.Color = CYBER_CYAN
			coreLight.Range = 36
			coreLight.Brightness = 1.3
			coreLight.Parent = core
			block(cp, 19)
		end
	end
	-- Frozen cascade cliff (south-west corner)
	local cliff = c + Vector3.new(-355, 0, -210)
	if not isBlocked(cliff, 24) then
		P(f, Vector3.new(44, 38, 28), CFrame.new(cliff + Vector3.new(0, 19, 0)) * CFrame.Angles(0, 0.3, 0), rgb(85, 98, 120), { Name = "FrozenCliff", Material = Enum.Material.Slate })
		P(f, Vector3.new(46, 3, 30), CFrame.new(cliff + Vector3.new(0, 39, 0)) * CFrame.Angles(0, 0.3, 0), WHITE, { Name = "CliffSnow", Material = Enum.Material.Snow })
		P(f, Vector3.new(12, 38, 2.5), CFrame.new(cliff + Vector3.new(4, 19, 13.5)) * CFrame.Angles(0, 0.3, 0), CYBER_CYAN, decorOpts({ Name = "FrozenCascade", Material = Enum.Material.Neon, Transparency = 0.25 }))
		block(cliff, 28)
	end

	-- Icy Stunt Jump Park pad (south-west inner quadrant)
	local ipark = c + Vector3.new(-170, 0, -155)
	if not isBlocked(ipark, 32) then
		P(f, Vector3.new(72, 0.4, 54), CFrame.new(ipark + Vector3.new(0, 0.1, 0)), rgb(180, 230, 255), { Name = "IceJumpPark", Material = Enum.Material.Ice })
		kicker(Vector3.new(ipark.X - 18, ROAD_TOP, ipark.Z), Vector3.new(1, 0, 0), 16, 22, CYBER_CYAN, "IceParkKicker")
		stuntRing(f, Vector3.new(ipark.X + 8, 14, ipark.Z), Vector3.new(1, 0, 0), 9, CYBER_CYAN, CYBER_PURPLE)
		block(ipark, 38)
	end

	for _ = 1, 24 do
		local p = randPoint(z, 20)
		if not isBlocked(p, 8) then
			local h = rng:NextNumber(14, 34)
			P(f, Vector3.new(4, h, 4), CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)), rgb(160, 230, 255), { Name = "IceSpike", Material = Enum.Material.Ice, Transparency = 0.15 })
			block(p, 3.5)
		end
	end
	for _ = 1, 90 do
		local p = randPoint(z, 12)
		if not isBlocked(p, 6) then
			pine(p)
		end
	end
	for _ = 1, 16 do
		local p = randPoint(z, 20)
		if not isBlocked(p, 5) then
			snowman(p)
		end
	end
	local emitter = P(f, Vector3.new(z.HalfX * 1.8, 1, z.HalfZ * 1.8), CFrame.new(c + Vector3.new(0, 80, 0)), WHITE, decorOpts({ Name = "SnowEmitter", Transparency = 1 }))
	local snow = Instance.new("ParticleEmitter")
	snow.Rate = 90
	snow.Lifetime = NumberRange.new(9, 11)
	snow.Speed = NumberRange.new(5, 9)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.SpreadAngle = Vector2.new(15, 15)
	snow.Size = NumberSequence.new(0.35)
	snow.Color = ColorSequence.new(WHITE)
	snow.Parent = emitter
	roadLamps(c + Vector3.new(-z.HalfX + 20, 0, 0), c + Vector3.new(z.HalfX - 20, 0, 0), BOULEVARD_W, 80, rgb(150, 220, 255), {
		c + Vector3.new(200, 0, 0),
		c + Vector3.new(110, 0, 0),
		c + Vector3.new(-280, 0, 0),
		c + Vector3.new(20, 0, 0),
		c + Vector3.new(-(z.HalfX - 55), 0, 0),
		c + Vector3.new(z.HalfX - 55, 0, 0),
	})
	islets(z, 10)
end

local function buildLava(z: Zone)
	local f = folder("Lava", folders.Biomes)
	local c = z.Center
	biomeRoads(z, rgb(40, 35, 35), "LavaRoad", 32)
	local V = c + Vector3.new(60, 0, 150)
	local layers = { { 110, 12 }, { 86, 12 }, { 64, 12 }, { 46, 10 }, { 32, 9 } }
	local y = 0
	for i, l in layers do
		Cyl(f, V + Vector3.new(0, y + l[2] / 2, 0), l[2], l[1], if i % 2 == 0 then rgb(60, 45, 40) else rgb(45, 35, 32), { Name = "Volcano", Material = Enum.Material.Basalt })
		y += l[2]
	end
	local crater = Cyl(f, V + Vector3.new(0, y + 0.3, 0), 0.6, 26, rgb(255, 90, 20), decorOpts({ Name = "Crater", Material = Enum.Material.Neon }))
	local fire = Instance.new("Fire")
	fire.Size = 22
	fire.Heat = 22
	fire.Parent = crater
	local smoke = Instance.new("Smoke")
	smoke.RiseVelocity = 12
	smoke.Size = 34
	smoke.Color = rgb(60, 55, 55)
	smoke.Opacity = 0.25
	smoke.Parent = crater
	local glow = Instance.new("PointLight")
	glow.Color = rgb(255, 120, 40)
	glow.Range = 50
	glow.Brightness = 1.5
	glow.Parent = crater
	block(V, 62)

	-- Crater rim monuments + caution chevron barriers around volcano base
	for i = 0, 5 do
		local ang = i * 60
		local mp = V + polar(62, ang)
		if not isBlocked(mp, 5) then
			P(f, Vector3.new(4, 14, 4), CFrame.lookAt(mp + Vector3.new(0, 7, 0), V + Vector3.new(0, 7, 0)), rgb(24, 20, 26), { Name = "CraterPylon", Material = Enum.Material.Basalt })
			P(f, Vector3.new(1.2, 12, 1.2), CFrame.lookAt(mp + Vector3.new(0, 7, 0), V + Vector3.new(0, 7, 0)) * CFrame.new(0, 0, 2.1), rgb(255, 95, 20), decorOpts({ Name = "CraterPylonNeon", Material = Enum.Material.Neon }))
		end
		local bp = V + polar(68, ang + 30)
		if not isBlocked(bp, 4) then
			local bcf = CFrame.lookAt(bp, V)
			P(f, Vector3.new(12, 2.2, 1.2), bcf * CFrame.new(0, 1.1, 0), rgb(35, 30, 32), { Name = "CautionBarrier", Material = Enum.Material.Metal })
			P(f, Vector3.new(12.2, 0.5, 1.3), bcf * CFrame.new(0, 1.8, 0), rgb(255, 170, 20), decorOpts({ Name = "CautionChevron", Material = Enum.Material.Neon }))
		end
	end

	-- Cyber Geothermal Power Towers (south-west & north-east quadrants)
	for _, gp in { c + Vector3.new(-215, 0, -145), c + Vector3.new(235, 0, 145) } do
		if not isBlocked(gp, 22) then
			Cyl(f, gp + Vector3.new(0, 2, 0), 4, 30, CYBER_DARK, { Name = "ThermalBase", Material = Enum.Material.Metal })
			Cyl(f, gp + Vector3.new(0, 22, 0), 38, 16, rgb(42, 38, 44), { Name = "ThermalTower", Material = Enum.Material.Metal })
			for _, ry in { 12, 24, 36 } do
				Cyl(f, gp + Vector3.new(0, ry, 0), 1.2, 19, rgb(255, 95, 20), decorOpts({ Name = "ThermalRing", Material = Enum.Material.Neon }))
			end
			Cyl(f, gp + Vector3.new(0, 44, 0), 8, 11, rgb(255, 120, 30), decorOpts({ Name = "ThermalCore", Material = Enum.Material.Neon }))
			block(gp, 22)
		end
	end

	-- Towering Jagged Obsidian Spires with glowing magma veins
	for _, sp in { c + Vector3.new(-225, 0, 145), c + Vector3.new(235, 0, -140), c + Vector3.new(0, 0, -150) } do
		if not isBlocked(sp, 18) then
			for j = 1, 4 do
				local h = rng:NextNumber(30, 56)
				local off = polar(rng:NextNumber(0, 9), j * 90)
				local scf = CFrame.new(sp + off + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), j, rng:NextNumber(-0.2, 0.2))
				P(f, Vector3.new(7, h, 7), scf, rgb(20, 16, 28), { Name = "ObsidianSpire", Material = Enum.Material.Glass })
				P(f, Vector3.new(1.2, h - 6, 7.3), scf, rgb(255, 80, 15), decorOpts({ Name = "MagmaVein", Material = Enum.Material.Neon }))
			end
			block(sp, 18)
		end
	end

	-- Warning Cyber Gate Arch on the drag strip
	neonArch(f, CFrame.lookAt(c + Vector3.new(200, 0, 0), c + Vector3.new(210, 0, 0)), BOULEVARD_W + 10, 25, rgb(255, 90, 20), rgb(255, 200, 40), "🔥 LAVA RIFT")

	for _ = 1, 9 do
		local p = randPoint(z, 50)
		if not isBlocked(p, 16) then
			local r = rng:NextNumber(10, 18)
			local pool = Cyl(f, p + Vector3.new(0, 0.12, 0), 0.3, r * 2, rgb(255, 100, 20), decorOpts({ Name = "LavaPool", Material = Enum.Material.CrackedLava }))
			local l = Instance.new("PointLight")
			l.Color = rgb(255, 110, 30)
			l.Range = 22
			l.Brightness = 0.9
			l.Parent = pool
			table.insert(lavaPools, { P = flat(p), R = r })
			block(p, r + 2)
		end
	end
	for _ = 1, 45 do
		local p = randPoint(z, 10)
		if not isBlocked(p, 3) then
			local len = rng:NextNumber(8, 24)
			P(f, Vector3.new(0.8, 0.1, len), CFrame.new(p + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), rgb(255, 110, 20), decorOpts({ Name = "LavaCrack", Material = Enum.Material.Neon }))
		end
	end
	for _ = 1, 24 do
		local p = randPoint(z, 18)
		if not isBlocked(p, 6) then
			local h = rng:NextNumber(10, 26)
			P(f, Vector3.new(4, h, 4), CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6), 0), rgb(25, 20, 35), { Name = "Obsidian", Material = Enum.Material.Glass })
			block(p, 4)
		end
	end
	for _ = 1, 30 do
		local p = randPoint(z, 14)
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
	kicker(c + Vector3.new(-160, ROAD_TOP, 11), Vector3.new(1, 0, 0), 18, 26, rgb(255, 90, 20), "StripKicker")
	ramp(c + Vector3.new(-70, ROAD_TOP, 11), Vector3.new(-1, 0, 0), 18, 5, 24, rgb(255, 90, 20), "Landing")
	stuntRing(f, c + Vector3.new(-115, 16, 11), Vector3.new(1, 0, 0), 11, rgb(255, 90, 20), GOLD)
	kicker(c + Vector3.new(0, ROAD_TOP, -(z.HalfZ - 55) - 8), Vector3.new(1, 0, 0), 16, 24, rgb(255, 90, 20), "LoopKicker")
	stuntRing(f, c + Vector3.new(42, 15, -(z.HalfZ - 55) - 8), Vector3.new(1, 0, 0), 10, rgb(255, 90, 20), rgb(255, 40, 80))
	roadLamps(c + Vector3.new(-z.HalfX + 20, 0, 0), c + Vector3.new(z.HalfX - 20, 0, 0), BOULEVARD_W, 90, rgb(255, 120, 40), {
		c + Vector3.new(-160, 0, 0),
		c + Vector3.new(-70, 0, 0),
		c + Vector3.new(200, 0, 0),
		c + Vector3.new(-(z.HalfX - 55), 0, 0),
		c + Vector3.new(z.HalfX - 55, 0, 0),
	})
	islets(z, 8)
end

local function buildCloudKingdom(z: Zone)
	local f = folder("CloudKingdom", folders.Biomes)
	local c = z.Center
	biomeRoads(z, rgb(255, 220, 120), "GoldRoad", 32)
	-- golden temple north of the strip, facing it
	local T = CFrame.lookAt(c + Vector3.new(0, 0, 120), c + Vector3.new(0, 0, 300)) -- local +Z = -Z world (towards the strip)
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
	block(T.Position, 42)
	hqTower(f, c + Vector3.new(-140, 0, -150), c + Vector3.new(-140, 0, 0))

	-- Giant Golden Trophy Monument (north-west)
	local gpPos = c + Vector3.new(-215, 0, 145)
	Cyl(f, gpPos + Vector3.new(0, 1.5, 0), 3, 28, rgb(255, 250, 240), { Name = "TrophyMonBase", Material = Enum.Material.Marble })
	Cyl(f, gpPos + Vector3.new(0, 3.2, 0), 0.5, 29, GOLD, decorOpts({ Name = "TrophyMonRing", Material = Enum.Material.Neon }))
	Cyl(f, gpPos + Vector3.new(0, 5.5, 0), 4, 12, GOLD, { Name = "TrophyFoot", Material = Enum.Material.Foil })
	Cyl(f, gpPos + Vector3.new(0, 11.5, 0), 8, 3, GOLD, { Name = "TrophyStem", Material = Enum.Material.Foil })
	local cup = Ball(f, gpPos + Vector3.new(0, 21, 0), 16, GOLD, { Name = "TrophyCup", Material = Enum.Material.Foil })
	Cyl(f, gpPos + Vector3.new(0, 28, 0), 1.2, 15, rgb(255, 235, 150), decorOpts({ Name = "TrophyRim", Material = Enum.Material.Neon }))
	for _, sx in { -1, 1 } do
		P(f, Vector3.new(3, 9, 1.6), CFrame.new(gpPos + Vector3.new(sx * 9, 21, 0)), GOLD, { Name = "TrophyHandle", Material = Enum.Material.Foil })
	end
	bigBillboardText(cup, "🏆 GOLDEN CREATOR", GOLD, rgb(95, 60, 0), Vector2.new(24, 4.5), 14, 300)
	block(gpPos, 20)

	-- Golden Cyber-Marble Sky Pavilions (east side)
	for _, sp in { c + Vector3.new(210, 0, 140), c + Vector3.new(205, 0, -145) } do
		if not isBlocked(sp, 24) then
			Cyl(f, sp + Vector3.new(0, 1.2, 0), 2.4, 32, rgb(255, 250, 240), { Name = "PavilionFloor", Material = Enum.Material.Marble })
			for i = 0, 5 do
				local colPos = sp + polar(12, i * 60)
				Cyl(f, colPos + Vector3.new(0, 10, 0), 16, 2.2, rgb(255, 252, 245), { Name = "PavilionPillar", Material = Enum.Material.Marble })
			end
			Cyl(f, sp + Vector3.new(0, 19, 0), 2, 34, GOLD, { Name = "PavilionRoof", Material = Enum.Material.Foil })
			Ball(f, sp + Vector3.new(0, 23, 0), 6, CYBER_CYAN, decorOpts({ Name = "PavilionOrb", Material = Enum.Material.Neon }))
			block(sp, 22)
		end
	end

	-- Flanking VIP Golden Fountains & Marble Colonnades
	for _, sx in { -95, 95 } do
		local fp = c + Vector3.new(sx, 0, 120)
		if not isBlocked(fp, 14) then
			Cyl(f, fp + Vector3.new(0, 0.8, 0), 1.6, 20, rgb(255, 250, 240), { Name = "VipFountain", Material = Enum.Material.Marble })
			Cyl(f, fp + Vector3.new(0, 1.8, 0), 0.4, 17, CYBER_CYAN, decorOpts({ Name = "VipFountainWater", Material = Enum.Material.Glass, Transparency = 0.25 }))
			local orb = Ball(f, fp + Vector3.new(0, 6.5, 0), 3.4, GOLD, decorOpts({ Name = "VipFountainOrb", Material = Enum.Material.Neon }))
			local spk = Instance.new("ParticleEmitter")
			spk.Rate = 22
			spk.Speed = NumberRange.new(8, 14)
			spk.SpreadAngle = Vector2.new(30, 30)
			spk.Acceleration = Vector3.new(0, -24, 0)
			spk.Lifetime = NumberRange.new(0.8, 1.3)
			spk.Color = ColorSequence.new(GOLD, WHITE)
			spk.Size = NumberSequence.new(0.5, 0.1)
			spk.EmissionDirection = Enum.NormalId.Top
			spk.Parent = orb
			block(fp, 13)
		end
	end
	for _, cx in { -280, -200, 200, 280 } do
		for _, sz in { -34, 34 } do
			local p = c + Vector3.new(cx, 0, sz)
			if not isBlocked(p, 4) then
				Cyl(f, p + Vector3.new(0, 9, 0), 18, 2.4, rgb(255, 250, 240), { Name = "ColonnadePillar", Material = Enum.Material.Marble })
				Ball(f, p + Vector3.new(0, 19.2, 0), 2.8, GOLD, decorOpts({ Name = "ColonnadeOrb", Material = Enum.Material.Neon }))
				block(p, 4)
			end
		end
	end

	-- Floating Halo Cloud Rings high above Cloud Kingdom
	for idx, hp in { c + Vector3.new(-100, 72, 60), c + Vector3.new(120, 82, -40), c + Vector3.new(0, 92, 0) } do
		local hr = 24 + idx * 5
		for s = 0, 15 do
			local a = (s / 16) * math.pi * 2
			local rcf = CFrame.new(hp + Vector3.new(hr * math.cos(a), 0, hr * math.sin(a))) * CFrame.Angles(0, -a, 0)
			P(f, Vector3.new(1.5, 1.5, 2 * math.pi * hr / 16 + 0.5), rcf, if s % 2 == 0 then GOLD else WHITE, decorOpts({ Name = "CloudHaloRing", Material = Enum.Material.Neon }))
		end
	end

	local rainbow = { rgb(255, 70, 70), rgb(255, 160, 40), rgb(255, 230, 60), rgb(80, 220, 90), rgb(70, 160, 255), rgb(160, 90, 255) }
	-- rainbow arches spanning the drag strip
	for _, x in { -150, 150 } do
		local center = CFrame.new(c + Vector3.new(x, 0, 0)) * CFrame.Angles(0, math.pi / 2, 0)
		for i, col in rainbow do
			local R = 36 - i * 1.3
			local segs = 16
			for s = 0, segs - 1 do
				local a = math.pi * (s + 0.5) / segs
				local cf = center * CFrame.new(R * math.cos(a), R * math.sin(a), 0) * CFrame.Angles(0, 0, a + math.pi / 2)
				P(f, Vector3.new(math.pi * R / segs + 0.3, 1.3, 1.3), cf, col, decorOpts({ Name = "Rainbow", Material = Enum.Material.Neon }))
			end
		end
	end
	for _ = 1, 45 do
		local p = randPoint(z, 14)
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
	kicker(c + Vector3.new(60, ROAD_TOP, -11), Vector3.new(-1, 0, 0), 18, 26, GOLD, "StripKicker")
	ramp(c + Vector3.new(-30, ROAD_TOP, -11), Vector3.new(1, 0, 0), 18, 5, 24, GOLD, "Landing")
	stuntRing(f, c + Vector3.new(15, 16, -11), Vector3.new(-1, 0, 0), 11, GOLD, CYBER_CYAN)
	roadLamps(c + Vector3.new(-z.HalfX + 20, 0, 0), c + Vector3.new(z.HalfX - 20, 0, 0), BOULEVARD_W, 80, GOLD, {
		c + Vector3.new(60, 0, 0),
		c + Vector3.new(-30, 0, 0),
		c + Vector3.new(-150, 0, 0),
		c + Vector3.new(150, 0, 0),
		c + Vector3.new(-(z.HalfX - 55), 0, 0),
		c + Vector3.new(z.HalfX - 55, 0, 0),
	})
	islets(z, 8)
end
-- Viral Run island: only the drive-in road; everything else is built by ViralRunService
local function buildViralRoad(z: Zone)
	local south = z.Center - Vector3.new(0, 0, z.HalfZ)
	road(south, south + Vector3.new(0, 0, 95), CROSS_W, "ViralRoad", true)
	islets(z, 8)
end

-- pier in the hub + the whole VIP island (models: IslandDecor/VipIsland)
local function buildVip(z: Zone)
	local VipIsland = require(script.Parent.Parent.IslandDecor.VipIsland)
	local hubEdge = Vector3.new(AVE_X, 0, HUB_HALF_Z)
	local islandEdge = z.Center - Vector3.new(0, 0, z.HalfZ)
	local parent = folder("Vip", folders.Biomes)
	VipIsland.Pier(parent, hubEdge, Vector3.new(0, 0, 1), true)
	VipIsland.Pier(parent, islandEdge, Vector3.new(0, 0, -1), false)
	local gifts, jackpots = VipIsland.Build({
		Zone = z,
		Parent = parent,
		Block = block,
		IsBlocked = isBlocked,
		Breakable = function(model: Model)
			registerBreakable(model, folders.Breakables)
		end,
	})
	vipInfo = { HubEdge = hubEdge, IslandEdge = islandEdge, Gifts = gifts, Jackpots = jackpots }
	islets(z, 7)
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
	-- bright shadows come from the ambient light; a stronger sun would burn out white and neon parts
	Lighting.Brightness = 2
	Lighting.Ambient = rgb(130, 130, 142)
	Lighting.OutdoorAmbient = rgb(175, 176, 190)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.35
	Lighting.EnvironmentSpecularScale = 0.25
	Lighting.ExposureCompensation = 0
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
	cc.Name = "MapColor" -- UI/SceneLight looks it up: cutscenes keep their own grading
	cc.Saturation = 0.02
	cc.Contrast = 0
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
	-- ... and on under the long Viral Run island in the north
	for gx = -2, 1 do
		P(f, Vector3.new(2048, 4, 2048), CFrame.new(gx * 2040, -170, 3 * 2040), rgb(245, 248, 255), decorOpts({ Name = "CloudSea", Transparency = 0.1, CastShadow = false }))
	end
	for _ = 1, 110 do
		local pos = Vector3.new(rng:NextNumber(-3600, 3600), rng:NextNumber(-150, -70), rng:NextNumber(-1500, 1500))
		cloudPuff(pos, rng:NextNumber(1.2, 2.6))
	end
	for _ = 1, 25 do
		local pos = Vector3.new(rng:NextNumber(-3600, 3600), rng:NextNumber(90, 180), rng:NextNumber(-1500, 1500))
		cloudPuff(pos, rng:NextNumber(1.5, 3))
	end
end

----------------------------------------------------------------------
-- Zones setup + build
----------------------------------------------------------------------
local function setupZones()
	for _, def in ISLAND_DEFS do
		local z: Zone = {
			Id = def.Id,
			Name = def.Name,
			MinLevel = def.MinLevel,
			Center = def.Center,
			HalfX = def.Half.X,
			HalfZ = def.Half.Y,
			Radius = math.max(def.Half.X, def.Half.Y),
			Color = def.Color,
			Biome = def.Biome,
			From = def.From,
			InDir = Vector3.new(0, 0, 1),
			Frame = CFrame.new(def.Center),
			GateBack = nil,
			Height = def.Height or 0,
		}
		table.insert(zones, z)
		zoneById[z.Id] = z
	end
	for _, z in zones do
		if z.From then
			local parent = zoneById[z.From]
			local dv = parent.Center - z.Center
			z.InDir = if math.abs(dv.X) > math.abs(dv.Z) then Vector3.new(math.sign(dv.X), 0, 0) else Vector3.new(0, 0, math.sign(dv.Z))
			z.Frame = CFrame.lookAt(z.Center, z.Center - z.InDir) -- local +Z = InDir
		end
	end
end

-- nearest island to an XZ point (distance to its rectangle)
local function nearestZone(p: Vector3): Zone?
	local best: Zone? = nil
	local bestD = math.huge
	for _, z in zones do
		local dx = math.max(0, math.abs(p.X - z.Center.X) - z.HalfX)
		local dz = math.max(0, math.abs(p.Z - z.Center.Z) - z.HalfZ)
		local dd = dx * dx + dz * dz
		if dd < bestD then
			bestD = dd
			best = z
		end
	end
	return best
end

-- Every builder works at Y = 0. This lifts/lowers each island's content to the island's Height:
-- models move with PivotTo (welds, breakable templates stay consistent), loose parts by CFrame.
-- Bridges + gates are already built at their real heights. In the cloud folder only the parts that
-- islands added (islets, biome clouds) move: `cloudKeep` = the cloud sea, which stays put.
local function liftIslands(map: Instance, cloudKeep: { [Instance]: boolean })
	local skip = { [folders.Bridges] = true, [folders.Gates] = true }
	local moved: { [Instance]: number } = {}
	local function shiftOf(pos: Vector3): number
		local z = nearestZone(pos)
		return if z then z.Height else 0
	end
	local function walk(parent: Instance)
		for _, child in parent:GetChildren() do
			if skip[child] or cloudKeep[child] then
				continue
			end
			if child:IsA("Model") then
				local dy = shiftOf(child:GetPivot().Position)
				if dy ~= 0 then
					child:PivotTo(child:GetPivot() + Vector3.new(0, dy, 0))
					moved[child] = dy
				end
			elseif child:IsA("BasePart") then
				local dy = shiftOf(child.Position)
				if dy ~= 0 then
					child.CFrame += Vector3.new(0, dy, 0)
					local home = child:GetAttribute("HomeCFrame")
					if typeof(home) == "CFrame" then
						child:SetAttribute("HomeCFrame", home + Vector3.new(0, dy, 0))
					end
				end
				walk(child)
			else
				walk(child)
			end
		end
	end
	walk(map)
	for _, b in breakables do
		local dy = moved[b.Model]
		if dy then
			b.Center += Vector3.new(0, dy, 0)
			pcall(function()
				b.Template:PivotTo(b.Template:GetPivot() + Vector3.new(0, dy, 0))
			end)
		end
	end
	-- runtime data that holds absolute positions
	for _, z in zones do
		if z.Height ~= 0 then
			z.Center += Vector3.new(0, z.Height, 0)
			z.Frame += Vector3.new(0, z.Height, 0)
		end
	end
	if vipInfo then
		local up = Vector3.new(0, zoneById.vip.Height, 0)
		vipInfo.IslandEdge += up
		for _, list in { vipInfo.Gifts, vipInfo.Jackpots } do
			for i, p in list do
				list[i] = p + up
			end
		end
	end
	local arena = zoneById.arena
	if arenaInfo and arena and arena.Height ~= 0 then
		local up = Vector3.new(0, arena.Height, 0)
		arenaInfo.Center += up
		arenaInfo.PadA += up
		arenaInfo.PadB += up
		for _, d in folders.Arena:GetDescendants() do
			local c = d:GetAttribute("Center")
			if typeof(c) == "Vector3" then
				d:SetAttribute("Center", c + up)
			end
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
		c:SetAttribute("HalfX", z.HalfX)
		c:SetAttribute("HalfZ", z.HalfZ)
		c:SetAttribute("Radius", z.Radius)
		c:SetAttribute("Color", z.Color)
		c.Parent = zf
	end
end

-- loads src/server/IslandDecor/<name> and the hooks it needs; a broken module only costs its own props
local function islandDecor(name: string, z: Zone): (any, any)
	local ok, mod = pcall(function()
		return (require :: any)(script.Parent.Parent.IslandDecor[name])
	end)
	if not ok then
		warn("[MapService] " .. name .. " unavailable: " .. tostring(mod))
		local function nothing() end
		return { Reserve = nothing, Build = nothing }, nil
	end
	return mod, {
		Zone = z,
		Parent = folder("IslandDecor", folders.Biomes),
		Block = block,
		IsBlocked = isBlocked,
		Breakable = function(model: Model)
			registerBreakable(model, folders.Breakables)
		end,
		LavaPool = function(p: Vector3, r: number)
			table.insert(lavaPools, { P = flat(p), R = r })
		end,
	}
end

-- bridge lanes: E/W bridges run on the drag strip (Z = 0); N/S bridges on the hub cross streets
local BRIDGE_LANE: { [string]: number } = { arena = AVE_X, desert = 0, frost = 0, lava = 0, cloud = 0, viral = -AVE_X }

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
	-- default.project.json sets it. The void rescue below works with the engine default too.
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

	-- bridges first: they give the fence openings on every island edge
	local openings: { [string]: { Vector3 } } = {}
	for _, z in zones do
		openings[z.Id] = openings[z.Id] or {}
	end
	-- (bridges need the folders + zones only; content blockers come later)
	for _, z in zones do
		if z.From then
			local ea, eb = bridge(zoneById[z.From], z, BRIDGE_LANE[z.Id] or 0)
			table.insert(openings[z.From], ea)
			table.insert(openings[z.Id], eb)
		end
	end
	-- the yacht piers need a gap in the fence too
	table.insert(openings.hub, Vector3.new(AVE_X, 0, HUB_HALF_Z))
	table.insert(openings.vip, zoneById.vip.Center - Vector3.new(0, 0, zoneById.vip.HalfZ))
	for _, z in zones do
		islandBody(z, openings[z.Id])
	end

	local function runSection(label: string, fn: (...any) -> (), ...: any)
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("[MapService] " .. label .. " failed: " .. tostring(err))
		end
	end

	runSection("buildHub", buildHub, zoneById.hub)
	runSection("buildPlaza", buildPlaza)
	runSection("buildMarket", buildMarket)
	runSection("buildArena", buildArena, zoneById.arena)
	local desertDecor, desertCtx = islandDecor("NeonDesertDecor", zoneById.desert)
	local frostDecor, frostCtx = islandDecor("FrostPeaksDecor", zoneById.frost)
	runSection("reserveDesertDecor", desertDecor.Reserve, desertCtx)
	runSection("buildDesert", buildDesert, zoneById.desert)
	runSection("buildDesertDecor", desertDecor.Build, desertCtx)
	runSection("reserveFrostDecor", frostDecor.Reserve, frostCtx)
	runSection("buildFrost", buildFrost, zoneById.frost)
	runSection("buildFrostDecor", frostDecor.Build, frostCtx)
	-- Lava Rift + Cloud Kingdom decorations (src/server/IslandDecor): landmark spots are reserved first,
	-- the models go in after the island's own content, before liftIslands
	local lavaDecor, lavaCtx = islandDecor("LavaRiftDecor", zoneById.lava)
	local cloudDecor, cloudCtx = islandDecor("CloudKingdomDecor", zoneById.cloud)
	runSection("reserveLavaDecor", lavaDecor.Reserve, lavaCtx)
	runSection("buildLava", buildLava, zoneById.lava)
	runSection("buildLavaDecor", lavaDecor.Build, lavaCtx)
	runSection("reserveCloudDecor", cloudDecor.Reserve, cloudCtx)
	runSection("buildCloudKingdom", buildCloudKingdom, zoneById.cloud)
	runSection("buildCloudDecor", cloudDecor.Build, cloudCtx)

	runSection("buildViralRoad", buildViralRoad, zoneById.viral)
	runSection("buildVip", buildVip, zoneById.vip)

	-- decorations of the hub and the arena (models + layout live in src/server/IslandDecor)
	runSection("decorHubArena", function()
		local decor = script.Parent.Parent.IslandDecor
		local ctx = {
			Parent = folder("Decor", map),
			IsBlocked = isBlocked,
			Block = block,
			Roads = roadSegments,
			Breakable = function(m: Model)
				registerBreakable(m, folders.Breakables)
			end,
		}
		require(decor.CrownArena).Build(folder("CrownClash", map))
		block(require(decor.CrownArena).CENTER, require(decor.CrownArena).OUTER)
		require(decor.HubDecor).Build(ctx, isInsidePlot)
		require(decor.ArenaDecor).Build(ctx, zoneById.arena.Center)
	end)

	runSection("buildDashes", buildDashes)
	local cloudKeep: { [Instance]: boolean } = {}
	local islandClouds: { [Instance]: boolean } = {}
	for _, c in folders.Clouds:GetChildren() do
		islandClouds[c] = true
	end
	runSection("buildCloudSea", buildCloudSea)
	for _, c in folders.Clouds:GetChildren() do
		if not islandClouds[c] then
			cloudKeep[c] = true
		end
	end
	-- every island to its own height (bridges are already sloped to match)
	runSection("liftIslands", liftIslands, map, cloudKeep)

	-- crate spawn points along every road (not plots / ramps / barrels / the spawn plaza) ...
	for _, seg in roadSegments do
		if seg.W > 0 and seg.Kind ~= "Drive" and seg.Kind ~= "Bridge" then
			local dir = seg.B - seg.A
			local len = dir.Magnitude
			if len > 1 then
				local u = dir.Unit
				local perp = Vector3.new(-u.Z, 0, u.X)
				local step = 45
				local d = rng:NextNumber(0, step)
				while d < len do
					local p = seg.A + u * d + perp * rng:NextNumber(-seg.W / 2 + 4, seg.W / 2 - 4)
					p = Vector3.new(p.X, ROAD_TOP + surfaceY(p), p.Z)
					if not isInsidePlot(p, 6) and not nearAny(p, rampSpots, 18) and not nearAny(p, barrelSpots, 8) then
						table.insert(crateSpawnPoints, p)
					end
					d += step
				end
			end
		end
	end
	-- ... plus open ground on every island
	for _, z in zones do
		if z.Biome == "viral" or z.Biome == "vip" then
			continue -- viral: free map crates only on its road, never on the run track; vip: its own gifts only
		end
		local want = math.floor(z.HalfX * z.HalfZ / 3500)
		local tries, got = 0, 0
		while got < want and tries < want * 12 do
			tries += 1
			local p = randPoint(z, 16) + Vector3.new(0, ROAD_TOP, 0)
			p = Vector3.new(p.X, z.Height + ROAD_TOP, p.Z)
			if not isBlocked(p, 5) and not nearAny(p, rampSpots, 14) and not isInsidePlot(p, 6) then
				table.insert(crateSpawnPoints, p)
				got += 1
				if z.MinLevel <= 1 then
					table.insert(extraRandomPoints, p)
				end
			end
		end
	end

	-- random road point pool: ungated roads only (the hub)
	for _, seg in roadSegments do
		if seg.W > 0 and (seg.Kind == "Ring" or seg.Kind == "Avenue") then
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
	for _, z in zones do
		if pos.Y >= z.Height - 40 and math.abs(pos.X - z.Center.X) <= z.HalfX + 2 and math.abs(pos.Z - z.Center.Z) <= z.HalfZ + 2 then
			return z
		end
	end
	return nil
end

local function canEnter(player: Player, z: Zone): boolean
	return Config.PlayerFameUnlocked(player, z.MinLevel)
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
		if z and player:GetAttribute("Zone") ~= z.Id then
			player:SetAttribute("Zone", z.Id)
		end
		-- lava hurts on foot
		if z and z.Biome == "lava" and not hum.SeatPart and pos.Y < z.Height + 8 then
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
		p = Vector3.new(p.X, ROAD_TOP + surfaceY(p), p.Z)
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
	return { Id = z.Id, Name = z.Name, MinLevel = z.MinLevel, Center = z.Center, HalfX = z.HalfX, HalfZ = z.HalfZ, Radius = z.Radius, Color = z.Color }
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

-- { HubEdge, IslandEdge: Vector3 (where the piers start), Gifts, Jackpots: { Vector3 } (ground points) }
function MapService.GetVipInfo(...: any): any
	return vipInfo
end

return MapService
