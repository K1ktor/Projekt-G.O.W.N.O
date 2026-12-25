-- BossService: KING CRABARAZZI, the server boss. A giant crab lands on the sky platform south of the hub and everybody
-- fights him together with the weapons they own. Rules in Shared/BossPlan, numbers in Config.Boss.
--
-- Idle -> Warn (announced, sign and HUD count down) -> Fight -> Down (beaten) or Gone (time is up) -> Idle.
-- * His health is a share (1 -> 0): a hit takes points / (HealthPerPlayer * people hitting him now), so joining, leaving and
--   idling never break the balance. Points: BossPlan.HitValue.
-- * Attacks (BossAttack to all clients, drawn by UI/Boss) knock people over, nobody loses health or loot. People with loot in
--   their hands or in a car are not in the fight: attacks skip them and their hits don't count.
-- * People in the fight can't hit each other (player attribute InBossFight, read by CombatService).
-- * Bases, cars and the rest of the map are out of reach: everything happens on the platform.
-- * Never during a Crown Clash, a volcano eruption, a live event or the New Year show; those wait for workspace attribute BossActive.
-- * Prizes by own points: Config.Boss.Prizes, crates land on the platform for their owner.
--
-- State for clients: ReplicatedStorage.BossState attributes Phase, StartAt (of the phase), EndsAt, NextAt (server time), Health,
-- Yaw, Rage, Fighters, Winners. Player attributes: InBossFight, BossShare (own points / HealthPerPlayer).
-- API: ForceStart(player?) -> boolean (at once, also during a fight; the player is put on the platform)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Plan = require(ReplicatedStorage.Shared.BossPlan)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)
local IslandGame = require(script.Parent.Parent.IslandGame)

local BossService = {}

local B = Config.Boss
local TICK = 0.1
local LAG = 0.12 -- s: a jumping player is seen this late
local STAND = 3 -- root over the feet
local CORAL = Color3.fromRGB(255, 110, 120)
local GREEN = Color3.fromRGB(90, 230, 110)

local g = IslandGame.new("BossService", "🦀", CORAL)
type Todo = { At: number, Run: () -> () }

local state: Configuration
local setSign: (string) -> () = function() end
local phase = "Idle"
local nextAt = math.huge
local endsAt = 0
local health = 1
local todo: { Todo } = {} -- what happens later in this fight
local bag: { string } = {} -- attacks left until the battery is empty
local nextAttack = 0
local lowUntil = 0
local lastSeen = 0 -- somebody was in the fight
local landed = false
local fighters: { [Player]: number } = {} -- since when
local points: { [Player]: number } = {}
local lastHit: { [Player]: number } = {}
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
	player:SetAttribute("InBossFight", nil)
end

local function updateFighters(now: number)
	for _, player in Players:GetPlayers() do
		local root = if phase == "Fight" then fighterRoot(player) else nil
		if root and not fighters[player] then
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

-- people who hit him lately or just came
local function activeCount(now: number): number
	local n = 0
	for player, since in fighters do
		if now - math.max(lastHit[player] or 0, since) < B.ActiveSeconds then
			n += 1
		end
	end
	return math.max(1, n)
end

local function knock(player: Player, text: string)
	if g.call("CombatService", "Knock", player, nil, 1) == true then
		g.nag(player, text)
	end
end

----------------------------------------------------------------------
-- His body: a ring of targets (DummyService giants)
----------------------------------------------------------------------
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
	local value = Plan.HitValue(since, cooldown, damage)
	if now < lowUntil then
		value *= B.LowMult
	end
	points[player] = (points[player] or 0) + value
	player:SetAttribute("BossShare", math.floor(points[player] / B.HealthPerPlayer * 100) / 100)
	health = math.max(0, health - value / (B.HealthPerPlayer * activeCount(now)))
	return true
end

