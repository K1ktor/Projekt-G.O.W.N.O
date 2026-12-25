-- VIP yacht: timetable, flight path, loot balance and whole trips on mocked Roblox APIs.
-- Run from the repo root with Lune: `lune run tests/vip_ferry_test`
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
local function inst(class: string): any
	local o: any = { ClassName = class, attrs = {}, kids = {}, Triggered = signal() }
	function o:SetAttribute(k, v) self.attrs[k] = v end
	function o:GetAttribute(k) return self.attrs[k] end
	function o:IsA(c) return c == class or (c == "BasePart" and class == "Part") end
	function o:Destroy() self.Parent = nil; self.dead = true end
	function o:FindFirstChild(n) return self.kids[n] end
	function o:FindFirstChildOfClass(n) return self.kids[n] end
	return setmetatable(o, { __index = function(t, k) return if k == "Position" and rawget(t, "CFrame") then t.CFrame.Position else nil end })
end
local players: any = { list = {}, PlayerRemoving = signal() }
function players:GetPlayers() return table.clone(self.list) end
local prompts: { [string]: any } = {}
local workspaceMock: any = inst("Workspace")
function workspaceMock:GetServerTimeNow() return clock end

local toasts: { [any]: { string } } = {}
local remotes = { Event = function()
	return { FireClient = function(_, p, text) toasts[p] = toasts[p] or {}; table.insert(toasts[p], text) end }
end }
local registry: any = {}
local cache: any = {}
local env: any
local delayed: { any } = {}
local function load(name: any): any
	if name == "Registry" then return registry end
	if name == "Remotes" then return remotes end
	if name == "Sounds" then return { PlayAt = function() end } end
	if name == "VipYacht" then return function() return inst("Model") end end
	if cache[name] == nil then
		cache[name] = luau.load(fs.readFile("src/shared/" .. name .. ".luau"), { debugName = name, environment = env, injectGlobals = true })()
	end
	return cache[name]
end
-- script.Parent.Parent.X / ReplicatedStorage.Shared.X -> "X"
local function path(): any
	return setmetatable({}, { __index = function(_, k)
		if k == "Parent" or k == "Shared" or k == "IslandDecor" then return path() end
		return k
	end })
end
-- Lune's CFrame.lookAt differs from Roblox, so build it from vectors
local cframe = setmetatable({ lookAt = function(p, q)
	local l = (q - p).Unit
	local r = l:Cross(V3.new(0, 1, 0)).Unit
	return CF.fromMatrix(p, r, r:Cross(l), -l)
end }, { __index = CF })
env = {
	Color3 = roblox.Color3, Vector3 = V3, Vector2 = roblox.Vector2, CFrame = cframe, Enum = roblox.Enum,
	Random = { new = function() return { NextNumber = function() return math.random() end, NextInteger = function(_, a, b) return math.random(a, b) end } end },
	script = path(), require = load, workspace = workspaceMock,
	game = { GetService = function(_, n) return if n == "Players" then players elseif n == "Workspace" then workspaceMock else path() end },
	Instance = { new = function(c)
		local o = inst(c)
		if c == "ProximityPrompt" then table.insert(prompts, o) end
		return o
	end },
	task = { spawn = function(f, ...) f(...) end, delay = function(s, f) table.insert(delayed, { At = clock + s, Run = f }) end, wait = function() end },
	os = setmetatable({ clock = function() return clock end }, { __index = os }),
	typeof = function(v) return if type(v) == "table" and v.ClassName then "Instance" else typeof(v) end,
	warn = function(...) failed += 1; print("WARN", ...) end,
}
local Config = load("Config")
local Plan = load("VipFerryPlan")
local V, T = Config.VipFerry, Config.VipFerry.Times
local CYCLE = Plan.CycleSeconds(T)

----------------------------------------------------------------------
-- Timetable and path
----------------------------------------------------------------------
check(Plan.At(0, T) == "HubDock" and Plan.At(T.HubDock + 1, T) == "Out" and Plan.At(CYCLE - 1, T) == "Back", "phase order")
check(math.abs(Plan.Until("HubDock", T.HubDock, T) - (CYCLE - T.HubDock)) < 1e-6, "wait for the next hub stop")
check(Plan.Until("IslandDock", 0, T) == T.HubDock + T.Fly, "wait for the island stop")

local HUB_EDGE, ISLAND_EDGE = V3.new(390, 0, 340), V3.new(390, 70, 850)
local hub, island = Plan.Dock(HUB_EDGE, V3.new(0, 0, 1)), Plan.Dock(ISLAND_EDGE, V3.new(0, 0, -1))
local function portSide(dock, edge): number -- yacht-space x of the pier: must be negative (gangway side)
	return dock:PointToObjectSpace(edge).X
