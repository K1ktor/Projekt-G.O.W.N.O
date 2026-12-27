-- VehicleService (agent H)
-- Pojazdy budowane w całości z Partów: ciężkie podwozie + VehicleSeat, koła (cylindry; Kukirin
-- = 2 koła-kule) na zawieszeniu (Prismatic + Spring) i HingeConstraint Motor, przednie koła
-- skręcane przez zwrotnice (HingeConstraint Servo).
-- Jazdę liczy src/shared/VehicleDrive.luau: u kierowcy (VehicleDriver.client, network ownership,
-- atrybut DriverUserId) albo tu na serwerze, gdy auto stoi puste. Parametry: Config.VehicleHandling.
--
-- Fizyka (ważne):
--  * Podwozie jest ustawione tak, że LookVector = przód auta, oś X = prawa strona.
--  * Koła: Shape = Cylinder -> oś cylindra = X części. Koło ma tę samą orientację co podwozie,
--    więc oś obrotu = prawa strona auta. Attachmenty z domyślną orientacją (Axis = X).
--  * Reguła prawej dłoni: dodatnie AngularVelocity wokół +X toczy auto DO TYŁU,
--    więc jazda do przodu = AngularVelocity ujemne (-throttle * MaxSpeed / r).
--  * Serwo skrętu: oś = góra (+Y); dodatni kąt = skręt w lewo, więc TargetAngle = -SteerFloat * kąt.
--  * Cała masa w podwoziu na wysokości osi (nisko), karoseria Massless, koła z wysokim tarciem.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)
local VehicleDrive = require(ReplicatedStorage.Shared.VehicleDrive)
local VehiclePaint = require(ReplicatedStorage.Shared.VehiclePaint)
local VehicleAbilities = require(script.Parent.Parent.VehicleAbilities)
local JetFlight = require(script.Parent.Parent.JetFlight)
-- Modele Staszka (opcjonalne: jak moduł padnie, auto dostaje starą karoserię z klocków)
local okLib, ModelLibrary = pcall(function()
	return require(ReplicatedStorage.Shared.Models.ModelLibrary)
end)
if not okLib then
	warn("[VehicleService] ModelLibrary unavailable: " .. tostring(ModelLibrary))
	ModelLibrary = nil
end

local okCrateLib, CrateModels = pcall(function()
	return require(ReplicatedStorage.Shared.CrateModels)
end)
if not okCrateLib then
	warn("[VehicleService] CrateModels unavailable: " .. tostring(CrateModels))
	CrateModels = nil
end

local VehicleService = {}

-- Paka na kradzionych influencerów (kontrakt w ARCHITECTURE.md). Rekordy należą do StealService,
-- tu trzymamy tylko nieprzezroczyste itemy { Record = {Uid, Id, Mutation}, ... } i ich wizualia.
VehicleService.CargoLoadRequested = Signal.new() -- (player) właściciel kliknął "Load" przy pace
VehicleService.CargoEjected = Signal.new() -- (player, items, reason, position) auto znikło z łupem
-- Bagażnik na znalezione skrzynki (niezależny od CargoSlots):
VehicleService.CrateTrunkEjected = Signal.new() -- (player, items, reason) auto znikło lub nie zmieściło skrzynek po respawnie

----------------------------------------------------------------------
-- Stałe
----------------------------------------------------------------------
local SPAWN_COOLDOWN = 5
local SPAWN_DISTANCE = 10
local PAINT_COOLDOWN = 0.4
local SEAT_DELAY = 0.6 -- s: czas na replikację nowego auta zanim posadzimy gracza
local EMPTY_DESPAWN = 120
local RAM_SPEED = 25
local RAM_DEBOUNCE = 1.5
local FLIP_TIME = 2
local TARGET_ACCEL = 40 -- studs/s^2 przy pełnym momencie -> z tego liczona masa podwozia
local PARK_BRAKE = 0.6 -- gdy nikt nie siedzi
local MAX_SPEED_CAP = 120 -- twardy limit prędkości (rocket 140 był niestabilny)
local MOTOR_ACCEL_MULT = 2.5 -- limit przyspieszenia kątowego silnika = accel * mult / r
local DRIVER_MASS_MARGIN = 1.1 -- zapas momentu na masę kierowcy
-- Anty-cheat: kierowca ma ownership fizyki, więc serwer pilnuje tylko prędkości poziomej
local SPEED_SLACK = 1.35
local SPEED_SLACK_ADD = 25
local SPEED_VIOLATION_TIME = 0.6
local SPEED_PENALTY_TIME = 1.5
-- Wspólna logika jazdy (serwer + klient kierowcy)
local DC = VehicleDrive.Constants

local GREEN = Color3.fromRGB(90, 230, 120)
local RED = Color3.fromRGB(255, 90, 90)
local YELLOW = Color3.fromRGB(255, 210, 80)

-- Wymiary podwozia / kół per typ budowy
local SPECS = {
	-- Kukirin: dwukołowa hulajnoga. Podwozie (=deska) tylko między kołami, koła na osi X=0.
	scooter = { WheelR = 1.0, WheelW = 0.55, CW = 1.2, CH = 0.5, CL = 2.6, Base = 4.8 },
	car = { WheelR = 1.4, WheelW = 1.1, CW = 4.4, CH = 1.0, CL = 9.6, Base = 6.8 },
	sports = { WheelR = 1.35, WheelW = 1.3, CW = 4.8, CH = 0.9, CL = 10, Base = 7 },
	rocket = { WheelR = 1.4, WheelW = 1.15, CW = 4.4, CH = 0.9, CL = 10.0, Base = 6.8 },
	van = { WheelR = 1.7, WheelW = 1.3, CW = 5.2, CH = 1.2, CL = 12, Base = 8.6 },
	monster = { WheelR = 2.8, WheelW = 2.0, CW = 5.0, CH = 1.2, CL = 11, Base = 7.8 },
	cart = { WheelR = 1.0, WheelW = 0.5, CW = 2.4, CH = 0.5, CL = 6.2, Base = 4.6 },
	throne = { WheelR = 1.3, WheelW = 1.0, CW = 3.8, CH = 0.9, CL = 7.6, Base = 5.2 },
	lowrider = { WheelR = 1.4, WheelW = 1.0, CW = 4.8, CH = 0.9, CL = 13, Base = 8.6 },
	duck = { WheelR = 1.6, WheelW = 1.2, CW = 4.8, CH = 1.1, CL = 10, Base = 7 },
	saucer = { WheelR = 1.5, WheelW = 1.2, CW = 4.6, CH = 0.9, CL = 9, Base = 6.4 }, -- koła niewidoczne (meta.hover)
	jet = { WheelR = 1.5, WheelW = 1.0, CW = 4.4, CH = 1.1, CL = 15, Base = 10 },
	pickup = { WheelR = 1.6, WheelW = 1.2, CW = 5.0, CH = 1.1, CL = 16.0, Base = 10.0, TrailerLen = 11.5 },
}
local CARGO_MODEL_HEIGHT = 2.6 -- wysokość mini-influencera na pace
local CARGO_PROMPT_DIST = 12

local function styleFor(v: any): string
	if v.Style then
		return v.Style
	elseif v.Id == "monster" then
		return "monster"
	elseif v.Id == "rocket" then
		return "rocket"
	elseif v.Trailer then
		return "pickup"
	elseif v.Id == "sports" then
		return "sports"
	elseif v.Size == "Small" then
		return "scooter"
	elseif v.Size == "Large" then
		return "van"
	end
	return "car"
end

----------------------------------------------------------------------
-- Stan
----------------------------------------------------------------------
-- Do przemalowania stojącego auta: PartOf[część specu] = Part, listy części specu auta i naczepy
type Paintable = {
	PartOf: { [any]: BasePart },
	Car: any?, -- spec z DriveSpec
	Trailer: { Spec: any, Deck: BasePart, CenterY: number }?,
}

type VState = {
	Model: Model,
	Owner: Player,
	Def: any,
	Spec: any,
	Chassis: BasePart,
	Seat: VehicleSeat,
	Drive: VehicleDrive.Ctx,
	MaxSpeed: number,
	TwoWheel: boolean,
	TailLights: { BasePart },
	SpeedViolSince: number?,
	PenaltyUntil: number,
	NitroActive: boolean, -- trwa boost
	NitroEndClock: number,
	NitroMaxSpeed: number, -- limit of the running boost (own ability or fuel)
	NitroOuterFlames: { BasePart },
	NitroInnerFlames: { BasePart },
	NitroLights: { PointLight },
	NitroEmitters: { ParticleEmitter },
	NitroTrails: { Trail },
	NitroFires: { Fire },
	HandbrakeHeld: boolean,
	Drifting: boolean,
	DriftEmitters: { ParticleEmitter },
	Mass: number,
	EmptySince: number?,
	Flight: JetFlight.Flight?, -- the jet is in the air (or was left there)
	GroundCF: CFrame?, -- last place on the ground
	FlipSince: number?,
	LastRamCheck: number,
	RamHits: { [Player]: number },
	DriverOwned: Player?,
	SeatedChar: Model?, -- postać na fotelu, której części są chwilowo Massless
	Conns: { RBXScriptConnection },
	Cargo: { any },
	CargoVisuals: { Model? },
	CargoSlots: { CargoSlot },
	LoadPrompt: ProximityPrompt?,
	CrateTrunk: { { Item: { Uid: string, CrateId: string }, Visual: Model? } },
	CrateMounts: { CargoSlot },
	CrateTrunkMax: number,
	Paintable: Paintable,
	GlowParts: { BasePart },
}

local vehicles: { [Player]: VState } = {}
local lastSpawn: { [Player]: number } = {}
local lastPaint: { [Player]: number } = {}
local abilityReady: { [Player]: { [string]: number } } = {} -- odnowienie supermocy per auto: respawn go nie skraca
local fuelReady: { [Player]: number } = {} -- nitro from the gas station: cooldown, the same for all cars
local vehiclesFolder: Folder

----------------------------------------------------------------------
-- Pomocnicze: bezpieczne wołanie innych serwisów (dot lub colon)
----------------------------------------------------------------------
local function callSvc(svcName: string, fnName: string, ...: any): any
	local s = Registry[svcName]
	if type(s) ~= "table" then
		return nil
	end
	local f = s[fnName]
	if type(f) ~= "function" then
		return nil
	end
	local n = select("#", ...)
	local okInfo, arity = pcall(debug.info, f, "a")
	local ok, res
	if okInfo and type(arity) == "number" and arity == n + 1 then
		ok, res = pcall(f, s, ...)
	else
		ok, res = pcall(f, ...)
	end
	if not ok then
		warn(("[VehicleService] %s.%s failed: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local notifyEvent: RemoteEvent? = nil
local function notify(player: Player, text: string, color: Color3?)
	if notifyEvent then
		notifyEvent:FireClient(player, text, color, 3)
	end
end

local function getHumanoid(player: Player): (Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or hum.Health <= 0 then
		return nil, nil
	end
	return hum, root
end

local function ownsVehicle(player: Player, v: any): boolean
	if v.GamePass then
		if callSvc("MonetizationService", "HasPass", player, v.GamePass) == true then
			return true
		end
	end
	local data = callSvc("DataService", "Get", player)
	if data and type(data.Vehicles) == "table" and data.Vehicles[v.Id] then
		return true
	end
	-- darmowe auta bez gamepassa (scooter) zawsze dostępne
	if not v.GamePass and (v.Price or 0) <= 0 then
		return true
	end
	return false
end

----------------------------------------------------------------------
-- Budowanie
----------------------------------------------------------------------
local function physProps(density: number, friction: number, elasticity: number, fw: number?, ew: number?)
	return PhysicalProperties.new(math.clamp(density, 0.01, 100), friction, elasticity, fw or 1, ew or 1)
end

type CargoSlot = { Part: BasePart, CF: CFrame } -- CF lokalnie względem Part, środek podłogi slotu

type Builder = {
	Model: Model,
	Chassis: BasePart,
	CF: CFrame,
	Collidable: { BasePart },
	TailLights: { BasePart },
	CargoSlots: { CargoSlot },
	CrateMounts: { CargoSlot },
	NitroOuterFlames: { BasePart },
	NitroInnerFlames: { BasePart },
	NitroLights: { PointLight },
	NitroEmitters: { ParticleEmitter },
	NitroTrails: { Trail },
	NitroFires: { Fire },
	FrontKnuckle: BasePart?,
	HitchLocalPos: Vector3?,
	WheelX: number?,
	WheelDecor: { any }?, -- części kół z modelu (g="wheel"), spawane potem do fizycznych kół
	HideSeat: boolean?,
	Hover: boolean?, -- koła są tylko fizyką, nie widać ich
	Paintable: Paintable,
}

-- Część karoserii przyspawana do podwozia (Massless). localCF względem podwozia.
local function addPart(b: Builder, name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, opts: any?): BasePart
	opts = opts or {}
	local p: BasePart
	if opts.Wedge then
		p = Instance.new("WedgePart")
	else
		local pp = Instance.new("Part")
		if opts.Shape then
			pp.Shape = opts.Shape
		end
		p = pp
	end
	p.Name = name
	p.Size = size
	p.CFrame = b.CF * localCF
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.Massless = true
	p.CanCollide = opts.Collide == true
	p.CanQuery = opts.Collide == true
	p.CanTouch = true
	p.CustomPhysicalProperties = physProps(0.1, 0.3, 0)
	if opts.Transparency then
		p.Transparency = opts.Transparency
	end
	p.Parent = b.Model
	local w = Instance.new("WeldConstraint")
	w.Part0 = b.Chassis
	w.Part1 = p
	w.Parent = p
	if opts.Collide then
		table.insert(b.Collidable, p)
	end
	return p
end

-- Jedna część ze specu (PartSpec) w świecie w worldCF, przyspawana do weldTo. Bez kolizji, Massless.
local function specPartAt(ps: any, worldCF: CFrame, weldTo: BasePart, parent: Instance): BasePart
	local size = Vector3.new(ps.size[1], ps.size[2], ps.size[3])
	local p: BasePart
	if ps.s == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local pp = Instance.new("Part")
		if ps.s == "Ball" then
			pp.Shape = Enum.PartType.Ball
			local d = math.min(size.X, size.Y, size.Z)
			size = Vector3.new(d, d, d)
		elseif ps.s == "Cylinder" then
			pp.Shape = Enum.PartType.Cylinder
		elseif ps.s == "Ellipsoid" then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = pp
		end
		p = pp
	end
	local okMat, mat = pcall(function()
		return (Enum.Material :: any)[ps.m or "SmoothPlastic"]
	end)
	p.Name = ps.n or "Part"
	p.Size = size
	p.CFrame = worldCF
	p.Color = Color3.fromHex(ps.c or "#a3a2a5")
	p.Material = if okMat and mat then mat else Enum.Material.SmoothPlastic
	p.Transparency = ps.t or 0
	p.CastShadow = ps.m ~= "Neon"
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	local w = Instance.new("WeldConstraint")
	w.Part0 = weldTo
	w.Part1 = p
	w.Parent = p
	if ps.light then
		local l = Instance.new("PointLight")
		l.Color = p.Color
		l.Range = ps.light.range or 8
		l.Brightness = ps.light.brightness or 1
		l.Parent = p
	end
	return p
end

local function addHeadlight(b: Builder, localPos: Vector3, size: Vector3)
	local p = addPart(b, "Headlight", size, CFrame.new(localPos), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front -- -Z części = przód auta
	spot.Brightness = 4
	spot.Range = 45
	spot.Angle = 70
	spot.Color = Color3.fromRGB(255, 245, 220)
	spot.Shadows = false
	spot.Parent = p
end

local function addTailLight(b: Builder, localPos: Vector3, size: Vector3)
	local p = addPart(b, "TailLight", size, CFrame.new(localPos), Color3.fromRGB(200, 20, 20), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 30, 30)
	light.Brightness = 0.6
	light.Range = 6
	light.Parent = p
	table.insert(b.TailLights, p)
end

local function darker(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

local GLASS = Color3.fromRGB(150, 200, 230)
local DARK = Color3.fromRGB(30, 30, 35)

-- Karoserie. y=0 to środek podwozia (= wysokość osi kół). top = CH/2.
-- Karoseria ze specyfikacji Staszka (ModelLibrary.*Spec). Spec ma koła na y=wheelR
-- i przód w -Z, tak jak nasze podwozie, więc przesuwamy tylko o -wheelR w Y.
-- Koła ze specu pomijamy (mamy fizyczne), na dole zostaje niewidzialny kolidujący klocek.
local function buildSpecBody(b: Builder, spec: any, v: any, bodySpec: any, specOpts: { skipCrateMounts: boolean?, seatCF: CFrame?, wheelDecor: boolean? }?): CFrame
	local top = spec.CH / 2
	local meta = bodySpec.meta
	local wheelR = (type(meta) == "table" and tonumber(meta.wheelR)) or spec.WheelR
	addPart(b, "BodyCollider", Vector3.new(spec.CW + 0.3, 1.4, spec.CL + 0.6), CFrame.new(0, top + 0.7, 0), v.Color, Enum.Material.SmoothPlastic, { Collide = true, Transparency = 1 })
	for _, ps in bodySpec.parts do
		local t = ps.t or 0
		if t >= 1 then
			continue
		end
		local rot = ps.r or { 0, 0, 0 }
		local localCF = CFrame.new(ps.p[1], ps.p[2] - wheelR, ps.p[3]) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3]))
		if ps.g == "wheel" then
			-- fizyczne opony buduje buildVehicle; felgi/szprychy modelu spawamy potem do kół
			if specOpts and specOpts.wheelDecor then
				b.WheelDecor = b.WheelDecor or {}
				table.insert(b.WheelDecor :: { any }, { ps = ps, localCF = localCF })
			end
			continue
		end
		local size = Vector3.new(ps.size[1], ps.size[2], ps.size[3])
		local okMat, mat = pcall(function()
			return (Enum.Material :: any)[ps.m or "SmoothPlastic"]
		end)
		local opts: any = { Transparency = t }
		if ps.s == "Wedge" then
			opts.Wedge = true
		elseif ps.s == "Ball" then
			opts.Shape = Enum.PartType.Ball
			local d = math.min(size.X, size.Y, size.Z)
			size = Vector3.new(d, d, d)
		elseif ps.s == "Cylinder" then
			opts.Shape = Enum.PartType.Cylinder
		end
		local name = ps.n or "Part"
		local col = Color3.fromHex(ps.c or "#a3a2a5")
		local material = okMat and mat or Enum.Material.SmoothPlastic
		if ps.m == "Neon" and name:find("Headlight") then
			addHeadlight(b, localCF.Position, size)
		elseif ps.m == "Neon" and name:find("Taillight") then
			addTailLight(b, localCF.Position, size)
		else
			local p = addPart(b, name, size, localCF, col, material, opts)
			b.Paintable.PartOf[ps] = p
			if ps.m == "Glass" and t == 0 then
				p.Transparency = 0.25
			end
			p.CastShadow = ps.m ~= "Neon"
			if ps.s == "Ellipsoid" then
				local m = Instance.new("SpecialMesh")
				m.MeshType = Enum.MeshType.Sphere
				m.Parent = p
			end
			if ps.light then
				local l = Instance.new("PointLight")
				l.Color = col
				l.Range = ps.light.range or 8
				l.Brightness = ps.light.brightness or 1
				l.Parent = p
			end
		end
	end
	if not (specOpts and specOpts.skipCrateMounts) then
		local roofTop = if v.BodyStyle == "tuner" then 6.84 - wheelR else 7.0 - wheelR
		for _, sx in { -1, 1 } do
			table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.1, roofTop, 1.35) })
		end
	end
	if specOpts and specOpts.seatCF then
		return specOpts.seatCF
	end
	return CFrame.new(0, 1.5, 0.6)
