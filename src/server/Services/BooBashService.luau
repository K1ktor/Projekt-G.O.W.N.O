-- BooBashService: the Boo Hollow mini-game. Ghosts pop out of the manor's windows; tap them before they hide,
-- never tap a pumpkin.
--
-- Idle -> somebody steps on the plaza -> Warn -> Play -> prizes by points -> Rest (Idle until ReadyAt).
-- What shows in which window comes from Plan.Pops(seed, beat), so the server sends only the seed and checks taps
-- against the same table. Everybody has their own points and can hit every ghost: nobody takes one away from you.
-- Players may join in the middle of a game by walking onto the plaza.
-- Geometry and rules: Shared/BooBashPlan, numbers: Config.BooBash, the manor: IslandDecor/BooHollowDecor.
--
-- State for clients: ReplicatedStorage.BooBashState (Configuration) attributes, times are server times: Phase
--   "Idle"|"Warn"|"Play", EndsAt (Warn, Play), StartAt (Play), Seed, ReadyAt (Idle: from then on the plaza starts a game), Center.
-- Player attributes: InBooBash (true while playing on the plaza, nobody can hit you), BooScore.
-- Remote (client -> server): BooHit(beat, window).
-- API: ForceStart(player?) -> boolean (dev console: puts the player on the plaza)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.BooBashPlan)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local BooBashService = {}

local C = Config.BooBash
local TICK = 0.15
local GREEN = Color3.fromRGB(90, 230, 110)
local ORANGE = Color3.fromRGB(255, 160, 60)

local g = IslandGame.new("BooBashService", "👻", ORANGE)

type Score = { Points: number, Hits: { [number]: boolean }, Tokens: number, TapAt: number }

local state: Configuration
local setBoard: (string) -> ()
local scores: { [Player]: Score } = {}
local phase, phaseEnds, startAt, readyAt, seed = "Idle", 0, 0, 0, 0

local function setPhase(name: string, seconds: number)
	phase = name
	phaseEnds = g.now() + seconds
	state:SetAttribute("EndsAt", phaseEnds)
	state:SetAttribute("Phase", name)
end

local function onPlaza(player: Player): boolean
	local _, hum, root = g.parts(player)
	return hum ~= nil and root ~= nil and hum.SeatPart == nil and Plan.OnPlaza(root.Position - g.zone.Center)
end