end
check(portSide(hub, HUB_EDGE) < -30 and portSide(island, ISLAND_EDGE) < -30, "pier must be on the port side at both ends")
local last, lastLook = nil, nil
local top = 0
for i = 0, math.floor(CYCLE * 30) do
	local cf = Plan.BoatCFrame(hub, island, i / 30, T)
	if last then
		local speed = (cf.Position - last).Magnitude * 30
		top = math.max(top, speed)
		check(speed < 140, ("yacht jumps at t=%.1f (%.0f studs/s)"):format(i / 30, speed))
		check(cf.LookVector:Dot(lastLook) > 0.985, ("yacht snaps around at t=%.1f"):format(i / 30))
	end
	last, lastLook = cf.Position, cf.LookVector
end
print(("cycle %d s, top speed %.0f studs/s"):format(CYCLE, top))

----------------------------------------------------------------------
-- Balance: VIP loot is better than every island you can enter for free, and the fare is a fair share of it
----------------------------------------------------------------------
-- average income of one drop, mutations included
local function value(crateId: string): number
	local crate = Config.Crates[crateId]
	local sum, weight = 0, 0
	for rarity, w in crate.Odds do
		local pool = Config.CratePool(crateId, rarity)
		local avg = 0
		for _, inf in pool do avg += inf.Income / #pool end
		sum += w * avg
		weight += w
	end
	local m, mw = 0, 0
	for _, mut in Config.Mutations do
		local w = if mut.Name == "Normal" then (if crate.NoNormalMutation then 0 else mut.Weight) else mut.Weight * (crate.MutationBoost or 1)
		m += w * mut.Mult
		mw += w
	end
	return sum / weight * m / mw
end
local function average(weights, f): number
	local sum, total = 0, 0
	for id, w in weights do
		sum += w * f(id)
		total += w
	end
	return sum / total
end
local function shopPrice(id: string): number
	return if id == "vip" then Config.Crates.void.Price else Config.Crates[id].Price
end
check(value("vip") > 0.8 * value("void") and value("vip") < 1.3 * value("void"), ("VIP Crate (%.0f) should be worth about a Void (%.0f)"):format(value("vip"), value("void")))
local ZONE_LEVEL = { hub = 0, desert = 10, boo = 12, jungle = 15, frost = 20, swamp = 24, candy = 28, lava = 35, underburn = 42, cloud = 50, moon = 60 }
local CRATES = 3 -- what an average elevator ride brings home (vip_hotel_test)
for i, tier in V.Tiers do
	local best = 0
	for zoneId, weights in Config.BiomeCrates do
		check(ZONE_LEVEL[zoneId], "unknown zone " .. zoneId)
		if ZONE_LEVEL[zoneId] <= tier.Level then best = math.max(best, average(weights, value)) end
	end
	local mine, price = average(tier.Crates, value), average(tier.Crates, shopPrice) * CRATES
	print(("%-19s %.2fx the best free island, fare $%s = %.0f%% of the shop price"):format(tier.Name, mine / best, tostring(tier.Fare), tier.Fare / price * 100))
	check(mine > best * 1.15, tier.Name .. " loot is not better than the free islands")
	check(tier.Fare > price * 0.05 and tier.Fare < price * 0.2, tier.Name .. " fare out of range")
	check(value(tier.Jackpot) > mine, tier.Name .. " jackpot is not better than its normal crates")
	for id in tier.Crates do
		local c = Config.Crates[id]
		check(not c.RobuxProduct and (c.RequiresRebirths or 0) <= (tier.Rebirths or 0), tier.Name .. " may not contain " .. id)
	end
	check((Config.Crates[tier.Jackpot].RequiresRebirths or 0) <= (tier.Rebirths or 0), tier.Name .. " jackpot is gated")
	if i > 1 then check(tier.Fare > V.Tiers[i - 1].Fare, "fares must rise") end
end
check(Plan.Fare({ Fare = 6000 }, 0, 120, V.FareMaxMult) == 6000 and Plan.Fare({ Fare = 60_000 }, 1234, 120, V.FareMaxMult) == 150_000, "fare rounding")
check(Plan.Fare({ Fare = 6000 }, 1e9, 120, V.FareMaxMult) == 6000 * V.FareMaxMult, "a rich player's fare is capped")