end

local function attachRocketNitroAt(b: Builder, nozzleCF: CFrame, anchorPart: BasePart?)
	local flame = addPart(
		b,
		"Flame",
		Vector3.new(0.55, 0.75, 0.75),
		nozzleCF * CFrame.new(0, 0, 0.2) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(255, 140, 40),
		Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder }
	)
	flame.CanTouch = false
	flame.CastShadow = false
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 0
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 0, 180)
	fire.Parent = flame
	table.insert(b.NitroFires, fire)

	local outerJet = addPart(
		b,
		"NitroOuterFlame",
		Vector3.new(3.2, 1.05, 1.05),
		nozzleCF * CFrame.new(0, 0, 1.45) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(255, 20, 200),
		Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder, Transparency = 1 }
	)
	outerJet.CanTouch = false
	outerJet.CastShadow = false
	table.insert(b.NitroOuterFlames, outerJet)

	local innerJet = addPart(
		b,
		"NitroInnerFlame",
		Vector3.new(2.2, 0.55, 0.55),
		nozzleCF * CFrame.new(0, 0, 0.95) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(120, 250, 255),
		Enum.Material.Neon,
		{ Shape = Enum.PartType.Cylinder, Transparency = 1 }
	)
	innerJet.CanTouch = false
	innerJet.CastShadow = false
	table.insert(b.NitroInnerFlames, innerJet)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(0, 220, 255)
	light.Brightness = 3
	light.Range = 16
	light.Enabled = false
	light.Parent = innerJet
	table.insert(b.NitroLights, light)

	local emitPart = addPart(b, "NitroEmit", Vector3.new(0.4, 0.4, 0.4), nozzleCF * CFrame.new(0, 0, 0.1), Color3.fromRGB(0, 245, 255), Enum.Material.Neon, { Transparency = 1 })
	emitPart.CanTouch = false
	emitPart.CastShadow = false

	local trailHost = anchorPart or emitPart
	local attTop = Instance.new("Attachment")
	attTop.Name = "NitroTrailTop"
	attTop.Position = if anchorPart then Vector3.new(-1.2, 0.42, 0) else Vector3.new(0, 0.45, 0)
	attTop.Parent = trailHost
	local attBot = Instance.new("Attachment")
	attBot.Name = "NitroTrailBot"
	attBot.Position = if anchorPart then Vector3.new(-1.2, -0.42, 0) else Vector3.new(0, -0.45, 0)
	attBot.Parent = trailHost
	local trail = Instance.new("Trail")
	trail.Name = "NitroTrail"
	trail.Attachment0 = attTop
	trail.Attachment1 = attBot
	trail.Lifetime = 0.45
	trail.MinLength = 0.1
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Color = ColorSequence.new(Color3.fromRGB(0, 245, 255), Color3.fromRGB(255, 0, 190))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Enabled = false
	trail.Parent = trailHost
	table.insert(b.NitroTrails, trail)

	local em = Instance.new("ParticleEmitter")
	em.Name = "NitroSparks"
	em.EmissionDirection = Enum.NormalId.Back
	em.Speed = NumberRange.new(28, 45)
	em.Lifetime = NumberRange.new(0.2, 0.45)
	em.Rate = 70
	em.Size = NumberSequence.new(0.7, 0)
	em.LightEmission = 1
	em.Color = ColorSequence.new(Color3.fromRGB(0, 255, 255), Color3.fromRGB(255, 0, 200))
	em.SpreadAngle = Vector2.new(12, 12)
	em.Enabled = false
	em.Parent = emitPart
	table.insert(b.NitroEmitters, em)
end

-- Biała chmura z gaśnicy podczas boosta (bez płomieni na postoju)
local function attachPuff(b: Builder, cf: CFrame)
	local p = addPart(b, "BoostPuff", Vector3.new(0.4, 0.4, 0.4), cf, Color3.new(1, 1, 1), nil, { Transparency = 1 })
	p.CanTouch = false
	local em = Instance.new("ParticleEmitter")
	em.EmissionDirection = Enum.NormalId.Back
	em.Speed = NumberRange.new(16, 28)
	em.Lifetime = NumberRange.new(0.5, 0.9)
	em.Rate = 60
	em.Size = NumberSequence.new(0.6, 3)
	em.Transparency = NumberSequence.new(0.2, 1)
	em.Color = ColorSequence.new(Color3.new(1, 1, 1))
	em.SpreadAngle = Vector2.new(14, 14)
	em.Enabled = false
	em.Parent = p
	table.insert(b.NitroEmitters, em)
end

local function buildLegacySportsBody(b: Builder, spec: any, v: any): CFrame
	local col: Color3 = v.Color
	local top = spec.CH / 2
	local hl = spec.CL / 2
	local bw = spec.CW + 0.4
	addPart(b, "Body", Vector3.new(bw, 1.1, spec.CL + 0.8), CFrame.new(0, top + 0.55, 0), col, Enum.Material.SmoothPlastic, { Collide = true })
	addPart(b, "Hood", Vector3.new(bw - 0.2, 0.6, 3.6), CFrame.new(0, top + 1.4, -hl + 1.6), col, Enum.Material.SmoothPlastic, { Wedge = true })
	addPart(b, "Windshield", Vector3.new(bw - 0.8, 1.3, 1.8), CFrame.new(0, top + 1.75, -0.6), GLASS, Enum.Material.Glass, { Wedge = true, Transparency = 0.45 })
	addPart(b, "RearDeck", Vector3.new(bw - 0.2, 0.5, 3.4), CFrame.new(0, top + 1.35, hl - 1.6), darker(col, 0.85))
	for _, sx in { -1, 1 } do
		addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.3, spec.WheelR * 2 + 0.6), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.3, -spec.Base / 2), col)
		addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.3, spec.WheelR * 2 + 0.6), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.3, spec.Base / 2), col)
		addPart(b, "WingPost", Vector3.new(0.25, 0.9, 0.25), CFrame.new(sx * 1.4, top + 2.0, hl - 0.4), DARK)
		addPart(b, "SideStripe", Vector3.new(0.05, 0.25, spec.CL - 1), CFrame.new(sx * (bw / 2 + 0.03), top + 0.6, 0), Color3.new(1, 1, 1), Enum.Material.Neon)
		addHeadlight(b, Vector3.new(sx * (bw / 2 - 0.7), top + 0.85, -hl - 0.42), Vector3.new(1.1, 0.3, 0.15))
		addTailLight(b, Vector3.new(sx * (bw / 2 - 0.7), top + 0.85, hl + 0.42), Vector3.new(1.3, 0.3, 0.15))
	end
	addPart(b, "Wing", Vector3.new(bw, 0.2, 1.1), CFrame.new(0, top + 2.5, hl - 0.4), DARK)
	if v.Id == "rocket" then
		for _, sx in { -1, 1 } do
			local booster = addPart(b, "Booster", Vector3.new(2.4, 1, 1), CFrame.new(sx * 1.1, top + 1.0, hl + 0.9) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(80, 80, 90), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
			attachRocketNitroAt(b, CFrame.new(sx * 1.1, top + 1.0, hl + 2.0), booster)
		end
		local sp = Instance.new("Sparkles")
		sp.SparkleColor = col
		sp.Parent = b.Chassis
		-- 2x2 grid na tylnej płycie i spojlerze, z dala od płomieni Nitro
		for _, sx in { -1, 1 } do
			table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.1, top + 1.60, 2.45) })
		end
		for _, sx in { -1, 1 } do
			table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.1, top + 2.60, hl - 0.4) })
		end
	else
		-- 3 miejsca na tylnej płycie i spojlerze
		table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(-1.1, top + 1.60, 2.65) })
		table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(1.1, top + 1.60, 2.65) })
		table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(0, top + 2.60, hl - 0.4) })
	end
	return CFrame.new(0, top + 1.3, 0.6)
end

