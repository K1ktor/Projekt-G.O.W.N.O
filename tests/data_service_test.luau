-- Player saves: session lock after a crash, quick rejoin to the same server, crate stash, offline income with passes.
-- The real DataService on a fake clock and a fake DataStore.
-- Run from the repo root with Lune: `lune run tests/data_service_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	if not ok then
		failed += 1
	end
end

----------------------------------------------------------------------
-- Fake clock + game
----------------------------------------------------------------------
local now = 1_800_000_000
local sleeping: { any } = {}
local function resume(co: thread, ...: any)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		failed += 1
		print("FAIL error in a thread: " .. tostring(err))
	end
end
local fakeTask = {
	wait = function(s)
		table.insert(sleeping, { At = now + math.max(s or 0, 0.03), Co = coroutine.running() })
		coroutine.yield()
		return s
	end,
	spawn = function(fn, ...)
		resume(coroutine.create(fn), ...)
	end,
	delay = function(s, fn, ...)
		local args = { ... }
		table.insert(sleeping, { At = now + s, Co = coroutine.create(function()
			fn(table.unpack(args))
		end) })
	end,
}
local function pass(seconds: number)
	local target = now + seconds
	while true do
		local pick = nil
		for i, s in sleeping do
			if s.At <= target and (not pick or s.At < sleeping[pick].At) then
				pick = i
			end
		end
		if not pick then
			break
		end
		local s = table.remove(sleeping, pick) :: any
		now = math.max(now, s.At)
		resume(s.Co)
	end
	now = target
end

local function signal(): any
	local list = {}
	return { Connect = function(_, fn)
		table.insert(list, fn)
	end, Fire = function(_, ...)
		for _, fn in list do
			fakeTask.spawn(fn, ...)
		end
	end, Wait = function() end }
end

local function copy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in t do
		out[k] = copy(v)
	end
	return out
end

local saved: { [string]: any } = {} -- the cloud, shared by all servers
local storeErrors = 0 -- how many of the next calls fail
local pathed = setmetatable({}, { __index = function(_, k)
	return k
end })

local function newServer(jobId: string): any
	local server: any = { Players = {}, Registry = {}, Offline = nil }
	local Players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function()
		return table.clone(server.Players)
	end }
	local services = {
		Players = Players,
		ReplicatedStorage = { Shared = pathed },
		RunService = { IsStudio = function()
			return false
		end },
		HttpService = { GenerateGUID = function()
			return "guid"
		end },
		DataStoreService = { GetDataStore = function()
			return { UpdateAsync = function(_, key, fn)
				fakeTask.wait(0.2)
				if storeErrors > 0 then
					storeErrors -= 1
					error("InternalError")
				end
				local new = fn(copy(saved[key]))
				if new == nil then
					return nil
				end
				saved[key] = copy(new)
				return copy(new)
			end }
		end },
	}
	local cache: { [string]: any } = {}
	local remotes: { [string]: any } = {}
	local env: any
	env = {
		game = { JobId = jobId, GetService = function(_, n)
			return services[n]
		end, BindToClose = function() end },
		script = { Parent = { Parent = { Registry = "Registry" } } },
		require = function(n)
			if n == "Registry" then
				return server.Registry
			elseif n == "Signal" then
				return { new = signal }
			elseif n == "Remotes" then
				local function remote(name: string)
					remotes[name] = remotes[name] or { OnServerEvent = signal(), FireClient = function(_, _, amount)
						if name == "OfflineEarnings" then
							server.Offline = amount
						end
					end }
					return remotes[name]
				end
				return { Event = remote, Function = remote }
			end
			if not cache[n] then
				local own = table.clone(env)
				own.script = { Parent = pathed }
				cache[n] = luau.load(fs.readFile("src/shared/" .. n .. ".luau"), { debugName = n, environment = own, injectGlobals = true })()
			end
			return cache[n]
		end,
		Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Enum = roblox.Enum,
		Instance = { new = function()
			return { FindFirstChild = function() end, Destroy = function() end }
		end },
		task = fakeTask,
		warn = function() end,
		os = { time = function()
			return math.floor(now)
		end, clock = function()
			return now
		end },
	}
	local ds = luau.load(fs.readFile("src/server/Services/DataService.luau"), { debugName = "DataService", environment = env, injectGlobals = true })()
	server.Registry.DataService = ds
	server.Registry.PlotService = { PlotAssigned = signal() }
	ds:Init()
	ds:Start()
	server.Config = env.require("Config")
	server.Data = ds
	function server.Join(userId: number): any
		local p: any = { UserId = userId, Name = "Kid", DisplayName = "Kid", Parent = Players, FindFirstChild = function() end }
		p.Kick = function(_, why)
			p.Kicked = why
			server.Leave(p)
		end
		table.insert(server.Players, p)
		Players.PlayerAdded:Fire(p)
		return p
	end
	function server.Leave(p: any)
		local i = table.find(server.Players, p)
		if i then
			p.Parent = nil
			table.remove(server.Players, i)
			Players.PlayerRemoving:Fire(p)
		end
	end
	return server
end

----------------------------------------------------------------------
-- Quick rejoin to the same server
----------------------------------------------------------------------
local one = newServer("one")
local kid = one.Join(1)
pass(5)
check(one.Data.Get(kid) ~= nil, "a new player loads")
one.Data.AddCash(kid, 5000)
local cash = one.Data.Get(kid).Cash
storeErrors = 1 -- the leave save has to be tried twice
one.Leave(kid)
pass(0.5)
kid = one.Join(1)
pass(1)
check(one.Data.Get(kid) == nil, "the rejoin waits for the save of the previous visit")
pass(15)
check(one.Data.Get(kid) and one.Data.Get(kid).Cash == cash, "and gets everything earned before leaving")

----------------------------------------------------------------------
-- Server crash: the lock stays in the save
----------------------------------------------------------------------
pass(120) -- autosaves
check(saved.Player_1._SessionLock ~= nil, "a playing player is locked to the server")
local crashed = copy(saved.Player_1)
one.Leave(kid)
pass(5)
check(saved.Player_1._SessionLock == nil, "leaving frees the save")
saved.Player_1 = crashed
saved.Player_1._SessionLock.At = math.floor(now)
local two = newServer("two")
kid = two.Join(1)
pass(30)
check(kid.Kicked ~= nil, "right after a crash the save is still locked")
pass(300)
kid = two.Join(1)
pass(5)
check(two.Data.Get(kid) and two.Data.Get(kid).Cash == cash, "5 minutes later the player is back with the same cash")

----------------------------------------------------------------------
-- Crates over the stash size (rebirth takes the extra room away) survive a rejoin
----------------------------------------------------------------------
local Config = two.Config
local stash = two.Data.Get(kid).CrateStash
for i = 1, Config.Game.MaxCrateStash + 15 do
	stash[i] = { Uid = "c" .. i, CrateId = "gold" }
end
two.Leave(kid)
pass(5)
kid = two.Join(1)
pass(5)
check(#two.Data.Get(kid).CrateStash == Config.Game.MaxCrateStash + 15, "crates over the stash size are kept")

local crateSrc = fs.readFile("src/server/Services/CrateService.luau")
local from = assert(string.find(crateSrc, "local function stashItemsIntoData", 1, true))
local to = assert(string.find(crateSrc, "\nend\n", from, true))
local stashItems = luau.load(string.sub(crateSrc, from, to + 4) .. "return stashItemsIntoData", { injectGlobals = true, environment = { Config = Config, ensureCrateData = function() end, newUid = function()
	return "new"
end } :: any })()
local data = { CrateStash = {} }
for i = 1, Config.Game.MaxCrateStash do
	data.CrateStash[i] = { Uid = "c" .. i, CrateId = "gold" }
end
stashItems(data, { { Uid = "hand", CrateId = "diamond" }, { CrateId = "gold" }, { CrateId = "no such crate" } })
check(#data.CrateStash == Config.Game.MaxCrateStash + 2, "leaving with crates in hand and a full stash loses none")
for _ = 1, 30 do
	stashItems(data, { { CrateId = "gold" }, { CrateId = "gold" }, { CrateId = "gold" }, { CrateId = "gold" } })
end
check(#data.CrateStash == Config.Game.CrateStashHardCap, "but a save can't grow without end")

----------------------------------------------------------------------
-- Offline income counts the passes, which Roblox tells a moment later
----------------------------------------------------------------------
two.Leave(kid)
pass(100)
local passesAt = math.huge
two.Registry.MonetizationService = { PassesChecked = function()
	return now >= passesAt
end }
two.Registry.InfluencerService = { GetIncomePerSecond = function()
	return if now >= passesAt then 20 else 10
end }
passesAt = now + 5
kid = two.Join(1)
pass(1)
two.Registry.PlotService.PlotAssigned:Fire(kid)
pass(2)
check(two.Offline == nil, "offline income waits for the passes")
pass(5)
check(two.Offline and two.Offline >= 95 * 20, "and then counts x2 cash")
two.Offline = nil
pass(30)
check(two.Offline == nil, "it is paid once")
two.Leave(kid)
pass(100)
passesAt = math.huge
kid = two.Join(1)
pass(30)
check(two.Offline and two.Offline >= 95 * 10, "no answer from Roblox: paid without them after a while")

process.exit(if failed > 0 then 1 else 0)
