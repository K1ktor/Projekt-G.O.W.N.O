-- Hidden trophies: every one can be earned by its deed (and not by almost doing it), rewards, prizes, dev reset, on a
-- fake Roblox. Run from the repo root with Lune: `lune run tests/hidden_trophies_test`
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Game = require("./lib/island_game")
local V3 = roblox.Vector3

local failed = 0
local function check(ok: any, msg: string)
	if not ok then
		failed += 1
		print("FAIL " .. msg)
	end
end

local w = Game.new({ Id = "hub", Name = "Creator Island", MinLevel = 0, Center = V3.new(0, 0, 0), HalfX = 900, HalfZ = 340 })
local Config, Trophies = w.load("Config"), w.load("HiddenTrophies")
local Emotes = w.load("Emotes")
local C = Config.HiddenTrophies
check(Emotes.ById.wave and Emotes.ById.laugh and Emotes.ById.robot, "emotes used by the rules")
for _, id in { "throne", "cart", "saucer", "duck" } do check(Config.Vehicles[id], "car " .. id) end
check(w.load("CloudFishing").ById.flipflop, "the flip-flop bites")
local market = string.match(fs.readFile("src/server/Services/MapService.luau"), "local MARKET_CENTER = Vector3.new%(([^)]+)%)")
check(string.find(fs.readFile("src/server/Services/HiddenTrophyService.luau"), "local MARKET = Vector3.new(" .. tostring(market) .. ")", 1, true), "the market is where the map puts it")

