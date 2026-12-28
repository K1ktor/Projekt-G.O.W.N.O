-- CatService: the owner names the cat of the base and picks its fur and collar (UI/Cat, Menu -> Cat). Free, looks only.
-- Rules and lists: Shared/BaseCat. The cat itself is drawn by client/BaseCats.client from the owner's player attributes
-- CatName, CatCoat, CatCollar (nil = the cat everybody is born with).
-- Every name goes through Roblox's text filter, also a saved one on each join; one that does not pass is never shown.
-- Remote CatAction: ("Name", text) | ("Coat", coatId) | ("Collar", number).
-- Saved: data.Cat = { Name?, Coat?, Collar? }, kept through a rebirth. Test: lune run tests/cat_test
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Registry = require(script.Parent.Parent.Registry)
local IslandGame = require(script.Parent.Parent.IslandGame)
local BaseCat = require(ReplicatedStorage.Shared.BaseCat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CatService = {}

local PINK = Color3.fromRGB(255, 160, 210)
local RED = Color3.fromRGB(255, 90, 90)
local NAME_GAP = 2 -- s between two names
local LOOK_GAP = 0.15

local g = IslandGame.new("CatService", "🐱", PINK)
local lastName: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastLook: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local function catOf(player: Player): any
	local data = g.call("DataService", "Get", player)
	if type(data) ~= "table" then
		return nil
	end
	if type(data.Cat) ~= "table" then
		data.Cat = {}
	end
	return data.Cat
end

-- the name if everybody may read it, "" if not, nil when the filter does not answer
local function filtered(player: Player, name: string): string?
	local ok, text = pcall(function()
		return TextService:FilterStringAsync(name, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(text) ~= "string" then
		return nil
	end
	return if text == name then name else ""
end

local function show(player: Player, cat: any)
	player:SetAttribute("CatCoat", if BaseCat.CoatById[cat.Coat] then cat.Coat else nil)
	player:SetAttribute("CatCollar", if BaseCat.Collars[cat.Collar] then cat.Collar else nil)
end

local function rename(player: Player, cat: any, text: any)
	local now = os.clock()
	if type(text) ~= "string" or #text > 200 or now - (lastName[player] or -math.huge) < NAME_GAP then
		return
	end
	lastName[player] = now
	local name = BaseCat.CleanName(text)
	if not name then
		g.notify(player, "Type a name first!", RED)
		return
	end
	local good = filtered(player, name)
	if player.Parent ~= Players then
		return
	elseif good == nil then
		g.notify(player, "The name tag printer is stuck. Try again in a moment!", RED)
		return
	elseif good == "" then
		g.notify(player, "Your cat does not like that name. Try another one!", RED)
		return
	end
	cat.Name = good
	player:SetAttribute("CatName", good)
	g.notify(player, ("Your cat is called %s now. Meow!"):format(good))
end

local function onAction(player: Player, action: any, value: any)
	local cat = catOf(player)
	if not cat then
		return
	end
	if action == "Name" then
		rename(player, cat, value)
	else
		local now = os.clock()
		if now - (lastLook[player] or -math.huge) < LOOK_GAP then
			return
		end
		lastLook[player] = now
		if action == "Coat" and type(value) == "string" and BaseCat.CoatById[value] then
			cat.Coat = value
		elseif action == "Collar" and type(value) == "number" and BaseCat.Collars[value] then
			cat.Collar = value
		else
			return
		end
		show(player, cat)
	end
	g.call("DataService", "QueuePush", player)
end
CatService._action = onAction -- for tests/cat_test

local function onLoaded(player: Player)
	local cat = catOf(player)
	if not cat then
		return
	end
	show(player, cat)
	local saved = if type(cat.Name) == "string" then BaseCat.CleanName(cat.Name) else nil
	local name = saved and filtered(player, saved)
	-- a name given while the filter was thinking wins
	if name and name ~= "" and player:GetAttribute("CatName") == nil then
		player:SetAttribute("CatName", name)
	end
end
CatService._loaded = onLoaded

function CatService:Init()
	Remotes.Event("CatAction").OnServerEvent:Connect(function(player, ...)
		local ok, err = pcall(onAction, player, ...)
		if not ok then
			warn("[CatService] " .. tostring(err))
		end
	end)
	Registry.DataService.Loaded:Connect(function(player)
		task.spawn(onLoaded, player) -- the filter takes a while
	end)
end

return CatService
