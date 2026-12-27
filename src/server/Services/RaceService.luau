-- RaceService: car races against the clock on the normal roads and bridges, alone or with whoever parks in the box.
-- Tracks, classes and medal times: Shared/RacePlan, numbers: Config.Races, start gates: IslandDecor/RaceStart.
--
-- Flow: stop your car in the box -> lobby (Config.Races.LobbySeconds) -> everybody is put on the start line, the car is
-- held until GO (attribute HoldUntil, read by VehicleDrive) -> checkpoints in order -> finish.
-- * The server measures everything from the car's position. A personal clock starts when the server sees the car cross
--   the line (at the latest LateStart s after GO), so lag cancels out and waiting or reversing gains nothing.
-- * A car that gets from one checkpoint to the next faster than it can drive is out.
-- * Nobody can hit a racer; they can't hit anybody either (no ramming, no abilities but bought nitro, no collisions with other cars).
-- * Crates and stolen influencers stay in the car. A race is no use as an escape: with loot (RaceLoot) weapons and car
--   abilities work on the driver as always and, after the first checkpoint, other people's cars can block the way.
--   Crates on the road stay where they are.
--
-- State for clients: ReplicatedStorage.RaceState / <trackId> (Configuration): StartPos, G1..Gn (Vector3), LobbyEndsAt.
-- Player attributes: RaceLobby (trackId), InRace (trackId), RaceStartAt (GO), RaceT0 (own clock), RaceGate (next one),
--   RacePlace ("2/3", only with company), RaceLoot (true = has loot, can be hit), RaceRest_<trackId> (no prize before that time). All times are server time.
-- Remotes: RaceQuit (client), RaceResult({ Track, Class, Time, Old?, Medal?, Cash, Fame, Place, Of, Win, Record }).
-- Saved: data.Races = { Best = { [trackId] = { [classId] = milliseconds } }, Runs, Golds }.
-- API: IsRacing(player) -> boolean, ForceStart(player) -> (boolean, string?) (dev console: no waiting, no countdown)
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.RacePlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local VehicleDrive = require(ReplicatedStorage.Shared.VehicleDrive)
local RaceStart = require(script.Parent.Parent.IslandDecor.RaceStart)

local RaceService = {}

local C = Config.Races
local GROUP = "RaceCars"
local GROUP_LOOT = "RaceLootCars" -- racers with loot: like RaceCars, but normal cars can stop them
local GROUP_CARS = "MapVehicles" -- set by MapService on every car and on seated people
local LOBBY_TICK = 0.1
local PARKED = 5 -- studs/s
local LEVEL = 30 -- studs above / below the track
local MAX_SPEED_SLACK = 1.2
local GOLD = Color3.fromRGB(255, 215, 80)
local RED = Color3.fromRGB(255, 90, 90)

local g = IslandGame.new("RaceService", "🏁", GOLD)

type Racer = {
	Player: Player,
	Model: Model,
	Chassis: BasePart,
	Class: any,
	MaxSpeed: number,
	Gate: number, -- next checkpoint
	At: Vector2,
	T: number, -- time of At
	T0: number?,
	GateAt: number, -- when the last checkpoint (or GO) was passed
	GateFrom: Vector2,
	OffSince: number?,
	Group: string, -- collision group now
}
type Heat = { Track: Plan.Track, StartAt: number, Racers: { [Player]: Racer }, Classes: { [string]: number }, Done: { [string]: number } }
type Lobby = { EndsAt: number, Latest: number, Players: { Player } }
type Record = { UserId: number, Name: string, Ms: number }

local state: Configuration
local info: { [string]: { Y: number, Folder: Configuration, SetBoard: (any) -> (), Lobby: Lobby? } } = {}
local heats: { Heat } = {}
local racing: { [Player]: Heat } = {}
local restUntil: { [number]: { [string]: number } } = {} -- by UserId, so rejoining changes nothing
local records: { [string]: { [string]: { Record } } } = {} -- [trackId][classId] = sorted

----------------------------------------------------------------------
-- Cars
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

local function loaded(player: Player, model: Model): boolean
	return g.handsFull(player)
		or (tonumber(model:GetAttribute("CargoCount")) or 0) > 0
		or (tonumber(model:GetAttribute("CrateTrunkCount")) or 0) > 0
