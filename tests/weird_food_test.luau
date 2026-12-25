-- Weird food: the menu, ordering at a truck, and everything that ends a dish.
-- Run from the repo root: `lune run tests/weird_food_test`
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
local F = w.load("WeirdFood")
local looks = fs.readFile("src/client/WeirdFood.client.luau")
local seen = {}
for _, d in F.List do
	check(not seen[d.Id], d.Id .. ": id used twice")
	seen[d.Id] = true
	check(string.find(looks, "function LOOKS." .. d.Id .. "(", 1, true), d.Id .. ": nothing happens after eating it")
	check(d.Price >= 100 and d.Price <= 5_000, d.Id .. ": small price")
	check(#d.Text <= 42, d.Id .. ": short text")
end
check(string.find(fs.readFile("src/server/IslandDecor/HubProps.luau"), `Name = "{F.CounterName}"`, 1, true), "the trucks have a counter")

local saves: any, tutorial, allowed = {}, nil, true
local reg = w.registry
reg.DataService.Get = function(_, p) return saves[p] end
reg.DataService.SpendCash = function(_, p, n)
	if saves[p].Cash < n then return false end
	saves[p].Cash -= n
	return true
end
reg.RewardService = { GetTutorialStep = function() return tutorial end }
reg.PaidPolicyService = { CanSpendOnRandom = function() return allowed, "no random" end }
local map = w.workspace:FindFirstChild("Map") or w.inst("Folder", "Map", w.workspace)
local counter = w.inst("Part", F.CounterName, w.inst("Model", "FoodTruck", map))
counter.CFrame = roblox.CFrame.new(0, 4, 0)
local service = w.load("FoodService")
service:Init()
pcall(service.Start, service) -- sets the trucks up, then the fake task.wait stops the loop
local prompt = counter:FindFirstChild(F.PromptName)
check(prompt and prompt.MaxActivationDistance == F.Reach, "a prompt on the counter")

local p = w.player("A", V3.new(0, 3, 6))
saves[p] = { Cash = 100_000, Stats = {} }
local function hum(): any
	return p.Character:FindFirstChildOfClass("Humanoid")
end
local function dish(): any
	return p.Character:GetAttribute("FoodEffect")
end
local function later(s: number): any
	w.run(service, s)
	return dish()
end
local function eat(id: any): any
	later(F.Gap + 0.1)
	w.remote("FoodAction").OnServerEvent:Fire(p, id)
	return dish()
end

check(eat("burger") == "burger" and saves[p].Cash == 99_600 and saves[p].Stats.WeirdFood == 1, "bought and eaten")
check(type(p.Character:GetAttribute("FoodAt")) == "number", "with a start time")
w.remote("FoodAction").OnServerEvent:Fire(p, "soda")
check(dish() == "burger" and saves[p].Cash == 99_600, "not two orders at once")
check(eat("soda") == "soda", "the next dish replaces it")
check(later(F.Seconds - 1) == "soda" and later(1.5) == nil and p.Character:GetAttribute("FoodAt") == nil, "over after a while")
local cash = saves[p].Cash
for _, junk in { "nope", 5, {}, false } :: { any } do
	check(eat(junk) == nil and saves[p].Cash == cash, "junk is ignored")
end
saves[p].Cash = 10
check(eat("chili") == nil and saves[p].Cash == 10, "too expensive")
saves[p].Cash = 100_000
tutorial = "crate"
check(eat("chili") == nil and saves[p].Cash == 100_000, "not in the tutorial")
tutorial = nil

local got = {}
for _ = 1, 200 do
	got[eat("surprise")] = true
end
for _, d in F.List do
	check(got[d.Id], "the chef never makes " .. d.Id)
end
check(got.surprise == nil, "a surprise is always a real dish")
service.Stop(p)
allowed = false
cash = saves[p].Cash
check(eat("surprise") == nil and saves[p].Cash == cash, "no random dish where random things are not allowed")
check(eat("chili") == "chili", "but the normal menu is fine")
allowed = true

local function ends(name: string, on: () -> (), off: () -> ())
	saves[p].Cash = 100_000
	check(eat("cake") == "cake", name .. ": eats before")
	on()
	check(later(0.2) == nil, name .. " ends it")
	check(eat("cake") == nil and saves[p].Cash == 98_000, name .. ": no order now, nothing paid")
	off()
end
local function attribute(name: string, player: boolean)
	local on = if player then p else p.Character
	ends(name, function() on:SetAttribute(name, true) end, function() on:SetAttribute(name, nil) end)
end
for _, name in { "Knocked", "Pinned", "Ascending", "StatusKind", "Disguise", "Mount", "InViralRun", "InCloudClimb", "InDomainClash", "InHotel", "OnFerry" } do
	attribute(name, false)
end
for _, name in { "CarryingInfluencer", "CarryingSwellCrate", "HasCrown", "InBossFight", "InRace", "RaceLobby", "Fishing", "InStarHop", "InBooBash", "CarryingBomb" } do
	attribute(name, true)
end
ends("a seat", function() hum().SeatPart = p.Character end, function() hum().SeatPart = nil end)
ends("a crate", function() p.carrying = true end, function() p.carrying = false end)

check(eat("egg") == "egg", "eats again")
hum().Health = 80
check(later(0.2) == nil, "a hit ends it")
check(eat("egg") == "egg", "hurt before is fine")
hum().Health = 0
check(later(0.2) == nil, "death ends it")
hum().Health = 100
check(eat("egg") == "egg" and service.Of(p) == "egg" and service:Of(p) == "egg", "Of")
service:Stop(p)
check(dish() == nil and service.Of(p) == nil, "Stop")
p.Character:FindFirstChild("HumanoidRootPart").CFrame = roblox.CFrame.new(60, 3, 0)
cash = saves[p].Cash
check(eat("egg") == nil and saves[p].Cash == cash, "only at a truck")
w.kick(p)
later(1)
check(w.warnings == 0, "no warnings")
print(if failed == 0 then "weird_food_test: all ok" else ("weird_food_test: %d failed"):format(failed))
process.exit(if failed == 0 then 0 else 1)
