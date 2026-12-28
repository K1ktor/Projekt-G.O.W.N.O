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
local claims: any, opened: { string } = {}, {} -- the ClaimMission handler of the last tick, crates it opened
local function tick(data: any): any
	local signal = { Connect = function() end }
	local plr: any = { UserId = 1, Name = "Tester" }
	local players = { PlayerRemoving = signal, PlayerAdded = signal, GetPlayers = function() return { plr } end }
	plr.Parent = players
	local Registry: any = { DataService = { Get = function() return data end, QueuePush = function() end } }
	claims = { Player = plr }
	local function openCrate(_, id) table.insert(opened, id) return { Id = "mrfeast" } end
	Registry.CrateService = { OpenCrate = openCrate, OpenCrateQuiet = openCrate }
	local remote = { OnServerEvent = { Connect = function(_, fn) table.insert(claims, fn) end }, FireClient = function() end }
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

-- stamp card: starts with free stamps, one per finished daily mission, never loses any, the prize only grows
local function cardOf(card: any, dailyDay: number?): any
	local d = run(false)
	d.Missions.Card, d.Missions.DailyDay = card, dailyDay or today
	d.Stats.CratesOpened += 1 -- finishes d_open5
	return tick(d).Missions
end
local C = Config.Missions.StampCard
local m = run(false).Missions
check(m.Card.Stamps == C.Free and m.Card.Target == C.Target and C.Free > 0, "a new card has free stamps")
check(Config.Crates[m.Card.Reward.CrateId], "the prize is a real crate")
m = cardOf({ Stamps = 5, Target = 14, Reward = { Kind = "Crate", CrateId = "diamond" }, RewardText = "Diamond Crate" })
check(m.Card.Stamps == 6, "one mission, one stamp, not " .. m.Card.Stamps)
m = cardOf({ Stamps = 5, Target = 14, Reward = { Kind = "Crate", CrateId = "diamond" }, RewardText = "Diamond Crate" }, today - 9)
check(m.Card.Stamps == 5 and m.Card.Reward.CrateId == "diamond", "days away take nothing")
m = cardOf({ Stamps = 5, Target = 14, Reward = { Kind = "Crate", CrateId = "silver" }, RewardText = "Silver Crate" }, today - 1)
check(m.Card.Reward.CrateId == "neon" and m.Card.RewardText == Config.Crates.neon.Name, "a new day may bring a better prize")
check(cardOf({ Stamps = 0 / 0 }).Card.Stamps == C.Free + 1, "a broken card is replaced")

local function claim(kind: string)
	claims[1](claims.Player, kind)
end
local full = run(false)
full.Missions.Card = { Stamps = 15, Target = 14, Reward = { Kind = "Crate", CrateId = "gold" }, RewardText = "Gold Crate" }
tick(full)
claim("Card")
claim("Card")
check(#opened == 1 and opened[1] == "gold", "a full card pays once")
check(full.Missions.Card.Stamps == C.Free + 1 and full.Missions.Card.Target == C.Target, "extra stamps go to the next card")
full.Missions.Card.Stamps = C.Target
claim("All")
check(#opened == 2 and full.Missions.Card.Stamps == C.Free, "CLAIM ALL takes it too")

if failed > 0 then
	process.exit(1)
end
print("retired_mission_test OK")
