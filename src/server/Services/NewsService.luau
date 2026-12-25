-- NewsService: VIRALO NEWS, joke headlines about what happens on this server, shown on the screens on
-- the hub (IslandDecor/NewsBoards, drawn by client News.client). No banner, no toast, no sound: the real
-- announcement of an event stays where it was, the joke comes on the screens Delay seconds later.
--
-- It only watches. Crown, rebirth, tower and dealer come from attributes and signals; a big drop and a
-- finished steal are reported by CrateService (announcePull) and StealService (deliverItem), because
-- only they know when it is no longer a spoiler and who was stolen.
--
-- API (. and :): Report(kind, player?, vars?), Drop(player, infId, crateId), Steal(player, infId), Force(),
-- Listen(fn(kind, player?, vars?)) = every report, also those the screens skip (FeedService, the phone).
-- Workspace attributes: NewsText + NewsTag = headline now, NewsTicker = text of the running strip,
-- NewsSeq = counter, set last (clients redraw when it changes).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Lines = require(script.Parent.Parent.NewsLines)

local NewsService = {}

local DELAY = 12 -- the normal banner / server moment is gone by then
local MIN_GAP = 15 -- seconds a headline stays at least
local QUIET_GAP = 35 -- no news for this long -> a line about the town
local MAX_AGE = 150 -- older than this is not news anymore
local MAX_QUEUE = 6
local PLAYER_COOLDOWN = 60 -- one player can't fill the screens (rebirths and Secrets always pass)
local ALWAYS = 3 -- this priority and up skips the cooldown
local TICKER_NEWS = 4 -- real headlines kept on the strip
local TICKER_AGE = 900
local TOWER_EVERY = 10

type Item = { Text: string, Tag: string, Priority: number, At: number }

local queue: { Item } = {}
local recent: { Item } = {}
local listeners: { (string, Player?, { [string]: any }?) -> () } = {}
local lastReport: { [Player]: number } = {}
local bags: { [any]: { any } } = {}
local lastShown = -math.huge
local seq = 0
local rng = Random.new()

