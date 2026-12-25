-- RoastService: roast battles at the ROAST PIT on the south edge of the hub. Two players (or a player and a kitchen
-- appliance) send one influencer each, and those throw prepared silly lines at each other.
-- Rules, places and texts: Shared/RoastPlan, numbers: Config.Roast.
--
-- Idle -> Wait (somebody waits for a rival, after WaitSeconds an NPC steps in) -> Intro
--   -> Rounds x (Pick -> SayA, SayB -> Score) -> End (verdict, rewards) -> Idle (short rest)
-- * Both sides agree by walking in: one opens a battle, the other one answers it. Nobody gets challenged by name.
-- * THE RULE: nothing is at stake. The influencers on stage are pictures: the record is read once and never changed.
-- * Topics that hurt stay on the server until the end; clients only get the hint.
-- * Leaving the pit (walking away, dying, going home) = giving up, the other side wins.
-- * People nearby cheer for a side once per round, the side with more cheers gets a point.
-- * Rewards: small, one paid battle per PaidRest whoever the rival is, the same two players only once per PairRest, and
--   only for somebody who picked lines on their own. By user id, so rejoining doesn't reset it.
--
-- State for clients: ReplicatedStorage.RoastState attributes Phase, StartAt, EndsAt (server time), Seed, Round, Wish;
-- per side X = A | B: X (Retinue.Encode or "npc:<id>"), XName (player), XId (user id, 0 = NPC), XScore, XHint
-- ("topic,topic" = what might hurt X), XPicked, XLine, XGain, XKind (this round), XCheers, XSore (at the end only);
-- Crowd ("A"|"B"|nil), Winner ("A"|"B"|"Draw"), Quit (name of who left).
-- Player attributes: InRoast ("A"|"B", during a battle: counts as a mini-game), RoastHand ("3,17,40"), RoastPick (1..3),
-- RoastWaiting (true while waiting for a rival), AtRoast, RoastCheered (round).
-- API: ForceStart(player) -> boolean (best influencer against an NPC at once, also during another battle)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Closet = require(ReplicatedStorage.Shared.Closet)
local Retinue = require(ReplicatedStorage.Shared.Retinue)
local Plan = require(ReplicatedStorage.Shared.RoastPlan)
local IslandGame = require(script.Parent.Parent.IslandGame)

local RoastService = {}

local C = Config.Roast
local TICK = 0.2
local ORANGE = Color3.fromRGB(255, 140, 50)
local GREEN = Color3.fromRGB(90, 230, 110)
local PER_SIDE = { "", "Name", "Id", "Score", "Hint", "Picked", "Line", "Gain", "Kind", "Cheers", "Sore" }

local g = IslandGame.new("RoastService", "🔥", ORANGE)

type Fighter = {
	Player: Player?, -- nil = NPC
	UserId: number,
	Rival: any?, -- NPC entry
	Weak: any, -- what hurts this one
	Score: number,
	Said: { number },
	Hand: { number },
	Pick: number?,
	PickAt: number, -- NPC
	Picks: number, -- picked by the player, not by the clock
}

local state: Configuration
local setSign: (string) -> () = function() end
local phase = "Idle"
local endsAt = 0
local readyAt = 0
local round = 0
local wish: string? = nil
local sides: { [string]: Fighter } = {}
local cheers: { [Player]: string } = {} -- this round
local fans: { [Player]: boolean } = {} -- this battle
local lastAsk: { [Player]: number } = {}
local paidAt: { [number]: number } = {}
local fanPaidAt: { [number]: number } = {}
local pairPaidAt: { [string]: number } = {}

local function rnd(n: number): number
	return math.random(1, n)
end

local function setPhase(name: string, seconds: number)
	local now = g.now()
	phase, endsAt = name, now + seconds
	state:SetAttribute("StartAt", now)
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("Phase", name)
end

local function atPit(player: Player): Model?
	local char, hum, root = g.parts(player)
	if player.Parent == Players and char and hum and root and not hum.SeatPart and Plan.AtPit(root.Position) then
		return char
	end
	return nil
end

