-- Car abilities: the real Shared/VehicleDrive on a small vertical simulation (hop, take-off, boost, spin on a puddle) and
-- the real server/VehicleAbilities on mocked players and crates. Run from the repo root: `lune run tests/vehicle_abilities_test`
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end
local clock = 100
local function run(path: string, extra: any): any
	local env: any = { Color3 = roblox.Color3, Vector3 = V3, CFrame = CF, Enum = roblox.Enum, PhysicalProperties = roblox.PhysicalProperties }
	for k, v in extra do
		env[k] = v
	end
	return luau.load(fs.readFile(path), { debugName = path, injectGlobals = true, environment = env })()
end
local Config = run("src/shared/Config.luau", { script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) }, require = function(n)
	return run("src/shared/" .. n .. ".luau", {})
end })

----------------------------------------------------------------------
-- VehicleDrive
----------------------------------------------------------------------
local height = 1.5 -- of the chassis above flat ground
local ground = { Gravity = 196.2, GetServerTimeNow = function() return clock end, Raycast = function(_, from, dir)
	local d = from.Y
	return if d <= dir.Magnitude then { Distance = d, Normal = V3.new(0, 1, 0), Position = V3.new(from.X, 0, from.Z) } else nil
end }
local Drive = run("src/shared/VehicleDrive.luau", {
	workspace = ground, os = { clock = function() return clock end }, RaycastParams = { new = function() return {} end },
	script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) }, require = function() return Config end,
})
local function car(id: string): any
	local attrs = { VehicleId = id, MaxSpeed = Config.Vehicles[id].MaxSpeed, Mass = 500, WheelR = 1.5, Wheelbase = 7, StabTorque = 1000 }
	local model: any = { kids = {}, GetAttribute = function(_, k) return attrs[k] end }
	local function part(class: string, name: string, props: any)
		props.Name, props.Parent = name, model
		props.IsA = function(_, c) return c == class or (c == "BasePart" and class == "Part") end
		table.insert(model.kids, props)
		return props
	end
	local chassis = part("Part", "Chassis", { AssemblyLinearVelocity = V3.zero, AssemblyMass = 450, CFrame = CF.new(0, height, 0), Position = V3.new(0, height, 0) })
	chassis.Downforce, chassis.Stabilizer = { Force = V3.zero }, { AngularVelocity = V3.zero, MaxTorque = 0 }
	chassis.FindFirstChild = function(self, k) return self[k] end
	part("Seat", "DriverSeat", {})
	part("HingeConstraint", "MotorRL", { MotorMaxAcceleration = 0 })
	part("HingeConstraint", "SteerFL", { TargetAngle = 0 })
	for i, n in { "WheelFL", "WheelFR", "WheelRL", "WheelRR" } do
		part("Part", n, { AssemblyLinearVelocity = V3.zero, Position = V3.new(if i % 2 == 0 then 2 else -2, height, if i < 3 then -3 else 3), CurrentPhysicalProperties = { Density = 1 } })
	end
	model.GetDescendants = function() return model.kids end
	model.FindFirstChild = function(_, k)
		for _, d in model.kids do
			if d.Name == k then
				return d
			end
		end
		return nil
	end
	return { Ctx = Drive.Bind(model), Attrs = attrs, Chassis = chassis, Wheel = model:FindFirstChild("WheelRL") }
end
local DT = 1 / 60
-- drives at top speed and uses the hop: returns the highest point and the time in the air
local function hop(id: string): (number, number)
	local c = car(id)
	local y, vy = height, 0
	local top, air = 0, 0
	local v = Config.Vehicles[id].MaxSpeed
	for i = 1, 60 * 8 do
		clock += DT
		if i == 5 then
			c.Attrs.HopAt = clock
		end
		c.Chassis.AssemblyLinearVelocity = V3.new(0, vy, -v)
		c.Chassis.CFrame, c.Chassis.Position = CF.new(0, y, 0), V3.new(0, y, 0)
		Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
		vy = c.Chassis.AssemblyLinearVelocity.Y
		if i == 5 then
			check(c.Wheel.AssemblyLinearVelocity.Y > 30, id .. ": the wheels jump with the body")
		end
		local onGround = y <= height and vy <= 0
		vy = if onGround then 0 else vy + (c.Chassis.Downforce.Force.Y / 500 - 196.2) * DT
		y = math.max(height, y + vy * DT)
		top = math.max(top, y - height)
		air += if y > height then DT else 0
	end
	check(y == height, id .. ": lands")
	return top, air
