--!nonstrict
-- WorldCountService: how many copies of each influencer (Legendary and up) were ever pulled on all servers.
-- Tuning: Config.WorldCount.
--
-- InfluencerService.AddInfluencer reports every new pull; stolen, traded and returned ones never get here.
-- Pulls wait in a queue and go to an OrderedDataStore one influencer at a time with IncrementAsync. The number it
-- returns is the exact total, so every pull in the batch gets its own number in the world, also with many servers.
-- Opening a crate never waits for the DataStore. Studio counts in a separate store.
-- Clients read ReplicatedStorage.WorldCounts (attribute per influencer id, Ready = the totals are known, UI/Index); the player who pulled gets
-- WorldNumber(id, number) for a first copy or a low number (UI/WorldNumber).
--
-- API: WorldCountService.Pulled(player, influencerId, isNew, tellAfter?)   -- tellAfter = s, not to spoil a scene
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local WorldCountService = {}

local W = Config.WorldCount
local store: OrderedDataStore? = nil
local folder: Instance
local waiting: { [string]: { any } } = {} -- [id] = { { Player, IsNew, TellAt } } in the order of pulling
local order: { string } = {} -- ids with something waiting, oldest first

local function counted(id: any): boolean
	if Config.IsFusion(id) then
		return false -- hybrids are made, not pulled, and their ids don't fit attribute names
	end
	local inf = Config.Influencers[id]
	local rarity = inf and Config.Rarities[inf.Rarity]
	return rarity ~= nil and rarity.Order >= W.MinOrder
end

-- totals only grow; an old page read after our own write must not take the number back
local function show(id: string, total: number)
	if total > (folder:GetAttribute(id) or 0) then
		folder:SetAttribute(id, total)
	end
end

function WorldCountService.Pulled(...: any)
	local args = { ... }
	if args[1] == WorldCountService then
		table.remove(args, 1)
	end
	local player, id, isNew, tellAfter = args[1], args[2], args[3], tonumber(args[4]) or 0
	if not store or not counted(id) then
		return
	end
	if not waiting[id] then
		waiting[id] = {}
		table.insert(order, id)
	end
	table.insert(waiting[id], { Player = player, IsNew = isNew == true, TellAt = os.clock() + tellAfter })
end

-- writes everything waiting for the oldest id; false = nothing to do or the write failed (it stays in the queue)
local function flushNext(): boolean
	local id = table.remove(order, 1)
	if not id then
		return false
	end
	local batch = waiting[id]
	waiting[id] = nil
	local ok, total = pcall(function()
		return (store :: OrderedDataStore):IncrementAsync(id, #batch)
	end)
	if not ok or type(total) ~= "number" then
		warn("[WorldCountService] write failed: " .. tostring(total))
		if waiting[id] then -- pulled again in the meantime
			table.move(waiting[id], 1, #waiting[id], #batch + 1, batch)
		else
			table.insert(order, id)
		end
		waiting[id] = batch
		return false
	end
	show(id, total)
	for i, pull in batch do
		local number = total - #batch + i
		if pull.Player.Parent and (pull.IsNew or number <= W.TellBelow) then
			task.delay(math.max(0, pull.TellAt - os.clock()), function()
				if pull.Player.Parent then
					Remotes.Event("WorldNumber"):FireClient(pull.Player, id, number)
				end
			end)
		end
	end
	return true
end

local function refresh()
	local ok, err = pcall(function()
		local pages = (store :: OrderedDataStore):GetSortedAsync(false, 100)
		while true do
			for _, entry in pages:GetCurrentPage() do
				if Config.Influencers[entry.key] then
					show(entry.key, entry.value)
				end
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	if ok then
		folder:SetAttribute("Ready", true)
	else
		warn("[WorldCountService] read failed: " .. tostring(err))
	end
end

function WorldCountService:Init()
	folder = Instance.new("Configuration")
	folder.Name = "WorldCounts"
	folder.Parent = ReplicatedStorage
	local ok, res = pcall(function()
		return DataStoreService:GetOrderedDataStore(W.Store .. (if RunService:IsStudio() then "_Studio" else ""))
	end)
	if ok then
		store = res
	else
		warn("[WorldCountService] DataStore unavailable: " .. tostring(res))
	end
	game:BindToClose(function()
		for _ = 1, #order do
			task.spawn(flushNext)
		end
		local deadline = os.clock() + 8
		while next(waiting) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

function WorldCountService:Start()
	if not store then
		return
	end
	task.spawn(function()
		while true do
			refresh()
			task.wait(W.RefreshEvery)
		end
	end)
	while true do
		task.wait(W.FlushEvery)
		flushNext()
	end
end

return WorldCountService
