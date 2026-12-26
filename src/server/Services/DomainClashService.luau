-- DomainClashService: "Domain Clash". A player expands their aura into a big domain dome
-- (Q / DOMAIN button, visuals in DomainClash.client). When two open domains touch, or a player
-- accepts a challenge, both get frozen face to face and fight a tap tug-of-war.
--   * Opt-in only: you can only be pulled into a clash if YOUR domain is open, or you accepted a
--     challenge. Nobody can grief a player who never opened a domain.
--   * Server-authoritative: the server checks eligibility (alive, not seated, not knocked, not carrying
--     a stolen influencer, not in an arena battle), counts taps with a per-second cap, moves the bar,
--     picks the winner and pays rewards. The client only draws and sends "Tap".
--   * Bar: -1..1, > 0 = A is winning. Each counted tap moves it by PushPerTap * power,
--     power = 1 + PowerPerLevel * level. |Bar| >= 1 ends it early; otherwise the sign at time-up wins.
--   * Loser loses NOTHING (kids): small consolation Fame. Winner: Fame + cash. Same pair is paid
--     at most once per PairRewardCooldown (anti alt-farming). Opponent leaving/dying = draw.
--   * While clashing: root anchored (frozen), invisible ForceField, character attribute InDomainClash
--     (CombatService.Knock ignores such players).
--   * Player attributes for every client: DomainOpen (bool), DomainRadius (studs), DomainUntil and
--     DomainReadyAt (workspace:GetServerTimeNow() timestamps), InDomainClash (bool).
--   * Remotes: client "DomainAction"(action, arg, arg2); server "DomainChallenge"(fromUserId, fromName,
--     expiresIn) to the challenged player, "DomainClashState"(state) to everyone. Tuning: Config.DomainClash.
--
-- Public API (both "." and ":" calls work):
--   DomainClashService.IsInClash(player) -> boolean
--   DomainClashService.IsDomainOpen(player) -> boolean
--
-- Test bots (Shared.DomainBots, spawned in the showroom): fighters can also be bot proxies (IsBot).
-- Bots open their domain / challenge you ("aggressive") or just accept your challenge ("passive") and tap
-- at their BotTps. Clashes against a bot pay rewards only in Studio (no farming on live servers).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DomainBots = require(ReplicatedStorage.Shared.DomainBots)
local isBot = DomainBots.IsBot

local DomainClashService = {}

local D = Config.DomainClash
local TICK = 0.1
local DOMAIN_SCAN = 0.25
local MINI_GAMES = { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "InBossFight", "InRocket", "InHiddenRoom", "InRoast" } -- player attributes

type Clash = {
	Id: number,
	A: Player,
	B: Player,
	ALevel: number,
	BLevel: number,
	Bar: number,
	StartsAt: number,
	EndsAt: number,
	Phase: string,
	Ended: boolean,
}

type PState = {
	OpenUntil: number?,
	ReadyAt: number,
	Clash: Clash?,
	TapWindow: number,
	TapCount: number,
	ChallengedAt: { [number]: number }, -- target userId -> time I challenged them
	PendingFrom: { [number]: number }, -- challenger userId -> expiry
}

local states: { [Player]: PState } = {}
local clashes: { [number]: Clash } = {}
local pairPaidAt: { [string]: number } = {}
local nextId = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function call(svcName: string, fnName: string, ...: any): (boolean, any)
	local s = Registry[svcName]
	if type(s) ~= "table" or type(s[fnName]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fnName], ...)
	if not ok then
		warn(string.format("[DomainClashService] %s.%s failed: %s", svcName, fnName, tostring(res)))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?, duration: number?)
	if isBot(player) then
		return
	end
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color, duration)
	end)
end

local function st(player: Player): PState
	local s = states[player]
	if not s then
		s = { ReadyAt = 0, TapWindow = 0, TapCount = 0, ChallengedAt = {}, PendingFrom = {} }
		states[player] = s
	end
	return s
end

local function levelOf(player: Player): number
	if isBot(player) then
		return math.clamp(tonumber(player:GetAttribute("Level")) or 1, 1, Config.Levels.MaxLevel)
	end
	local ok, lv = call("LevelService", "GetLevel", player)
	if ok and type(lv) == "number" then
		return lv
	end
	return tonumber(player:GetAttribute("Level")) or 1