local function release(player: Player?)
	if player then
		for _, name in { "InRoast", "RoastHand", "RoastPick", "RoastWaiting" } do
			player:SetAttribute(name, nil)
		end
	end
end

local function clear()
	for side, f in sides do
		release(f.Player)
		sides[side] = nil
	end
	for _, side in Plan.Sides do
		for _, name in PER_SIDE do
			state:SetAttribute(side .. name, nil)
		end
	end
	for _, name in { "Winner", "Quit", "Crowd", "Wish" } do
		state:SetAttribute(name, nil)
	end
	round, wish = 0, nil
	state:SetAttribute("Round", 0)
	table.clear(cheers)
	table.clear(fans)
end

local function toIdle()
	clear()
	readyAt = g.now() + C.RestSeconds
	state:SetAttribute("ReadyAt", readyAt)
	setPhase("Idle", 0)
end

local function setSide(side: string, player: Player?, rival: any?, picture: string, name: string)
	sides[side] = {
		Player = player, UserId = if player then player.UserId else 0, Rival = rival, Weak = Plan.NewWeak(rnd),
		Score = 0, Said = {}, Hand = {}, Pick = nil, PickAt = 0, Picks = 0,
	}
	state:SetAttribute(side, picture)
	state:SetAttribute(side .. "Name", name)
	state:SetAttribute(side .. "Id", if player then player.UserId else 0)
	state:SetAttribute(side .. "Score", 0)
end

local function bring(player: Player, side: string)
	g.call("MountService", "Dismount", player, true)
	g.travel(player, Plan.ManagerSpot(side), Plan.Stage.Position)
end

local function winsOf(player: Player): number
	local data = g.call("DataService", "Get", player)
	return if type(data) == "table" and type(data.Stats) == "table" then tonumber(data.Stats.RoastWins) or 0 else 0
end

