-- DisguiseService: players who turned into a prop (list, prices, cooldowns: Shared/Disguises).
--   * Remote "DisguiseAction" (client): ("Buy", id) = pay once and put it on; ("Wear", id | nil) = put on / take off.
--   * Character attribute Disguise = id, for every client (drawn by Disguises.client). A respawn clears it.
-- It is a way to hide, not a shield and not a getaway car:
--   * the body behind the prop is hit as always, turrets and lasers see it, and any hit pops the disguise off;
--   * holding a steal prompt pops it off, loot can't be carried in it, and after loot / a hit / a steal attempt there is
--     a cooldown, so nobody escapes by turning into a plant around the corner;
--   * no weapons, seats, fishing, crown, boss fight, mini-games (Shared/SpecialArea) or clash in a disguise.
-- API: Drop(player, gap?) ; Of(player) -> id?
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local Disguises = require(ReplicatedStorage.Shared.Disguises)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SpecialArea = require(ReplicatedStorage.Shared.SpecialArea)

local DisguiseService = {}

local TICK = 0.1
local ACTIONS_PER_SECOND = 5
local ORANGE = Color3.fromRGB(255, 170, 60)

local g = IslandGame.new("DisguiseService", "🥸", Color3.fromRGB(150, 230, 120))
local active: { [Player]: { Char: Model, Health: number } } = {}
local readyAt: { [Player]: number } = {}
local actions: { [Player]: { At: number, N: number } } = {}

local BUSY = { "Knocked", "Pinned", "Ascending", "StatusKind" }

local function coolDown(player: Player, seconds: number)
	readyAt[player] = math.max(readyAt[player] or 0, g.now() + seconds)
end

-- why this player can't be a prop right now (nil = fine), and the cooldown if it happens in a disguise
local function refusal(player: Player, char: Model, hum: Humanoid): (string?, number)
	if hum.SeatPart then
		return "Props don't sit. Get out of your seat first!", Disguises.SwitchGap
	end
	for _, name in BUSY do
		if char:GetAttribute(name) then
			return "Not right now!", Disguises.HitGap
		end
	end
	if g.call("CombatService", "IsKnocked", player) == true then
		return "Not right now!", Disguises.HitGap
	end
	if SpecialArea(char) then
		return "Not in here!", Disguises.SwitchGap
	end
	if player:GetAttribute("CarryingInfluencer") ~= nil then
		return "A plant can't carry stolen people!", Disguises.HitGap
	end
	if g.handsFull(player) or player:GetAttribute("CarryingOwn") or player:GetAttribute("SoupItems") then
		return "Your hands are full!", Disguises.SwitchGap
	end
	if player:GetAttribute("HasCrown") then
		return "Everybody can see that crown!", Disguises.SwitchGap
	end
	if player:GetAttribute("InBossFight") then
		return "The crab is not falling for that!", Disguises.SwitchGap
	end
	if player:GetAttribute("Fishing") then
		return "Finish fishing first!", Disguises.SwitchGap
	end
	return nil, 0
end

local function drop(player: Player, gap: number)
	local a = active[player]
	if not a then
		return
	end
	active[player] = nil
	a.Char:SetAttribute("Disguise", nil)
	if gap == Disguises.HitGap then
		g.call("StatsService", "Add", player, "DisguiseBusts")
	end
	coolDown(player, gap)
end

local function put(player: Player, id: string)
	local char, hum = g.parts(player)
	if not char or not hum then
		return
	end
	if active[player] and active[player].Char == char and char:GetAttribute("Disguise") == id then
		return
	end
	local why = refusal(player, char, hum)
	if why then
		g.nag(player, why, ORANGE)
		return
	end
	local left = (readyAt[player] or 0) - g.now()
	if left > 0 then
		g.nag(player, ("Too obvious! Try again in %d s."):format(math.ceil(left)), ORANGE)
		return
	end
	g.call("EmoteService", "Stop", player)
	g.call("MountService", "Dismount", player)
	g.call("DomainClashService", "Close", player) -- a dome over a plant fools nobody
	hum:UnequipTools()
	active[player] = { Char = char, Health = hum.Health }
	char:SetAttribute("Disguise", id)
	coolDown(player, Disguises.SwitchGap)
