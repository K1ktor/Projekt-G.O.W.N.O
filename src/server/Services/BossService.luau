-- BossService: the server bosses. One of them lands on the sky platform south of the hub and everybody fights him together
-- with the weapons they own. This file is the event: who fights, health, timing, prizes. What a boss does (attacks, when hits
-- count) is in server/Bosses/<Name>, what it looks like in client/Bosses/<Name>. They take turns.
--   crab   = KING CRABARAZZI, stands in the middle, hit him any time (Config.Boss, Shared/BossPlan)
--   washer = BARON SPINCYCLE, jumps around, only bleeds after he has choked on socks (Config.BossWasher, Shared/WasherPlan)
--
-- Idle -> Warn (announced, sign and HUD count down) -> Fight -> Down (beaten) or Gone (time is up) -> Idle.
-- * Health is a share (1 -> 0): a hit takes points / (HealthPerPlayer * people active now), so joining, leaving and
--   idling never break the balance. Points: BossPlan.HitValue.
-- * Attacks (BossAttack to all clients) knock people over, nobody loses health or loot. People with loot in
--   their hands or in a car are not in the fight: attacks skip them and their hits don't count.
-- * People in the fight can't hit each other (player attribute InBossFight, read by CombatService).
-- * Bases, cars and the rest of the map are out of reach: everything happens on the platform.
-- * Never during a Crown Clash, a volcano eruption, a live event, a concert or the New Year show; those wait for workspace attribute BossActive.
-- * Prizes by own points: Config.Boss.Prizes, crates land on the platform for their owner.
--
-- State for clients: ReplicatedStorage.BossState attributes Boss (id, also the next one while Idle), Phase, StartAt (of the phase),
-- EndsAt, NextAt (server time), Health, Yaw, Rage, Fighters, Winners + what the boss itself adds.
-- Player attributes: InBossFight, BossShare (own points / ShareUnit).
-- API: ForceStart(player?, bossId?) -> boolean (at once, also during a fight; the player is put on the platform)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Plan = require(ReplicatedStorage.Shared.BossPlan)
local IslandGame = require(script.Parent.Parent.IslandGame)

local BossService = {}

local B = Config.Boss
local TICK = 0.1
local STAND = 3 -- root over the feet
local CORAL = Color3.fromRGB(255, 110, 120)
local GREEN = Color3.fromRGB(90, 230, 110)

local g = IslandGame.new("BossService", "👑", CORAL)
type Todo = { At: number, Run: () -> () }

local state: Configuration
local setSign: (string) -> () = function() end
local phase = "Idle"
local nextAt = math.huge
local endsAt = 0
local health = 1
local todo: { Todo } = {} -- what happens later in this fight
local order = { "crab", "washer" }
local bosses: { [string]: any } = {}
local boss: any -- who fights now, or comes next
local center = Plan.FloorCenter -- where he stands
local giants: { any } = {}
local lastSeen = 0 -- somebody was in the fight
local landed = false
local fighters: { [Player]: number } = {} -- since when
local points: { [Player]: number } = {}
local lastHit: { [Player]: number } = {}
local lastActive: { [Player]: number } = {}
local lastJoin: { [Player]: number } = {}

local function setPhase(p: string, now: number)
	phase = p
	state:SetAttribute("StartAt", now)
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("Phase", p)
	workspace:SetAttribute("BossActive", if p == "Idle" then nil else true)
end

local function announce(text: string)
	Remotes.Event("Announce"):FireAllClients(text, CORAL)
end

local function count(map: { [any]: any }): number
	local n = 0
	for _ in map do
		n += 1
	end
	return n
end

----------------------------------------------------------------------
-- Who is in the fight
----------------------------------------------------------------------
local function fighterRoot(player: Player): BasePart?
	local _, hum, root = g.parts(player)
	if not hum or not root or hum.SeatPart or not Plan.Inside(root.Position) or player:GetAttribute("InDomainClash") or g.handsFull(player) then
		return nil
	end
	return root