----------------------------------------------------------------------
-- Whole trips
----------------------------------------------------------------------
local delivered: { [any]: { string } } = {}
local room = 30
local busy: string? = nil
registry.MapService = {
	GetVipInfo = function() return { HubEdge = HUB_EDGE, IslandEdge = ISLAND_EDGE } end,
	GetZones = function() return { { Id = "vip", Center = V3.new(390, 70, 1000), HalfX = 170, HalfZ = 150 } } end,
}
registry.DataService = {
	Removing = signal(),
	Get = function(p) return p.Data end,
	SpendCash = function(p, n)
		if p.Data.Cash < n then return false end
		p.Data.Cash -= n
		return true
	end,
	AddCash = function(p, n) p.Data.Cash += n end,
	QueuePush = function() end,
}
registry.InfluencerService = { GetIncomePerSecond = function() return 0 end }
registry.HomeService = { BusyReason = function() return busy end }
registry.ViralRunService = {
	PendingRoom = function() return room end,
	SendHome = function(p, _, ids)
		delivered[p] = delivered[p] or {}
		for _, id in ids do table.insert(delivered[p], id) end
		return 0
	end,
}
registry.RewardService = { GetTutorialStep = function() return "step" end }

local function spawnChar(p: any, pos)
	local char, hum, root = inst("Model"), inst("Humanoid"), inst("Part")
	hum.Health, hum.RigType, hum.HipHeight = 100, roblox.Enum.HumanoidRigType.R15, 2
	root.Size, root.CFrame, root.Anchored = V3.new(2, 2, 1), CF.new(pos), false
	char.kids = { Humanoid = hum, HumanoidRootPart = root }
	char.Parent = workspaceMock
	function char:PivotTo(cf) root.CFrame = cf end
	p.Character = char
end
local function join(name: string, cash: number, level: number): any
	local p = inst("Player")
	p.DisplayName, p.Data, p.Parent = name, { Cash = cash }, players
	p:SetAttribute("Level", level)
	function p:RequestStreamAroundAsync() end
	spawnChar(p, V3.new(390, 4, 360))
	table.insert(players.list, p)
	return p
end
local function rootOf(p: any): any return p.Character.kids.HumanoidRootPart end
local function warp(p: any, pos) rootOf(p).CFrame = CF.new(pos) end

local map = inst("Folder")
map.kids.HotelDesk = inst("Part")
workspaceMock.kids.Map, workspaceMock.Map = map, map
local S = luau.load(fs.readFile("src/server/Services/VipFerryService.luau"), { debugName = "VipFerryService", environment = env, injectGlobals = true })()
S:Init()
local start = clock
local function advance(seconds: number)
	local stop = clock + seconds
	while clock < stop - 1e-6 do
		clock += 0.2
		for i = #delayed, 1, -1 do
			if delayed[i].At <= clock then table.remove(delayed, i).Run() end
		end
		S._step()
	end
end
local function goTo(phase: string, into: number)
	advance(0.2)
	advance(Plan.Until(phase, clock - start, T) + into)
end
local function press(pier: string, p: any)
	for _, pr in prompts do
		if pr:GetAttribute("Pier") == pier then pr.Triggered:Fire(p) end
	end
end
local ISLAND_PIER = V3.new(390, 74, 836)

local ann = join("Ann", 20_000_000, 50)
local bob = join("Bob", 7_000, 1)
advance(1)
check(ann:GetAttribute("VipFare") == 12_000_000 and bob:GetAttribute("VipFare") == 6_000, "fare per class")
press("Hub", ann)
press("Hub", bob)
press("Hub", bob) -- a second press must not charge again
check(ann.Data.Cash == 8_000_000 and bob.Data.Cash == 1_000, "fare is paid exactly once")
check(rootOf(ann).Anchored and ann:GetAttribute("FerrySpot") ~= bob:GetAttribute("FerrySpot"), "both riders stand on their own spot")
goTo("Out", 9)
check(rootOf(ann).Position.Y > 10 and rootOf(ann).Position.Z > 450, "riders fly along on the server too")
local late = join("Late", 1e9, 50)
press("Hub", late)
check(late:GetAttribute("VipTrip") == nil and late.Data.Cash == 1e9, "no boarding while the yacht is away")
goTo("IslandDock", 2)
check(ann:GetAttribute("VipTrip") == "Island" and not rootOf(ann).Anchored and ann:GetAttribute("OnFerry") == nil, "riders are free on the island")
check((rootOf(ann).Position - ISLAND_PIER).Magnitude < 20, "riders arrive on the pier")

-- the ticket holds one elevator ride of the class it was bought for
check(ann:GetAttribute("VipRide") and S.HasRide(ann) and S.OnTrip(ann), "the ticket covers a ride")
local function desk(p: any)
	for _, pr in prompts do
		if pr.Name == "HotelRidePrompt" then pr.Triggered:Fire(p) end
	end
