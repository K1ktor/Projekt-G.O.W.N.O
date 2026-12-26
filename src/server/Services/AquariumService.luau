-- AquariumService: which catches swim in the aquarium of a base (Shared/Aquarium), and tapping its glass / feeding.
-- The tank and the fish exist only on the clients (Aquariums.client). Looks only: no cash, no Fame, no luck.
--
-- Player attributes: Aquarium ("id:kg:name|..." = who swims there, nil = no tank yet), AquariumTap and
--   AquariumFed ("server time;x in the tank;name of the visitor"), read by every client.
-- Remote AquariumAction (client -> server): "Toggle" (catch id: in or out), "Rename" (catch id),
--   "Tap" / "Feed" (owner's UserId, x). Everybody may tap and feed, in every base.
-- Saved: data.Aquarium = { Fish = { { Id, Name } }, Set = true }. Set = it was filled once, so an empty tank stays empty.
--   New kinds move in by themselves while there is room. Survives a rebirth like the fishing book.
-- API (. and :): OnCatch(player, id, isNew) by CloudFishingService, DevShow(player)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Fishing = require(ReplicatedStorage.Shared.CloudFishing)
local Plan = require(ReplicatedStorage.Shared.Aquarium)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local AquariumService = {}

local BLUE = Color3.fromRGB(90, 220, 255)
local EDIT_GAP = 0.15 -- s between two changes of the tank
local g = IslandGame.new("AquariumService", "🐠", BLUE)
local lastEdit: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local rests: { [Player]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any -- by owner of the tank

local function saveOf(player: Player): (any, any)
	local data = g.call("DataService", "Get", player)
	if not data then
		return nil, nil
	end
	local log = if type(data.Fishing) == "table" and type(data.Fishing.Log) == "table" then data.Fishing.Log else {}
	if type(data.Aquarium) ~= "table" then
		data.Aquarium = {}
	end
	return data.Aquarium, log
end

local function publish(player: Player, save: any, log: any)
	player:SetAttribute("Aquarium", if Plan.Caught(log) > 0 then Plan.Encode(save.Fish, log) else nil)
end

local function moveIn(save: any, id: string)
	table.insert(save.Fish, { Id = id, Name = Plan.NewName(save.Fish, math.random()) })
end

local function open(player: Player)
	local save, log = saveOf(player)
	if not save then
		return
	end
	save.Fish = Plan.Clean(save.Fish, log)
	if not save.Set and Plan.Caught(log) > 0 then
		save.Set = true
		for _, id in Plan.Sorted(log) do -- somebody who fished before there was an aquarium
			if #save.Fish >= Plan.Slots(log) then
				break
			end
			moveIn(save, id)
		end
	end
	publish(player, save, log)
end

function AquariumService.OnCatch(...: any)
	local args = { ... }
	if args[1] == AquariumService then
		table.remove(args, 1)
	end
	local player, id, isNew = args[1], args[2], args[3]
	local save, log = saveOf(player)
	if not save or type(log[id]) ~= "table" then
		return
	end
	save.Fish = Plan.Clean(save.Fish, log)
	save.Set = true
	if isNew and #save.Fish < Plan.Slots(log) then
		moveIn(save, id)
		g.notify(player, ('%s moved into the aquarium in your base! Its name is now "%s".'):format(Fishing.ById[id].Name, Plan.Names[save.Fish[#save.Fish].Name]))
	end
	publish(player, save, log) -- also a new record of somebody who already swims there
end

local function indexOf(list: { any }, id: any): number?
	for i, f in list do
		if f.Id == id then
			return i
		end
	end
	return nil
end

local function edit(player: Player, action: string, id: any)
	local now = g.now()
	if type(id) ~= "string" or now - (lastEdit[player] or -EDIT_GAP) < EDIT_GAP then
		return
	end
	lastEdit[player] = now
	local save, log = saveOf(player)
	if not save or not Fishing.ById[id] or type(log[id]) ~= "table" then
		return
	end
	save.Fish = Plan.Clean(save.Fish, log)
	local at = indexOf(save.Fish, id)
	if action == "Rename" then
		if not at then
			return
		end
		save.Fish[at].Name = Plan.NewName(save.Fish, math.random())
	elseif at then
		table.remove(save.Fish, at)
	elseif #save.Fish >= Plan.Slots(log) then
		g.nag(player, "The aquarium is full! Take somebody out first.")
		return
	else
		moveIn(save, id)
	end
	save.Set = true
	publish(player, save, log)
	g.call("DataService", "QueuePush", player)
end

local REST = { Tap = Plan.TapRest, Feed = Plan.FeedRest }
local ATTRIBUTE = { Tap = "AquariumTap", Feed = "AquariumFed" }

local function touch(player: Player, action: string, ownerId: any, x: any)
	if type(ownerId) ~= "number" or type(x) ~= "number" or x ~= x then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerId)
	local _, _, root = g.parts(player)
	if not owner or not root or (owner:GetAttribute("Aquarium") or "") == "" then
		return
	end
	local plot = g.call("PlotService", "GetPlot", owner)
	local base = plot and plot:FindFirstChild("Base")
	if not base then
		return
	end
	local tank = Plan.TankCFrame(base.CFrame * CFrame.new(0, base.Size.Y / 2, 0))
	if (root.Position - tank.Position).Magnitude > Plan.Reach then
		return
	end
	local now = g.now()
	local rest = rests[owner] or {}
	rests[owner] = rest
	if now < (rest[action] or 0) then
		if action == "Feed" then
			g.nag(player, "They are still chewing!")
		end
		return
	end
	rest[action] = now + REST[action]
	local half = Plan.Water.X / 2
	owner:SetAttribute(ATTRIBUTE[action], ("%.3f;%.1f;%s"):format(now, math.clamp(x, -half, half), player.DisplayName))
end

-- dev console: a tank full of record legendaries to look at, gone with the next change (nothing is saved)
function AquariumService.DevShow(a: any, b: any): boolean
	local player: Player = if a == AquariumService then b else a
	local list, log = {}, {}
	for i, page in Fishing.Pages do
		local c = page.Catches[5]
		if #list < #Plan.Needs and i % 2 == 1 then
			log[c.Id] = { N = 1, Kg = c.Kg[2] }
			table.insert(list, { Id = c.Id, Name = i })
		end
	end
	player:SetAttribute("Aquarium", Plan.Encode(list, log))
	return true
end

function AquariumService:Init()
	Remotes.Event("AquariumAction").OnServerEvent:Connect(function(player: Player, action: any, a: any, b: any)
		if action == "Toggle" or action == "Rename" then
			edit(player, action, a)
		elseif action == "Tap" or action == "Feed" then
			touch(player, action, a, b)
		end
	end)
end

function AquariumService:Start()
	Registry.DataService.Loaded:Connect(open)
	for _, player in Players:GetPlayers() do
		task.spawn(open, player)
	end
end

return AquariumService