end

local function setGroup(root: Instance?, from: string, to: string)
	for _, d in if root then root:GetDescendants() else {} do
		if d:IsA("BasePart") and d.CollisionGroup == from then
			d.CollisionGroup = to
		end
	end
end

----------------------------------------------------------------------
-- Records
----------------------------------------------------------------------
local function bestTable(player: Player): any
	local data = g.call("DataService", "Get", player)
	if not data then
		return nil
	end
	data.Races = data.Races or {}
	data.Races.Best = data.Races.Best or {}
	return data.Races.Best
end

local function drawBoard(trackId: string)
	local texts = {}
	for _, class in C.Classes do
		local rows = {}
		for i = 1, 3 do
			local r = records[trackId][class.Id][i]
			rows[i] = if r then ("%d. %s\n%s"):format(i, r.Name, Plan.Clock(r.Ms / 1000)) else ("%d. free!\n-"):format(i)
		end
		texts[class.Id] = table.concat(rows, "\n")
	end
	info[trackId].SetBoard(texts)
end

-- returns the record holder before this time
local function addRecord(player: Player, trackId: string, classId: string, ms: number): Record?
	local list = records[trackId][classId]
	local top = list[1]
	for i, r in list do
		if r.UserId == player.UserId then
			if r.Ms <= ms then
				return top
			end
			table.remove(list, i)
			break
		end
	end
	table.insert(list, { UserId = player.UserId, Name = player.DisplayName, Ms = ms })
	table.sort(list, function(a, b)
		return a.Ms < b.Ms
	end)
	return top
end

local function onLoaded(player: Player)
	for trackId, at in restUntil[player.UserId] or {} do -- came back to this server: the break goes on, show it
		player:SetAttribute("RaceRest_" .. trackId, at)
	end
	local best = bestTable(player)
	for trackId, classes in best or {} do
		if records[trackId] and type(classes) == "table" then
			for classId, ms in classes do
				if records[trackId][classId] and type(ms) == "number" and ms > 0 then
					addRecord(player, trackId, classId, ms)
				end
			end
			drawBoard(trackId)
		end
	end
end

RaceService._loaded = onLoaded -- for tests/race_test

----------------------------------------------------------------------
-- Race
----------------------------------------------------------------------
local function leave(player: Player, why: string?)
	local heat = racing[player]
	if not heat then
		return
	end
	local racer = heat.Racers[player]
	racing[player] = nil
	heat.Racers[player] = nil
	for _, name in { "InRace", "RaceStartAt", "RaceT0", "RaceGate", "RacePlace", "RaceLoot" } do
		player:SetAttribute(name, nil)
	end
	if racer.Model.Parent then
		racer.Model:SetAttribute("HoldUntil", nil)
		setGroup(racer.Model, racer.Group, GROUP_CARS)
	end
	local _, hum = g.parts(player)
	setGroup(player.Character, racer.Group, if hum and hum.SeatPart then GROUP_CARS else "Default")
	if why then
		g.notify(player, why, RED)
	end
end

-- loot takes the protection of a racer away
local function checkLoot(racer: Racer)
	local player = racer.Player
	local loot = loaded(player, racer.Model)
	if loot ~= (player:GetAttribute("RaceLoot") == true) then
		player:SetAttribute("RaceLoot", if loot then true else nil)
	end
	-- not on the start line: a car may still stand there
	local group = if loot and racer.Gate > 1 then GROUP_LOOT else GROUP
	if group ~= racer.Group then
		setGroup(racer.Model, racer.Group, group)
		setGroup(player.Character, racer.Group, group)
		racer.Group = group
	end
end

-- cash and Fame, once per RestSeconds on each track
local function pay(player: Player, track: Plan.Track, classId: string, medal: any, win: boolean): (number, number)
	local rests = restUntil[player.UserId] or {}
	restUntil[player.UserId] = rests
	if g.now() < (rests[track.Id] or 0) then
		return 0, 0
	end
	rests[track.Id] = g.now() + C.RestSeconds
	player:SetAttribute("RaceRest_" .. track.Id, rests[track.Id])
	local prize = medal or C.Finish
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(track.MinCash * prize.Share, income * prize.Pay * Plan.Medals(track.Id, classId).Gold) * (if win then 1 + C.WinBonus else 1)
	cash = math.floor(cash)
	g.call("DataService", "AddCash", player, cash)
	g.call("LevelService", "AddXP", player, prize.Fame, "race")
	return cash, prize.Fame