end

local function radiusOf(player: Player): number
	return Config.DomainRadius(levelOf(player))
end

local function powerOf(level: number): number
	return 1 + D.PowerPerLevel * level
end

-- returns ok, reason, root
local function eligible(player: Player): (boolean, string?, BasePart?)
	if player.Parent ~= Players then
		return false, "gone", nil
	end
	local char = player.Character
	if not char then
		return false, "You need to be alive!", nil
	end
	if char:GetAttribute("Knocked") then
		return false, "You're knocked down!", nil
	end
	if char:GetAttribute("Ascending") then
		return false, "Not during a rebirth!", nil
	end
	if char:GetAttribute("InViralRun") then
		return false, "Not during a Viral Run!", nil
	end
	if char:GetAttribute("OnFerry") then
		return false, "Not on the yacht!", nil
	end
	if char:GetAttribute("InHotel") then
		return false, "Not in the golden elevator!", nil
	end
	if char:GetAttribute("InCloudClimb") then
		return false, "Not during the Cloud Climb!", nil
	end
	if char:GetAttribute("InColorCrunch") then
		return false, "Not during Color Crunch!", nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") or hum.Health <= 0 then
		return false, "You need to be alive!", nil
	end
	if hum.SeatPart ~= nil or hum.Sit then
		return false, "Get out of your vehicle first!", nil
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil then
		return false, "Not while carrying a stolen influencer!", nil
	end
	if player:GetAttribute("CarryingSwellCrate") ~= nil then
		return false, "Not while carrying the Swelling Crate!", nil
	end
	-- a clash would freeze them in the middle of the game (SpecialArea itself can't be used: it counts the clash too)
	for _, name in MINI_GAMES do
		if player:GetAttribute(name) then
			return false, "Finish your game first!", nil
		end
	end
	return true, nil, root
end

----------------------------------------------------------------------
-- Domain open / close
----------------------------------------------------------------------
local function setOpen(player: Player, until_: number)
	local s = st(player)
	s.OpenUntil = until_
	player:SetAttribute("DomainRadius", math.floor(radiusOf(player) * 10 + 0.5) / 10)
	player:SetAttribute("DomainUntil", until_)
	player:SetAttribute("DomainOpen", true)
end

local function closeDomain(player: Player, cooldown: number)
	local s = st(player)
	s.OpenUntil = nil
	s.ReadyAt = now() + cooldown
	if player.Parent == Players then
		player:SetAttribute("DomainOpen", false)
		player:SetAttribute("DomainReadyAt", s.ReadyAt)
	end
end

local function isOpen(player: Player): boolean
	local s = states[player]
	return s ~= nil and s.OpenUntil ~= nil
end

----------------------------------------------------------------------
-- Clash lifecycle
----------------------------------------------------------------------
local function snapshot(c: Clash, winner: number?, rewards: any?): any
	return {
		Id = c.Id,
		Phase = c.Phase,
		A = { UserId = c.A.UserId, Name = c.A.DisplayName, Level = c.ALevel },
		B = { UserId = c.B.UserId, Name = c.B.DisplayName, Level = c.BLevel },
		Bar = math.floor(c.Bar * 1000 + 0.5) / 1000,
		StartsAt = c.StartsAt,
		EndsAt = c.EndsAt,
		Winner = winner,
		Rewards = rewards,
	}
end

local function broadcast(c: Clash, winner: number?, rewards: any?)
	local snap = snapshot(c, winner, rewards)
	pcall(function()
		Remotes.Event("DomainClashState"):FireAllClients(snap)
	end)
end

local function freeze(player: Player, faceTo: Vector3)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not root or not root:IsA("BasePart") then
		return
	end
	call("MountService", "Dismount", player, true)
	char:SetAttribute("InDomainClash", true)
	player:SetAttribute("InDomainClash", true)
	local flat = Vector3.new(faceTo.X, root.Position.Y, faceTo.Z)
	if (flat - root.Position).Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, flat)
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	if not char:FindFirstChild("DomainClashShield") then
		local ff = Instance.new("ForceField")
		ff.Name = "DomainClashShield"
		ff.Visible = false
		ff.Parent = char
	end