local function buildBody(b: Builder, style: string, v: any, spec: any)
	local col: Color3 = v.Color
	local top = spec.CH / 2
	local hl = spec.CL / 2

	if style == "scooter" then
		-- Kukirin: e-hulajnoga z siodełkiem. y=0 = oś kół, przód -Z. Przód (widelec, kierownica)
		-- buduje buildScooterFront na zwrotnicy, żeby skręcał razem z kołem.
		local wz = spec.Base / 2
		local r = spec.WheelR
		local metal = Color3.fromRGB(55, 55, 62)
		addPart(b, "Deck", Vector3.new(1.4, 0.35, 3.3), CFrame.new(0, 0.05, -0.1), col, Enum.Material.SmoothPlastic, { Collide = true })
		addPart(b, "DeckGrip", Vector3.new(1.1, 0.06, 2.7), CFrame.new(0, 0.25, -0.1), DARK, Enum.Material.Fabric)
		addPart(b, "Battery", Vector3.new(1.0, 0.35, 2.6), CFrame.new(0, -0.3, -0.1), DARK, Enum.Material.Metal)
		-- przód deski wznosi się do główki ramy
		addPart(b, "Neck", Vector3.new(0.7, 0.9, 0.5), CFrame.new(0, 0.45, -1.6) * CFrame.Angles(math.rad(-20), 0, 0), col)
		-- tylny wahacz po obu stronach koła
		for _, sx in { -1, 1 } do
			addPart(b, "RearArm", Vector3.new(0.18, 0.3, 1.5), CFrame.new(sx * 0.42, 0, wz - 0.75), metal, Enum.Material.Metal)
			addPart(b, "UnderGlow", Vector3.new(0.08, 0.08, 3.0), CFrame.new(sx * 0.72, -0.12, -0.1), Color3.fromRGB(80, 220, 255), Enum.Material.Neon)
		end
		addPart(b, "RearFender", Vector3.new(0.75, 0.15, 1.9), CFrame.new(0, r + 0.25, wz - 0.1), col)
		addTailLight(b, Vector3.new(0, r + 0.2, wz + 0.85), Vector3.new(0.6, 0.2, 0.12))
		-- siodełko (Kukirin ma wersje z siedziskiem) – samo siedzisko to VehicleSeat
		addPart(b, "SeatPost", Vector3.new(0.22, 1.5, 0.22), CFrame.new(0, 0.95, 0.7) * CFrame.Angles(math.rad(10), 0, 0), metal, Enum.Material.Metal)
		-- bagażnik nad tylnym kołem na skrzynkę
		addPart(b, "CrateRack", Vector3.new(1.4, 0.12, 1.3), CFrame.new(0, r + 0.45, wz - 0.1), DARK, Enum.Material.Metal)
		table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(0, r + 0.55, wz - 0.1) })
		-- niewidoczne "boczne kółka" (dawniej kolizyjne płozy, teraz tylko znacznik)
		for _, sx in { -1, 1 } do
			-- bez kolizji: przy przechyle w zakręcie i ugiętym zawieszeniu płozy szorowały o ziemię,
			-- podnosiły koła i hulajnoga szarpała albo stawała. Pion trzyma stabilizator.
			local skid = addPart(b, "AntiTipSkid", Vector3.new(0.4, 0.3, 2.4), CFrame.new(sx * 1.3, -r + 0.52 + 0.15, 0), DARK, Enum.Material.SmoothPlastic, { Transparency = 1 })
			skid.CanQuery = false
			skid.CustomPhysicalProperties = PhysicalProperties.new(0.1, 0.02, 0, 100, 1)
		end
		-- nóżka (kosmetyczna)
		addPart(b, "Kickstand", Vector3.new(0.12, 0.12, 1.0), CFrame.new(-0.6, -0.45, 0.6) * CFrame.Angles(0, math.rad(-20), math.rad(30)), metal, Enum.Material.Metal)
		return CFrame.new(0, 1.75, 0.6) -- siedzisko
	end

	-- Nowe modele z garażu (Models/Cars/Drive*.luau, jakość showroomu). Fizyka (SPECS, koła) bez zmian.
	if ModelLibrary and ModelLibrary.DriveSpec then
		local okSpec, bodySpec = pcall(ModelLibrary.DriveSpec, v.Id, v.Color, v.AccentColor)
		if okSpec and type(bodySpec) == "table" and type(bodySpec.parts) == "table" then
			local meta = bodySpec.meta or {}
			local wheelR = tonumber(meta.wheelR) or spec.WheelR
			local seatCF = CFrame.new(tonumber(meta.seatX) or 0, (tonumber(meta.seatY) or (wheelR + 1.3)) - wheelR, tonumber(meta.seatZ) or 0)
			buildSpecBody(b, spec, v, bodySpec, { skipCrateMounts = true, seatCF = seatCF, wheelDecor = true })
			b.HideSeat = true
			b.Paintable.Car = bodySpec
			if type(meta.wheelX) == "number" then
				b.WheelX = meta.wheelX
			end
			for _, m in (meta.crateMounts or {}) do
				if type(m) == "table" and m[1] and m[2] and m[3] then
					table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(m[1], m[2] - wheelR, m[3]) })
				end
			end
			for _, m in (meta.cargoSlots or {}) do
				if type(m) == "table" and m[1] and m[2] and m[3] then
					table.insert(b.CargoSlots, { Part = b.Chassis, CF = CFrame.new(m[1], m[2] - wheelR, m[3]) })
				end
			end
			if type(meta.hitchZ) == "number" then
				b.HitchLocalPos = Vector3.new(0, (tonumber(meta.hitchY) or wheelR) - wheelR, meta.hitchZ)
			end
			b.Hover = meta.hover == true
			for _, n in (meta.puffs or {}) do
				attachPuff(b, CFrame.new(n[1], n[2] - wheelR, n[3]))
			end
			if type(meta.nozzles) == "table" then
				for _, n in meta.nozzles do
					if type(n) == "table" and n[1] and n[2] and n[3] then
						attachRocketNitroAt(b, CFrame.new(n[1], n[2] - wheelR, n[3]) * CFrame.Angles(math.rad(-(n[4] or 0)), 0, 0), nil)
					end
				end
				local sp = Instance.new("Sparkles")
				sp.SparkleColor = col
				sp.Parent = b.Chassis
			end
			return seatCF
		elseif not okSpec then
			warn("[VehicleService] DriveSpec failed for " .. tostring(v.Id) .. ": " .. tostring(bodySpec))
		end
	end

	if style == "car" and ModelLibrary and v.BodyStyle then
		local okSpec, bodySpec = pcall(ModelLibrary.HatchbackSpec, v.BodyStyle, v.Color, v.AccentColor)
		if okSpec and type(bodySpec) == "table" and type(bodySpec.parts) == "table" then
			return buildSpecBody(b, spec, v, bodySpec)
		end
		warn("[VehicleService] HatchbackSpec failed: " .. tostring(bodySpec))
		return buildBody(b, style, setmetatable({ BodyStyle = false }, { __index = v }), spec)
	elseif style == "car" then
		local bw = spec.CW + 0.3
		addPart(b, "Body", Vector3.new(bw, 1.4, spec.CL + 0.6), CFrame.new(0, top + 0.7, 0), col, Enum.Material.SmoothPlastic, { Collide = true })
		-- błotniki (kosmetyczne, nie kolidują z kołami)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.35, spec.WheelR * 2 + 0.5), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.35, sz * spec.Base / 2), col)
			end
		end
		-- kabina hatchback: dach + szyby
		local cabZ = 0.9
		addPart(b, "Glass", Vector3.new(bw - 0.4, 2.8, 4.6), CFrame.new(0, top + 1.4 + 1.4, cabZ), GLASS, Enum.Material.Glass, { Transparency = 0.55 })
		addPart(b, "Roof", Vector3.new(bw - 0.3, 0.3, 4.8), CFrame.new(0, top + 1.4 + 2.95, cabZ), col)
		addPart(b, "Windshield", Vector3.new(bw - 0.4, 2.8, 1.6), CFrame.new(0, top + 1.4 + 1.4, cabZ - 3.1), GLASS, Enum.Material.Glass, { Wedge = true, Transparency = 0.5 })
		for _, sx in { -1, 1 } do
			addPart(b, "Pillar", Vector3.new(0.25, 2.8, 0.3), CFrame.new(sx * (bw / 2 - 0.25), top + 1.4 + 1.4, cabZ + 2.3), darker(col, 0.7))
		end
		addPart(b, "Bumper", Vector3.new(bw, 0.5, 0.4), CFrame.new(0, top + 0.1, -hl - 0.4), DARK)
		addPart(b, "RearBumper", Vector3.new(bw, 0.5, 0.4), CFrame.new(0, top + 0.1, hl + 0.4), DARK)
		addPart(b, "Grille", Vector3.new(2, 0.6, 0.1), CFrame.new(0, top + 0.7, -hl - 0.33), DARK)
		for _, sx in { -1, 1 } do
			addHeadlight(b, Vector3.new(sx * (bw / 2 - 0.6), top + 0.95, -hl - 0.32), Vector3.new(0.9, 0.45, 0.15))
			addTailLight(b, Vector3.new(sx * (bw / 2 - 0.5), top + 0.95, hl + 0.32), Vector3.new(0.8, 0.45, 0.15))
		end
		-- "vlog" kamerka na dachu
		addPart(b, "RoofCam", Vector3.new(0.6, 0.5, 0.8), CFrame.new(0.8, top + 1.4 + 3.35, cabZ - 1.5), DARK)
		addPart(b, "RecDot", Vector3.new(0.15, 0.15, 0.05), CFrame.new(0.8, top + 1.4 + 3.4, cabZ - 1.93), Color3.fromRGB(255, 0, 0), Enum.Material.Neon)
		for _, sx in { -1, 1 } do
			table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.1, top + 4.5, cabZ + 0.4) })
		end
		return CFrame.new(0, top + 1.3, cabZ)
	elseif style == "rocket" then
		if ModelLibrary and ModelLibrary.RocketSpec then
			local okSpec, bodySpec = pcall(ModelLibrary.RocketSpec, v.Color, v.AccentColor)
			if okSpec and type(bodySpec) == "table" and type(bodySpec.parts) == "table" then
				local meta = bodySpec.meta or {}
				local wheelR = tonumber(meta.wheelR) or spec.WheelR
				local seatCF = CFrame.new(0, (tonumber(meta.seatY) or 2.60) - wheelR, tonumber(meta.seatZ) or 0.95)
				buildSpecBody(b, spec, v, bodySpec, { skipCrateMounts = true, seatCF = seatCF })
				if type(meta.wheelX) == "number" then
					b.WheelX = meta.wheelX
				end
				if type(meta.crateMounts) == "table" then
					for _, m in meta.crateMounts do
						if type(m) == "table" and m[1] and m[2] and m[3] then
							table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(m[1], m[2] - wheelR, m[3]) })
						end
					end
				end
				local nx = tonumber(meta.nozzleX) or 1.32
				local ny = (tonumber(meta.nozzleY) or 4.50) - wheelR
				local nz = tonumber(meta.nozzleZ) or 6.58
				local pitch = tonumber(meta.nozzlePitchDeg) or 7
				for _, sx in { -1, 1 } do
					local nozzleCF = CFrame.new(sx * nx, ny, nz) * CFrame.Angles(math.rad(-pitch), 0, 0)
					attachRocketNitroAt(b, nozzleCF, nil)
				end
				local sp = Instance.new("Sparkles")
				sp.SparkleColor = col
				sp.Parent = b.Chassis
				return seatCF
			end
			warn("[VehicleService] RocketSpec failed: " .. tostring(bodySpec))
		end
		return buildLegacySportsBody(b, spec, v)
	elseif style == "sports" then
		return buildLegacySportsBody(b, spec, v)
	elseif style == "pickup" then
		if v.Id == "getaway" and ModelLibrary and ModelLibrary.GetawayCabSpec then
			local okSpec, bodySpec = pcall(ModelLibrary.GetawayCabSpec, v.Color, v.AccentColor)
			if okSpec and type(bodySpec) == "table" and type(bodySpec.parts) == "table" then
				local meta = bodySpec.meta or {}
				local wheelR = tonumber(meta.wheelR) or spec.WheelR
				local seatCF = CFrame.new(0, (tonumber(meta.seatY) or 4.20) - wheelR, tonumber(meta.seatZ) or -2.25)
				buildSpecBody(b, spec, v, bodySpec, { skipCrateMounts = true, seatCF = seatCF })
				local hitchY = (tonumber(meta.hitchY) or 3.075) - wheelR
				local hitchZ = tonumber(meta.hitchZ) or 4.80
				b.HitchLocalPos = Vector3.new(0, hitchY, hitchZ)
				if type(meta.wheelX) == "number" then
					b.WheelX = meta.wheelX
				end
				return seatCF
			end
			warn("[VehicleService] GetawayCabSpec failed: " .. tostring(bodySpec))
		end
		-- fallback ciężarówka-ciągnik: kabina z przodu, krótka skrzynia, hak; naczepa budowana osobno
		local bw = spec.CW + 0.4
		addPart(b, "Body", Vector3.new(bw, 1.3, spec.CL + 0.4), CFrame.new(0, top + 0.65, 0), col, Enum.Material.SmoothPlastic, { Collide = true })
		local cabZ = -hl + 2.6
		addPart(b, "Cab", Vector3.new(bw, 2.8, 4.4), CFrame.new(0, top + 1.3 + 1.4, cabZ + 0.4), col, Enum.Material.SmoothPlastic, { Collide = true })
		addPart(b, "CabGlass", Vector3.new(bw - 0.3, 1.6, 0.2), CFrame.new(0, top + 1.3 + 1.9, cabZ - 1.85), GLASS, Enum.Material.Glass, { Transparency = 0.4 })
		addPart(b, "Hood", Vector3.new(bw - 0.2, 0.5, 1.8), CFrame.new(0, top + 1.55, -hl + 0.6), darker(col, 0.8))
		addPart(b, "Exhaust", Vector3.new(0.4, 3.4, 0.4), CFrame.new(bw / 2 - 0.2, top + 1.3 + 1.7, cabZ + 2.8), Color3.fromRGB(180, 180, 190), Enum.Material.Metal)
		addPart(b, "BedRail", Vector3.new(bw, 0.6, spec.CL - 5), CFrame.new(0, top + 1.6, hl - (spec.CL - 5) / 2), darker(col, 0.6))
		addPart(b, "Bumper", Vector3.new(bw, 0.6, 0.5), CFrame.new(0, top + 0.2, -hl - 0.45), DARK)
		addPart(b, "Stripe", Vector3.new(bw + 0.06, 0.3, spec.CL - 1), CFrame.new(0, top + 0.9, 0), Color3.fromRGB(255, 200, 0), Enum.Material.Neon)
		for _, sx in { -1, 1 } do
			addHeadlight(b, Vector3.new(sx * (bw / 2 - 0.6), top + 0.9, -hl - 0.22), Vector3.new(0.9, 0.45, 0.15))
			addTailLight(b, Vector3.new(sx * (bw / 2 - 0.5), top + 0.9, hl + 0.22), Vector3.new(0.7, 0.45, 0.15))
			for _, sz in { -1, 1 } do
				addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.35, spec.WheelR * 2 + 0.5), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.35, sz * spec.Base / 2), col)
			end
		end
		return CFrame.new(0, top + 1.6, cabZ + 0.6)
	elseif style == "van" then
		local bw = spec.CW + 0.4
		-- część ładunkowa (pudło) od z=-1.6 do tyłu
		local boxFront = -1.8
		local boxLen = (hl + 0.3) - boxFront
		addPart(b, "Floor", Vector3.new(bw, 0.8, spec.CL + 0.6), CFrame.new(0, top + 0.4, 0), col, Enum.Material.SmoothPlastic, { Collide = true })
		addPart(b, "Cargo", Vector3.new(bw, 4.6, boxLen), CFrame.new(0, top + 0.8 + 2.3, boxFront + boxLen / 2), col, Enum.Material.SmoothPlastic, { Collide = true })
		-- kabina z przodu
		local cabLen = boxFront - (-hl - 0.3)
		addPart(b, "Hood", Vector3.new(bw, 1.2, 1.8), CFrame.new(0, top + 0.8 + 0.6, -hl + 0.6), col)
		addPart(b, "Windshield", Vector3.new(bw - 0.2, 3.0, cabLen - 1.6), CFrame.new(0, top + 0.8 + 1.2 + 1.5, boxFront - (cabLen - 1.6) / 2), GLASS, Enum.Material.Glass, { Wedge = true, Transparency = 0.5 })
		addPart(b, "Stripe", Vector3.new(bw + 0.06, 0.6, boxLen - 0.6), CFrame.new(0, top + 2.6, boxFront + boxLen / 2), Color3.fromRGB(255, 70, 160), Enum.Material.Neon)
		addPart(b, "Stripe2", Vector3.new(bw + 0.06, 0.25, boxLen - 0.6), CFrame.new(0, top + 3.4, boxFront + boxLen / 2), Color3.fromRGB(80, 200, 255), Enum.Material.Neon)
		addPart(b, "RoofRack", Vector3.new(bw - 0.6, 0.2, boxLen - 1), CFrame.new(0, top + 5.55, boxFront + boxLen / 2), DARK)
		addPart(b, "Bumper", Vector3.new(bw, 0.6, 0.4), CFrame.new(0, top + 0.3, -hl - 0.5), DARK)
		addPart(b, "RearBumper", Vector3.new(bw, 0.6, 0.4), CFrame.new(0, top + 0.3, hl + 0.5), DARK)
		for _, sx in { -1, 1 } do
			addHeadlight(b, Vector3.new(sx * (bw / 2 - 0.6), top + 1.5, -hl - 0.32), Vector3.new(0.9, 0.6, 0.15))
			addTailLight(b, Vector3.new(sx * (bw / 2 - 0.4), top + 1.6, hl + 0.32), Vector3.new(0.5, 1.2, 0.15))
			addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.35, spec.WheelR * 2 + 0.5), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.35, -spec.Base / 2), col)
			addPart(b, "Fender", Vector3.new(spec.WheelW + 0.4, 0.35, spec.WheelR * 2 + 0.5), CFrame.new(sx * (spec.CW / 2 + spec.WheelW / 2 + 0.25), spec.WheelR + 0.35, spec.Base / 2), col)
		end
		-- łup jedzie na bagażniku dachowym (widać z daleka, że van wiezie kradzione)
		for i = -1, 1 do
			table.insert(b.CargoSlots, { Part = b.Chassis, CF = CFrame.new(0, top + 5.65, boxFront + boxLen / 2 + i * 2.4) })
		end
		-- 4 miejsca (2x2) na bagażniku dachowym obok kradzionych influencerów
		local rackCenterZ = boxFront + boxLen / 2
		for _, sz in { -1, 1 } do
			for _, sx in { -1, 1 } do
				table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.45, top + 5.65, rackCenterZ + sz * 1.55) })
			end
		end
		return CFrame.new(0, top + 1.3, boxFront - 1.3)
	else -- monster
		local bw = spec.CW + 0.6
		local lift = 1.2
		addPart(b, "Frame", Vector3.new(spec.CW - 0.6, lift, spec.CL - 1), CFrame.new(0, top + lift / 2, 0), DARK, Enum.Material.Metal)
		local by = top + lift
		addPart(b, "Body", Vector3.new(bw, 1.4, spec.CL + 0.6), CFrame.new(0, by + 0.7, 0), v.Color, Enum.Material.SmoothPlastic, { Collide = true })
		addPart(b, "Cab", Vector3.new(bw - 0.4, 0.4, 4), CFrame.new(0, by + 1.4 + 2.2, -0.6), v.Color)
		addPart(b, "CabGlass", Vector3.new(bw - 0.5, 2.0, 3.8), CFrame.new(0, by + 1.4 + 1.0, -0.6), GLASS, Enum.Material.Glass, { Transparency = 0.55 })
		addPart(b, "BedRail", Vector3.new(bw, 0.6, 4), CFrame.new(0, by + 1.7, hl - 1.8), darker(col, 0.8))
		addPart(b, "LightBar", Vector3.new(bw - 1, 0.35, 0.35), CFrame.new(0, by + 1.4 + 2.6, -2.2), DARK)
		for i = -2, 2 do
			addHeadlight(b, Vector3.new(i * 0.9, by + 1.4 + 2.6, -2.4), Vector3.new(0.5, 0.3, 0.1))
		end
		for _, sx in { -1, 1 } do
			addTailLight(b, Vector3.new(sx * (bw / 2 - 0.5), by + 0.9, hl + 0.32), Vector3.new(0.7, 0.5, 0.15))
			addPart(b, "Flame", Vector3.new(0.05, 0.6, spec.CL - 2), CFrame.new(sx * (bw / 2 + 0.03), by + 0.7, 0), Color3.fromRGB(255, 140, 0), Enum.Material.Neon)
		end
		addPart(b, "Bumper", Vector3.new(bw, 0.7, 0.6), CFrame.new(0, by + 0.2, -hl - 0.6), Color3.fromRGB(80, 80, 90), Enum.Material.Metal)
		for _, sx in { -1, 1 } do
			table.insert(b.CargoSlots, { Part = b.Chassis, CF = CFrame.new(sx * 1.2, by + 1.4, hl - 1.8) })
		end
		-- 4 skrzynki na pace (BedRail top = by + 2.0) + 1 centralnie na dachu kabiny
		for _, sz in { 2.65, 4.65 } do
			for _, sx in { -1, 1 } do
				table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(sx * 1.25, by + 2.0, sz) })
			end
		end
		table.insert(b.CrateMounts, { Part = b.Chassis, CF = CFrame.new(0, by + 3.8, -0.3) })
		return CFrame.new(0, by + 1.7, -0.6)
	end
end

