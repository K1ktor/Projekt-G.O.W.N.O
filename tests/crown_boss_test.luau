-- Crown Clash and the server boss: a clash that comes up during the fight waits, is announced again afterwards and leaves
-- time to walk over. Real CrownService lifecycle on fakes. Run from the repo root: `lune run tests/crown_boss_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = roblox.Vector3.zero, HalfX = 900, HalfZ = 340 })
local C = w.load("Config").CrownClash
local now = 10_000
local log: { { At: number, Text: string } } = {}
local function say(_, text: string)
	table.insert(log, { At = now, Text = text })
end

local map = w.inst("Folder", "Map", w.workspace)
local arena = w.inst("Model", "CrownArena", map)
arena:SetAttribute("Center", roblox.Vector3.zero)
arena:SetAttribute("Radius", 40)
for _, name in { "CrownSpot", "Beacon" } do
	w.inst("Part", name, arena).CFrame = roblox.CFrame.new()
end
local world = setmetatable({ WaitForChild = function() return map end }, { __index = w.workspace })
-- parts of the crown itself are not interesting here: anything goes
local anything: any
anything = setmetatable({}, { __index = function() return anything end, __newindex = function() end, __call = function() return anything end })
local shared = setmetatable({}, { __index = function(_, k) return k end })
local service = luau.load(fs.readFile("src/server/Services/CrownService.luau"), {
	debugName = "CrownService",
	injectGlobals = true,
	environment = {
		game = { GetService = function(_, n)
			return if n == "Players" then { GetPlayers = function() return { {} } end, PlayerRemoving = { Connect = function() end } } elseif n == "Workspace" then world else { Shared = shared }
		end },
		workspace = world,
		script = { Parent = { Parent = { Registry = "Registry", IslandDecor = { CrownArena = "CrownArena" } } } },
		require = function(name)
			if name == "Remotes" then
				return { Event = function() return { FireAllClients = say, FireClient = function() end } end }
			end
			return if name == "CrownArena" or name == "Sounds" then anything else w.load(name)
		end,
		os = { time = function() return math.floor(now) end, clock = function() return now end },
		task = { wait = function(s) now += s coroutine.yield() end },
		Instance = { new = function() return anything end },
		Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2,
		warn = function(...) check(false, "warning: " .. tostring((...))) end,
	},
})()

service:Init()
local thread = coroutine.create(function() service:Start() end)
local function run(seconds: number)
	local till = now + seconds
	while now < till do
		local ok, err = coroutine.resume(thread)
		if not ok then
			error(err)
		end
	end
end
local function find(text: string, after: number): number?
	for _, l in log do
		if l.At >= after and string.find(l.Text, text, 1, true) then
			return l.At
		end
	end
	return nil
end

run(C.FirstDelay + 5)
local warned, started = find("starts in", 0), find("CROWN CLASH!", 0)
check(warned and started and started - warned >= C.Warning - 1, "normally: a warning, then the clash")

-- the boss lands before the next one and stays longer than its start time
run(C.Interval - 60)
w.workspace:SetAttribute("BossActive", true)
local from = now
run(200)
check(not find("starts in", from) and not find("CROWN CLASH!", from), "nothing during the boss fight")
check(w.workspace:GetAttribute("CrownNextAt") > now, "the shown time is still ahead")
w.workspace:SetAttribute("BossActive", nil)
from = now
run(C.Warning + 10)
warned, started = find("starts in", from), find("CROWN CLASH!", from)
check(warned and started and started - warned >= C.Warning - 2, "after the fight: the warning comes first")

print(if failed == 0 then "crown_boss_test: OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
