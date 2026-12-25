-- FoodService: the food trucks on the hub sell weird dishes (Shared/WeirdFood).
--   * A ProximityPrompt on the counter of every truck; the client opens UI/FoodMenu.
--   * Remote "FoodAction"(dishId) = pay and eat. The new dish replaces the old one.
--   * Character attributes FoodEffect = id, FoodAt = server time of the first bite. WeirdFood.client draws it for everybody.
-- Looks only: the server changes nothing on the body, so there is nothing to win and nothing to repair afterwards.
-- The dish is over after WeirdFood.Seconds, and at once with a hit, a knock-out, a seat, loot, a mount, a disguise, a race, a
-- mini-game or the boss fight (refusal), so it never hides or moves somebody others are aiming at.
-- API: Stop(player) ; Of(player) -> id?
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Pranks = require(ReplicatedStorage.Shared.Pranks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)
local WeirdFood = require(ReplicatedStorage.Shared.WeirdFood)

local FoodService = {}

local TICK = 0.1
local ORANGE = Color3.fromRGB(255, 170, 60)
local BUSY = { "Knocked", "Pinned", "Ascending", "StatusKind" }

local g = IslandGame.new("FoodService", "🍔", Color3.fromRGB(255, 210, 90))
local rng = Random.new()
local counters: { Vector3 } = {}
local eating: { [Player]: { Char: Model, Health: number, EndsAt: number } } = {}
local orderedAt: { [Player]: number } = {}

-- why this player can't have a dish in them right now (nil = fine)
local function refusal(player: Player, char: Model, hum: Humanoid): string?
	if hum.SeatPart then
		return "Stand up first. No crumbs on the seat!"
	end
	for _, name in BUSY do
		if char:GetAttribute(name) then
			return "Not right now!"
		end
	end
	if char:GetAttribute("Disguise") then
		return "We don't serve furniture. Take the disguise off!"
	end
	if char:GetAttribute("Mount") then
		return "No eating in the saddle!"
	end
	if player:GetAttribute("HasCrown") then
		return "No snacks for royalty. Lose the crown first!"
	end
	if g.handsFull(player) then
		return "Your hands are full!"
	end
	if SpecialArea(char) then
		return "Finish what you're doing first!"
	end
	for _, name in Pranks.Busy do
		if player:GetAttribute(name) then
			return "Finish what you're doing first!"
		end
	end
	return nil
end

local function stop(player: Player)
	local e = eating[player]
	if e then
		eating[player] = nil
		e.Char:SetAttribute("FoodEffect", nil)
		e.Char:SetAttribute("FoodAt", nil)
	end
end

local function atCounter(root: BasePart): boolean
	for _, at in counters do
		if (at - root.Position).Magnitude <= WeirdFood.Reach + 6 then
			return true
		end
	end
	return false
end

local function order(player: Player, id: any)
	local def = if type(id) == "string" then WeirdFood.ById[id] else nil
	local char, hum, root = g.parts(player)
	local now = g.now()
	if not def or not char or not hum or not root or now - (orderedAt[player] or 0) < WeirdFood.Gap then
		return
	end
	orderedAt[player] = now
	if not atCounter(root) then
		g.nag(player, "Go to a food truck first!", ORANGE)
		return
	end
	local why = refusal(player, char, hum)
	if not why and g.call("RewardService", "GetTutorialStep", player) then
		why = "Finish your first steps, then come back hungry!"
	end
	local random = def == WeirdFood.Surprise
	if not why and random then
		local paid = Registry.PaidPolicyService
		if paid then
			local ok, reason = paid.CanSpendOnRandom(player)
			why = if ok then nil else reason or "Not right now!"
		end
	end
	if why then
		g.nag(player, why, ORANGE)
		return
	end
	if g.call("DataService", "SpendCash", player, def.Price) ~= true then
		g.notify(player, "Not enough cash for the " .. def.Name .. "!", ORANGE)
		return
	end
	local dish = if random then WeirdFood.List[rng:NextInteger(1, #WeirdFood.List)] else def
	local data = g.call("DataService", "Get", player)
	if type(data) == "table" and type(data.Stats) == "table" then
		data.Stats.WeirdFood = (tonumber(data.Stats.WeirdFood) or 0) + 1
	end
	eating[player] = { Char = char, Health = hum.Health, EndsAt = now + WeirdFood.Seconds }
	char:SetAttribute("FoodAt", now)
	char:SetAttribute("FoodEffect", dish.Id)
	if random then
		g.notify(player, ("The chef gave you: %s %s!"):format(dish.Emoji, dish.Name))
	end
end

local function step()
	local now = g.now()
	for player, e in table.clone(eating) do
		local char, hum = g.parts(player)
		if not char or not hum or char ~= e.Char or now >= e.EndsAt or hum.Health < e.Health - 0.5 or refusal(player, char, hum) then
			stop(player)
		else
			e.Health = hum.Health
		end
	end
end
FoodService._step = step -- for tests/weird_food_test

function FoodService.Stop(a: any, b: any)
	stop(if a == FoodService then b else a)
end

function FoodService.Of(a: any, b: any): string?
	local e = eating[if a == FoodService then b else a]
	return if e then e.Char:GetAttribute("FoodEffect") :: string? else nil
end

function FoodService:Init()
	Remotes.Event("FoodAction").OnServerEvent:Connect(function(player: Player, id: any)
		local ok, err = pcall(order, player, id)
		if not ok then
			warn("[FoodService] order: " .. tostring(err))
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		eating[player], orderedAt[player] = nil, nil
	end)
end

function FoodService:Start()
	local map = workspace:FindFirstChild("Map")
	for _, part in if map then map:GetDescendants() else {} do
		if part.Name == WeirdFood.CounterName and part:IsA("BasePart") then
			table.insert(counters, part.Position)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = WeirdFood.PromptName
			prompt.ActionText = "Order"
			prompt.ObjectText = "Weird Food"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = WeirdFood.Reach
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
		end
	end
	if #counters == 0 then
		warn("[FoodService] no food trucks on the map")
	end
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[FoodService] step: " .. tostring(err))
		end
	end
end

return FoodService
