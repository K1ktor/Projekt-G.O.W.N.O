-- StarHopService: the Cheese Moon mini-game. Step on START, hop from pad to pad in low gravity and fly through as
-- many stars as you can. Everybody has their own stars, clock and break, so any number of players can hop at once.
-- The bounce and the low gravity are done by the client that owns the character (UI/StarHop); the server only
-- follows the body and counts the stars it passes.
-- Geometry and rules: Shared/StarHopPlan, numbers: Config.StarHop, the crater: IslandDecor/CheeseMoonDecor.
--
-- State for clients: ReplicatedStorage.StarHopState (Configuration), attribute Center.
-- Player attributes: InStarHop (server time when the run ends; nobody can hit you, no cars), StarHopMask ("0101..",
--   1 = taken), StarHopReadyAt (server time when they may start again).
-- API: ForceStart(player) -> boolean (dev console: no break, a new run at once)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local Plan = require(ReplicatedStorage.Shared.StarHopPlan)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local StarHopService = {}

local C = Config.StarHop
local TICK = 0.1
local JUMP = 45 -- studs in one tick: that was a teleport (a bounce is at most 80 studs/s, lag bunches a few ticks)
local GREEN = Color3.fromRGB(90, 230, 110)
local GOLD = Color3.fromRGB(255, 215, 80)
local RED = Color3.fromRGB(255, 90, 90)

local g = IslandGame.new("StarHopService", "⭐", GOLD)

type Run = { EndsAt: number, At: Vector3, Taken: { [number]: boolean }, Count: number }

local state: Configuration
local setBoard: (string) -> ()
local runs: { [Player]: Run } = {}
local readyAt: { [Player]: number } = {}

local function mask(run: Run): string
	local out = {}
	for i in Plan.Stars do
		out[i] = if run.Taken[i] then "1" else "0"
	end
	return table.concat(out)
end

local function stop(player: Player)
	runs[player] = nil
	player:SetAttribute("InStarHop", nil)
	player:SetAttribute("StarHopMask", nil)
end

local function rest(player: Player)
	readyAt[player] = g.now() + C.RestSeconds
	player:SetAttribute("StarHopReadyAt", readyAt[player])
end

local function finish(player: Player, run: Run)
	stop(player)
	if run.Count == 0 then
		g.notify(player, "No stars this time! Step on START to try again.")
		return
	end
	rest(player)
	local at = g.zone.Center + Plan.Drop + Vector3.new(math.random(-16, 16), 0, math.random(-3, 3))
	local got = g.prize(player, Plan.Prize(run.Count), run.Count, at, C.FamePerStar, "starhop", C.OwnerSeconds)
	g.notify(player, ("%d of %d stars! Your prize at START: %s"):format(run.Count, #Plan.Stars, got), GREEN)
	Sounds.PlayAt("CrateReady", at)
end

local function tryStart(player: Player, hum: Humanoid, pos: Vector3)
	if hum.SeatPart or g.call("CombatService", "IsKnocked", player) == true or player:GetAttribute("InDomainClash") == true then
		return
	end
	local left = (readyAt[player] or 0) - g.now()
	if left > 0 then
		g.nag(player, ("Catch your breath! You can hop again in %d s."):format(math.ceil(left)))
		return
	end
	if g.handsFull(player) then
		g.nag(player, "Your hands are full! Bring your loot home first.")
		return
	end
	if not g.mayPlay(player) then
		g.nag(player, ("You need level %d for this island!"):format(g.zone.MinLevel))
		return
	end
	local run: Run = { EndsAt = g.now() + C.Seconds, At = pos, Taken = {}, Count = 0 }
	runs[player] = run
	player:SetAttribute("StarHopMask", mask(run))
	player:SetAttribute("InStarHop", run.EndsAt)
	Sounds.PlayAt("JumpLaunch", g.zone.Center + Plan.Start)
end

local function stepPlayer(player: Player, t: number)
	local _, hum, root = g.parts(player)
	local run = runs[player]
	if not hum or not root or not g.onIsland(root.Position) then
		if run then
			if run.Count > 0 then
				rest(player) -- giving up is no way around the break
			end
			stop(player)
		end
		return
	end
	local pos = root.Position - g.zone.Center
	if not run then
		if Plan.OnStart(pos) then
			tryStart(player, hum, pos)
		end
		return
	end
	if (pos - run.At).Magnitude > JUMP or hum.SeatPart then
		if run.Count > 0 then
			rest(player)
		end
		stop(player)
		g.notify(player, "Your star hop is over: no teleports and no cars!", RED)
		return
	end
	if g.handsFull(player) then -- nobody can hit a hopper, so no loot during a run
		if run.Count > 0 then
			rest(player)
		end
		stop(player)
		g.notify(player, "Your star hop is over: your hands are full!", RED)
		return
	end
	local found = false
	for i, star in Plan.Stars do
		if not run.Taken[i] and Plan.Passed(run.At, pos, star) then
			run.Taken[i] = true
			run.Count += 1
			found = true
		end
	end
	run.At = pos
	if found then
		player:SetAttribute("StarHopMask", mask(run))
	end
	if t >= run.EndsAt or run.Count >= #Plan.Stars then
		finish(player, run)
	end
end

local function step()
	local t = g.now()
	for _, player in Players:GetPlayers() do
		stepPlayer(player, t)
	end
end
StarHopService._step = step -- for tests/star_hop_test

function StarHopService.ForceStart(a: any, b: any): boolean
	local player = if a == StarHopService then b else a
	if not g.zone or not g.mayPlay(player) then
		return false
	end
	local char, _, root = g.parts(player)
	if not char or not root then
		return false
	end
	stop(player)
	readyAt[player] = nil
	player:SetAttribute("StarHopReadyAt", nil)
	-- standing on START starts the run
	char:PivotTo(CFrame.new(g.zone.Center + Plan.Start + Vector3.new(0, 5, 0)) * CFrame.Angles(0, math.pi, 0))
	root.AssemblyLinearVelocity = Vector3.zero
	return true
end

function StarHopService:Init()
	if not C.Enabled or not g.find(C.ZoneId) then
		return
	end
	setBoard = g.board("HopBoard")
	setBoard(("⭐ STAR HOP ⭐\nSTEP ON START, BOUNCE FROM PAD TO PAD\nFLY THROUGH THE STARS! %d SECONDS"):format(C.Seconds))
	state = Instance.new("Configuration")
	state.Name = "StarHopState"
	state:SetAttribute("Center", g.zone.Center)
	state.Parent = ReplicatedStorage
	Players.PlayerRemoving:Connect(function(player)
		runs[player] = nil
		readyAt[player] = nil
	end)
end

function StarHopService:Start()
	while g.zone do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[StarHopService] step: " .. tostring(err))
		end
	end
end

return StarHopService
