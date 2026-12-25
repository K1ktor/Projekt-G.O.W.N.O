--!nonstrict
-- TowerService: the Fame Towers, an auto-battler (Config.Tower). Every player has their own tower: the base
-- upgrade "fametower" (BasePlan; entrance built by BaseBuilder), playable only by the owner, in their own base.
-- The player sends in ONE influencer. It fights random rivals floor after floor, HP carries over
-- (HealAfterWin comes back after every win) and the tower grows by one floor per win.
-- The server simulates each fight up front (Shared/TowerStats) and sends the hit list; the client
-- (UI/Tower + UI/TowerScene) only plays it back.
--
-- Everybody sees every tower at its real height: for each built tower there is a Configuration
-- ReplicatedStorage.FameTowers.<UserId> with the attributes RoofCF (CFrame: middle of the lobby roof, -Z = back of
-- the base), Owner (display name), Floors (the owner's record) and Live (floor being fought right now, or nil).
-- The clients draw the floors from it; the lobby screens ("TowerSign") are written here.
--
-- Saved in data.Tower (private, sent only through TowerState) + data.Stats.TowerBest:
--   Tokens (paid Continues not used yet), BoostRuns, Speed, Upgrades = {[key]=level}, PendingCrates = {crateId},
--   Run = { Uid, Id, Mutation, Copies, Floor, StartFloor, HP, FoeHP, Seed, Continues, Boosted, Sure, Lost, Cash, Fame }
-- Run is written before every fight, so after a disconnect (also right after a purchase) the climb can be resumed.
--
-- Remotes: TowerAction (see Shared/Remotes), TowerState = {
--   Phase = "Menu" | "Fight" | "Lost", Open = true? (show the window),
--   Meta = { Best, Checkpoint, Tokens, BoostRuns, Speed, Upgrades, Run = {Uid, Id, Mutation, Copies, Floor, Lost}? },
--   Fight = { Floor, Speed, Me, Foe, HP, FoeHP, Hits, Duration, Win }, Cleared = { Floor, Cash, Fame, Crate?, First }?,
--   Lost = { Floor, Restart, ContinuesLeft, FoeHP }, Summary = { Floors, Cash, Fame } }
-- API: GrantContinue(player), GrantBoost(player, runs), CanBuyContinue(player) -> boolean, IsClimbing(player) -> boolean,
--      FloorCleared: Signal(player, floor, first)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Vacations = require(ReplicatedStorage.Shared.Vacations)
local Signal = require(ReplicatedStorage.Shared.Signal)
local TowerStats = require(ReplicatedStorage.Shared.TowerStats)

local TowerService = {}
TowerService.FloorCleared = Signal.new()

local T = Config.Tower
local GREEN = Color3.fromRGB(90, 255, 120)
local RED = Color3.fromRGB(255, 90, 90)
local YELLOW = Color3.fromRGB(255, 214, 40)
local PINK = Color3.fromRGB(255, 90, 210)
local ACTIONS_PER_SECOND = 8

local UPGRADE = "fametower"
local PUBLISH_EVERY = 0.5 -- s: how often built / removed towers are looked for

local towersFolder: Folder
local towers: { [Player]: { Config: Configuration, Model: Model } } = {} -- towers standing right now
local fightId: { [Player]: number } = {} -- number of the fight being played; missing = not climbing
local fightCounter = 0
local actionLog: { [Player]: { T: number, N: number } } = {}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function strip(a: any, ...: any): ...any
	if a == TowerService then
		return ...
	end
	return a, ...
end

local function svc(name: string, fn: string, ...: any): (boolean, any)
	local s = Registry[name]
	if not s or type(s[fn]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fn], ...)
	if not ok then
		warn("[TowerService] " .. name .. "." .. fn .. " failed: " .. tostring(res))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function finite(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function count(v: any, max: number): number
	return if finite(v) then math.clamp(math.floor(v), 0, max) else 0
end

local function validRun(r: any): boolean
	return type(r) == "table"
		and type(r.Id) == "string"
		and Config.Influencers[r.Id] ~= nil
		and finite(r.Floor)
		and r.Floor >= 1
		and finite(r.Seed)
		and finite(r.HP)
		and finite(r.FoeHP)
end

-- player's data with a clean Tower table (nil until the save is loaded)
local cleaned: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local function towerData(player: Player): (any, any)
	local ok, data = svc("DataService", "Get", player)
	if not ok or type(data) ~= "table" then
		return nil, nil
	end
	if type(data.Tower) ~= "table" then
		data.Tower = {}
	end
	local t = data.Tower
	if not cleaned[t] then
		cleaned[t] = true
		t.Tokens = count(t.Tokens, 999)
		t.BoostRuns = count(t.BoostRuns, 999)
		t.Speed = if table.find(T.Speeds, t.Speed) then t.Speed else 1
		local ups = {}
		for _, u in T.Upgrades do
			ups[u.Key] = count(type(t.Upgrades) == "table" and t.Upgrades[u.Key], u.Max)
		end
		t.Upgrades = ups
		local crates = {}
		for _, id in if type(t.PendingCrates) == "table" then t.PendingCrates else {} do
			if Config.Crates[id] then
				table.insert(crates, id)
			end
		end
		t.PendingCrates = crates
		if t.Run ~= nil then
			if validRun(t.Run) then
				t.Run.Floor = math.floor(t.Run.Floor)
				t.Run.Continues = count(t.Run.Continues, T.MaxContinues)
				t.Run.StartFloor = math.max(1, count(t.Run.StartFloor, t.Run.Floor))
				t.Run.Cash = if finite(t.Run.Cash) then t.Run.Cash else 0
				t.Run.Fame = if finite(t.Run.Fame) then t.Run.Fame else 0
			else
				t.Run = nil
			end
		end
	end
	return t, data
end

local function best(data: any): number
	return count(data.Stats and data.Stats.TowerBest, 1e6)
end

-- the saved speed, or the fastest free one while the pass is missing (or not loaded yet)
local function speedOf(player: Player, t: any): number
	if t.Speed > T.FreeSpeed then
		local ok, has = svc("MonetizationService", "HasPass", player, T.SpeedPass)
		if not ok or has ~= true then
			return T.FreeSpeed
		end
	end
	return t.Speed
end

local function newSeed(): number
	return math.random(1, 2 ^ 30)
end

local function hasTower(player: Player): boolean
	local ok, level = svc("PlotService", "GetBaseLevel", player, UPGRADE)
	return ok and type(level) == "number" and level > 0
end

-- may this player climb right now? (own tower built + standing in their own base); tells them why not
local function canClimb(player: Player): boolean
	if not hasTower(player) then
		notify(player, "🗼 Build the Fame Tower in your base first!", RED)
		return false
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local ok, inside = false, false
	if root then
		ok, inside = svc("PlotService", "IsInPlot", player, root.Position)
	end
	if not ok or not inside then
		notify(player, "🗼 Go back to your base to climb your Fame Tower!", RED)
		return false
	end
	return true
end

----------------------------------------------------------------------
-- the towers in the world
----------------------------------------------------------------------
local onAction

local function towerModel(player: Player): Model?
	local ok, plot = svc("PlotService", "GetPlot", player)
	local tycoon = ok and plot and plot:FindFirstChild("Tycoon")
	local owned = tycoon and tycoon:FindFirstChild("Owned")
	return owned and owned:FindFirstChild("Base_" .. UPGRADE .. "_1")
end

local function removeTower(player: Player)
	local rec = towers[player]
	if rec then
		towers[player] = nil
		rec.Config:Destroy()
	end
end

-- shows the player's tower (and its height) to the whole server
local function publish(player: Player)
	local _, data = towerData(player)
	local model = data and player.Parent == Players and towerModel(player)
	if not model then
		removeTower(player)
		return
	end
	local rec = towers[player]
	if not rec or rec.Model ~= model then
		removeTower(player)
		local prompt = model:FindFirstChild("TowerPrompt", true)
		if prompt then
			prompt.Triggered:Connect(function(who: Player)
				if who == player then
					onAction(player, "Open")
				else
					notify(who, string.format("🗼 This is %s's Fame Tower! Build your own in your base.", player.DisplayName), YELLOW, 4)
				end
			end)
		end
		local conf = Instance.new("Configuration")
		conf.Name = tostring(player.UserId)
		conf:SetAttribute("RoofCF", model:GetAttribute("RoofCF"))
		conf:SetAttribute("Owner", player.DisplayName)
		rec = { Config = conf, Model = model }
		towers[player] = rec
	end
	local floors = best(data)
	local run = data.Tower.Run
	local live = if fightId[player] and run then run.Floor else nil
	local conf = rec.Config
	if conf.Parent and conf:GetAttribute("Floors") == floors and conf:GetAttribute("Live") == live then
		return
	end
	conf:SetAttribute("Floors", floors)
	conf:SetAttribute("Live", live)
	conf.Parent = towersFolder
	local screen = model:FindFirstChild("TowerSign")
	for _, gui in if screen then screen:GetChildren() else {} do
		local label = gui:FindFirstChildOfClass("TextLabel")
		if label then
			label.Text = string.format("%s\n🗼 FLOOR %d", string.upper(player.DisplayName), floors)
		end
	end
end

----------------------------------------------------------------------
-- state push
----------------------------------------------------------------------
local function send(player: Player, phase: string, extra: { [string]: any }?)
	local t, data = towerData(player)
	if not t or player.Parent ~= Players then
		return
	end
	local run = t.Run
	local state: any = {
		Phase = phase,
		Meta = {
			Best = best(data),
			Checkpoint = Config.TowerCheckpoint(best(data)),
			Tokens = t.Tokens,
			BoostRuns = t.BoostRuns,
			Speed = speedOf(player, t),
			Upgrades = table.clone(t.Upgrades),
			Run = if run then { Uid = run.Uid, Id = run.Id, Mutation = run.Mutation, Copies = run.Copies, Floor = run.Floor, Lost = run.Lost == true } else nil,
		},
	}
	for k, v in extra or {} do
		state[k] = v
	end
	publish(player) -- first, so the client has the tower before it plays the fight on it
	Remotes.Event("TowerState"):FireClient(player, state)
end

local function summary(run: any): any
	return { Floors = run.Floor - run.StartFloor, Cash = run.Cash, Fame = run.Fame }
end

local function sendLost(player: Player)
	local t, data = towerData(player)
	local run = t and t.Run
	if not run then
		return
	end
	send(player, "Lost", {
		Lost = {
			Floor = run.Floor,
			Restart = Config.TowerCheckpoint(best(data)),
			ContinuesLeft = math.max(0, T.MaxContinues - run.Continues),
			FoeHP = run.FoeHP,
		},
		Summary = summary(run),
	})
end

-- the menu; an unfinished climb shows up there through Meta.Run
local function sendIdle(player: Player, extra: { [string]: any }?)
	send(player, "Menu", extra)
end

----------------------------------------------------------------------
-- rewards
----------------------------------------------------------------------
local function flushCrates(player: Player, t: any)
	while #t.PendingCrates > 0 do
		local ok, placed = svc("CrateService", "DeliverToBase", player, { { CrateId = t.PendingCrates[1] } })
		if not ok or type(placed) ~= "number" or placed < 1 then
			return -- base and stash full: tried again later
		end
		table.remove(t.PendingCrates, 1)
	end
end

local function rewardFloor(player: Player, t: any, data: any, floor: number, speed: number): any
	local first = floor > best(data)
	local r = if first then T.Reward.First else T.Reward.Repeat
	local _, ips = svc("InfluencerService", "GetIncomePerSecond", player)
	ips = if finite(ips) then ips else 0
	local share = if first then 1 else math.min(1, T.FreeSpeed / speed)
	local cash = math.floor(math.max(r.Min * floor, ips * r.Seconds) * share)
	local fame = math.max(1, math.round((r.Fame + r.FamePerFloor * floor) * share))
	local crate: string? = nil
	data.Stats.TowerWins = count(data.Stats.TowerWins, 1e9) + 1
	if first then
		data.Stats.TowerBest = floor
		crate = T.Crates[floor]
		if crate then
			table.insert(t.PendingCrates, crate)
			flushCrates(player, t)
			if #t.PendingCrates > 0 then
				notify(player, "📦 Your base is full! The tower keeps your crate until there is space.", YELLOW, 5)
			end
		end
		if floor % T.AnnounceEvery == 0 then
			pcall(function()
				Remotes.Event("Announce"):FireAllClients(string.format("🗼 %s cleared floor %d of the Fame Tower!", player.Name, floor), PINK)
			end)
		end
	end
	svc("DataService", "AddCash", player, cash)
	svc("LevelService", "AddXP", player, fame)
	svc("DataService", "QueuePush", player)
	return { Floor = floor, Cash = cash, Fame = fame, Crate = crate, First = first }
end

----------------------------------------------------------------------
-- the climb
----------------------------------------------------------------------
local function runPower(run: any): number
	return (if run.Boosted then 1 + T.BoostPower else 1) * (1 + T.ContinuePower * run.Continues)
end

local startFight

local function finishFight(player: Player, id: number, result: any, speed: number)
	if fightId[player] ~= id then
		return -- left, or a newer fight is running
	end
	local t, data = towerData(player)
	local run = t and t.Run
	if not run or player.Parent ~= Players then
		fightId[player] = nil
		return
	end
	if not result.Win then
		fightId[player] = nil
		run.Lost = true
		run.HP = 0
		run.FoeHP = math.clamp(result.FoeHP, 0.01, 1)
		sendLost(player)
		return
	end
	local cleared = rewardFloor(player, t, data, run.Floor, speed)
	run.Cash += cleared.Cash
	run.Fame += cleared.Fame
	run.HP = math.min(1, result.HP + TowerStats.HealFraction(t.Upgrades))
	run.FoeHP = 1
	run.Sure = nil
	run.Floor += 1
	run.Seed = newSeed()
	TowerService.FloorCleared:Fire(player, cleared.Floor, cleared.First)
	startFight(player, cleared)
end

function startFight(player: Player, cleared: any?)
	local t = towerData(player)
	local run = t and t.Run
	if not run then
		return
	end
	local _, level = svc("LevelService", "GetLevel", player)
	local opts = { Level = if finite(level) then level else 1, Copies = run.Copies, Upgrades = t.Upgrades, Power = runPower(run) }
	local foe = TowerStats.Foe(run.Floor, run.Seed)
	local me, result
	-- a Continue always beats the floor it was used on (Sure): power goes up until the fight is won
	for attempt = 0, 60 do
		me = TowerStats.Fighter(run.Id, run.Mutation, opts)
		result = TowerStats.Simulate(me, foe, run.Seed + run.Continues * 7919, run.HP, run.FoeHP)
		if result.Win or not run.Sure then
			break
		end
		opts.Power *= 1.15
	end
	local speed = speedOf(player, t)
	fightCounter += 1
	local id = fightCounter
	fightId[player] = id
	send(player, "Fight", {
		Fight = {
			Floor = run.Floor,
			Speed = speed,
			Me = me,
			Foe = foe,
			HP = run.HP,
			FoeHP = run.FoeHP,
			Hits = result.Hits,
			Duration = result.Duration,
			Win = result.Win,
		},
		Cleared = cleared,
	})
	task.delay((T.IntroSeconds + result.Duration + T.OutroSeconds) / speed, finishFight, player, id, result, speed)
end

local function startRun(player: Player, uid: any, fromOne: any)
	if fightId[player] then
		return
	end
	local t, data = towerData(player)
	if not t then
		return
	end
	local rec = type(uid) == "string" and data.Influencers[uid]
	if not rec or not Config.Influencers[rec.Id] then
		notify(player, "Pick an influencer you own!", RED)
		sendIdle(player, { Open = true })
		return
	end
	if Vacations.IsAway(data, uid, os.time()) then
		notify(player, "They are on vacation! Pick somebody else.", RED)
		sendIdle(player, { Open = true })
		return
	end
	if not canClimb(player) then
		return
	end
	flushCrates(player, t)
	local floor = if fromOne == true then 1 else Config.TowerCheckpoint(best(data))
	local boosted = t.BoostRuns > 0
	if boosted then
		t.BoostRuns -= 1
	end
	t.Run = {
		Uid = uid,
		Id = rec.Id,
		Mutation = rec.Mutation or "Normal",
		Copies = Config.SanitizeCopies(rec.Copies),
		Floor = floor,
		StartFloor = floor,
		HP = 1,
		FoeHP = 1,
		Seed = newSeed(),
		Continues = 0,
		Boosted = boosted,
		Cash = 0,
		Fame = 0,
	}
	startFight(player)
end

-- uses one paid Continue on the climb that was just lost
local function useContinue(player: Player): boolean
	local t = towerData(player)
	local run = t and t.Run
	if not run or not run.Lost or fightId[player] or t.Tokens < 1 or run.Continues >= T.MaxContinues or not hasTower(player) then
		return false
	end
	t.Tokens -= 1
	run.Continues += 1
	run.Lost = nil
	run.Sure = true
	run.HP = 1
	startFight(player)
	return true
end

local function resume(player: Player)
	local t = towerData(player)
	local run = t and t.Run
	if not run or fightId[player] then
		return
	end
	if run.Lost then
		sendLost(player)
	elseif canClimb(player) then
		startFight(player)
	end
end

local function leave(player: Player)
	local t = towerData(player)
	if not t then
		return
	end
	fightId[player] = nil
	local run = t.Run
	t.Run = nil
	sendIdle(player, if run then { Summary = summary(run) } else nil)
end

local function buyUpgrade(player: Player, key: any)
	local t = towerData(player)
	if not t or type(key) ~= "string" or t.Upgrades[key] == nil then
		return
	end
	local cost = Config.TowerUpgradeCost(key, t.Upgrades[key])
	if not cost then
		return
	end
	local ok, paid = svc("DataService", "SpendCash", player, cost)
	if not ok or not paid then
		notify(player, "Not enough cash!", RED)
		return
	end
	t.Upgrades[key] += 1
	svc("DataService", "QueuePush", player)
	-- same screen, new numbers
	if t.Run and t.Run.Lost then
		sendLost(player)
	elseif not fightId[player] then
		sendIdle(player)
	end
end

----------------------------------------------------------------------
-- remote
----------------------------------------------------------------------
function onAction(player: Player, action: any, a: any, b: any)
	local now = os.clock()
	local log = actionLog[player]
	if not log or now - log.T > 1 then
		log = { T = now, N = 0 }
		actionLog[player] = log
	end
	log.N += 1
	if log.N > ACTIONS_PER_SECOND then
		return
	end
	if action == "Open" then
		if not fightId[player] and hasTower(player) then
			sendIdle(player, { Open = true })
		end
	elseif action == "Start" then
		startRun(player, a, b)
	elseif action == "Resume" then
		resume(player)
	elseif action == "Continue" then
		useContinue(player)
	elseif action == "Leave" then
		leave(player)
	elseif action == "Upgrade" then
		buyUpgrade(player, a)
	elseif action == "Speed" then
		local t = towerData(player)
		if t and table.find(T.Speeds, a) then
			t.Speed = a -- from the next floor on; speedOf() checks the pass
		end
	end
end

----------------------------------------------------------------------
-- purchases (called by MonetizationService while it processes a receipt)
----------------------------------------------------------------------
function TowerService.CanBuyContinue(...: any): boolean
	local player = strip(...)
	local t = towerData(player)
	local run = t and t.Run
	return run ~= nil and hasTower(player) and run.Lost == true and run.Continues < T.MaxContinues and t.Tokens < 1
end

-- The token is saved together with the receipt. If the player closed the screen or left in the
-- meantime it simply waits for the next knockout.
function TowerService.GrantContinue(...: any)
	local player = strip(...)
	local t = towerData(player)
	assert(t, "tower data not loaded")
	t.Tokens += 1
	local ok, used = pcall(useContinue, player)
	if not ok then
		warn("[TowerService] continue failed: " .. tostring(used))
	end
	if not ok or not used then
		notify(player, "❤️ Continue saved! Use it the next time you get knocked out.", GREEN, 6)
		if t.Run and t.Run.Lost then
			sendLost(player)
		end
	end
end

function TowerService.GrantBoost(...: any)
	local player, runs = strip(...)
	local t = towerData(player)
	assert(t, "tower data not loaded")
	t.BoostRuns += math.max(1, math.floor(tonumber(runs) or 1))
	notify(player, string.format("⚡ Power Boost ready for your next %d tower runs!", t.BoostRuns), GREEN, 5)
	if t.Run and t.Run.Lost then
		sendLost(player)
	elseif not fightId[player] then
		sendIdle(player)
	end
end

function TowerService.IsClimbing(...: any): boolean
	local player = strip(...)
	return fightId[player] ~= nil
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
-- a rebirth clears the base: stop a climb whose tower is gone (the run itself is kept)
local function stopHomeless(player: Player)
	if fightId[player] and not hasTower(player) then
		fightId[player] = nil
		sendIdle(player)
	end
end

function TowerService:Init()
	local folder = Instance.new("Folder")
	folder.Name = "FameTowers"
	folder.Parent = ReplicatedStorage
	towersFolder = folder
	Remotes.Event("TowerAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		fightId[player] = nil
		actionLog[player] = nil
		removeTower(player)
	end)
end

function TowerService:Start()
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(function()
					stopHomeless(player)
					publish(player)
				end)
				if not ok then
					warn("[TowerService] tower update failed: " .. tostring(err))
				end
			end
			task.wait(PUBLISH_EVERY)
		end
	end)
end

return TowerService
