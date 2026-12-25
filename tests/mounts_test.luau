-- Mounts: the list and models, then the real MountService on a fake world (who may ride, what it costs, that speed, jump
-- and height always come back, the wild potato), then the real Mounts.client (drawing, steering, giving things back).
-- Run from the repo root with Lune: `lune run tests/mounts_test`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, CF, check = World.Vector3, World.CFrame, World.Check
local clientSide = process.args[1] == "client" -- the fake world holds one side only: the server run starts the client run

if not clientSide then
	World.Start("server")
	local M = World.Require(World.Shared.Mounts)
	local Config = World.Require(World.Shared.Config)
	local Sounds = World.Require(World.Shared.Sounds)

	------------------------------------------------------------------ list, models, numbers
	local slowestCar = math.huge
	for _, v in Config.VehicleList do
		if v.Price > 5_000 then slowestCar = math.min(slowestCar, v.MaxSpeed) end
	end
	check(M.MaxSpeed < slowestCar, "every real car is faster")
	local source = require("@lune/fs").readFile("src/shared/Sounds.luau")
	for _, def in M.List do
		local id = def.Id
		check((def.Price == nil) == (def.How ~= nil), id .. ": a price or a way to get it")
		check(source:find("\t" .. def.Voice .. " = ", 1, true), id .. ": voice")
		for _, text in { def.Text, def.Quirk, def.How or "" } do
			check(#text <= 50 and not text:find("[^\32-\126]"), id .. ": text too long: " .. text)
		end
		check(M.Speed(def, 20) <= M.MaxSpeed and M.Speed(def, 36) <= M.MaxSpeed, id .. ": speed cap")
		check(id == "snail" or M.Speed(def, 36) > 40, id .. ": useful with all sprint upgrades")
		check(M.JumpPower(def, 75) <= 75 and M.JumpPower(def, 50) <= 75, id .. ": jump cap")
		check(#M.Parts(id) <= 32, id .. ": too many parts")
		-- every pose is a real number, the model stands on the ground when idle
		for _, s in { M.NewState(), { Time = 7, Way = 31, Speed = 40, Air = 1, Up = 40, Spin = 2, Wind = 1, Boost = 0 }, { Time = 9, Way = 77, Speed = 60, Air = 0.4, Up = -40, Spin = 6, Wind = 0, Boost = 1 } } do
			local pose = M.Pose(id, s)
			for _, p in M.Parts(id) do
				local at = (pose[p.Joint] * p.CF).Position
				check(at.X == at.X and at.Magnitude < 9, id .. ": " .. p.Name .. " flies away")
			end
			for joint, cf in M.RiderPose(def, s) do check(cf.X == cf.X, id .. ": rider " .. joint) end
		end
		if id ~= "stick" then
			local low = math.huge
			local pose = M.Pose(id, M.NewState())
			for _, p in M.Parts(id) do
				local cf = pose[p.Joint] * p.CF
				local h = p.Size / 2
				local reach = math.sqrt((cf.RightVector.Y * h.X) ^ 2 + (cf.UpVector.Y * h.Y) ^ 2 + (cf.LookVector.Y * h.Z) ^ 2)
				low = math.min(low, cf.Y - reach)
			end
			check(math.abs(low) < 0.35, ("%s: stands %.2f off the ground"):format(id, low))
		end
	end
	local seen = {}
	for i = 0, 549 do
		local mood, k = M.SneezeAt(1e9 + i / 100, 12345)
		seen[mood] = (seen[mood] or 0) + 1
		check(k >= 0 and k <= 1, "sneeze part")
	end
	check(seen.Calm and seen.Wind and seen.Boost, "calm, wind, boost")
	for id in M.Glide do -- speeds up, never over the limit, stops completely
		local v = V3.zero
		for _ = 1, 300 do v = M.GlideStep(id, v, V3.new(1, 0, 0), 40, 1 / 60) end
		check(math.abs(v.Magnitude - 40) < 0.01, id .. ": full speed")
		for _ = 1, 240 do v = M.GlideStep(id, v, V3.zero, 40, 1 / 60) end
		check(v.Magnitude < 0.01, id .. ": stops")
	end

	------------------------------------------------------------------ service
	local data: any, cash: any, notes: any = {}, {}, {}
	local reg = World.Registry
	reg.DataService = setmetatable({
		Get = function(a, b) local p = if a == reg.DataService then b else a; return data[p] end,
		SpendCash = function(a, b, c) local p, n = b, c; if type(b) == "number" then p, n = a, b end; if (cash[p] or 0) < n then return false end cash[p] -= n; return true end,
		AddCash = function(a, b, c) local p, n = b, c; if type(b) == "number" then p, n = a, b end; cash[p] = (cash[p] or 0) + n end,
		QueuePush = function() end,
	}, { __index = reg.DataService })
	local bonus = { 0, 0 }
	local owner: any = nil
	reg.PlotService = setmetatable({
		GetSpeedBonus = function() return bonus[1], bonus[2] end,
		GetPlotAt = function(pos) if math.abs(pos.X - 500) < 50 then return {}, owner end return nil, nil end,
		IsHome = function(p) return p == owner end,
	}, { __index = reg.PlotService })
	local crate: any = {}
	reg.CrateService = { IsCarryingOnFoot = function(a, b) return crate[b or a] == true end }
	local spots = {}
	for x = 0, 2 do for z = 0, 2 do table.insert(spots, V3.new(x * 60, 0, 1000 + z * 60)) end end
	local zone = { Id = "hub", Name = "Creator Island" }
	reg.MapService = { GetZones = function() return { zone } end, GetZoneAt = function() return zone end, CanEnter = function() return true end, GetCrateSpawnPoints = function() return spots end }
	local S = World.Service("MountService")
	local remote = World.Shared.Parent.Remotes
	local tell = remote.Notify.FireClient
	remote.Notify.FireClient = function(self, p, t, ...) table.insert(notes, { p, t }) return tell(self, p, t, ...) end
	local function told(p: any, s: string): boolean
		for _, n in notes do if n[1] == p and n[2]:find(s, 1, true) then return true end end
		return false
	end
	local a, b = World.Player("Ann", V3.new(0, 3, 0)), World.Player("Bob", V3.new(0, 3, 300))
	data[a], data[b], cash[a], cash[b] = {}, {}, 50_000, 0
	local hum = a.Character.Humanoid
	hum.HipHeight = 2
	local function act(p: any, ...) table.clear(notes) World.Step(0.3) remote.MountAction.OnServerEvent:Fire(p, ...) World.Step(0.15) end
	local function on(): any return a.Character:GetAttribute("Mount") end
	local function clean(what: string)
		check(on() == nil and a.Character:FindFirstChild("MountFeet") == nil, what .. ": off")
		check(hum.WalkSpeed == 20 + bonus[1] and hum.JumpPower == 50 + bonus[2] and hum.HipHeight == 2, ("%s: speed %s jump %s hip %s"):format(what, hum.WalkSpeed, hum.JumpPower, hum.HipHeight))
	end

	act(a, "Ride", "chicken") check(on() == nil and told(a, "don't have"), "not owned")
	act(a, "Buy", "frog") check(cash[a] == 50_000 and told(a, "You need"), "too poor")
	act(a, "Buy", "llama") act(a, "Buy", "potato") act(a, "Buy", "nope") act(a, "Buy", 5) act(a, {}) act(a, "Ride", {})
	check(cash[a] == 50_000 and next(data[a].Mounts.Owned) == nil, "not for sale")
	act(a, "Buy", "chicken") check(cash[a] == 10_000, "price")
	act(a, "Buy", "chicken") check(cash[a] == 10_000, "paid once")
	act(a, "Ride", "chicken")
	check(on() == "chicken" and hum.WalkSpeed == 30 and hum.JumpPower == 60 and hum.HipHeight == 4.6 and data[a].Mounts.Last == "chicken", "riding")
	check(a.Character:FindFirstChild("MountFeet") ~= nil and S.IsRiding(a), "feet")
	act(a, "Off") clean("hop off")
	remote.MountAction.OnServerEvent:Fire(a, "Ride", "chicken") check(on() == nil, "not twice in a blink")
	World.Step(1.2)
	-- switch
	data[a].Mounts.Owned.chair = true
	act(a, "Ride", "chicken") act(a, "Ride", "chair")
	check(on() == "chair" and hum.HipHeight == 2.7 and hum.WalkSpeed == 34, "switch without adding up")
	bonus = { 16, 25 } hum.WalkSpeed = 36 World.Step(0.3) -- as PlotService does it
	check(hum.WalkSpeed == 50 and hum.JumpPower == 75, "a sprint upgrade during the ride")
	act(a, "Off") clean("with upgrades") bonus = { 0, 0 } hum.WalkSpeed, hum.JumpPower = 20, 50

	-- everything that ends a ride, and that nobody starts one then
	local SPECIAL = { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InHotel", "InDomainClash", "Ascending", "Pinned" }
	local BUSY = { "InDinoNest", "CarryingDinoEgg", "CarryingBomb", "InBooBash", "InStarHop", "InRace", "RaceLobby", "InBossFight", "Fishing", "SoupItems", "HasCrown", "CarryingInfluencer", "CarryingSwellCrate", "VipTrip" }
	local function ends(what: string, start: () -> (), stop: () -> ())
		World.Step(1.3)
		act(a, "Ride", "chicken") check(on() == "chicken", what .. ": rides before")
		start() World.Step(0.3) clean(what)
		World.Step(1.3)
		act(a, "Ride", "chicken") clean(what .. ", again")
		stop()
	end
	for _, k in SPECIAL do ends(k, function() a.Character:SetAttribute(k, true) end, function() a.Character:SetAttribute(k, nil) end) end
	for _, k in BUSY do ends(k, function() a:SetAttribute(k, true) end, function() a:SetAttribute(k, nil) end) end
	ends("crate", function() crate[a] = true end, function() crate[a] = nil end)
	ends("seat", function() hum.SeatPart = World.Box(V3.new(0, 0, 90), V3.one) end, function() hum.SeatPart = nil end)
	owner = b
	ends("somebody's base", function() World.Root(a).CFrame = CF.new(500, 3, 0) end, function() World.Root(a).CFrame = CF.new(0, 3, 0) end)
	owner = a
	World.Step(1.3) World.Root(a).CFrame = CF.new(500, 3, 0) act(a, "Ride", "chicken") check(on() == "chicken", "my own base is fine")
	World.Root(a).CFrame = CF.new(0, 3, 0) act(a, "Off") World.Step(1.3)

	-- loot sets its own speed: getting off must not give the thief the full speed back
	act(a, "Ride", "chicken") hum.WalkSpeed = 11 a:SetAttribute("CarryingInfluencer", "x") World.Step(0.3)
	check(on() == nil and hum.WalkSpeed == 11 and hum.HipHeight == 2, "a thief stays slow")
	a:SetAttribute("CarryingInfluencer", nil) hum.WalkSpeed = 20 World.Step(1.3)
	-- hit
	act(a, "Ride", "chicken") hum:TakeDamage(10) World.Step(0.3) clean("hit") check(told(a, "fell off"), "fell off")
	act(a, "Ride", "chicken") check(on() == nil, "a rest after a fall") World.Step(5)
	act(a, "Ride", "chicken") check(on() == "chicken", "and on again")
	-- frozen by another service
	local y = World.Root(a).Position.Y
	check(S.Dismount(a, true) and math.abs(World.Root(a).Position.Y - (y - 2.6)) < 0.05, "settled on the ground")
	World.Root(a).CFrame = CF.new(0, 3, 0) check(S:Dismount(a) == false, "nothing to end") World.Step(1.3)

	-- the llama: distance counts, teleports don't
	data[a].Mounts.Meters = 0
	act(a, "Ride", "chicken")
	World.Root(a).CFrame = CF.new(0, 3, -900) World.Step(0.3) check(data[a].Mounts.Meters < 1, "a teleport is no ride")
	for i = 1, 60 do World.Root(a).CFrame = CF.new(i * 0.5, 3, -900) World.Step(1 / 60) end
	local m = data[a].Mounts.Meters
	check(m > 7 and m < 9.5, "30 studs are about 8 m: " .. m)
	data[a].Mounts.Meters = 4999.9
	for i = 1, 30 do World.Root(a).CFrame = CF.new(30 + i * 0.5, 3, -900) World.Step(1 / 60) end
	check(data[a].Mounts.Owned.llama and told(a, "Llama"), "the llama joins")
	act(a, "Off")

	------------------------------------------------------------------ the wild potato
	check(S.ForceWild(b) == "Creator Island", "potato")
	local info = World.Workspace:FindFirstChild("WildPotato")
	local function at(): any
		local t = info:GetAttribute("Time")
		local k = if t > 0 then math.clamp((World.Workspace:GetServerTimeNow() - info:GetAttribute("StartAt")) / t, 0, 1) else 1
		return info:GetAttribute("From"):Lerp(info:GetAttribute("To"), k)
	end
	local runs = 0
	for _ = 1, 10 do
		if info:GetAttribute("Dizzy") then break end
		local before = info:GetAttribute("To")
		World.Root(b).CFrame = CF.new(at() + V3.new(12, 3, 0)) World.Step(0.2)
		World.Root(b).CFrame = CF.new(0, 3, 0) World.Step(5)
		if info:GetAttribute("To") ~= before then runs += 1 end
	end
	check(runs == M.Wild.Runs and info:GetAttribute("Dizzy"), "runs three times, then dizzy: " .. runs)
	b.Character.Humanoid.SeatPart = World.Box(V3.new(0, 0, 90), V3.one)
	World.Root(b).CFrame = CF.new(at() + V3.new(3, 3, 0)) World.Step(0.3)
	check(info.Parent ~= nil, "not from a car") b.Character.Humanoid.SeatPart = nil
	World.Step(0.3)
	check(data[b].Mounts.Owned.potato and info.Parent == nil, "caught")
	S.ForceWild(b) World.Root(b).CFrame = CF.new(0, 3, 0) info = World.Workspace:FindFirstChild("WildPotato")
	info:SetAttribute("x", 1) World.Step(M.Wild.Lifetime + 1) check(info.Parent == nil, "leaves by itself")
	-- somebody who has it already gets cash
	S.ForceWild(b) info = World.Workspace:FindFirstChild("WildPotato")
	for _ = 1, 40 do
		if info.Parent == nil then break end
		World.Root(b).CFrame = CF.new(at() + V3.new(3, 3, 0)) World.Step(0.1)
	end
	check(info.Parent == nil and cash[b] == math.max(M.Wild.CashMin, 100 * M.Wild.CashSeconds), "cash instead: " .. tostring(cash[b]))
	World.Leave(b) act(a, "Ride", "chicken") World.Leave(a) World.Step(1)

	local run = process.exec("lune", { "run", "tests/mounts_test", "client" })
	print((run.stdout:gsub("%s+$", "")))
	check(run.ok, "client side " .. run.stderr)
	World.Finish("mounts")
	return
end

----------------------------------------------------------------------
-- Client
----------------------------------------------------------------------
local move = V3.zero
local ws = World.Workspace
World.Instance("Terrain", "Terrain", ws)
local moved = 0
ws.BulkMoveTo = function(_, parts, cfs) moved += 1 for i, p in parts do p.CFrame = cfs[i] end end
World.Start("client", "ban_hammer")
World.Unequip()
local M = World.Require(World.Shared.Mounts)
local me = World.Me
local controls = World.Instance("ModuleScript", "PlayerModule", me.PlayerScripts)
rawset(controls, "_value", { GetControls = function() return { GetMoveVector = function() return move end } end })
local char = me.Character
local hum = char.Humanoid
hum.HipHeight, hum.RigType = 2, World.Enum.HumanoidRigType.R15
for _, n in { "LeftHip", "RightHip", "LeftKnee", "RightKnee", "Root", "LeftElbow" } do World.Instance("Motor6D", n, char.UpperTorso) end
local asked: any = nil
rawset(hum, "_p", hum._p)
hum.Move = function(_, dir) asked = dir end
local UIS = ws.Parent:GetService("UserInputService")
local jumpFns = {}
UIS.JumpRequest = { Connect = function(_, fn) table.insert(jumpFns, fn) end }
World.Require(World.Client:FindFirstChild("Mounts.client"))
World.Step(0.3)
local folder = ws:FindFirstChild("Mounts")
local function ride(id: string)
	local def = M.ById[id]
	char:SetAttribute("MountWalk", 20) char:SetAttribute("MountFoot", 50)
	char:SetAttribute("MountSpeed", M.Speed(def, 20)) char:SetAttribute("MountJump", M.JumpPower(def, 50))
	hum.WalkSpeed, hum.JumpPower, hum.HipHeight = M.Speed(def, 20), M.JumpPower(def, 50), 2 + def.Lift
	char:SetAttribute("Mount", id)
	World.Step(0.4)
end
local function leave()
	move = V3.zero
	char:SetAttribute("Mount", nil)
	hum.HipHeight = 2
	World.Step(0.5)
end
for _, def in M.List do
	ride(def.Id)
	local model = folder:FindFirstChild("Mount_" .. def.Id)
	check(model ~= nil and #folder:GetChildren() == 1, def.Id .. ": drawn")
	if def.Rider == "Sit" then check(char.UpperTorso.LeftHip.Transform ~= CF.new(), def.Id .. ": sits") end
	move = V3.new(0, 0, -1)
	hum.MoveDirection = V3.new(0, 0, -1)
	World.Step(3)
	leave()
	-- the server sends its own values too, but the ones written here must not stay
	if def.Id == "snail" or def.Id == "chair" or def.Id == "potato" or def.Id == "frog" then
		check(hum.WalkSpeed == 20, def.Id .. ": walking speed is back: " .. hum.WalkSpeed)
	end
	if def.Id == "frog" then check(hum.JumpPower == 50, "jump is back: " .. hum.JumpPower) end
	check(#folder:GetChildren() == 0, def.Id .. ": gone")
	hum.WalkSpeed, hum.JumpPower, hum.MoveDirection = 20, 50, V3.zero
end
-- the chair rolls on after letting go, then stops asking
ride("chair") move = V3.new(0, 0, -1) World.Root(me).AssemblyLinearVelocity = V3.new(0, 0, -30)
for _ = 1, 60 do World.Root(me).AssemblyLinearVelocity = V3.new(0, 0, -34) World.Step(1 / 60) end
move = V3.zero asked = nil World.Root(me).AssemblyLinearVelocity = V3.new(0, 0, -30) World.Step(1 / 30)
check(asked and asked.Z < -0.9 and hum.WalkSpeed > 5, "rolls on")
World.Step(3) asked = nil World.Step(0.2) check(asked == nil, "stands still")
-- somebody else set the speed (loot): leave it
hum.WalkSpeed = 11 char:SetAttribute("Mount", nil) World.Step(0.3) check(hum.WalkSpeed == 11, "loot keeps its speed")
-- wild potato
local info = World.Instance("Configuration", "WildPotato", ws)
info:SetAttribute("From", V3.new(0, 0, 0)) info:SetAttribute("To", V3.new(50, 0, 0)) info:SetAttribute("Time", 2) info:SetAttribute("StartAt", ws:GetServerTimeNow())
World.Step(1) local wild = folder:FindFirstChild("Mount_potato")
check(wild and math.abs(wild.Root.Position.X - 25) < 3, "the wild one runs")
info:Destroy() World.Step(0.2) check(folder:FindFirstChild("Mount_potato") == nil, "the wild one is gone")
check(moved > 100, "moved")
World.Finish("mounts client")