----------------------------------------------------------------------
-- List
----------------------------------------------------------------------
local seen = {}
for _, d in Trophies.List do
	check(not seen[d.Id] and not seen[d.Name] and not seen[d.Hint], "unique " .. d.Id)
	seen[d.Id], seen[d.Name], seen[d.Hint] = true, true, true
	check(#d.Name <= 20 and #d.Hint <= 62 and #d.Desc <= 66, "fits the row: " .. d.Id)
end
for _, m in C.Milestones do
	local r = m.Reward
	check((m.Count or 0) < Trophies.Total, "milestone can be reached")
	check(not r.CrateId or (Config.Crates[r.CrateId] and not Config.Crates[r.CrateId].RobuxProduct), "no Robux crate for free")
end

----------------------------------------------------------------------
-- World
----------------------------------------------------------------------
local saves: any, pending: any = {}, {}
local zoneId, zoneCenter = "hub", V3.new(0, 0, 0)
local cars: any, plots: any = {}, {}
local R = w.registry
R.DataService.Get = function(_, p) return saves[p] end
R.DataService.QueuePush = function() end
R.MapService.GetZoneAt = function() return { Id = zoneId, Center = zoneCenter } end
R.MissionService = { AddPending = function(_, p, _, reward) table.insert(pending, { p, reward }) return true end }
R.VehicleService = { GetVehicle = function(_, p) return cars[p] end }
local function plotAt(at: any)
	for p, plot in plots do
		if (plot:GetPivot().Position - at).Magnitude < 60 then return plot, p end
	end
	return nil, nil
end
R.PlotService = {
	GetPlotAt = plotAt,
	GetPlot = function(_, p) return plots[p] end,
	IsHome = function(_, p, at) local _, owner = plotAt(at) return owner == p end,
}
local service = w.load("HiddenTrophyService")
service:Init()

local n = 0
local function newPlayer(at: any): any
	n += 1
	local p = w.player("P" .. n, at)
	p.UserId = n
	saves[p] = { Cash = 5_000, TotalEarned = 0, Influencers = {} }
	return p
end
local function has(p: any, id: string): boolean
	local s = saves[p].HiddenTrophies
	return s ~= nil and s.Found[id] ~= nil
end
local function hum(p: any): any return p.Character:FindFirstChildOfClass("Humanoid") end
local function plotFor(p: any, at: any)
	local plot = w.inst("Model", "Plot")
	plot.PrimaryPart = w.inst("Part", "Base", plot)
	plot.PrimaryPart.Position = at
	plots[p] = plot
end
local function drive(p: any, id: string, at: any)
	local model = w.inst("Model", id)
	model:SetAttribute("VehicleId", id)
	local chassis = w.inst("Part", "Chassis", model)
	chassis.Position, chassis.AssemblyLinearVelocity = at, V3.new(0, 0, 0)
	model.PrimaryPart = chassis
	hum(p).SeatPart = w.inst("VehicleSeat", "Seat", model)
	cars[p] = model
	w.move(p, at)
end
local function reset() -- everybody leaves
	for _, p in w.players:GetPlayers() do w.kick(p) end
	table.clear(plots)
	zoneId, zoneCenter = "hub", V3.new(0, 0, 0)
end
local FAR = V3.new(-500, 5, 300)

----------------------------------------------------------------------
-- Doing nothing pays nothing; reward
----------------------------------------------------------------------
local a = newPlayer(FAR)
w.run(service, 90)
check(Trophies.Count(saves[a].HiddenTrophies) == 0 and #w.fired == 0, "a normal minute finds nothing")
for _ = 1, 3 do w.remote("TrophyPoke").OnServerEvent:Fire(a) end
check(has(a, "poke") and #w.fired == 1 and w.fired[1][1] == "HiddenTrophyFound" and w.fired[1][3] == "poke" and w.fired[1][5] == 1, "found once")
check(w.cash[a] == 6_000 and w.fame[a] == C.Fame, "a minute of income + Fame") -- income 100/s in the fake
local ghost = newPlayer(FAR)
saves[ghost] = nil
w.run(service, 1)
w.remote("PetCat").OnServerEvent:Fire(ghost, 1)
w.remote("TrophyPoke").OnServerEvent:Fire(ghost)
check(#w.fired == 1, "nothing before the save is loaded")

----------------------------------------------------------------------
-- Cats
----------------------------------------------------------------------
reset()
a = newPlayer(FAR)
local b = newPlayer(FAR + V3.new(400, 0, 0))
plotFor(a, FAR)
plotFor(b, FAR + V3.new(400, 0, 0))
local pet = w.remote("PetCat").OnServerEvent
pet:Fire(a, b.UserId)
pet:Fire(a, "x")
pet:Fire(a, 999)
check(not saves[a].HiddenTrophies or not saves[a].HiddenTrophies.Pets, "a cat too far away")
for _ = 1, 50 do pet:Fire(a, a.UserId) end
check(saves[a].HiddenTrophies.Pets == 1 and not has(a, "wrong_house"), "one pet at a time, own cat")
for _ = 1, 24 do w.clock += 3 pet:Fire(a, a.UserId) end
check(has(a, "cat_person") and not has(a, "priorities"), "25 pets")
w.move(a, FAR + V3.new(410, 0, 0))
w.clock += 3
pet:Fire(a, b.UserId)
check(has(a, "wrong_house"), "somebody else's cat")
a:SetAttribute("CarryingInfluencer", "mrfeast")
w.clock += 3
pet:Fire(a, b.UserId)
check(has(a, "priorities"), "cat first")
w.run(service, 70)
check(not has(a, "house_guest"), "a thief is not a guest")
a:SetAttribute("CarryingInfluencer", nil)
w.run(service, 55)
check(not has(a, "house_guest"), "not a whole minute yet")
w.run(service, 7)
check(has(a, "house_guest") and not has(b, "house_guest"), "a minute in a strange base, not in the own one")

----------------------------------------------------------------------
-- Cars
----------------------------------------------------------------------
drive(b, "scooter", FAR)
w.run(service, 1)
check(not has(b, "valet"), "still driving")
hum(b).SeatPart = nil
w.run(service, 1)
check(not has(b, "valet"), "standing next to it")
w.move(b, FAR + V3.new(400, 0, 0))
w.run(service, 1)
check(has(b, "valet"), "parked in a strange base")
reset()
local function parked(id: string, at: any, zone: string?, trophy: string, wrongCar: string?)
	zoneId = zone or "hub"
	local p = newPlayer(FAR)
	drive(p, wrongCar or "scooter", at)
	w.run(service, 1)
	check(not has(p, trophy), trophy .. ": wrong car")
	drive(p, id, at + V3.new(300, 0, 0))
	if zone ~= "moon" then
		w.run(service, 1)
		check(not has(p, trophy), trophy .. ": wrong place")
	end
	drive(p, id, at)
	w.run(service, 1)
	check(has(p, trophy), trophy)
	reset()
end
parked("throne", V3.new(120, 3, -285), nil, "porcelain")
parked("cart", V3.new(20, 3, 80), nil, "aisle_five")
parked("saucer", V3.new(0, 70, 0), "moon", "going_home")
parked("duck", V3.new(0, 4, -8), "swamp", "duck_soup")
a = newPlayer(FAR)
w.move(a, V3.new(0, -150, 0))
w.run(service, 1)
check(not has(a, "airbag"), "falling without a car")
drive(a, "scooter", V3.new(0, -150, 0))
w.run(service, 1)
check(has(a, "airbag"), "falling in a car")
local chassis = cars[a].PrimaryPart
local need = 200 / Config.Missions.MetersPerStud / 20 -- s at 20 studs/s; looking at -Z
chassis.AssemblyLinearVelocity = V3.new(0, 0, 20)
w.run(service, need * 0.8)
chassis.AssemblyLinearVelocity = V3.new(0, 0, -20)
w.run(service, 1)
chassis.AssemblyLinearVelocity = V3.new(0, 0, 20)
w.run(service, need * 0.8)
check(not has(a, "reverse"), "going forward starts over")
w.run(service, need * 0.3)
check(has(a, "reverse"), "200 m in reverse")
for _ = 1, 14 do service.Note(a, "Horn") w.clock += 3 end
service.Note(a, "Horn")
check(not has(a, "road_rage"), "slow honking")
for _ = 1, 15 do service:Note(a, "Horn") w.clock += 1.7 end
check(has(a, "road_rage"), "15 honks")
service.Note(a, "Race", "Bronze")
check(not has(a, "sunday_driver"), "medal")
service.Note(a, "Race", nil)
check(has(a, "sunday_driver"), "no medal")

----------------------------------------------------------------------
-- Emotes
----------------------------------------------------------------------
reset()
a, b = newPlayer(FAR), newPlayer(FAR + V3.new(8, 0, 0))
local c = newPlayer(FAR + V3.new(0, 0, 8))
local function emote(p: any, id: string?) p.Character:SetAttribute("Emote", id) w.run(service, 0.5) end
emote(a, "robot")
emote(b, "robot")
emote(c, "noodle")
check(not has(a, "flash_mob"), "two and a different one")
emote(c, "robot")
check(has(a, "flash_mob") and has(b, "flash_mob") and has(c, "flash_mob"), "flash mob for all three")
emote(b, nil)
emote(c, nil)
check(not has(a, "dance_king") and not has(a, "hot_moves"), "just dancing")
a:SetAttribute("InBossFight", true)
emote(a, "wave")
check(not has(a, "dance_king"), "waving is no dance")
emote(a, "robot")
check(has(a, "dance_king"), "boss dance")
local volcano = w.inst("Configuration", "VolcanoState", w.replicated)
volcano:SetAttribute("Phase", "Warning")
zoneId = "lava"
emote(a, "robot")
check(not has(a, "hot_moves"), "not erupting")
volcano:SetAttribute("Phase", "Erupting")
emote(a, "robot")
check(has(a, "hot_moves"), "eruption dance")
zoneId = "jungle"
emote(a, "wave")
check(not has(a, "nice_doggy"), "too far from the T-Rex")
zoneCenter = FAR + V3.new(0, 0, 90)
emote(a, "wave")
check(has(a, "nice_doggy"), "wave at the T-Rex")
emote(a, "laugh")
check(not has(a, "not_cool"), "nobody fell")
b.Character:SetAttribute("Knocked", true)
emote(a, "laugh")
check(has(a, "not_cool") and not has(b, "tough_crowd"), "laugh at the fallen")
a.Character:SetAttribute("Emote", nil) -- the way EmoteService does it, right after the knock
a.Character:SetAttribute("Knocked", true)
w.run(service, 0.3)
check(has(a, "tough_crowd"), "knocked in the middle of an emote")

----------------------------------------------------------------------
-- The rest
----------------------------------------------------------------------
service.Note(c, "Fall") w.clock += 100 service.Note(c, "Fall") w.clock += 100 service.Note(c, "Fall")
check(not has(c, "frequent_faller"), "slow falls")
service.Note(c, "Fall")
check(has(c, "frequent_faller"), "3 falls in 2 minutes")
service.Note(c, "Couch")
check(has(c, "couch_potato"), "couch")
zoneId = "hub"
c:SetAttribute("HasCrown", true)
emote(c, "cheer")
check(not has(c, "show_off"), "cheering is no dance")
emote(c, "robot")
check(has(c, "show_off"), "dance with the crown")
local d = saves[c]
d.Cash = 5
d.Fishing = { Log = { flipflop = { N = 1, Kg = 1 } } }
d.Closet = { Worn = {} }
for i = 1, 5 do
	d.Closet.Worn["u" .. i] = { Hat = "cone" }
	if i < 5 then d.Influencers["u" .. i] = {} end
end
w.run(service, 6)
check(not has(c, "broke") and not has(c, "left_feet") and not has(c, "uniform"), "poor from the start, one shoe, a hat on nobody")
d.TotalEarned, d.Fishing.Log.flipflop.N, d.Influencers.u5 = 2e6, 2, {}
w.run(service, 6)
check(has(c, "broke") and has(c, "left_feet") and has(c, "uniform"), "broke, two shoes, five hats")

----------------------------------------------------------------------
-- Prizes, dev console
----------------------------------------------------------------------
reset()
table.clear(pending)
a = newPlayer(FAR)
for i = 1, Trophies.Total do
	service.DevNext(a)
	local want = 0
	for _, m in C.Milestones do
		if i >= (m.Count or Trophies.Total) then want += 1 end
	end
	check(#pending == want, "prizes after " .. i)
end
check(Trophies.Count(saves[a].HiddenTrophies) == Trophies.Total, "all found")
service.DevNext(a)
check(Trophies.Count(saves[a].HiddenTrophies) == 0, "start over")
for _ = 1, Trophies.Total do service.DevNext(a) end
check(#pending == #C.Milestones, "prizes are paid once")
check(Trophies.Count(nil) == 0 and Trophies.Count({ Found = { removed = 1, poke = 1 } }) == 1, "unknown ids don't count")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "hidden_trophies_test: OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
