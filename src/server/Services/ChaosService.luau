-- ChaosService: chaos minutes. Every few minutes one random silly rule for everybody (Shared/Chaos: list, numbers, maths).
--   * Workspace attributes for clients: ChaosId (nil = calm), ChaosEndsAt (server time), ChaosWho (UserId, Clone Day).
--   * Player attribute ChaosLook = takes part right now, checked 5 times a second. Mini-games, races, the boss, loot, cars,
--     weapons, other people's bases (a thief must look like a thief) and the tutorial switch it off by themselves.
--   * Nothing about the real characters is changed here or on the clients, so there is nothing to give back.
--   * One big event at a time: doesn't start close to the boss, Crown Clash, a live event, the volcano, a concert or the
--     New Year show, and stops at once when one of them begins. They don't have to know about it.
-- API: ForceStart(id?) -> boolean (dev console: at once, whatever is going on), Stop()
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Chaos = require(ReplicatedStorage.Shared.Chaos)
local IslandGame = require(script.Parent.Parent.IslandGame)

local ChaosService = {}

local TICK = 0.2
local ROOM = 10 -- s of calm between a chaos minute and the next big event
local GROUP = "ChaosStandIn"

local g = IslandGame.new("ChaosService", "🌀", Color3.fromRGB(210, 80, 230))
local current: Chaos.Rule? = nil
local endsAt = 0
local forced = false
local nextAt = math.huge
local bag: { Chaos.Rule } = {} -- rules left until every one had its turn
local last: Chaos.Rule? = nil
local health: { [Player]: number } = {}
local hitAt: { [Player]: number } = {}

local function takesPart(player: Player): boolean
	local _, hum, root = g.parts(player)
	if not hum or not root then
		health[player] = nil
		return false
	end
	local now = g.now()
	if hum.Health < (health[player] or 0) - 0.5 then
		hitAt[player] = now
	end
	health[player] = hum.Health
	if now - (hitAt[player] or -math.huge) < Chaos.HitRest or root.Anchored or not Chaos.CanLook(player) then
		return false
	end
	if g.handsFull(player) or g.call("CombatService", "IsKnocked", player) == true or g.call("RewardService", "GetTutorialStep", player) ~= nil then
		return false
	end
	local plots = Registry.PlotService
	local _, owner = plots.GetPlotAt(root.Position)
	return owner == nil or owner == player or plots.IsHome(player, root.Position) == true
end

local function takers(): { Player }
	local out = {}
	for _, player in Players:GetPlayers() do
		if takesPart(player) then
			table.insert(out, player)
		end
	end
	return out
end

-- another big event is on, or starts within `ahead` seconds
local function serverBusy(ahead: number): boolean
	local now = os.time()
	if workspace:GetAttribute("BossActive") or workspace:GetAttribute("ConcertActive") then
		return true
	end
	if (tonumber(workspace:GetAttribute("CrownEndsAt")) or 0) > now or (tonumber(workspace:GetAttribute("LiveEventEndAt")) or 0) > now then
		return true
	end
	if g.call("NewYearService", "Busy", ahead) then
		return true
	end
	local volcano = ReplicatedStorage:FindFirstChild("VolcanoState")
	if volcano and volcano:GetAttribute("Phase") ~= "Idle" then
		return true
	end
	if ahead > 0 then
		local crownIn = (tonumber(workspace:GetAttribute("CrownNextAt")) or 0) - now
		if crownIn >= 0 and crownIn <= ahead + Config.CrownClash.Warning then
			return true
		end
		local boss = ReplicatedStorage:FindFirstChild("BossState")
		local bossAt = boss and tonumber(boss:GetAttribute("NextAt"))
		if bossAt and bossAt - g.now() <= ahead then
			return true
		end
	end
	return false
end

local function setLooks(on: { [Player]: boolean })
	for _, player in Players:GetPlayers() do
		local look = on[player]
		if player:GetAttribute("ChaosLook") ~= look then
			player:SetAttribute("ChaosLook", look)
		end
	end
end

local function updateLooks()
	local on = {}
	for _, player in takers() do
		on[player] = true
	end
	setLooks(on)
end

local function stop()
	current, forced = nil, false
	nextAt = g.now() + math.random(Chaos.PauseMin, Chaos.PauseMax)
	workspace:SetAttribute("ChaosId", nil)
	workspace:SetAttribute("ChaosEndsAt", nil)
	workspace:SetAttribute("ChaosWho", nil)
	setLooks({})
end

local function start(rule: Chaos.Rule, who: { Player })
	current, last = rule, rule
	endsAt = g.now() + Chaos.Seconds
	workspace:SetAttribute("ChaosId", nil) -- the same rule again (dev console) is a new one for the clients
	workspace:SetAttribute("ChaosEndsAt", endsAt)
	workspace:SetAttribute("ChaosWho", if rule.Id == "clones" and #who > 0 then who[math.random(1, #who)].UserId else nil)
	updateLooks()
	workspace:SetAttribute("ChaosId", rule.Id) -- last: clients read the others when it changes
end

-- every rule once in random order, never the same one twice in a row
local function pick(players: number): Chaos.Rule?
	for _ = 1, 2 do
		for i = #bag, 1, -1 do
			local rule = bag[i]
			if rule ~= last and players >= (rule.MinPlayers or 1) then
				table.remove(bag, i)
				return rule
			end
		end
		bag = table.clone(Chaos.List)
		for i = #bag, 2, -1 do
			local j = math.random(1, i)
			bag[i], bag[j] = bag[j], bag[i]
		end
	end
	return nil
end

local function step()
	local now = g.now()
	if current then
		if now >= endsAt or (not forced and serverBusy(0)) then
			stop()
		else
			updateLooks()
		end
	elseif now >= nextAt then
		local who = takers()
		local rule = if #who > 0 and not serverBusy(Chaos.Seconds + ROOM) then pick(#who) else nil
		if rule then
			start(rule, who)
		else
			nextAt = now + Chaos.Retry
		end
	end
end
ChaosService._step = step -- for tests/chaos_test

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
function ChaosService.ForceStart(a: any, b: any): boolean
	local id = if a == ChaosService then b else a
	local who = takers()
	local rule = if id == nil then pick(#who) else Chaos.ById[id]
	if not rule then
		return false
	end
	forced = true
	start(rule, who)
	return true
end

function ChaosService.Stop()
	if current then
		stop()
	end
end

function ChaosService:Init()
	Players.PlayerRemoving:Connect(function(player: Player)
		health[player], hitAt[player] = nil, nil
	end)
end

function ChaosService:Start()
	nextAt = g.now() + Chaos.First
	-- the clients' stand-ins are in this group: they never push anybody
	pcall(function()
		PhysicsService:RegisterCollisionGroup(GROUP)
	end)
	for _, other in PhysicsService:GetRegisteredCollisionGroups() do
		PhysicsService:CollisionGroupSetCollidable(GROUP, other.name, false)
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[ChaosService] step: " .. tostring(err))
		end
	end
end

return ChaosService