-- Naczepa: osobny klocek na 2 wolnych kołach, połączony z hakiem BallSocketem (stożek +
-- ograniczony twist, żeby nie składała się w scyzoryk ani nie przewracała na boki).
local function buildTrailer(b: Builder, spec: any, v: any, truckMass: number): number
	local cf = b.CF
	local len = spec.TrailerLen
	local hl = spec.CL / 2
	local trailerMass = truckMass * 0.3
	local hitchLocal = b.HitchLocalPos or Vector3.new(0, 0, hl + 0.6)
	local back, up = Vector3.new(0, 0, 1), Vector3.new(0, 1, 0)

	local cyberTrailerSpec: any = nil
	local driveTrailer = false
	if ModelLibrary and ModelLibrary.DriveTrailerSpec then
		local okSpec, res = pcall(ModelLibrary.DriveTrailerSpec, v.Id, v.Color, v.AccentColor, len)
		if okSpec and type(res) == "table" and type(res.parts) == "table" then
			cyberTrailerSpec = res
			driveTrailer = true
		elseif not okSpec then
			warn("[VehicleService] DriveTrailerSpec failed: " .. tostring(res))
		end
	end
	if not cyberTrailerSpec and v.Id == "getaway" and ModelLibrary and ModelLibrary.GetawayTrailerSpec then
		local okSpec, res = pcall(ModelLibrary.GetawayTrailerSpec, v.Color, v.AccentColor, len)
		if okSpec and type(res) == "table" and type(res.parts) == "table" then
			cyberTrailerSpec = res
		else
			warn("[VehicleService] GetawayTrailerSpec failed: " .. tostring(res))
		end
	end

	if cyberTrailerSpec then
		local meta = cyberTrailerSpec.meta or {}
		local tLen = tonumber(meta.trailerLen) or len
		local deckW = tonumber(meta.deckW) or 6.8
		local deckTopY = tonumber(meta.deckTopY) or 4.225
		local deckH = 0.75
		local deckCenterY = 3.85
		local deckColor = Color3.fromHex("#2b313c")
		local deckMat = Enum.Material.DiamondPlate
		for _, ps in cyberTrailerSpec.parts do
			if ps.n == "TrailerDeck" then
				if type(ps.size) == "table" and ps.size[2] then
					deckH = ps.size[2]
				end
				if type(ps.p) == "table" and ps.p[2] then
					deckCenterY = ps.p[2]
				end
				if ps.c then
					deckColor = Color3.fromHex(ps.c)
				end
				local okMat, mat = pcall(function()
					return (Enum.Material :: any)[ps.m or "DiamondPlate"]
				end)
				if okMat and mat then
					deckMat = mat
				end
				break
			end
		end

		local tWheelR = tonumber(meta.wheelR) or spec.WheelR
		local wheelW = spec.WheelW
		local wheelX = tonumber(meta.wheelX) or 3.15
		local wheelZ = tonumber(meta.wheelZ) or 2.5
		local kingpinZ = tonumber(meta.kingpinZ) or -5.2
		local deckLocalY = deckCenterY - tWheelR
		local zc = hitchLocal.Z - kingpinZ
		local deckCF = cf * CFrame.new(0, deckLocalY, zc)

		local deck = Instance.new("Part")
		deck.Name = "TrailerDeck"
		deck.Size = Vector3.new(deckW, deckH, tLen)
		deck.CFrame = deckCF
		deck.Color = deckColor
		deck.Material = deckMat
		deck.TopSurface = Enum.SurfaceType.Smooth
		deck.BottomSurface = Enum.SurfaceType.Smooth
		deck.Anchored = false
		deck.CanCollide = true
		deck.CustomPhysicalProperties = physProps(trailerMass * 0.85 / (deckW * deckH * tLen), 0.3, 0)
		deck.Parent = b.Model

		if driveTrailer then
			b.Paintable.Trailer = { Spec = cyberTrailerSpec, Deck = deck, CenterY = deckCenterY }
		end

		-- Wszystkie części klatki cybernetycznej / ramp / lamp przyspawane do deck (CanCollide=false, Massless=true)
		local trailerDecor: { any } = {}
		for _, ps in cyberTrailerSpec.parts do
			local t = ps.t or 0
			if driveTrailer and ps.g == "wheel" and t < 1 then
				table.insert(trailerDecor, ps)
				continue
			end
			if ps.g == "wheel" or ps.n == "TrailerDeck" or t >= 1 then
				continue
			end
			local rot = ps.r or { 0, 0, 0 }
			local localCF = CFrame.new(ps.p[1], ps.p[2] - deckCenterY, ps.p[3]) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3]))
			local size = Vector3.new(ps.size[1], ps.size[2], ps.size[3])
			local okMat, mat = pcall(function()
				return (Enum.Material :: any)[ps.m or "SmoothPlastic"]
			end)
			local p: BasePart
			if ps.s == "Wedge" then
				p = Instance.new("WedgePart")
			elseif ps.s == "CornerWedge" then
				p = Instance.new("CornerWedgePart")
			else
				local pp = Instance.new("Part")
				if ps.s == "Ball" then
					pp.Shape = Enum.PartType.Ball
					local d = math.min(size.X, size.Y, size.Z)
					size = Vector3.new(d, d, d)
				elseif ps.s == "Cylinder" then
					pp.Shape = Enum.PartType.Cylinder
				elseif ps.s == "Ellipsoid" then
					local m = Instance.new("SpecialMesh")
					m.MeshType = Enum.MeshType.Sphere
					m.Parent = pp
				end
				p = pp
			end
			local name = ps.n or "TrailerPart"
			p.Name = name
			p.Size = size
			b.Paintable.PartOf[ps] = p
			p.CFrame = deckCF * localCF
			p.Color = Color3.fromHex(ps.c or "#a3a2a5")
			p.Material = if okMat and mat then mat else Enum.Material.SmoothPlastic
			p.Transparency = t
			if p.Material == Enum.Material.Glass and t == 0 then
				p.Transparency = 0.25
			end
			p.CastShadow = p.Material ~= Enum.Material.Neon
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			p.Anchored = false
			p.Massless = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Parent = b.Model
			local w = Instance.new("WeldConstraint")
			w.Part0 = deck
			w.Part1 = p
			w.Parent = p
			if p.Material == Enum.Material.Neon and name:find("Taillight") then
				local light = Instance.new("PointLight")
				light.Color = Color3.fromRGB(255, 30, 30)
				light.Brightness = 0.6
				light.Range = 6
				light.Parent = p
				table.insert(b.TailLights, p)
			end
		end

		local trailerParts: { BasePart } = { deck }
		local wheelVol = math.pi * tWheelR * tWheelR * wheelW
		local wheelLocalY = tWheelR - deckCenterY
		local neonCol = v.AccentColor or Color3.fromRGB(0, 232, 255)
		for _, sx in { -1, 1 } do
			local localPos = Vector3.new(sx * wheelX, wheelLocalY, wheelZ)
			local wheel = Instance.new("Part")
			wheel.Name = "TrailerWheel"
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(wheelW, tWheelR * 2, tWheelR * 2)
			wheel.CFrame = deckCF * CFrame.new(localPos)
			wheel.Color = Color3.fromRGB(22, 24, 28)
			wheel.Material = Enum.Material.Rubber
			wheel.TopSurface = Enum.SurfaceType.Smooth
			wheel.BottomSurface = Enum.SurfaceType.Smooth
			wheel.Anchored = false
			wheel.CanCollide = true
			wheel.CustomPhysicalProperties = physProps(trailerMass * 0.075 / wheelVol, 1.2, 0, 100, 100)
			wheel.Parent = b.Model
			if driveTrailer then
				for _, ps in trailerDecor do
					if not ps._used and math.sign(ps.p[1]) == sx and math.abs(ps.p[3] - wheelZ) < tWheelR and math.abs(math.abs(ps.p[1]) - wheelX) < wheelW + 1.2 then
						ps._used = true
						if not string.find(ps.n or "", "^Tyre") then
							local rot = ps.r or { 0, 0, 0 }
							b.Paintable.PartOf[ps] = specPartAt(ps, deckCF * CFrame.new(ps.p[1], ps.p[2] - deckCenterY, ps.p[3]) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])), wheel, b.Model)
						end
					end
				end
			else
				local neonRim = Instance.new("Part")
				neonRim.Name = "RimGlow"
				neonRim.Shape = Enum.PartType.Cylinder
				neonRim.Size = Vector3.new(wheelW + 0.04, tWheelR * 1.4, tWheelR * 1.4)
				neonRim.CFrame = wheel.CFrame
				neonRim.Color = neonCol
				neonRim.Material = Enum.Material.Neon
				neonRim.Anchored = false
				neonRim.Massless = true
				neonRim.CanCollide = false
				neonRim.CanQuery = false
				neonRim.Parent = b.Model
				local nw = Instance.new("WeldConstraint")
				nw.Part0 = wheel
				nw.Part1 = neonRim
				nw.Parent = neonRim

				local rim = Instance.new("Part")
				rim.Name = "Rim"
				rim.Shape = Enum.PartType.Cylinder
				rim.Size = Vector3.new(wheelW + 0.08, tWheelR * 1.05, tWheelR * 1.05)
				rim.CFrame = wheel.CFrame
				rim.Color = Color3.fromRGB(140, 150, 166)
				rim.Material = Enum.Material.Metal
				rim.Anchored = false
				rim.Massless = true
				rim.CanCollide = false
				rim.CanQuery = false
				rim.Parent = b.Model
				local rw = Instance.new("WeldConstraint")
				rw.Part0 = wheel
				rw.Part1 = rim
				rw.Parent = rim
			end

			local a0 = Instance.new("Attachment")
			a0.Position = localPos
			a0.Parent = deck
			local a1 = Instance.new("Attachment")
			a1.Parent = wheel
			local hinge = Instance.new("HingeConstraint")
			hinge.Attachment0 = a0
			hinge.Attachment1 = a1
			hinge.Parent = wheel

			local ncDeck = Instance.new("NoCollisionConstraint")
			ncDeck.Part0 = deck
			ncDeck.Part1 = wheel
			ncDeck.Parent = wheel
			table.insert(trailerParts, wheel)
		end

		for _, ps in trailerDecor do -- ozdobne osie naczepy (bez fizyki)
			if not ps._used then
				local rot = ps.r or { 0, 0, 0 }
				b.Paintable.PartOf[ps] = specPartAt(ps, deckCF * CFrame.new(ps.p[1], ps.p[2] - deckCenterY, ps.p[3]) * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])), deck, b.Model)
			end
		end

		local hA = Instance.new("Attachment")
		hA.Name = "HitchAtt"
		hA.CFrame = CFrame.fromMatrix(hitchLocal, back, up)
		hA.Parent = b.Chassis
		local tA = Instance.new("Attachment")
		tA.Name = "HitchAtt"
		tA.CFrame = CFrame.fromMatrix(Vector3.new(0, hitchLocal.Y - deckLocalY, kingpinZ), back, up)
		tA.Parent = deck
		local ball = Instance.new("BallSocketConstraint")
		ball.Name = "Hitch"
		ball.Attachment0 = hA
		ball.Attachment1 = tA
		ball.LimitsEnabled = true
		ball.UpperAngle = 55
		ball.TwistLimitsEnabled = true
		ball.TwistLowerAngle = -12
		ball.TwistUpperAngle = 12
		ball.Parent = deck

		for _, tp in trailerParts do
			for _, p in b.Collidable do
				local nc = Instance.new("NoCollisionConstraint")
				nc.Part0 = tp
				nc.Part1 = p
				nc.Parent = tp
			end
		end
		for _, w in b.Model:GetChildren() do
			if w.Name:sub(1, 5) == "Wheel" and w:IsA("BasePart") then
				local nc = Instance.new("NoCollisionConstraint")
				nc.Part0 = deck
				nc.Part1 = w
				nc.Parent = deck
			end
		end

		local deckTopLocalY = deckTopY - deckCenterY
		-- 6 slotów na kradzionych influencerów (2 kolumny x 3 rzędy) wewnątrz neonowej klatki
		for row = -1, 1 do
			for _, sx in { -1, 1 } do
				table.insert(b.CargoSlots, { Part = deck, CF = CFrame.new(sx * 1.45, deckTopLocalY, row * (tLen * 0.28)) })
			end
		end
		-- 8 slotów na skrzynki (2 kolumny x 4 rzędy) wewnątrz neonowej klatki
		for _, rowZ in { -3.55, -1.25, 1.05, 3.35 } do
			for _, sx in { -1, 1 } do
				table.insert(b.CrateMounts, { Part = deck, CF = CFrame.new(sx * 1.35, deckTopLocalY, rowZ) })
			end
		end
		return trailerMass
	end

	-- Fallback: klasyczna naczepa
	local gap = 1.6 -- odległość hak -> przód naczepy
	local deckW = spec.CW + 0.6
	local deckH = 0.7
	local r = spec.WheelR * 0.85
	local wheelW = spec.WheelW
	local zc = hitchLocal.Z + (gap - 0.6) + len / 2 -- środek naczepy względem podwozia
	local deckCF = cf * CFrame.new(0, 0, zc)

	local deck = Instance.new("Part")
	deck.Name = "TrailerDeck"
	deck.Size = Vector3.new(deckW, deckH, len)
	deck.CFrame = deckCF
	deck.Color = Color3.fromRGB(60, 60, 66)
	deck.Material = Enum.Material.DiamondPlate
	deck.TopSurface = Enum.SurfaceType.Smooth
	deck.BottomSurface = Enum.SurfaceType.Smooth
	deck.Anchored = false
	deck.CanCollide = true
	deck.CustomPhysicalProperties = physProps(trailerMass * 0.85 / (deckW * deckH * len), 0.3, 0)
	deck.Parent = b.Model

	local trailerParts: { BasePart } = { deck }
	local function deco(name: string, size: Vector3, localCF: CFrame, color: Color3, mat: Enum.Material?)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = deckCF * localCF
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.Parent = b.Model
		local w = Instance.new("WeldConstraint")
		w.Part0 = deck
		w.Part1 = p
		w.Parent = p
		return p
	end
	local col: Color3 = v.Color
	for _, sx in { -1, 1 } do
		deco("TrailerRail", Vector3.new(0.3, 1.0, len), CFrame.new(sx * (deckW / 2 - 0.15), deckH / 2 + 0.5, 0), Color3.fromRGB(255, 200, 0), Enum.Material.Metal)
		deco("TrailerFender", Vector3.new(wheelW + 0.4, 0.3, r * 2 + 0.6), CFrame.new(sx * (deckW / 2 + wheelW / 2 + 0.2), r + 0.3, 1.5), col)
		local tl = deco("TailLight", Vector3.new(0.7, 0.4, 0.15), CFrame.new(sx * (deckW / 2 - 0.6), 0, len / 2 + 0.08), Color3.fromRGB(200, 20, 20), Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 30, 30)
		light.Brightness = 0.6
		light.Range = 6
		light.Parent = tl
		table.insert(b.TailLights, tl)
	end
	deco("TrailerBack", Vector3.new(deckW, 1.0, 0.3), CFrame.new(0, deckH / 2 + 0.5, len / 2 - 0.15), Color3.fromRGB(255, 200, 0), Enum.Material.Metal)
	deco("Tongue", Vector3.new(0.5, 0.4, gap + 0.6), CFrame.new(0, 0, -len / 2 - (gap + 0.6) / 2 + 0.3), DARK, Enum.Material.Metal)

	-- koła naczepy: wolne (bez napędu), trochę za środkiem żeby nacisk na hak był mały, ale dodatni
	local wheelZ = 1.5
	local wheelVol = math.pi * r * r * wheelW
	for _, sx in { -1, 1 } do
		local localPos = Vector3.new(sx * (deckW / 2 + wheelW / 2 + 0.2), 0, wheelZ)
		local wheel = Instance.new("Part")
		wheel.Name = "TrailerWheel"
		wheel.Shape = Enum.PartType.Cylinder
		wheel.Size = Vector3.new(wheelW, r * 2, r * 2)
		wheel.CFrame = deckCF * CFrame.new(localPos)
		wheel.Color = Color3.fromRGB(25, 25, 28)
		wheel.Material = Enum.Material.Rubber
		wheel.Anchored = false
		wheel.CanCollide = true
		wheel.CustomPhysicalProperties = physProps(trailerMass * 0.075 / wheelVol, 1.2, 0, 100, 100)
		wheel.Parent = b.Model
		local rim = Instance.new("Part")
		rim.Name = "Rim"
		rim.Shape = Enum.PartType.Cylinder
		rim.Size = Vector3.new(wheelW + 0.08, r * 1.1, r * 1.1)
		rim.CFrame = wheel.CFrame
		rim.Color = Color3.fromRGB(200, 200, 205)
		rim.Material = Enum.Material.Metal
		rim.Massless = true
		rim.CanCollide = false
		rim.CanQuery = false
		rim.Parent = b.Model
		local rw = Instance.new("WeldConstraint")
		rw.Part0 = wheel
		rw.Part1 = rim
		rw.Parent = rim
		local a0 = Instance.new("Attachment")
		a0.Position = localPos
		a0.Parent = deck
		local a1 = Instance.new("Attachment")
		a1.Parent = wheel
		local hinge = Instance.new("HingeConstraint")
		hinge.Attachment0 = a0
		hinge.Attachment1 = a1
		hinge.Parent = wheel
		table.insert(trailerParts, wheel)
	end

	-- hak: oś X attachmentów = do tyłu (stożek liczony wokół niej), Y = góra
	local hA = Instance.new("Attachment")
	hA.Name = "HitchAtt"
	hA.CFrame = CFrame.fromMatrix(hitchLocal, back, up)
	hA.Parent = b.Chassis
	local tA = Instance.new("Attachment")
	tA.Name = "HitchAtt"
	tA.CFrame = CFrame.fromMatrix(Vector3.new(0, hitchLocal.Y, -len / 2 - (gap - 0.6)), back, up)
	tA.Parent = deck
	local ball = Instance.new("BallSocketConstraint")
	ball.Name = "Hitch"
	ball.Attachment0 = hA
	ball.Attachment1 = tA
	ball.LimitsEnabled = true
	ball.UpperAngle = 55
	ball.TwistLimitsEnabled = true
	ball.TwistLowerAngle = -12
	ball.TwistUpperAngle = 12
	ball.Parent = deck
	deco("HitchBall", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, hitchLocal.Y, -len / 2 - (gap - 0.6)), Color3.fromRGB(180, 180, 190), Enum.Material.Metal)

	-- naczepa nie koliduje z ciężarówką (ciasno przy haku na zakrętach)
	for _, tp in trailerParts do
		for _, p in b.Collidable do
			local nc = Instance.new("NoCollisionConstraint")
			nc.Part0 = tp
			nc.Part1 = p
			nc.Parent = tp
		end
	end
	for _, w in b.Model:GetChildren() do
		if w.Name:sub(1, 5) == "Wheel" and w:IsA("BasePart") then
			local nc = Instance.new("NoCollisionConstraint")
			nc.Part0 = deck
			nc.Part1 = w
			nc.Parent = deck
		end
	end

	-- 6 slotów: 2 kolumny x 3 rzędy na podłodze naczepy
	for row = -1, 1 do
		for _, sx in { -1, 1 } do
			table.insert(b.CargoSlots, { Part = deck, CF = CFrame.new(sx * deckW / 4, deckH / 2, row * (len / 3)) })
		end
	end
	-- 8 slotów na skrzynki: 2 kolumny x 4 rzędy na podłodze naczepy
	for _, rowZ in { -3.55, -1.25, 1.05, 3.35 } do
		for _, sx in { -1, 1 } do
			table.insert(b.CrateMounts, { Part = deck, CF = CFrame.new(sx * 1.35, deckH / 2, rowZ) })
		end
	end
	return trailerMass
end