local function buildBody()
	local width = 2 * Plan.Body * math.tan(math.pi / Plan.Segments) + 0.2
	for i = 1, Plan.Segments do
		local model = Instance.new("Model")
		local turn = CFrame.new(Plan.FloorCenter) * CFrame.Angles(0, i / Plan.Segments * math.pi * 2, 0)
		local function part(name: string, size: Vector3, cf: CFrame, solid: boolean): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = turn * cf
			p.Anchored = true
			p.Transparency = 1
			p.CastShadow = false
			p.CanTouch = false
			p.CanCollide = solid
			p.CanQuery = solid
			p.Parent = model
			return p
		end
		-- the root floats just in front of the body, so weapons can see it
		local root = part("Root", Vector3.new(1, 1, 1), CFrame.new(0, Plan.RootHeight, -Plan.Body - 0.6), false)
		part("Body", Vector3.new(width, Plan.BodyHeight, 6), CFrame.new(0, Plan.BodyHeight / 2, -Plan.Body + 3), true)
		model.PrimaryPart = root
		g.call("DummyService", "AddGiant", { Model = model, Root = root, Down = false, OnHit = onHit })
	end
end

-- he lands: whoever stands there is moved to the edge of his shadow. Later the same for somebody who jumped in from above:
-- he is hollow and there is no way out.
local function clearSpace(reach: number)
	for _, player in Players:GetPlayers() do
		local char, hum, root = g.parts(player)
		if char and hum and root and not hum.SeatPart and Plan.Inside(root.Position) and Plan.Dist(root.Position) < reach then
			local d = root.Position - Plan.Center
			local away = Plan.Around(math.atan2(d.X, d.Z), Plan.Body + 9)
			char:PivotTo(CFrame.new(away + Vector3.new(0, STAND + 1, 0)))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

----------------------------------------------------------------------
-- Attacks
----------------------------------------------------------------------
local function later(at: number, run: () -> ())
	table.insert(todo, { At = at, Run = run })
end

local function send(attack: any)
	Remotes.Event("BossAttack"):FireAllClients(attack)
end

local function eachFighter(run: (Player, Vector3) -> ())
	for player in table.clone(fighters) do
		local root = fighterRoot(player)
		if root then
			run(player, root.Position)
		end
	end
end

local function randomFighter(): Vector3?
	local list = {}
	eachFighter(function(_, at)
		table.insert(list, at)
	end)
	return if #list > 0 then list[math.random(1, #list)] else nil
end

local function face(at: Vector3)
	state:SetAttribute("Yaw", Plan.YawTo(at))
end

