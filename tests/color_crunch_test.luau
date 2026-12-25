-- Candy Land colour floor: rules, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/color_crunch_test`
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

local CENTER = V3.new(-1810, 34, -960)
local w = Game.new({ Id = "candy", Name = "Candy Land", MinLevel = 28, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("ColorCrunchPlan")
local C = Config.ColorCrunch

----------------------------------------------------------------------
-- Rules + balance
----------------------------------------------------------------------
for round, r in C.Rounds do
	check(r.Colors <= #C.Palette, "enough colours in round " .. round)
	local worst = 0
	for _ = 1, 60 do
		local grid, safe = Plan.Roll(round, math.random)
		local way = Plan.WorstWay(grid, safe)
		worst = math.max(worst, way)
		check(#grid == Plan.Count and safe >= 1 and safe <= r.Colors, "grid of round " .. round)
		check(way <= Plan.Reach(round), "everybody can make round " .. round)
	end
	print(("round %d: %.1f s, %d colours, longest way %.0f of %.0f studs"):format(round, r.Show, r.Colors, worst, Plan.Reach(round)))
end
check(#Plan.TilesAt(Plan.TilePos(1), 0) == 1 and Plan.TilesAt(Plan.TilePos(1), 0)[1] == 1, "tile under the feet")
check(#Plan.TilesAt(V3.new(0, 0, 0), C.Slack) == 4 and #Plan.TilesAt(V3.new(Plan.Half + 5, 0, 0), C.Slack) == 0, "corner and frame")
local own = w.averageOf(Config.BiomeCrates.candy)
local lastRounds, lastWorth = 0, 0
for _, p in C.Prizes do
	check(p.Rounds > lastRounds and p.Rounds <= #C.Rounds, "prizes in order")
	lastRounds = p.Rounds
	if p.Crate then
		local worth = w.averageIncome(p.Crate)
		print(("%d rounds: %s, %.0f%% of a free Candy Land crate"):format(p.Rounds, p.Crate, worth / own * 100))
		check(not Config.Crates[p.Crate].RobuxProduct and worth > lastWorth, "better crate for more rounds")
		lastWorth = worth
	end
end
check(lastRounds == #C.Rounds and lastWorth > own, "the top prize is for all rounds and beats a free crate")
check(Plan.Prize(1) == nil and Plan.Prize(3) == C.Prizes[1] and Plan.Prize(99) == C.Prizes[#C.Prizes], "prize steps")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local map = w.inst("Folder", "Map", w.workspace)
local stageModel = w.inst("Model", "CrunchStage", map)
local tiles = {}
for i = 1, Plan.Count do
	tiles[i] = w.inst("Part", "CrunchTile_" .. i, stageModel)
end
w.inst("Part", "CrunchSign", stageModel)
local Service = w.load("ColorCrunchService")
Service:Init()
local state = w.replicated:FindFirstChild("ColorCrunchState")
check(state and state:GetAttribute("Phase") == "Idle", "starts idle")
local FLOOR = CENTER + Plan.Stage + V3.new(0, Plan.Deck + 3, 0)
local function phase(): string return state:GetAttribute("Phase") end
local function waitFor(name: string, each: (() -> ())?)
	for _ = 1, 4000 do
		if phase() == name then return end
		w.run(Service, 0.1, each)
	end
	check(false, "phase " .. name .. " never came")
end
local function tileOf(color: number, want: boolean): number
	local grid = state:GetAttribute("Grid")
	for i = 1, Plan.Count do
		if (tonumber(string.sub(grid, i, i)) == color) == want then return i end
	end
	return 1
end
local function goTo(p: any, right: boolean)
	w.move(p, FLOOR + Plan.TilePos(tileOf(state:GetAttribute("Safe"), right)))
end

-- nobody on the floor: the game is called off
local far = w.player("Far", V3.new(0, 5, 0))
local low = w.player("Low", V3.new(0, 5, 0), 3)
waitFor("Warn")
check(w.told(far, "COLOR CRUNCH") and not w.told(low, "COLOR CRUNCH"), "only players who can enter are invited")
waitFor("Idle")
check(state:GetAttribute("Round") == 0, "no players, no game")
local before = #w.messages
waitFor("Warn")
check(#w.messages == before, "far players are not invited to every game")

-- a champion, one who fails in round 3, a thief, a driver and one below the level
local pro, mid = w.player("Pro", FLOOR), w.player("Mid", FLOOR + V3.new(20, 0, 0))
local thief, driver, kid = w.player("Thief", FLOOR), w.player("Driver", FLOOR), w.player("Kid", FLOOR, 5)
thief:SetAttribute("CarryingInfluencer", "uid")
driver.Character:FindFirstChildOfClass("Humanoid").SeatPart = {}
waitFor("Mix")
check(state:GetAttribute("Alive") == 2 and pro:GetAttribute("InColorCrunch") and pro.Character:GetAttribute("InColorCrunch"), "two players joined")
check(w.told(thief, "loot home") and w.told(driver, "Get out of your car") and w.told(kid, "level 28"), "the others are told why")
check(state:GetAttribute("Safe") == 0, "the colour is a secret during the mix")
for round = 1, #C.Rounds do
	waitFor("Show")
	check(state:GetAttribute("Round") == round and state:GetAttribute("Safe") > 0, "round " .. round .. " calls a colour")
	goTo(pro, true)
	if mid:GetAttribute("InColorCrunch") then goTo(mid, round < 3) end
	waitFor("Fall")
	local safe, grid = state:GetAttribute("Safe"), state:GetAttribute("Grid")
	for i, t in tiles do
		local stays = tonumber(string.sub(grid, i, i)) == safe
		check(t.CanCollide == stays and (t.Transparency == 0) == stays, "only the called colour stays")
	end
	w.run(Service, C.CheckAfter + 0.2)
	check(pro:GetAttribute("ColorCrunchRounds") == round, "round " .. round .. " counted")
	if round == 3 then
		check(not mid:GetAttribute("InColorCrunch") and w.cash[mid] == math.max(C.Prizes[1].CashMin, 100 * C.Prizes[1].CashSeconds), "out in round 3 with the prize for 2")
		check(w.fame[mid] == 2 * C.FamePerRound and #w.crates == 0, "fame for 2 rounds, no crate yet")
	end
	if round < #C.Rounds then
		waitFor("Mix")
		check(tiles[1].CanCollide and tiles[Plan.Count].CanCollide, "the floor is back")
	end
end
waitFor("Idle")
local top = C.Prizes[#C.Prizes]
check(#w.crates == 1 and w.crates[1].Id == top.Crate and w.crates[1].Opts.Owner == pro and w.crates[1].Model:GetAttribute("NoDrones"), "the champion gets the top crate, reserved")
check(math.abs((w.crates[1].At - CENTER - Plan.Stage).Magnitude - Plan.PrizeRadius) < 0.1, "next to the stage")
check(w.cash[pro] >= top.CashMin and w.fame[pro] == #C.Rounds * C.FamePerRound, "cash and fame")
check(not pro:GetAttribute("InColorCrunch") and not pro.Character:GetAttribute("InColorCrunch"), "free again")
check(tiles[1].CanCollide and tiles[1].Transparency == 0, "the stage is whole again")

-- leaving in the middle: BASE button, leaving the game
for _, p in { thief, driver, kid, mid } do w.kick(p) end
w.move(pro, FLOOR)
check(Service.ForceStart(5) == true, "dev start")
waitFor("Mix")
w.move(pro, V3.new(0, 5, 80))
check(Service.ForceStart(2, pro), "dev restart in the middle of a game")
check(phase() == "Warn" and not pro:GetAttribute("InColorCrunch"), "the old game is gone")
w.run(Service, 2.2)
check(phase() == "Mix" and pro:GetAttribute("InColorCrunch"), "on the floor and playing after 2 s")
w.move(pro, V3.new(0, 5, 0))
w.run(Service, 0.2)
check(not pro:GetAttribute("InColorCrunch") and phase() == "Idle", "went home: out, game over")
w.move(pro, FLOOR)
check(Service:ForceStart(5), "colon call works")
waitFor("Mix")
w.kick(pro)
w.run(Service, 0.2)
check(phase() == "Idle", "left the game: game over")

-- stepping on the floor starts the game; after a played one the floor rests
local function sign(): string
	return stageModel:FindFirstChild("CrunchSign"):FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel").Text
end
w.run(Service, 0.2)
check(string.find(sign(), "NEXT GAME"), "the sign counts the rest down")
local amy = w.player("Amy", FLOOR)
local since = w.clock
waitFor("Warn")
check(w.clock - since > C.Cooldown - 3 and w.clock - since <= C.Cooldown + 1, "no new game before the rest is over")
since = w.clock
w.run(Service, 0.2)
check(string.find(sign(), "STARTS IN"), "the sign counts down to the start")
waitFor("Mix")
check(math.abs(w.clock - since - C.StartSeconds) < 0.5 and amy:GetAttribute("InColorCrunch"), "starts StartSeconds after stepping on")
w.move(amy, V3.new(0, 5, 0))
w.run(Service, C.Cooldown + 1)
check(phase() == "Idle" and string.find(sign(), "STEP ON"), "ready again: the sign says how to start")
w.move(amy, FLOOR)
w.run(Service, 0.2)
check(phase() == "Warn", "one step is enough")
w.move(amy, V3.new(0, 5, 0))
waitFor("Idle")
w.move(amy, FLOOR)
w.run(Service, 0.2)
check(phase() == "Warn", "a countdown nobody waited for costs no rest")
w.move(amy, V3.new(0, 5, 0))
waitFor("Idle")
w.kick(amy)
local rob = w.player("Rob", FLOOR)
rob:SetAttribute("CarryingInfluencer", "uid")
w.run(Service, 5)
check(phase() == "Idle" and w.told(rob, "loot home"), "a thief does not start it and hears why")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
