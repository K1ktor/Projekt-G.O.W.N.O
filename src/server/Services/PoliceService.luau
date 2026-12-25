-- PoliceService: silly police chases for reckless drivers (numbers, lines and the patrol car: Shared/PolicePlan).
--   * Wanted meter: honking at Officer Snooze (AudioService), flattened props (MapService) and speeding on the hub crossing
--     fill it, driving nicely empties it. Full = a chase.
--   * The patrol car is one moving point here. It follows the exact way the player drove, so it needs no pathfinding and
--     no physics; every client draws it (UI/Police). It touches nobody.
--   * Survive the chase = income for half of its time and a bit of Fame, the next chase has one star more.
--     Caught = a joke ticket with a tiny fine. Nothing else can be lost.
--   * Loot, races, mini-games, the boss, the tutorial, scenes, bases or leaving the car end it for free (refusal).
-- Player attributes: PoliceHeat (1..99, nil = clean), PoliceDeed ("Horn" | "Prop" | "Speed", the last one).
-- ReplicatedStorage.PoliceState / <UserId> (Configuration): At (Vector3 on the road), Level, StartAt, EndsAt,
--   OopsAt (server time of the last spin), Phase ("Chase" | "Caught" | "Escaped" | "Off"). Removed ShowEnd s after the end.
-- Remote PoliceResult({ Kind, Level, Seconds?, Cash, Fame? }) to the driver.
-- Saved: data.Stats.PoliceEscapes, data.Stats.PoliceTickets.
-- API: Note(player, deed), IsChased(player), ForceStart(player) -> (boolean, string?) (dev console)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local Plan = require(ReplicatedStorage.Shared.PolicePlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local PoliceService = {}

local TICK = 0.1
local BLUE = Color3.fromRGB(110, 170, 255)
local OUT_OF_CAR = 1.5 -- s, a bump may throw the driver out for a moment
local TRAIL_STEP = 2 -- studs between two points of the trail
local TRAIL_KEEP = 90 -- studs kept while only wanted
local JUMP = 60 -- further than this in one step = teleported
local BUSY = { "Knocked", "Pinned", "Ascending", "StatusBusy" }

local g = IslandGame.new("PoliceService", "👮", BLUE)
local rng = Random.new()

type Point = { P: Vector3, D: number } -- D = studs from the start of the trail
type Chase = {
	Model: Model,
	Folder: Configuration,
	Level: number,
	StartAt: number,
	EndsAt: number,
	S: number, -- where the patrol car is on the trail
	MaxSpeed: number,
	Near: number, -- s within CatchGap
	OopsAt: number,
	OffSince: number?,
}
type Suspect = { Heat: number, DeedAt: number, Trail: { Point }, Chase: Chase? }

local suspects: { [Player]: Suspect } = {}
local restUntil: { [number]: number } = {} -- by UserId, like the streak: rejoining changes nothing
local streak: { [number]: number } = {}
local running = 0
local state: Configuration

----------------------------------------------------------------------
-- Who may be chased
----------------------------------------------------------------------
-- the car this player is driving right now
local function carOf(player: Player): (Model?, BasePart?)
	local _, hum = g.parts(player)
	local seat = hum and hum.SeatPart
	local model = seat and g.call("VehicleService", "GetVehicle", player)
	if not seat or not model or not seat:IsDescendantOf(model) then
		return nil, nil
	end
	local chassis = model:FindFirstChild("Chassis")
	return model, if chassis and chassis:IsA("BasePart") then chassis else nil
end

-- why the police leaves this driver alone (nil = fair game)
local function refusal(player: Player, model: Model, at: Vector3): string?
	local char = player.Character
	if not char or SpecialArea(char) then
		return "busy"
	end
	if g.handsFull(player) or (tonumber(model:GetAttribute("CargoCount")) or 0) > 0 or (tonumber(model:GetAttribute("CrateTrunkCount")) or 0) > 0 then
		return "carrying loot"
	end
	for _, name in BUSY do
		if char:GetAttribute(name) then
			return "busy"
		end
	end
	for _, name in Mounts.Busy do
		if player:GetAttribute(name) then
			return "busy"
		end
	end
	if workspace:GetAttribute("BossActive") then
		return "boss fight"
	end
	if g.call("RewardService", "GetTutorialStep", player) or g.call("PrankService", "InScene", player) then
		return "tutorial or a scene"
	end
	if g.call("PlotService", "GetPlotAt", at) then
		return "in a base"
	end
	return nil
end

----------------------------------------------------------------------
-- Trail
----------------------------------------------------------------------
local function roadPoint(model: Model, chassis: BasePart): Vector3
	return chassis.Position - Vector3.new(0, tonumber(model:GetAttribute("WheelR")) or 1.4, 0)
end

-- returns false after a teleport
local function record(s: Suspect, at: Vector3): boolean
	local last = s.Trail[#s.Trail]
	if not last then
		s.Trail[1] = { P = at, D = 0 }
		return true
	end
	local step = (at - last.P).Magnitude
	if step > JUMP then
		s.Trail = { { P = at, D = 0 } }
		return false
	end
	if step >= TRAIL_STEP then
		table.insert(s.Trail, { P = at, D = last.D + step })
	end
	-- what lies behind the patrol car is history
	local keep = if s.Chase then s.Chase.S else last.D - TRAIL_KEEP
	while #s.Trail > 2 and s.Trail[2].D <= keep do
		table.remove(s.Trail, 1)
	end
	return true
end

local function pointAt(trail: { Point }, d: number): Vector3
	for i = 2, #trail do
		local a, b = trail[i - 1], trail[i]
		if b.D >= d then
			return a.P:Lerp(b.P, math.clamp((d - a.D) / (b.D - a.D), 0, 1))
		end
	end
	return trail[#trail].P
end

----------------------------------------------------------------------
-- Wanted meter
----------------------------------------------------------------------
local function showHeat(player: Player, s: Suspect?, deed: string?)
	local heat = if s and not s.Chase and s.Heat > 0 then math.clamp(math.floor(s.Heat), 1, 99) else nil
	if player:GetAttribute("PoliceHeat") ~= heat then
		player:SetAttribute("PoliceHeat", heat)
	end
	if deed then
		player:SetAttribute("PoliceDeed", deed)
	end
end

local function clear(player: Player)
	suspects[player] = nil
	showHeat(player, nil)
end

local function addHeat(player: Player, amount: number, deed: string)
	local s = suspects[player]
	if s and s.Chase or g.now() < (restUntil[player.UserId] or 0) then
		return
	end
	if not s then
		s = { Heat = 0, DeedAt = 0, Trail = {} }
		suspects[player] = s
	end
	local suspect = s :: Suspect
	suspect.Heat = math.min(100, suspect.Heat + amount)
	suspect.DeedAt = g.now()
	showHeat(player, suspect, deed)
end

function PoliceService.Note(a: any, b: any, c: any)
	local player, deed = a, b
	if a == PoliceService then
		player, deed = b, c
	end
	local amount = Plan.Heat[deed]
	if not Plan.Enabled or not amount or deed == "Speed" then
		return
	end
	local model, chassis = carOf(player)
	if not model or not chassis or refusal(player, model, chassis.Position) then
		return
	end
	if deed == "Horn" then
		local at = Vector2.new(chassis.Position.X, chassis.Position.Z)
		if (at - Plan.Snooze).Magnitude > Plan.HearRadius or math.abs(chassis.Position.Y) > 40 then
			return
		end
	end
	addHeat(player, amount, deed)
end

local function speeding(chassis: BasePart): boolean
	local zone, at, v = Plan.SpeedZone, chassis.Position, chassis.AssemblyLinearVelocity
	return math.abs(at.Y) < 40
		and Vector2.new(at.X - zone.X, at.Z - zone.Z).Magnitude < zone.Radius
		and Vector2.new(v.X, v.Z).Magnitude > zone.Speed
end

----------------------------------------------------------------------
-- Chase
----------------------------------------------------------------------
local function begin(player: Player, s: Suspect, model: Model, chassis: BasePart)
	local now = g.now()
	local at = roadPoint(model, chassis)
	local last = s.Trail[#s.Trail]
	if not last or (at - last.P).Magnitude > 0.1 then
		table.insert(s.Trail, { P = at, D = if last then last.D + (at - last.P).Magnitude else 0 })
	end
	local total = s.Trail[#s.Trail].D
	-- parked and honking: he comes from his chair, or from behind the car
	if total - s.Trail[1].D < Plan.StartGap * 0.75 then
		local chair = Vector3.new(Plan.Snooze.X, at.Y, Plan.Snooze.Y)
		local far = (chair - at).Magnitude
		local back = -chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
		local from = if far > 20 and far < 90 then chair else at + (if back.Magnitude > 0.1 then back.Unit else Vector3.zAxis) * Plan.StartGap
		s.Trail = { { P = from, D = 0 }, { P = at, D = (from - at).Magnitude } }
		total = s.Trail[2].D
	end
	local level = math.min(#Plan.Levels, 1 + (streak[player.UserId] or 0))
	local def = Config.Vehicles[model:GetAttribute("VehicleId")]
	local folder = Instance.new("Configuration")
	folder.Name = tostring(player.UserId)
	s.Chase = {
		Model = model, Folder = folder, Level = level, StartAt = now, EndsAt = now + Plan.Levels[level].Seconds,
		S = math.max(s.Trail[1].D, total - Plan.StartGap), MaxSpeed = if def then def.MaxSpeed else 60,
		Near = 0, OopsAt = now + rng:NextNumber(Plan.Oops.Min, Plan.Oops.Max),
	}
	folder:SetAttribute("At", pointAt(s.Trail, (s.Chase :: Chase).S))
	folder:SetAttribute("Level", level)
	folder:SetAttribute("StartAt", now)
	folder:SetAttribute("EndsAt", now + Plan.Levels[level].Seconds)
	folder:SetAttribute("Phase", "Chase")
	folder.Parent = state
	running += 1
	showHeat(player, nil)
end

local function count(player: Player, stat: string)
	local data = g.call("DataService", "Get", player)
	if type(data) == "table" and type(data.Stats) == "table" then
		data.Stats[stat] = (tonumber(data.Stats[stat]) or 0) + 1
	end
end

local function finish(player: Player, s: Suspect, kind: string)
	local chase = s.Chase :: Chase
	local now = g.now()
	local seconds = math.min(now, chase.EndsAt) - chase.StartAt
	s.Chase = nil
	running -= 1
	clear(player)
	restUntil[player.UserId] = now + Plan.Rest
	chase.Folder:SetAttribute("Phase", kind)
	task.delay(Plan.ShowEnd, function()
		chase.Folder:Destroy()
	end)
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local result: any = { Kind = kind, Level = chase.Level, Seconds = seconds, Cash = 0 }
	if kind == "Escaped" then
		result.Cash = Plan.PrizeFor(chase.Level, seconds, income)
		result.Fame = Plan.Levels[chase.Level].Fame
		streak[player.UserId] = (streak[player.UserId] or 0) + 1
		count(player, "PoliceEscapes")
		g.call("DataService", "AddCash", player, result.Cash)
		g.call("LevelService", "AddXP", player, result.Fame, "police")
		if chase.Level == #Plan.Levels then
			g.call("NewsService", "Report", "police", player, { n = math.floor(seconds) })
		end
	elseif kind == "Caught" then
		local data = g.call("DataService", "Get", player)
		local fine = Plan.FineFor(tonumber(data and data.Cash) or 0, income)
		result.Cash = if fine > 0 and g.call("DataService", "SpendCash", player, fine) == true then fine else 0
		streak[player.UserId] = nil
		count(player, "PoliceTickets")
	end
	Remotes.Event("PoliceResult"):FireClient(player, result)
end

local function stepChase(player: Player, s: Suspect, chase: Chase, now: number)
	local model, chassis = carOf(player)
	if model ~= chase.Model or not chassis then
		chase.OffSince = chase.OffSince or now
		if now - (chase.OffSince :: number) > OUT_OF_CAR or not chase.Model.Parent then
			finish(player, s, "Off")
		end
		return
	end
	chase.OffSince = nil
	local at = roadPoint(chase.Model, chassis)
	if refusal(player, chase.Model, chassis.Position) or not record(s, at) then
		finish(player, s, "Off")
		return
	end
	local last = s.Trail[#s.Trail]
	local gap = last.D + (at - last.P).Magnitude - chase.S
	local speed = Plan.CopSpeed(chase.Level, chase.MaxSpeed, gap)
	if now >= chase.OopsAt then
		if now >= chase.OopsAt + Plan.Oops.Seconds then
			chase.OopsAt = now + rng:NextNumber(Plan.Oops.Min, Plan.Oops.Max)
		else
			chase.Folder:SetAttribute("OopsAt", chase.OopsAt)
			speed *= Plan.Oops.Speed
		end
	end
	-- never into the player's bumper
	chase.S = math.clamp(chase.S + speed * TICK, chase.S, math.max(chase.S, last.D - 9))
	chase.Folder:SetAttribute("At", pointAt(s.Trail, chase.S))
	gap = last.D + (at - last.P).Magnitude - chase.S

	local t = now - chase.StartAt
	chase.Near = if gap < Plan.CatchGap and t > Plan.Grace then chase.Near + TICK else math.max(0, chase.Near - TICK)
	if chase.Near >= Plan.CatchSeconds then
		finish(player, s, "Caught")
	elseif now >= chase.EndsAt or (gap > Plan.LoseGap and t > Plan.LoseAfter) then
		finish(player, s, "Escaped")
	end
end

local function step()
	local now = g.now()
	for _, player in Players:GetPlayers() do
		local s = suspects[player]
		if s and s.Chase then
			stepChase(player, s, s.Chase, now)
			continue
		end
		local model, chassis = carOf(player)
		if not model or not chassis then
			if s then
				clear(player)
			end
			continue
		end
		local fast = speeding(chassis)
		if not s and not fast then
			continue -- most drivers, most of the time
		end
		if refusal(player, model, chassis.Position) then
			clear(player)
			continue
		end
		if fast then
			addHeat(player, Plan.Heat.Speed * TICK, "Speed")
			s = suspects[player]
		end
		if not s then
			continue
		end
		record(s, roadPoint(model, chassis))
		if s.Heat >= 100 and running < Plan.MaxChases then
			begin(player, s, model, chassis)
		elseif now - s.DeedAt > Plan.CoolAfter then
			s.Heat -= Plan.CoolPerSecond * TICK
			if s.Heat <= 0 then
				clear(player)
			else
				showHeat(player, s)
			end
		end
	end
end
PoliceService._step = step -- for tests/police_test

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function PoliceService.IsChased(a: any, b: any): boolean
	local s = suspects[if a == PoliceService then b else a]
	return s ~= nil and s.Chase ~= nil
end

-- the siren at once: gives a car to somebody on foot and moves them out of a base
function PoliceService.ForceStart(a: any, b: any): (boolean, string?)
	local player = if a == PoliceService then b else a
	local char, _, root = g.parts(player)
	if not char or not root then
		return false, "you need to be alive"
	end
	local spot = Vector3.new(-390, 4, 90) -- a straight road on the hub
	local model, chassis = carOf(player)
	if not model then
		local data = g.call("DataService", "Get", player)
		local best = Config.Vehicles.scooter
		for _, v in Config.VehicleList do
			if data and data.Vehicles and data.Vehicles[v.Id] and v.MaxSpeed > best.MaxSpeed then
				best = v
			end
		end
		char:PivotTo(CFrame.lookAt(spot, spot + Vector3.zAxis))
		root.AssemblyLinearVelocity = Vector3.zero
		if not g.call("VehicleService", "SpawnVehicle", player, best.Id) then
			return false, "no car (wait 5 s after the last one)"
		end
		local untilAt = g.now() + 4
		while not model and g.now() < untilAt do
			task.wait(0.1)
			model, chassis = carOf(player)
		end
	elseif g.call("PlotService", "GetPlotAt", (chassis :: BasePart).Position) then
		model:PivotTo(CFrame.new(spot) * model:GetPivot().Rotation)
	end
	if not model or not chassis then
		return false, "nobody sat in the car"
	end
	local why = refusal(player, model, chassis.Position)
	if why then
		return false, why
	end
	local old = suspects[player]
	if old and old.Chase then
		old.Chase.Folder:Destroy()
		running -= 1
	end
	restUntil[player.UserId] = nil
	local s: Suspect = { Heat = 100, DeedAt = g.now(), Trail = {} }
	suspects[player] = s
	begin(player, s, model, chassis)
	return true, nil
end

function PoliceService:Init()
	state = Instance.new("Configuration")
	state.Name = "PoliceState"
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player: Player)
		local s = suspects[player]
		if s and s.Chase then
			s.Chase.Folder:Destroy()
			running -= 1
		end
		suspects[player] = nil
	end)
end

function PoliceService:Start()
	if not Plan.Enabled then
		return
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[PoliceService] step: " .. tostring(err))
		end
	end
end

return PoliceService
