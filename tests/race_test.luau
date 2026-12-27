-- Car races: tracks and medal times, then the whole server flow (lobby, start, checkpoints, cheats, loot, records)
-- with the real RaceService on a fake Roblox. Run from the repo root: `lune run tests/race_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3, V2, CF = roblox.Vector3, roblox.Vector2, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local ZONES = {
	{ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 },
	{ Id = "desert", Name = "Desert", MinLevel = 10, Center = V3.new(1560, -12, 0), HalfX = 520, HalfZ = 380 },
	{ Id = "frost", Name = "Frost", MinLevel = 20, Center = V3.new(-1560, 16, 0), HalfX = 520, HalfZ = 380 },
	{ Id = "cloud", Name = "Cloud", MinLevel = 50, Center = V3.new(-2780, 44, 0), HalfX = 460, HalfZ = 340 },
}
local w = Game.new(ZONES[1])
local function zone(id: string): any
	for _, z in ZONES do
		if z.Id == id then
			return z
		end
	end
	return nil
end
w.registry.MapService.GetZones = function() return ZONES end
w.registry.MapService.CanEnter = function(_, p, id) return p.level >= zone(id).MinLevel end
w.registry.MapService.GetZoneAt = function(_, at)
	for _, z in ZONES do
		if math.abs(at.X - z.Center.X) <= z.HalfX and math.abs(at.Z - z.Center.Z) <= z.HalfZ then
			return z
		end
	end
	return nil
end
local datas: { [any]: any } = {}
w.registry.DataService.Get = function(_, p) return datas[p] end
w.registry.VehicleService = { GetVehicle = function(_, p) return p.car end }
local Config, Plan = w.load("Config"), w.load("RacePlan")
local Race = w.load("RaceService")
local C = Config.Races
Race:Init()

----------------------------------------------------------------------
-- Tracks and medals
----------------------------------------------------------------------
for _, class in C.Classes do
	local n, slow, fast = 0, math.huge, 0
	for _, v in Config.VehicleList do
		if Plan.ClassOf(v.Id) == class then
			n += 1
			slow, fast = math.min(slow, v.MaxSpeed), math.max(fast, v.MaxSpeed)
		end
	end
	check(n >= 2, class.Id .. " has at least two cars")
	check(fast / slow <= 1.25, class.Id .. ": the cars of a class are close in speed")
end
for _, t in Plan.Tracks do
	check(#t.Gates >= 3, t.Id .. " has checkpoints")
	check(Plan.InBox(t, t.Line - t.Dir * 20) and not Plan.InBox(t, t.Line + t.Dir), t.Id .. " box is behind the line")
	for i, gate in t.Gates do
		check(w.registry.MapService.GetZoneAt(nil, V3.new(gate.P.X, 0, gate.P.Y)), t.Id .. " gate " .. i .. " is on an island")
		check(math.abs(gate.D.X * gate.D.Y) < 0.01, t.Id .. " gate " .. i .. " is on a straight road")
	end
	for _, v in Config.VehicleList do
		local medal = Plan.MedalFor(t.Id, Plan.ClassOf(v.Id).Id, Plan.Estimate(t, v.Id))
		check(medal and medal.Id == "Gold", v.Id .. " can win gold on " .. t.Id)
	end
	for n = 1, C.MaxRacers do
		for i = 1, n do
			check(math.abs((Plan.Slot(t, i, n) - t.Line):Dot(Plan.Right(t.Dir))) < t.Width / 2 - 4, t.Id .. " start slots are on the road")
		end
	end
end
check(Plan.Clock(83.456) == "1:23.45" and Plan.Clock(5) == "0:05.00", "clock")
check(Plan.Ordinal(1) == "1st" and Plan.Ordinal(12) == "12th" and Plan.Ordinal(23) == "23rd", "ordinals")

----------------------------------------------------------------------
-- Drivers
----------------------------------------------------------------------
local DT = 1 / 30
local function driver(name: string, vehicle: string, track: any, side: number): any
	local p = w.player(name, V3.zero)
	p.UserId = #name * 1000 + string.byte(name)
	datas[p] = { Vehicles = {} }
	local car = w.inst("Model", "Car", w.workspace)
	car:SetAttribute("VehicleId", vehicle)
	local chassis = w.inst("Part", "Chassis", car)
	chassis.CollisionGroup = "MapVehicles"
	chassis.AssemblyLinearVelocity = V3.zero
	car.PrimaryPart = chassis
	p.car, p.seat = car, w.inst("Seat", "DriverSeat", car)
	p.Character:FindFirstChildOfClass("Humanoid").SeatPart = p.seat
	p.speed = Config.Vehicles[vehicle].MaxSpeed
	function p.park(t: any, s: number)
		local at = t.Line - t.Dir * 30 + Plan.Right(t.Dir) * s
		p.at, p.track, p.leg = at, t, 0
		chassis.CFrame = CF.new(at.X, w.registry.MapService.GetZoneAt(nil, V3.new(at.X, 0, at.Y)).Center.Y + 2, at.Y)
	end
	-- follow the path of the track once GO is given
	function p.drive(k: number)
		if p.leg == 0 then
			p.at, p.leg = Plan.Flat(chassis.Position), 1
		end
		local left = p.speed * k * DT
		while left > 0 and p.track.Path[p.leg] do
			local goal = V2.new(p.track.Path[p.leg][1], p.track.Path[p.leg][2])
			if p.leg == #p.track.Path then
				goal += p.track.Gates[#p.track.Gates].D * 30
			end
			local d = goal - p.at
			if d.Magnitude <= left then
				p.at, left = goal, left - d.Magnitude
				p.leg += 1
			else
				p.at, left = p.at + d.Unit * left, 0
			end
		end
		local z = w.registry.MapService.GetZoneAt(nil, V3.new(p.at.X, 0, p.at.Y))
		chassis.CFrame = CF.new(p.at.X, (if z then z.Center.Y else 0) + 2, p.at.Y)
	end
	p.chassis = chassis
	p.park(track, side)
	return p
end
local function run(seconds: number, each: (() -> boolean?)?)
	for _ = 1, math.ceil(seconds / DT) do
		w.clock += DT
		if each and each() then
			return
		end
		Race._step()
	end
end
local function resultOf(p: any): any
	for i = #w.fired, 1, -1 do
		if w.fired[i][1] == "RaceResult" and w.fired[i][2] == p then
			return w.fired[i][3]
		end
	end
	return nil
end
-- waits for GO, then everybody drives; `k` = part of the top speed
local function race(drivers: { any }, k: number, seconds: number)
	run(30, function() return drivers[1]:GetAttribute("InRace") ~= nil end)
	run(C.CountSeconds + 0.05)
	run(seconds, function()
		local on = false
		for _, p in drivers do
			if p:GetAttribute("InRace") then
				on = true
				p.drive(k)
			end
		end
		return not on
	end)
end

local block, drag = Plan.ById.block, Plan.ById.drag
local ann = driver("Ann", "hatchback", block, 0)
run(1)
check(ann:GetAttribute("RaceLobby") == "block", "stopping in the box opens the lobby")
ann.chassis.CFrame = CF.new(-390, 2, 0)
run(0.2)
check(not ann:GetAttribute("RaceLobby") and not w.replicated:FindFirstChild("RaceState"):FindFirstChild("block"):GetAttribute("LobbyEndsAt"), "driving out cancels it")
ann.park(block, 0)
race({ ann }, 0.95, 120)
local r = resultOf(ann)
local expected = (block.Length + 0) / (65 * 0.95)
check(r and math.abs(r.Time - expected) < 0.6, "time is right: " .. tostring(r and r.Time) .. " vs " .. expected)
check(r and r.Class == "street" and r.Medal == "Gold" and r.Record and r.Of == 1 and not r.Win, "solo result")
local gold = math.floor(100 * 0.6 * Plan.Medals("block", "street").Gold)
check(r and r.Cash == gold and w.cash[ann] == gold and r.Fame == 15, "gold prize = income for 60% of the gold time")
check(datas[ann].Races.Best.block.street == math.floor(r.Time * 1000 + 0.5) or math.abs(datas[ann].Races.Best.block.street / 1000 - r.Time) < 0.002, "best saved")
check(datas[ann].Races.Runs == 1 and datas[ann].Races.Golds == 1, "counters")
run(C.FinishSeconds + 0.2)
check(ann.chassis.CollisionGroup == "MapVehicles" and not ann:GetAttribute("InRace"), "back to a normal car")

-- again: slower, no prize during the break, best stays
local best = datas[ann].Races.Best.block.street
ann.park(block, 0)
race({ ann }, 0.82, 120)
r = resultOf(ann)
check(r.Cash == 0 and r.Medal == "Silver" and r.Old and not r.Record and datas[ann].Races.Best.block.street == best, "slower run: no prize yet, best stays")

-- three friends: two in one class, one alone in theirs
w.clock += C.RestSeconds
local bob, cat = driver("Bobby", "van", block, 8), driver("Catty", "rocket", block, -8)
ann.park(block, 0)
run(1)
check(ann:GetAttribute("RaceLobby") and bob:GetAttribute("RaceLobby") and cat:GetAttribute("RaceLobby"), "three in the lobby")
bob.speed = 69
race({ ann, bob, cat }, 0.97, 120)
local ra, rb, rc = resultOf(ann), resultOf(bob), resultOf(cat)
check(rb.Place == 1 and rb.Of == 2 and rb.Win and ra.Place == 2 and not ra.Win, "places inside a class")
check(rc.Place == 1 and rc.Of == 1 and not rc.Win and rc.Class == "hyper", "alone in a class")
check(rb.Rank == 2 and rb.Total == 3 and rc.Rank == 1 and ra.Rank == 3, "place among everybody in the race")
check(rb.Cash == math.floor(gold * 1.5) and ra.Cash == gold, "winner gets +50%")
check(rb.Record and w.told(ann, "beat Ann"), "a beaten record is announced")

-- the break is shown again after rejoining the same server
ann:SetAttribute("RaceRest_block", nil)
Race._loaded(ann)
check((ann:GetAttribute("RaceRest_block") or 0) > w.clock, "the break is still shown after a rejoin")

-- the other one gives up: no place to show any more
ann.park(block, 0)
bob.park(block, 8)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
run(0.2)
check(ann:GetAttribute("InRace") and bob:GetAttribute("InRace") and string.find(ann:GetAttribute("RacePlace") or "", "/2"), "two racers see their places")
w.remote("RaceQuit").OnServerEvent:Fire(bob)
run(0.2)
check(ann:GetAttribute("InRace") and not ann:GetAttribute("RacePlace"), "alone again: no old place on the card")
w.remote("RaceQuit").OnServerEvent:Fire(ann)
bob.chassis.CFrame = CF.new(0, 2, 0)

-- nitro: faster, but the medals ask for more; without nitro the same time is worth more
w.clock += C.RestSeconds
local nina = driver("Nina", "hatchback", block, 0)
nina.car:SetAttribute("BoostMaxSpeed", 91)
nina.car:SetAttribute("NitroActive", true)
ann.chassis.CFrame = CF.new(0, 2, 0)
race({ nina }, 1.3, 120)
local rn = resultOf(nina)
check(rn and rn.Time < r.Time * 0.75, "nitro is really faster and isn't taken for a cheat")
local clean = block.Length / 65
check(rn and math.abs(rn.Cut - (clean - rn.Time) * C.NitroTax) < 0.8, "most of the won time comes off the medals: " .. tostring(rn and rn.Cut))
check(datas[nina].Races.Fuel.block.street == true and rn.Record and rn.Board == 1 and rn.BoardOf == 3, "a run with nitro is marked, first on the board")
check(nina:GetAttribute("RaceFinish") and nina.car:GetAttribute("CoastUntil") and nina.chassis.CollisionGroup == "RaceCars", "the finish scene: the car rolls out, nobody can touch it")
w.remote("RaceFinishDone").OnServerEvent:Fire(nina)
check(not nina:GetAttribute("RaceFinish") and not nina.car:GetAttribute("CoastUntil") and nina.chassis.CollisionGroup == "MapVehicles", "skipping the scene gives the car back")
nina.car:SetAttribute("NitroActive", nil)
nina.park(block, 0)
race({ nina }, 0.72, 120) -- the same car driven slowly
check(resultOf(nina).Cut == 0 and datas[nina].Races.Fuel.block.street, "no nitro, no cut; the best run keeps its flame")
check(Plan.MedalFor("block", "street", 40).Id == "Gold" and Plan.MedalFor("block", "street", 40, 8).Id ~= "Gold", "gold with nitro has to be earned")
run(C.FinishSeconds + 0.2)
check(not nina:GetAttribute("RaceFinish"), "the scene ends by itself")
nina.chassis.CFrame = CF.new(0, 2, 0)

-- the start: held until GO, false start, late start
w.clock += C.RestSeconds
ann.park(block, 0)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
check(ann.car:GetAttribute("HoldUntil") == ann:GetAttribute("RaceStartAt") and ann.chassis.CollisionGroup == "RaceCars", "car is held")
ann.chassis.CFrame = CF.new(-390, 2, 140)
run(0.1)
check(not ann:GetAttribute("InRace") and w.told(ann, "False start"), "false start")
ann.park(block, 0)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
run(C.CountSeconds + Plan.LateStart + 0.3)
check(math.abs(ann:GetAttribute("RaceT0") - ann:GetAttribute("RaceStartAt") - Plan.LateStart) < 0.01, "no flying start: the clock runs anyway")

local before = #w.fired
-- bought nitro all the way: faster than the car alone, still an honest race
local boosted = w.load("VehicleDrive").FuelBoost(ann.car:GetAttribute("VehicleId")).MaxSpeed / ann.speed
ann.car:SetAttribute("BoostMaxSpeed", boosted * ann.speed) -- as VehicleService does
ann.car:SetAttribute("NitroActive", true)
run(60, function()
	ann.drive(boosted)
	return ann:GetAttribute("InRace") == nil
end)
check(#w.fired > before and not w.told(ann, "faster than your car"), "nitro is not a cheat, the race gets finished")
ann.car:SetAttribute("NitroActive", nil)
ann.car:SetAttribute("BoostMaxSpeed", nil)
run(C.FinishSeconds + 0.2)
w.clock += C.RestSeconds
ann.park(block, 0)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
run(C.CountSeconds + Plan.LateStart + 0.3)

-- cheats: teleporting from gate to gate, skipping a gate
local n = #w.fired
run(5, function()
	for i = 1, #block.Gates do
		local gate = block.Gates[i]
		for _, s in { -5, 5 } do
			local at = gate.P + gate.D * s
			ann.chassis.CFrame = CF.new(at.X, 2, at.Y)
			w.clock += DT
			Race._step()
		end
	end
	return true
end)
check(not ann:GetAttribute("InRace") and #w.fired == n and w.told(ann, "faster than your car"), "teleporting is out")
ann.park(block, 0)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
run(C.CountSeconds + 0.05)
run(1, function() ann.drive(1) return false end)
run(60) -- waits a minute, then goes straight to the finish from behind
for s = -40, 40, 2 do
	ann.chassis.CFrame = CF.new(-390, 2, 130 + s)
	run(DT)
end
check(ann:GetAttribute("InRace") and ann:GetAttribute("RaceGate") == 1, "the finish counts only after all gates")
run(200)
check(not ann:GetAttribute("InRace") and w.told(ann, "Time is up"), "time limit")

-- loot, levels, leaving the car
ann.car:SetAttribute("CrateTrunkCount", 1)
ann.park(block, 0)
local special = w.load("SpecialArea")
local old = resultOf(ann)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
check(ann:GetAttribute("RaceLoot") == true and w.told(ann, "can still hit you"), "crates may race, the driver is told about the risk")
check(not special(ann.Character) and ann.chassis.CollisionGroup == "RaceCars", "loot = no protection, but no crash on the start line")
run(C.CountSeconds + 0.05)
run(60, function() ann.drive(0.95) return ann:GetAttribute("RaceGate") == 2 end)
run(DT)
check(ann.chassis.CollisionGroup == "RaceLootCars", "after the first gate other cars can block a racer with loot")
ann.car:SetAttribute("CrateTrunkCount", 0)
run(DT)
check(not ann:GetAttribute("RaceLoot") and special(ann.Character) and ann.chassis.CollisionGroup == "RaceCars", "without loot a racer is safe")
ann.car:SetAttribute("CargoCount", 1)
run(120, function() ann.drive(0.95) return not ann:GetAttribute("InRace") end)
check(resultOf(ann) ~= old and resultOf(ann).Medal, "a race with a stolen influencer can be finished")
run(C.FinishSeconds + 0.2)
check(ann.car:GetAttribute("CargoCount") == 1 and not ann:GetAttribute("RaceLoot") and ann.chassis.CollisionGroup == "MapVehicles", "the loot is still in the car, everything back to normal")
ann.park(block, 0)
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
run(0.1)
w.remote("RaceQuit").OnServerEvent:Fire(ann)
check(ann.car:GetAttribute("CargoCount") == 1 and not ann:GetAttribute("RaceLoot"), "quitting keeps the loot too")
ann.car:SetAttribute("CargoCount", 0)
ann.level = 5
ann.park(drag, 0)
run(5)
check(not ann:GetAttribute("RaceLobby") and w.told(ann, "level 10"), "level gate of the islands on the way")
ann.level = 100
run(30, function() return ann:GetAttribute("InRace") ~= nil end)
ann.Character:FindFirstChildOfClass("Humanoid").SeatPart = nil
run(C.OutOfCarSeconds + 0.3)
check(not ann:GetAttribute("InRace") and w.told(ann, "left your car"), "leaving the car ends the race")
ann.Character:FindFirstChildOfClass("Humanoid").SeatPart = ann.seat

-- every track can be driven to the end
for _, t in Plan.Tracks do
	w.clock += C.RestSeconds
	cat.park(t, 0)
	race({ cat }, 0.95, 200)
	local got = resultOf(cat)
	check(got and got.Track == t.Id and got.Medal == "Gold", t.Id .. " can be finished")
end

-- dev console: GO at once, also in the middle of a race
cat.park(drag, 0)
w.move(cat, cat.chassis.Position)
check(Race.ForceStart(cat) == true and cat:GetAttribute("InRace") == "drag", "dev start on the nearest track")
run(0.4)
check(cat:GetAttribute("RaceStartAt") <= w.clock, "no countdown")
check(Race.ForceStart(cat) == true and cat:GetAttribute("RaceGate") == 1, "dev restart")
w.kick(cat)
run(0.2)
check(not Race.IsRacing(cat), "leaving the game")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "race_test: OK" else ("race_test: %d FAILED"):format(failed))
process.exit(if failed == 0 then 0 else 1)