-- Przód hulajnogi przyspawany do zwrotnicy (skręca z kołem). localCF względem środka przedniego koła.
local function buildScooterFront(b: Builder, spec: any, v: any, knuckle: BasePart)
	local r = spec.WheelR
	local col: Color3 = v.Color
	local metal = Color3.fromRGB(55, 55, 62)
	local function part(name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, opts: any?): BasePart
		opts = opts or {}
		local p = Instance.new("Part")
		if opts.Shape then
			p.Shape = opts.Shape
		end
		p.Name = name
		p.Size = size
		p.CFrame = knuckle.CFrame * localCF
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = false
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CustomPhysicalProperties = physProps(0.1, 0.3, 0)
		p.Parent = b.Model
		local w = Instance.new("WeldConstraint")
		w.Part0 = knuckle
		w.Part1 = p
		w.Parent = p
		return p
	end
	-- widelec
	for _, sx in { -1, 1 } do
		part("Fork", Vector3.new(0.16, r + 0.9, 0.22), CFrame.new(sx * 0.4, (r + 0.9) / 2, 0), metal, Enum.Material.Metal)
	end
	part("FrontFender", Vector3.new(0.7, 0.15, 1.6), CFrame.new(0, r + 0.22, -0.1), col)
	-- kolumna kierownicy pochylona do tyłu (rake ~15°)
	local stemLen = 3.2
	local rake = math.rad(15)
	local stemBase = Vector3.new(0, r + 0.9, 0)
	local stemCF = CFrame.new(stemBase) * CFrame.Angles(rake, 0, 0) * CFrame.new(0, stemLen / 2, 0)
	part("Stem", Vector3.new(0.32, stemLen, 0.32), stemCF, metal, Enum.Material.Metal)
	local top = stemBase + Vector3.new(0, stemLen * math.cos(rake), stemLen * math.sin(rake))
	part("Handlebar", Vector3.new(2.6, 0.22, 0.22), CFrame.new(top), metal, Enum.Material.Metal)
	for _, sx in { -1, 1 } do
		part("Grip", Vector3.new(0.55, 0.3, 0.3), CFrame.new(top + Vector3.new(sx * 1.15, 0, 0)), DARK)
	end
	part("Display", Vector3.new(0.6, 0.08, 0.4), CFrame.new(top + Vector3.new(0, 0.12, 0.05)), Color3.fromRGB(80, 220, 255), Enum.Material.Neon)
	-- reflektor na kolumnie
	local lampPos = stemBase + Vector3.new(0, 1.3 * math.cos(rake), 1.3 * math.sin(rake) - 0.22)
	local lamp = part("Headlight", Vector3.new(0.5, 0.35, 0.18), CFrame.new(lampPos), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Brightness = 4
	spot.Range = 40
	spot.Angle = 70
	spot.Color = Color3.fromRGB(255, 245, 220)
	spot.Shadows = false
	spot.Parent = lamp
end

local function buildVehicle(v: any, cf: CFrame, owner: Player): VState
	local style = styleFor(v)
	local spec = SPECS[style]
	local model = Instance.new("Model")
	model.Name = ("%s_%s"):format(owner.Name, v.Id)
	model:SetAttribute("OwnerUserId", owner.UserId)
	model:SetAttribute("VehicleId", v.Id)
	model:SetAttribute("OwnerName", owner.Name)

	local r = spec.WheelR
	-- masa podwozia rośnie z Torque (cięższe auto = mocniej taranuje), ale samo
	-- przyspieszenie bierze się z v.Accel – każde auto ma inny "kop".
	local h = VehicleDrive.GetHandling(v.Id)
	local twoWheel = h.TwoWheel == true
	local nWheels = if twoWheel then 2 else 4
	local chassisMass = math.clamp((v.Torque or 3000) * 4 / r / TARGET_ACCEL, 120, 900) * (h.Weight or 1)
	-- lekkie koła: mniejszy efekt żyroskopowy (ciężkie koła kręcące się ~100 rad/s
	-- zamieniały każde przechylenie na wybicie w bok)
	local wheelMass = chassisMass * 0.04
	local maxSpeed = math.min(v.MaxSpeed or 50, MAX_SPEED_CAP)
	local accel = v.Accel or TARGET_ACCEL
	-- moment na koło: F = m * a rozłożone na 4 koła, M = F * r (z naczepą liczymy też jej masę)
	local towMass = if v.Trailer then chassisMass * 0.3 else 0
	local torque = accel * (chassisMass * (1 + 0.04 * nWheels) + towMass) * DRIVER_MASS_MARGIN * r / nWheels

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(spec.CW, spec.CH, spec.CL)
	chassis.CFrame = cf
	chassis.Color = Color3.fromRGB(40, 40, 45)
	chassis.Material = Enum.Material.Metal
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.Anchored = false
	chassis.CanCollide = true
	local vol = spec.CW * spec.CH * spec.CL
	chassis.CustomPhysicalProperties = physProps(chassisMass / vol, 0.3, 0, 1, 1)
	chassis.Parent = model
	model.PrimaryPart = chassis

	local b: Builder = {
		Model = model,
		Chassis = chassis,
		CF = cf,
		Collidable = { chassis },
		TailLights = {},
		CargoSlots = {},
		CrateMounts = {},
		NitroOuterFlames = {},
		NitroInnerFlames = {},
		NitroLights = {},
		NitroEmitters = {},
		NitroTrails = {},
		NitroFires = {},
		HitchLocalPos = nil,
		WheelX = nil,
		Paintable = { PartOf = {} },
	}

	local seatCF = buildBody(b, style, v, spec)

	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = if style == "scooter" then Vector3.new(1.0, 0.35, 1.4) else Vector3.new(2, 0.6, 2)
	seat.CFrame = cf * seatCF
	seat.Color = DARK
	seat.Material = Enum.Material.Fabric
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Anchored = false
	seat.Massless = true
	seat.CanCollide = false
	seat.MaxSpeed = maxSpeed -- tylko dla HUD; jazdę liczy serwer
	seat.Torque = 0
	seat.TurnSpeed = 0
	seat.HeadsUpDisplay = false -- own speedometer on client
	seat.CustomPhysicalProperties = physProps(0.1, 0.3, 0)
	seat.Parent = model
	if b.HideSeat then
		seat.Transparency = 1 -- model ma własne fotele
	end
	local sw = Instance.new("WeldConstraint")
	sw.Part0 = chassis
	sw.Part1 = seat
	sw.Parent = seat

	-- Koła. Łańcuch na każde koło:
	--   podwozie --Prismatic+Spring (zawieszenie)--> Strut --[Steer servo -> Knuckle]--> Motor -> koło
	local motors: { HingeConstraint } = {}
	local steers: { HingeConstraint } = {}
	local wheels: { BasePart } = {}
	local rearWheels: { BasePart } = {}
	local wx = b.WheelX or (spec.CW / 2 + spec.WheelW / 2 + 0.25)
	local wz = spec.Base / 2
	local tireColor = Color3.fromRGB(25, 25, 28)
	local cyberWheels = style == "rocket" or (style == "pickup" and b.HitchLocalPos ~= nil)
	local rimColor = if (style == "sports" or style == "rocket") then Color3.fromRGB(30, 30, 30) else Color3.fromRGB(200, 200, 205)
	local neonRimColor = v.AccentColor or (if style == "rocket" then Color3.fromRGB(0, 240, 255) else Color3.fromRGB(0, 232, 255))
	local wheelVol = if twoWheel then (4 / 3) * math.pi * r * r * r else math.pi * r * r * spec.WheelW
	local rearNormalProps = physProps(wheelMass / wheelVol, 2, 0, 100, 100)
	local motorMaxAccel = accel * (h.Brake or 2.2) * MOTOR_ACCEL_MULT / r

	-- zawieszenie: sprężyna dobrana tak, żeby przy nominalnej geometrii niosła swój udział masy
	local sprungPerWheel = chassisMass / nWheels
	local omega = 2 * math.pi * (h.SuspHz or 2.8)
	local springK = sprungPerWheel * omega * omega
	local springC = 2 * (h.SuspDamping or 0.55) * math.sqrt(springK * sprungPerWheel)
	local sag = sprungPerWheel * workspace.Gravity / springK
	local travel = h.SuspTravel or 0.6
	local SPRING_H = 2
	local up = Vector3.new(0, 1, 0)
	local side = Vector3.new(1, 0, 0)

	local layout = if twoWheel
		then { { "F", 0, -1, true }, { "R", 0, 1, false } }
		else { { "FL", -1, -1, true }, { "FR", 1, -1, true }, { "RL", -1, 1, false }, { "RR", 1, 1, false } }
	for _, def in layout do
		local name, sx, sz, front = def[1], def[2], def[3], def[4]
		local localPos = Vector3.new(sx * wx, 0, sz * wz)
		local wcf = cf * CFrame.new(localPos) -- ta sama orientacja co podwozie: oś cylindra (X) = prawa strona auta

		local wheel = Instance.new("Part")
		wheel.Name = "Wheel" .. name
		wheel.TopSurface = Enum.SurfaceType.Smooth
		wheel.BottomSurface = Enum.SurfaceType.Smooth
		wheel.Anchored = false
		wheel.CanCollide = true
		wheel.CFrame = wcf
		if twoWheel then
			-- hulajnoga: kolizyjna kula (nie "staje na krawędzi" przy pochyleniu), widoczna wąska opona
			wheel.Shape = Enum.PartType.Ball
			wheel.Size = Vector3.new(r * 2, r * 2, r * 2)
			wheel.Transparency = 1
		else
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(spec.WheelW, r * 2, r * 2)
			wheel.Color = tireColor
			wheel.Material = Enum.Material.Rubber
			wheel.Transparency = if b.Hover then 1 else 0
		end
		wheel.CustomPhysicalProperties = rearNormalProps
		wheel.Parent = model
		table.insert(wheels, wheel)
		if not front then
			table.insert(rearWheels, wheel)
		end

		if twoWheel then
			local tire = Instance.new("Part")
			tire.Name = "Tire"
			tire.Shape = Enum.PartType.Cylinder
			tire.Size = Vector3.new(spec.WheelW, r * 2, r * 2)
			tire.CFrame = wcf
			tire.Color = tireColor
			tire.Material = Enum.Material.Rubber
			tire.Massless = true
			tire.CanCollide = false
			tire.CanQuery = false
			tire.CanTouch = false
			tire.Parent = model
			local tw = Instance.new("WeldConstraint")
			tw.Part0 = wheel
			tw.Part1 = tire
			tw.Parent = tire
		end
		if b.WheelDecor then
			-- felgi/szprychy z modelu: spawane do koła (kręcą się i skręcają razem z nim)
			for _, d in b.WheelDecor :: { any } do
				local pos = d.localCF.Position
				if not d.used and math.abs(pos.Z - localPos.Z) < r and math.sign(pos.X) == sx and math.abs(math.abs(pos.X) - wx) < spec.WheelW + 1.2 then
					d.used = true
					if not string.find(d.ps.n or "", "^Tyre") then -- opona = fizyczne koło
						b.Paintable.PartOf[d.ps] = specPartAt(d.ps, cf * d.localCF, wheel, model)
					end
				end
			end
		elseif not b.Hover then
			if cyberWheels then
				local neonRim = Instance.new("Part")
				neonRim.Name = "RimGlow"
				neonRim.Shape = Enum.PartType.Cylinder
				neonRim.Size = Vector3.new(spec.WheelW + 0.04, r * 1.45, r * 1.45)
				neonRim.CFrame = wcf
				neonRim.Color = neonRimColor
				neonRim.Material = Enum.Material.Neon
				neonRim.Anchored = false
				neonRim.Massless = true
				neonRim.CanCollide = false
				neonRim.CanQuery = false
				neonRim.Parent = model
				local nw = Instance.new("WeldConstraint")
				nw.Part0 = wheel
				nw.Part1 = neonRim
				nw.Parent = neonRim
			end

			local rim = Instance.new("Part")
			rim.Name = "Rim"
			rim.Shape = Enum.PartType.Cylinder
			rim.Size = Vector3.new(spec.WheelW + 0.08, r * 1.1, r * 1.1)
			rim.CFrame = wcf
			rim.Color = rimColor
			rim.Material = Enum.Material.Metal
			rim.Anchored = false
			rim.Massless = true
			rim.CanCollide = false
			rim.CanQuery = false
			rim.Parent = model
			local rw = Instance.new("WeldConstraint")
			rw.Part0 = wheel
			rw.Part1 = rim
			rw.Parent = rim
			-- szprycha żeby było widać obrót koła
			local spoke = Instance.new("Part")
			spoke.Name = "Spoke"
			spoke.Size = Vector3.new(spec.WheelW + 0.12, r * 1.0, 0.25)
			spoke.CFrame = wcf
			spoke.Color = if cyberWheels then neonRimColor else v.Color
			spoke.Material = Enum.Material.SmoothPlastic
			spoke.Anchored = false
			spoke.Massless = true
			spoke.CanCollide = false
			spoke.CanQuery = false
			spoke.Parent = model
			local spw = Instance.new("WeldConstraint")
			spw.Part0 = wheel
			spw.Part1 = spoke
			spw.Parent = spoke

		end
		local wheelAtt = Instance.new("Attachment")
		wheelAtt.Name = "AxleAtt"
		wheelAtt.Parent = wheel -- domyślna orientacja: Axis = X koła

		-- kolumna zawieszenia: niewidoczny klocek w środku koła, ślizga się w pionie względem podwozia
		local strut = Instance.new("Part")
		strut.Name = "Strut" .. name
		strut.Size = Vector3.new(0.6, 0.6, 0.6)
		strut.CFrame = wcf
		strut.Transparency = 1
		strut.Anchored = false
		strut.CanCollide = false
		strut.CanQuery = false
		strut.CanTouch = false
		strut.CustomPhysicalProperties = physProps((wheelMass * 0.5) / 0.216, 0.3, 0)
		strut.Parent = model
		local pAtt0 = Instance.new("Attachment")
		pAtt0.Name = "SuspAtt" .. name
		pAtt0.CFrame = CFrame.fromMatrix(localPos, up, side) -- oś X attachmentu = góra
		pAtt0.Parent = chassis
		local pAtt1 = Instance.new("Attachment")
		pAtt1.Name = "SuspAtt"
		pAtt1.CFrame = CFrame.fromMatrix(Vector3.zero, up, side)
		pAtt1.Parent = strut
		local slider = Instance.new("PrismaticConstraint")
		slider.Name = "Susp" .. name
		slider.Attachment0 = pAtt0
		slider.Attachment1 = pAtt1
		slider.LimitsEnabled = true
		slider.LowerLimit = -travel
		slider.UpperLimit = travel
		slider.Restitution = 0
		slider.Parent = strut
		local sAtt0 = Instance.new("Attachment")
		sAtt0.Name = "SpringTop" .. name
		sAtt0.Position = localPos + Vector3.new(0, SPRING_H, 0)
		sAtt0.Parent = chassis
		local sAtt1 = Instance.new("Attachment")
		sAtt1.Name = "SpringBottom"
		sAtt1.Parent = strut
		local spring = Instance.new("SpringConstraint")
		spring.Name = "Spring" .. name
		spring.Attachment0 = sAtt0
		spring.Attachment1 = sAtt1
		spring.Stiffness = springK
		spring.Damping = springC
		spring.FreeLength = SPRING_H + sag
		spring.Visible = false
		spring.Parent = strut

		local mount: BasePart = strut
		if front then
			-- zwrotnica: mała niewidoczna część w środku koła, obracana serwem wokół osi pionowej
			local knuckle = Instance.new("Part")
			knuckle.Name = "Knuckle" .. name
			knuckle.Size = Vector3.new(0.8, 0.8, 0.8)
			knuckle.CFrame = wcf
			knuckle.Transparency = 1
			knuckle.Anchored = false
			knuckle.CanCollide = false
			knuckle.CanQuery = false
			knuckle.CanTouch = false
			knuckle.Massless = false
			knuckle.CustomPhysicalProperties = physProps((wheelMass * 0.5) / 0.512, 0.3, 0)
			knuckle.Parent = model

			local cAtt = Instance.new("Attachment")
			cAtt.Name = "SteerAtt" .. name
			cAtt.CFrame = CFrame.fromMatrix(Vector3.zero, up, side) -- oś X attachmentu = góra
			cAtt.Parent = strut
			local kAtt = Instance.new("Attachment")
			kAtt.Name = "SteerAtt"
			kAtt.CFrame = CFrame.fromMatrix(Vector3.zero, up, side)
			kAtt.Parent = knuckle

			local steer = Instance.new("HingeConstraint")
			steer.Name = "Steer" .. name
			steer.Attachment0 = cAtt
			steer.Attachment1 = kAtt
			steer.ActuatorType = Enum.ActuatorType.Servo
			steer.AngularSpeed = 6
			steer.ServoMaxTorque = chassisMass * 800
			steer.TargetAngle = 0
			steer.LimitsEnabled = true
			steer.LowerAngle = -40
			steer.UpperAngle = 40
			steer.Parent = knuckle
			table.insert(steers, steer)
			mount = knuckle
			if twoWheel then
				b.FrontKnuckle = knuckle
			end
		end

		local mountAtt = Instance.new("Attachment")
		mountAtt.Name = "Axle" .. name
		mountAtt.Parent = mount -- środek koła, domyślna orientacja = oś X (prawa strona)

		local motor = Instance.new("HingeConstraint")
		motor.Name = "Motor" .. name
		motor.Attachment0 = mountAtt
		motor.Attachment1 = wheelAtt
		motor.ActuatorType = Enum.ActuatorType.Motor
		motor.MotorMaxTorque = torque * PARK_BRAKE
		motor.MotorMaxAcceleration = motorMaxAccel
		motor.AngularVelocity = 0
		motor.Parent = wheel
		table.insert(motors, motor)
	end

	-- hulajnoga: widelec + kierownica skręcają razem z przednim kołem
	if twoWheel and b.FrontKnuckle then
		buildScooterFront(b, spec, v, b.FrontKnuckle)
	end

	-- koła nie kolidują z własną karoserią
	for _, w in wheels do
		for _, p in b.Collidable do
			local nc = Instance.new("NoCollisionConstraint")
			nc.Part0 = w
			nc.Part1 = p
			nc.Parent = w
		end
	end

	-- części kół modelu, które nie trafiły na fizyczne koło (np. dodatkowa oś ozdobna) = statyczne
	if b.WheelDecor then
		for _, d in b.WheelDecor :: { any } do
			if not d.used then
				b.Paintable.PartOf[d.ps] = specPartAt(d.ps, cf * d.localCF, chassis, model)
			end
		end
	end
	if v.Trailer and spec.TrailerLen then
		buildTrailer(b, spec, v, chassisMass)
	end
	-- tylko tyle slotów, ile auto ma w Config
	local cargoCap = math.min(v.CargoSlots or 0, #b.CargoSlots)
	local slots: { CargoSlot } = {}
	for i = 1, cargoCap do
		slots[i] = b.CargoSlots[i]
	end
	model:SetAttribute("CargoCapacity", cargoCap)
	model:SetAttribute("CargoCount", 0)

	local crateMax = math.max(1, v.CrateSlots or 1)
	while #b.CrateMounts < crateMax do
		local idx = #b.CrateMounts
		table.insert(b.CrateMounts, { Part = chassis, CF = CFrame.new(0, spec.CH / 2 + 1.5, idx * 2) })
	end
	model:SetAttribute("CrateTrunkCount", 0)
	model:SetAttribute("CrateTrunkMax", crateMax)

	-- docisk (tylko na ziemi, rośnie z prędkością) – stabilność w zakrętach
	local cAttCenter = Instance.new("Attachment")
	cAttCenter.Name = "CenterAtt"
	cAttCenter.Parent = chassis
	local df = Instance.new("VectorForce")
	df.Name = "Downforce"
	df.Attachment0 = cAttCenter
	df.RelativeTo = Enum.ActuatorRelativeTo.World
	df.ApplyAtCenterOfMass = true
	df.Force = Vector3.zero
	df.Parent = chassis

	-- stabilizator yaw (+ tłumienie roll/pitch). Działa lokalnie u właściciela fizyki,
	-- serwer tylko ustawia docelowy yaw rate wynikający ze skrętu kół.
	local totalMass = chassisMass + wheelMass * nWheels
	local len = math.max(spec.CL, spec.Base + r * 2)
	local yawInertia = totalMass * (len * len + (spec.CW + spec.WheelW * 2) ^ 2) / 12
	local stab = Instance.new("AngularVelocity")
	stab.Name = "Stabilizer"
	stab.Attachment0 = cAttCenter
	stab.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	stab.ReactionTorqueEnabled = false
	stab.AngularVelocity = Vector3.zero
	stab.MaxTorque = 0
	stab.Parent = chassis

	local driftEmitters: { ParticleEmitter } = {}
	if not twoWheel then
		model:SetAttribute("Drifting", false)
		for _, sx in { -1, 1 } do
			local att = Instance.new("Attachment")
			att.Name = "DriftSmokeAtt" .. (sx < 0 and "L" or "R")
			att.Position = Vector3.new(sx * wx, -r + 0.35, wz)
			att.Parent = chassis
			local smoke = Instance.new("ParticleEmitter")
			smoke.Name = "DriftSmoke"
			smoke.EmissionDirection = Enum.NormalId.Back
			smoke.Speed = NumberRange.new(4, 9)
			smoke.Lifetime = NumberRange.new(0.35, 0.6)
			smoke.Rate = 28
			smoke.Size = NumberSequence.new(0.7, 2.2)
			smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
			smoke.Color = ColorSequence.new(Color3.fromRGB(235, 235, 245))
			smoke.SpreadAngle = Vector2.new(18, 12)
			smoke.Enabled = false
			smoke.Parent = att
			table.insert(driftEmitters, smoke)
		end
	end
	local fuelLeft = (fuelReady[owner] or 0) - os.clock()
	model:SetAttribute("FuelReadyAt", if fuelLeft > 0 then workspace:GetServerTimeNow() + fuelLeft else 0)
	if v.Ability then
		local left = math.max(0, ((abilityReady[owner] or {})[v.Id] or 0) - os.clock())
		model:SetAttribute("NitroActive", false)
		model:SetAttribute("AbilityEndAt", 0)
		model:SetAttribute("AbilityReadyAt", if left > 0 then workspace:GetServerTimeNow() + left else 0)
	end

	-- parametry dla VehicleDrive (czyta je też klient kierowcy)
	local stabTorque = yawInertia * (h.YawAccel or 9)
	if twoWheel then
		-- jednoślad: stabilizator musi utrzymać przechył z kierowcą (masa x g x wysokość) z dużym zapasem
		stabTorque = math.max(stabTorque, totalMass * workspace.Gravity * 2.5 * 8)
	end
	model:SetAttribute("WheelR", r)
	model:SetAttribute("Wheelbase", spec.Base)
	model:SetAttribute("MaxSpeed", maxSpeed)
	model:SetAttribute("DriveTorque", torque)
	model:SetAttribute("MotorMaxAccel", motorMaxAccel)
	model:SetAttribute("StabTorque", stabTorque)
	model:SetAttribute("Mass", totalMass)
	model:SetAttribute("TwoWheel", twoWheel)
	model:SetAttribute("DriverUserId", 0)

	local state: VState = {
		Model = model,
		Owner = owner,
		Def = v,
		Spec = spec,
		Chassis = chassis,
		Seat = seat,
		Drive = nil :: any, -- VehicleDrive.Bind po złożeniu modelu
		MaxSpeed = maxSpeed,
		TwoWheel = twoWheel,
		TailLights = b.TailLights,
		SpeedViolSince = nil,
		PenaltyUntil = 0,
		NitroActive = false,
		NitroEndClock = 0,
		NitroMaxSpeed = maxSpeed,
		NitroOuterFlames = b.NitroOuterFlames,
		NitroInnerFlames = b.NitroInnerFlames,
		NitroLights = b.NitroLights,
		NitroEmitters = b.NitroEmitters,
		NitroTrails = b.NitroTrails,
		NitroFires = b.NitroFires,
		HandbrakeHeld = false,
		Drifting = false,
		DriftEmitters = driftEmitters,
		Mass = totalMass,
		EmptySince = os.clock(),
		FlipSince = nil,
		LastRamCheck = 0,
		RamHits = {},
		DriverOwned = nil,
		Conns = {},
		Cargo = {},
		CargoVisuals = {},
		CargoSlots = slots,
		LoadPrompt = nil,
		CrateTrunk = {},
		CrateMounts = b.CrateMounts,
		CrateTrunkMax = crateMax,
		Paintable = b.Paintable,
		GlowParts = {},
	}
	local drive = VehicleDrive.Bind(model)
	assert(drive, "VehicleDrive.Bind failed for " .. tostring(v.Id))
	state.Drive = drive
	return state
end

----------------------------------------------------------------------
-- Lakier (Shared/VehiclePaint): przemalowuje gotowe auto w miejscu, bez przebudowy fizyki, łupu i skrzynek
----------------------------------------------------------------------
-- Kukirin nie ma modelu ze specu: część -> slot
local SCOOTER_SLOT = {
	Deck = "Body", Neck = "Body", RearFender = "Body", FrontFender = "Body", Spoke = "Body",
	UnderGlow = "Accent", Display = "Accent",
	Rim = "Rims",
}
local SCOOTER_STOCK = { Accent = Color3.fromRGB(80, 220, 255), Rims = Color3.fromRGB(200, 200, 205) }

local function recolor(partOf: { [any]: BasePart }, built: any, painted: any)
	for i, ps in built.parts do
		local part, new = partOf[ps], painted.parts[i]
		if part and new and new.c then
			part.Color = Color3.fromHex(new.c)
		end
	end
end

local function paintVehicle(st: VState, paint: any)
	local v, pt = st.Def, st.Paintable
	local c = VehiclePaint.Colors(v, paint)
	if st.TwoWheel then
		for _, p in st.Model:GetChildren() do
			local slot = SCOOTER_SLOT[p.Name]
			if slot and p:IsA("BasePart") then
				p.Color = c[slot] or SCOOTER_STOCK[slot]
			end
		end
	end
	if pt.Car then
		recolor(pt.PartOf, pt.Car, ModelLibrary.DriveSpec(v.Id, c.Body, c.Accent, c.Rims))
	end
	if pt.Trailer then
		recolor(pt.PartOf, pt.Trailer.Spec, ModelLibrary.DriveTrailerSpec(v.Id, c.Body, c.Accent, st.Spec.TrailerLen, c.Rims))
	end

	for _, p in st.GlowParts do
		p:Destroy()
	end
	table.clear(st.GlowParts)
	if not c.Glow then
		return
	end
	local function glow(dims: any, anchor: BasePart, groundY: number)
		for _, ps in VehiclePaint.GlowParts(dims, c.Glow) do
			table.insert(st.GlowParts, specPartAt(ps, anchor.CFrame * CFrame.new(ps.p[1], ps.p[2] - groundY, ps.p[3]), anchor, st.Model))
		end
	end
	glow(if pt.Car then pt.Car.dims else VehiclePaint.ScooterDims, st.Chassis, st.Spec.WheelR)
	if pt.Trailer then
		glow(pt.Trailer.Spec.dims, pt.Trailer.Deck, pt.Trailer.CenterY)
	end
end

local function tryPaint(st: VState, paint: any)
	local ok, err = pcall(paintVehicle, st, paint)
	if not ok then
		warn("[VehicleService] paint failed for " .. tostring(st.Def.Id) .. ": " .. tostring(err))
	end
end

----------------------------------------------------------------------
-- Network ownership
----------------------------------------------------------------------
local function setOwnership(st: VState, player: Player?)
	if st.DriverOwned == player then
		return
	end
	st.DriverOwned = player
	-- klient kierowcy liczy jazdę tylko gdy ten atrybut = jego UserId (patrz VehicleDriver.client)
	st.Model:SetAttribute("DriverUserId", if player then player.UserId else 0)
	for _, d in st.Model:GetDescendants() do
		if d:IsA("BasePart") and not d.Anchored then
			pcall(function()
				d:SetNetworkOwner(player)
			end)
		end
	end
end

----------------------------------------------------------------------
-- Kierowca bez masy: postać przyspawana do fotela dokładała ciężar wysoko i z tyłu
-- (Kukirin po wsiadaniu przysiadał na tyle, stabilizator to prostował i wbijał koło w ziemię
-- albo hulajnoga się wywracała). Na czas jazdy części postaci są Massless, potem przywracamy.
----------------------------------------------------------------------
local masslessSaved: { [Model]: { [BasePart]: boolean } } = setmetatable({}, { __mode = "k" }) :: any

local function setCharacterMassless(char: Model?, on: boolean)
	if not char then
		return
	end
	if on then
		if masslessSaved[char] then
			return
		end
		local saved: { [BasePart]: boolean } = {}
		masslessSaved[char] = saved
		for _, d in char:GetDescendants() do
			if d:IsA("BasePart") then
				saved[d] = d.Massless
				d.Massless = true
			end
		end
	else
		local saved = masslessSaved[char]
		if not saved then
			return
		end
		masslessSaved[char] = nil
		for part, was in saved do
			if part.Parent then
				part.Massless = was
			end
		end
	end
end

----------------------------------------------------------------------
-- Usuwanie
----------------------------------------------------------------------
local function destroyVehicle(player: Player, reason: string?)
	local st = vehicles[player]
	if not st then
		return
	end
	vehicles[player] = nil
	-- łup z paki: oddajemy StealService (tylko to, co jeszcze leży na pace)
	if #st.Cargo > 0 then
		local items = st.Cargo
		st.Cargo = {}
		local pos = st.Chassis.Position
		VehicleService.CargoEjected:Fire(player, items, reason or "destroyed", pos)
	end
	-- skrzynki z bagażnika: powiadamiamy subskrybentów przed zniszczeniem modelu
	if #st.CrateTrunk > 0 then
		local ejected: { { Uid: string, CrateId: string } } = {}
		for _, entry in st.CrateTrunk do
			table.insert(ejected, entry.Item)
			if entry.Visual and entry.Visual.Parent then
				entry.Visual:Destroy()
			end
		end
		st.CrateTrunk = {}
		st.Model:SetAttribute("CrateTrunkCount", 0)
		VehicleService.CrateTrunkEjected:Fire(player, ejected, reason or "destroyed")
	end
	for _, c in st.Conns do
		c:Disconnect()
	end
	local occ = st.Seat.Occupant
	if st.Flight and occ then
		JetFlight.Drop(player, st.Flight)
	end
	if occ then
		setCharacterMassless(occ.Parent :: Model?, false)
		occ.Sit = false
	end
	if st.SeatedChar then
		setCharacterMassless(st.SeatedChar, false)
		st.SeatedChar = nil
	end
	st.Model:Destroy()
end

----------------------------------------------------------------------
-- Sterowanie (Heartbeat)
----------------------------------------------------------------------
local function occupantPlayer(st: VState): Player?
	local hum = st.Seat.Occupant
	if not hum or not hum.Parent then
		return nil
	end
	return Players:GetPlayerFromCharacter(hum.Parent)
end

local function flipUpright(st: VState)
	local ch = st.Chassis
	local pos = ch.Position
	local look = ch.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	local target = CFrame.lookAt(pos + Vector3.new(0, st.Spec.WheelR + 3, 0), pos + Vector3.new(0, st.Spec.WheelR + 3, 0) + flat.Unit)
	st.Model:PivotTo(target)
	for _, d in st.Model:GetDescendants() do
		if d:IsA("BasePart") then
			d.AssemblyLinearVelocity = Vector3.zero
			d.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false
rayParams.RespectCanCollide = true

local function checkRam(st: VState, driver: Player)
	local now = os.clock()
	if now - st.LastRamCheck < 0.1 then
		return
	end
	st.LastRamCheck = now
	local ch = st.Chassis
	local spec = st.Spec
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local excl: { Instance } = { st.Model }
	if driver.Character then
		table.insert(excl, driver.Character)
	end
	op.FilterDescendantsInstances = excl
	local size = Vector3.new(spec.CW + spec.WheelW * 2 + 2, spec.WheelR * 2 + 4, spec.CL + 3)
	local parts = workspace:GetPartBoundsInBox(ch.CFrame * CFrame.new(0, 1, 0), size, op)
	local seen: { [Player]: boolean } = {}
	for _, p in parts do
		local model = p:FindFirstAncestorOfClass("Model")
		while model and not model:FindFirstChildOfClass("Humanoid") do
			model = model.Parent and model.Parent:FindFirstAncestorOfClass("Model") or nil
		end
		if model then
			local victim = Players:GetPlayerFromCharacter(model)
			if victim and victim ~= driver and not seen[victim] then
				seen[victim] = true
				local hum = model:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and hum.SeatPart == nil then
					local last = st.RamHits[victim]
					if not last or now - last > RAM_DEBOUNCE then
						st.RamHits[victim] = now
						local vroot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
						if vroot then
							-- lekki odrzut w kierunku jazdy (Knock zrobi resztę)
							local dir = ch.AssemblyLinearVelocity
							pcall(function()
								vroot.AssemblyLinearVelocity = dir * 0.6 + Vector3.new(0, 35, 0)
							end)
						end
						task.spawn(function()
							if callSvc("CombatService", "Knock", victim, driver) == true then
								callSvc("ShameService", "Note", victim, "RunOver") -- Ściana Wstydu na hubie
							end
						end)
					end
				end
			end
		end
	end
end

local function setNitroVisuals(st: VState, active: boolean)
	for _, p in st.NitroOuterFlames do
		p.Transparency = if active then 0.2 else 1
	end
	for _, p in st.NitroInnerFlames do
		p.Transparency = if active then 0 else 1
	end
	for _, l in st.NitroLights do
		l.Enabled = active
	end
	for _, em in st.NitroEmitters do
		em.Enabled = active
	end
	for _, tr in st.NitroTrails do
		tr.Enabled = active
	end
	for _, f in st.NitroFires do
		f.Size = if active then 9 else 3
		f.Color = if active then Color3.fromRGB(0, 240, 255) else Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 0, 180)
	end
end

-- Skok nie może służyć do przeskakiwania murów cudzej bazy (ta sama zasada co jumpGate w PlotService):
-- sprawdzamy drogę auta na czas lotu.
local function jumpsIntoBase(st: VState, player: Player, seconds: number): boolean
	local pos, vel = st.Chassis.Position, st.Chassis.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local look = st.Chassis.CFrame.LookVector
	local dir = if flat.Magnitude > 5 then flat.Unit else Vector3.new(look.X, 0, look.Z)
	for d = 0, math.max(40, flat.Magnitude * seconds), 10 do
		local _, owner = Registry.PlotService.GetPlotAt(pos + dir * d)
		if owner and owner ~= player and callSvc("CoopService", "AreCrew", owner, player) ~= true then
			return true
		end
	end
	return false
end

-- Cars without a rocket engine get flames at the back the first time they burn station fuel
local function addExhaust(st: VState)
	for _, side in { -1, 1 } do
		local at = Instance.new("Attachment")
		at.Name = "FuelFlame"
		at.Position = Vector3.new(side * st.Spec.CW * 0.3, 0, st.Spec.CL / 2 + 0.3)
		at.Parent = st.Chassis
		local em = Instance.new("ParticleEmitter")
		em.Texture = "rbxasset://textures/particles/fire_main.dds"
		em.EmissionDirection = Enum.NormalId.Back
		em.Speed = NumberRange.new(14, 22)
		em.Lifetime = NumberRange.new(0.2, 0.35)
		em.Rate = 45
		em.Size = NumberSequence.new(1.6, 0.3)
		em.Transparency = NumberSequence.new(0.1, 1)
		em.Color = ColorSequence.new(Color3.fromRGB(90, 220, 255), Color3.fromRGB(255, 110, 30))
		em.LightEmission = 0.9
		em.SpreadAngle = Vector2.new(6, 6)
		em.Enabled = false
		em.Parent = at
		table.insert(st.NitroEmitters, em)
	end
end

local function startBoost(st: VState, maxSpeed: number, seconds: number)
	st.NitroActive = true
	st.NitroEndClock = os.clock() + seconds
	st.NitroMaxSpeed = maxSpeed
	st.Model:SetAttribute("BoostMaxSpeed", maxSpeed)
	st.Model:SetAttribute("NitroActive", true)
	setNitroVisuals(st, true)
end

local function playOn(st: VState, sound: string)
	local tag = "SFX:" .. sound
	if CollectionService:HasTag(st.Chassis, tag) then
		CollectionService:RemoveTag(st.Chassis, tag)
	end
	CollectionService:AddTag(st.Chassis, tag)
end

local function notifyYellow(player: Player, text: string)
	notify(player, text, YELLOW)
end

-- One boost from the gas station (NitroService), in any car, also in a race. The caller checked that the player drives their own car.
local function useFuel(st: VState, player: Player)
	local N = Config.NitroFuel
	local now = os.clock()
	if st.NitroActive or now < (fuelReady[player] or 0) or player:GetAttribute("RaceFinish") then
		return
	end
	if callSvc("NitroService", "Take", player) ~= true then
		notify(player, "⛽ No nitro left! Fill up at the gas station on Neon Desert.", YELLOW)
		return
	end
	fuelReady[player] = now + N.Cooldown
	if #st.NitroEmitters == 0 then
		addExhaust(st)
	end
	local wallNow = workspace:GetServerTimeNow()
	st.Model:SetAttribute("FuelEndAt", wallNow + N.Duration)
	st.Model:SetAttribute("FuelReadyAt", wallNow + N.Cooldown)
	st.Model:SetAttribute("FuelActive", true)
	startBoost(st, VehicleDrive.FuelBoost(st.Def.Id).MaxSpeed, N.Duration)
	playOn(st, "NitroBoost")
end

-- Supermoc auta (Config.VehicleAbilities). Wołający sprawdził już, że player siedzi za kierownicą swojego auta.
local function useAbility(st: VState, player: Player)
	local ab = st.Def.Ability and Config.VehicleAbilities[st.Def.Ability]
	local now = os.clock()
	local ready = abilityReady[player] or {}
	if not ab or now < (ready[st.Def.Id] or 0) then
		return
	end
	local flying = ab.Climb and st.Flight ~= nil -- once more in the air = back up
	if ab.Boost and st.NitroActive and not flying then
		return -- bought nitro is burning: don't cut it short
	end
	if player:GetAttribute("RaceFinish") then
		return
	end
	-- in a race only nitro works: a jump or a trick could skip a part of the track
	local racing = player:GetAttribute("InRace") ~= nil
	if racing and not ab.Boost then
		notify(player, "🏁 Only nitro works in a race!", YELLOW)
		return
	end
	-- the jet is over the walls after half a second, then JetFlight watches it
	if ab.Jump and not racing and not flying and jumpsIntoBase(st, player, if ab.Climb then 0.7 else 1.2) then
		notify(player, "🧱 No jumping into other players' bases!", YELLOW)
		return
	end
	abilityReady[player] = ready
	local time = racing and ab.Race or ab -- the jet's 2 s cooldown is for flying, not for non-stop nitro on a track
	ready[st.Def.Id] = now + time.Cooldown
	local wallNow = workspace:GetServerTimeNow()
	st.Model:SetAttribute("AbilityEndAt", wallNow + time.Duration)
	st.Model:SetAttribute("AbilityReadyAt", wallNow + time.Cooldown)
	if ab.Climb and not racing and not st.Flight then
		st.Flight = JetFlight.Begin(st.GroundCF or st.Chassis.CFrame, now)
	end
	if ab.Boost and not st.NitroActive then
		startBoost(st, ab.Boost.MaxSpeed, time.Duration)
	end
	if ab.Jump and not racing then
		st.Model:SetAttribute("HopAt", wallNow) -- skacze VehicleDrive u właściciela fizyki
	end
	if ab.Kind and not racing then
		local ok, err = pcall(VehicleAbilities[ab.Kind], {
			Player = player,
			Model = st.Model,
			Chassis = st.Chassis,
			WheelR = st.Spec.WheelR,
			Length = st.Spec.CL,
			Ability = ab,
			Call = callSvc,
			Notify = function(p: Player, text: string)
				notify(p, text, YELLOW)
			end,
			Alive = function()
				return vehicles[player] == st and occupantPlayer(st) == player
			end,
			CarOf = function(p: Player)
				local other = vehicles[p]
				-- racers can't be touched, unless they have loot (RaceService)
				local safe = p:GetAttribute("InRace") and not p:GetAttribute("RaceLoot") or p:GetAttribute("RaceFinish")
				return if other and occupantPlayer(other) == p and not safe then other else nil
			end,
		})
		if not ok then
			warn("[VehicleService] ability failed for " .. tostring(st.Def.Id) .. ": " .. tostring(err))
		end
	end
	playOn(st, ab.Sound)
end

-- The server's side of a flight, every frame until the landing.
local function stepFlight(st: VState, driver: Player?, grounded: boolean, now: number)
	local ch = st.Chassis
	if driver then
		local fell = JetFlight.Take(driver) -- back at the wheel before touching the ground
		st.Flight = st.Flight or fell
	end
	local flight = st.Flight
	if not flight then
		if grounded then
			st.GroundCF = ch.CFrame
		end
		return
	end
	local state, why = JetFlight.Step(flight, st.Owner, ch.Position, grounded, now)
	local keepUp = if state == "flying" then JetFlight.KeepUp(st.Owner, ch.Position, ch.AssemblyLinearVelocity) else nil
	if st.Model:GetAttribute("KeepUp") ~= keepUp then
		st.Model:SetAttribute("KeepUp", keepUp)
	end
	if state == "flying" then
		return
	end
	st.Flight = nil
	if state == "home" then
		st.Model:SetAttribute("HopAt", 0) -- whoever runs the physics stops flying
		st.Drive.HopSeen = 0
		st.PenaltyUntil = now + 0.5 -- the server holds the car while it is put down
		setOwnership(st, nil)
		st.Model:PivotTo(flight.Home + Vector3.new(0, 2, 0))
		for _, d in st.Model:GetDescendants() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end
		notify(st.Owner, why :: string, YELLOW)
	end
end

local function setDriftState(st: VState, active: boolean)
	-- tylko stan "na pokaz" (dym, atrybut dla UI/SFX). Tarcie kół zmienia VehicleDrive u właściciela fizyki.
	if st.Drifting == active then
		return
	end
	st.Drifting = active
	if not st.TwoWheel then
		st.Model:SetAttribute("Drifting", active)
	end
end

local function stepVehicle(st: VState, dt: number)
	local ch = st.Chassis
	if not ch.Parent or not st.Seat.Parent then
		destroyVehicle(st.Owner, "destroyed")
		return
	end
	local spec = st.Spec
	local r = spec.WheelR

	local driver = occupantPlayer(st)
	local now = os.clock()

	-- fall-out-of-world
	if ch.Position.Y < workspace.FallenPartsDestroyHeight + 50 then
		destroyVehicle(st.Owner, "destroyed")
		return
	end

	local vel = ch.AssemblyLinearVelocity
	local cf = ch.CFrame
	local speed = vel:Dot(cf.LookVector) -- >0 do przodu
	local absSpeed = vel.Magnitude

	if driver then
		st.EmptySince = nil
		-- anty-cheat: klient ma ownership, więc pilnujemy prędkości poziomej
		local limit = (if st.NitroActive then st.NitroMaxSpeed else st.MaxSpeed) * SPEED_SLACK + SPEED_SLACK_ADD
		local horiz = Vector3.new(vel.X, 0, vel.Z).Magnitude
		if horiz > limit then
			st.SpeedViolSince = st.SpeedViolSince or now
			if now - (st.SpeedViolSince :: number) > SPEED_VIOLATION_TIME and now >= st.PenaltyUntil then
				st.PenaltyUntil = now + SPEED_PENALTY_TIME
				setOwnership(st, nil)
				local scale = limit / horiz
				ch.AssemblyLinearVelocity = Vector3.new(vel.X * scale, vel.Y, vel.Z * scale)
				warn(("[VehicleService] %s overspeed %.0f > %.0f, ownership reclaimed"):format(driver.Name, horiz, limit))
			end
		else
			st.SpeedViolSince = nil
		end
		setOwnership(st, if now < st.PenaltyUntil then nil else driver)
	else
		st.HandbrakeHeld = false
		st.SpeedViolSince = nil
		if not st.EmptySince then
			st.EmptySince = now
		end
		setOwnership(st, nil)
		if now - (st.EmptySince :: number) > EMPTY_DESPAWN then
			destroyVehicle(st.Owner, "despawn")
			return
		end
	end

	-- Nitro boost expiration / exit cleanup
	if st.NitroActive and (not driver or now >= st.NitroEndClock) then
		st.NitroActive = false
		st.Model:SetAttribute("NitroActive", false)
		st.Model:SetAttribute("BoostMaxSpeed", nil)
		if st.Model:GetAttribute("FuelActive") then
			st.Model:SetAttribute("FuelActive", false)
			st.Model:SetAttribute("FuelEndAt", 0)
		else
			st.Model:SetAttribute("AbilityEndAt", 0)
		end
		setNitroVisuals(st, false)
	end

	-- Drift (stan na pokaz): ta sama histereza co w VehicleDrive
	local wantDrift = false
	if driver and st.HandbrakeHeld and not st.TwoWheel then
		if absSpeed > DC.DRIFT_ENTER_SPEED or (st.Drifting and absSpeed >= DC.DRIFT_EXIT_SPEED) then
			wantDrift = true
		end
	end
	if wantDrift ~= st.Drifting then
		setDriftState(st, wantDrift)
	end

	local throttle = if driver then st.Seat.ThrottleFloat else 0
	local grounded: boolean
	if driver and st.DriverOwned == driver then
		-- jazdę liczy klient kierowcy (zero opóźnienia). Serwer tylko sprawdza grunt pod dym.
		rayParams.FilterDescendantsInstances = { st.Model, driver.Character or st.Model }
		grounded = cf.UpVector.Y > 0.5 and workspace:Raycast(ch.Position, -cf.UpVector * (r + 2.5), rayParams) ~= nil
	else
		VehicleDrive.Step(st.Drive, {
			Throttle = throttle,
			Steer = if driver then st.Seat.SteerFloat else 0,
			Handbrake = st.HandbrakeHeld,
			Driver = driver and driver.Character or nil,
		}, dt)
		grounded = st.Drive.Grounded
	end

	stepFlight(st, driver, grounded, now)

	-- światła stopu (gaz przeciwnie do ruchu albo ręczny)
	local braking = st.HandbrakeHeld or (throttle > 0 and speed < -2) or (throttle < 0 and speed > 2)
	for _, t in st.TailLights do
		local l = t:FindFirstChildOfClass("PointLight")
		if l then
			l.Brightness = braking and 3 or 0.6
		end
	end

	for _, em in st.DriftEmitters do
		local wantSmoke = st.Drifting and grounded
		if em.Enabled ~= wantSmoke then
			em.Enabled = wantSmoke
		end
	end

	-- auto-flip
	if cf.UpVector.Y < 0.25 then
		if not st.FlipSince then
			st.FlipSince = now
		elseif now - st.FlipSince > FLIP_TIME and absSpeed < 15 then
			st.FlipSince = nil
			setOwnership(st, nil)
			flipUpright(st)
		end
	else
		st.FlipSince = nil
	end

	-- prompt "Load" przy pace: tylko gdy właściciel niesie łup i jest miejsce
	local lp = st.LoadPrompt
	if lp then
		local want = st.Owner:GetAttribute("CarryingInfluencer") ~= nil and #st.Cargo < #st.CargoSlots
		if lp.Enabled ~= want then
			lp.Enabled = want
		end
	end

	-- taranowanie
	if driver and absSpeed > RAM_SPEED and not driver:GetAttribute("InRace") then
		checkRam(st, driver)
	end
end

----------------------------------------------------------------------
-- Spawn
----------------------------------------------------------------------
local function groundAt(pos: Vector3, exclude: { Instance }): number?
	rayParams.FilterDescendantsInstances = exclude
	local res = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -60, 0), rayParams)
	if res then
		return res.Position.Y
	end
	return nil
