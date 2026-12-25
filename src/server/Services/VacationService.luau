--!nonstrict
-- VacationService: influencers go on silly trips and come back with a souvenir. Places, texts, numbers and THE RULE
-- (the influencer never leaves the save, "away" is only the clock): Shared/Vacations. Window: UI/Vacations.
-- Remote "Vacation" (client -> server): ("Send", uid, destId) | ("Unpack", uid) | ("Recall", uid)
--                  (server -> client): ("Unpacked", { Id, Mutation, Dest, Souvenir, New, Cash, Crate? })
-- API (. and :): ReturnAll(player) -> number     dev console: everybody comes home now
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Vacations = require(ReplicatedStorage.Shared.Vacations)

local VacationService = {}

local TICK = 2
local COOLDOWN = 0.3
local BLUE = Color3.fromRGB(90, 200, 255)
local GOLD = Color3.fromRGB(255, 215, 60)
local ORANGE = Color3.fromRGB(255, 150, 60)

local lastAction: { [Player]: number } = {}
local cardsSeen: { [Player]: { [string]: number } } = {} -- postcards already announced in this visit
local rng = Random.new()

local function call(service: string, fn: string, ...: any): any
	local svc = Registry[service]
	if type(svc) ~= "table" or type(svc[fn]) ~= "function" then
		return nil
	end
	local ok, res = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[VacationService] %s.%s failed: %s", service, fn, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, "✈️ " .. text, color or BLUE, 4)
end

local function saveOf(player: Player): (any, any)
	local data = call("DataService", "Get", player)
	if type(data) ~= "table" or type(data.Influencers) ~= "table" then
		return nil, nil
	end
	if type(data.Vacation) ~= "table" or type(data.Vacation.Trips) ~= "table" then
		data.Vacation = Vacations.Clean(data.Vacation, os.time())
	end
	return data.Vacation, data
end

local function nameOf(id: string): string
	local inf = Config.Influencers[id]
	return if inf then inf.Name else "Somebody"
end

-- the base, the followers and the income follow who is at home
local function changed(player: Player)
	call("InfluencerService", "RefreshPlot", player)
	call("DataService", "QueuePush", player)
end

local function count(t: any): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

----------------------------------------------------------------------
-- What clients ask for
----------------------------------------------------------------------
local function send(player: Player, uid: any, destId: any)
	local save, data = saveOf(player)
	local d = type(destId) == "string" and Vacations.ById[destId]
	local rec = data and type(uid) == "string" and data.Influencers[uid]
	if not save or not d or type(rec) ~= "table" or not Config.Influencers[rec.Id] then
		return
	end
	local now = os.time()
	if save.Trips[uid] then
		notify(player, if Vacations.IsAway(data, uid, now) then "They are already on vacation!" else "Unpack their suitcase first!", ORANGE)
		return
	elseif save.Count < d.Trips then
		notify(player, `{d.Name} opens after {d.Trips} trips!`, ORANGE)
		return
	elseif count(save.Trips) >= Vacations.SpotCount(data) then
		notify(player, "All your suitcases are taken!", ORANGE)
		return
	elseif call("RewardService", "GetTutorialStep", player) ~= nil then
		notify(player, "Finish the tutorial first!", ORANGE)
		return
	elseif call("TradeService", "IsTrading", player) == true then
		notify(player, "Finish your trade first!", ORANGE)
		return
	elseif call("InfluencerService", "IsOffStand", player, uid) == true then
		notify(player, "Take them out of the Fusion Machine first!", ORANGE)
		return
	end
	local home = 0
	for id, r in Vacations.Home(data, now) do
		home += if id ~= uid and type(r) == "table" and Config.Influencers[r.Id] then 1 else 0
	end
	if home == 0 then
		notify(player, "Somebody has to stay home and work!", ORANGE)
		return
	end
	save.Trips[uid] = {
		Dest = d.Id,
		Id = rec.Id,
		Mutation = rec.Mutation or "Normal",
		Start = now,
		Back = now + Vacations.Seconds(d),
		Seed = rng:NextInteger(1, 1_000_000),
	}
	notify(player, `{nameOf(rec.Id)} is off to {d.Name}! Back in {Vacations.Length(d)}.`)
	changed(player)
end