local function sendRival(player: Player)
	local list = Plan.RivalsFor(winsOf(player))
	local rival = list[rnd(#list)]
	setSide("B", nil, rival, "npc:" .. rival.Id, rival.Name)
end

local function begin()
	for side, f in sides do
		state:SetAttribute(side .. "Hint", table.concat(f.Weak.Hint, ","))
		if f.Player then
			f.Player:SetAttribute("RoastWaiting", nil)
			f.Player:SetAttribute("InRoast", side)
		end
	end
	state:SetAttribute("Seed", math.random(0, 9999))
	setPhase("Intro", C.IntroSeconds)
	Sounds.PlayAt("BattleStart", Plan.Stage.Position)
end

----------------------------------------------------------------------
-- Rounds
----------------------------------------------------------------------
local function nextRound()
	round += 1
	table.clear(cheers)
	wish = Plan.Topics[rnd(#Plan.Topics)].Id
	state:SetAttribute("Round", round)
	state:SetAttribute("Wish", wish)
	state:SetAttribute("Crowd", nil)
	for side, f in sides do
		local victim = sides[Plan.Other(side)]
		f.Hand = Plan.Hand(victim.Weak, round, f.Said, rnd)
		f.Pick = nil
		f.PickAt = g.now() + 2 + math.random() * 4
		for _, name in { "Picked", "Line", "Gain", "Kind", "Cheers" } do
			state:SetAttribute(side .. name, nil)
		end
		if f.Player then
			f.Player:SetAttribute("RoastPick", nil)
			f.Player:SetAttribute("RoastHand", table.concat(f.Hand, ","))
		end
	end
	setPhase("Pick", C.PickSeconds)
end

local function gainOf(side: string, i: number): (number, string)
	local f = sides[side]
	return Plan.Score(f.Hand[i], sides[Plan.Other(side)].Weak, wish, f.Said, round)
end

local function choose(side: string, i: number)
	sides[side].Pick = i
	state:SetAttribute(side .. "Picked", true)
end

local function rivalPick(side: string)
	local f = sides[side]
	local best = rnd(#f.Hand)
	if math.random() < f.Rival.Skill then
		for i in f.Hand do
			if (gainOf(side, i)) > (gainOf(side, best)) then
				best = i
			end
		end
	end
	choose(side, best)
end

-- who talks first changes every round
local function first(): string
	return if round % 2 == 1 then "A" else "B"
end

local function say(side: string)
	local f = sides[side]
	local i = f.Pick or 1
	local gain, kind = gainOf(side, i)
	local line = f.Hand[i]
	table.insert(f.Said, line)
	f.Score += gain
	state:SetAttribute(side .. "Gain", gain)
	state:SetAttribute(side .. "Kind", kind)
	state:SetAttribute(side .. "Line", line)
	state:SetAttribute(side .. "Score", f.Score)
	setPhase("Say" .. side, C.SaySeconds)
end

local function tally()
	local crowd = Plan.CrowdPick(state:GetAttribute("ACheers") or 0, state:GetAttribute("BCheers") or 0)
	if crowd then
		sides[crowd].Score += C.CrowdPoints
		state:SetAttribute(crowd .. "Score", sides[crowd].Score)
	end
	state:SetAttribute("Crowd", crowd)
	setPhase("Score", C.ScoreSeconds)
end

----------------------------------------------------------------------
-- The end
----------------------------------------------------------------------
local function pay(player: Player, won: boolean): string
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local cash = math.max(if won then C.WinCashMin else C.LoseCashMin, math.floor(income * (if won then C.WinSeconds else C.LoseSeconds)))
	g.call("DataService", "AddCash", player, cash)
	g.call("LevelService", "AddXP", player, if won then C.WinFame else C.LoseFame, "Roast")
	return "$" .. Config.FormatNumber(cash)
end

local function finish(quitter: string?)
	local now = g.now()
	local a, b = sides.A, sides.B
	local winner = if quitter then Plan.Other(quitter) elseif a.Score > b.Score then "A" elseif b.Score > a.Score then "B" else "Draw"
	state:SetAttribute("Winner", winner)
	state:SetAttribute("Quit", if quitter then state:GetAttribute(quitter .. "Name") else nil)
	state:SetAttribute("ASore", a.Weak.Sore)
	state:SetAttribute("BSore", b.Weak.Sore)
	local pair = math.min(a.UserId, b.UserId) .. ":" .. math.max(a.UserId, b.UserId)
	local vsPlayer = a.Player ~= nil and b.Player ~= nil
	local pairRests = vsPlayer and now - (pairPaidAt[pair] or -math.huge) < C.PairRest
	for side, f in sides do
		local player = f.Player
		if player and player.Parent == Players and side ~= quitter then
			local won = winner == side
			local data = g.call("DataService", "Get", player)
			-- a rival who runs away at once is not a win to brag about
			if won and f.Picks >= C.MinPicks and type(data) == "table" and type(data.Stats) == "table" then
				data.Stats.RoastWins = (tonumber(data.Stats.RoastWins) or 0) + 1
				g.call("DataService", "QueuePush", player)
			end
			if f.Picks < C.MinPicks then
				g.notify(player, "Pick your own lines to earn something!")
			elseif pairRests then
				g.notify(player, "Rematch for fun! Somebody new pays again.")
			elseif now - (paidAt[f.UserId] or -math.huge) < C.PaidRest then
				g.notify(player, `Just for fun this time! Next paid battle in {math.ceil((C.PaidRest - now + paidAt[f.UserId]) / 60)} min.`)
			else
				paidAt[f.UserId] = now
				if vsPlayer then
					pairPaidAt[pair] = now
				end
				local got = pay(player, won)
				g.notify(player, if won then `Best roast in town! {got}` else `Well roasted! {got} for the show`, GREEN)
				if won then
					g.call("NewsService", "Report", "roast", player, { n = f.Score })
				end
			end
		end
		if player then
			player:SetAttribute("InRoast", nil) -- free to go, the show ends without them
			player:SetAttribute("RoastHand", nil)
			player:SetAttribute("RoastPick", nil)
		end
	end
	for fan in fans do
		if fan.Parent == Players and now - (fanPaidAt[fan.UserId] or -math.huge) >= C.PaidRest then
			fanPaidAt[fan.UserId] = now
			g.call("LevelService", "AddXP", fan, C.FanFame, "Roast")
		end
	end
	setPhase("End", C.EndSeconds)
	Sounds.PlayAt("BattleWin", Plan.Stage.Position)
end

----------------------------------------------------------------------
local function signText(now: number): string
	if phase == "Idle" then
		return "ROAST PIT\n" .. (if now < readyAt then "SWEEPING UP THE JOKES..." else "WORDS ONLY. NOTHING TO LOSE!")
	elseif phase == "Wait" then
		return `{state:GetAttribute("AName")} WANTS A RIVAL!\nANSWER AT THE DESK: {math.max(0, math.ceil(endsAt - now))}`
	end
	local score = `{state:GetAttribute("AScore")} : {state:GetAttribute("BScore")}`
	if phase == "Intro" then
		return `{state:GetAttribute("AName")}\nVS {state:GetAttribute("BName")}`
	elseif phase == "End" then
		local winner = state:GetAttribute("Winner")
		return (if winner == "Draw" then "IT'S A DRAW!" else `{state:GetAttribute(winner .. "Name")} WINS!`) .. "\n" .. score
	end
	return `{score}\n` .. (if round == C.Rounds then "LAST ROUND: DOUBLE!" else `ROUND {round} OF {C.Rounds}`)
end

local function step()
	local now = g.now()
	for _, player in Players:GetPlayers() do
		local here = if atPit(player) then true else nil
		if player:GetAttribute("AtRoast") ~= here then
			player:SetAttribute("AtRoast", here)
		end
	end
	if phase == "Wait" then
		local host = sides.A.Player :: Player
		if not atPit(host) or g.travelRefusal(host) then -- walked off, or picked up loot meanwhile
			toIdle()
		elseif now >= endsAt then
			sendRival(host)
			begin()
		end
	elseif phase ~= "Idle" and phase ~= "End" then
		for _, side in Plan.Sides do
			local player = sides[side].Player
			if player and not atPit(player) then
				finish(side)
				break
			end
		end
	end
	if phase == "Intro" and now >= endsAt then
		nextRound()
	elseif phase == "Pick" then
		local waiting = false
		for side, f in sides do
			if not f.Pick and f.Rival and now >= f.PickAt then
				rivalPick(side)
			elseif not f.Pick and now >= endsAt then
				choose(side, rnd(#f.Hand)) -- too slow: something comes out anyway
			end
			waiting = waiting or f.Pick == nil
		end
		if not waiting then
			say(first())
		end
	elseif (phase == "SayA" or phase == "SayB") and now >= endsAt then
		if phase == "Say" .. first() then
			say(Plan.Other(first()))
		else
			tally()
		end
	elseif phase == "Score" and now >= endsAt then
		if round < C.Rounds then
			nextRound()
		else
			finish(nil)
		end
	elseif phase == "End" and now >= endsAt then
		toIdle()
	end
	setSign(signText(now))
end
RoastService._step = step -- for tests/roast_test

----------------------------------------------------------------------
-- What clients ask for
----------------------------------------------------------------------
-- the picture of an own influencer, nil = not theirs
local function pictureOf(player: Player, uid: any): string?
	local data = g.call("DataService", "Get", player)
	local all = type(data) == "table" and data.Influencers
	local rec = type(all) == "table" and type(uid) == "string" and all[uid]
	if type(rec) ~= "table" or not Config.Influencers[rec.Id] then
		return nil
	end
	return Retinue.Encode({ { Uid = uid, Id = rec.Id, Mutation = rec.Mutation, Copies = rec.Copies } }, function(id)
		return Closet.WearOf(data, id)
	end, 1)
end

-- "Open" = wait for a rival, "Npc" = no waiting, "Answer" = go against the one who waits
local function onEnter(player: Player, action: string, uid: any)
	local now = g.now()
	if now - (lastAsk[player] or -math.huge) < 0.5 then
		return
	end
	lastAsk[player] = now
	local picture = pictureOf(player, uid)
	local why: string?
	if not picture then
		why = "Pick your influencer again!"
	elseif action == "Answer" then
		why = if phase ~= "Wait" or sides.A.Player == player then "Too late, somebody else was faster!" else nil
		local host = if phase == "Wait" then sides.A.Player else nil
		if host and g.travelRefusal(host) then
			why = "They are busy, try again in a moment!"
		end
	elseif phase ~= "Idle" then
		why = if phase == "Wait" then "Somebody waits for a rival. Answer them!" else "A battle is on. You are next!"
	elseif now < readyAt then
		why = "One moment, the ducks sweep the stage!"
	end
	why = why or g.travelRefusal(player)
	if why or not picture then
		g.notify(player, why or "")
		return
	end
	local side = if action == "Answer" then "B" else "A"
	if side == "A" then
		clear()
	end
	setSide(side, player, nil, picture, player.DisplayName)
	bring(player, side)
	if action == "Open" then
		player:SetAttribute("RoastWaiting", true)
		setPhase("Wait", C.WaitSeconds)
	else
		if action == "Npc" then
			sendRival(player)
		end
		begin()
	end
end

local function onPick(player: Player, i: any)
	local side = player:GetAttribute("InRoast")
	local f = side and sides[side]
	if phase ~= "Pick" or not f or f.Player ~= player or f.Pick or type(i) ~= "number" or not f.Hand[i] then
		return
	end
	f.Picks += 1
	player:SetAttribute("RoastPick", i)
	choose(side, i)
end

local function onCheer(player: Player, side: any)
	local rounds = phase == "Pick" or phase == "SayA" or phase == "SayB"
	if not rounds or (side ~= "A" and side ~= "B") or player:GetAttribute("InRoast") or cheers[player] then
		return
	end
	local char = atPit(player)
	if not char or char:GetAttribute("Knocked") then
		return
	end
	cheers[player] = side
	fans[player] = true
	player:SetAttribute("RoastCheered", `{state:GetAttribute("Seed")}:{round}`)
	state:SetAttribute(side .. "Cheers", (state:GetAttribute(side .. "Cheers") or 0) + 1)
end

function RoastService.ForceStart(a: any, b: any): boolean
	local player: Player = if a == RoastService then b else a
	local best = (g.call("InfluencerService", "GetPlaced", player) or {})[1]
	local picture = best and pictureOf(player, best.Uid)
	if not picture or g.travelRefusal(player) then
		return false
	end
	clear()
	setSide("A", player, nil, picture, player.DisplayName)
	bring(player, "A")
	sendRival(player)
	begin()
	return true
end

----------------------------------------------------------------------
function RoastService:Init()
	state = Instance.new("Configuration")
	state.Name = "RoastState"
	state:SetAttribute("Phase", "Idle")
	state:SetAttribute("Round", 0)
	state:SetAttribute("ReadyAt", 0)
	state.Parent = ReplicatedStorage
	Remotes.Event("Roast").OnServerEvent:Connect(function(player: Player, action: any, arg: any)
		if not C.Enabled then
			return
		elseif action == "Open" or action == "Npc" or action == "Answer" then
			onEnter(player, action, arg)
		elseif action == "Pick" then
			onPick(player, arg)
		elseif action == "Cheer" then
			onCheer(player, arg)
		elseif action == "Leave" and phase == "Wait" and sides.A.Player == player then
			toIdle()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		cheers[player], fans[player], lastAsk[player] = nil, nil, nil
	end) -- a fighter who left is noticed by step
end

function RoastService:Start()
	task.wait(3) -- the map is built in MapService:Start
	setSign = g.board("RoastSign")
	local map = workspace:FindFirstChild("Map")
	local desk = map and map:FindFirstChild("RoastDesk", true)
	if desk and C.Enabled then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "RoastPrompt"
		prompt.ActionText = "Roast somebody"
		prompt.ObjectText = "Roast Pit"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = desk
		prompt.Triggered:Connect(function(player: Player)
			Remotes.Event("Roast"):FireClient(player, "Open")
		end)
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[RoastService] step: " .. tostring(err))
			pcall(toIdle) -- never leave somebody locked in a broken battle
		end
	end
end

return RoastService
