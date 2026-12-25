-- Cheese Moon star hop: can the stars be reached, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/star_hop_test`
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

local CENTER = V3.new(-2780, 66, 960)
local w = Game.new({ Id = "moon", Name = "Cheese Moon", MinLevel = 60, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("StarHopPlan")
local C = Config.StarHop
local SPEED = Config.Game.NormalWalkSpeed

----------------------------------------------------------------------
-- Balance
----------------------------------------------------------------------
local own, cloud = w.averageOf(Config.BiomeCrates.moon), w.averageOf(Config.BiomeCrates.cloud)
print(("free crate: cloud %.0f, moon %.0f"):format(cloud, own))
check(own > cloud, "the last island has the best free crates")
for i, p in C.Prizes do
	check(not p.Crate or not Config.Crates[p.Crate].RobuxProduct, "no Robux crates")
	check(i == 1 or p.Count > C.Prizes[i - 1].Count, "prizes ask for more")
end
check(w.averageIncome(C.Prizes[3].Crate) > w.averageIncome(C.Prizes[2].Crate), "prizes grow")
check(C.Prizes[#C.Prizes].Count == #Plan.Stars, "top prize = all stars")
check((Plan.Drop - Plan.Start).Magnitude > Plan.StartRadius + 8, "prizes don't land on START")

----------------------------------------------------------------------
-- A child hops: the same physics as the client (gravity, bounce on a pad, steering at walking speed)
----------------------------------------------------------------------
local DT = 1 / 30
-- route = pads in order; `aim` = how far next to the middle of a pad it steers; calls onMove(at) every DT
local function hop(route: { number }, seconds: number, aim: number, reaction: number, onMove: (any) -> ())
	local x, y, z, vy, step, wait = 0, 4.6, 0, 0, 1, reaction
	for i = 1, math.floor(seconds / DT) do
		local pad = Plan.Pads[route[(step - 1) % #route + 1]]
		local a = i * 0.7
		local d = V3.new(pad.X + math.cos(a) * aim - x, 0, pad.Z + math.sin(a) * aim - z)
		wait -= DT
		if wait <= 0 and d.Magnitude > 0.5 then
			local m = math.min(SPEED * DT, d.Magnitude) / d.Magnitude
			x += d.X * m
			z += d.Z * m
		end
		vy -= Plan.GRAVITY * C.Gravity * DT
		y += vy * DT
		if y < 3 + (if Plan.PadAt(V3.new(x, 3, z)) then Plan.PadTop else 0) then
			y = 3 + (if Plan.PadAt(V3.new(x, 3, z)) then Plan.PadTop else 0)
			vy = 0
		end
		local on = Plan.PadAt(V3.new(x, y, z))
		if on and vy < 12 then
			vy = C.PadSpeed
			if on == route[(step - 1) % #route + 1] then
				step += 1
				wait = reaction
			end
		end
		onMove(V3.new(x, y, z))
	end
end
local ROUTE = { 1, 2, 3, 4, 5, 6, 1, 7, 3, 7, 5 }
local function stars(route: { number }, aim: number, reaction: number): number
	local got, n = {}, 0
	local last
	hop(route, C.Seconds, aim, reaction, function(at)
		for i, star in Plan.Stars do
			if last and not got[i] and Plan.Passed(last, at, star) then
				got[i] = true
				n += 1
			end
		end
		last = at
	end)
	return n
end
local best, normal, slow = stars(ROUTE, 0, 0.05), stars(ROUTE, 3, 0.3), stars({ 1, 2, 3, 4, 5, 6 }, 4, 0.7)
print(("stars in %d s: perfect route %d, normal child %d, slow child on the ring only %d (of %d)"):format(C.Seconds, best, normal, slow, #Plan.Stars))
check(best == #Plan.Stars, "all stars can be done")
check(normal >= C.Prizes[3].Count, "a normal child gets the big crate")
check(slow >= C.Prizes[2].Count, "a slow child gets a crate")
local walked = 0
for _, star in Plan.Stars do
	if Plan.Passed(V3.new(star.X, 3, star.Z), V3.new(star.X, 5, star.Z), star) then walked += 1 end
end
check(walked == 0, "no star can be picked up from the ground")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local map = w.inst("Folder", "Map", w.workspace)
local board = w.inst("Part", "HopBoard", map)
local Service = w.load("StarHopService")
Service:Init()
check(string.find(board:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel").Text, "STEP ON START"), "the board says how to start")
local start = CENTER + Plan.Start + V3.new(0, 3, 0)
local away = CENTER + V3.new(0, 3, -100)

local low = w.player("Low", start, 10)
w.run(Service, 0.2)
check(not low:GetAttribute("InStarHop") and w.told(low, "level 60"), "level gate")
w.kick(low)
local ann = w.player("Ann", start)
ann.carrying = true
w.run(Service, 0.1)
check(not ann:GetAttribute("InStarHop") and w.told(ann, "hands are full"), "no loot")
ann.carrying = false

local function run(p: any)
	w.move(p, start)
	w.run(Service, 0.1)
	check(p:GetAttribute("InStarHop"), "START starts it")
	local i = 0
	hop(ROUTE, C.Seconds + 0.5, 0, 0.05, function(at)
		if not p:GetAttribute("InStarHop") then return end
		i += 1
		if i % 3 == 0 then
			w.move(p, CENTER + at)
			w.run(Service, 0.1)
		end
	end)
end
run(ann)
check(not ann:GetAttribute("InStarHop") and #w.crates == 1 and w.crates[1].Id == C.Prizes[4].Crate and w.crates[1].Opts.Owner == ann, "all stars: the top crate")
check((w.cash[ann] or 0) >= C.Prizes[4].BonusMin, "and the cash bonus")
check(w.fame[ann] == #Plan.Stars * C.FamePerStar, "fame")
w.move(ann, start)
w.run(Service, 0.1)
check(not ann:GetAttribute("InStarHop") and w.told(ann, "Catch your breath"), "personal break")
local bob = w.player("Bob", start)
w.run(Service, 0.1)
check(bob:GetAttribute("InStarHop") and not ann:GetAttribute("InStarHop"), "but Bob can play")
w.move(bob, CENTER + Plan.Stars[8])
w.run(Service, 0.1)
check(not bob:GetAttribute("InStarHop") and w.told(bob, "no teleports"), "teleport ends it")
w.run(Service, 0.1)
w.move(bob, start)
w.run(Service, 0.1)
bob.carrying = true
w.run(Service, 0.1)
check(not bob:GetAttribute("InStarHop"), "no loot during a run")
bob.carrying = false
w.run(Service, 0.1)
w.run(Service, C.Seconds + 0.1)
check(#w.crates == 1 and w.told(bob, "No stars"), "standing around gives nothing")
w.move(bob, away)
w.run(Service, C.RestSeconds)
run(ann)
check(#w.crates == 2, "after the break again")
for _ = 1, 2 do -- the second time in the middle of a run
	check(Service.ForceStart(ann) and ann:GetAttribute("StarHopReadyAt") == nil, "dev: no break")
	w.run(Service, 0.2)
	check(ann:GetAttribute("InStarHop"), "dev: hopping at once")
end
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
