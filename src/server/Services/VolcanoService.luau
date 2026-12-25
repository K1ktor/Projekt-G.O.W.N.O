-- VolcanoService: the Lava Rift volcano erupts every several minutes and throws crates over the island.
--
-- Idle -> Warning (Config.Volcano.WarningSeconds, the whole server is told) -> Erupting -> Idle.
-- It only starts when somebody online may enter the island. More players on the island at the blast = more
-- crates; the last one is the jackpot. Between the crates it throws lava bombs: a red circle shows where one
-- lands, whoever stays inside gets knocked down (Combat rules apply).
-- The normal crates of the island are untouched. Rules in Shared/VolcanoPlan, numbers in Config.Volcano.
--
-- State for clients: ReplicatedStorage.VolcanoState (Configuration) attributes, times are
--   workspace:GetServerTimeNow(): Phase "Idle"|"Warning"|"Erupting", EruptAt, EndsAt, Crater (Vector3),
--   ZoneName, MinLevel. Things in the air: remote VolcanoThrow, drawn by each client (UI/Volcano);
--   a crate becomes real (CrateService.SpawnMapCrate) when it lands.
-- API: ForceStart(warningSeconds?, restart?) -> boolean
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local VolcanoPlan = require(ReplicatedStorage.Shared.VolcanoPlan)

local VolcanoService = {}

local V = Config.Volcano
local ZONE_ID = "lava"
local TICK = 0.1
local RETRY = 20 -- s until the next try when nobody online may enter
local ORANGE = Color3.fromRGB(255, 120, 40)
local GREY = Color3.fromRGB(190, 170, 160)

type Flying = { Kind: string, To: Vector3, Land: number, CrateId: string? }

