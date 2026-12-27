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
local jetTop, jetAir = hop("jet")
check(jetTop > 8 and jetTop < 28 and jetAir > hopAir and jetAir < 4, ("jet take-off %.1f studs, %.1f s"):format(jetTop, jetAir))
print(("lowrider: %.1f studs up, %.1f s in the air | jet: %.1f studs up, %.1f s in the air"):format(hopTop, hopAir, jetTop, jetAir))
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
