-- Dino Jungle nest heist: rules, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/dino_nest_test`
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

local CENTER = V3.new(1810, 6, -960)
local w = Game.new({ Id = "jungle", Name = "Dino Jungle", MinLevel = 15, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("DinoNestPlan")
local C = Config.DinoNest

----------------------------------------------------------------------
-- Rules + balance
----------------------------------------------------------------------
local egg, golden = C.Eggs[1], C.Eggs[2]
local own, lava = w.averageOf(Config.BiomeCrates.jungle), w.averageOf(Config.BiomeCrates.lava)
local eggWorth, goldWorth = w.averageOf(egg.Crates), w.averageOf(golden.Crates)
print(("free jungle crate %.0f, egg %.0f, golden egg %.0f, free lava crate %.0f"):format(own, eggWorth, goldWorth, lava))
check(eggWorth > own, "an egg is worth more than a free crate of the island")
check(goldWorth > eggWorth and goldWorth <= lava * 1.05, "the golden egg does not beat Lava Rift")
for _, def in C.Eggs do
	for id in def.Crates do
		check(Config.Crates[id] and not Config.Crates[id].RobuxProduct, "bad crate " .. id)
	end
end
for i, spot in Plan.EggSpots do
	check(Plan.InDen(CENTER, CENTER + spot + V3.new(0, 5, 0)), "egg " .. i .. " is in the den")
	check((spot - Plan.Nest).Magnitude < Plan.NestRadius, "egg " .. i .. " lies on the nest")
end
check(not Plan.InDen(CENTER, CENTER + Plan.Exit) and not Plan.InDen(CENTER, CENTER + Plan.Drop), "exit and crate are outside")
local speed = Config.Game.NormalWalkSpeed
local way = (Plan.Den + V3.new(0, 0, Plan.Radius) - Plan.EggSpots[2]).Magnitude
local nap = (C.SleepMin + C.SleepMax) / 2 + C.StirSeconds
print(("nest to the exit: %.0f studs = %.1f s, one nap is %.1f s on average"):format(way, way / speed, nap))
check(way / speed / nap < 4 and way / speed > 3, "a few naps are enough, one sprint is not guaranteed")
check(C.StirSeconds >= 1 and C.Grace >= 0.3, "enough warning for children and lag")
check(Plan.PickCrate(egg.Crates, 0) and Plan.PickCrate(egg.Crates, 0.99999), "pick edges")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local Service = w.load("DinoNestService")
Service:Init()
local state = w.replicated:FindFirstChild("DinoNestState")
local nest = w.workspace:FindFirstChild("DinoEggs")
check(state and state:GetAttribute("Eggs") == 4 and state:GetAttribute("Golden") == true, "four eggs at the start")

local function phase(): string return state:GetAttribute("Phase") end
local function waitFor(name: string, each: (() -> ())?)
	for _ = 1, 400 do
		if phase() == name then return end
		w.run(Service, 0.1, each)
	end
	check(false, "phase " .. name .. " never came")
end
local function prompt(name: string): any
	local model = nest:FindFirstChild(name)
	return model and model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
end
local function at(offset: any): any return CENTER + offset + V3.new(0, 5, 0) end

w.run(Service, 30)
check(phase() == "Sleep", "nobody there: it sleeps")

local ann = w.player("Ann", at(V3.new(0, 0, 40)))
local seen = {}
w.run(Service, 40, function() seen[phase()] = true end)
check(seen.Sleep and seen.Stir and seen.Look, "all phases run with somebody on the island")
check(#w.knocks == 0, "outside of the den nothing happens")

-- standing still inside is safe, running is not
waitFor("Sleep")
w.move(ann, at(V3.new(0, 0, -60)))
w.run(Service, 40)
check(ann:GetAttribute("InDinoNest") and #w.knocks == 0, "standing still is always safe")
waitFor("Sleep") -- a fresh look, not the end of one
waitFor("Look")
w.run(Service, C.Grace + 0.3)
w.move(ann, at(V3.new(3, 0, -60)))
w.run(Service, 0.1)
check(#w.knocks == 1 and w.knocks[1][2] == nil, "moving while it looks: knocked, no damage without an egg")
check((w.at(ann) - CENTER - Plan.Exit).Magnitude < 1 and not ann:GetAttribute("InDinoNest"), "thrown out of the den")
check(w.fired[1] and w.fired[1][1] == "DinoNestCaught", "clients see it")

-- steal an egg: walk while it sleeps, stop otherwise
local function sneak(p: any, to: any)
	for _ = 1, 3000 do
		if (w.at(p) - to).Magnitude < 0.5 then return end
		w.run(Service, 0.1, function()
			if phase() == "Sleep" then
				local d = to - w.at(p)
				w.move(p, w.at(p) + d.Unit * math.min(d.Magnitude, speed * 0.1))
			end
		end)
	end
	check(false, "never got there")
end
w.move(ann, at(V3.new(0, 0, 20)))
w.run(Service, 0.2)
sneak(ann, at(Plan.EggSpots[2]))
check(#w.knocks == 1, "sneaking works")
local p1 = prompt("DinoEgg")
ann.carrying = true
p1.Triggered:Fire(ann)
check(not ann:GetAttribute("CarryingDinoEgg") and w.told(ann, "hands are full"), "no egg with a crate in the hands")
ann.carrying = false
p1.Triggered:Fire(ann)
check(ann:GetAttribute("CarryingDinoEgg") == egg.Name and state:GetAttribute("Eggs") == 3, "egg taken")
check(ann.Character:FindFirstChild("DinoEgg"), "it is on the back")
prompt("DinoEgg").Triggered:Fire(ann)
check(w.told(ann, "One egg at a time"), "one egg at a time")
sneak(ann, at(V3.new(0, 0, 0)))
check(#w.crates == 1 and w.crates[1].Opts.Owner == ann and w.crates[1].Model:GetAttribute("NoDrones"), "outside it hatches into a reserved crate")
check(egg.Crates[w.crates[1].Id] and w.fame[ann] == egg.Fame and not ann:GetAttribute("CarryingDinoEgg"), "right crate, fame, hands free")
check(state:GetAttribute("Eggs") == 3, "its place stays empty")
w.run(Service, egg.Respawn + 1)
check(state:GetAttribute("Eggs") == 4, "a new egg after the respawn time")

-- every other way out gives the egg back
local function grabGolden(p: any)
	w.move(p, at(Plan.EggSpots[4]))
	waitFor("Sleep")
	w.run(Service, 0.1)
	prompt("GoldenDinoEgg").Triggered:Fire(p)
	check(p:GetAttribute("CarryingDinoEgg") == golden.Name and not state:GetAttribute("Golden"), "golden egg taken")
end
local function lost(why: string)
	check(state:GetAttribute("Golden") and not ann:GetAttribute("CarryingDinoEgg") and #w.crates == 1 and not ann.Character:FindFirstChild("GoldenDinoEgg"), why)
end
grabGolden(ann)
w.move(ann, V3.new(0, 5, 0))
w.run(Service, 0.1)
lost("teleport home: egg back, no crate")
grabGolden(ann)
ann.knocked = true
w.run(Service, 0.1)
ann.knocked = false
lost("knocked by a player: egg back")
grabGolden(ann)
waitFor("Look")
w.run(Service, C.Grace + 0.3)
w.move(ann, w.at(ann) + V3.new(0, 0, 4))
w.run(Service, 0.1)
lost("caught with the egg: egg back")
check(w.knocks[2][2] == C.KnockDamage, "and it hurts")
grabGolden(ann)
ann.Character:FindFirstChildOfClass("Humanoid").Health = 0
w.run(Service, 0.1)
lost("death: egg back")
ann.Character:FindFirstChildOfClass("Humanoid").Health = 100
grabGolden(ann)
w.kick(ann)
check(state:GetAttribute("Golden") == true, "left the game: egg back")

-- too low level, no room for the crate, dev reset
local bob = w.player("Bob", at(Plan.EggSpots[4]), 3)
w.run(Service, 0.1)
prompt("GoldenDinoEgg").Triggered:Fire(bob)
check(w.told(bob, "level 15") and state:GetAttribute("Golden"), "level gate")
bob.level = 50
w.noRoom = true
grabGolden(bob)
sneak(bob, at(V3.new(0, 0, 0)))
check((w.cash[bob] or 0) >= 5000, "no room for a crate: cash instead")
check(state:GetAttribute("Eggs") == 3 and Service.ForceReset() and state:GetAttribute("Eggs") == 4, "dev reset")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
