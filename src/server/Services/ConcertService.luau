-- ConcertService: influencer concerts. A player picks 2-4 of their influencers, they become a band with a silly name and
-- play one song on the stage on the north edge of the hub. Everybody can come, dance and throw roses or tomatoes.
-- Rules, places and texts: Shared/ConcertPlan, numbers: Config.Concert.
--
-- Idle -> Intro (the band drops in) -> Show (hype counts) -> End (verdict, rewards) -> Idle (the stage rests RestSeconds).
-- * THE RULE: the band on stage is only a picture. The service reads the records once, at the booking, and never changes
--   them: the influencers stay in the base, keep earning and can be sold, traded or stolen during the show. When the
--   owner leaves, the show goes on without them.
-- * Hype comes from what the audience does: dancing (any emote), throwing, a little for watching. The owner counts too, so
--   an empty server also works.
-- * Rewards: the owner by hype, everybody who took part a fixed one, the best fan some Fame more.
-- * Not while the server boss is on (nobody would come).
--
-- State for clients: ReplicatedStorage.ConcertState attributes Phase, StartAt (of the phase), EndsAt, ReadyAt (server time),
-- Band (Retinue.Encode, singer first), BandName, Seed, Track (number in MusicConfig.Playlists.Concert), OwnerId, OwnerName,
-- Hype (0..1), Roses, Tomatoes, TopFan, Best (text). Player attributes: BandOnStage, AtConcert, ShowReadyAt.
-- API: ForceStart(player) -> boolean (their best influencers play at once, also during another show)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Vacations = require(ReplicatedStorage.Shared.Vacations)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local MusicConfig = require(ReplicatedStorage.Shared.MusicConfig)
local Closet = require(ReplicatedStorage.Shared.Closet)
local Retinue = require(ReplicatedStorage.Shared.Retinue)
local Plan = require(ReplicatedStorage.Shared.ConcertPlan)
local IslandGame = require(script.Parent.Parent.IslandGame)

local ConcertService = {}

local C = Config.Concert
local TICK = 0.2
local PINK = Color3.fromRGB(255, 110, 200)
local GREEN = Color3.fromRGB(90, 230, 110)

local g = IslandGame.new("ConcertService", "🎸", PINK)

type Fan = { Points: number, Throws: number, ThrownAt: number }

local state: Configuration
local setSign: (string) -> () = function() end
local phase = "Idle"
local endsAt = 0
local readyAt = 0 -- of the stage
local lastStep = 0
local owner: Player? = nil
local bandSize = 0
local fans: { [Player]: Fan } = {}
local ownerRest: { [number]: number } = {} -- user id -> server time; by id, so rejoining doesn't reset it
local lastJoin: { [Player]: number } = {}
local bestHype = 0

local function setPhase(name: string, now: number, seconds: number)
	phase = name
	endsAt = now + seconds
	state:SetAttribute("StartAt", now)
	state:SetAttribute("EndsAt", endsAt)
	state:SetAttribute("Phase", name)
	workspace:SetAttribute("ConcertActive", if name == "Idle" then nil else true) -- for events that must not overlap
end

local function fanOf(player: Player): Fan
	local fan = fans[player]
	if not fan then
		fan = { Points = 0, Throws = 0, ThrownAt = -math.huge }
		fans[player] = fan
	end
	return fan
end

-- on foot, awake and close to the stage
local function inAudience(player: Player): Model?
	local char, hum, root = g.parts(player)
	if char and hum and root and not hum.SeatPart and Plan.AtShow(root.Position) then
		return char
	end
	return nil
end

local function hype(): number
	local points = 0
	for _, fan in fans do
		points += fan.Points
	end
	return Plan.Hype(points)
end

local function add(name: string)
	state:SetAttribute(name, (state:GetAttribute(name) or 0) + 1)
end

----------------------------------------------------------------------
-- The show
----------------------------------------------------------------------
local function clearOwner()
	if owner then
		owner:SetAttribute("BandOnStage", nil)
		owner = nil
	end
end