end

-- Na działce auto ma patrzeć w stronę bramy (Entrance), a nie w tylną ścianę.
local function towardEntrance(plot: any, from: Vector3): Vector3?
	if typeof(plot) ~= "Instance" then
		return nil
	end
	local ent = plot:FindFirstChild("Entrance", true)
	if not ent or not ent:IsA("BasePart") then
		return nil
	end
	local d = ent.Position - from
	d = Vector3.new(d.X, 0, d.Z)
	if d.Magnitude < 4 then
		return nil
	end
	return d.Unit
end

local function findSpawnCFrame(player: Player, root: BasePart, spec: any): CFrame?
	local exclude: { Instance } = { vehiclesFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local gateDir = towardEntrance(callSvc("PlotService", "GetPlotAt", root.Position), root.Position)
	if gateDir then
		flat = gateDir
	end
	local right = flat:Cross(Vector3.yAxis)
	local candidates = {
		root.Position + flat * SPAWN_DISTANCE,
		root.Position + right * SPAWN_DISTANCE,
		root.Position - right * SPAWN_DISTANCE,
		root.Position - flat * SPAWN_DISTANCE,
		root.Position + flat * (SPAWN_DISTANCE * 0.5),
		root.Position,
	}
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = exclude
	op.RespectCanCollide = true
	local tow = spec.TrailerLen and (spec.TrailerLen + 2) or 0 -- naczepa też musi się zmieścić
	local box = Vector3.new(spec.CW + spec.WheelW * 2 + 1, 4, spec.CL + 1 + tow)
	for i, pos in candidates do
		local gy = groundAt(pos, exclude)
		if gy then
			local center = Vector3.new(pos.X, gy + spec.WheelR + 0.25, pos.Z)
			local cf = CFrame.lookAt(center, center + flat)
			local blocked = workspace:GetPartBoundsInBox(cf * CFrame.new(0, 2.5, tow / 2), box, op)
			if #blocked == 0 or i == #candidates then
				return cf
			end
		end
	end
	-- fallback: plot Spawn
	local plot = callSvc("PlotService", "GetPlot", player)
	if plot then
		local sp = plot:FindFirstChild("Spawn")
		if sp and sp:IsA("BasePart") then
			local center = sp.Position + Vector3.new(0, sp.Size.Y / 2 + spec.WheelR + 0.25, 0)
			local l = sp.CFrame.LookVector
			local f = Vector3.new(l.X, 0, l.Z)
			if f.Magnitude < 0.1 then
				f = Vector3.new(0, 0, -1)
			end
			f = towardEntrance(plot, center) or f.Unit
			return CFrame.lookAt(center, center + f)
		end
	end
	return nil
end

function VehicleService.SpawnVehicle(player: Player, vehicleId: string): Model?
	if player == (VehicleService :: any) then
		return nil
	end
	local v = Config.Vehicles[vehicleId]
	if not v then
		return nil
	end
	if not callSvc("DataService", "Get", player) then
		notify(player, "Data still loading...", YELLOW)
		return nil
	end
	if not ownsVehicle(player, v) then
		notify(player, ("You don't own %s!"):format(v.Name), RED)
		return nil
	end
	if callSvc("StealService", "GetCarried", player) ~= nil then
		notify(player, "Can't drive while carrying a stolen influencer!", RED)
		return nil
	end
	if player:GetAttribute("InViralRun") then
		notify(player, "No cars on the Viral Run track!", RED)
		return nil
	end
	if player:GetAttribute("VipTrip") then
		notify(player, "No cars on a VIP trip!", RED)
		return nil
	end
	if player:GetAttribute("InCloudClimb") then
		notify(player, "No cars on the Cloud Climb!", RED)
		return nil
	end
	if player:GetAttribute("InColorCrunch") or player:GetAttribute("CarryingDinoEgg") or player:GetAttribute("CarryingBomb") or player:GetAttribute("InBooBash") or player:GetAttribute("InStarHop") or player:GetAttribute("InBossFight") then
		notify(player, "Not now, finish your game first!", RED)
		return nil
	end
	if player:GetAttribute("InHiddenRoom") then
		notify(player, "The car won't fit in here!", RED)
		return nil
	end
	if player:GetAttribute("InRace") then
		notify(player, "🏁 Finish your race first, or tap QUIT!", RED) -- a new car would end the race
		return nil
	end
	-- frozen in a Domain Clash or a rebirth: the seat would drag the anchored player away
	if player.Character and player.Character:GetAttribute("InDomainClash") then
		notify(player, "Not right now!", RED)
		return nil
	end
	local now = os.clock()
	local last = lastSpawn[player]
	if last and now - last < SPAWN_COOLDOWN then
		notify(player, ("Wait %.1fs before spawning again"):format(SPAWN_COOLDOWN - (now - last)), YELLOW)
		return nil
	end
	local hum, root = getHumanoid(player)
	if not hum or not root then
		return nil
	end
	lastSpawn[player] = now
	callSvc("MountService", "Dismount", player)

	-- usuń poprzedni pojazd (zachowując skrzynki w bagażniku na nowy pojazd)
	if hum.SeatPart then
		hum.Sit = false
	end
	local savedCrates: { { Uid: string, CrateId: string } } = {}
	local prevSt = vehicles[player]
	if prevSt and #prevSt.CrateTrunk > 0 then
		for _, entry in prevSt.CrateTrunk do
			table.insert(savedCrates, { Uid = entry.Item.Uid, CrateId = entry.Item.CrateId })
			if entry.Visual and entry.Visual.Parent then
				entry.Visual:Destroy()
			end
		end
		table.clear(prevSt.CrateTrunk)
		prevSt.Model:SetAttribute("CrateTrunkCount", 0)
	end
	destroyVehicle(player, "respawn")

	local spec = SPECS[styleFor(v)]
	local cf = findSpawnCFrame(player, root, spec)
	if not cf then
		if #savedCrates > 0 then
			VehicleService.CrateTrunkEjected:Fire(player, savedCrates, "respawn")
		end
		notify(player, "No space to spawn a vehicle here", RED)
		return nil
	end

	local built, st = pcall(buildVehicle, v, cf, player)
	if not built then
		warn("[VehicleService] build failed:", v.Id, st)
		if #savedCrates > 0 then
			VehicleService.CrateTrunkEjected:Fire(player, savedCrates, "respawn")
		end
		notify(player, "The car broke down, try again!", RED)
		return nil
	end
	local paints = callSvc("DataService", "Get", player).VehiclePaint
	if paints and paints[v.Id] then
		tryPaint(st, paints[v.Id])
	end
	st.Model.Parent = vehiclesFolder
	vehicles[player] = st

	if #savedCrates > 0 then
		local overflow: { { Uid: string, CrateId: string } } = {}
		for _, item in savedCrates do
			if not VehicleService.LoadCrate(player, item) then
				table.insert(overflow, item)
			end
		end
		if #overflow > 0 then
			VehicleService.CrateTrunkEjected:Fire(player, overflow, "respawn")
		end
	end

	-- tylko właściciel może prowadzić; niosący łup nie może siedzieć
	table.insert(
		st.Conns,
		st.Seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local occ = st.Seat.Occupant
			local drivePrompt = st.Seat:FindFirstChild("DrivePrompt") :: ProximityPrompt?
			if drivePrompt then
				drivePrompt.Enabled = occ == nil
			end
			if st.SeatedChar and (not occ or occ.Parent ~= st.SeatedChar) then
				setCharacterMassless(st.SeatedChar, false)
				st.SeatedChar = nil
				local old = st.Model:FindFirstChild("RiderNoCollide")
				if old then
					old:Destroy()
				end
			end
			if not occ then
				-- stop auto re-seating when walking past after exiting
				st.Seat.Disabled = true
				if st.Flight then
					JetFlight.Drop(st.Owner, st.Flight)
				end
				return
			end
			local p = occ.Parent and Players:GetPlayerFromCharacter(occ.Parent)
			if p ~= st.Owner or callSvc("StealService", "GetCarried", p) ~= nil then
				task.defer(function()
					local weld = st.Seat:FindFirstChild("SeatWeld")
					if weld then
						weld:Destroy()
					end
					occ.Sit = false
					occ.Jump = true
				end)
			elseif occ.Parent and occ.Parent:IsA("Model") then
				st.SeatedChar = occ.Parent
				setCharacterMassless(occ.Parent, true)
				if st.TwoWheel and st.DriverOwned == nil then
					-- hulajnoga: wygaś szarpnięcie z wejścia (fizykę jeszcze liczy serwer)
					st.Chassis.AssemblyAngularVelocity = Vector3.zero
				end
				if st.TwoWheel then
					-- jeździec blisko kół: jego części nie mogą ocierać o koła (hamowało je i ściągało)
					local folder = Instance.new("Folder")
					folder.Name = "RiderNoCollide"
					for _, w in st.Model:GetChildren() do
						if w:IsA("BasePart") and w.Name:sub(1, 5) == "Wheel" then
							for _, cp in occ.Parent:GetDescendants() do
								if cp:IsA("BasePart") then
									local nc = Instance.new("NoCollisionConstraint")
									nc.Part0 = w
									nc.Part1 = cp
									nc.Parent = folder
								end
							end
						end
					end
					folder.Parent = st.Model
				end
			end
		end)
	)

	do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DrivePrompt"
		prompt.ActionText = "Drive"
		prompt.ObjectText = v.Name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = st.Seat
		table.insert(
			st.Conns,
			prompt.Triggered:Connect(function(who: Player)
				if who ~= st.Owner or st.Seat.Occupant then
					return
				end
				local h = getHumanoid(who)
				if h and h.Health > 0 and not h.Parent:GetAttribute("InDomainClash") then
					st.Seat.Disabled = false
					st.Seat:Sit(h)
				end
			end)
		)
	end

	if #st.CargoSlots > 0 then
		local anchor = st.CargoSlots[1].Part
		local att = Instance.new("Attachment")
		att.Name = "CargoPromptAtt"
		local sum = Vector3.zero
		for _, s in st.CargoSlots do
			sum += s.CF.Position
		end
		att.Position = sum / #st.CargoSlots + Vector3.new(0, 1.5, 0)
		att.Parent = anchor
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LoadCargoPrompt"
		prompt.ActionText = "Load loot"
		prompt.ObjectText = ("%s (%d slots)"):format(v.Name, #st.CargoSlots)
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = CARGO_PROMPT_DIST
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = att
		st.LoadPrompt = prompt
		table.insert(
			st.Conns,
			prompt.Triggered:Connect(function(who: Player)
				if who ~= st.Owner or vehicles[who] ~= st then
					return
				end
				VehicleService.CargoLoadRequested:Fire(who)
			end)
		)
	end

	setOwnership(st, player)
	-- Sit dopiero gdy auto dotrze do klienta: przy Sit w tej samej klatce klient dostaje
	-- Seated z seatPart = nil i sterownik pojazdu się nie podpina (W nic nie robi).
	task.delay(SEAT_DELAY, function()
		if vehicles[player] ~= st then
			return
		end
		local h = getHumanoid(player)
		if h and st.Seat.Parent and not h.Parent:GetAttribute("InDomainClash") then
			st.Seat.Disabled = false
			st.Seat:Sit(h)
		end
		-- dead, frozen or not seated for any other reason: the parked car can still be entered
		local prompt = st.Seat:FindFirstChild("DrivePrompt")
		if prompt then
			prompt.Enabled = st.Seat.Occupant == nil
		end
	end)
	notify(player, ("%s spawned!"):format(v.Name), GREEN)
	return st.Model
end

function VehicleService.BuyVehicle(player: Player, vehicleId: string): boolean
	if player == (VehicleService :: any) then
		return false
	end
	local v = Config.Vehicles[vehicleId]
	if not v then
		return false
	end
	local data = callSvc("DataService", "Get", player)
	if not data then
		return false
	end
	if ownsVehicle(player, v) then
		notify(player, ("You already own %s"):format(v.Name), YELLOW)
		return false
	end
	if v.GamePass then
		notify(player, ("%s is a Game Pass vehicle - check the Store!"):format(v.Name), YELLOW)
		return false
	end
	if v.RequiresGarage and callSvc("PlotService", "HasBuildingKind", player, "Garage") ~= true then
		notify(player, "Build a Garage on your plot first!", RED)
		return false
	end
	local price = v.Price or 0
	if price > 0 and callSvc("DataService", "SpendCash", player, price) ~= true then
		notify(player, "Not enough cash!", RED)
		return false
	end
	data = callSvc("DataService", "Get", player)
	if data then
		if type(data.Vehicles) ~= "table" then
			data.Vehicles = {}
		end
		data.Vehicles[v.Id] = true
	end
	callSvc("DataService", "Push", player)
	notify(player, ("Bought %s! Spawn it from the Garage menu."):format(v.Name), GREEN)
	return true
end

-- paint = { slot = colorId } z Shared/VehiclePaint; brak slotu = fabryczny wygląd. Kolory są darmowe, neon kupuje się raz na auto.
function VehicleService.PaintVehicle(player: Player, vehicleId: string, paint: any): boolean
	if player == (VehicleService :: any) then
		return false
	end
	local v = Config.Vehicles[vehicleId]
	local data = callSvc("DataService", "Get", player)
	if not v or not data then
		return false
	end
	if not ownsVehicle(player, v) then
		notify(player, ("You don't own %s!"):format(v.Name), RED)
		return false
	end
	if type(data.VehiclePaint) ~= "table" then
		data.VehiclePaint = {}
	end
	local new = VehiclePaint.Clean(paint)
	local old = data.VehiclePaint[v.Id]
	new.GlowOwned = old and old.GlowOwned or nil
	if new.Glow and not new.GlowOwned then
		if callSvc("DataService", "SpendCash", player, VehiclePaint.GlowPrice(v)) ~= true then
			notify(player, "Not enough cash for the neon!", RED)
			return false
		end
		new.GlowOwned = true
	end
	data.VehiclePaint[v.Id] = if next(new) then new else nil
	local st = vehicles[player]
	if st and st.Def.Id == v.Id then
		tryPaint(st, new)
	end
	callSvc("DataService", "Push", player)
	notify(player, ("%s painted!"):format(v.Name), GREEN)
	return true
end

function VehicleService.GetVehicle(player: Player, maybePlayer: Player?): Model?
	if player == (VehicleService :: any) then
		player = maybePlayer :: Player
	end
	local st = vehicles[player]
	return st and st.Model or nil
end

function VehicleService.DespawnVehicle(player: Player, maybePlayer: Player?)
	if player == (VehicleService :: any) then
		player = maybePlayer :: Player
	end
	destroyVehicle(player, "despawn")
end

----------------------------------------------------------------------
-- Paka (cargo) – API dla StealService
----------------------------------------------------------------------
local function argPlayer(a: any, b: any): Player
	if a == VehicleService then
		return b
	end
	return a
end

local function buildCargoVisual(st: VState, item: any, slot: CargoSlot): Model?
	local rec = type(item) == "table" and item.Record
	if type(rec) ~= "table" then
		return nil
	end
	local model = callSvc("InfluencerService", "BuildInfluencerModel", rec.Id, rec.Mutation)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	model.Name = "CargoInfluencer"
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Humanoid") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	local _, size = model:GetBoundingBox()
	if size.Y > 0.1 then
		pcall(function()
			model:ScaleTo(model:GetScale() * math.min(1, CARGO_MODEL_HEIGHT / size.Y))
		end)
	end
	local _, size2 = model:GetBoundingBox()
	local base = slot.Part.CFrame * slot.CF -- przodem do kierunku jazdy
	model:PivotTo(CFrame.new(base.Position + base.UpVector * (size2.Y / 2 + 0.05)) * base.Rotation)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = slot.Part
			w.Part1 = d
			w.Parent = d
		end
	end
	model.Parent = st.Model
	return model
end

local function refreshCargoVisuals(st: VState)
	for _, m in st.CargoVisuals do
		if m then
			m:Destroy()
		end
	end
	st.CargoVisuals = {}
	for i, item in st.Cargo do
		local slot = st.CargoSlots[i]
		if slot then
			local ok, m = pcall(buildCargoVisual, st, item, slot)
			if not ok then
				warn("[VehicleService] cargo visual failed: " .. tostring(m))
			end
			st.CargoVisuals[i] = ok and m or nil
		end
	end
	st.Model:SetAttribute("CargoCount", #st.Cargo)
end

function VehicleService.GetCargoCapacity(a: any, b: any): number
	local st = vehicles[argPlayer(a, b)]
	return st and #st.CargoSlots or 0
end

function VehicleService.GetCargo(a: any, b: any): { any }
	local st = vehicles[argPlayer(a, b)]
	return st and table.clone(st.Cargo) or {}
end

-- Wkłada item na pakę. false = brak auta / brak miejsca (wtedy item zostaje u wołającego).
function VehicleService.LoadCargo(a: any, b: any, c: any): boolean
	local player, item
	if a == VehicleService then
		player, item = b, c
	else
		player, item = a, b
	end
	local st = vehicles[player]
	if not st or type(item) ~= "table" or #st.Cargo >= #st.CargoSlots then
		return false
	end
	table.insert(st.Cargo, item)
	local slot = st.CargoSlots[#st.Cargo]
	local ok, m = pcall(buildCargoVisual, st, item, slot)
	if not ok then
		warn("[VehicleService] cargo visual failed: " .. tostring(m))
	end
	st.CargoVisuals[#st.Cargo] = ok and m or nil
	st.Model:SetAttribute("CargoCount", #st.Cargo)
	return true
end

-- Zdejmuje wszystko z paki i zwraca (np. dostawa do bazy). Nie odpala CargoEjected.
function VehicleService.UnloadCargo(a: any, b: any): { any }
	local st = vehicles[argPlayer(a, b)]
	if not st then
		return {}
	end
	local items = st.Cargo
	st.Cargo = {}
	refreshCargoVisuals(st)
	return items
end

-- Zdejmuje jeden item po Record.Uid (np. okradziony wychodzi z gry). Zwraca item albo nil.
function VehicleService.RemoveCargo(a: any, b: any, c: any): any
	local player, uid
	if a == VehicleService then
		player, uid = b, c
	else
		player, uid = a, b
	end
	local st = vehicles[player]
	if not st then
		return nil
	end
	for i, item in st.Cargo do
		if type(item) == "table" and type(item.Record) == "table" and item.Record.Uid == uid then
			table.remove(st.Cargo, i)
			refreshCargoVisuals(st)
			return item
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Bagażnik na skrzynki (CrateTrunk)
----------------------------------------------------------------------
local function twoArgs(a: any, b: any, c: any): (any, any)
	if a == VehicleService then
		return b, c
	end
	return a, b
end

local function buildCrateTrunkVisual(st: VState, crateId: string, mount: CargoSlot): Model
	local visual: Model? = nil
	if CrateModels and type(CrateModels.Build) == "function" then
		local okBuild, built = pcall(CrateModels.Build, crateId, 1.9)
		if okBuild and typeof(built) == "Instance" and built:IsA("Model") then
			visual = built
		elseif not okBuild then
			warn("[VehicleService] CrateModels.Build failed: " .. tostring(built))
		end
	end
	if not visual then
		local crateDef = Config.Crates[crateId]
		local color = if crateDef and crateDef.Color then crateDef.Color else Color3.fromRGB(200, 160, 80)
		local fallback = Instance.new("Model")
		local box = Instance.new("Part")
		box.Name = "Box"
		box.Size = Vector3.new(1.8, 1.4, 1.8)
		box.Color = color
		box.Material = Enum.Material.SmoothPlastic
		box.TopSurface = Enum.SurfaceType.Smooth
		box.BottomSurface = Enum.SurfaceType.Smooth
		box.CFrame = CFrame.new(0, 0.7, 0)
		box.Parent = fallback
		local root = Instance.new("Part")
		root.Name = "Root"
		root.Size = Vector3.new(0.2, 0.2, 0.2)
		root.Transparency = 1
		root.CFrame = CFrame.new()
		root.Parent = fallback
		fallback.PrimaryPart = root
		visual = fallback
	end
	local model = visual :: Model
	model.Name = "TrunkCrate_" .. tostring(crateId)
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	model:PivotTo(mount.Part.CFrame * mount.CF)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = mount.Part
			w.Part1 = d
			w.Parent = d
		end
	end
	model.Parent = st.Model
	return model
end

function VehicleService.GetCrateCapacity(a: any, b: any): number
	local player = argPlayer(a, b)
	local st = vehicles[player]
	if not st or not st.Model.Parent then
		return 0
	end
	return st.CrateTrunkMax
end

function VehicleService.GetCrateTrunk(a: any, b: any): { { Uid: string, CrateId: string } }
	local player = argPlayer(a, b)
	local st = vehicles[player]
	if not st or not st.Model.Parent then
		return {}
	end
	local out = table.create(#st.CrateTrunk)
	for _, entry in st.CrateTrunk do
		table.insert(out, { Uid = entry.Item.Uid, CrateId = entry.Item.CrateId })
	end
	return out
end

function VehicleService.LoadCrate(a: any, b: any, c: any): boolean
	local player, item = twoArgs(a, b, c)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false
	end
	if type(item) ~= "table" or type(item.Uid) ~= "string" or item.Uid == "" or type(item.CrateId) ~= "string" or item.CrateId == "" then
		return false
	end
	local st = vehicles[player]
	if not st or not st.Model.Parent or not st.Chassis.Parent then
		return false
	end
	if #st.CrateTrunk >= st.CrateTrunkMax then
		return false
	end
	local mount = st.CrateMounts[#st.CrateTrunk + 1]
	if not mount or not mount.Part or not mount.Part.Parent then
		return false
	end
	local stored = { Uid = item.Uid, CrateId = item.CrateId }
	local okVis, vis = pcall(buildCrateTrunkVisual, st, stored.CrateId, mount)
	if not okVis then
		warn("[VehicleService] crate trunk visual failed: " .. tostring(vis))
	end
	table.insert(st.CrateTrunk, { Item = stored, Visual = if okVis then vis else nil })
	st.Model:SetAttribute("CrateTrunkCount", #st.CrateTrunk)
	return true
end

function VehicleService.UnloadAllCrates(a: any, b: any): { { Uid: string, CrateId: string } }
	local player = argPlayer(a, b)
	local st = vehicles[player]
	if not st then
		return {}
	end
	local out = table.create(#st.CrateTrunk)
	for _, entry in st.CrateTrunk do
		table.insert(out, { Uid = entry.Item.Uid, CrateId = entry.Item.CrateId })
		if entry.Visual and entry.Visual.Parent then
			entry.Visual:Destroy()
		end
	end
	st.CrateTrunk = {}
	if st.Model.Parent then
		st.Model:SetAttribute("CrateTrunkCount", 0)
	end
	return out
end

----------------------------------------------------------------------
-- Init / Start
----------------------------------------------------------------------
function VehicleService:Init()
	vehiclesFolder = workspace:FindFirstChild("Vehicles") :: Folder
	if not vehiclesFolder then
		vehiclesFolder = Instance.new("Folder")
		vehiclesFolder.Name = "Vehicles"
		vehiclesFolder.Parent = workspace
	end
	notifyEvent = Remotes.Event("Notify")

	Remotes.Event("SpawnVehicle").OnServerEvent:Connect(function(player, vehicleId)
		if type(vehicleId) ~= "string" or #vehicleId > 64 then
			return
		end
		VehicleService.SpawnVehicle(player, vehicleId)
	end)
	Remotes.Event("BuyVehicle").OnServerEvent:Connect(function(player, vehicleId)
		if type(vehicleId) ~= "string" or #vehicleId > 64 then
			return
		end
		VehicleService.BuyVehicle(player, vehicleId)
	end)
	Remotes.Event("PaintVehicle").OnServerEvent:Connect(function(player, vehicleId, paint)
		if type(vehicleId) ~= "string" or #vehicleId > 64 or type(paint) ~= "table" then
			return
		end
		local now = os.clock()
		if now - (lastPaint[player] or 0) < PAINT_COOLDOWN then
			return
		end
		lastPaint[player] = now
		VehicleService.PaintVehicle(player, vehicleId, paint)
	end)
	Remotes.Event("VehicleAction").OnServerEvent:Connect(function(player, action, active)
		if type(action) ~= "string" or type(active) ~= "boolean" or #action > 32 then
			return
		end
		local st = vehicles[player]
		if not st or not st.Model.Parent or not st.Chassis.Parent or not st.Seat.Parent then
			return
		end
		if st.Model:GetAttribute("OwnerUserId") ~= player.UserId then
			return
		end
		local hum = getHumanoid(player)
		if not hum or hum.SeatPart ~= st.Seat or occupantPlayer(st) ~= player then
			return
		end
		if action == "Ability" then
			if active then
				useAbility(st, player)
			end
		elseif action == "Nitro" then
			if active then
				useFuel(st, player)
			end
		elseif action == "Handbrake" then
			if st.TwoWheel then
				return
			end
			st.HandbrakeHeld = active
			if not active and st.Drifting then
				setDriftState(st, false)
			end
		end
	end)

	local function hookCharacter(player: Player, char: Model)
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if hum then
			hum.Died:Connect(function()
				destroyVehicle(player, "driver_died")
			end)
		end
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			hookCharacter(player, char)
		end)
		player.CharacterRemoving:Connect(function()
			destroyVehicle(player, "driver_died")
		end)
		if player.Character then
			task.spawn(hookCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		destroyVehicle(player, "leave")
		lastSpawn[player] = nil
		lastPaint[player] = nil
		abilityReady[player] = nil
		fuelReady[player] = nil
		JetFlight.Forget(player)
	end)
end

function VehicleService:Start()
	RunService.Heartbeat:Connect(function(dt)
		for _, st in vehicles do
			local ok, err = pcall(stepVehicle, st, dt)
			if not ok then
				warn("[VehicleService] step error: " .. tostring(err))
			end
		end
		JetFlight.Falling(os.clock(), notifyYellow)
	end)
end

return VehicleService
