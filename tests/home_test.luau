-- HomeService: the BASE button and the teleport to the fishing hut, on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/home_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local V3 = roblox.Vector3
local Game = require("./lib/island_game")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local hub = { Id = "hub", Name = "Creator Island", Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340, MinLevel = 0 }
local w = Game.new(hub)
local Config, Plan, Mounts = w.load("Config"), w.load("CloudFishing"), w.load("Mounts")
local BASE, FAR = V3.new(500, 3, 100), V3.new(0, 3, 0)

local dismounted = 0
w.registry.PlotService = { GetSpawnCFrame = function() return roblox.CFrame.new(BASE) end, IsInPlot = function() return false end }
w.registry.MountService = { Dismount = function(_, p, settle) assert(p.ClassName == "Player" and settle == true) dismounted += 1 end }
w.registry.PoliceService = { IsChased = function(_, p) return p.chased == true end }
w.registry.VehicleService = { GetCargo = function(_, p) return p.cargo or {} end, GetCrateTrunk = function(_, p) return p.trunk or {} end }
local fishing = w.load("CloudFishingService")
fishing:Init()
w.registry.CloudFishingService = fishing

-- time runs inside task.wait; `during` can do something to the player at a given second
local during: ((number) -> ())?, waited = nil, 0
w.env.os = { clock = function() return w.clock end }
w.env.task.wait = function(dt)
	waited += dt or 0.03
	w.clock += dt or 0.03
	if during then during(waited) end
end
local Home = w.load("HomeService")
Home:Init()
local function go(p: any, where: string?, act: ((number) -> ())?)
	waited, during = 0, act
	w.clock += 60
	w.remote("GoHome").OnServerEvent:Fire(p, where)
	during = nil
end
local n = 0
local function newPlayer(level: number?): any
	n += 1
	local p = w.player("P" .. n, FAR, level)
	p.Parent = w.players
	p.RequestStreamAroundAsync = function() end
	return p
end
local function atHut(p: any): boolean
	local at = w.at(p)
	return math.abs(at.X - Plan.HutX) <= 6 and Plan.Spot(hub, at) ~= nil
end
local function humOf(p: any): any return p.Character:FindFirstChildOfClass("Humanoid") end

do -- the normal ways
	local p = newPlayer(1)
	go(p, "Fishing")
	check(atHut(p), "a level 1 player lands at the hut, close enough to cast")
	check(waited >= Config.HomeTeleport.CastSeconds - 0.2, "stands still first")
	check(dismounted == 1 and p:GetAttribute("HomeCastEnds") == nil, "off the mount, countdown gone")
	w.move(p, FAR)
	w.clock += 5
	w.remote("GoHome").OnServerEvent:Fire(p, "Fishing")
	check(w.at(p) == FAR and w.told(p, "Ready again"), "shared cooldown")
	local q = newPlayer()
	go(q)
	check(w.at(q) == BASE, "BASE button still goes home")
end

do -- cars: stand up first; a stuck seat never drags the car along
	local p = newPlayer()
	local hum = humOf(p)
	hum.SeatPart = w.inst("VehicleSeat")
	hum.Sit = true
	go(p, "Fishing", function(t) if t > 5.3 and hum.Sit == false then hum.SeatPart = nil end end)
	check(atHut(p) and hum.SeatPart == nil, "out of the car, then the teleport")
	local q = newPlayer()
	humOf(q).SeatPart = w.inst("VehicleSeat")
	go(q, "Fishing")
	check(w.at(q) == FAR and w.told(q, "Get out of your seat"), "stuck in the seat")
	go(q)
	check(w.at(q) == FAR and w.told(q, "Follow the path to your base"), "BASE from a car still shows the path")
end

do -- no escape: before the start and in the middle of the countdown
	local cases: { [string]: (any) -> () } = {
		stolen = function(p) p:SetAttribute("CarryingInfluencer", "x") end,
		own = function(p) p:SetAttribute("CarryingOwn", "x") end,
		swell = function(p) p:SetAttribute("CarryingSwellCrate", 1) end,
		crate = function(p) p.carrying = true end,
		cargo = function(p) p.cargo = { 1 } end,
		trunk = function(p) p.trunk = { 1 } end,
		knocked = function(p) p.Character:SetAttribute("Knocked", true) end,
		police = function(p) p.chased = true end,
		race = function(p) p:SetAttribute("InRace", true) end,
		dino = function(p) p:SetAttribute("CarryingDinoEgg", true) end,
		climb = function(p) p.Character:SetAttribute("InCloudClimb", true) end,
	}
	for _, name in Mounts.Busy do
		if name ~= "Fishing" and name ~= "VipTrip" then
			cases[name] = function(p) p:SetAttribute(name, true) end
		end
	end
	for name, act in cases do
		local p = newPlayer()
		act(p)
		go(p, "Fishing")
		check(w.at(p) == FAR and waited == 0, name .. ": teleport started")
		local q = newPlayer()
		go(q, "Fishing", function(t) if t > 3 then act(q) end end)
		check(w.at(q) == FAR and waited > 2.9 and waited < 3.6, name .. ": not cancelled in the middle")
	end
	local hit, moved = newPlayer(), newPlayer()
	go(hit, "Fishing", function(t) if t > 2 then humOf(hit).Health = 60 end end)
	check(w.at(hit) == FAR and w.told(hit, "You got hit"), "a hit cancels")
	go(moved, "Fishing", function(t) if t > 2 then w.move(moved, FAR + V3.new(9, 0, 0)) end end)
	check(not atHut(moved) and w.told(moved, "You moved"), "walking cancels")
	for _, nonsense in { 5, {}, "Moon" } do
		local p = newPlayer()
		go(p, nonsense :: any)
		check(w.at(p) == BASE, "anything else = home, as before")
	end
end

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("home_test: OK")
