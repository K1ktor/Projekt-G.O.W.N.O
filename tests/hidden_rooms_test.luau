-- Hidden rooms: the plan, all seven tricks, the way in and out, rewards, nobody stuck. Real service, doors and rooms on a small fake Roblox.
-- Run from the repo root with Lune: `lune run tests/hidden_rooms_test`
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local World = require("./lib/island_game")
local V3, CF = roblox.Vector3, roblox.CFrame

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local zone = { Id = "hub", Name = "x", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 }
local w = World.new(zone)
local Plan, Config = w.load("HiddenRoomPlan"), w.load("Config")
local C = Config.HiddenRooms
local zones = {}
for i, room in Plan.List do
	table.insert(zones, { Id = room.Zone, Name = room.Zone, MinLevel = 0, Center = V3.new(i * 2000, i * 10, 0), HalfX = 900, HalfZ = 340 })
end

----------------------------------------------------------------------
-- Plan
----------------------------------------------------------------------
local tricks, ids, sum = {}, {}, 0
for _, room in Plan.List do
	check(not ids[room.Id], "id once: " .. room.Id)
	check(not tricks[room.Trick], "every room has a trick of its own: " .. room.Trick)
	ids[room.Id], tricks[room.Trick] = true, true
	check(C.CashMin[room.Zone], "cash for " .. room.Zone)
	sum += C.CashMin[room.Zone] or 0
	check(w.load("Config") and #room.Lines >= 5, room.Id .. ": enough jokes")
	for _, line in room.Lines do
		check(utf8.len(line) :: number <= 66, room.Id .. ": too long: " .. line)
		check(not string.find(string.lower(line), "secret", 1, true), "Secret is a rarity: " .. line)
	end
end
check(sum <= 100_000, "pocket money")
for _, def in Config.Achievements.List do
	if def.Id == "rooms_all" then
		check(def.Min == Plan.Total and string.find(def.Desc, tostring(Plan.Total)), "trophy asks for every room")
	end
end
for _, r in C.SetRewards do
	check(r.Kind == "Crate" and not Config.Crates[r.CrateId].RobuxProduct, "no Robux crate for free")
end
local s = {}
local jumps = 0
for _, y in { 3, 3.1, 4, 6, 9, 7, 3.2, 3, 5, 4, 3, 8, 3 } do
	if Plan.JumpStep(s, y) then jumps += 1 end
end
check(jumps == 2, "two jumps, a small hop does not count, got " .. jumps)

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
w.registry.MapService.GetZones = function() return zones end
local saves: any, pending, reports = {}, {}, 0
w.registry.DataService.Get = function(_, p) return saves[p] end
w.registry.DataService.QueuePush = function() end
w.registry.HomeService = { BusyReason = function(_, p) return p.busy end }
w.registry.NewsService = { Report = function() reports += 1 end }
w.registry.MissionService = { AddPending = function(_, p, _, reward) table.insert(pending, { p, reward }) return true end }
local service, Doors = w.hiddenRooms()
local map = w.inst("Folder", "Map", w.workspace)
local doors = w.inst("Folder", "HiddenRoomDoors", map)
local function centerOf(id)
	for _, z in zones do
		if z.Id == id then return z.Center end
	end
	return nil
end
local blocks = 0
Doors.Reserve(centerOf, function() blocks += 1 end)
check(blocks == (Plan.Total - 1) * 2, "ground taken everywhere but on the hub")
Doors.Build(centerOf, function() blocks += 1 end, doors)
check(blocks == Plan.Total * 2, "then on the hub")
service._freeSpot = function(at) return at end
service._build()
local lives = service._lives

local function newPlayer(name: string): any
	local p = w.player(name, V3.new(0, 500, 0), 100)
	p.Character:FindFirstChild("HumanoidRootPart").Anchored = false
	p.streams = 0
	rawset(p, "RequestStreamAroundAsync", function() p.streams += 1 if p.onStream then p.onStream() end end)
	saves[p] = {}
	return p
end
local function run(seconds: number, each: any?) w.run(service, seconds, each) end
local function sit(p, seat) p.Character:FindFirstChildOfClass("Humanoid").SeatPart = seat end
local function press(root, part: string, p)
	local at = root:FindFirstChild(part, true)
	check(at, "part " .. part)
	at:FindFirstChildOfClass("ProximityPrompt").Triggered:Fire(p)
end
local function entrance(id) return doors:FindFirstChild("Door_" .. id) end
local function doorAt(id) return lives[id].Door.Position + V3.new(0, 3, 0) end

local solve = {}
function solve.luck(p) press(entrance("luck"), "Lever", p) end
function solve.litter(p)
	p.Character:SetAttribute("Emote", "robot")
	run(2)
	check(not p:GetAttribute("InHiddenRoom"), "a short dance is not enough")
	run(1.5)
	p.Character:SetAttribute("Emote", nil)
end
function solve.staff(p)
	for _ = 1, 2 do press(entrance("staff"), "Knock", p) end
	run(Plan.Knock.Within + 1)
	press(entrance("staff"), "Knock", p)
	check(not p:GetAttribute("InHiddenRoom"), "slow knocking starts over")
	for _ = 1, 2 do press(entrance("staff"), "Knock", p) end
end
function solve.slumber(p)
	local seat = entrance("slumber"):FindFirstChild("CoffinSeat")
	check(seat, "coffin seat")
	sit(p, seat)
	run(Plan.Seat.Seconds + 0.5)
	sit(p, nil)
end
function solve.dentist(p)
	local base = doorAt("dentist")
	for i = 1, 3 do
		check(not p:GetAttribute("InHiddenRoom"), "not before the third jump")
		for _, y in { 0, 3, 6, 3, 0 } do
			w.move(p, base + V3.new(i, y, 0))
			run(0.1)
			if p:GetAttribute("InHiddenRoom") then return end
		end
	end
end
function solve.snowman(p)
	local d = entrance("snowman")
	for _, k in { 1, 3, 1, 2 } do press(d, "Bell" .. k, p) end
	check(not p:GetAttribute("InHiddenRoom"), "wrong order starts over")
	press(d, "Bell3", p)
end
function solve.cloud(p)
	run(6)
	w.move(p, w.at(p) + V3.new(1.5, 0, 0))
	run(6)
	check(not p:GetAttribute("InHiddenRoom"), "moving starts over")
	run(5)
end

----------------------------------------------------------------------
-- Every room: in, pay once, out
----------------------------------------------------------------------
local a = newPlayer("A")
local paid = 0
for i, room in Plan.List do
	local live = lives[room.Id]
	check(live, "built " .. room.Id)
	check(live.Model:FindFirstChild("ExitDoor"), room.Id .. " has a way out")
	check(live.Visitors, room.Id .. " has the visitor sign")
	-- the place where people land and the way to the door are clear of furniture
	for _, part in live.Model:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			local q = live.CFrame:PointToObjectSpace(part.CFrame.Position)
			local r = part.CFrame.Rotation
			local size = part.Size
			local hx = math.abs(r.RightVector.X) * size.X / 2 + math.abs(r.UpVector.X) * size.Y / 2 + math.abs(r.LookVector.X) * size.Z / 2
			local hz = math.abs(r.RightVector.Z) * size.X / 2 + math.abs(r.UpVector.Z) * size.Y / 2 + math.abs(r.LookVector.Z) * size.Z / 2
			local wall = part.Name == "Floor" or part.Name == "Ceiling" or part.Name == "Wall"
			check(wall or math.abs(q.X) > 8 + hx or math.abs(q.Z - 15) > 5 + hz, ("%s: %s in the way"):format(room.Id, tostring(part.Parent.Name)))
		end
	end
	w.move(a, doorAt(room.Id))
	run(0.2)
	check(not a:GetAttribute("InHiddenRoom"), room.Id .. " stays shut without the trick")
	solve[room.Id](a)
	check(a:GetAttribute("InHiddenRoom") == room.Id, "trick opens " .. room.Id)
	check(Plan.Inside(live.CFrame, w.at(a)), "stands inside " .. room.Id)
	paid += math.max(C.CashMin[room.Zone], 100 * C.CashSeconds)
	check(saves[a].HiddenRooms[room.Id] and w.cash[a] == paid, "paid once for " .. room.Id .. ", got " .. tostring(w.cash[a]))
	local root = a.Character:FindFirstChild("HumanoidRootPart")
	check(root.Anchored or room.Trick == "Still", "held until the floor is there")
	run(1)
	check(not root.Anchored, "let go")
	press(live.Model, "Toy", a)
	check(live.Model:GetAttribute("Poke") == 1, "button works")
	press(live.Model, "Toy", a)
	check(live.Model:GetAttribute("Poke") == 1, "button rests")
	run(2)
	-- through the wall: put back
	w.move(a, live.CFrame.Position + V3.new(40, -8, 0))
	run(0.1)
	check(Plan.Inside(live.CFrame, w.at(a)), "put back into " .. room.Id)
	press(live.Model, "ExitDoor", a)
	check(not a:GetAttribute("InHiddenRoom") and (w.at(a) - live.Out).Magnitude < 5, "out again")
	run(1)
	check(not root.Anchored and not a:GetAttribute("InHiddenRoom"), "free outside")
	check((#pending > 0) == (i == Plan.Total), "set prize only at the end")
end
check(#pending == #C.SetRewards and w.told(a, "ALL HIDDEN ROOMS"), "set prize")
check(reports == Plan.Total, "one headline per find")
check(a.streams == Plan.Total * 2, "streams before every teleport")

w.move(a, doorAt("luck"))
solve.luck(a)
check(a:GetAttribute("InHiddenRoom") == "luck" and w.cash[a] == paid, "second visit is free of charge and of cash")
-- a teleport (BASE) or a death ends the visit
w.move(a, V3.new(0, 5, 0))
run(0.2)
check(not a:GetAttribute("InHiddenRoom") and w.at(a).Y == 5, "BASE works")
w.move(a, doorAt("luck"))
solve.luck(a)
a.Character:FindFirstChildOfClass("Humanoid").Health = 0
run(0.2)
check(not a:GetAttribute("InHiddenRoom"), "dead = not in the room")
a.Character:FindFirstChildOfClass("Humanoid").Health = 100

----------------------------------------------------------------------
-- Who may not come in
----------------------------------------------------------------------
local b = newPlayer("B")
local function try(msg: string)
	w.clock += 10
	w.move(b, doorAt("luck"))
	solve.luck(b)
	check(not b:GetAttribute("InHiddenRoom") and w.at(b).Y < 100, msg)
end
b.carrying = true
try("no crates")
check(w.told(b, "hands are full"), "says why")
b.carrying = nil
b:SetAttribute("CarryingInfluencer", "x")
try("no stolen influencers")
b:SetAttribute("CarryingInfluencer", nil)
sit(b, w.inst("VehicleSeat", "DriveSeat"))
try("no cars")
sit(b, nil)
b.busy = "Finish the tower fight first!"
try("no other games")
b.busy = nil
b.Character:SetAttribute("InDomainClash", true)
try("no clash")
b.Character:SetAttribute("InDomainClash", nil)
b.onStream = function() b.carrying = true end
try("picked something up during the fade")
check(w.fired[#w.fired][3] == "Stay", "the screen comes back")
b.onStream, b.carrying = nil, nil
b.onStream = function() b.Character:FindFirstChildOfClass("Humanoid").Health = 0 end
try("died during the fade")
b.onStream = nil
b.Character:FindFirstChildOfClass("Humanoid").Health = 100
w.move(b, doorAt("luck"))
solve.luck(b)
check(b:GetAttribute("InHiddenRoom") == "luck", "and now it works")
check(lives.luck.Visitors.Text:find("4"), "visitor counter, got " .. lives.luck.Visitors.Text)

-- dev console walks through the missing ones and starts over
check(string.find(service.DevNext(b), "litter"), "next missing room")
for _, room in Plan.List do saves[b].HiddenRooms[room.Id] = true end
check(string.find(service.DevNext(b), "starting over") and Plan.Count(saves[b].HiddenRooms) == 0, "start over")
w.kick(b)
run(5)
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "hidden_rooms_test: OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
