-- FireworkService: buying and shooting fireworks (list, prices, limits: Shared/Fireworks). Only for show.
--   * Remote "FireworkAction" (client): ("Buy", id) | ("Launch", id). Stock is in data.Fireworks, one use each.
--   * Remote "FireworkLaunch" (to all): ({ Id, Feet, Look, At }). Every client draws it by itself (UI/FireworkSky).
--   * Limits: one firework per player at a time plus a short rest, MaxInAir on the whole server.
-- API: Give(player, { [id] = count })
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IslandGame = require(script.Parent.Parent.IslandGame)
local Fireworks = require(ReplicatedStorage.Shared.Fireworks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local FireworkService = {}

local ACTIONS_PER_SECOND = 8
local LEAD = 0.15 -- s: everybody gets the message before the rocket starts
local STAND = 3 -- root over the feet
local NEWS_PRICE = 50_000_000 -- VIRALO NEWS writes about these
local ORANGE = Color3.fromRGB(255, 170, 60)
local RED = Color3.fromRGB(255, 90, 90)

local g = IslandGame.new("FireworkService", "🎆", Color3.fromRGB(255, 196, 40))
local actions: { [Player]: { At: number, N: number } } = setmetatable({}, { __mode = "k" }) :: any
local readyAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local air: { number } = {} -- when each firework in the sky is over

-- data.Fireworks, repaired in place (nil until the save is loaded)
local function stockOf(player: Player): ({ [string]: number }?, any)
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" then
		return nil, nil
	end
	if type(data.Fireworks) ~= "table" then
		data.Fireworks = {}
	end
	if type(data.Fireworks.Stock) ~= "table" then
		data.Fireworks.Stock = {}
	end
	return data.Fireworks.Stock, data
end

local function buy(player: Player, def: any)
	local stock, data = stockOf(player)
	if not stock then
		return
	end
	local have = Fireworks.Count(data, def.Id)
	if have >= Fireworks.MaxStock then
		g.nag(player, "Your pockets are full. Shoot some first!", ORANGE)
	elseif g.call("DataService", "SpendCash", player, def.Price) ~= true then
		g.nag(player, "Not enough cash for " .. def.Name .. "!", RED)
	else
		stock[def.Id] = have + 1
	end
end

local function launch(player: Player, def: any)
	local stock, data = stockOf(player)
	local char, _, root = g.parts(player)
	if not stock or not char or not root then
		return
	end
	local have = Fireworks.Count(data, def.Id)
	if have < 1 then
		return
	end
	local now = g.now()
	for i = #air, 1, -1 do
		if now >= air[i] then
			table.remove(air, i)
		end
	end
	if now < (readyAt[player] or 0) then
		g.nag(player, "One at a time! Enjoy the view.", ORANGE)
		return
	elseif SpecialArea(char) or char:GetAttribute("Knocked") then
		g.nag(player, "Not right now!", ORANGE)
		return
	elseif #air >= Fireworks.MaxInAir then
		g.nag(player, "The sky is full! Try again in a second.", ORANGE)
		return
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local seconds = Fireworks.Seconds(def)
	stock[def.Id] = have - 1 -- stays in the table as 0: a missing one means "never had it"
	readyAt[player] = now + seconds + Fireworks.Rest
	table.insert(air, now + seconds + Fireworks.Rest)
	Remotes.Event("FireworkLaunch"):FireAllClients({ Id = def.Id, Feet = root.Position - Vector3.new(0, STAND, 0), Look = look, At = now + LEAD, UserId = player.UserId })
	if def.Price >= NEWS_PRICE then
		g.call("NewsService", "Report", "firework", player, { i = def.Name })
	end
end

local function onAction(player: Player, action: any, id: any)
	local now = g.now()
	local window = actions[player]
	if not window or now - window.At >= 1 then
		window = { At = now, N = 0 }
		actions[player] = window
	end
	window.N += 1
	local def = if type(id) == "string" then Fireworks.ById[id] else nil
	if window.N > ACTIONS_PER_SECOND or not def then
		return
	end
	if action == "Buy" then
		buy(player, def)
	elseif action == "Launch" then
		launch(player, def)
	else
		return
	end
	g.call("DataService", "QueuePush", player)
end
FireworkService._action = onAction -- for tests/fireworks_test

function FireworkService.Give(a: any, b: any, c: any): boolean
	local player, what = a, b
	if a == FireworkService then
		player, what = b, c
	end
	local stock, data = stockOf(player)
	if not stock then
		return false
	end
	for id, count in what do
		stock[id] = math.min(Fireworks.MaxStock, Fireworks.Count(data, id) + count)
	end
	g.call("DataService", "QueuePush", player)
	return true
end

function FireworkService:Init()
	Remotes.Event("FireworkAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player)
		actions[player], readyAt[player] = nil, nil
	end)
end

return FireworkService
