-- Rebirth end to end on the real DataService + LevelService + RebirthService with mocked Roblox APIs.
-- Run from the repo root: lune run tests/rebirth_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local task = require("@lune/task")

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end

-- fake instances --------------------------------------------------------
local function signal(): any
	local list = {}
	local s = {}
	function s:Connect(fn)
		table.insert(list, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in list do
			task.spawn(fn, ...)
		end
	end
	return s
end
local INST = {}
local function inst(class: string, props: any?): any
	local o: any = { Class = class, Attr = {}, Kids = {}, IsInst = true }
	for _, e in { "PlayerAdded", "PlayerRemoving", "CharacterAdded", "OnServerEvent" } do
		o[e] = signal()
	end
	for k, v in props or {} do
		o[k] = v
	end
	return setmetatable(o, INST)
end
INST.__index = function(o, k)
	local m = rawget(INST, k)
	if m then
		return m
	end
	for _, kid in rawget(o, "Kids") do
		if rawget(kid, "Name") == k then
			return kid
		end
	end
	return nil
end
INST.__newindex = function(o, k, v)
	if k == "Parent" and type(v) == "table" and v.Kids then
		table.insert(v.Kids, o)
	end
	rawset(o, k, v)
end
function INST:IsA(c)
	return self.Class == c or (c == "BasePart" and self.Class == "Part")
end
function INST:GetAttribute(k)
	return self.Attr[k]
end
function INST:SetAttribute(k, v)
	self.Attr[k] = v
end
function INST:FindFirstChild(n)
	for _, kid in self.Kids do
		if rawget(kid, "Name") == n then
			return kid
		end
	end
	return nil
end
function INST:FindFirstChildOfClass(c)
	for _, kid in self.Kids do
		if kid.Class == c then
			return kid
		end
	end
	return nil
end
function INST:Destroy()
	local p = rawget(self, "Parent")
	local i = p and p.Kids and table.find(p.Kids, self)
	if i then
		table.remove(p.Kids, i)
	end
end
function INST:GetPlayers()
	return self.List
end

local players = inst("Players", { List = {} })
-- an old save: owns a character that was replaced later (Config.ReplacedInfluencers)
local HYBRID = "fuse:lirili_larila.21+trippi_troppi.13"
local saved = {
	Influencers = { a = { Uid = "a", Id = "rizz_lord", Mutation = "Normal", Copies = 3 },
		h = { Uid = "h", Id = HYBRID, Mutation = "Normal", Copies = 2 } },
	-- both were on a trip when influencer vacations were removed from the game
	Vacation = { Trips = { a = { Dest = "sock", Id = "rizz_lord", Mutation = "Normal", Start = os.time(), Back = os.time() + 43_200, Seed = 1 },
		h = { Dest = "sock", Id = HYBRID, Mutation = "Normal", Start = os.time(), Back = os.time() + 43_200, Seed = 2 } },
		Souvenirs = { couch_coin = 1 }, Count = 5, Sets = {} },
	Discovered = { rizz_lord = true, npc_norbert = true },
	DiscoveredMutations = { npc_norbert = { Normal = true } },
}
local store = { GetAsync = function() end }
function store:UpdateAsync(_, fn)
	return fn(saved)
end
function store:SetAsync() end
local services: any = {
	Players = players,
	DataStoreService = { GetDataStore = function() return store end, GetRequestBudgetForRequestType = function() return 100 end },
	HttpService = { GenerateGUID = function() return tostring(math.random(1e9)) .. "-aaaa-bbbb" end, JSONEncode = function() return "{}" end },
	RunService = { IsStudio = function() return true end, IsServer = function() return true end },
	ReplicatedStorage = { Shared = { Config = "Config", MenuList = "MenuList", Remotes = "Remotes", Signal = "Signal", Sounds = "Sounds", SnapshotPatch = "SnapshotPatch", Titles = "Titles", WorldText = "WorldText", VehiclePaint = "VehiclePaint" } },
}
local fakeGame: any = { JobId = "test", PlaceId = 0, PrivateServerId = "" }
function fakeGame:GetService(n)
	return services[n] or setmetatable({}, { __index = function() return function() end end })
end
function fakeGame:BindToClose() end

local sent: { any } = {}
local events: any = {}
local remotes = {
	Event = function(name)
		if not events[name] then
			events[name] = { OnServerEvent = signal() }
			local e = events[name]
			function e:FireClient(_, ...)
				table.insert(sent, { name, ... })
			end
			function e:FireAllClients(...)
				table.insert(sent, { name, ... })
			end
		end
		return events[name]
	end,
	Function = function()
		return {}
	end,
}
local Registry: any = {}
local cache: any = { Remotes = remotes, Registry = Registry }
local env: any = {
	Color3 = roblox.Color3, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, UDim2 = roblox.UDim2, Enum = roblox.Enum,
	NumberSequence = roblox.NumberSequence, ColorSequence = roblox.ColorSequence, NumberRange = roblox.NumberRange, Vector2 = roblox.Vector2,
	Instance = { new = function(c) return inst(c) end }, task = task, game = fakeGame, warn = warn,
	workspace = { GetServerTimeNow = function() return os.clock() end },
	typeof = function(v) return if type(v) == "table" and rawget(v, "IsInst") then "Instance" else typeof(v) end,
	script = { Parent = { Parent = { Registry = "Registry" } } },
}
local function load(name: string): any
	if cache[name] == nil then
		local path = if name:find("Service$") then "src/server/Services/" else "src/shared/"
		cache[name] = luau.load(fs.readFile(path .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
env.require = load
env.script.Parent = setmetatable({ Parent = env.script.Parent.Parent }, { __index = function(_, k) return k end })

local Config = load("Config")
local Plan = load("ViralRunPlan")
Config.Rebirth.ChargeSeconds, Config.Rebirth.FallSeconds = 0.3, 0.1

-- rules -----------------------------------------------------------------
check(not Config.FameUnlocked(1, 0, 10) and Config.FameUnlocked(10, 0, 10), "no rebirth: gates follow the level")
check(Config.FameUnlocked(1, 1, 50), "one rebirth: everything open at level 1")
local last = Config.ViralRun.Stages[#Config.ViralRun.Stages]
check(Plan.RunSpeed(1, 0, 1) > Plan.RunSpeed(1, 0), "a rebirth makes a level 1 runner faster")
check(Plan.RunSpeed(1, 0, 99) <= Plan.RunSpeed(last.Level, 0) + 1, "the speed bonus is capped near the last stage's level")
check(Plan.RunSpeed(100, 0, 99) <= Config.ViralRun.SpeedMax, "SpeedMax holds")

-- the whole flow --------------------------------------------------------
for _, n in { "DataService", "LevelService", "RebirthService" } do
	Registry[n] = load(n)
end
for _, n in { "DataService", "LevelService", "RebirthService" } do
	Registry[n]:Init()
end
task.spawn(function() Registry.DataService:Start() end)
task.spawn(function() Registry.LevelService:Start() end)

local p = inst("Player", { UserId = 7, Name = "T", DisplayName = "T", Parent = players })
local char, hum
local function spawnChar()
	char = inst("Model")
	hum = inst("Humanoid", { Health = 100 })
	hum.Parent = char
	local root = inst("Part", { Name = "HumanoidRootPart", Position = roblox.Vector3.new(0, 5, 0), Anchored = false })
	root.Parent = char
	rawset(p, "Character", char)
	return root
end
local root = spawnChar()
table.insert(players.List, p)
players.PlayerAdded:Fire(p)
task.wait(1.5)
local data = Registry.DataService.Get(p)
check(data ~= nil, "player loaded")
check(data.Influencers.a and data.Influencers.a.Id == "lirili_larila" and data.Influencers.a.Copies == 3, "an old save gets the new character with its copies")
check(data.Discovered.trippi_troppi and data.DiscoveredMutations.trippi_troppi.Normal and not data.Discovered.npc_norbert, "the Index follows the swap")
check(data.Influencers.h and data.Influencers.h.Id == HYBRID and data.Influencers.h.Copies == 2 and not data.Discovered[HYBRID], "a hybrid survives a save and stays out of the Index")
check(data.Vacation == nil, "old vacation trips are dropped, the influencers above stay")
-- everything from the Battle Pass must live through a rebirth
data.Influencers.clout = { Uid = "clout", Id = "captain_clout", Mutation = "Normal", Copies = 1 }
data.BattlePass = { Season = "s1", Points = 10_000, Premium = true, Free = {}, Paid = { ["50"] = true } }
data.Cosmetics = { Owned = { trail_fire = true }, Trail = "trail_fire" }
task.wait(1.6) -- the level tick pays Fame for the new influencer before the test starts
local press = function() remotes.Event("Rebirth").OnServerEvent:Fire(p) end
local function reset(cash)
	data.Cash, data.Level, data.XP, data.Rebirths = cash, 60, 123, 0
	data.Base = { hq = 1 }
	Registry.LevelService.Refresh(p)
end

reset(5)
press()
task.wait(0.05)
check(not root.Anchored and data.Level == 60, "not enough cash: nothing starts")

reset(30_000_000)
press()
press()
task.wait(0.05)
check(root.Anchored and char:GetAttribute("Ascending"), "charging: held in place")
check(data.Cash == 30_000_000 and data.Level == 60 and data.Rebirths == 0, "charging: nothing taken yet")
task.wait(0.7)
check(data.Rebirths == 1, "exactly one rebirth after a double click")
check(data.Level == 1 and data.XP == 0 and p:GetAttribute("Level") == 1, "Fame is zero")
check(data.Cash == Config.Game.StartCash and next(data.Base) == nil, "cash and base reset")
check(data.Influencers.clout and data.Influencers.clout.Id == "captain_clout" and data.Influencers.a, "influencers stay, the Battle Pass one too")
check(data.BattlePass.Premium and data.BattlePass.Points == 10_000 and data.Cosmetics.Owned.trail_fire, "Battle Pass progress and cosmetics stay")
local clout = Registry.DataService.BuildSnapshot(p).Influencers.clout
check(clout and clout.Id == "captain_clout", "the client still gets the Battle Pass influencer")
check(Config.PlayerFameUnlocked(p, 50), "Lv 50 gates stay open")
check(not root.Anchored and not char:GetAttribute("Ascending") and not char:FindFirstChild("RebirthShield"), "released")
task.wait(1.6)
check(data.Level == 1 and data.XP < 20, "the level tick adds no Fame for the rebirth (XP " .. data.XP .. ")")

reset(30_000_000)
press()
task.wait(0.05)
data.Cash = 0
task.wait(0.6)
check(data.Rebirths == 0 and data.Level == 60 and not root.Anchored, "cash spent while charging: cancelled, nothing reset")

reset(30_000_000)
press()
task.wait(0.05)
hum.Health = 0
task.wait(0.6)
check(data.Rebirths == 0 and data.Cash == 30_000_000, "died while charging: cancelled for free")

local phases = {}
for _, e in sent do
	if e[1] == "RebirthFx" then
		table.insert(phases, e[3])
	end
end
check(table.concat(phases, " ") == "Charge Boom Charge Cancel Charge Cancel", "clients got: " .. table.concat(phases, " "))
print(if failed then "FAILED" else "OK")
process.exit(if failed then 1 else 0)
