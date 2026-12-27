-- Shared base (crew). Run from the repo root: `lune run tests/coop_test`
-- Runs the real CoopService on fake players: joining, limits, one crew per person, leaving, kicks while
-- away, coming back, the partner's cut, theft protection. Then the real "who pays" code of PlotService,
-- the real loot code of StealService, and the Crew Stage must fit a fully built base.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
	end
	print((if ok then "ok   " else "FAIL ") .. msg)
end
local function read(path: string): string
	return (string.gsub(fs.readFile(path), "\r\n", "\n"))
end
local function noop() end

local cache = {}
local function load(name: string): any
	if cache[name] == nil then
		cache[name] = luau.load(read("src/shared/" .. name .. ".luau"), { debugName = name, injectGlobals = true, environment = {
			Color3 = roblox.Color3, Vector3 = roblox.Vector3, Enum = roblox.Enum, CFrame = roblox.CFrame,
			script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) },
			require = load, task = { spawn = function(f, ...) f(...) end },
		} })()
	end
	return cache[name]
end
local Config, Signal = load("Config"), load("Signal")
local C = Config.Coop

----------------------------------------------------------------------
-- Fake server
----------------------------------------------------------------------
local clock = 1000
local online: { any } = {}
local saves: { [number]: any } = {}
local income: { [number]: number } = {}
local stage: { [any]: boolean } = {}
local spot: { [any]: any } = {} -- player -> whose plot they stand in
local removing, action = nil, nil
local sent: { any } = {}
local Players: any
Players = {
	GetPlayers = function() return table.clone(online) end,
	GetPlayerByUserId = function(_, id)
		for _, p in online do
			if p.UserId == id then return p end
		end
		return nil
	end,
	PlayerRemoving = { Connect = function(_, fn) removing = fn end },
}
local locked = {}
local Plot = {
	PlotAssigned = Signal.new(),
	SetCrewStage = function(p, on) stage[p] = on or nil end,
	GetPlot = function(p) return p end,
	GetCrewPlaces = function(p, seat) return { Folder = p, CFrames = { seat, seat + 10 } } end,
	IsInPlot = function(owner, pos) return pos == owner end,
	IsLocked = function(p) return locked[p] == true end,
	ToggleLock = function(p) locked[p] = not locked[p] end,
}
local Registry = {
	PlotService = Plot,
	DataService = { Get = function(p) return saves[p.UserId] end, QueuePush = noop },
	InfluencerService = { RefreshPlot = noop, GetIncomePerSecond = function(p) return income[p.UserId] or 0 end },
	LevelService = { AddXP = noop },
}
local modules = { Registry = Registry, Config = Config, Remotes = { Event = function(name)
	return {
		OnServerEvent = { Connect = function(_, fn) action = fn end },
		FireClient = function(_, p, ...) table.insert(sent, { name, p, ... }) end,
	}
end } }
local names = setmetatable({}, { __index = function(_, k) return k end })
local loop: thread? = nil
local Coop = luau.load(read("src/server/Services/CoopService.luau"), { debugName = "CoopService", injectGlobals = true, environment = {
	game = { GetService = function(_, n) return if n == "Players" then Players else { Shared = names } end },
	script = { Parent = { Parent = names } },
	require = function(n) return modules[n] end,
	Color3 = roblox.Color3,
	os = { clock = function() return clock end },
	task = { spawn = function(f, ...) f(...) end, wait = function() return coroutine.yield() end },
	warn = function(...) failed += 1 print("WARN", ...) end,
} })()
Registry.CoopService = Coop

local function join(id: number, name: string): any
	local attrs = {}
	local p = { UserId = id, Name = name, DisplayName = name, Parent = Players }
	p.SetAttribute = function(_, k, v) attrs[k] = v end
	p.GetAttribute = function(_, k) return attrs[k] end
	p.Character = { FindFirstChild = function() return { Position = spot[p] or p } end }
	saves[id] = saves[id] or { Influencers = { ["i" .. id] = { Uid = "i" .. id } }, Cash = 1000 }
	table.insert(online, p)
	Plot.PlotAssigned:Fire(p)
	return p
end
local function quit(p: any)
	removing(p)
	table.remove(online, table.find(online, p))
	p.Parent = nil
