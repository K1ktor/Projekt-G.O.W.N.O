-- NitroService: nitro for any car, sold at the gas station on Neon Desert.
--   * A ProximityPrompt on every pump (works from the driver's seat); the client opens UI/NitroStation.
--   * Remote "NitroAction"() = fill the tank for cash. The Robux barrel comes through MonetizationService -> Grant.
--   * data.NitroFuel = boosts left, saved, shared by all cars of the player. Player attribute NitroFuel = the same for the UI.
--   * Using a boost: VehicleService (VehicleAction "Nitro") calls Take. Numbers: Config.NitroFuel.
-- API: Take(player) -> boolean ; Grant(player, boosts)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Config = require(ReplicatedStorage.Shared.Config)
local NitroFuel = require(ReplicatedStorage.Shared.NitroFuel)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local NitroService = {}

local ORANGE = Color3.fromRGB(255, 170, 60)
local GAP = 0.5 -- s between two fills

local g = IslandGame.new("NitroService", "⛽", Color3.fromRGB(255, 190, 40))
local pumps: { Vector3 } = {}
local filledAt: { [Player]: number } = {}

local function saveOf(player: Player): any
	return g.call("DataService", "Get", player)
end

local function add(player: Player, data: any, n: number)
	data.NitroFuel += n
	player:SetAttribute("NitroFuel", data.NitroFuel)
end

function NitroService.Take(a: any, b: any): boolean
	local player = if a == NitroService then b else a
	local data = saveOf(player)
	if not data or data.NitroFuel < 1 then
		return false
	end
	add(player, data, -1)
	return true
end

-- throws when the save is not there, so a Robux receipt is tried again
function NitroService.Grant(player: Player, boosts: number)
	local data = assert(saveOf(player), "player data not loaded")
	add(player, data, boosts)
	g.notify(player, ("+%d nitro! Hit the NITRO button in any car."):format(boosts))
end

local function atPump(root: BasePart): boolean
	for _, at in pumps do
		if (at - root.Position).Magnitude <= Config.NitroFuel.Reach + 8 then
			return true
		end
	end
	return false
end

local function fill(player: Player)
	local data = saveOf(player)
	local _, _, root = g.parts(player)
	local now = g.now()
	if not data or not root or now - (filledAt[player] or 0) < GAP then
		return
	end
	filledAt[player] = now
	if not atPump(root) then
		g.nag(player, "Drive up to a pump first!", ORANGE)
		return
	end
	if data.NitroFuel >= Config.NitroFuel.Tank then
		g.nag(player, "The tank is already full!", ORANGE)
		return
	end
	local income = tonumber(g.call("InfluencerService", "GetIncomePerSecond", player)) or 0
	local n, price = NitroFuel.Fill(data.NitroFuel, data.Cash, income)
	if n < 1 or g.call("DataService", "SpendCash", player, price) ~= true then
		g.notify(player, "Not enough cash for nitro!", ORANGE)
		return
	end
	add(player, data, n)
	g.notify(player, ("+%d nitro! Hit the NITRO button in any car."):format(n))
end

function NitroService:Init()
	Registry.DataService.Loaded:Connect(function(player: Player, data: any)
		player:SetAttribute("NitroFuel", data.NitroFuel)
	end)
	Remotes.Event("NitroAction").OnServerEvent:Connect(function(player: Player)
		local ok, err = pcall(fill, player)
		if not ok then
			warn("[NitroService] fill: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		filledAt[player] = nil
	end)
end

function NitroService:Start()
	local map = workspace:FindFirstChild("Map")
	for _, part in if map then map:GetDescendants() else {} do
		if part.Name == NitroFuel.PumpName and part:IsA("BasePart") then
			table.insert(pumps, part.Position)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = NitroFuel.PromptName
			prompt.ActionText = "Get nitro"
			prompt.ObjectText = "Gas Station"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = Config.NitroFuel.Reach
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
		end
	end
	if #pumps == 0 then
		warn("[NitroService] no fuel pumps on the map")
	end
end

return NitroService
