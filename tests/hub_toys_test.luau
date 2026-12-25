-- Hub toys: how far they can throw people, where the ball may go, and that they stand clear of plots and roads.
-- Run from the repo root with Lune: `lune run tests/hub_toys_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local V3 = require("@lune/roblox").Vector3

local env = setmetatable({ Vector3 = V3 }, { __index = getfenv and getfenv() or _G })
local Plan = luau.load(luau.compile(fs.readFile("src/shared/HubToysPlan.luau")), { environment = env, debugName = "HubToysPlan" })()

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

-- the map (MapService): plot land with all expansions ends at |z| = 221, loop road z = -255 +- 18, island edge z = -340
local PLOT_EDGE, GRAVITY, TOP_SPEED = -221, 196.2, 36 -- 20 walking + 16 Sprint Track
local BRIDGE_Z = 340

local function flight(up: number): number
	return 2 * up / GRAVITY
end
local function reach(z: number, up: number, msg: string)
	local dist = flight(up) * TOP_SPEED
	check(dist < PLOT_EDGE - z, `{msg}: flies {math.floor(dist)} studs, a base is {PLOT_EDGE - z} away`)
	check(z + dist < BRIDGE_Z, msg .. ": reaches a gate")
	check(flight(up) < Plan.GuardTime, msg .. ": in the air longer than the guard watches")
end
for i, t in Plan.Trampolines do
	local best = Plan.Bounce(t.Power, 99, 200, true, false)
	reach(t.Z + t.Radius, best, "trampoline " .. i)
	check(best > 70, "trampoline is boring")
	check(Plan.Bounce(t.Power, 99, 200, true, true) <= 50, "loot gets a high bounce")
	check(t.Z + t.Radius + 2 < Plan.Ball.RoadZ - 3, "trampoline on the road")
	-- doing nothing: it dies down
	local v, n = best, 0
	while v > 0 and n < 50 do
		v = Plan.Bounce(t.Power, n, v, false, false)
		n += 1
	end
	check(v == 0 and n < 12, "an idle player bounces forever")
end
reach(Plan.Throne.Z, Plan.Throne.Throw.Y, "throne")
reach(Plan.Chair.Z, Plan.Chair.Up, "chair")
check(Plan.Chair.Z + Plan.Chair.Out * flight(Plan.Chair.Up) < PLOT_EDGE, "chair throws into a base")
reach(Plan.Couch.Z, Plan.Couch.Throw.Y, "couch")

-- ball
local B = Plan.Ball
local r = B.Diameter / 2
check(B.MaxZ + r < PLOT_EDGE, "the ball touches a base")
check(B.MaxX + r < 390 - 18 and B.MinX - r > -390 + 18, "the ball gets onto the cross streets")
local function trip(): any
	return { At = B.Home + V3.new(0, r, 0), Since = 0 }
end
check(not Plan.BallLost(trip(), B.Home + V3.new(0, r, 0), 1e6), "the ball at home goes home")
check(Plan.BallLost(trip(), V3.new(100, r, B.MaxZ + 1), 1), "ball next to a base stays")
check(Plan.BallLost(trip(), V3.new(100, -5, -300), 1), "fallen ball stays")
for _, case in { { V3.new(200, r, -260), B.IdleRoad }, { V3.new(200, r, -300), B.IdleGrass } } do
	local t = trip()
	check(not Plan.BallLost(t, case[1], 100), "a rolling ball is taken away")
	check(not Plan.BallLost(t, case[1] + V3.new(1, 0, 0), 100 + case[2] - 1), "taken away too early")
	check(Plan.BallLost(t, case[1] + V3.new(1, 0, 0), 100 + case[2] + 1), "a stuck ball stays")
end

----------------------------------------------------------------------
-- HubToyService on mocked Roblox APIs, with a clock of its own
----------------------------------------------------------------------
local roblox = require("@lune/roblox")
local clock = 0
local sleeping: { { At: number, Co: thread } } = {}
local function resume(co: thread, ...: any)
	local ok, err = coroutine.resume(co, ...)
	check(ok, "service error: " .. tostring(err))
end
local fakeTask = {
	wait = function(t)
		table.insert(sleeping, { At = clock + t, Co = coroutine.running() })
		coroutine.yield()
		return t
	end,
	delay = function(t, fn)
		table.insert(sleeping, { At = clock + t, Co = coroutine.create(fn) })
	end,
}
local function run(seconds: number)
	local stop = clock + seconds
	while true do
		table.sort(sleeping, function(a, b) return a.At < b.At end)
		if not sleeping[1] or sleeping[1].At > stop then
			break
		end
		local s = table.remove(sleeping, 1) :: any
		clock = s.At
		resume(s.Co)
	end
	clock = stop
end

local function signal(): any
	local fns = {}
	return { Connect = function(_, fn) table.insert(fns, fn) end, Fire = function() for _, fn in fns do resume(coroutine.create(fn)) end end }
end
local methods: any = {}
function methods:FindFirstChild(n) for _, k in self.kids do if k.Name == n then return k end end return nil end
function methods:WaitForChild(n) return self:FindFirstChild(n) end
function methods:GetChildren() return table.clone(self.kids) end
function methods:IsA() return true end
function methods:SetAttribute(k, v) self.attrs[k] = v end
function methods:GetAttribute(k) return self.attrs[k] end
function methods:GetPropertyChangedSignal() return self.changed end
function methods:PivotTo(cf) self.PrimaryPart.Position = cf.Position end
function methods:GetPivot() return { Position = self.Position } end
function methods:Emit() self.emitted = true end
local function inst(name: string, props: any?): any
	local raw: any = { Name = name, kids = {}, attrs = {}, changed = signal() }
	local o = setmetatable({}, {
		__index = function(_, k) local v = raw[k]; return if v == nil then methods[k] else v end,
		__newindex = function(self, k, v)
			raw[k] = v
			if k == "Parent" and v then table.insert(v.kids, self) end
			if k == "Occupant" then raw.changed.Fire() end
		end,
	})
	for k, v in props or {} do (o :: any)[k] = v end
	return o
end

local ws, map, decor = inst("Workspace"), inst("Map"), inst("Decor")
map.Parent, decor.Parent = ws, map
local function toy(name: string, seats: { string }, x: number, z: number): any
	local m = inst(name, { Parent = decor, Position = V3.new(x, 0, z) })
	for _, s in seats do
		inst(s, { Parent = m, Position = V3.new(x, 2, z) })
	end
	return m
end
toy("ToyTrampoline", {}, 82, -298)
local throne = toy("ToyThrone", { "Seat" }, 124, -304).kids[1]
local chair = toy("ToyChair", { "Seat" }, 138, -298).kids[1]
local motor = inst("Motor", { Parent = chair, AngularVelocity = 0 })
local couch = toy("ToyCouch", { "SeatL", "SeatR" }, 147, -312)

local people: { any } = {}
local players = { GetPlayers = function() return people end, GetPlayerFromCharacter = function() return nil end, PlayerRemoving = signal() }
local services: any = {
	Players = players,
	ReplicatedStorage = { Shared = { HubToysPlan = "plan", Sounds = "sounds" } },
	CollectionService = { AddTag = function() end },
	Debris = { AddItem = function() end },
}
local owner = {}
local registry = { PlotService = {
	GetPlotAt = function(p) return nil, if p.Z > PLOT_EDGE then owner else nil end,
	IsHome = function() return false end,
} }
local ballModel: any = nil
local sounds: { [string]: number } = {}
local modules: any = {
	registry = registry, plan = Plan,
	sounds = { PlayAt = function(k) sounds[k] = (sounds[k] or 0) + 1 end },
	toys = { Ball = function(cf)
		ballModel = inst("GiantBall")
		ballModel.PrimaryPart = inst("Ball", { Parent = ballModel, Position = cf.Position, Anchored = true })
		return ballModel
	end },
}
local serviceEnv: any = {
	game = { GetService = function(_, n) return services[n] end }, workspace = ws, task = fakeTask,
	script = { Parent = { Parent = { Registry = "registry", IslandDecor = { HubToys = "toys" } } } },
	require = function(n) return modules[n] end, warn = print,
	os = { clock = function() return clock end },
	Random = { new = function() return { NextNumber = function(_, a, b) return (a + b) / 2 end } end },
	Instance = { new = function(c) return inst(c) end },
}
for k, v in roblox do
	if serviceEnv[k] == nil then serviceEnv[k] = v end
end
local service = luau.load(luau.compile(fs.readFile("src/server/Services/HubToyService.luau")), { environment = setmetatable(serviceEnv, { __index = getfenv and getfenv() or _G }), debugName = "HubToyService" })()
service:Init()
resume(coroutine.create(function() service:Start() end))

local function sit(seat: any): any
	local hum: any = { SeatPart = seat }
	seat.Occupant = hum
	return hum
end
-- throne: nothing before the countdown ends, then one throw, and the server frees a seat whose client did not answer
local hum = sit(throne)
run(1.5)
check(not throne:GetAttribute("Launch"), "throne fires too early")
run(0.5)
check(throne:GetAttribute("Launch") == 1 and throne.Disabled, "throne does not fire")
run(1)
check(hum.Sit == false, "server does not free the seat")
throne.Occupant = nil
run(3)
check(throne.Disabled == false, "throne stays closed")
sit(throne)
run(0.7)
throne.Occupant = nil -- got up in time
run(3)
check(throne:GetAttribute("Launch") == 1, "throne throws an empty seat")
-- chair
sit(chair)
run(3)
check(motor.AngularVelocity > Plan.Chair.MinSpin, "chair does not spin")
run(3)
check(chair:GetAttribute("Launch") == 1 and motor.AngularVelocity == 0, "chair does not throw or keeps spinning")
chair.Occupant = nil
-- couch: the second one launches the first
local left, right = couch.kids[1], couch.kids[2]
sit(left)
check(sounds.ToyFart == 1 and not left:GetAttribute("Launch"), "couch alone")
sit(right)
check(left:GetAttribute("Launch") == 1 and not right:GetAttribute("Launch"), "couch for two")
-- ball
local root = ballModel.PrimaryPart
check(root.Anchored == false, "the ball is stuck in the air")
root.Position = V3.new(100, 6, -200)
run(0.2)
check(root.Anchored == true and root.Position.Z == B.Home.Z, "the ball does not come home")
run(0.6)
check(root.Anchored == false, "the ball stays frozen at home")
-- guard: thrown into a base = back, walking in later = fine
local body = inst("HumanoidRootPart", { Position = V3.new(82, 30, -298) })
local char = inst("Char", { PrimaryPart = body })
body.Parent = char
people = { { Character = char } }
run(0.3)
body.Position = V3.new(100, 25, -200)
run(0.3)
check(body.Position.Z < PLOT_EDGE, "guard lets people fly into a base")
body.Position = V3.new(82, 3, -298)
run(0.3)
body.Position = V3.new(100, 3, -200)
run(0.3)
check(body.Position.Z == -200, "guard stops people on the ground")
run(5)
body.Position = V3.new(100, 25, -200)
run(0.3)
check(body.Position.Z == -200, "guard acts long after the toy")

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("hub toys: all checks passed")