local function unpack(player: Player, uid: any)
	local save, data = saveOf(player)
	local trip = save and type(uid) == "string" and save.Trips[uid]
	if not trip or Vacations.IsAway(data, uid, os.time()) then
		return
	end
	-- from here to the end of the rewards nothing yields before the trip is gone, so it can't be unpacked twice
	save.Trips[uid] = nil
	save.Count += 1
	local d = Vacations.ById[trip.Dest]
	if not d then
		changed(player)
		return
	end
	local item = Vacations.Draw(d, save.Souvenirs, rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
	local isNew = not save.Souvenirs[item]
	save.Souvenirs[item] = (save.Souvenirs[item] or 0) + 1
	-- also when they were sold or stolen after coming home
	local own = tonumber(call("InfluencerService", "GetRecordIncome", data.Influencers[uid] or { Id = trip.Id, Mutation = trip.Mutation })) or 0
	local cash = Vacations.Cash(d, own, tonumber(call("InfluencerService", "GetIncomePerSecond", player)) or 0)
	call("DataService", "AddCash", player, cash)
	call("LevelService", "AddXP", player, if isNew then Vacations.NewFame else Vacations.OldFame, "vacation")
	local crate: string? = nil
	if not save.Sets[d.Id] and Vacations.HasSet(d, save.Souvenirs) then
		save.Sets[d.Id] = true
		crate = d.Crate
		-- waits in the Missions tab until claimed
		call("MissionService", "AddPending", player, "Souvenirs: " .. d.Name, { Kind = "Crate", CrateId = d.Crate }, "Vacation")
		notify(player, `All souvenirs from {d.Name}! A crate waits in Missions!`, GOLD)
	end
	Remotes.Event("Vacation"):FireClient(player, "Unpacked", {
		Id = trip.Id,
		Mutation = trip.Mutation,
		Dest = d.Id,
		Souvenir = item,
		New = isNew,
		Cash = cash,
		Crate = crate,
	})
	call("DataService", "QueuePush", player)
end

-- home at once, no souvenir
local function recall(player: Player, uid: any)
	local save, data = saveOf(player)
	local trip = save and type(uid) == "string" and save.Trips[uid]
	if trip and Vacations.IsAway(data, uid, os.time()) then
		save.Trips[uid] = nil
		notify(player, `{nameOf(trip.Id)} came home early. No souvenir, a bit grumpy.`, ORANGE)
		changed(player)
	end
end

local function onAction(player: Player, action: any, uid: any, destId: any)
	local now = os.clock()
	if now - (lastAction[player] or -COOLDOWN) < COOLDOWN then
		return
	end
	lastAction[player] = now
	if action == "Send" and Vacations.Enabled then
		send(player, uid, destId)
	elseif action == "Unpack" then
		unpack(player, uid)
	elseif action == "Recall" then
		recall(player, uid)
	end
end
VacationService._action = onAction -- for tests/vacation_test

----------------------------------------------------------------------
-- News from the road
----------------------------------------------------------------------
local function step(player: Player)
	local save = saveOf(player)
	if not save then
		return
	end
	local seen = cardsSeen[player]
	if not seen then
		seen = {}
		cardsSeen[player] = seen
	end
	for uid in seen do
		if not save.Trips[uid] then
			seen[uid] = nil
		end
	end
	local now = os.time()
	local back = {}
	for uid, trip in save.Trips do
		if now >= trip.Back then
			if not trip.Home then
				trip.Home = true -- said once, also for those who came back while the player was gone
				table.insert(back, trip)
			end
			continue
		end
		local cards = Vacations.Arrived(trip, now)
		if seen[uid] and cards > seen[uid] then
			notify(player, `A postcard from {nameOf(trip.Id)}! Look in Travel.`)
		end
		seen[uid] = cards
	end
	if #back > 0 then
		local text = if #back == 1
			then `{nameOf(back[1].Id)} is back from {Vacations.ById[back[1].Dest].Name}! Unpack the suitcase!`
			else `{#back} influencers are back from vacation! Unpack the suitcases!`
		notify(player, text, GOLD)
		changed(player)
	end
end
VacationService._step = step

function VacationService.ReturnAll(...: any): number
	local player = if (...) == VacationService then select(2, ...) else (...)
	local save = saveOf(player)
	local n = 0
	for _, trip in if save then save.Trips else {} do
		if trip.Back > os.time() then
			trip.Back = os.time()
			n += 1
		end
	end
	if n > 0 then
		step(player)
	end
	return n
end

function VacationService:Init()
	Remotes.Event("Vacation").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAction[player], cardsSeen[player] = nil, nil
	end)
end

function VacationService:Start()
	while true do
		task.wait(TICK)
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(step, player)
			if not ok then
				warn("[VacationService] step: " .. tostring(err))
			end
		end
	end
end

return VacationService