end

local function leave(player: Player)
	fighters[player] = nil
	if boss.Leave then
		boss.Leave(player)
	end
	player:SetAttribute("InBossFight", nil)
end

local function updateFighters(now: number)
	for _, player in Players:GetPlayers() do
		local root = if phase == "Fight" then fighterRoot(player) else nil
		if root and not fighters[player] then
			g.call("MountService", "Dismount", player)
			fighters[player] = now
			player:SetAttribute("InBossFight", true)
		elseif not root and fighters[player] then
			leave(player)
		end
	end
	if next(fighters) then
		lastSeen = now
	end
	state:SetAttribute("Fighters", count(fighters))
end

-- people who did something lately or just came
local function activeCount(now: number): number
	local n = 0
	for player, since in fighters do
		if now - math.max(lastActive[player] or 0, since) < B.ActiveSeconds then
			n += 1
		end
	end
	return math.max(1, n)
end

local function knock(player: Player, text: string): boolean
	local hit = g.call("CombatService", "Knock", player, nil, 1) == true
	if hit then
		g.nag(player, text)
	end
	return hit
end

----------------------------------------------------------------------
-- His body: a ring of targets (DummyService giants)
----------------------------------------------------------------------
local function award(player: Player, value: number)
	lastActive[player] = g.now()
	points[player] = (points[player] or 0) + value
	player:SetAttribute("BossShare", math.floor(points[player] / boss.ShareUnit * 100) / 100)
end

local function onHit(player: Player, damage: number): boolean
	local now = g.now()
	if phase ~= "Fight" or not fighters[player] or not fighterRoot(player) then
		return false
	end
	local char = player.Character :: Model
	local tool = char:FindFirstChildOfClass("Tool")
	local weapon = tool and Config.Weapons[tostring(tool:GetAttribute("WeaponId"))]
	local cooldown = if weapon then weapon.Cooldown else 0.5
	local since = now - (lastHit[player] or -math.huge)
	if since < 0.05 then
		return false -- the same blast on the next target
	end
	lastHit[player] = now
	-- the boss says what this hit is worth: for the prize, and for his health
	local forPrize, forHealth = boss.Hit(player, Plan.HitValue(since, cooldown, damage), now)
	award(player, forPrize)
	health = math.max(0, health - forHealth / (boss.HealthPerPlayer * activeCount(now)))
	return true
end

local function buildBody()
	local n = boss.Segments
	local width = 2 * boss.Body * math.tan(math.pi / n) + 0.2
	for i = 1, n do
		local model = Instance.new("Model")
		local turn = CFrame.Angles(0, i / n * math.pi * 2, 0)
		local parts = {}
		local function part(name: string, size: Vector3, cf: CFrame, solid: boolean): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = CFrame.new(center) * turn * cf
			p.Anchored = true
			p.Transparency = 1
			p.CastShadow = false
			p.CanTouch = false
			p.CanCollide = solid
			p.CanQuery = solid
			p.Parent = model
			table.insert(parts, { p, turn * cf })
			return p
		end
		-- the root floats just in front of the body, so weapons can see it
		local root = part("Root", Vector3.new(1, 1, 1), CFrame.new(0, Plan.RootHeight, -boss.Body - 0.6), false)
		part("Body", Vector3.new(width, boss.BodyHeight, 6), CFrame.new(0, boss.BodyHeight / 2, -boss.Body + 3), true)
		model.PrimaryPart = root
		local giant = { Model = model, Root = root, Down = false, OnHit = onHit, Parts = parts }
		table.insert(giants, giant)
		g.call("DummyService", "AddGiant", giant)
	end
end

local function removeBody()
	giants = {}
	g.call("DummyService", "ClearGiants")
end

local function flatDist(a: Vector3, b: Vector3): number
	return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