end

local function buy(player: Player, id: string)
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" or Disguises.Owns(data, id) then
		return
	end
	local def = Disguises.ById[id]
	if g.call("DataService", "SpendCash", player, def.Price) ~= true then
		g.notify(player, "Not enough cash for the " .. def.Name .. "!", ORANGE)
		return
	end
	if type(data.Disguises) ~= "table" then
		data.Disguises = {}
	end
	if type(data.Disguises.Owned) ~= "table" then
		data.Disguises.Owned = {}
	end
	data.Disguises.Owned[id] = true
	g.notify(player, ("%s is yours forever! Stand still and nobody will know."):format(def.Name))
	g.call("DataService", "QueuePush", player)
	put(player, id)
end

local function onAction(player: Player, action: any, id: any)
	local now = g.now()
	local window = actions[player]
	if not window or now - window.At >= 1 then
		window = { At = now, N = 0 }
		actions[player] = window
	end
	window.N += 1
	if window.N > ACTIONS_PER_SECOND then
		return
	end
	if action == "Wear" and id == nil then
		drop(player, Disguises.SwitchGap)
		return
	end
	if type(id) ~= "string" or not Disguises.ById[id] then
		return
	end
	if action == "Buy" then
		buy(player, id)
	elseif action == "Wear" and Disguises.Owns(g.call("DataService", "Get", player), id) then
		put(player, id)
	end
end

local function step()
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("CarryingInfluencer") ~= nil then
			coolDown(player, Disguises.HitGap)
		end
	end
	for player, a in table.clone(active) do
		local char, hum = g.parts(player)
		if not char or not hum or char ~= a.Char then
			drop(player, Disguises.SwitchGap)
			continue
		end
		local why, gap = refusal(player, char, hum)
		if why then
			drop(player, gap)
		elseif hum.Health < a.Health - 0.5 then
			drop(player, Disguises.HitGap)
		elseif char:FindFirstChildOfClass("Tool") then
			drop(player, Disguises.FightGap)
		else
			a.Health = hum.Health
		end
	end
end
DisguiseService._step = step -- for tests/disguise_test

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
function DisguiseService.Drop(a: any, b: any, c: any)
	local player, gap = a, b
	if a == DisguiseService then
		player, gap = b, c
	end
	drop(player, gap or Disguises.SwitchGap)
end

function DisguiseService.Of(a: any, b: any): string?
	local s = active[if a == DisguiseService then b else a]
	return if s then s.Char:GetAttribute("Disguise") :: string? else nil
end

function DisguiseService:Init()
	Remotes.Event("DisguiseAction").OnServerEvent:Connect(function(player: Player, action: any, id: any)
		local ok, err = pcall(onAction, player, action, id)
		if not ok then
			warn("[DisguiseService] action: " .. tostring(err))
		end
	end)
	-- the owner sees who it is from the first moment of the hold, not when the influencer is gone
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt, player: Player)
		if prompt.Name == "StealPrompt" then
			drop(player, Disguises.HitGap)
			coolDown(player, Disguises.HitGap)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		active[player], readyAt[player], actions[player] = nil, nil, nil
	end)
end

function DisguiseService:Start()
	-- also when they were no prop yet: you can't get up and be a plant
	Registry.CombatService.PlayerKnocked:Connect(function(player: Player)
		drop(player, Disguises.HitGap)
		coolDown(player, Disguises.HitGap)
	end)
	while true do
		task.wait(TICK)
		local ok, err = pcall(step)
		if not ok then
			warn("[DisguiseService] step: " .. tostring(err))
		end
	end
end

return DisguiseService