local function phones(now: number)
	local spots = {}
	eachFighter(function(_, at)
		table.insert(spots, Vector3.new(at.X, Plan.Floor, at.Z))
	end)
	-- not everybody is a target every time, the rest of the phones lands anywhere
	local wanted = Plan.PhoneCount(#spots, health < B.RageBelow)
	while #spots > math.max(1, wanted - 2) do
		table.remove(spots, math.random(1, #spots))
	end
	while #spots < wanted do
		table.insert(spots, Plan.Around(math.random() * math.pi * 2, Plan.Body + 8 + math.random() * (Plan.Radius - Plan.Body - 14)))
	end
	send({ Kind = "Phones", At = now, Spots = spots })
	later(now + B.Phones.Warn, function()
		eachFighter(function(player, at)
			for _, spot in spots do
				if Plan.InCircle(at, spot) then
					knock(player, "📵 Dropped call! Get out of the red circles.")
					break
				end
			end
		end)
	end)
end

local function flash(now: number)
	local at = randomFighter()
	if not at then
		return
	end
	face(at)
	local yaw = Plan.YawTo(at)
	send({ Kind = "Flash", At = now, Dir = yaw })
	later(now + B.Flash.Warn, function()
		eachFighter(function(player, pos)
			if Plan.InFlash(pos, yaw) then
				knock(player, "📸 Caught in 4K! Run out of the camera's view.")
			end
		end)
	end)
end

local function flop(now: number)
	send({ Kind = "Flop", At = now })
	local landed = now + B.Flop.Warn
	later(landed, function()
		eachFighter(function(player, at)
			if Plan.Dist(at) < Plan.Body + 4 then
				knock(player, "🌊 Belly flop! Keep away from him when he jumps.")
			end
		end)
		-- the wave reaches everybody once
		local passed: { [Player]: boolean } = {}
		local function step()
			local t = g.now()
			local front = Plan.Wave(t - landed - LAG)
			eachFighter(function(player, at)
				if not passed[player] and Plan.Dist(at) <= front then
					passed[player] = true
					if Plan.Dist(at) >= Plan.Body + 4 and Plan.WaveHits(at.Y - STAND - Plan.Floor) then
						knock(player, "🌊 JUMP over the wave!")
					end
				end
			end)
			if t - landed - LAG < Plan.WaveSeconds() then
				later(t, step)
			end
		end
		step()
	end)
end

local ATTACKS: { [string]: (number) -> () } = { Phones = phones, Flash = flash, Flop = flop }
local LENGTH = { Phones = B.Phones.Warn, Flash = B.Flash.Warn, Flop = B.Flop.Warn + 1 }

local function attack(now: number)
	local rage = health < B.RageBelow
	if #bag == 0 then
		-- every attack once in a random order, then he is out of battery
		bag = { "Phones", "Flash", "Flop" }
		for i = #bag, 2, -1 do
			local j = math.random(1, i)
			bag[i], bag[j] = bag[j], bag[i]
		end
		table.insert(bag, 1, "Low")
	end
	local kind = table.remove(bag) :: string
	if kind == "Low" then
		lowUntil = now + B.LowSeconds
		send({ Kind = "Low", At = now, Ends = lowUntil })
		nextAttack = lowUntil + B.RageGap
		return
	end
	ATTACKS[kind](now)
	nextAttack = now + (LENGTH :: any)[kind] + (if rage then B.RageGap else B.AttackGap)
	if rage then
		local again = (B :: any)[kind].Again
		later(now + again, function()
			ATTACKS[kind](g.now())
		end)
		nextAttack += again
	end
end

----------------------------------------------------------------------
-- The event
----------------------------------------------------------------------
local function reset()
	todo, bag = {}, {}
	health, lowUntil = 1, 0
	for player in table.clone(fighters) do
		leave(player)
	end
	for _, player in Players:GetPlayers() do
		player:SetAttribute("BossShare", nil)
	end
	points, lastHit = {}, {}
	g.call("DummyService", "ClearGiants")
	state:SetAttribute("Health", 1)
	state:SetAttribute("Rage", false)
end

local function warnAll(now: number)
	reset()
	endsAt = now + B.WarnSeconds
	setPhase("Warn", now)
	announce(("🦀 %s lands in %d seconds! Tap JOIN and beat him together!"):format(B.Name, B.WarnSeconds))
end

local function startFight(now: number)
	reset()
	landed = false
	endsAt = now + B.DropSeconds + B.FightSeconds
	lastSeen = now + B.DropSeconds
	nextAttack = now + B.DropSeconds + 2.5
	face(Plan.Around(0, 50))
	setPhase("Fight", now)
	later(now + B.DropSeconds, function()
		clearSpace(Plan.Body + 6)
		buildBody()
		landed = true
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
		local index = if player.Parent == Players then Plan.Prize(p / B.HealthPerPlayer, won) else 0
		if index == 0 then
			if player.Parent == Players then
				g.notify(player, "Hit him more next time to win a prize!")
			end
			continue
		end
		winners += 1
		local prize = Plan.PrizeFor(index, function(level)
			return Config.PlayerFameUnlocked(player, level)
		end)
		-- the crate lands on their side of the platform
		local _, _, root = g.parts(player)
		local d = if root then root.Position - Plan.Center else Vector3.zAxis
		local at = Plan.Around(math.atan2(d.X, d.Z) + (math.random() - 0.5) * 0.5, 40)
		local got = g.prize(player, prize, index, at, B.Fame, "Boss", B.OwnerSeconds)
		g.notify(player, (if won then "You beat him! " else "He got away, but you hit him well! ") .. got, GREEN)
		if won and player == best then
			g.call("LevelService", "AddXP", player, B.MvpFame, "Boss")
		end
	end
	return best, winners
end

local function finish(now: number, won: boolean)
	for player in table.clone(fighters) do
		leave(player)
	end
	todo = {}
	g.call("DummyService", "ClearGiants")
	endsAt = now + B.EndSeconds
	state:SetAttribute("Health", health)
	setPhase(if won then "Down" else "Gone", now)
	local best, winners = payAll(won)
	state:SetAttribute("Winners", winners)
	if won then
		if best then
			g.call("NewsService", "Report", "boss", best)
		end
		Sounds.PlayAt("VaultBurst", Plan.FloorCenter + Vector3.new(0, 10, 0))
		announce(("🦀 %s is beaten! MVP: %s 👑"):format(B.Name, if best then best.DisplayName else "the server"))
	elseif winners > 0 then
		announce(("🦀 %s got his photos and ran away. Get him next time!"):format(B.Name))
	end
end

-- another big event is on (os.time based attributes)
local function serverBusy(): boolean
	local now = os.time()
	if (tonumber(workspace:GetAttribute("CrownEndsAt")) or 0) > now or (tonumber(workspace:GetAttribute("LiveEventEndAt")) or 0) > now then
		return true
	end
	-- the whole fight has to be over before the New Year show
	if g.call("NewYearService", "Busy", B.WarnSeconds + B.FightSeconds + B.EndSeconds) then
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
		setSign(B.Name .. "\n" .. (if nextAt == math.huge then "SOON" else "NEXT FIGHT IN " .. clock(nextAt - now)))
	elseif phase == "Warn" then
		setSign("BOSS FIGHT!\nHE LANDS IN " .. clock(endsAt - now))
		if now >= endsAt then
			startFight(now)
		end
	elseif phase == "Fight" then
		for i = #todo, 1, -1 do
			if now >= todo[i].At then
				table.remove(todo, i).Run()
			end
		end
		if landed then
			clearSpace(Plan.Body - 6)
		end
		local rage = health < B.RageBelow
		if rage and state:GetAttribute("Rage") ~= true then
			state:SetAttribute("Rage", true)
			Sounds.PlayAt("RexRoar", Plan.FloorCenter + Vector3.new(0, 20, 0))
		end
		if state:GetAttribute("Health") ~= health then
			state:SetAttribute("Health", health)
		end
		setSign(("BOSS FIGHT: JOIN IN!\n%d%% LEFT  %s"):format(math.ceil(health * 100), clock(endsAt - now)))
		if health <= 0 then
			finish(now, true)
		elseif now >= endsAt or now - lastSeen > B.EmptySeconds then
			finish(now, false)
		elseif now >= nextAttack then
			attack(now)
		end
	elseif now >= endsAt then
		nextAt = now + B.Interval
		endsAt = 0
		setPhase("Idle", now)
	end
end
BossService._step = step -- for tests/boss_test

----------------------------------------------------------------------
-- Getting there
----------------------------------------------------------------------
local function refusal(player: Player): string?
	local char, hum = g.parts(player)
	if not char or not hum then
		return "You need to be alive!"
	elseif hum.SeatPart then
		return "Get out first! Or follow the beam."
	elseif g.handsFull(player) then
		return "Bring your loot home first!"
	elseif SpecialArea(char) then
		return "Finish what you are doing first!"
	end
	return g.call("HomeService", "BusyReason", player)
end

local function join(player: Player)
	local char, _, root = g.parts(player)
	if not char or not root then
		return
	end
	local spot = Plan.JoinSpot(math.random()) + Vector3.new(0, STAND + 1, 0)
	task.spawn(pcall, player.RequestStreamAroundAsync, player, spot, 5)
	char:PivotTo(CFrame.lookAt(spot, Vector3.new(Plan.Center.X, spot.Y, Plan.Center.Z)))
	root.AssemblyLinearVelocity = Vector3.zero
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
	local why = refusal(player)
	if why then
		g.notify(player, why)
	else
		join(player)
	end
end

function BossService.ForceStart(a: any, b: any): boolean
	local player = if a == BossService then b else a
	startFight(g.now())
	if typeof(player) == "Instance" and player:IsA("Player") and not refusal(player) then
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
	state.Parent = ReplicatedStorage
	g.zone = { Id = "hub", Center = Plan.Center, HalfX = Plan.Radius + 6, HalfZ = Plan.Radius + 6 }
	Remotes.Event("BossJoin").OnServerEvent:Connect(onJoin)
	Players.PlayerRemoving:Connect(function(player)
		fighters[player], points[player], lastHit[player], lastJoin[player] = nil, nil, nil, nil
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