-- he lands: whoever stands there is moved to the edge of his shadow. Later the same for somebody who jumped in from above:
-- he is hollow and there is no way out.
local function clearSpace(reach: number)
	for _, player in Players:GetPlayers() do
		local char, hum, root = g.parts(player)
		if char and hum and root and not hum.SeatPart and Plan.Inside(root.Position) and flatDist(root.Position, center) < reach then
			local d = root.Position - center
			local a = math.atan2(d.X, d.Z)
			local away = center + Vector3.new(math.sin(a), 0, math.cos(a)) * (boss.Body + 9)
			if Plan.Dist(away) > Plan.Radius - 3 then -- he stands near the rail: to the middle of the platform instead
				away = center + (Plan.FloorCenter - center).Unit * (boss.Body + 9)
			end
			char:PivotTo(CFrame.new(away + Vector3.new(0, STAND + 1, 0)))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

-- he jumped somewhere else
local function moveBody(to: Vector3)
	center = to
	state:SetAttribute("At", to)
	for _, giant in giants do
		for _, p in giant.Parts do
			p[1].CFrame = CFrame.new(to) * p[2]
		end
		giant.Home = giant.Root.CFrame
	end
	clearSpace(boss.Body + 4)
end

----------------------------------------------------------------------
-- What the boss modules may use: server/Bosses/<Name> = function(fight) -> boss
-- boss = { Id, Icon, Name, Color, Body, BodyHeight, Segments, HealthPerPlayer, ShareUnit, FightSeconds, GoneText,
--   Reset(), Begin(now), Step(now), Hit(player, value, now) -> (points for the prize, points off his health), Leave(player)? }
----------------------------------------------------------------------
local fight: any = { Lag = 0.12, Stand = STAND, Game = g } -- Lag: a jumping player is seen this late (s)

function fight.Later(at: number, run: () -> ())
	table.insert(todo, { At = at, Run = run })
end

-- forget attacks that are under way
function fight.Cancel()
	table.clear(todo)
end

function fight.Send(attack: any)
	Remotes.Event("BossAttack"):FireAllClients(attack)
end

function fight.Each(run: (Player, Vector3) -> ())
	for player in table.clone(fighters) do
		local root = fighterRoot(player)
		if root then
			run(player, root.Position)
		end
	end
end

function fight.RandomFighter(): Vector3?
	local list = {}
	fight.Each(function(_, at)
		table.insert(list, at)
	end)
	return if #list > 0 then list[math.random(1, #list)] else nil
end

function fight.Face(at: Vector3)
	local d = at - center
	state:SetAttribute("Yaw", math.atan2(-d.X, -d.Z))
end

function fight.Health(): number
	return health
end

function fight.Center(): Vector3
	return center
end

function fight.Set(name: string, value: any)
	state:SetAttribute(name, value)
end

fight.Knock, fight.Award, fight.MoveTo, fight.Active = knock, award, moveBody, activeCount

for id, name in { crab = "Crab", washer = "Washer" } do
	bosses[id] = require(script.Parent.Parent.Bosses[name])(fight)
end

----------------------------------------------------------------------
-- The event
----------------------------------------------------------------------
local function reset()
	table.clear(todo)
	health = 1
	for player in table.clone(fighters) do
		leave(player)
	end
	for _, player in Players:GetPlayers() do
		player:SetAttribute("BossShare", nil)
	end
	points, lastHit, lastActive = {}, {}, {}
	removeBody()
	boss.Reset()
	center = Plan.FloorCenter
	state:SetAttribute("At", center)
	state:SetAttribute("Health", 1)
	state:SetAttribute("Rage", false)
end

local function choose(id: string)
	boss = bosses[id]
	state:SetAttribute("Boss", id)
end