end

local function unfreeze(player: Player)
	if player.Parent == Players then
		player:SetAttribute("InDomainClash", false)
	end
	local char = player.Character
	if not char then
		return
	end
	char:SetAttribute("InDomainClash", nil)
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
	local ff = char:FindFirstChild("DomainClashShield")
	if ff then
		ff:Destroy()
	end
end

local function pairKey(a: Player, b: Player): string
	local x, y = a.UserId, b.UserId
	if x > y then
		x, y = y, x
	end
	return x .. ":" .. y
end

local function payFame(player: Player, amount: number)
	if isBot(player) then
		return
	end
	if amount > 0 and player.Parent == Players then
		call("LevelService", "AddXP", player, amount, "domainclash")
	end
end

local function winnerCash(player: Player): number
	local ok, ips = call("InfluencerService", "GetIncomePerSecond", player)
	ips = if ok and type(ips) == "number" and ips == ips and ips < math.huge then ips else 0
	return math.max(D.Reward.WinCashMin, math.floor(ips * D.Reward.WinCashSeconds))
end

local function finish(c: Clash, winner: Player?, reason: string?)
	if c.Ended then
		return
	end
	c.Ended = true
	c.Phase = "End"
	clashes[c.Id] = nil
	local a, b = c.A, c.B
	st(a).Clash = nil
	st(b).Clash = nil
	unfreeze(a)
	unfreeze(b)
	closeDomain(a, D.ClashCooldown)
	closeDomain(b, D.ClashCooldown)

	local R = D.Reward
	local key = pairKey(a, b)
	local t = now()
	local rewards: { [string]: { Fame: number, Cash: number } }? = nil
	local vsBot = isBot(a) or isBot(b)
	local paid = (pairPaidAt[key] or -math.huge) + D.PairRewardCooldown <= t
	if vsBot and not RunService:IsStudio() then
		for _, p in { a, b } do
			notify(p, "Test bot clash: no rewards.", Color3.fromRGB(200, 190, 235))
		end
	elseif paid or vsBot then -- vs bot in Studio: always pay, to test the reward banner
		if not vsBot then
			pairPaidAt[key] = t
		end
		pairPaidAt[key] = t
		rewards = {}
		local function give(p: Player, fame: number, cash: number)
			if p.Parent ~= Players or isBot(p) then
				return
			end
			payFame(p, fame)
			if cash > 0 then
				call("DataService", "AddCash", p, cash)
			end
			(rewards :: any)[tostring(p.UserId)] = { Fame = fame, Cash = cash }
		end
		if winner then
			local loser = if winner == a then b else a
			local loserLevel = if loser == a then c.ALevel else c.BLevel
			local fame = math.min(R.WinFameMax, R.WinFameBase + R.WinFamePerOppLevel * loserLevel)
			give(winner, fame, winnerCash(winner))
			give(loser, R.LoseFame, 0)
			if not vsBot then
				call("StatsService", "Add", winner, "ClashWins")
				call("StatsService", "Add", loser, "ClashLosses")
			end
		else
			give(a, R.DrawFame, 0)
			give(b, R.DrawFame, 0)
		end
	else
		local mins = math.ceil(D.PairRewardCooldown / 60)
		for _, p in { a, b } do
			if p.Parent == Players then
				notify(p, "Rematch! No rewards vs the same player for " .. mins .. " min.", Color3.fromRGB(200, 190, 235))
			end
		end
	end
	if reason then
		for _, p in { a, b } do
			if p.Parent == Players then
				notify(p, reason, Color3.fromRGB(200, 190, 235))
			end
		end
	end
	broadcast(c, if winner then winner.UserId else 0, rewards)
end

