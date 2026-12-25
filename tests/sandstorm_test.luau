-- Desert sandstorm: rules + whole server flow on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/sandstorm_test`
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
local function signal(): any
	local s = { fns = {} }
	function s:Connect(fn) table.insert(self.fns, fn) end
	function s:Fire(...) for _, fn in self.fns do fn(...) end end
	return s
end
local prompts: any = {} -- every living ProximityPrompt
local function inst(class: string, props: any?): any
	local o = props or {}
	o.ClassName, o.attrs, o.Triggered = class, {}, signal()
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
	function o:Destroy() self.Dead = true end
	if class == "ProximityPrompt" then table.insert(prompts, o) end
	return o
end

local players: any = { list = {}, PlayerRemoving = signal() }
function players:GetPlayers() return table.clone(self.list) end
local CENTER = V3.new(1560, -12, 0)
local blocked = false
local workspaceMock: any = {}
function workspaceMock:GetServerTimeNow() return clock end
function workspaceMock:FindFirstChild() return nil end
-- the drag strip (|z| < 22) is road, everything else sand
function workspaceMock:Raycast(from)
	return { Position = V3.new(from.X, CENTER.Y, from.Z), Material = if blocked or math.abs(from.Z) < 22 then roblox.Enum.Material.Asphalt else roblox.Enum.Material.Sand }
end
function workspaceMock:GetPartBoundsInBox(cf) return if cf.Position.X > 1960 then { true } else {} end
local toasts: any = {}
local remotes = { Event = function()
	return { FireClient = function(_, p, text) table.insert(toasts, { p, text }) end }
end }
local replicated = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
local registry: any = {}
local cache: any = {}
local env: any
local function load(name: any): any
	if name == "Registry" then return registry end
	if name == "Remotes" then return remotes end
	if name == "Sounds" then return { PlayAt = function() end } end
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
local names = setmetatable({}, { __index = function(_, k) return k end })
local made: any = {}
local stop = {}
env = {
	Color3 = roblox.Color3, Vector3 = V3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = load, workspace = workspaceMock,
	game = { GetService = function(_, n) return if n == "Players" then players else replicated end },
	Instance = { new = function(c) local o = inst(c); if not made[c] then made[c] = o end; return o end },
	RaycastParams = { new = function() return {} end },
	OverlapParams = { new = function() return {} end },
	task = { wait = function() error(stop) end },
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local Plan = load("SandstormPlan")

----------------------------------------------------------------------
-- Rules
----------------------------------------------------------------------
local HX = 520
check(math.abs(Plan.Front(0, HX) + HX) < 1e-6 and math.abs(Plan.Front(Plan.Cross, HX) - HX - Plan.Band) < 1e-6, "crosses the whole island")
for s = -HX, HX, 40 do
	local at = Plan.RevealAt(s, HX)
	check(at > 0 and at <= Plan.Cross + 1e-6, "revealed during the storm")
	check(Plan.Intensity(s, at, HX) < 1e-6 and Plan.Intensity(s, at - 4, HX) > 0.5, "treasure appears right behind the cloud")
end
check(Plan.HeatLevel(1000) == 1 and Plan.HeatLevel(100) == 3 and Plan.HeatLevel(5) == 5, "compass")

-- Economy: an ordinary mound is worth less than an ordinary crate of this island, the chest is the prize
local function meanPrice(weights: any): number
	local sum, total = 0, 0
	for id, w in weights do
		check(Config.Crates[id] and not Config.Crates[id].RobuxProduct and not Config.Crates[id].RequiresRebirths, "bad crate " .. id)
		sum += Config.Crates[id].Price * w
		total += w
	end
	return sum / total
end
local island = meanPrice(Config.BiomeCrates.desert)
check(meanPrice(Plan.Rewards.Mound.Crates) < island, "mounds must not beat the free crates of the island")
check(meanPrice(Plan.Rewards.Royal.Crates) > island, "the chest must beat them")
check(meanPrice(Plan.Rewards.Royal.Crates) < meanPrice(Config.BiomeCrates.lava), "but not the next islands")
local income = 1000
local cashSum, crates, N = 0, 0, 20000
for _ = 1, N do
	local crate, cash = Plan.Roll(false, income, math.random(), math.random())
	check((crate ~= nil) ~= (cash > 0), "a mound holds a crate or cash")
	cashSum += cash
	crates += if crate then 1 else 0
end
check(math.abs(crates / N - Plan.Rewards.Mound.CrateChance) < 0.02, "crate chance")
local _, royalCash = Plan.Roll(true, income, 0.9999, 0.9999)
check(royalCash == income * Plan.Rewards.Royal.CashSeconds, "chest cash")
local perStorm = (cashSum / N * Plan.MoundCount(1) + royalCash) / income
local cycle = Plan.Warn + Plan.Cross + Plan.Hunt + (Plan.PauseMin + Plan.PauseMax) / 2
check(perStorm < cycle * 0.5, ("cash of a solo storm = %.0f s of income per %.0f s"):format(perStorm, cycle))

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local ZONE = { Id = "desert", Name = "Neon Desert", MinLevel = 10, Center = CENTER, HalfX = 520, HalfZ = 380 }
local crateSpawn = V3.new(1700, -12, 100)
local spawned: any, cash: any, fame: any = {}, {}, {}
registry.MapService = {
	GetZones = function() return { { Id = "hub" }, ZONE } end,
	GetZoneAt = function(_, p) return if math.abs(p.X - 1560) < 520 then ZONE else { Id = "hub" } end,
	GetCrateSpawnPoints = function() return { crateSpawn, V3.new(0, 0, 0) } end,
	CanEnter = function(_, p) return p.level >= 10 end,
}
local spawnWorks = true
registry.CombatService = { PlayerKnocked = signal(), IsKnocked = function() return false end }
registry.DataService = { Get = function() return {} end, AddCash = function(_, p, n) cash[p] = (cash[p] or 0) + n end }
registry.LevelService = { AddXP = function(_, p, n) fame[p] = (fame[p] or 0) + n end }
registry.InfluencerService = { GetIncomePerSecond = function() return 1000 end }
registry.CrateService = { SpawnMapCrate = function(_, id, pos) if spawnWorks then table.insert(spawned, { id, pos }); return {} end return nil end }

local function newPlayer(name: string, level: number, x: number): any
	local p = inst("Player", { DisplayName = name, level = level })
	local hum, root = inst("Humanoid", { Health = 100, Sit = false }), inst("Part", { Position = V3.new(x, -9, 50) })
	p.hum, p.root = hum, root
	p.Character = { FindFirstChildOfClass = function() return hum end, FindFirstChild = function() return root end }
	table.insert(players.list, p)
	return p
end

local Svc = luau.load(fs.readFile("src/server/Services/SandstormService.luau"), { debugName = "SandstormService", environment = env, injectGlobals = true })()
Svc:Init()
pcall(Svc.Start, Svc)
local state = made.Configuration
local function get(k) return state:GetAttribute(k) end
local function run(seconds: number)
	for _ = 1, math.ceil(seconds / 0.25) do
		clock += 0.25
		Svc._step()
	end
end
local function alive(): { any }
	local out = {}
	for _, p in prompts do
		if not p.Parent.Dead then table.insert(out, p) end
	end
	return out
end
local function dig(p: any, prompt: any)
	p.root.Position = prompt.Parent.Position
	prompt.Triggered:Fire(p)
end

run(Plan.FirstAfter + 5)
local ann = newPlayer("Ann", 1, 0)
run(5)
check(get("Phase") == "Idle" and #toasts == 0, "no storm while nobody can enter the island")
local bob = newPlayer("Bob", 12, 1560)
run(1)
check(get("Phase") == "Warning" and #toasts == 1 and toasts[1][1] == bob, "only players who can enter are warned")
run(Plan.Warn)
check(get("Phase") == "Storm" and get("Total") == Plan.MoundCount(1) + 1, "treasure laid out for one player")
check(#alive() == 0, "nothing visible before the storm passes")
run(Plan.Cross / 2)
local half = #alive()
run(Plan.Cross / 2 + 0.5)
check(get("Phase") == "Hunt" and #alive() == get("Total") and half < get("Total"), "mounds appear one after another")

local list = alive()
local royal, plain = nil, {}
for i, p in list do
	local pos = p.Parent.Position
	check(math.abs(pos.Z) >= 22 and pos.X <= 1960, "not on a road, not inside props")
	check((pos - crateSpawn).Magnitude > 25, "away from crate spawns")
	for j = i + 1, #list do
		check((pos - list[j].Parent.Position).Magnitude > Plan.Spacing / 2 - 1, "spread out")
	end
	if p.ObjectText == "Pharaoh's Chest" then royal = p else table.insert(plain, p) end
end
check(royal ~= nil and royal.HoldDuration == Plan.RoyalHold, "one Pharaoh's Chest")

local left = get("Left")
bob.root.Position = V3.new(1560, -9, 5000)
plain[1].Triggered:Fire(bob)
check(get("Left") == left, "too far")
bob.hum.Sit = true
dig(bob, plain[1])
check(get("Left") == left, "not from a car")
bob.hum.Sit = false
registry.CombatService.PlayerKnocked:Fire(bob)
dig(bob, plain[1])
check(get("Left") == left, "a knock breaks the dig")
run(Plan.RoyalHold + 1)
dig(ann, plain[1])
check(get("Left") == left, "level gate")
dig(bob, plain[1])
dig(bob, plain[1])
check(get("Left") == left - 1 and fame[bob] == Plan.Rewards.Mound.Fame, "pays once")
check((cash[bob] or 0) > 0 or #spawned == 1, "got something")
toasts = {}
local before, had = #spawned, cash[bob] or 0
dig(bob, royal)
check(#spawned == before + 1 and Plan.Rewards.Royal.Crates[spawned[#spawned][1]] and cash[bob] - had == 60000, "chest = crate + cash")
check(math.abs(spawned[#spawned][2].Y + 12) < 0.01, "crate on the ground")
spawnWorks = false
for i = 2, #plain do
	had = cash[bob]
	dig(bob, plain[i])
	check(cash[bob] > had, "cash instead of a crate that could not spawn")
end
check(get("Phase") == "Idle" and get("NextAt") >= clock + Plan.PauseMin, "ends early when all is found")

local waited = 0
while get("Phase") == "Idle" and waited < Plan.PauseMax + 1 do
	run(1)
	waited += 1
end
check(get("Phase") ~= "Idle", "next storm comes")
run(Plan.Warn + Plan.Cross + 5)
check(get("Phase") == "Hunt" and #alive() > 0, "second hunt")
run(Plan.Hunt)
check(get("Phase") == "Idle" and #alive() == 0 and get("Left") == 0, "sand covers the rest")

check(Svc:ForceStart() and get("Phase") == "Warning", "dev start")
run(20)
check(Svc.ForceStart() and get("Phase") == "Warning" and #alive() == 0, "restart in the middle of a storm")
check(Svc.ForceStart(0), "dev start at once")
run(1)
check(get("Phase") == "Storm", "no warning")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("sandstorm_test OK")
