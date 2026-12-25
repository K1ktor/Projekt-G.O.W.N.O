-- Stats page: formats, jokes and the counters of the real StatsService on a fake world.
-- Run from the repo root with Lune: `lune run tests/player_stats_test`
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

local function load(path: string, env: any): any
	env.Vector3, env.Color3 = roblox.Vector3, roblox.Color3
	return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
end

-- Shared/PlayerStats --------------------------------------------------
local FormatNumber = function(n: number): string
	return if n < 1000 then tostring(math.floor(n)) else string.format("%.1fK", n / 1000)
end
local PlayerStats = load("src/shared/PlayerStats.luau", {
	script = { Parent = { Config = "Config" } },
	require = function()
		return { FormatNumber = FormatNumber }
	end,
})
local ids, defs = {}, {}
for _, group in PlayerStats.Groups do
	for _, def in group.Rows do
		check(not ids[def.Id], "unique id " .. def.Id)
		ids[def.Id] = true
		defs[def.Id] = def
		local sorted = def.Jokes[1][1] == 0
		for i = 2, #def.Jokes do
			sorted = sorted and def.Jokes[i][1] > def.Jokes[i - 1][1]
		end
		check(sorted, def.Id .. " jokes start at 0 and are sorted")
		check(PlayerStats.Read({}, def) == 0, def.Id .. " is 0 on an old save")
	end
end
check(PlayerStats.Read({ Stats = { StillSeconds = 61.7 } }, defs.still) == 61, "fractions are cut")
check(PlayerStats.Read({ Stats = { StillSeconds = 0 / 0 } }, defs.still) == 0, "NaN reads as 0")
check(PlayerStats.Read({ Discovered = { a = true, b = true } }, defs.discovered) == 2, "count of table keys")
check(PlayerStats.Format(defs.still, 45) == "45s", "45s")
check(PlayerStats.Format(defs.still, 125) == "2m 05s", "2m 05s")
check(PlayerStats.Format(defs.playtime, 192) == "3h 12m", "3h 12m")
check(PlayerStats.Format(defs.driven, 640) == "640 m", "640 m")
check(PlayerStats.Format(defs.driven, 12_400) == "12.4 km", "12.4 km")
check(PlayerStats.Joke(defs.falls, 0) == defs.falls.Jokes[1][2], "first joke at 0")
check(PlayerStats.Joke(defs.falls, 9) == defs.falls.Jokes[2][2], "second joke below 10")
check(PlayerStats.Joke(defs.falls, 9_999) == defs.falls.Jokes[#defs.falls.Jokes][2], "last joke at the top")

-- StatsService --------------------------------------------------------
local clock = 0
local function event(): any
	local list = {}
	return { Connect = function(_, fn)
		table.insert(list, fn)
	end, Fire = function(...)
		for _, fn in list do
			fn(...)
		end
	end }
end
local knockedChanged = event()
local hum: any = { Health = 100 }
local root: any = { Position = roblox.Vector3.new(0, 5, 0) }
local attributes: any = {}
local char = {
	FindFirstChildOfClass = function()
		return hum
	end,
	FindFirstChild = function()
		return root
	end,
	GetAttribute = function(_, k)
		return attributes[k]
	end,
	GetAttributeChangedSignal = function()
		return knockedChanged
	end,
}
local player: any = { Character = char, CharacterAdded = event() }
local data: any = { Stats = { Steals = 4 } } -- a save from before this page
local loaded = false
local removing = event()
local Players = { PlayerAdded = event(), PlayerRemoving = removing, GetPlayers = function()
	return { player }
end }
local loop: thread
local registry = { DataService = { Get = function()
	return if loaded then data else nil
end } }
local parent = { Parent = { Registry = registry } }
local StatsService = load("src/server/Services/StatsService.luau", {
	script = { Parent = parent },
	game = { GetService = function(_, name)
		return if name == "Players" then Players else { Shared = { Config = { Missions = {} } } }
	end },
	require = function(m)
		return m
	end,
	os = { clock = function()
		return clock
	end },
	task = { wait = function()
		return coroutine.yield()
	end },
	warn = function(msg)
		check(false, msg)
	end,
})
StatsService:Init()
loop = coroutine.create(function()
	StatsService:Start()
end)
coroutine.resume(loop)
local function tick(move: any?)
	if move then
		root.Position += move
	end
	clock += 1
	assert(coroutine.resume(loop, 1))
end
local V = roblox.Vector3.new

tick()
tick()
check(data.Stats.StillSeconds == nil, "nothing counted before the save is loaded")
loaded = true
tick()
tick()
check(data.Stats.StillSeconds == 2, "standing still counts seconds")
tick(V(20, 0, 0))
check(data.Stats.StillSeconds == 2 and math.abs(data.Stats.WalkMeters - 5.6) < 1e-6, "walking counts meters, not standing")
tick(V(900, 0, 0))
check(math.abs(data.Stats.WalkMeters - 5.6) < 1e-6, "a teleport is not a walk")
hum.SeatPart = {}
tick(V(50, 0, 0))
tick()
hum.SeatPart = nil
tick()
check(data.Stats.StillSeconds == 2 and math.abs(data.Stats.WalkMeters - 5.6) < 1e-6, "sitting in a car counts nothing")
attributes.Knocked = true
knockedChanged.Fire()
tick()
attributes.Knocked = nil
knockedChanged.Fire()
check(data.Stats.KnockedDown == 1, "one knockdown counted once")
check(data.Stats.StillSeconds == 2, "lying on the floor is not standing")
StatsService.CountFall(player)
StatsService:CountFall(player)
check(data.Stats.VoidFalls == 1, "one fall seen twice counts once")
clock += 5
StatsService.CountFall(player)
check(data.Stats.VoidFalls == 2, "the next fall counts")
check(data.Stats.Steals == 4, "old counters untouched")
data.Stats.VoidFalls = 0 / 0
clock += 5
StatsService.CountFall(player)
check(data.Stats.VoidFalls == 1, "a broken number starts again from 0")

print(if failed == 0 then "ALL OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