local function startClash(a: Player, b: Player)
	local okA, _, rootA = eligible(a)
	local okB, _, rootB = eligible(b)
	if not okA or not okB or not rootA or not rootB then
		return
	end
	local sa, sb = st(a), st(b)
	if sa.Clash or sb.Clash then
		return
	end
	nextId += 1
	local t = now()
	local c: Clash = {
		Id = nextId,
		A = a,
		B = b,
		ALevel = levelOf(a),
		BLevel = levelOf(b),
		Bar = 0,
		StartsAt = t + D.IntroSeconds,
		EndsAt = t + D.IntroSeconds + D.ClashSeconds,
		Phase = "Intro",
		Ended = false,
	}
	clashes[c.Id] = c
	sa.Clash, sb.Clash = c, c
	table.clear(sa.PendingFrom)
	table.clear(sb.PendingFrom)
	setOpen(a, c.EndsAt + 5)
	setOpen(b, c.EndsAt + 5)
	freeze(a, rootB.Position)
	freeze(b, rootA.Position)
	broadcast(c)
end

local function stepClash(c: Clash, t: number)
	if c.Ended then
		return
	end
	if not eligible(c.A) then
		finish(c, nil, "The clash was cancelled. Draw!")
		return
	end
	if not eligible(c.B) then
		finish(c, nil, "The clash was cancelled. Draw!")
		return
	end
	if c.Phase == "Intro" and t >= c.StartsAt then
		c.Phase = "Fight"
	end
	if c.Bar >= 1 then
		finish(c, c.A)
		return
	elseif c.Bar <= -1 then
		finish(c, c.B)
		return
	end
	if t >= c.EndsAt then
		if math.abs(c.Bar) < 0.02 then
			finish(c, nil)
		else
			finish(c, if c.Bar > 0 then c.A else c.B)
		end
		return
	end
	broadcast(c)
end

----------------------------------------------------------------------
-- Client actions
----------------------------------------------------------------------
local function onToggle(player: Player)
	local s = st(player)
	if s.Clash then
		return
	end
	local t = now()
	if s.OpenUntil then
		closeDomain(player, D.Cooldown)
		return
	end
	if t < s.ReadyAt then
		notify(player, string.format("Domain recharging... %ds", math.ceil(s.ReadyAt - t)), Color3.fromRGB(200, 190, 235), 1.5)
		return
	end
	local ok, reason = eligible(player)
	if not ok then
		notify(player, reason or "You can't expand your domain now!", Color3.fromRGB(255, 120, 120), 2)
		return
	end
	call("DisguiseService", "Drop", player)
	setOpen(player, t + D.OpenSeconds)
end

local onRespondRef: (Player, any, any) -> ()

local function onChallenge(player: Player, targetUserId: any)
	if type(targetUserId) ~= "number" or targetUserId ~= targetUserId then
		return
	end
	local target = DomainBots.ById(targetUserId)
	if not target or target == player or (target.Character and target.Character:GetAttribute("Disguise")) then
		return -- no word about somebody who hides
	end
	local s, ts = st(player), st(target)
	if s.Clash or ts.Clash or not s.OpenUntil then
		return
	end
	local t = now()
	if t < (s.ChallengedAt[targetUserId] or -math.huge) + D.ChallengeCooldown then
		notify(player, "You already challenged " .. target.DisplayName .. ". Wait a bit!", Color3.fromRGB(200, 190, 235), 2)
		return
	end
	local okA, _, rootA = eligible(player)
	local okB, _, rootB = eligible(target)
	if not okA or not rootA then
		return
	end
	if not okB or not rootB then
		notify(player, target.DisplayName .. " can't clash right now.", Color3.fromRGB(255, 120, 120), 2)
		return
	end
	if (rootA.Position - rootB.Position).Magnitude > radiusOf(player) + D.ChallengeRangeBonus then
		notify(player, target.DisplayName .. " is outside your domain!", Color3.fromRGB(255, 120, 120), 2)
		return
	end
	s.ChallengedAt[targetUserId] = t
	ts.PendingFrom[player.UserId] = t + D.ChallengeExpire
	if isBot(target) then
		-- bots always accept, after a short "thinking" pause
		task.delay(0.8 + math.random() * 0.7, function()
			local okR, errR = pcall(onRespondRef, target, player.UserId, true)
			if not okR then
				warn("[DomainClashService] bot accept failed: " .. tostring(errR))
			end
		end)
	else
		pcall(function()
			Remotes.Event("DomainChallenge"):FireClient(target, player.UserId, player.DisplayName, D.ChallengeExpire)
		end)
	end
	notify(player, "Challenge sent to " .. target.DisplayName .. "!", Color3.fromRGB(255, 214, 40), 2)
