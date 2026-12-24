-- TradeUpService: kilku influencerów (TradeUp.Cost) jednej rzadkości z jednej skrzynki -> 1 influencer następnej
-- rzadkości z tej samej skrzynki. Zasady i pule: Shared/TradeUp.
--   Remote TradeUp: klient -> serwer (crateId, rarity, picks: { [uid] = kopie })
--                   serwer -> klient (result: { Id, Mutation, Rarity, IsNew, Copies, Stars, StarUp, Cash } | nil) nil = odmowa
-- Cała wymiana (walidacja, zabranie, dodanie) idzie bez yieldów, więc nic nie da się zduplikować.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local TradeUp = require(ReplicatedStorage.Shared.TradeUp)

local COOLDOWN = 0.5
local REVEAL = 21.5 -- s: koło (ok. 11) + animacja gacha nowej postaci (10.6) u gracza; powiadomienie "NEW in Index" nie może zdradzić wyniku
local ORANGE = Color3.fromRGB(255, 170, 40)

local TradeUpService = {}

local rng = Random.new()
local lastUse: { [Player]: number } = {}
local NotifyEvent: RemoteEvent
local TradeUpEvent: RemoteEvent

local function call(service: string, fn: string, ...: any): (boolean, any, any)
	local svc = Registry[service]
	if not svc or type(svc[fn]) ~= "function" then
		return false, nil, nil
	end
	local ok, a, b = pcall(svc[fn], ...)
	if not ok then
		warn(string.format("[TradeUpService] %s.%s failed: %s", service, fn, tostring(a)))
	end
	return ok, a, b
end

local function run(player: Player, crateId: any, rarity: any, picks: any): (any, string?)
	local _, data = call("DataService", "Get", player)
	if type(data) ~= "table" or type(data.Influencers) ~= "table" then
		return nil, "Still loading..."
	end
	local _, trading = call("TradeService", "IsTrading", player)
	if trading == true then
		return nil, "Finish your trade first."
	end
	local _, battle = call("ArenaService", "IsInBattle", player)
	if battle == true then
		return nil, "Can't trade up during an Arena battle."
	end
	local nextRarity, mutation = TradeUp.Check(data.Influencers, crateId, rarity, picks)
	if not nextRarity then
		return nil, mutation
	end
	local results = TradeUp.Pool(crateId, nextRarity) -- czysty los, równe szanse
	local id = results[rng:NextInteger(1, #results)]
	local isNew = not (type(data.Discovered) == "table" and data.Discovered[id])

	local okTake, taken = call("InfluencerService", "TakeCopies", player, picks)
	if not okTake or taken ~= true then
		return nil, "An influencer is no longer available."
	end
	local _, record, info = call("InfluencerService", "AddInfluencer", player, id, mutation, { Quiet = true, NotifyDelay = REVEAL })
	if type(record) ~= "table" then
		-- nie powinno się zdarzyć (id i dane sprawdzone wyżej); zostaw ślad w logu
		warn(string.format("[TradeUpService] reward %s for %s failed", id, player.Name))
		return nil, "Something went wrong, try again."
	end
	data.Stats = data.Stats or {}
	data.Stats.TradeUps = (tonumber(data.Stats.TradeUps) or 0) + 1
	task.spawn(call, "DataService", "SaveNow", player)
	return {
		Id = id,
		Mutation = mutation,
		Rarity = nextRarity,
		IsNew = isNew,
		Copies = Config.SanitizeCopies(record.Copies),
		Stars = Config.StarsFromCopies(record.Copies),
		StarUp = type(info) == "table" and info.Duplicate == true and info.StarUp == true,
		Cash = if type(info) == "table" then tonumber(info.OverflowCash) or 0 else 0, -- duplikat kogoś z MAX★
	}, nil
end

function TradeUpService:Init()
	NotifyEvent = Remotes.Event("Notify")
	TradeUpEvent = Remotes.Event("TradeUp")
	TradeUpEvent.OnServerEvent:Connect(function(player: Player, crateId: any, rarity: any, picks: any)
		local now = os.clock()
		local result, why = nil, "Slow down!"
		if now - (lastUse[player] or 0) >= COOLDOWN then
			lastUse[player] = now
			result, why = run(player, crateId, rarity, picks)
		end
		if player.Parent ~= Players then
			return
		end
		if not result then
			NotifyEvent:FireClient(player, why, ORANGE, 4)
		end
		TradeUpEvent:FireClient(player, result)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastUse[player] = nil
	end)
end

return TradeUpService
