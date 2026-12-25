-- Silly police chases: lines and numbers, then the real PoliceService on a fake Roblox (wanted meter, who is left alone,
-- escape, ticket, limits). Run from the repo root: `lune run tests/police_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local later: { { At: number, Fn: () -> () } } = {}
w.env.task.delay = function(s, fn)
	table.insert(later, { At = w.clock + s, Fn = fn })
end
local datas: { [any]: any } = {}
local income = 100
local function P(a, b) -- g.call passes the service first
	return b or a
end
w.registry.DataService.Get = function(a, b) return datas[P(a, b)] end
w.registry.DataService.AddCash = function(_, p, n) datas[p].Cash += n end
w.registry.DataService.SpendCash = function(_, p, n)
	if datas[p].Cash < n then return false end
	datas[p].Cash -= n
	return true
end
w.registry.InfluencerService.GetIncomePerSecond = function() return income end
w.registry.VehicleService = { GetVehicle = function(_, p) return p.car end }
w.registry.RewardService = { GetTutorialStep = function(_, p) return p.step end }
w.registry.PrankService = { InScene = function(_, p) return p.scene == true end }
w.registry.PlotService = { GetPlotAt = function(_, at) return if at.X > 600 then {} else nil end }
local news = 0
w.registry.NewsService = { Report = function() news += 1 end }

local Plan, Config = w.load("PolicePlan"), w.load("Config")
local Police = w.load("PoliceService")
Police:Init()

----------------------------------------------------------------------
-- Plan
----------------------------------------------------------------------
for kind, list in Plan.Radio do
	check(#list >= 2, kind .. " has a choice of lines")
	for _, l in list do
		check((l[1] == "O" or l[1] == "D") and #l[2] <= Plan.MAX_LENGTH and not string.find(l[2], "[\128-\255]"), "line: " .. l[2])
	end
end
for _, list in { Plan.Reasons, Plan.Excuses } do
	for _, l in list do
		check(#l <= Plan.MAX_LENGTH + 2, "card line: " .. l)
	end
end
local snooze
for _, npc in w.load("HubNpcs").List do
	snooze = if npc.Id == "snooze" then npc else snooze
end
check(snooze and snooze.X == Plan.Snooze.X and snooze.Z == Plan.Snooze.Y, "the officer still sits where the plan thinks")
for level, def in Plan.Levels do
	check(#Plan.Parts(level) <= 90, ("level %d: %d parts"):format(level, #Plan.Parts(level)))
	check(Plan.CopSpeed(level, 100, 0) < 100 and Plan.CopSpeed(level, 100, 1e4) > 100, level .. ": slower when close, faster when far")
	-- economy rule: never more than 75% of the income of the time played, the break included even less
	check(Plan.PrizeFor(level, def.Seconds, 1e6) <= 0.75 * def.Seconds * 1e6, level .. ": prize")
	check(Plan.PrizeFor(level, 5, 1e6) < Plan.PrizeFor(level, def.Seconds, 1e6) / 4, level .. ": a short chase pays less")
end
check(Plan.FineFor(0, 1e6) == 0 and Plan.FineFor(1e12, 1e9) == Plan.Fine.Max and Plan.FineFor(1000, 0) == 10, "the fine is tiny")

----------------------------------------------------------------------
-- Drivers
----------------------------------------------------------------------
local ids = 0
local function driver(name: string, vehicle: string, at: any): any
	local p = w.player(name, V3.new(0, 0, 0))
	ids += 1
	p.UserId = ids
	datas[p] = { Cash = 10_000, Stats = {}, Vehicles = {} }
	local car = w.inst("Model", "Car", w.workspace)
	car:SetAttribute("VehicleId", vehicle)
	car:SetAttribute("WheelR", 1.4)
	local chassis = w.inst("Part", "Chassis", car)
	chassis.AssemblyLinearVelocity = V3.zero
	chassis.CFrame = CF.new(at)
	car.PrimaryPart = chassis
	p.car, p.chassis = car, chassis
	p.seat = w.inst("Seat", "DriverSeat", car)
	p.Character:FindFirstChildOfClass("Humanoid").SeatPart = p.seat
	p.max, p.angle = Config.Vehicles[vehicle].MaxSpeed, 0
	return p
end
-- drives around a block of 200 x 120 studs at `k` of the top speed, corner at `at`
local CORNERS = { V3.new(-390, 1.4, 130), V3.new(-390, 1.4, 250), V3.new(-190, 1.4, 250), V3.new(-190, 1.4, 130) }
local function drive(p: any, k: number, dt: number)
	p.leg = p.leg or 1
	local left = p.max * k * dt
	local pos = p.chassis.Position
	while left > 0 do
		local goal = CORNERS[p.leg % 4 + 1]
		local d = goal - pos
		if d.Magnitude <= left then
			pos, left, p.leg = goal, left - d.Magnitude, p.leg + 1
		else
			pos, left = pos + d.Unit * left, 0
		end
	end
	p.chassis.CFrame = CF.new(pos)
	p.chassis.AssemblyLinearVelocity = V3.new(p.max * k, 0, 0)
end
local function run(seconds: number, each: (() -> ())?)
	for _ = 1, math.round(seconds / 0.1) do
		w.clock += 0.1
		if each then
			each()
		end
		Police._step()
		for i = #later, 1, -1 do
			if later[i].At <= w.clock then
				table.remove(later, i).Fn()
			end
		end
	end
end
local function heat(p: any): number
	return p:GetAttribute("PoliceHeat") or 0
end
local function state(p: any): any
	local s = w.replicated:FindFirstChild("PoliceState")
	return s and s:FindFirstChild(tostring(p.UserId))
end
local function resultOf(p: any): any
	for i = #w.fired, 1, -1 do
		if w.fired[i][1] == "PoliceResult" and w.fired[i][2] == p then
			return table.remove(w.fired, i)[3]
		end
	end
	return nil
end
local function anger(p: any)
	for _ = 1, 12 do
		Police.Note(p, "Prop")
	end
end
local function rest()
	run(Plan.Rest + 5)
end

----------------------------------------------------------------------
-- Wanted meter
----------------------------------------------------------------------
local a = driver("Ann", "hatchback", V3.new(29, 1.4, 20))
Police.Note(a, "Horn")
check(heat(a) == Plan.Heat.Horn and a:GetAttribute("PoliceDeed") == "Horn", "a honk next to the officer")
run(8)
check(a:GetAttribute("PoliceHeat") == nil, "the meter empties by itself")
a.chassis.CFrame = CF.new(300, 1.4, 20)
Police.Note(a, "Horn")
check(heat(a) == 0, "he can't hear a horn far away")
Police.Note(a, "Speed")
Police.Note(a, "Nonsense")
check(heat(a) == 0, "nobody can report other deeds")

-- one pass over the crossing at full speed, the whole day long, is normal driving
local worst = 0
for _, v in Config.VehicleList do
	a.chassis.CFrame = CF.new(-120, 1.4, 0)
	a.chassis.AssemblyLinearVelocity = V3.new(v.MaxSpeed, 0, 0)
	run(240 / v.MaxSpeed, function()
		a.chassis.CFrame += V3.new(v.MaxSpeed * 0.1, 0, 0)
	end)
	worst = math.max(worst, heat(a))
	a.chassis.AssemblyLinearVelocity = V3.zero
	run(12)
end
check(worst > Plan.ShowFrom and worst < 70, "one fast pass is a warning, not a chase: " .. worst)
check(state(a) == nil, "no chase for that")

-- left alone
local function innocent(what: string, on: () -> (), off: () -> ())
	on()
	anger(a)
	check(heat(a) == 0, what .. ": no wanted meter")
	off()
	anger(a)
	check(heat(a) > 90, what .. ": and back to normal")
	on()
	run(0.2)
	check(heat(a) == 0 and not state(a), what .. ": the meter is gone, no chase")
	off()
	run(0.2)
end
local function attribute(who: any, name: string, value: any)
	innocent(name, function() who:SetAttribute(name, value) end, function() who:SetAttribute(name, nil) end)
end
a.chassis.CFrame = CF.new(-390, 1.4, 130)
attribute(a, "CarryingInfluencer", "x")
attribute(a, "CarryingSwellCrate", true)
attribute(a, "InRace", "block")
attribute(a, "RaceLobby", "block")
attribute(a, "InBossFight", true)
attribute(a, "HasCrown", true)
attribute(a.Character, "InViralRun", true)
attribute(a.Character, "Knocked", true)
attribute(a.car, "CargoCount", 1)
attribute(a.car, "CrateTrunkCount", 1)
attribute(w.workspace, "BossActive", true)
innocent("tutorial", function() a.step = "crate" end, function() a.step = nil end)
innocent("scene", function() a.scene = true end, function() a.scene = nil end)
innocent("crates in hand", function() a.carrying = true end, function() a.carrying = nil end)
innocent("base", function() a.chassis.CFrame = CF.new(700, 1.4, 130) end, function() a.chassis.CFrame = CF.new(-390, 1.4, 130) end)
local hum = a.Character:FindFirstChildOfClass("Humanoid")
innocent("on foot", function() hum.SeatPart = nil end, function() hum.SeatPart = a.seat end)

----------------------------------------------------------------------
-- Escape: every car can do it, three stars in a row, then it stays at three
----------------------------------------------------------------------
for _, v in Config.VehicleList do
	local p = driver("Fast" .. v.Id, v.Id, CORNERS[1])
	for round = 1, 4 do
		local level = math.min(3, round)
		anger(p)
		run(0.1, function() drive(p, 1, 0.1) end)
		local s = state(p)
		check(s and s:GetAttribute("Level") == level, v.Id .. ": chase number " .. round)
		check(Police.IsChased(p) and p:GetAttribute("PoliceHeat") == nil, v.Id .. ": no meter during the chase")
		local before = datas[p].Cash
		run(Plan.Levels[level].Seconds + 1, function() drive(p, 1, 0.1) end)
		local r = resultOf(p)
		check(r and r.Kind == "Escaped" and r.Level == level, ("%s got away at level %d (%s)"):format(v.Id, level, tostring(r and r.Kind)))
		check(r and r.Cash > 0 and datas[p].Cash == before + r.Cash, v.Id .. ": paid")
		run(4)
		check(not state(p), v.Id .. ": the patrol car went home")
		anger(p)
		check(heat(p) == 0, v.Id .. ": a break after every chase")
		rest()
	end
	check(datas[p].Stats.PoliceEscapes == 4, v.Id .. ": counted")
	w.kick(p)
end
check(news == 2 * #Config.VehicleList, "three stars are in the news")

----------------------------------------------------------------------
-- Caught
----------------------------------------------------------------------
local b = driver("Bob", "hatchback", CORNERS[1])
local function chase(k: number, seconds: number): (any, number)
	anger(b)
	run(3, function() drive(b, 0.9, 0.1) end)
	local t = 0
	while state(b) and state(b):GetAttribute("Phase") == "Chase" and t < seconds do
		run(0.1, function() if k > 0 then drive(b, k, 0.1) end end)
		t += 0.1
	end
	return resultOf(b), t
end
datas[b].Cash = 1000
local r, t = chase(0, 30)
check(r and r.Kind == "Caught" and t < 10, "who stops gets a ticket after " .. t)
check(r.Cash == 10 and datas[b].Cash == 990 and datas[b].Stats.PoliceTickets == 1, "the fine is 1% of the cash")
rest()
r = chase(0.55, 40)
check(r and r.Kind == "Caught" and r.Level == 1, "slow driving is not enough")
rest()
-- with corners and mistakes a good driver keeps about 88% of the top speed
local tries, wins = { 0, 0, 0 }, { 0, 0, 0 }
for _ = 1, 60 do
	r = chase(0.88, 60)
	tries[r.Level] += 1
	wins[r.Level] += if r.Kind == "Escaped" then 1 else 0
	rest()
end
local won = ("%d/%d, %d/%d, %d/%d"):format(wins[1], tries[1], wins[2], tries[2], wins[3], tries[3])
check(wins[1] == tries[1] and wins[3] / math.max(1, tries[3]) > 0.1, "a human can win: " .. won)

----------------------------------------------------------------------
-- The chase ends for free
----------------------------------------------------------------------
local function stops(what: string, on: () -> (), off: () -> (), seconds: number?)
	b.leg, b.chassis.CFrame = 1, CF.new(CORNERS[1])
	anger(b)
	run(2, function() drive(b, 1, 0.1) end)
	check(Police.IsChased(b), what .. ": chased first")
	local cash = datas[b].Cash
	on()
	run(seconds or 0.2)
	local res = resultOf(b)
	check(res and res.Kind == "Off" and datas[b].Cash == cash, what .. ": over, no prize, no fine")
	off()
	rest()
end
stops("loot", function() b:SetAttribute("CarryingInfluencer", "x") end, function() b:SetAttribute("CarryingInfluencer", nil) end)
stops("race", function() b:SetAttribute("RaceLobby", "block") end, function() b:SetAttribute("RaceLobby", nil) end)
stops("boss", function() w.workspace:SetAttribute("BossActive", true) end, function() w.workspace:SetAttribute("BossActive", nil) end)
stops("home", function() b.chassis.CFrame = CF.new(700, 1.4, 0) end, function() end)
stops("teleport", function() b.chassis.CFrame = CF.new(300, 1.4, -200) end, function() end)
local bh = b.Character:FindFirstChildOfClass("Humanoid")
stops("on foot", function() bh.SeatPart = nil end, function() bh.SeatPart = b.seat end, 2)
stops("no car", function() b.car = nil end, function() b.car = b.chassis.Parent end, 2)

-- parked next to the officer: he starts from his chair
b.chassis.CFrame = CF.new(60, 1.4, 20)
b.chassis.AssemblyLinearVelocity = V3.zero
for _ = 1, 8 do
	Police.Note(b, "Horn")
end
run(0.1)
local at = state(b) and state(b):GetAttribute("At")
check(at and (at - V3.new(29, 0, 54)).Magnitude < 12, "he jumps out of his chair")
run(10)
check(resultOf(b).Kind == "Caught", "and reaches a parked car")
rest()

----------------------------------------------------------------------
-- Limits, leaving, dev console
----------------------------------------------------------------------
local crowd = {}
for i = 1, Plan.MaxChases + 1 do
	crowd[i] = driver("C" .. i, "hatchback", CORNERS[1])
	anger(crowd[i])
end
run(0.1)
local n, free = 0, nil
for _, p in crowd do
	if Police.IsChased(p) then n += 1 else free = p end
end
check(n == Plan.MaxChases and heat(free) == 99, "at most " .. Plan.MaxChases .. " chases, now " .. n)
for _, p in crowd do
	if p ~= free then
		w.kick(p)
	end
end
check(#w.replicated:FindFirstChild("PoliceState"):GetChildren() == 0, "nothing stays after players who left")
anger(free)
run(0.1)
check(Police.IsChased(free), "a free patrol car")
w.kick(free)
check(Police.ForceStart(b) == true and Police.IsChased(b), "dev console: at once")
check(Police.ForceStart(b) == true and #w.replicated:FindFirstChild("PoliceState"):GetChildren() == 1, "and again: one car only")
w.kick(b)
check(w.warnings == 0, w.warnings .. " warnings")

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print("police_test: OK (won at 88% speed: " .. won .. ")")
