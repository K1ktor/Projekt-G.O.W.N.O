--!nonstrict
-- TowerService: the Fame Tower, an auto-battler in the park south of the boulevard (Config.Tower).
-- The player sends in ONE influencer. It fights random rivals floor after floor, HP carries over
-- (HealAfterWin comes back after every win) and the tower grows by one floor per win.
-- The server simulates each fight up front (Shared/TowerStats) and sends the hit list; the client
-- (UI/Tower + UI/TowerScene) only plays it back, so every player sees their own tower.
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
		t.Speed = if t.Speed == 2 then 2 else 1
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

local function newSeed(): number
	return math.random(1, 2 ^ 30)
end

local function nearTower(player: Player): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local d = root.Position - T.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude <= T.StartRange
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
			Speed = t.Speed,
			Upgrades = table.clone(t.Upgrades),
			Run = if run then { Uid = run.Uid, Id = run.Id, Mutation = run.Mutation, Copies = run.Copies, Floor = run.Floor, Lost = run.Lost == true } else nil,
		},
	}
	for k, v in extra or {} do
		state[k] = v
	end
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

local function rewardFloor(player: Player, t: any, data: any, floor: number): any
	local first = floor > best(data)
	local r = if first then T.Reward.First else T.Reward.Repeat
	local _, ips = svc("InfluencerService", "GetIncomePerSecond", player)
	ips = if finite(ips) then ips else 0
	local cash = math.floor(math.max(r.Min * floor, ips * r.Seconds))
	local fame = r.Fame + r.FamePerFloor * floor
	local crate: string? = nil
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

local function finishFight(player: Player, id: number, result: any)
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
	local cleared = rewardFloor(player, t, data, run.Floor)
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
	fightCounter += 1
	local id = fightCounter
	fightId[player] = id
	send(player, "Fight", {
		Fight = {
			Floor = run.Floor,
			Speed = t.Speed,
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
	task.delay(T.IntroSeconds + result.Duration / t.Speed + T.OutroSeconds, finishFight, player, id, result)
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
	if not nearTower(player) then
		notify(player, "🗼 Go to the Fame Tower to start climbing!", RED)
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
	if not run or not run.Lost or fightId[player] or t.Tokens < 1 or run.Continues >= T.MaxContinues then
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
	elseif not nearTower(player) then
		notify(player, "🗼 Go to the Fame Tower to keep climbing!", RED)
	else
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
local function onAction(player: Player, action: any, a: any, b: any)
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
		if not fightId[player] then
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
		if t then
			t.Speed = if a == 2 then 2 else 1 -- from the next floor on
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
	return run ~= nil and run.Lost == true and run.Continues < T.MaxContinues and t.Tokens < 1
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
-- the entrance (the floors above it are drawn by each client: UI/TowerScene)
----------------------------------------------------------------------
local DARK = Color3.fromRGB(26, 24, 44)
local METAL = Color3.fromRGB(58, 54, 88)
local CYAN = Color3.fromRGB(0, 235, 255)

local function buildEntrance()
	local old = workspace:FindFirstChild("FameTower")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "FameTower"
	local origin = CFrame.new(T.Position) -- local +Z faces the boulevard
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, solid: boolean?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.CFrame = origin * cf
		p.Color = color
		p.Material = material
		p.CanCollide = solid == true
		p.CanTouch = false
		p.CanQuery = solid == true
		p.CastShadow = material ~= Enum.Material.Neon
		p.Parent = model
		return p
	end
	local function disc(name: string, y: number, height: number, diameter: number, color: Color3, material: Enum.Material, solid: boolean?): Part
		local p = part(name, Vector3.new(height, diameter, diameter), CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2), color, material, solid)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- walkway from the boulevard + round steps
	part("Walkway", Vector3.new(18, 0.6, 46), CFrame.new(0, 0.15, 48), METAL, Enum.Material.Slate, true)
	for _, sx in { -1, 1 } do
		part("WalkwayGlow", Vector3.new(0.5, 0.7, 46), CFrame.new(sx * 9.2, 0.15, 48), PINK, Enum.Material.Neon)
	end
	disc("Step1", 0.4, 0.8, 58, METAL, Enum.Material.Slate, true)
	disc("Step1Glow", 0.42, 0.5, 59, PINK, Enum.Material.Neon)
	disc("Step2", 1.1, 1, 48, DARK, Enum.Material.Metal, true)
	disc("Step2Glow", 1.2, 0.5, 48.8, CYAN, Enum.Material.Neon)
	-- lobby
	disc("Lobby", 8.3, 13.4, 34, DARK, Enum.Material.Metal, true)
	disc("LobbyBand", 12.6, 0.7, 34.8, PINK, Enum.Material.Neon)
	disc("LobbyRoof", 15.4, 1.2, 40, METAL, Enum.Material.Metal, true)
	disc("LobbyRoofGlow", 15.4, 0.6, 41, CYAN, Enum.Material.Neon)
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		part("Column", Vector3.new(2.2, 13.4, 2.2), CFrame.new(math.sin(a) * 18.2, 8.3, math.cos(a) * 18.2) * CFrame.Angles(0, a, 0), METAL, Enum.Material.Metal, true)
		part("ColumnGlow", Vector3.new(0.5, 11, 0.4), CFrame.new(math.sin(a) * 19.4, 8.3, math.cos(a) * 19.4) * CFrame.Angles(0, a, 0), if i % 2 == 0 then CYAN else PINK, Enum.Material.Neon)
	end
	-- door
	part("DoorFrame", Vector3.new(11, 10, 1.6), CFrame.new(0, 6.6, 17), METAL, Enum.Material.Metal, true)
	local door = part("Door", Vector3.new(8.6, 8.6, 0.5), CFrame.new(0, 5.9, 18), PINK, Enum.Material.Neon)
	door.Transparency = 0.25
	-- sign above the lobby roof edge
	local sign = part("Sign", Vector3.new(26, 5, 1), CFrame.new(0, 18.8, 19), Color3.fromRGB(18, 12, 34), Enum.Material.Metal)
	part("SignGlow", Vector3.new(26.8, 5.8, 0.6), CFrame.new(0, 18.8, 18.8), PINK, Enum.Material.Neon)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0
	sg.MaxDistance = 600
	sg.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "🗼 FAME TOWER"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = sg

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TowerPrompt"
	prompt.ObjectText = "Fame Tower"
	prompt.ActionText = "Send an influencer"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player: Player)
		onAction(player, "Open")
	end)
	model.Parent = workspace
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
function TowerService:Init()
	Remotes.Event("TowerAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		fightId[player] = nil
		actionLog[player] = nil
	end)
end

function TowerService:Start()
	local ok, err = pcall(buildEntrance)
	if not ok then
		warn("[TowerService] entrance failed: " .. tostring(err))
	end
end

return TowerService