end

local function onRespond(player: Player, fromUserId: any, accept: any)
	if type(fromUserId) ~= "number" then
		return
	end
	local s = st(player)
	local exp = s.PendingFrom[fromUserId]
	s.PendingFrom[fromUserId] = nil
	local from = DomainBots.ById(fromUserId)
	if not from or not exp or now() > exp then
		return
	end
	if accept ~= true then
		notify(from, player.DisplayName .. " declined your Domain Clash.", Color3.fromRGB(200, 190, 235), 2)
		return
	end
	local fs = st(from)
	if s.Clash or fs.Clash or not fs.OpenUntil then
		notify(player, "Too late, that domain is gone!", Color3.fromRGB(200, 190, 235), 2)
		return
	end
	local okA, _, rootA = eligible(from)
	local okB, reason, rootB = eligible(player)
	if not okB then
		notify(player, reason or "You can't clash right now!", Color3.fromRGB(255, 120, 120), 2)
		return
	end
	if not okA or not rootA or not rootB then
		return
	end
	-- accepting walks you into it, but not from across the map
	if (rootA.Position - rootB.Position).Magnitude > radiusOf(from) + D.ChallengeRangeBonus * 3 then
		notify(player, "You walked too far away!", Color3.fromRGB(255, 120, 120), 2)
		return
	end
	startClash(from, player)
end
onRespondRef = onRespond

local function onTap(player: Player)
	local s = states[player]
	local c = s and s.Clash
	if not s or not c or c.Ended or c.Phase ~= "Fight" then
		return
	end
	local t = os.clock()
	if t - s.TapWindow >= 1 then
		s.TapWindow = t
		s.TapCount = 0
	end
	if s.TapCount >= D.TapsPerSecondCap then
		return
	end
	s.TapCount += 1
	if player == c.A then
		c.Bar = math.min(1, c.Bar + D.PushPerTap * powerOf(c.ALevel))
	else
		c.Bar = math.max(-1, c.Bar - D.PushPerTap * powerOf(c.BLevel))
	end
end

----------------------------------------------------------------------
-- Domain scan: expiry, eligibility, auto clash between touching domains
----------------------------------------------------------------------
local function scanDomains()
	local t = now()
	local open: { { P: Player, Root: BasePart, R: number } } = {}
	for _, p in DomainBots.Fighters() do
		local s = states[p]
		if s and s.OpenUntil and not s.Clash then
			local ok, _, root = eligible(p)
			if not ok or not root then
				closeDomain(p, D.Cooldown)
			elseif t >= s.OpenUntil then
				closeDomain(p, D.Cooldown)
			else
				table.insert(open, { P = p, Root = root, R = radiusOf(p) })
			end
		end
	end
	for i = 1, #open do
		local x = open[i]
		if not st(x.P).Clash then
			for j = i + 1, #open do
				local y = open[j]
				if not st(y.P).Clash and (x.Root.Position - y.Root.Position).Magnitude <= x.R + y.R then
					startClash(x.P, y.P)
					break
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Test bots: domain + challenge decisions (every scan) and taps (every tick)
----------------------------------------------------------------------
local BOT_WAKE_RANGE = 45 -- an aggressive bot opens its domain when a player is this close
local botTapCredit: { [any]: number } = {}

local function nearestPlayer(root: BasePart, range: number): (Player?, number)
	local best, bestD = nil, range
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local r = char and char:FindFirstChild("HumanoidRootPart")
		if r and r:IsA("BasePart") then
			local d = (r.Position - root.Position).Magnitude
			if d <= bestD then
				best, bestD = p, d
			end
		end
	end
	return best, bestD
end

