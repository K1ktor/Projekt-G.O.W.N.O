-- Lava Rift eruption: rules, reward balance + whole server flow on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/volcano_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

----------------------------------------------------------------------
-- Mocks
----------------------------------------------------------------------
local clock = 1000
local function inst(class: string, props: any?): any
	local o = props or {}
	o.ClassName, o.attrs = class, {}
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
	return o
end
local players: any = { list = {} }
function players:GetPlayers() return table.clone(self.list) end
local CRATER = V3.new(2840, 17.6, 150)
local craterPart = inst("Part", { Position = CRATER })
local workspaceMock: any = {}
function workspaceMock:GetServerTimeNow() return clock end
function workspaceMock:GetAttribute() return nil end -- BossActive
function workspaceMock:FindFirstChild(n)
	return if n == "Map" then { FindFirstChild = function(_, k) return if k == "Crater" then craterPart else nil end } else nil
end
function workspaceMock:Raycast(from, dir)
	return if from.Y > -38 and from.Y + dir.Y < -38 then { Position = V3.new(from.X, -38, from.Z) } else nil
end
local messages, throws = {}, {}
local remotes = { Event = function(name)
	return {
		FireClient = function(_, p, text) table.insert(messages, { p, name, text }) end,
		FireAllClients = function(_, info) table.insert(throws, info) end,
	}
end }
local replicated = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
local registry: any = {}
local cache: any = {}
local env: any
local function load(name: any): any
	if name == "Registry" then return registry end
	if name == "Remotes" then return remotes end
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local names = setmetatable({}, { __index = function(_, k) return k end })
local state: any
local stop = {}
env = {
	Color3 = roblox.Color3, Vector3 = V3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = load, workspace = workspaceMock,
	game = { GetService = function(_, n) return if n == "Players" then players else replicated end },
	Instance = { new = function(c) state = inst(c); return state end },
	RaycastParams = { new = function() return {} end },
	task = { wait = function() error(stop) end },
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local Plan = load("VolcanoPlan")
local V = Config.Volcano

----------------------------------------------------------------------
-- Rules + balance
----------------------------------------------------------------------
local function averageIncome(crateId: string): number
	local sum, weight = 0, 0
	for rarity, w in Config.Crates[crateId].Odds do
		local pool = Config.CratePool(crateId, rarity)
		for _, inf in pool do
			sum += w * inf.Income / #pool
		end
		weight += w
	end
	return sum / weight
end
local normal, normalWeight = 0, 0
for id, w in Config.BiomeCrates.lava do
	normal += w * averageIncome(id)
	normalWeight += w
end
normal /= normalWeight
local small, smallWeight = 0, 0
for _, e in V.Crates do
	check(Config.Crates[e.Id] and not Config.Crates[e.Id].RobuxProduct, "bad crate " .. e.Id)
	small += e.Weight * averageIncome(e.Id)
	smallWeight += e.Weight
end
small /= smallWeight
for _, onIsland in { 0, 1, 3, 7, 30 } do
	local n = Plan.CrateCount(onIsland)
	local mean = (small * (n - 1) + averageIncome(V.Jackpot)) / n
	print(("players %2d: %2d crates, average crate worth %.0f%% of a normal lava crate"):format(onIsland, n, mean / normal * 100))
	check(mean <= normal * 1.1, "eruption crates must not beat the normal lava crates")
	check(n <= V.CratesMax, "crate cap")

	local list = Plan.Schedule(n, math.random)
	local crates = 0
	for i, t in list do
		crates += if t.Kind == "Crate" then 1 else 0
		check(i == 1 or t.At >= list[i - 1].At, "schedule in order")
	end
	check(crates == n and list[#list].CrateId == V.Jackpot, "jackpot comes last")
end
check(Plan.PickCrate(0) == V.Crates[1].Id and Plan.PickCrate(0.9999) == V.Crates[#V.Crates].Id, "pick edges")
check((Plan.Arc(CRATER, V3.new(2500, -38, 0), 0) - CRATER).Magnitude < 0.01, "arc starts in the crater")
check((Plan.Arc(CRATER, V3.new(2500, -38, 0), 1) - V3.new(2500, -38, 0)).Magnitude < 0.01, "arc ends at the target")
check(Config.Game.NormalWalkSpeed * V.BombFlight > V.BombRadius * 2, "a walking player can leave the circle in time")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local points = { V3.new(0, 0, 0) }
for x = 2340, 3220, 40 do
	for z = -320, 320, 40 do
		table.insert(points, V3.new(x, -37.8, z))
	end
end
local spawned, knocks = {}, {}
local lying = { V3.new(2500, -35, 0) }
registry.MapService = {
	GetZones = function() return { { Id = "lava", Name = "Lava Rift", MinLevel = 35, Center = V3.new(2780, -38, 0), HalfX = 460, HalfZ = 340 } } end,
	GetZoneAt = function(_, p) return if math.abs(p.X - 2780) < 460 then { Id = "lava" } else { Id = "hub" } end,
	GetCrateSpawnPoints = function() return points end,
	CanEnter = function(_, p) return p.level >= 35 end,
}
registry.CrateService = {
	GetActiveCrates = function()
		local out = {}
		for _, p in lying do table.insert(out, { GetPivot = function() return { Position = p } end }) end
		return out
	end,
	SpawnMapCrate = function(_, id, pos, landed)
		check(landed == true, "lands without a second sky drop")
		for _, p in lying do
			check((V3.new(p.X, 0, p.Z) - V3.new(pos.X, 0, pos.Z)).Magnitude >= V.CrateGap, "crates don't overlap")
		end
		check((V3.new(pos.X, 0, pos.Z) - V3.new(CRATER.X, 0, CRATER.Z)).Magnitude > V.VolcanoClear, "not inside the volcano")
		check(math.abs(pos.X - 2780) < 460, "stays on the island")
		table.insert(lying, pos)
		table.insert(spawned, id)
	end,
}
registry.CombatService = { Knock = function(_, p) table.insert(knocks, { p, clock }); return true end }

local function newPlayer(level: number, pos: any): any
	local hum = inst("Humanoid", { Health = 100 })
	local root = inst("Part", { Position = pos })
	local p = { level = level, root = root }
	p.Character = {
		FindFirstChildOfClass = function() return hum end,
		FindFirstChild = function(_, n) return if n == "HumanoidRootPart" then root else nil end,
	}
	table.insert(players.list, p)
	return p
end

local Svc = luau.load(fs.readFile("src/server/Services/VolcanoService.luau"), { debugName = "VolcanoService", environment = env, injectGlobals = true })()
Svc:Init()
pcall(Svc.Start, Svc)
local function get(k) return state:GetAttribute(k) end
local function run(seconds: number)
	for _ = 1, math.ceil(seconds / 0.1) do
		clock += 0.1
		Svc._step()
	end
end

run(V.FirstAfter + 60)
check(get("Phase") == "Idle", "nothing on an empty server")
local rookie = newPlayer(5, V3.new(0, 3, 0))
run(60)
check(get("Phase") == "Idle" and #messages == 0, "nothing when nobody may enter")
local pro = newPlayer(40, V3.new(2600, -35, 40))
local climber = newPlayer(40, CRATER + V3.new(0, 3, 0))
run(25)
check(get("Phase") == "Warning" and get("Crater") == CRATER, "warning starts")
check(#messages == 3, "everybody hears about it")
for _, m in messages do
	check((m[1] == rookie) == (m[2] == "Notify"), "banner only for players who can come")
end
check(#throws == 0, "nothing flies during the warning")
while get("Phase") == "Warning" do run(0.1) end
local blastAt = clock
check(#knocks == 1 and knocks[1][1] == climber, "whoever stands in the crater is launched")
climber.root.Position = V3.new(3100, -35, -200)
run(V.EruptSeconds + V.CrateFlight + 1)
check(get("Phase") == "Idle", "eruption ends")
check(#spawned == Plan.CrateCount(2) and spawned[#spawned] == V.Jackpot, "all crates landed, jackpot last: " .. #spawned)
local bombs = 0
for _, t in throws do
	if t.Kind == "Bomb" then
		bombs += 1
		check(t.To.Y == -38, "bomb lands on the ground")
	end
	check(t.Land > t.At, "flight time")
end
check(bombs > 20, "bombs fly")
for _, k in knocks do
	check(k[1] ~= rookie, "players elsewhere are safe")
end

local before = clock
while get("Phase") == "Idle" do run(0.1) end
check(clock - before > V.IntervalMin - 5 and clock - before < V.IntervalMax + 5, "break between eruptions")
check(not Svc.ForceStart(5), "no second eruption at once")

-- standing still under fire for many eruptions: it must hurt sometimes, but not all the time
knocks = {}
climber.root.Position = V3.new(0, 3, 0)
for _ = 1, 40 do
	lying = {}
	while get("Phase") ~= "Idle" do run(0.1) end
	check(Svc.ForceStart(1), "dev start")
	run(2)
end
while get("Phase") ~= "Idle" do run(0.1) end
print(("a player who never moves is hit %.1f times per eruption"):format(#knocks / 40))
check(#knocks / 40 > 1 and #knocks / 40 < 12, "bomb pressure")

-- dev console: at once, also in the middle of an eruption
for _ = 1, 3 do
	check(Svc.ForceStart(0, true), "dev restart")
	run(0.6)
	check(get("Phase") == "Erupting", "erupts at once")
	run(8)
end
while get("Phase") ~= "Idle" do run(0.1) end
check(Svc:ForceStart(0, true), "colon call works")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("volcano_test OK")
