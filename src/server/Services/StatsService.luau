-- StatsService: the silly lifetime counters of the Stats page (Shared/PlayerStats, UI/Stats). No rewards.
--   data.Stats.StillSeconds  seconds standing still (alive, on foot, not knocked down)
--   data.Stats.WalkMeters    distance on foot (sampled once a second, teleports skipped)
--   data.Stats.VoidFalls     falls off the islands (MapService calls CountFall when it rescues the player)
--   data.Stats.KnockedDown   times the character got the "Knocked" attribute (weapons, turrets, hater wave)
-- The counters only change the loaded data table: they are saved by the normal autosave / leave save and
-- reach the client with the next push, so this service never writes to the DataStore or pushes itself.
-- Missing in old saves = 0. Play time and driven distance come from MissionService (data.Missions).
--
-- Add is for the counters nobody shows on that page, only Shared/Titles reads them: Pranked, BossFights, BossMvps,
-- CrownGrabs, ClashWins, ClashLosses, Concerts, DramasSettled, DisguiseBusts.
--
-- Public API (both "." and ":" calls work): StatsService.CountFall(player), StatsService.Add(player, key, amount?)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)

local StatsService = {}

local TICK = 1 -- s
local STILL_STUDS = 1 -- moved less than this in a tick = standing still
local MAX_WALK_STUDS = 120 -- more than this in a tick = teleport
local FALL_COOLDOWN = 2 -- s; one fall can be seen by more than one map step
local METERS_PER_STUD = Config.Missions.MetersPerStud or 0.28

local lastPos: { [Player]: Vector3 } = {}
local lastFall: { [Player]: number } = {}

local function add(player: Player, key: string, amount: number)
	local data = Registry.DataService.Get(player)
	if not data then
		return
	end
	if type(data.Stats) ~= "table" then
		data.Stats = {}
	end
	local v = data.Stats[key]
	if type(v) ~= "number" or v ~= v or v < 0 or v == math.huge then
		v = 0
	end
	data.Stats[key] = v + amount
end

function StatsService.Add(...: any)
	local args = { ... }
	if args[1] == StatsService then
		table.remove(args, 1)
	end
	add(args[1], args[2], args[3] or 1)
end

function StatsService.CountFall(...: any)
	local args = { ... }
	local player = if args[1] == StatsService then args[2] else args[1]
	local now = os.clock()
	if lastFall[player] and now - lastFall[player] < FALL_COOLDOWN then
		return
	end
	lastFall[player] = now
	lastPos[player] = nil
	add(player, "VoidFalls", 1)
	if Registry.HiddenTrophyService then
		Registry.HiddenTrophyService.Note(player, "Fall")
	end
end

local function step(player: Player, dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (char and hum and root) or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("Knocked") or char:GetAttribute("Mount") then
		lastPos[player] = nil
		return
	end
	local pos = root.Position
	local prev = lastPos[player]
	lastPos[player] = pos
	if not prev then
		return
	end
	if (pos - prev).Magnitude <= STILL_STUDS then
		add(player, "StillSeconds", dt)
		return
	end
	local walked = Vector3.new(pos.X - prev.X, 0, pos.Z - prev.Z).Magnitude
	if walked <= MAX_WALK_STUDS * dt then
		add(player, "WalkMeters", walked * METERS_PER_STUD)
	end
end

local function watchCharacter(player: Player, char: Model)
	lastPos[player] = nil
	char:GetAttributeChangedSignal("Knocked"):Connect(function()
		if char:GetAttribute("Knocked") == true then
			add(player, "KnockedDown", 1)
		end
	end)
end

function StatsService:Init()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			watchCharacter(player, char)
		end)
		if player.Character then
			watchCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastPos[player] = nil
		lastFall[player] = nil
	end)
end

function StatsService:Start()
	while true do
		local dt = task.wait(TICK)
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(step, player, dt)
			if not ok then
				warn("[StatsService] " .. tostring(err))
			end
		end
	end
end

return StatsService