end
local function run(seconds: number)
	for _ = 1, seconds * 2 do
		clock += 0.5
		assert(coroutine.resume(loop :: thread))
	end
end
local function act(p: any, ...)
	clock += 1.1
	action(p, ...)
end
local function together(host: any, p: any)
	clock += C.InviteCooldown
	act(host, "Invite", p.UserId)
	act(p, "Respond", host.UserId, true)
end

Coop:Init()
loop = coroutine.create(function() Coop:Start() end)
assert(coroutine.resume(loop))

----------------------------------------------------------------------
-- Crew life
----------------------------------------------------------------------
local ann, bob, cat, dan, eve = join(1, "Ann"), join(2, "Bob"), join(3, "Cat"), join(4, "Dan"), join(5, "Eve")
local before = saves[2].Influencers.i2

act(bob, "Respond", 1, true)
check(Coop.GetHost(bob) == nil, "nobody joins without an invite")
act(ann, "Invite", 2)
clock += C.InviteTimeout + 1
act(bob, "Respond", 1, true)
check(Coop.GetHost(bob) == nil, "an expired invite doesn't work")
together(ann, bob)
check(Coop.GetHost(bob) == ann and Coop:GetPartners(ann)[1] == bob and stage[ann], "invite + accept starts the crew")
check(saves[1].Coop.Members["2"] and saves[2].Coop.Host == 1, "both saves know about it")
check(Coop.GetGuestSlots(bob) == C.GuestSlots and Coop.GetGuestSlots(ann) == 0, "guest slots only for the crew mate")
check(ann:GetAttribute("CrewId") == 1 and bob:GetAttribute("CrewId") == 1, "CrewId on both")
together(cat, bob)
check(Coop.GetHost(bob) == ann, "one crew per person")
together(bob, cat)
check(Coop.GetHost(cat) == nil, "a crew mate can't start a second crew")
together(cat, ann)
check(Coop.GetHost(ann) == nil, "a host can't join someone else")
together(ann, cat)
together(ann, dan)
together(ann, eve)
check(#Coop.GetPartners(ann) == C.MaxPartners and Coop.GetHost(eve) == nil, "crew size limit")
check(Coop.AreCrew(bob, cat) and not Coop.AreCrew(bob, eve) and not Coop.AreCrew(bob, bob), "crew mates know each other")
check(math.abs(Coop.GetHostBonus(ann) - 3 * C.HostBonus) < 1e-9 and Coop.GetHostBonus(bob) == 0, "host bonus per friend")
local seats = {}
for _, p in { bob, cat, dan } do
	seats[Coop.GetGuestStage(p).CFrames[1]] = true
end
check(seats[1] and seats[2] and seats[3], "everybody has their own places on the stage")

income[1], income[2] = 1000, 500
check(Coop.GetCut(bob) == 1000 * C.PartnerCut, "cut of the base's income")
income[1] = 1e9
check(Coop.GetCut(bob) == 500 * C.CutMaxOwn, "a rich host doesn't let a new player skip the game")
income[2] = 0
check(Coop.GetCut(bob) == C.CutMin and Coop.GetCut(ann) == 0, "minimum cut, none for the host")

act(bob, "Lock")
check(not locked[ann], "can't lock from outside")
spot[bob] = ann
act(bob, "Lock")
check(locked[ann], "crew mate locks the shared base from inside")
act(bob, "Lock")
check(locked[ann], "crew mate can't unlock it")
run(1)
check(bob:GetAttribute("AtCrewBase") == true and cat:GetAttribute("AtCrewBase") == nil, "AtCrewBase")

----------------------------------------------------------------------
-- Splitting up, meeting again
----------------------------------------------------------------------
act(cat, "Leave")
check(Coop.GetHost(cat) == nil and saves[1].Coop.Members["3"] == nil and saves[3].Coop.Host == 0, "leaving clears both saves")
check(Coop.AreProtected(1, 3) and not Coop.AreProtected(3, 5), "no stealing right after a split")
run(C.LeaveProtection + 1)
check(not Coop.AreProtected(1, 3), "protection ends")
check(Coop.AreProtected(1, 2) and Coop.AreProtected(2, 4), "no stealing inside a crew")

quit(ann)
check(Coop.GetHost(bob) == nil and Coop.GetGuestSlots(bob) == 0 and Coop.GetCut(bob) == 0 and bob:GetAttribute("CrewId") == nil, "host leaves: extras off")
check(saves[2].Coop.Host == 1 and saves[1].Coop.Members["2"], "but the crew is remembered")
ann = join(1, "Ann")
run(3)
check(Coop.GetHost(bob) == nil, "waits for offline earnings first")
run(5)
check(Coop.GetHost(bob) == ann and Coop.GetHost(dan) == ann, "crew is back when they meet")

quit(dan)
act(ann, "Kick", 4)
dan = join(4, "Dan")
run(8)
check(Coop.GetHost(dan) == nil and saves[4].Coop.Host == 0, "kicked while away: doesn't come back")

quit(ann)
act(bob, "Leave")
check(saves[2].Coop.Host == 0, "can leave while the host is away")
ann = join(1, "Ann")
run(8)
check(saves[1].Coop.Members["2"] == nil and #Coop.GetPartners(ann) == 0 and not stage[ann], "the host's list is cleaned up")
check(saves[2].Influencers.i2 == before and next(saves[1].Influencers) == "i1", "influencers never changed hands")
check(Coop.GetSnapshot(ann).HostId == 0 and #Coop.GetSnapshot(ann).Members == 0, "snapshot")

----------------------------------------------------------------------
-- Buying: the crew mate pays, the base stays the host's
----------------------------------------------------------------------
together(ann, bob)
local plotSrc = read("src/server/Services/PlotService.luau")
local function cut(src: string, from: string, to: string): string
	local a = assert(string.find(src, from, 1, true), "not found: " .. from)
	local b = assert(string.find(src, to, a, true), "not found: " .. to)
	return string.sub(src, a, b - 1)
end
local BasePlan = load("BasePlan")
local step = BasePlan.Offered({ Base = {} })[1]
saves[1].Base, saves[1].Buildings, saves[1].Cash = {}, {}, 5
saves[2].Base, saves[2].Buildings, saves[2].Cash = {}, {}, step.Price + 7
local state: any = { Player = ann, BuyBusy = false, LastNeedMsg = 0, Info = {}, Circles = {} }
local tryBuy = luau.load("local tryBuy\n" .. cut(plotSrc, "local MILESTONES", "-- Spawning") .. "\nreturn tryBuy", { debugName = "tryBuy", injectGlobals = true, environment = {
	BasePlan = BasePlan, Config = Config, BaseBuilder = { CompositeOf = {}, Composites = {} }, states = { [ann] = state },
	RISE_TIME = 0, COL_BAD = 0, COL_OK = 0, COL_INFO = 0, COL_GOLD = 0, os = os,
	getData = function(p) return saves[p.UserId] end,
	call = function(name, fn, ...)
		if fn == "SpendCash" then
			local p, n = ...
			local d = saves[p.UserId]
			if d.Cash < n then return true, false end
			d.Cash -= n
			return true, true
		end
		local s = Registry[name]
		if s and s[fn] then return true, s[fn](...) end
		return false, nil
	end,
	notify = noop, push = noop, destroyCircle = noop, buildLayer = noop, buildComposite = noop, refreshSlots = noop,
	updateUnboxPads = noop, applySpeedAndJump = noop, refreshCircles = noop, task = { delay = noop }, PlotService = {}, Remotes = { Event = noop },
} })()
tryBuy(state, step.Id)
check(saves[1].Base[step.Id] == nil and saves[1].Cash == 5, "the host can't afford it")
tryBuy(state, step.Id, bob)
check(saves[1].Base[step.Id] == step.Level and saves[1].Cash == 5, "crew mate builds in the host's base")
check(saves[2].Cash == 7 and next(saves[2].Base) == nil, "and pays the price once")
check(saves[1].Coop.Members["2"].Paid == step.Price, "the host sees who paid")

----------------------------------------------------------------------
-- Loot: a crew mate who stops a thief must not end up with the host's influencer
----------------------------------------------------------------------
local stealSrc = read("src/server/Services/StealService.luau")
local returned, dropped, added = 0, 0, 0
local ground: any = {} -- loot lying on the ground
-- one piece of the real file, in the real order: a helper defined below its first use must fail here
local settle, deliverItem, claimPickup = luau.load(cut(stealSrc, "-- crew mates (and", "local function deliver(") .. "\nreturn settle, deliverItem, claimPickup", { debugName = "loot", injectGlobals = true, environment = {
	svcCall = function(_, fn, ...)
		if fn == "AreProtected" then return true, Coop.AreProtected(...) end
		if fn == "AddRecord" then added += 1 return true, true end
		return true, nil
	end,
	returnToOwner = function() returned += 1 end, spawnPickup = function() dropped += 1 end, isOnline = function() return true end,
	finalizeLoss = noop, getInfo = function() return "", nil end, notify = noop, GREEN = 0, LOOT_LIFETIME = 30, Config = Config,
	pickups = ground, removePickup = function(uid) ground[uid] = nil end, getHumanoid = function() return { Health = 100 }, {} end,
	isKnocked = function() return false end, carried = {}, pushData = noop, displayName = function() return "" end, ORANGE = 0,
	cargoSince = {},
} } :: any)()
local item = { Record = { Uid = "x" }, OwnerUserId = 1 }
settle({ item }, bob, {})
check(returned == 1 and dropped == 0, "thief stopped by a crew mate: influencer goes home")
settle({ item }, eve, {})
check(dropped == 1, "a stranger still gets the loot")
check(deliverItem(bob, item) == false and returned == 2 and added == 0, "loot grabbed before joining goes home too")
check(deliverItem(eve, item) == true and added == 1, "normal stealing works as before")
ground.x = { Item = item, Killer = eve }
claimPickup("x", eve)
check(added == 2 and ground.x == nil, "a stranger picks the loot up and keeps it")
ground.x = { Item = item, Killer = bob }
claimPickup("x", bob)
check(added == 2 and returned == 3 and ground.x == nil, "loot picked up after joining the crew goes home")

----------------------------------------------------------------------
-- Crew Stage: inside the plot, on free ground, also when everything is built
----------------------------------------------------------------------
local env: any = {}
for k, v in roblox :: any do
	env[k] = v
end
env.game = { GetService = function() return { Shared = { BasePlan = "BasePlan", WorldText = "WorldText" } } end }
local WorldText = load("WorldText")
env.require = function(name) return if name == "WorldText" then WorldText else BasePlan end
local BaseBuilder = luau.load(read("src/server/BaseBuilder.luau"), { debugName = "BaseBuilder", environment = env })()
local all = {}
for _, u in BasePlan.Upgrades do
	all[u.Id] = u.Max
end
local X0, X1, Z0, Z1 = 31.2, 44.8, -26.2, -17.2
assert(string.find(plotSrc, "local CREW_X, CREW_Z = 38, -21.7", 1, true), "Crew Stage moved, update this test")
local hits = {}
local function scan(model: any, id: string)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local s, r, u, l = d.Size / 2, d.CFrame.RightVector, d.CFrame.UpVector, d.CFrame.LookVector
			local ex = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
			local ey = math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z
			local ez = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
			local p = d.CFrame.Position
			if p.Y + ey > 0.4 and p.Y - ey < 11 and p.X + ex > X0 and p.X - ex < X1 and p.Z + ez > Z0 and p.Z - ez < Z1 then
				hits[id .. "/" .. d.Name] = true
			end
		end
	end
end
for _, u in BasePlan.Upgrades do
	if not BaseBuilder.IsComposite(u.Id) then
		for lvl = 1, u.Max do
			scan(BaseBuilder.BuildLevel(u.Id, lvl, roblox.CFrame.new(), all, "Ann").Model, u.Id)
		end
	end
end
for _, key in BaseBuilder.Composites do
	local ok, built = pcall(BaseBuilder.BuildComposite, key, roblox.CFrame.new(), all, "Ann")
	check(ok, "composite " .. key .. (if ok then "" else ": " .. tostring(built)))
	if ok then
		scan(if typeof(built) == "Instance" then built else built.Model, key)
	end
end
for id, st in BasePlan.Stations do
	local x, z, r = st.X * BasePlan.Scale, st.Z * BasePlan.Scale, 2.2 * BasePlan.Scale
	if x + r > X0 and x - r < X1 and z + r > Z0 and z - r < Z1 then
		hits["circle " .. id] = true
	end
end
for id in hits do
	print("     in the way: " .. id)
end
check(next(hits) == nil, "Crew Stage stands on free ground")

process.exit(if failed > 0 then 1 else 0)