end
desk(ann)
check(ann.Data.Cash == 8_000_000, "nobody pays for a second ride while they have one")
check(S.UseRide(ann) == V.Tiers[5] and not ann:GetAttribute("VipRide") and not S.HasRide(ann) and S.UseRide(ann) == nil, "a ride is used once")
desk(ann)
check(ann.Data.Cash == 8_000_000 and not S.HasRide(ann), "too poor for another ride")
ann.Data.Cash = 20_000_000
desk(ann)
check(ann.Data.Cash == 8_000_000 and S.HasRide(ann), "another ride at the front desk costs the fare")
S.UseRide(ann)
S.SendCrates(ann, ann.Data, { S.RollCrate(V.Tiers[5]), "vip" })
check(#delivered[ann] == 2 and V.Tiers[5].Crates[delivered[ann][1]] ~= nil, "crates go home")

-- a fall costs nothing, but nobody is pulled out of the hotel
warp(ann, V3.new(200, 40, 1000))
advance(0.2)
check((rootOf(ann).Position - ISLAND_PIER).Magnitude < 5, "falling puts you back on the pier")
ann:SetAttribute("InHotel", true)
warp(ann, V3.new(390, 157, 1080))
advance(2)
check(rootOf(ann).Position.Y > 150, "the ferry leaves people in the hotel alone")
ann:SetAttribute("InHotel", nil)
warp(ann, ISLAND_PIER)

-- Ann boards by hand, Bob misses the yacht and takes the next one
press("Island", ann)
check(ann:GetAttribute("VipTrip") == "Back" and S.HomeRefusal(ann) ~= nil and S.HomeRefusal(bob) == nil, "free ride home; BASE only from the island")
warp(bob, V3.new(390, 73, 1000))
goTo("Back", 1)
check(bob:GetAttribute("VipTrip") == "Island", "Bob missed the yacht")
goTo("HubDock", 1)
check(ann:GetAttribute("VipTrip") == nil and (rootOf(ann).Position - V3.new(390, 4, 354)).Magnitude < 15 and not rootOf(ann).Anchored, "back on the hub pier")
late.Data.Cash = 1e9
press("Hub", late)
goTo("IslandDock", 2)
check(S.HasRide(bob), "Bob keeps his ride")
warp(bob, ISLAND_PIER)
late.Character.kids.Humanoid.Health = 0
advance(0.4)
check(late:GetAttribute("VipTrip") == nil and late:GetAttribute("VipRide"), "dying ends the trip, the unused ride stays")
spawnChar(late, V3.new(390, 4, 360))
goTo("Back", 1)
check(bob:GetAttribute("VipTrip") == "Back", "whoever stands on the pier is taken along")
goTo("HubDock", 1)
local before = late.Data.Cash
press("Hub", late)
check(late:GetAttribute("VipTrip") == "Out" and late.Data.Cash == before, "an unused ride flies for free")
goTo("IslandDock", 2)
warp(late, V3.new(0, 4, 0))
advance(0.4)
check(late:GetAttribute("VipTrip") == nil, "BASE from the island ends the trip")
S.UseRide(late)

-- trespasser without a ticket
warp(ann, V3.new(390, 74, 1000))
advance(0.4)
check(rootOf(ann).Position.Z < 400, "no ticket, no island")

-- refusals never cost money
goTo("HubDock", 1)
local cat = join("Cat", 5_000, 1)
advance(4)
press("Hub", cat)
check(cat.Data.Cash == 5_000 and cat:GetAttribute("VipTrip") == nil, "too poor")
cat.Data.Cash = 1e6
busy = "Busy!"
press("Hub", cat)
busy = nil
room = 2
press("Hub", cat)
room = 30
cat:SetAttribute("CarryingInfluencer", "x")
press("Hub", cat)
cat:SetAttribute("CarryingInfluencer", nil)
check(cat.Data.Cash == 1e6 and cat:GetAttribute("VipTrip") == nil, "refused without paying")

-- leaving the game with an unused ride pays it back, once
press("Hub", cat)
check(cat.Data.Cash == 1e6 - 6_000, "Cat paid")
registry.DataService.Removing:Fire(cat, cat.Data)
registry.DataService.Removing:Fire(cat, cat.Data)
table.remove(players.list, table.find(players.list, cat))
check(cat.Data.Cash == 1e6, "an unused ride is refunded, got " .. cat.Data.Cash)

print(if failed == 0 then "OK" else failed .. " FAILED")
process.exit(if failed == 0 then 0 else 1)