-- every line of a list once before any repeats
local function draw(list: { any }): any
	local bag = bags[list]
	if not bag or #bag == 0 then
		bag = table.clone(list)
		bags[list] = bag
	end
	return table.remove(bag, rng:NextInteger(1, #bag))
end

local function publish(item: Item, real: boolean)
	lastShown = os.clock()
	if real then
		table.insert(recent, 1, item)
		recent[TICKER_NEWS + 1] = nil
	end
	local parts = {}
	for _, r in recent do
		if os.clock() - r.At < TICKER_AGE then
			table.insert(parts, r.Text)
		end
	end
	while #parts < 3 do
		table.insert(parts, if #parts == 0 and not real then item.Text else draw(Lines.Quiet)[2])
	end
	seq += 1
	Workspace:SetAttribute("NewsText", item.Text)
	Workspace:SetAttribute("NewsTag", item.Tag)
	Workspace:SetAttribute("NewsTicker", table.concat(parts, "   ★   "))
	Workspace:SetAttribute("NewsSeq", seq)
end

local function better(a: Item, b: Item): boolean
	if a.Priority ~= b.Priority then
		return a.Priority > b.Priority
	end
	return a.At < b.At
end

local function step()
	local now = os.clock()
	for i = #queue, 1, -1 do
		if now - queue[i].At > MAX_AGE then
			table.remove(queue, i)
		end
	end
	if now - lastShown < MIN_GAP then
		return
	end
	local best: number? = nil
	for i, item in queue do
		if now - item.At >= DELAY and (not best or better(item, queue[best])) then
			best = i
		end
	end
	if best then
		publish(table.remove(queue, best) :: Item, true)
	elseif now - lastShown >= QUIET_GAP then
		local q = draw(Lines.Quiet)
		publish({ Text = q[2], Tag = q[1], Priority = 0, At = now }, false)
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
function NewsService.Report(a: any, b: any, c: any, d: any): boolean
	if a == NewsService then -- called with a colon (IslandGame.call)
		a, b, c = b, c, d
	end
	local kind: string, player: Player?, vars: { [string]: any }? = a, b, c
	local def = Lines.Kinds[kind]
	if not def then
		return false
	end
	for _, fn in listeners do
		local ok, err = pcall(fn, kind, player, vars)
		if not ok then
			warn("[NewsService] listener: " .. tostring(err))
		end
	end
	local now = os.clock()
	if player then
		if def.Priority < ALWAYS and now - (lastReport[player] or -math.huge) < PLAYER_COOLDOWN then
			return false
		end
		lastReport[player] = now
	end
	local v: { [string]: string } = { p = if player then player.DisplayName else "Somebody" }
	for k, x in vars or {} do
		v[k] = tostring(x)
	end
	table.insert(queue, { Text = (string.gsub(draw(def.Lines), "{(%a)}", v)), Tag = def.Tag, Priority = def.Priority, At = now })
	if #queue > MAX_QUEUE then
		local worst = 1
		for i, item in queue do
			if better(queue[worst], item) then
				worst = i
			end
		end
		table.remove(queue, worst)
	end
	return true
end

function NewsService.Listen(fn: (string, Player?, { [string]: any }?) -> ())
	table.insert(listeners, fn)
end

-- Legendary+ drop, called at the moment the server hears about it
function NewsService.Drop(player: Player, infId: string, crateId: string)
	local inf, crate = Config.Influencers[infId], Config.Crates[crateId]
	if inf then
		NewsService.Report(if inf.Rarity == "Secret" then "secret" else "drop", player, {
			i = inf.Name,
			id = infId,
			r = inf.Rarity,
			c = if crate then "the " .. crate.Name else "a crate",
		})
	end
end

function NewsService.Steal(player: Player, infId: string)
	local inf = Config.Influencers[infId]
	if inf then
		NewsService.Report("steal", player, { i = inf.Name, id = infId })
	end
end

-- dev console: next headline now (queued news first)
function NewsService.Force()
	if queue[1] then
		table.sort(queue, better)
		publish(table.remove(queue, 1) :: Item, true)
	else
		local q = draw(Lines.Quiet)
		publish({ Text = q[2], Tag = q[1], Priority = 0, At = os.clock() }, false)
	end
end

----------------------------------------------------------------------
-- Watching
----------------------------------------------------------------------
local crownOwners = 0

local function watch(player: Player)
	local rebirths: number? = player:GetAttribute("Rebirths")
	player:GetAttributeChangedSignal("Rebirths"):Connect(function()
		local n = player:GetAttribute("Rebirths")
		if type(n) == "number" then
			if rebirths and n > rebirths then
				NewsService.Report("rebirth", player, { n = n })
			end
			rebirths = n -- the first value is the loaded save, not news
		end
	end)
	player:GetAttributeChangedSignal("HasCrown"):Connect(function()
		if player:GetAttribute("HasCrown") then
			crownOwners += 1
			if crownOwners == 1 then
				NewsService.Report("crown", player)
			end
		end
	end)
end

function NewsService:Init()
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastReport[player] = nil
	end)
	Workspace:GetAttributeChangedSignal("CrownEndsAt"):Connect(function()
		if (Workspace:GetAttribute("CrownEndsAt") or 0) == 0 and crownOwners >= 3 then
			NewsService.Report("crownEnd", nil, { n = crownOwners })
		end
		crownOwners = 0
	end)
	local dealer = false
	Workspace:GetAttributeChangedSignal("BlackMarketEndsAt"):Connect(function()
		local open = (Workspace:GetAttribute("BlackMarketEndsAt") or 0) > 0
		if open and not dealer then
			NewsService.Report("market")
		end
		dealer = open
	end)
end

function NewsService:Start()
	local ds, tower = Registry.DataService, Registry.TowerService
	if ds and ds.Loaded then
		ds.Loaded:Connect(function(player: Player)
			if NewsService.Report("join", player) then
				lastReport[player] = nil -- a greeting must not eat the player's first real headline
			end
		end)
	end
	if tower and tower.FloorCleared then
		tower.FloorCleared:Connect(function(player: Player, floor: number, first: boolean)
			if first and floor % TOWER_EVERY == 0 then
				NewsService.Report("tower", player, { n = floor })
			end
		end)
	end
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[NewsService] " .. tostring(err))
		end
		task.wait(1)
	end
end

for _, name in { "Report", "Drop", "Steal", "Force", "Listen" } do
	local impl = NewsService[name]
	NewsService[name] = function(first, ...)
		if first == NewsService then
			return impl(...)
		end
		return impl(first, ...)
	end
end

return NewsService
