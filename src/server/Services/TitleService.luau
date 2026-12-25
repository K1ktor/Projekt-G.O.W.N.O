-- TitleService: silly titles over the name (list, rules and looks: Shared/Titles, window: UI/Titles).
--   * Every CHECK s it looks which titles the save has earned. Several at once (an old save) = one message.
--   * Remote TitleAction (client -> server): ("Wear", id?) silly or Battle Pass title, nil = none; ("Look") = the window was
--     opened: check now and send the fresh numbers (the silly counters don't push by themselves).
--   * Only one title is worn: putting on a silly one takes the Battle Pass one off and the other way round.
--   * Nothing is drawn here: LevelService builds the name tag and asks Current(player). A disguise hides the whole tag.
-- Saved: data.Titles = { Owned = { [id] = os.time() }, Worn = id? }, survives a rebirth.
-- API ("." and ":"): Current(player) -> Titles.Look? ; Wear(player, id?) ; DevAll(player) -> string
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Registry = require(script.Parent.Parent.Registry)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Titles = require(ReplicatedStorage.Shared.Titles)

local TitleService = {}

local CHECK = 5 -- s
local FIRST_CHECK = 15 -- s after the save is loaded, so that the message isn't lost behind the loading screen
local ACTION_GAP = 0.2 -- s
local LOOK_GAP = 2 -- s
local GOLD = Color3.fromRGB(255, 214, 40)

local since: { [Player]: number } = {}
local actedAt: { [Player]: number } = {}
local lookedAt: { [Player]: number } = {}

local function strip(...: any): ...any
	if (...) == TitleService then
		return select(2, ...)
	end
	return ...
end

local function getData(player: Player): any
	local data = Registry.DataService.Get(player)
	return if type(data) == "table" then data else nil
end

local function saveOf(data: any): any
	if type(data.Titles) ~= "table" then
		data.Titles = {}
	end
	if type(data.Titles.Owned) ~= "table" then
		data.Titles.Owned = {}
	end
	return data.Titles
end

-- gives everything the save has earned; true = something new
local function check(player: Player, data: any): boolean
	local save = saveOf(data)
	local fresh = {}
	for _, def in Titles.List do
		if not save.Owned[def.Id] and Titles.Progress(data, def) >= def.Min then
			save.Owned[def.Id] = os.time()
			table.insert(fresh, def)
		end
	end
	if #fresh == 0 then
		return false
	end
	local text = if #fresh == 1
		then `🏷️ New title: {fresh[1].Name}! Menu -> Titles to wear it`
		else `🏷️ You earned {#fresh} silly titles! Pick one in Menu -> Titles`
	Remotes.Event("Notify"):FireClient(player, text, GOLD, 6, true) -- true = not during the first minutes
	Registry.DataService.QueuePush(player)
	return true
end

local function refresh(player: Player)
	if Registry.LevelService then
		Registry.LevelService.Refresh(player)
	end
	Registry.DataService.QueuePush(player)
end

function TitleService.Current(...: any): Titles.Look?
	local player = strip(...)
	local id = Titles.Worn(getData(player))
	return if id then Titles.Look(id) else nil
end

function TitleService.Wear(...: any)
	local player, id = strip(...)
	local data = getData(player)
	if not data then
		return
	end
	local save = saveOf(data)
	local silly = type(id) == "string" and Titles.Owns(data, id)
	local pass = type(id) == "string" and Titles.OwnsPass(data, id)
	if id ~= nil and not silly and not pass then
		return
	end
	save.Worn = if silly then id else nil
	if type(data.Cosmetics) == "table" then
		data.Cosmetics.Title = if pass then id else nil
	end
	refresh(player)
end

function TitleService.DevAll(...: any): string
	local player = strip(...)
	local data = getData(player)
	if not data then
		return "Titles: not ready yet"
	end
	local save = saveOf(data)
	for _, def in Titles.List do
		save.Owned[def.Id] = save.Owned[def.Id] or os.time()
	end
	refresh(player)
	return "All silly titles are yours, Menu -> Titles"
end

local function onAction(player: Player, action: any, id: any)
	local now = os.clock()
	if action == "Look" then
		local data = getData(player)
		if data and now - (lookedAt[player] or -math.huge) >= LOOK_GAP then
			lookedAt[player] = now
			if not check(player, data) then
				Registry.DataService.QueuePush(player)
			end
		end
	elseif action == "Wear" and now - (actedAt[player] or -math.huge) >= ACTION_GAP then
		actedAt[player] = now
		TitleService.Wear(player, id)
	end
end

local function step()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local data = getData(player)
		if data then
			since[player] = since[player] or now
			if now - since[player] >= FIRST_CHECK then
				check(player, data)
			end
		end
	end
end
TitleService._step = step -- for tests/titles_test

function TitleService:Init()
	Remotes.Event("TitleAction").OnServerEvent:Connect(onAction)
	Players.PlayerRemoving:Connect(function(player: Player)
		since[player], actedAt[player], lookedAt[player] = nil, nil, nil
	end)
end

function TitleService:Start()
	while true do
		task.wait(CHECK)
		local ok, err = pcall(step)
		if not ok then
			warn("[TitleService] " .. tostring(err))
		end
	end
end

return TitleService