end
local hopTop, hopAir = hop("lowrider")
check(hopTop > 9 and hopTop < 30 and hopAir < 2, ("lowrider hop %.1f studs, %.1f s"):format(hopTop, hopAir))
-- The Grounded Jet flies: position, speed and attitude all follow the forces of VehicleDrive. `pilot(t, y)` = throttle, steer
local TAKEOFF = Config.VehicleAbilities.Takeoff
local function fly(pilot: any, seconds: number, start: any?): any
	local c = car("jet")
	local o: any = start or {}
	local at, cf, v = V3.new(0, height, 0), CF.new(), V3.new(0, 0, -(o.Speed or 115))
	local out = { Top = 0, Air = 0, Bank = 0, Tilt = 0, Fast = 0, Low = math.huge, Touch = nil }
	local fire, t0 = o.Fire or {}, clock
	for i = 1, seconds * 60 do
		clock += DT
		local t = clock - t0
		for k, s in fire do
			if t >= s then
				fire[k], c.Attrs.HopAt = nil, clock
				c.Attrs.NitroActive, c.Attrs.NitroEnd = true, t + TAKEOFF.Duration
				break
			end
		end
		if c.Attrs.NitroEnd and t >= c.Attrs.NitroEnd then
			c.Attrs.NitroActive = false
		end
		if o.Each then
			o.Each(c.Attrs, t)
		end
		local throttle, steer = pilot(t, at.Y)
		c.Chassis.AssemblyLinearVelocity, c.Chassis.CFrame, c.Chassis.Position = v, cf + at, at
		Drive.Step(c.Ctx, { Throttle = throttle, Steer = steer, Handbrake = false, Driver = {} }, DT)
		v = c.Chassis.AssemblyLinearVelocity
		local wasUp = at.Y > height + 0.01
		if wasUp and t > 1 and not c.Ctx.Flying and not out.Touch and at.Y < 5 then -- the wheels touch, the springs do the rest
			out.Touch, out.TouchTilt = -v.Y, math.deg(math.acos(math.min(cf.UpVector.Y, 1)))
			break
		end
		v += (c.Chassis.Downforce.Force / 500 - V3.new(0, 196.2, 0)) * DT
		local w = c.Chassis.Stabilizer.AngularVelocity
		cf = cf * CF.Angles(w.X * DT, w.Y * DT, w.Z * DT)
		at += v * DT
		if at.Y <= height then
			at, v = V3.new(at.X, height, at.Z), V3.new(v.X, math.max(v.Y, 0), v.Z)
		else
			out.Air += DT
			out.Fast = math.max(out.Fast, V3.new(v.X, 0, v.Z).Magnitude)
		end
		out.Top = math.max(out.Top, at.Y - height)
		out.Bank = math.max(out.Bank, math.deg(math.abs(math.asin(math.clamp(cf.RightVector.Y, -1, 1)))))
		if t > 3 then
			out.Low = math.min(out.Low, at.Y)
		end
	end
	out.At, out.Look, out.Flying, out.Speed = at, cf.LookVector, c.Ctx.Flying, V3.new(v.X, 0, v.Z).Magnitude
	return out