-- they take turns
local function chooseNext()
	choose(order[(table.find(order, boss.Id) :: number) % #order + 1])
end

local function warnAll(now: number)
	reset()
	endsAt = now + B.WarnSeconds
	setPhase("Warn", now)
	announce(("%s %s lands in %d seconds! Tap JOIN and beat him together!"):format(boss.Icon, boss.Name, B.WarnSeconds))
end

local function startFight(now: number)
	reset()
	landed = false
	endsAt = now + B.DropSeconds + boss.FightSeconds
	lastSeen = now + B.DropSeconds
	fight.Face(Plan.Around(0, 50))
	setPhase("Fight", now)
	fight.Later(now + B.DropSeconds, function()
		clearSpace(boss.Body + 6)
		buildBody()
		landed = true
		boss.Begin(g.now())
	end)
end

local function payAll(won: boolean)
	local best: Player? = nil
	for player, p in points do
		if player.Parent == Players and p > (if best then points[best] else 0) then
			best = player
		end
	end
	local winners = 0
	for player, p in points do
		local index = if player.Parent == Players then Plan.Prize(p / boss.ShareUnit, won) else 0
		if index == 0 then
			if player.Parent == Players then
				g.notify(player, "Hit him more next time to win a prize!")
			end
			continue
		end
		winners += 1
		g.call("StatsService", "Add", player, "BossFights")
		local prize = Plan.PrizeFor(index, function(level)
			return Config.PlayerFameUnlocked(player, level)
		end)
		-- the crate lands on their side of the platform
		local _, _, root = g.parts(player)
		local d = if root then root.Position - Plan.Center else Vector3.zAxis
		local at = Plan.Around(math.atan2(d.X, d.Z) + (math.random() - 0.5) * 0.5, if Plan.Dist(center) > 5 then 60 else 40)
		local got = g.prize(player, prize, index, at, B.Fame, "Boss", B.OwnerSeconds)
		g.notify(player, (if won then "You beat him! " else "He got away, but you hit him well! ") .. got, GREEN)
		if won and player == best then
			g.call("LevelService", "AddXP", player, B.MvpFame, "Boss")
			g.call("StatsService", "Add", player, "BossMvps")
		end
	end
	return best, winners
end

local function finish(now: number, won: boolean)
	for player in table.clone(fighters) do
		leave(player)
	end
	table.clear(todo)
	removeBody()
	boss.Reset()
	endsAt = now + B.EndSeconds
	state:SetAttribute("Health", health)
	setPhase(if won then "Down" else "Gone", now)
	local best, winners = payAll(won)
	state:SetAttribute("Winners", winners)
	if won then
		if best then
			g.call("NewsService", "Report", boss.News, best)
		end
		Sounds.PlayAt("VaultBurst", center + Vector3.new(0, 10, 0))
		announce(("%s %s is beaten! MVP: %s 👑"):format(boss.Icon, boss.Name, if best then best.DisplayName else "the server"))
	elseif winners > 0 then
		announce(("%s %s %s"):format(boss.Icon, boss.Name, boss.GoneText))
	end
end

-- another big event is on (os.time based attributes)
local function serverBusy(): boolean
	local now = os.time()
	if (tonumber(workspace:GetAttribute("CrownEndsAt")) or 0) > now or (tonumber(workspace:GetAttribute("LiveEventEndAt")) or 0) > now then
		return true
	end
	-- the whole fight has to be over before the New Year show
	if g.call("NewYearService", "Busy", B.WarnSeconds + boss.FightSeconds + B.EndSeconds) then
		return true
	end
	if workspace:GetAttribute("ConcertActive") then
		return true
	end
	-- the crown is announced already
	local crownIn = (tonumber(workspace:GetAttribute("CrownNextAt")) or 0) - now
	if crownIn >= 0 and crownIn <= Config.CrownClash.Warning then
		return true
	end
	local volcano = ReplicatedStorage:FindFirstChild("VolcanoState")
	return volcano ~= nil and volcano:GetAttribute("Phase") ~= "Idle"
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function step()
	local now = g.now()
	updateFighters(now)
	if phase == "Idle" then
		if now >= nextAt then
			if serverBusy() or #Players:GetPlayers() == 0 then
				nextAt = now + 10
			else
				warnAll(now)
			end
		end
		state:SetAttribute("NextAt", nextAt)
		setSign(boss.Name .. "\n" .. (if nextAt == math.huge then "SOON" else "NEXT FIGHT IN " .. clock(nextAt - now)))
	elseif phase == "Warn" then
		setSign("BOSS FIGHT!\nHE LANDS IN " .. clock(endsAt - now))
		if now >= endsAt then
			startFight(now)
		end
	elseif phase == "Fight" then
		for i = #todo, 1, -1 do
			local job = todo[i]
			if job and now >= job.At then -- a job may cancel the others
				table.remove(todo, i)
				job.Run()
			end
		end
		if landed then
			clearSpace(boss.Body - 6)
			boss.Step(now)
		end
		local rage = health < boss.RageBelow
		if rage and state:GetAttribute("Rage") ~= true then
			state:SetAttribute("Rage", true)
			Sounds.PlayAt("RexRoar", center + Vector3.new(0, 20, 0))
		end
		if state:GetAttribute("Health") ~= health then
			state:SetAttribute("Health", health)
		end
		setSign(("BOSS FIGHT: JOIN IN!\n%d%% LEFT  %s"):format(math.ceil(health * 100), clock(endsAt - now)))
		if health <= 0 then
			finish(now, true)
		elseif now >= endsAt or now - lastSeen > B.EmptySeconds then
			finish(now, false)
		end
	elseif now >= endsAt then
		nextAt = now + B.Interval
		endsAt = 0
		chooseNext()
		setPhase("Idle", now)
	end
end
BossService._step = step -- for tests/boss_test

----------------------------------------------------------------------
-- Getting there
----------------------------------------------------------------------
local function join(player: Player)
	g.travel(player, Plan.JoinSpot(math.random()), Plan.Center)
end

local function onJoin(player: Player)
	local now = g.now()
	if (phase ~= "Warn" and phase ~= "Fight") or now - (lastJoin[player] or -math.huge) < 1 then
		return
	end
	lastJoin[player] = now
	local _, _, root = g.parts(player)
	if root and Plan.Inside(root.Position) then
		return
	end
	local why = g.travelRefusal(player)
	if why then
		g.notify(player, why)
	else
		join(player)
	end
end

function BossService.ForceStart(a: any, b: any, c: any): boolean
	local player, id = if a == BossService then b else a, if a == BossService then c else b
	if id and bosses[id] and id ~= boss.Id then
		reset() -- the old one cleans up after himself
		choose(id)
	end
	startFight(g.now())
	if typeof(player) == "Instance" and player:IsA("Player") and not g.travelRefusal(player) then
		join(player)
	end
	return true
end

function BossService:Init()
	state = Instance.new("Configuration")
	state.Name = "BossState"
	state:SetAttribute("Phase", "Idle")
	state:SetAttribute("Health", 1)
	state:SetAttribute("Yaw", math.pi)
	state:SetAttribute("At", center)
	choose(order[math.random(1, #order)])
	state.Parent = ReplicatedStorage
	g.zone = { Id = "hub", Center = Plan.Center, HalfX = Plan.Radius + 6, HalfZ = Plan.Radius + 6 }
	Remotes.Event("BossJoin").OnServerEvent:Connect(onJoin)
	Players.PlayerRemoving:Connect(function(player)
		if fighters[player] then
			leave(player)
		end
		points[player], lastHit[player], lastActive[player], lastJoin[player] = nil, nil, nil, nil
	end)
end

function BossService:Start()
	task.wait(3) -- the map is built in MapService:Start
	setSign = g.board("BossSign")
	if B.Enabled then
		nextAt = g.now() + B.FirstAfter
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[BossService] step: " .. tostring(err))
		end
	end
end

return BossService