end

local function finish(heat: Heat, racer: Racer, seconds: number)
	local player, track, classId = racer.Player, heat.Track, racer.Class.Id
	local ms = math.max(1, math.floor(seconds * 1000))
	leave(player)
	heat.Done[classId] = (heat.Done[classId] or 0) + 1
	local place, of = heat.Done[classId], heat.Classes[classId]
	local win = place == 1 and of > 1
	local medal = Plan.MedalFor(track.Id, classId, ms / 1000)

	local best = bestTable(player)
	local old: number? = nil
	if best then
		best[track.Id] = best[track.Id] or {}
		old = best[track.Id][classId]
		if not old or ms < old then
			best[track.Id][classId] = ms
		end
		local races = g.call("DataService", "Get", player).Races
		races.Runs = (races.Runs or 0) + 1
		if medal and medal.Id == "Gold" then
			races.Golds = (races.Golds or 0) + 1
		end
	end
	local top = addRecord(player, track.Id, classId, ms)
	local record = top ~= nil and ms < top.Ms
	drawBoard(track.Id)
	if record then
		g.call("NewsService", "Report", "race", player, { t = track.Name, n = Plan.Clock(ms / 1000) })
	end
	if record and top and top.UserId ~= player.UserId then
		for _, p in Players:GetPlayers() do
			g.notify(p, ("%s beat %s on %s (%s): %s!"):format(player.DisplayName, top.Name, track.Name, racer.Class.Name, Plan.Clock(ms / 1000)))
		end
	end
	local cash, fame = pay(player, track, classId, medal, win)
	g.call("HiddenTrophyService", "Note", player, "Race", medal and medal.Id)
	if not medal then
		g.call("ShameService", "Note", player, "SlowRace", ms / 1000 / Plan.Medals(track.Id, classId).Bronze, Plan.Clock(ms / 1000))
	end
	g.call("DataService", "QueuePush", player)
	Remotes.Event("RaceResult"):FireClient(player, {
		Track = track.Id, Class = classId, Time = ms / 1000, Old = old and old / 1000, Medal = medal and medal.Id,
		Cash = cash, Fame = fame, Place = place, Of = of, Win = win, Record = record or top == nil,
	})
	Sounds.PlayAt(if medal then "Firework" else "Unlock", racer.Chassis.Position)
end