end
local gas = function() return 1, 0 end
local jet = fly(gas, 30, { Fire = { 0.1 } })
check(jet.Top > 72 and jet.Top < 85, ("jet: about five times the old 15 studs: %.1f"):format(jet.Top))
check(jet.Air > 6 and jet.Air < 14, ("jet: long in the air: %.1f s"):format(jet.Air))
check(jet.Touch and jet.Touch < 5 and jet.TouchTilt < 5, "jet: soft and level landing")
check(jet.Fast < Config.Vehicles.jet.MaxSpeed * 1.35 + 25, "jet: slower than the server's speed limit")
print(("lowrider: %.1f studs up, %.1f s in the air | jet: %.1f studs up, %.1f s in the air, touches down at %.1f studs/s"):format(hopTop, hopAir, jet.Top, jet.Air, jet.Touch or -1))
local still = fly(function() return 0, 0 end, 30, { Speed = 0, Fire = { 0.1 } })
check(still.Top > 72 and still.Touch and still.At.Z < -200, "jet: takes off from a standstill and flies forward")
local turn = fly(function(t) return 1, if t > 1.5 and t < 3 then 1 else 0 end, 6, { Fire = { 0.1 } })
check(turn.At.X > 60 and turn.Look.X > 0.6 and turn.Look.X < 1 and turn.Bank > 12 and turn.Bank < 32, "jet: steers right and leans into it")
local turnDown = fly(function() return 1, -1 end, 30, { Fire = { 0.1 } })
check(turnDown.Touch and turnDown.Touch < 5 and turnDown.TouchTilt < 8, "jet: lands level even in a turn")
local dive = fly(function(t) return if t > 2 then -1 else 1, 0 end, 30, { Fire = { 0.1 } })
check(dive.Touch and dive.Touch < 5 and dive.Air < jet.Air - 2, "jet: S brings it down sooner, still softly")
local again = {}
for i = 1, 20 do
	again[i] = i * TAKEOFF.Cooldown
end
local long = fly(gas, 35, { Fire = again })
check(long.Flying and long.Low > 50 and long.Top < 85, ("jet: TAKEOFF in the air keeps it up, never higher (%.0f to %.0f)"):format(long.Low, long.Top))
local over = fly(gas, 25, { Fire = { 0.1 }, Each = function(attrs, t) attrs.KeepUp = if t > 5 then 45 else nil end })
check(over.Flying and over.Low > 40, "jet: does not come down over someone's base")
local stopped = fly(gas, 30, { Fire = { 0.1 }, Each = function(attrs, t) if t > 3 then attrs.HopAt = 0 end end })
check(not stopped.Flying and stopped.Air < jet.Air, "jet: the server can end the flight")
do
	local c = car("lowrider")
	c.Attrs.HopAt = clock - 5
	Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
	check(c.Chassis.AssemblyLinearVelocity.Y == 0, "an old hop is ignored")
	c = car("duck")
	c.Chassis.AssemblyLinearVelocity = V3.new(0, 0, -60)
	c.Attrs.SlipUntil = clock + 1
	Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
	check(math.abs(c.Chassis.Stabilizer.AngularVelocity.Y) > 5, "a puddle spins the car")
	clock += 2
	Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
	check(math.abs(c.Chassis.Stabilizer.AngularVelocity.Y) < 2.7, "the spin ends")
	for _, id in { "rocket", "cart", "jet" } do
		c = car(id)
		local boost = Config.VehicleAbilities[Config.Vehicles[id].Ability].Boost
		c.Attrs.NitroActive = true
		c.Chassis.AssemblyLinearVelocity = V3.new(0, 0, -50)
		Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
		check(math.abs(-c.Chassis.Downforce.Force.Z / 500 - boost.Thrust) < 0.1, id .. ": boost pushes forward")
		check(boost.MaxSpeed > Config.Vehicles[id].MaxSpeed and boost.MaxSpeed <= 155, id .. ": boost speed")
	end
end
for _, v in Config.VehicleList do
	check(v.Id == "rocket" or v.MaxSpeed < Config.Vehicles.rocket.MaxSpeed, v.Id .. ": the Rocket is sold as the fastest car")
end