local function start(player: Player, records: { any }, seed: number)
	local now = g.now()
	local data = g.call("DataService", "Get", player)
	local ids = {}
	for i, rec in records do
		ids[i] = rec.Id
	end
	clearOwner()
	table.clear(fans)
	owner, bandSize = player, #records
	player:SetAttribute("BandOnStage", true)
	state:SetAttribute("Band", Retinue.Encode(records, function(uid)
		return Closet.WearOf(data, uid)
	end, #Plan.Roles))
	state:SetAttribute("BandName", Plan.BandName(ids, seed))
	state:SetAttribute("Seed", seed)
	state:SetAttribute("Track", math.random(1, #MusicConfig.Playlists.Concert))
	state:SetAttribute("OwnerId", player.UserId)
	state:SetAttribute("OwnerName", player.DisplayName)
	state:SetAttribute("Hype", 0)
	state:SetAttribute("Roses", 0)
	state:SetAttribute("Tomatoes", 0)
	state:SetAttribute("TopFan", nil)
	setPhase("Intro", now, C.IntroSeconds)
	Sounds.PlayAt("BattleStart", Plan.Spot(1).Position)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			-- true = news from the map, people in the tutorial don't get it
			Remotes.Event("Notify"):FireClient(other, `🎸 {state:GetAttribute("BandName")} plays on the hub! Tap JOIN and bring tomatoes!`, PINK, 5, true)
		end
	end
end

local function cash(player: Player, seconds: number, min: number): string
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local amount = math.max(min, math.floor(income * seconds))
	g.call("DataService", "AddCash", player, amount)
	return "$" .. Config.FormatNumber(amount)
end

local function finish(now: number)
	local final = hype()
	local name = tostring(state:GetAttribute("BandName"))
	state:SetAttribute("Hype", final)
	local top: Player? = nil
	for player, fan in fans do
		if player.Parent == Players and player ~= owner and fan.Points >= C.FanPoints and fan.Points > (if top then fans[top].Points else 0) then
			top = player
		end
	end
	state:SetAttribute("TopFan", if top then top.DisplayName else nil)
	for player, fan in fans do
		if player ~= owner and player.Parent == Players and fan.Points >= C.FanPoints then
			local got = cash(player, C.FanSeconds, C.FanCashMin)
			g.call("LevelService", "AddXP", player, C.FanFame + (if player == top then C.TopFanFame else 0), "Concert")
			g.notify(player, if player == top then `You are the BIGGEST FAN of {name}! {got}` else `Thanks for coming to {name}! {got}`, GREEN)
		end
	end
	if owner and owner.Parent == Players then
		g.call("StatsService", "Add", owner, "Concerts")
		local got = cash(owner, C.OwnerSeconds + C.HypeSeconds * final, C.OwnerCashMin)
		g.call("LevelService", "AddXP", owner, math.floor(C.OwnerFame + C.HypeFame * final), "Concert")
		g.notify(owner, `Tickets sold! {name} earned you {got}`, GREEN)
		if final >= C.NewsHype then
			g.call("NewsService", "Report", "concert", nil, { i = name, n = math.floor(final * 100) })
		end
	end
	if final > bestHype then
		bestHype = final
		state:SetAttribute("Best", `{name}, {math.floor(final * 100)}%`)
	end
	setPhase("End", now, C.EndSeconds)
	Sounds.PlayAt("Firework", Plan.Spot(1).Position)
end

local function step()
	local now = g.now()
	local dt = math.clamp(now - lastStep, 0, 1)
	lastStep = now
	local on = phase ~= "Idle"
	for _, player in Players:GetPlayers() do
		local char = if on then inAudience(player) else nil
		local here = if char then true else nil
		if player:GetAttribute("AtConcert") ~= here then
			player:SetAttribute("AtConcert", here)
		end
		if char and phase == "Show" then
			fanOf(player).Points += dt * (if char:GetAttribute("Emote") then C.DancePerSecond else C.WatchPerSecond)
		end
	end
	if phase == "Idle" then
		local best = state:GetAttribute("Best")
		setSign(
			(if now < readyAt then "SOUNDCHECK... " .. math.ceil(readyAt - now) else "YOUR BAND COULD BE HERE!")
				.. "\n"
				.. (if best then "BEST SHOW: " .. best else "BOOK A SHOW AT THE RED DESK")
		)
		return
	end
	local name = tostring(state:GetAttribute("BandName"))
	if phase == "Intro" then
		setSign(`TONIGHT ONLY:\n{name}`)
		if now >= endsAt then
			setPhase("Show", now, C.ShowSeconds)
		end
	elseif phase == "Show" then
		local value = math.floor(hype() * 100) / 100
		if state:GetAttribute("Hype") ~= value then
			state:SetAttribute("Hype", value)
		end
		setSign(`{name}\nHYPE {math.floor(value * 100)}%`)
		if now >= endsAt then
			finish(now)
		end
	elseif phase == "End" then
		local verdict = Plan.Verdict(state:GetAttribute("Hype") or 0, state:GetAttribute("Roses") or 0, state:GetAttribute("Tomatoes") or 0)
		setSign(`{verdict.Title}\nHYPE {math.floor((state:GetAttribute("Hype") or 0) * 100)}%`)
		if now >= endsAt then
			clearOwner()
			readyAt = now + C.RestSeconds
			state:SetAttribute("ReadyAt", readyAt)
			setPhase("Idle", now, 0)
		end
	end
end
ConcertService._step = step -- for tests/concert_test

----------------------------------------------------------------------
-- What clients ask for
----------------------------------------------------------------------
-- the picked records in that order, nil = something is wrong with the list
local function recordsOf(player: Player, uids: any): { any }?
	local data = g.call("DataService", "Get", player)
	local all = type(data) == "table" and data.Influencers
	if type(uids) ~= "table" or type(all) ~= "table" or #uids < C.MinBand or #uids > #Plan.Roles then
		return nil
	end
	local out, seen = {}, {}
	for i = 1, #uids do
		local uid = uids[i]
		local rec = type(uid) == "string" and all[uid]
		if type(rec) ~= "table" or seen[uid] or Vacations.IsAway(data, uid, os.time()) or not Config.Influencers[rec.Id] then
			return nil
		end
		seen[uid] = true
		out[i] = { Uid = uid, Id = rec.Id, Mutation = rec.Mutation, Copies = rec.Copies }
	end
	return out
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return ("%d:%02d"):format(seconds // 60, seconds % 60)
end

local function join(player: Player)
	g.travel(player, Plan.JoinSpot(math.random(), math.random()), Plan.Stage.Position)
end

-- why this show can't start now (nil = it can)
local function bookRefusal(player: Player, records: { any }?, seed: any): string?
	local now = g.now()
	local rest = (ownerRest[player.UserId] or 0) - now
	if phase ~= "Idle" then
		return "Another band is on stage right now!"
	elseif now < readyAt then
		return `The stage is ready again in {clock(readyAt - now)}`
	elseif rest > 0 then
		return `Your band needs a nap: {clock(rest)}`
	elseif workspace:GetAttribute("BossActive") then
		return "Everybody is busy with the giant crab. Try after the fight!"
	elseif g.call("NewYearService", "Busy", C.IntroSeconds + C.ShowSeconds + C.EndSeconds) then
		return "Everybody looks at the sky. Try after the fireworks!"
	elseif not records or type(seed) ~= "number" or seed ~= seed or seed < 0 or seed >= Plan.Seeds then
		return "Pick your band again!"
	end
	return if inAudience(player) then nil else g.travelRefusal(player)
end

local function onBook(player: Player, uids: any, seed: any)
	local now = g.now()
	local records = recordsOf(player, uids)
	local why = bookRefusal(player, records, seed)
	if why or not records then
		g.notify(player, why or "Pick your band again!")
		return
	end
	if not inAudience(player) then
		join(player)
	end
	ownerRest[player.UserId] = now + C.IntroSeconds + C.ShowSeconds + C.EndSeconds + C.OwnerRest
	player:SetAttribute("ShowReadyAt", ownerRest[player.UserId])
	start(player, records, math.floor(seed))
end

local function onJoin(player: Player)
	local now = g.now()
	if (phase ~= "Intro" and phase ~= "Show") or now - (lastJoin[player] or -math.huge) < 1 then
		return
	end
	lastJoin[player] = now
	if inAudience(player) then
		return
	end
	local why = g.travelRefusal(player)
	if why then
		g.notify(player, why)
	else
		join(player)
	end
end

local function onThrow(player: Player, kind: any)
	if phase ~= "Show" or (kind ~= "Rose" and kind ~= "Tomato") then
		return
	end
	local char = inAudience(player)
	local fan = fanOf(player)
	local now = g.now()
	if not char or char:GetAttribute("Knocked") or now - fan.ThrownAt < C.ThrowGap then
		return
	end
	fan.ThrownAt = now
	fan.Throws += 1
	if fan.Throws <= C.ThrowMax then
		fan.Points += C.ThrowPoints
		add(if kind == "Rose" then "Roses" else "Tomatoes")
	end
	Remotes.Event("Concert"):FireAllClients("Throw", player.UserId, kind, math.random(1, bandSize))
end

function ConcertService.ForceStart(a: any, b: any): boolean
	local player: Player = if a == ConcertService then b else a
	local records = {}
	for _, rec in g.call("InfluencerService", "GetPlaced", player) or {} do
		if #records < #Plan.Roles then
			table.insert(records, rec)
		end
	end
	if #records < C.MinBand then
		return false
	end
	if not inAudience(player) and not g.travelRefusal(player) then
		join(player)
	end
	start(player, records, math.random(0, Plan.Seeds - 1))
	return true
end

----------------------------------------------------------------------
function ConcertService:Init()
	state = Instance.new("Configuration")
	state.Name = "ConcertState"
	state:SetAttribute("Phase", "Idle")
	state:SetAttribute("Hype", 0)
	state:SetAttribute("ReadyAt", 0)
	state.Parent = ReplicatedStorage
	Remotes.Event("Concert").OnServerEvent:Connect(function(player: Player, action: any, a: any, b: any)
		if not C.Enabled then
			return
		elseif action == "Book" then
			onBook(player, a, b)
		elseif action == "Join" then
			onJoin(player)
		elseif action == "Throw" then
			onThrow(player, a)
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("ShowReadyAt", ownerRest[player.UserId])
	end)
	Players.PlayerRemoving:Connect(function(player)
		fans[player], lastJoin[player] = nil, nil
		if player == owner then
			owner = nil -- the band plays on
		end
	end)
end

function ConcertService:Start()
	task.wait(3) -- the map is built in MapService:Start
	setSign = g.board("ConcertSign")
	local map = workspace:FindFirstChild("Map")
	local desk = map and map:FindFirstChild("ConcertDesk", true)
	if desk and C.Enabled then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ConcertPrompt"
		prompt.ActionText = "Book a show"
		prompt.ObjectText = "Your band"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = desk
		prompt.Triggered:Connect(function(player: Player)
			Remotes.Event("Concert"):FireClient(player, "Open")
		end)
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[ConcertService] step: " .. tostring(err))
		end
	end
end

return ConcertService