local function startHeat(track: Plan.Track, players: { Player }, countdown: number)
	local heat: Heat = { Track = track, StartAt = g.now() + countdown, Racers = {}, Classes = {}, Done = {} }
	local ready = {}
	for _, player in players do
		local model, chassis = carOf(player)
		if model and chassis and not racing[player] and #ready < C.MaxRacers then
			table.insert(ready, { Player = player, Model = model, Chassis = chassis })
		end
	end
	for i, r in ready do
		local class = Plan.ClassOf(r.Model:GetAttribute("VehicleId"))
		heat.Classes[class.Id] = (heat.Classes[class.Id] or 0) + 1
		local slot = Plan.Slot(track, i, #ready)
		setGroup(r.Model, GROUP_CARS, GROUP)
		setGroup(r.Player.Character, GROUP_CARS, GROUP)
		r.Model:SetAttribute("HoldUntil", heat.StartAt)
		-- the road is flat here, so the car keeps its height
		local at = Vector3.new(slot.X, r.Chassis.Position.Y + 0.2, slot.Y)
		local offset = r.Chassis.CFrame:ToObjectSpace(r.Model:GetPivot())
		r.Model:PivotTo(CFrame.lookAt(at, at + Vector3.new(track.Dir.X, 0, track.Dir.Y)) * offset)
		for _, d in r.Model:GetDescendants() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end
		heat.Racers[r.Player] = {
			Player = r.Player, Model = r.Model, Chassis = r.Chassis, Class = class, MaxSpeed = Config.Vehicles[r.Model:GetAttribute("VehicleId")].MaxSpeed,
			Gate = 1, At = slot, T = g.now(), GateAt = heat.StartAt, GateFrom = slot, Group = GROUP,
		}
		racing[r.Player] = heat
		r.Player:SetAttribute("RaceLobby", nil)
		r.Player:SetAttribute("RaceStartAt", heat.StartAt)
		r.Player:SetAttribute("RaceGate", 1)
		checkLoot(heat.Racers[r.Player])
		r.Player:SetAttribute("InRace", track.Id)
		if r.Player:GetAttribute("RaceLoot") then
			g.notify(r.Player, "Racing with loot! Others can still hit you.", GOLD)
		end
	end
	if #ready > 0 then
		table.insert(heats, heat)
	end
	return #ready > 0
end

local function stepRacer(heat: Heat, racer: Racer, now: number)
	local player, track = racer.Player, heat.Track
	local model = carOf(player)
	if model ~= racer.Model then
		racer.OffSince = racer.OffSince or now
		if now - (racer.OffSince :: number) > C.OutOfCarSeconds or not racer.Chassis.Parent then
			leave(player, "Your race is over: you left your car!")
		end
		return
	end
	racer.OffSince = nil
	checkLoot(racer)
	local at = Plan.Flat(racer.Chassis.Position)
	local before, beforeT = racer.At, racer.T
	racer.At, racer.T = at, now
	if now < heat.StartAt then
		racer.GateFrom = at
		if (at - track.Line):Dot(track.Dir) > 0 then
			leave(player, "False start!")
		end
		return
	end
	if not racer.T0 then
		local k = Plan.Cross(track.Line, track.Dir, track.Width, before, at)
		if k then
			racer.T0 = math.max(heat.StartAt, beforeT + (now - beforeT) * k)
		elseif now - heat.StartAt >= Plan.LateStart then
			racer.T0 = heat.StartAt + Plan.LateStart
		end
		if not racer.T0 then
			return
		end
		player:SetAttribute("RaceT0", racer.T0)
	end
	local gate = track.Gates[racer.Gate]
	local k = Plan.Cross(gate.P, gate.D, gate.Half, before, at)
	if k and math.abs(racer.Chassis.Position.Y - info[track.Id].Folder:GetAttribute("G" .. racer.Gate).Y) < LEVEL then
		local passedAt = beforeT + (now - beforeT) * k
		-- bought nitro works in a race
		local fastest = VehicleDrive.FuelBoost(racer.Model:GetAttribute("VehicleId")).MaxSpeed
		if passedAt - racer.GateAt < (gate.P - racer.GateFrom).Magnitude / (fastest * MAX_SPEED_SLACK) - gate.Half / racer.MaxSpeed then
			leave(player, "Your race is over: that was faster than your car can drive!")
			return
		end
		racer.GateAt, racer.GateFrom = passedAt, gate.P
		racer.Gate += 1
		if racer.Gate > #track.Gates then
			finish(heat, racer, passedAt - (racer.T0 :: number))
			return
		end
		player:SetAttribute("RaceGate", racer.Gate)
	end
	if now - heat.StartAt > Plan.Medals(track.Id, racer.Class.Id).Bronze * C.TimeOut then
		leave(player, "Time is up! Stop in the box to try again.")
	end
end

-- "2/3": who is further, counted over everybody in this heat
local function places(heat: Heat)
	local list = {}
	local done = 0
	for _, n in heat.Done do
		done += n
	end
	for _, r in heat.Racers do
		table.insert(list, { Racer = r, Left = (heat.Track.Gates[r.Gate].P - r.At).Magnitude })
	end
	if #list + done < 2 then
		for _, e in list do
			e.Racer.Player:SetAttribute("RacePlace", nil) -- the others gave up
		end
		return
	end
	table.sort(list, function(a, b)
		if a.Racer.Gate ~= b.Racer.Gate then
			return a.Racer.Gate > b.Racer.Gate
		end
		return a.Left < b.Left
	end)
	for i, e in list do
		e.Racer.Player:SetAttribute("RacePlace", ("%d/%d"):format(i + done, #list + done))
	end
end

local function stepRaces()
	local now = g.now()
	for i = #heats, 1, -1 do
		local heat = heats[i]
		for _, racer in table.clone(heat.Racers) do
			local ok, err = pcall(stepRacer, heat, racer, now)
			if not ok then
				warn("[RaceService] race: " .. tostring(err))
				leave(racer.Player, "Something broke, the race was stopped.")
			end
		end
		if next(heat.Racers) == nil then
			table.remove(heats, i)
		end
	end
end

----------------------------------------------------------------------
-- Lobby
----------------------------------------------------------------------
-- nil = may race; a text = why not
local function refusal(player: Player, track: Plan.Track): string?
	for _, zoneId in track.Zones do
		if g.call("MapService", "CanEnter", player, zoneId) == false then
			local need = 0
			for _, z in g.call("MapService", "GetZones") or {} do
				if table.find(track.Zones, z.Id) then
					need = math.max(need, z.MinLevel)
				end
			end
			return ("You need level %d for %s!"):format(need, track.Name)
		end
	end
	if not g.call("DataService", "Get", player) or g.call("CombatService", "IsKnocked", player) == true then
		return "Not right now!"
	end
	return nil
end

local function parked(track: Plan.Track, chassis: BasePart): boolean
	return Plan.InBox(track, Plan.Flat(chassis.Position))
		and math.abs(chassis.Position.Y - info[track.Id].Y) < LEVEL
		and chassis.AssemblyLinearVelocity.Magnitude < PARKED
end

local function stepLobby(track: Plan.Track, now: number)
	local i = info[track.Id]
	local before = i.Lobby
	local inBox: { Player } = {}
	for _, player in Players:GetPlayers() do
		local model, chassis = nil, nil
		if not racing[player] then
			model, chassis = carOf(player)
		end
		local here = false
		if model and chassis and parked(track, chassis) then
			local why = refusal(player, track)
			if why then
				g.nag(player, why, RED)
			elseif #inBox < C.MaxRacers then
				here = true
				table.insert(inBox, player)
			end
		end
		if here then
			player:SetAttribute("RaceLobby", track.Id)
		elseif player:GetAttribute("RaceLobby") == track.Id then
			player:SetAttribute("RaceLobby", nil)
		end
	end
	if #inBox == 0 then
		if before then
			i.Lobby = nil
			i.Folder:SetAttribute("LobbyEndsAt", nil)
		end
		return
	end
	local lobby: Lobby = before or { EndsAt = now + C.LobbySeconds, Latest = now + C.LobbyMax, Players = {} }
	if before then
		for _, player in inBox do
			if not table.find(before.Players, player) then
				lobby.EndsAt = math.min(lobby.Latest, math.max(lobby.EndsAt, now + C.FriendSeconds))
			end
		end
	end
	lobby.Players = inBox
	i.Lobby = lobby
	i.Folder:SetAttribute("LobbyEndsAt", lobby.EndsAt)
	i.Folder:SetAttribute("LobbyCount", #inBox)
	if now >= lobby.EndsAt then
		i.Lobby = nil
		i.Folder:SetAttribute("LobbyEndsAt", nil)
		startHeat(track, inBox, C.CountSeconds)
	end
end

local function stepLobbies()
	local now = g.now()
	for _, track in Plan.Tracks do
		if info[track.Id] then
			stepLobby(track, now)
		end
	end
	for _, heat in heats do
		places(heat)
	end
end

function RaceService._step() -- for tests/race_test
	stepRaces()
	stepLobbies()
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function RaceService.IsRacing(a: any, b: any): boolean
	return racing[if a == RaceService then b else a] ~= nil
end

-- the nearest track this player may race, in the car they have (or the best one they own), GO at once
function RaceService.ForceStart(a: any, b: any): (boolean, string?)
	local player = if a == RaceService then b else a
	local char, hum, root = g.parts(player)
	if not char or not hum or not root then
		return false, "you need to be alive"
	end
	leave(player)
	local at = Plan.Flat(root.Position)
	local model = carOf(player)
	local track: Plan.Track? = nil
	local why: string? = "no track"
	for _, t in Plan.Tracks do
		local no = refusal(player, t)
		if no then
			why = no
		elseif info[t.Id] and (not track or (t.Line - at).Magnitude < (track.Line - at).Magnitude) then
			track = t
		end
	end
	if not track then
		return false, why
	end
	local slot = Plan.Slot(track, 1, 1)
	local spot = Vector3.new(slot.X, info[track.Id].Y, slot.Y)
	if not model then
		local data = g.call("DataService", "Get", player)
		local best = Config.Vehicles.scooter
		for _, v in Config.VehicleList do
			if data.Vehicles and data.Vehicles[v.Id] and v.MaxSpeed > best.MaxSpeed then
				best = v
			end
		end
		task.spawn(pcall, player.RequestStreamAroundAsync, player, spot, 3)
		char:PivotTo(CFrame.lookAt(spot + Vector3.new(0, 4, 0), spot + Vector3.new(track.Dir.X, 4, track.Dir.Y)))
		root.AssemblyLinearVelocity = Vector3.zero
		if not g.call("VehicleService", "SpawnVehicle", player, best.Id) then
			return false, "no car (wait 5 s after the last one)"
		end
		local untilAt = g.now() + 4
		while not model and g.now() < untilAt do
			task.wait(0.1)
			model = carOf(player)
		end
	else
		local chassis = model:FindFirstChild("Chassis") :: BasePart
		local height = (tonumber(model:GetAttribute("WheelR")) or 1.4) + 0.6
		model:PivotTo(CFrame.new(spot + Vector3.new(0, height, 0)) * chassis.CFrame.Rotation * chassis.CFrame:ToObjectSpace(model:GetPivot()))
	end
	if not model then
		return false, "nobody sat in the car"
	end
	return startHeat(track, { player }, 0.3), nil
end

function RaceService:Init()
	if not C.Enabled then
		return
	end
	for _, name in { GROUP, GROUP_LOOT } do
		pcall(function()
			PhysicsService:RegisterCollisionGroup(name)
		end)
	end
	for _, pair in { { GROUP, GROUP }, { GROUP, GROUP_LOOT }, { GROUP, GROUP_CARS }, { GROUP, "MapBreakables" }, { GROUP_LOOT, GROUP_LOOT }, { GROUP_LOOT, "MapBreakables" } } do
		pcall(function()
			PhysicsService:CollisionGroupSetCollidable(pair[1], pair[2], false)
		end)
	end
	state = Instance.new("Configuration")
	state.Name = "RaceState"
	local folder = Instance.new("Folder")
	folder.Name = "Races"
	folder.Parent = workspace:FindFirstChild("Map") or workspace

	local function heightAt(p: Vector2): number?
		local z = g.call("MapService", "GetZoneAt", Vector3.new(p.X, 200, p.Y))
		return z and z.Center.Y
	end
	for _, track in Plan.Tracks do
		local y = heightAt(track.Line)
		if not y then
			warn("[RaceService] no island under the start of " .. track.Id)
			continue
		end
		local c = Instance.new("Configuration")
		c.Name = track.Id
		c:SetAttribute("StartPos", Vector3.new(track.Line.X, y, track.Line.Y))
		for i, gate in track.Gates do
			c:SetAttribute("G" .. i, Vector3.new(gate.P.X, heightAt(gate.P) or y, gate.P.Y))
		end
		c.Parent = state
		info[track.Id] = { Y = y, Folder = c, SetBoard = RaceStart.Build(track, y, folder).SetBoard }
		records[track.Id] = {}
		for _, class in C.Classes do
			records[track.Id][class.Id] = {}
		end
		drawBoard(track.Id)
	end
	state.Parent = ReplicatedStorage

	Remotes.Event("RaceQuit").OnServerEvent:Connect(function(player)
		if racing[player] then
			leave(player, "You left the race.")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		leave(player)
	end)
end

function RaceService:Start()
	if not C.Enabled then
		return
	end
	local data = require(script.Parent.Parent.Registry).DataService
	if data and data.Loaded then
		data.Loaded:Connect(onLoaded)
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onLoaded, player)
	end
	RunService.Heartbeat:Connect(stepRaces)
	while true do
		task.wait(LOBBY_TICK)
		local ok, err = pcall(stepLobbies)
		if not ok then
			warn("[RaceService] lobby: " .. tostring(err))
		end
	end
end

return RaceService