local state: Configuration
local phase = "Idle"
local nextAt = math.huge
local eruptAt = 0
local zone: any = nil
local crater = Vector3.zero
local schedule: { VolcanoPlan.Throw } = {}
local nextThrow = 1
local flying: { Flying } = {}
local spots: { Vector3 } = {} -- free landing places left in this eruption

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[VolcanoService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function flatDist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function aliveRoot(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if hum and hum.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function rootsOnIsland(): { BasePart }
	local out = {}
	for _, player in Players:GetPlayers() do
		local root = aliveRoot(player)
		local here = root and call("MapService", "GetZoneAt", root.Position)
		if root and here and here.Id == ZONE_ID then
			table.insert(out, root)
		end
	end
	return out
end

-- tell everybody: a banner for those who can come, a short note for the rest
local function broadcast(text: string, lockedText: string?)
	for _, player in Players:GetPlayers() do
		if call("MapService", "CanEnter", player, ZONE_ID) == true then
			Remotes.Event("Announce"):FireClient(player, text, ORANGE)
		elseif lockedText then
			Remotes.Event("Notify"):FireClient(player, lockedText, GREY, 4)
		end
	end
end

local function setPhase(p: string)
	phase = p
	state:SetAttribute("Phase", p)
end

local function findIsland(): boolean
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == ZONE_ID then
			zone = z
			local map = workspace:FindFirstChild("Map")
			local part = map and map:FindFirstChild("Crater", true)
			if part and part:IsA("BasePart") then
				crater = part.Position
				return true
			end
		end
	end
	return false
end

-- crate points of the island away from the volcano and from crates that already lie there
local function collectSpots(): { Vector3 }
	local taken = {}
	for _, model in call("CrateService", "GetActiveCrates") or {} do
		table.insert(taken, model:GetPivot().Position)
	end
	local out = {}
	for _, p in call("MapService", "GetCrateSpawnPoints") or {} do
		local here = call("MapService", "GetZoneAt", p)
		if here and here.Id == ZONE_ID and flatDist(p, crater) > V.VolcanoClear then
			local free = true
			for _, t in taken do
				if flatDist(p, t) < V.CrateGap then
					free = false
					break
				end
			end
			if free then
				table.insert(out, p)
			end
		end
	end
	return out
end

-- takes a random spot and drops the ones too close to it
local function takeSpot(): Vector3?
	if #spots == 0 then
		spots = collectSpots()
		for _, f in flying do
			for i = #spots, 1, -1 do
				if f.Kind == "Crate" and flatDist(spots[i], f.To) < V.CrateGap then
					table.remove(spots, i)
				end
			end
		end
	end
	if #spots == 0 then
		return nil
	end
	local picked = spots[math.random(1, #spots)]
	for i = #spots, 1, -1 do
		if flatDist(spots[i], picked) < V.CrateGap then
			table.remove(spots, i)
		end
	end
	return picked
end

local function groundBelow(pos: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	for _, name in { "Vehicles", "MapCrates" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -90, 0), params)
	return hit and hit.Position
end

-- half of the bombs go near somebody on the island, the rest anywhere
local function bombTarget(): Vector3?
	local roots = rootsOnIsland()
	if #roots > 0 and math.random() < 0.5 then
		local root = roots[math.random(1, #roots)]
		local angle, dist = math.random() * math.pi * 2, math.random() * 24
		local target = groundBelow(root.Position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist))
		if target then
			return target
		end
	end
	return groundBelow(Vector3.new(
		zone.Center.X + (math.random() * 2 - 1) * (zone.HalfX - 20),
		zone.Center.Y + 60, -- above the volcano
		zone.Center.Z + (math.random() * 2 - 1) * (zone.HalfZ - 20)
	))
end

local function knockAround(pos: Vector3, radius: number)
	for _, player in Players:GetPlayers() do
		local root = aliveRoot(player)
		if root and flatDist(root.Position, pos) <= radius and math.abs(root.Position.Y - pos.Y) < 12 then
			call("CombatService", "Knock", player, nil, V.BombDamage)
		end
	end
end

----------------------------------------------------------------------
-- Eruption
----------------------------------------------------------------------
local function startWarning(seconds: number)
	eruptAt = now() + seconds
	state:SetAttribute("Crater", crater)
	state:SetAttribute("ZoneName", zone.Name)
	state:SetAttribute("MinLevel", zone.MinLevel)
	state:SetAttribute("EruptAt", eruptAt)
	state:SetAttribute("EndsAt", eruptAt + V.EruptSeconds + V.CrateFlight)
	setPhase("Warning")
	if seconds < 1 then
		return -- the blast says it all
	end
	broadcast(
		("🌋 The volcano on %s erupts in %d seconds and throws out crates! More players there = more crates!"):format(zone.Name, math.floor(seconds + 0.5)),
		("🌋 The volcano on %s is about to erupt! Reach level %d to join the crate hunt."):format(zone.Name, zone.MinLevel)
	)
end

local function erupt()
	local crates = VolcanoPlan.CrateCount(#rootsOnIsland())
	schedule = VolcanoPlan.Schedule(crates, math.random)
	nextThrow = 1
	flying = {}
	spots = collectSpots()
	setPhase("Erupting")
	broadcast(("🌋 ERUPTION! %d crates are flying over %s, a %s comes last!"):format(crates, zone.Name, Config.Crates[V.Jackpot].Name))
	knockAround(crater, V.BlastRadius)
end

local function throw(t: VolcanoPlan.Throw)
	local to = if t.Kind == "Bomb" then bombTarget() else takeSpot()
	if not to then
		return
	end
	local at = now()
	local f: Flying = { Kind = t.Kind, To = to, Land = at + VolcanoPlan.FlightSeconds(t.Kind), CrateId = t.CrateId }
	table.insert(flying, f)
	Remotes.Event("VolcanoThrow"):FireAllClients({ Kind = t.Kind, From = crater, To = to, At = at, Land = f.Land, CrateId = t.CrateId })
end

local function land(f: Flying)
	if f.Kind == "Bomb" then
		knockAround(f.To, V.BombRadius)
	else
		call("CrateService", "SpawnMapCrate", f.CrateId, f.To, true)
	end
end

local function someoneCanCome(): boolean
	for _, player in Players:GetPlayers() do
		if call("MapService", "CanEnter", player, ZONE_ID) == true then
			return true
		end
	end
	return false
end

local function step()
	local t = now()
	if phase == "Idle" then
		if t >= nextAt and not workspace:GetAttribute("BossActive") then -- one big event at a time
			if someoneCanCome() and findIsland() then
				startWarning(V.WarningSeconds)
			else
				nextAt = t + RETRY
			end
		end
	elseif phase == "Warning" then
		if t >= eruptAt then
			erupt()
		end
	else
		while schedule[nextThrow] and t >= eruptAt + schedule[nextThrow].At do
			nextThrow += 1
			throw(schedule[nextThrow - 1])
		end
		for i = #flying, 1, -1 do
			if t >= flying[i].Land then
				land(table.remove(flying, i) :: Flying)
			end
		end
		if nextThrow > #schedule and #flying == 0 then
			setPhase("Idle")
			nextAt = t + math.random(V.IntervalMin, V.IntervalMax)
		end
	end
end
VolcanoService._step = step -- for tests/volcano_test

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
-- warning now, blast after the given seconds (0 = at once); restart = also in the middle of an eruption (dev console)
function VolcanoService.ForceStart(a: any, b: any, c: any): boolean
	local seconds, restart = a, b
	if a == VolcanoService then
		seconds, restart = b, c
	end
	if (phase ~= "Idle" and restart ~= true) or not findIsland() then
		return false
	end
	schedule, flying = {}, {}
	startWarning(math.clamp(tonumber(seconds) or V.WarningSeconds, 0, V.WarningSeconds))
	return true
end

function VolcanoService:Init()
	state = Instance.new("Configuration")
	state.Name = "VolcanoState"
	state:SetAttribute("Phase", "Idle")
	state.Parent = ReplicatedStorage
end

function VolcanoService:Start()
	if V.Enabled then
		nextAt = now() + V.FirstAfter
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[VolcanoService] step: " .. tostring(err))
		end
	end
end

return VolcanoService