local function thinkBots()
	local t = now()
	for _, bot in DomainBots.All() do
		local s = st(bot)
		if not s.Clash and string.lower(tostring(bot:GetAttribute("BotMode") or "")) == "aggressive" then
			local ok, _, root = eligible(bot)
			if ok and root then
				local target, dist = nearestPlayer(root, BOT_WAKE_RANGE)
				if not s.OpenUntil then
					if target and t >= s.ReadyAt then
						setOpen(bot, t + D.OpenSeconds)
					end
				elseif target and dist <= radiusOf(bot) and not st(target).Clash and target:GetAttribute("DomainOpen") ~= true then
					-- player walked into my domain with theirs closed: send a challenge (onChallenge rate-limits)
					onChallenge(bot, target.UserId)
				end
			end
		end
	end
	-- forget states of removed bots
	for p in states do
		if isBot(p) and p.Parent == nil then
			states[p] = nil
			botTapCredit[p] = nil
		end
	end
end

local function tapBots(dt: number)
	for _, bot in DomainBots.All() do
		local s = states[bot]
		local c = s and s.Clash
		if c and c.Phase == "Fight" and not c.Ended then
			local tps = math.clamp(tonumber(bot:GetAttribute("BotTps")) or 6, 0, D.TapsPerSecondCap)
			local credit = (botTapCredit[bot] or 0) + tps * dt * (0.6 + math.random() * 0.8) -- jittery, human-ish
			while credit >= 1 do
				credit -= 1
				onTap(bot)
			end
			botTapCredit[bot] = credit
		else
			botTapCredit[bot] = 0
		end
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
local function argPlayer(...: any): Player?
	local args = { ... }
	local p = if args[1] == DomainClashService then args[2] else args[1]
	if typeof(p) == "Instance" and p:IsA("Player") then
		return p
	end
	return nil
end

function DomainClashService.IsInClash(...: any): boolean
	local p = argPlayer(...)
	local s = p and states[p]
	return s ~= nil and s.Clash ~= nil
end

function DomainClashService.IsDomainOpen(...: any): boolean
	local p = argPlayer(...)
	return p ~= nil and isOpen(p)
end

-- closes an open domain, does nothing during a clash
function DomainClashService.Close(...: any)
	local p = argPlayer(...)
	if p and isOpen(p) and not st(p).Clash then
		closeDomain(p, D.Cooldown)
	end
end

function DomainClashService:Init()
	Remotes.Event("DomainAction").OnServerEvent:Connect(function(player, action, arg, arg2)
		if type(action) ~= "string" then
			return
		end
		local ok, err = pcall(function()
			if action == "Tap" then
				onTap(player)
			elseif action == "Toggle" then
				onToggle(player)
			elseif action == "Challenge" then
				onChallenge(player, arg)
			elseif action == "Respond" then
				onRespond(player, arg, arg2)
			end
		end)
		if not ok then
			warn("[DomainClashService] " .. action .. " failed: " .. tostring(err))
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("DomainOpen", false)
		player:SetAttribute("InDomainClash", false)
		player.CharacterRemoving:Connect(function()
			local s = states[player]
			if s and s.Clash then
				finish(s.Clash, nil, "The clash was cancelled. Draw!")
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local s = states[player]
		if s and s.Clash then
			finish(s.Clash, nil, "Your opponent left. Draw!")
		end
		states[player] = nil
		for _, other in states do
			other.PendingFrom[player.UserId] = nil
			other.ChallengedAt[player.UserId] = nil
		end
	end)
end

function DomainClashService:Start()
	local lastScan = 0
	while true do
		task.wait(TICK)
		local t = now()
		local okBots, errBots = pcall(tapBots, TICK)
		if not okBots then
			warn("[DomainClashService] bot taps failed: " .. tostring(errBots))
		end
		for _, c in clashes do
			local ok, err = pcall(stepClash, c, t)
			if not ok then
				warn("[DomainClashService] clash step failed: " .. tostring(err))
				pcall(finish, c, nil, nil)
			end
		end
		if t - lastScan >= DOMAIN_SCAN then
			lastScan = t
			local ok, err = pcall(scanDomains)
			if not ok then
				warn("[DomainClashService] scan failed: " .. tostring(err))
			end
			local okT, errT = pcall(thinkBots)
			if not okT then
				warn("[DomainClashService] bot think failed: " .. tostring(errT))
			end
		end
	end
end

return DomainClashService
