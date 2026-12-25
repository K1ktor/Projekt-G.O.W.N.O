-- Swelling Crate: rules + whole server flow on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/swell_crate_test`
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
	function s:Connect(fn)
		table.insert(self.fns, fn)
	end
	function s:Fire(...)
		for _, fn in self.fns do
			fn(...)
		end
	end
	return s
end
local function inst(class: string, props: any?): any
	local o = props or {}
	o.ClassName, o.attrs, o.Triggered = class, {}, signal()
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
	function o:Destroy() self.Parent = nil end
	function o:FindFirstChild() return nil end
	return o
end

local players: any = { list = {}, PlayerRemoving = signal() }
function players:GetPlayers() return table.clone(self.list) end
local floorY: number? = 0 -- nil = void under everything
local workspaceMock: any = {}
function workspaceMock:GetServerTimeNow() return clock end
function workspaceMock:FindFirstChild() return nil end
function workspaceMock:Raycast(from) return if floorY then { Position = V3.new(from.X, floorY, from.Z) } else nil end
local toasts = {}
local remotes = { Event = function(name)
	return {
		FireClient = function(_, _, text) table.insert(toasts, text) end,
		FireAllClients = function(_, text) table.insert(toasts, name .. ":" .. text) end,
	}
end }
local replicated = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, k2) return k2 end }) end })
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
env = {
	Color3 = roblox.Color3, Vector3 = V3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	script = { Parent = setmetatable({ Parent = names }, { __index = function(_, k) return k end }) },
	require = load, workspace = workspaceMock,
	game = { GetService = function(_, n) return if n == "Players" then players else replicated end },
	Instance = { new = function(c) return inst(c) end },
	RaycastParams = { new = function() return {} end },
	typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end,
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local SwellPlan = load("SwellPlan")
local S = Config.SwellCrate

----------------------------------------------------------------------
-- Rules: every stage must be worth more than the one before
----------------------------------------------------------------------
local function averageIncome(crateId: string): number
	local sum, weight = 0, 0
	for rarity, w in Config.Crates[crateId].Odds do
		local pool = Config.CratePool(crateId, rarity)
		local avg = 0
		for _, inf in pool do
			avg += inf.Income / #pool
		end
		sum += w * avg
		weight += w
	end
	return sum / weight
end
for zoneId, ladder in S.Ladders do
	for i, id in ladder do
		check(Config.Crates[id] and not Config.Crates[id].RobuxProduct, zoneId .. " bad crate " .. id)
		if i > 1 then
			check(averageIncome(id) > averageIncome(ladder[i - 1]), ("%s: %s is not better than %s"):format(zoneId, id, ladder[i - 1]))
		end
	end
	check(SwellPlan.StageSeconds(#ladder, #ladder) == nil, "last stage must not grow")
end
check(SwellPlan.Size(0) == S.SizeMin and SwellPlan.Size(1) == S.SizeMax, "size range")
check(SwellPlan.CarrySpeed(1) < SwellPlan.CarrySpeed(0), "bigger must be slower")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local ZONES = {
	{ Id = "hub", Name = "Hub", MinLevel = 0, X = 0 }, { Id = "desert", Name = "Desert", MinLevel = 10, X = 1500 },
	{ Id = "viral", Name = "Viral", MinLevel = 1, X = 5000 },
}
local function zoneAt(p) for _, z in ZONES do if math.abs(p.X - z.X) < 600 then return z end end return nil end
local opened = {}
local baseOf: any = {} -- player -> x of their plot
local knocked: any = {}
registry.MapService = {
	GetCrateSpawnPoints = function() return { V3.new(300, 0, 0), V3.new(1500, 0, 0), V3.new(5000, 0, 0), V3.new(900, 0, 0) } end,
	GetZones = function() return ZONES end,
	GetZoneAt = function(_, p) return zoneAt(p) end,
	CanEnter = function(_, p, id) for _, z in ZONES do if z.Id == id then return p.level >= z.MinLevel end end return true end,
}
local function plotAt(p) for owner, x in baseOf do if math.abs(p.X - x) < 30 then return owner end end return nil end
registry.PlotService = {
	GetSpawnCFrame = function(_, p) return { Position = V3.new(baseOf[p], 0, 0) } end,
	GetSpeedBonus = function() return 6, 0 end,
	IsInPlot = function(_, p, pos) return plotAt(pos) == p end,
	GetPlotAt = function(_, pos) return plotAt(pos) end,
}
registry.DataService = { Get = function() return {} end }
registry.CrateService = { OpenCrate = function(_, p, id, free) table.insert(opened, { p, id, free }); return {} end }
registry.CombatService = { PlayerKnocked = signal(), IsKnocked = function(_, p) return knocked[p] == true end }

local function newPlayer(name: string, level: number, base: number): any
	local p = inst("Player", { DisplayName = name, UserId = #players.list + 1, level = level, Parent = players })
	local hum = inst("Humanoid", { Health = 100, WalkSpeed = 26, Sit = false })
	local root = inst("Part", { Position = V3.new(base, 3, 0) })
	p.Character = {
		FindFirstChildOfClass = function() return hum end,
		FindFirstChild = function(_, n) return if n == "HumanoidRootPart" then root else nil end,
	}
	p.hum, p.root = hum, root
	baseOf[p] = base
	table.insert(players.list, p)
	return p
end

local made: any = {} -- last Part / ProximityPrompt / Configuration created by the service
env.Instance.new = function(c) made[c] = inst(c); return made[c] end
local stop = {}
env.task = { wait = function() error(stop) end }
local Svc = luau.load(fs.readFile("src/server/Services/SwellCrateService.luau"), { debugName = "SwellCrateService", environment = env, injectGlobals = true })()
Svc:Init()
pcall(Svc.Start, Svc)
local state = made.Configuration
local function get(k) return state:GetAttribute(k) end
local function run(seconds: number)
	for _ = 1, math.ceil(seconds / 0.2) do
		clock += 0.2
		Svc._step()
	end
end
local function grab(p) made.ProximityPrompt.Triggered:Fire(p) end
local function goTo(p, x: number) -- walks there
	while math.abs(p.root.Position.X - x) > 0.1 do
		local d = math.clamp(x - p.root.Position.X, -10, 10)
		p.root.Position = V3.new(p.root.Position.X + d, 3, 0)
		clock += 0.2
		Svc._step()
	end
end
local function put(p, x) p.root.Position = V3.new(x, 3, 0) end

run(S.FirstAfter + 5)
check(not get("Active"), "no spawn on an empty server")
local ann = newPlayer("Ann", 1, 0)
local bob = newPlayer("Bob", 1, -200)
run(1)
check(get("Active") and get("ZoneName") == "Hub", "level 1 players only get the open island")
check(get("CrateId") == "basic" and get("Stage") == 1, "starts small")
run(S.StageSeconds[1] + 1)
check(get("CrateId") == "silver", "grows to the next crate")

grab(ann)
check(get("Phase") == "Growing", "too far to take")
put(ann, 300)
run(S.StageSeconds[2] / 2 - 1)
registry.CombatService.PlayerKnocked:Fire(ann)
grab(ann)
check(get("Phase") == "Growing", "knock breaks the grab")
run(5)
local mounted = true -- a rider's client sets its own speed, so they come off before the crate slows them down
registry.MountService = { Dismount = function(_, p)
	mounted = p ~= ann
	check(p.hum.WalkSpeed == 26, "off the mount before the new speed")
end }
grab(ann)
check(not mounted, "no riding with the crate")
registry.MountService = nil
check(get("Phase") == "Carried" and get("CarrierUserId") == ann.UserId, "Ann carries it")
check(ann.hum.WalkSpeed < 17 and ann:GetAttribute("CarryingSwellCrate") ~= nil, "carrier is slow")
local frac = get("Frac")
check(frac > 0.4 and frac < 0.7, "growth progress is kept")
goTo(ann, 150)
run(200)
check(get("CrateId") == "silver", "doesn't grow while carried")
grab(bob)
check(get("CarrierUserId") == ann.UserId, "can't be grabbed off the head")

registry.CombatService.PlayerKnocked:Fire(ann, bob)
check(get("Phase") == "Dropped" and math.abs(get("Position").X - 150) < 1, "knock drops it where she stood")
check(ann.hum.WalkSpeed == 26 and ann:GetAttribute("CarryingSwellCrate") == nil, "speed is back")
put(bob, 150)
grab(bob)
check(get("Phase") == "Dropped", "short lock after a drop")
run(S.DropLock + 0.4)
check(made.ProximityPrompt.Enabled, "prompt back on after the lock")
grab(bob)
check(get("CarrierUserId") == bob.UserId, "Bob takes it")
put(bob, -200)
run(0.2)
check(get("Phase") == "Dropped" and #opened == 0, "teleport home doesn't deliver")
run(S.DroppedReturn + 1)
check(get("Phase") == "Growing" and get("Position").X == 300 and get("CrateId") == "silver", "ignored crate goes home")
run(S.StageSeconds[2] * (1 - frac) + 1)
check(get("CrateId") == "gold", "and continues from where it stopped")

run(1000)
check(get("Stage") == get("Count") and get("NextCrateId") == nil and get("CrateId") == "bedrock", "stops at MAX")
put(bob, 300)
grab(bob)
goTo(bob, 100)
floorY = nil
put(bob, 95)
run(1)
check(math.abs(get("Position").X - 100) < 11 and get("Phase") == "Carried", "over the void it remembers the last ground")
floorY = 0
goTo(bob, 0) -- through Ann's base
registry.CombatService.PlayerKnocked:Fire(bob)
check(get("Phase") == "Growing" and get("Position").X == 300, "dropped in a base: back to the island")
check(get("CrateId") == "bedrock" and get("NextCrateId") == nil, "still MAX")
put(bob, 300)
run(5)
grab(bob)
goTo(bob, -200)
check(#opened == 1 and opened[1][1] == bob and opened[1][2] == "bedrock" and opened[1][3] == true, "opens at Bob's base for free")
check(not get("Active") and bob:GetAttribute("CarryingSwellCrate") == nil and bob.hum.WalkSpeed == 26, "all cleaned up")
run(S.RespawnMin - 5)
check(not get("Active"), "break before the next one")
run(S.RespawnMax - S.RespawnMin + 10)
check(get("Active"), "next one appears")

-- leaving with it, and levels
put(bob, 300)
grab(bob)
goTo(bob, 200)
table.remove(players.list, 2)
bob.Parent = nil
players.PlayerRemoving:Fire(bob)
run(1)
check(get("Phase") == "Dropped" and get("CarrierUserId") == 0, "leaving drops it")
newPlayer("Pro", 50, -300)
local seen: any = {}
for _ = 1, 300 do
	check(Svc.ForceSpawn(), "force spawn")
	seen[get("ZoneName")] = (seen[get("ZoneName")] or 0) + 1
end
check(seen.Desert and seen.Hub > seen.Desert and not seen.Viral, "islands weighted by who can enter")
check(ann:GetAttribute("SwellCrateLocked") == nil or get("ZoneName") == "Desert", "locked flag")
Svc.ForceSpawn(V3.new(1500, 0, 0), 10)
run(10)
check(get("ZoneName") == "Desert" and get("CrateId") == "neon", "dev spawn: chosen place, 10x speed")
check(ann:GetAttribute("SwellCrateLocked") == true, "low level player sees it as locked")
put(ann, 1500)
grab(ann)
check(get("Phase") == "Growing", "level gate checked on grab")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("swell_crate_test OK")
