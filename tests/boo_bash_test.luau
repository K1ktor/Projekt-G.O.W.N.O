-- Boo Hollow ghost bash: what pops where, reachable points, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/boo_bash_test`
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

local CENTER = V3.new(1810, 0, 960)
local w = Game.new({ Id = "boo", Name = "Boo Hollow", MinLevel = 12, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("BooBashPlan")
local C = Config.BooBash

----------------------------------------------------------------------
-- Balance
----------------------------------------------------------------------
local own, desert, jungle = w.averageOf(Config.BiomeCrates.boo), w.averageOf(Config.BiomeCrates.desert), w.averageOf(Config.BiomeCrates.jungle)
print(("free crate: desert %.0f, boo %.0f, jungle %.0f; prizes %.0f / %.0f"):format(desert, own, jungle, w.averageIncome(C.Prizes[2].Crate), w.averageIncome(C.Prizes[3].Crate)))
check(own > desert and own < jungle, "free crates fit between the neighbours")
check(w.averageIncome(C.Prizes[2].Crate) > own and w.averageIncome(C.Prizes[3].Crate) > w.averageIncome(C.Prizes[2].Crate), "prizes grow")
check(w.averageIncome(C.Prizes[3].Crate) < w.averageOf(Config.BiomeCrates.lava), "best prize stays below Lava's free crates")
for _, p in C.Prizes do
	check(not p.Crate or not Config.Crates[p.Crate].RobuxProduct, "no Robux crates")
end

----------------------------------------------------------------------
-- The pops
----------------------------------------------------------------------
local most = 0
for seed = 1, 300 do
	local before, sum = {}, 0
	for beat = 1, C.Beats do
		local good = 0
		for window, kind in Plan.Pops(seed, beat) do
			check(Plan.Windows[window] and not before[window], "never the same window twice in a row")
			if kind ~= "Pumpkin" then
				good += 1
				sum += Plan.Points(kind)
			end
		end
		check(good >= 1, "always something to hit")
		before = Plan.Pops(seed, beat)
	end
	most = if seed == 1 then sum else math.min(most, sum)
end
print(("game %.1f s, at least %d points to win, best prize from %d"):format(Plan.Length, most, C.Prizes[3].Count))
-- a child needs `reaction` s to find a ghost and `next` s for each following one
local function score(seed: number, reaction: number, following: number): number
	local points = 0
	for beat = 1, C.Beats do
		local t = reaction
		for _, kind in Plan.Pops(seed, beat) do
			if kind ~= "Pumpkin" and t < Plan.BeatLength(beat) then
				points += Plan.Points(kind)
				t += following
			end
		end
	end
	return points
end
for _, kid in { { "slow", 0.9, 0.6, 2 }, { "average", 0.65, 0.35, 3 } } do
	local worst = math.huge
	for seed = 1, 200 do
		worst = math.min(worst, score(seed, kid[2] :: number, kid[3] :: number))
	end
	print(("%s child: at least %d points"):format(kid[1] :: string, worst))
	check(worst >= C.Prizes[kid[4] :: number].Count, kid[1] .. " child gets prize " .. kid[4])
end

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local map = w.inst("Folder", "Map", w.workspace)
local board = w.inst("Part", "BooBoard", map)
local Service = w.load("BooBashService")
Service:Init()
local state = w.replicated:FindFirstChild("BooBashState")
local function sign(): string return board:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel").Text end
local plaza = CENTER + Plan.Plaza + V3.new(0, 3, 0)
local away = CENTER + V3.new(0, 3, -100)

local ann = w.player("Ann", away)
w.run(Service, 1)
check(state:GetAttribute("Phase") == "Idle" and string.find(sign(), "STEP ON"), "the board says how to start")
local low = w.player("Low", plaza, 3)
w.run(Service, 1)
check(state:GetAttribute("Phase") == "Idle", "level gate")
w.kick(low)
w.move(ann, plaza)
w.run(Service, 0.1)
check(state:GetAttribute("Phase") == "Warn", "stepping on starts it")
w.move(ann, away)
w.run(Service, 0.1)
check(state:GetAttribute("Phase") == "Idle", "nobody there: called off")
w.move(ann, plaza)
local thief = w.player("Thief", plaza)
thief.carrying = true
w.run(Service, C.WarnSeconds + 0.3)
check(state:GetAttribute("Phase") == "Play" and ann:GetAttribute("InBooBash"), "Ann plays")
check(not thief:GetAttribute("InBooBash") and w.told(thief, "hands are full"), "no hiding with loot")

-- plays every ghost right; also tries to cheat
local seed, expected = state:GetAttribute("Seed"), 0
local function find(beat: number, want: string): number?
	for window, kind in Plan.Pops(seed, beat) do
		if kind == want then return window end
	end
	return nil
end
Service._hit(ann, 20, find(20, "Ghost"))
Service._hit(ann, 1, 0 / 0)
Service._hit(ann, "1", {})
Service._hit(thief, 1, find(1, "Ghost"))
check(ann:GetAttribute("BooScore") == 0 and thief:GetAttribute("BooScore") == nil, "no hits in the future, no nonsense, no outsiders")
local done = {}
local cheated = false
while state:GetAttribute("Phase") == "Play" do
	w.run(Service, 0.1)
	local t = w.clock - state:GetAttribute("StartAt")
	local beat = Plan.BeatAt(t)
	if beat and not done[beat] and t > Plan.BeatStart(beat) + 0.4 then
		done[beat] = true
		for window, kind in Plan.Pops(seed, beat) do
			if kind ~= "Pumpkin" then
				Service._hit(ann, beat, window)
				Service._hit(ann, beat, window) -- twice counts once
				expected += Plan.Points(kind)
			end
		end
		check(ann:GetAttribute("BooScore") == expected, "points in beat " .. beat)
		if beat == 12 then -- somebody who joins and hits only pumpkins
			w.kick(thief)
			w.player("Bob", plaza)
			w.run(Service, 0.1)
		elseif beat == 20 then
			local bob = w.players.list[2]
			local pumpkin, ghost = find(20, "Pumpkin"), find(20, "Ghost")
			Service._hit(bob, 20, ghost)
			check(bob:GetAttribute("BooScore") == 1, "Bob joined late and hits the same ghost")
			Service._hit(bob, 20, pumpkin)
			check(bob:GetAttribute("BooScore") == 0, "pumpkin costs points, never below 0")
			-- a bot that taps everything at once
			cheated = true
			for beatNo = 1, C.Beats do
				for window in Plan.Windows do Service._hit(bob, beatNo, window) end
			end
			check(bob:GetAttribute("BooScore") <= 3, "spam gives nothing")
			w.move(bob, away)
			w.run(Service, 0.1)
			check(not bob:GetAttribute("InBooBash"), "off the plaza, out of the game")
		end
	end
end
check(cheated and state:GetAttribute("Phase") == "Idle" and not ann:GetAttribute("InBooBash"), "over")
local mine
for _, c in w.crates do
	if c.Opts.Owner == ann then mine = c end
end
check(mine and mine.Id == C.Prizes[3].Crate, "best prize for a perfect game")
check(w.fame[ann] == expected * C.FamePerPoint, "fame")
w.run(Service, 2)
check(state:GetAttribute("Phase") == "Idle" and string.find(sign(), "RESTING"), "rest although Ann stands there")
w.run(Service, C.RestSeconds)
check(state:GetAttribute("Phase") == "Warn", "and again")
w.move(ann, away)
w.run(Service, 0.2)
check(Service.ForceStart(), "dev start")
local prizes = #w.crates
for _ = 1, 2 do -- the second time in the middle of a game
	check(Service.ForceStart(ann), "dev start with a player")
	w.run(Service, 1.4)
	check(state:GetAttribute("Phase") == "Play" and ann:GetAttribute("InBooBash"), "playing at once")
	w.run(Service, 2)
end
check(#w.crates == prizes, "a restarted game pays nothing")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