local function board()
	if phase == "Play" then
		setBoard(("TAP THE GHOSTS!  👻\nNOT THE PUMPKINS!  🎃   %d s"):format(math.max(0, math.ceil(phaseEnds - g.now()))))
	elseif phase == "Warn" then
		setBoard(("GHOSTS COME OUT IN %d\nSTAY ON THE PLAZA AND TAP THEM"):format(math.max(0, math.ceil(phaseEnds - g.now()))))
	else
		local left = math.ceil(readyAt - g.now())
		setBoard(if left > 0 then ("👻 THE GHOSTS ARE RESTING\nBACK IN %d:%02d"):format(left // 60, left % 60) else "👻 GHOST BASH\nSTEP ON THE PURPLE PLAZA TO PLAY")
	end
end

local function leave(player: Player)
	if player:GetAttribute("InBooBash") then
		player:SetAttribute("InBooBash", nil)
	end
end

local function play()
	seed = math.random(1, 1_000_000)
	startAt = g.now()
	scores = {}
	state:SetAttribute("Seed", seed)
	state:SetAttribute("StartAt", startAt)
	setPhase("Play", Plan.Length)
	Sounds.PlayAt("GhostLaugh", g.zone.Center + Vector3.new(0, 40, Plan.Front))
end

local function finish()
	local list = {}
	for player, s in scores do
		if s.Points > 0 then
			table.insert(list, { Player = player, Points = s.Points })
		end
	end
	for i, e in list do
		-- between the plaza and the road
		local a = math.pi * (1 + i / (#list + 1))
		local at = g.zone.Center + Plan.Plaza + Vector3.new(math.cos(a), 0, math.sin(a)) * Plan.PrizeRadius
		local got = g.prize(e.Player, Plan.Prize(e.Points), e.Points, at, C.FamePerPoint, "boobash", C.OwnerSeconds)
		g.notify(e.Player, ("%d points! Your prize: %s"):format(e.Points, got), GREEN)
	end
	for _, player in Players:GetPlayers() do
		leave(player)
	end
	scores = {}
	readyAt = g.now() + (if #list > 0 then C.RestSeconds else 5)
	state:SetAttribute("ReadyAt", readyAt)
	setPhase("Idle", 0)
end

-- the last half second of a game may still be on its way when Play ends, so `finish` waits for Slack
local function onHit(player: Player, beat: any, window: any)
	local s = scores[player]
	if phase ~= "Play" or not s or type(beat) ~= "number" or type(window) ~= "number" or not player:GetAttribute("InBooBash") then
		return
	end
	local t = g.now()
	s.Tokens = math.min(C.TapsPerSecond, s.Tokens + (t - s.TapAt) * C.TapsPerSecond)
	s.TapAt = t
	if s.Tokens < 1 then
		return
	end
	s.Tokens -= 1
	local kind = Plan.CanHit(seed, beat, window, t - startAt)
	local key = beat * 100 + window
	if not kind or s.Hits[key] then
		return
	end
	s.Hits[key] = true
	s.Points = math.max(0, s.Points + Plan.Points(kind))
	player:SetAttribute("BooScore", s.Points)
end
BooBashService._hit = onHit -- for tests/boo_bash_test

local function step()
	local t = g.now()
	local standing = {}
	for _, player in Players:GetPlayers() do
		if onPlaza(player) and g.mayPlay(player) then
			table.insert(standing, player)
		end
	end
	if phase == "Idle" and t >= readyAt and #standing > 0 then
		setPhase("Warn", C.WarnSeconds)
	elseif phase == "Warn" and #standing == 0 then
		setPhase("Idle", 0)
	elseif phase == "Warn" and t >= phaseEnds then
		play()
	elseif phase == "Play" and t >= phaseEnds + C.Slack then
		finish()
	end
	if phase == "Play" then
		local on: { [Player]: boolean } = {}
		for _, player in standing do
			-- a thief can't hide here with somebody's influencer
			if g.handsFull(player) then
				g.nag(player, "Your hands are full! Bring your loot home first.")
				continue
			end
			on[player] = true
			if not scores[player] then
				scores[player] = { Points = 0, Hits = {}, Tokens = C.TapsPerSecond, TapAt = t }
				player:SetAttribute("BooScore", 0)
			end
			if not player:GetAttribute("InBooBash") then
				player:SetAttribute("InBooBash", true)
			end
		end
		for player in scores do
			if not on[player] then
				leave(player)
			end
		end
	end
	board()
end
BooBashService._step = step

-- no rest, and a game that is on ends without prizes; with a player the ghosts come out after a second
function BooBashService.ForceStart(a: any, b: any): boolean
	local player = if a == BooBashService then b else a
	if not g.zone or (player and not g.mayPlay(player)) then
		return false
	end
	for other in scores do
		leave(other)
	end
	scores = {}
	readyAt = 0
	state:SetAttribute("ReadyAt", 0)
	local char, _, root = nil, nil, nil
	if player then
		char, _, root = g.parts(player)
	end
	if char and root then
		char:PivotTo(CFrame.new(g.zone.Center + Plan.Plaza + Vector3.new(0, 5, 0)) * CFrame.Angles(0, math.pi, 0)) -- facing the manor
		root.AssemblyLinearVelocity = Vector3.zero
		setPhase("Warn", 1)
	else
		setPhase("Idle", 0)
	end
	return true
end

function BooBashService:Init()
	if not C.Enabled or not g.find(C.ZoneId) then
		return
	end
	setBoard = g.board("BooBoard")
	state = Instance.new("Configuration")
	state.Name = "BooBashState"
	state:SetAttribute("Center", g.zone.Center)
	state:SetAttribute("Seed", 0)
	state:SetAttribute("StartAt", 0)
	state:SetAttribute("ReadyAt", 0)
	setPhase("Idle", 0)
	state.Parent = ReplicatedStorage
	Remotes.Event("BooHit").OnServerEvent:Connect(onHit)
	Players.PlayerRemoving:Connect(function(player)
		scores[player] = nil
	end)
end

function BooBashService:Start()
	while g.zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[BooBashService] step: " .. tostring(err))
		end
	end
end

return BooBashService
