-- Saves from before the PvP Arena was removed: an unfinished arena mission is swapped, a finished one stays
-- claimable. Run from the repo root with Lune: `lune run tests/retired_mission_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local function source(path: string, env: any): any
	return luau.load(fs.readFile(path), { debugName = path, environment = env, injectGlobals = true })()
end
local names = setmetatable({}, { __index = function(_, k) return k end })
local cache = {}
local function load(name: string): any
	cache[name] = cache[name] or source("src/shared/" .. name .. ".luau", {
		Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
		script = { Parent = names },
		require = load,
	})
	return cache[name]
end
local Config = load("Config")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local today = os.time() // 86400
local function mission(id: string, stat: string, done: boolean): any
	return { Id = id, Stat = stat, Text = id, Target = 1, Progress = if done then 1 else 0, Reward = { Kind = "Cash", Amount = 1 }, RewardText = "$1", Done = done, Claimed = false }
end
local function tick(data: any): any
	local signal = { Connect = function() end }
	local plr: any = { UserId = 1, Name = "Tester" }
	local players = { PlayerRemoving = signal, PlayerAdded = signal, GetPlayers = function() return { plr } end }
	plr.Parent = players
	local Registry = { DataService = { Get = function() return data end, QueuePush = function() end } }
	local remote = { OnServerEvent = signal, FireClient = function() end }
	local waits = 0
	local svc = source("src/server/Services/MissionService.luau", {
		game = { GetService = function(_, n) return if n == "Players" then players else { Shared = names } end },
		script = { Parent = { Parent = names } },
		require = function(n) return ({ Registry = Registry, Config = Config, Remotes = { Event = function() return remote end } } :: any)[n] end,
		Color3 = roblox.Color3, Vector3 = roblox.Vector3, warn = print,
		Random = { new = function() return { NextInteger = function(_, a) return a end } end },
		task = {
			spawn = function(f, ...) f(...) end,
			wait = function() waits += 1 if waits > 2 then error("stop") end end,
		},
	})
	pcall(svc.Init, svc)
	pcall(svc.Start, svc)
	return data
end

local function run(arenaDone: boolean, discovered: any?): any
	local data: any = {
		Level = 20, Rebirths = 0, TotalEarned = 0, Base = {}, Discovered = discovered or {},
		Stats = { CratesOpened = 3, ArenaWins = 7, ArenaLosses = 2, ArenaRating = 1300, TowerWins = 0 },
		Missions = {
			DailyDay = today,
			Daily = { mission("d_open5", "CratesOpened", false), mission("d_arena", "ArenaWins", arenaDone), mission("d_steal1", "Steals", false) },
			Bonus = { Reward = { Kind = "Cash", Amount = 1 }, RewardText = "$1", Claimed = false },
			Last = { ArenaWins = 7 },
		},
	}
	return tick(data)
end

local data = run(false)
local seen = {}
for _, m in data.Missions.Daily do
	check(m.Stat ~= "ArenaWins", "arena mission is still there")
	check(not seen[m.Stat], "two missions count " .. m.Stat)
	seen[m.Stat] = true
end
check(#data.Missions.Daily == 3, "still three missions")
check(data.Missions.Daily[1].Id == "d_open5" and data.Missions.Daily[3].Id == "d_steal1", "the other missions stay")
check(data.Missions.Last.TowerWins == 0, "tower wins are tracked")
check(run(true).Missions.Daily[2].Id == "d_arena", "a finished arena mission stays claimable")

-- a full Index leaves nobody to discover: such a mission finishes by itself instead of blocking the story for good
local all = {}
for _, inf in Config.InfluencerList do
	all[inf.Id] = true
end
local function story(discovered: any): boolean
	local d = run(true, discovered)
	d.Missions.Story = mission("story", "Discovered", false)
	d.Missions.Story.Target = 10
	return tick(d).Missions.Story.Done
end
check(story(all), "full Index finishes a discover mission")
all.mrfeast = nil
check(not story(all), "one missing influencer: the mission waits")

if failed > 0 then
	process.exit(1)
end
print("retired_mission_test OK")