----------------------------------------------------------------------
-- server/JetFlight: the rules in the air
----------------------------------------------------------------------
do
	local pilot: any, owner, mate = { Name = "pilot" }, { Name = "owner" }, { Name = "mate" }
	local base: any, floor = owner, -math.huge -- X > 100 = a base, X < -500 = VIP island, Z > 900 = empty sky
	local Jet = run("src/server/JetFlight.luau", {
		script = { Parent = { Registry = "Registry" } },
		workspace = { Raycast = function(_, from) return if from.Y - 4.5 <= floor then {} else nil end },
		RaycastParams = { new = function() return {} end },
		require = function() return {
			PlotService = { GetPlotAt = function(p) return nil, if p.X > 100 then base else nil end },
			CoopService = { AreCrew = function(a, b) return a == mate or b == mate end },
			MapService = { FlightBlock = function(p) return if p.X < -500 then "vip" elseif p.Z > 900 then "edge" else nil end },
		} end,
	})
	local home = CF.new(5, 2, 5)
	local function at(x: number, y: number, z: number, onGround: boolean, t: number): string
		local f = Jet.Begin(home, 0)
		Jet.Step(f, pilot, V3.new(x, y, z), onGround, t - 1)
		return (Jet.Step(f, pilot, V3.new(x, y, z), onGround, t))
	end
	check(at(0, 2, 0, true, 0.5) == "flying" and at(0, 2, 0, true, 5) == "landed" and at(0, 60, 0, false, 5) == "flying", "flight: take-off is not a landing")
	check(at(150, 60, 0, false, 5) == "flying" and at(150, 10, 0, false, 5) == "home" and at(150, 60, 0, true, 5) == "home", "flight: over a base yes, into it or onto its roof no")
	check(at(-600, 80, 0, false, 5) == "home" and at(0, 80, 950, false, 5) == "home", "flight: no VIP island, no empty sky")
	check(Jet.KeepUp(pilot, V3.new(40, 60, 0), V3.new(100, 0, 0)) == 45 and Jet.KeepUp(pilot, V3.new(40, 60, 0), V3.new(-100, 0, 0)) == nil, "flight: kept up before the base, not behind it")
	for _, mine in { pilot, mate } do
		base = mine
		check(at(150, 2, 0, true, 5) == "landed" and Jet.KeepUp(pilot, V3.new(150, 60, 0), V3.zero) == nil, "flight: lands in the own or shared base")
	end
	base = owner
	local moved, notes = nil, 0
	local root = { Position = V3.new(150, 60, 0) }
	pilot.Character = { FindFirstChildOfClass = function() return { Health = 100 } end, FindFirstChild = function() return root end, PivotTo = function(_, cf) moved = cf end }
	local function step(t: number)
		Jet.Falling(t, function() notes += 1 end)
	end
	Jet.Drop(pilot, Jet.Begin(home, 0))
	step(2)
	check(moved == nil, "jumped out high over a base: still falling")
	root.Position = V3.new(150, 20, 0)
	step(3)
	check(moved and moved.X == 5 and notes == 1, "jumped out into a base: back to the take-off")
	moved, floor = nil, 0
	root.Position = V3.new(0, 3, 0)
	Jet.Drop(pilot, Jet.Begin(home, 0))
	step(4)
	step(5)
	root.Position = V3.new(150, 3, 0)
	step(6)
	check(moved == nil, "after a legal landing walking through an open gate is fine")
	Jet.Drop(pilot, Jet.Begin(home, 0))
	check(Jet.Take(pilot) and Jet.Take(pilot) == nil, "back at the wheel: the car goes on with the flight")
end

----------------------------------------------------------------------
-- server/VehicleAbilities
----------------------------------------------------------------------
local loops, players = {}, {}
local function addPlayer(name: string, pos: any): any
	local root = { Position = pos }
	local hum = { Health = 100 }
	local p = { Name = name, Character = { FindFirstChildOfClass = function() return hum end, FindFirstChild = function() return root end }, Root = root }
	table.insert(players, p)
	return p
end
-- nitro from the gas station: helps every car, and the Robux Rocket stays the fastest
local rocketBoost = Config.VehicleAbilities.Nitro.Boost
for _, v in Config.VehicleList do
	local b = Drive.FuelBoost(v.Id)
	check(b.MaxSpeed > v.MaxSpeed and b.Thrust > 0, v.Id .. ": nitro makes it faster")
	check(v.Id == "rocket" or b.MaxSpeed < rocketBoost.MaxSpeed, v.Id .. ": slower than the Rocket")
	local c = car(v.Id)
	c.Attrs.NitroActive = true
	local function push(speed: number): number
		clock += DT
		c.Chassis.AssemblyLinearVelocity = V3.new(0, 0, -speed)
		for _ = 1, 30 do
			Drive.Step(c.Ctx, { Throttle = 1, Steer = 0, Handbrake = false, Driver = {} }, DT)
		end
		return -c.Chassis.Downforce.Force.Z
	end
	local own = push(v.MaxSpeed)
	c.Attrs.FuelActive = true
	local fueled = push(v.MaxSpeed)
	check(fueled > 0 and (v.Ability ~= nil or own == 0), v.Id .. ": station nitro pushes the car")
	check(push(b.MaxSpeed + 1) == 0, v.Id .. ": and stops at its top speed")
end
local anyTween = { Create = function() return { Play = function() end } end }
local Abilities = run("src/server/VehicleAbilities.luau", {
	game = { GetService = function(_, n)
		return if n == "Players" then { GetPlayers = function() return players end } elseif n == "Debris" then { AddItem = function() end } else anyTween
	end },
	workspace = { GetServerTimeNow = function() return clock end, Raycast = function(_, from) return { Position = V3.new(from.X, 0, from.Z) } end },
	Instance = { new = function() return {} end }, TweenInfo = { new = function() end }, RaycastParams = { new = function() return {} end },
	os = { clock = function() return clock end },
	task = { spawn = function(fn) table.insert(loops, coroutine.create(fn)) end, wait = function(s) coroutine.yield(s) end },
})
local function finish()
	for _, co in loops do
		while coroutine.status(co) ~= "dead" do
			local ok, waited = coroutine.resume(co)
			check(ok, "loop: " .. tostring(waited))
			clock += if type(waited) == "number" then waited else 0
		end
	end
	table.clear(loops)
end
local me = addPlayer("me", V3.new(0, 3, 0))
local walker, far, above = addPlayer("walker", V3.new(3, 3, 9)), addPlayer("far", V3.new(80, 3, 0)), addPlayer("above", V3.new(3, 60, 9))
local driver, friend = addPlayer("driver", V3.new(-3, 3, 9)), addPlayer("friend", V3.new(-2, 3, 10))
local knocked, spun, notes, crates, trunk = {}, {}, {}, {}, {}
local function carModel(name) return { TwoWheel = false, Model = { SetAttribute = function(_, k, v) spun[name] = k == "SlipUntil" and v end } } end
local cars = { [driver] = carModel("driver"), [friend] = carModel("friend") }
local services = {
	Knock = function(p) knocked[p.Name] = (knocked[p.Name] or 0) + 1 end,
	AreCrew = function(a, b) return b == friend end,
	IsHome = function() return false end,
	GetCrateCapacity = function() return 3 end,
	GetCrateTrunk = function() return trunk end,
	ListMapCrates = function() return crates end,
	PullMapCrate = function(_, model)
		for i, c in crates do
			if c.Model == model then
				table.insert(trunk, table.remove(crates, i))
				return true
			end
		end
		return false
	end,
}
local function use(id: string)
	local ab = Config.VehicleAbilities[Config.Vehicles[id].Ability]
	Abilities[ab.Kind]({ Player = me, Model = {}, Chassis = { CFrame = CF.new(0, 1.5, 0), Position = V3.new(0, 1.5, 0) }, WheelR = 1.5, Length = 10, Ability = ab,
		Call = function(_, fn, ...) return services[fn](...) end, Notify = function(p, text) table.insert(notes, p.Name .. text) end,
		Alive = function() return true end, CarOf = function(p) return cars[p] end })
	finish()
end
use("throne")
check(knocked.walker and not knocked.me and not knocked.far and not knocked.above, "the puddle trips people on it only")
check(spun.driver and not spun.friend and not knocked.driver, "the puddle spins cars, not the crew's")
table.clear(knocked)
use("duck")
check(knocked.walker == 1 and not knocked.driver and not knocked.me and not knocked.far and not knocked.above, "quack")
for i, x in { 50, 10, 200, 20, 30 } do
	crates[i] = { Model = i, Position = V3.new(x, 1, 0) }
end
use("saucer")
check(#trunk == 3 and trunk[1].Model == 2 and trunk[2].Model == 4 and trunk[3].Model == 5 and #crates == 2, "the beam takes the nearest crates until the trunk is full")
check(string.find(notes[#notes], "FULL") ~= nil, "a full trunk is announced")

print(if failed == 0 then "vehicle_abilities_test OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
