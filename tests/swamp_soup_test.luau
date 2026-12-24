-- Grumble Swamp soup: rules, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/swamp_soup_test`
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

local CENTER = V3.new(-1810, 2, 960)
local w = Game.new({ Id = "swamp", Name = "Grumble Swamp", MinLevel = 24, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("SwampSoupPlan")
local C = Config.SwampSoup

----------------------------------------------------------------------
-- Rules + balance
----------------------------------------------------------------------
local own, frost, lava = w.averageOf(Config.BiomeCrates.swamp), w.averageOf(Config.BiomeCrates.frost), w.averageOf(Config.BiomeCrates.lava)
local top = w.averageIncome(C.Prizes[#C.Prizes].Crate)
print(("free crate: frost %.0f, swamp %.0f, lava %.0f; best soup prize %.0f"):format(frost, own, lava, top))
check(own > frost and own < w.averageOf(Config.BiomeCrates.candy) and own < lava, "free crates fit between the neighbours")
check(top > own and top < lava, "the full prize beats a free crate, not Lava Rift")
local last = 0
for _, p in C.Prizes do
	local worth = if p.Crate then w.averageIncome(p.Crate) else 0
	check(worth >= last and (not p.Crate or not Config.Crates[p.Crate].RobuxProduct), "prizes grow")
	last = worth
end
for players = 1, 12 do
	for _ = 1, 50 do
		local sum, kinds = 0, 0
		for kind, count in Plan.Recipe(players, math.random) do
			sum += count
			kinds += 1
			check(Plan.Ingredients[kind], "known ingredient")
		end
		check(sum == Plan.Total(players) and kinds == C.Kinds, "recipe adds up")
	end
end
check(Plan.Total(1) >= C.Prizes[#C.Prizes].Count, "alone you can get the best prize")
check(Plan.Total(3) / 3 >= C.Prizes[2].Count and Plan.Total(5) / 5 >= C.Prizes[2].Count, "five players still get a crate each")
for _, kind in Plan.Ingredients do
	check(#kind.Spots * 2 >= math.ceil(C.Max / C.Kinds), "enough spots")
	for _, s in kind.Spots do
		check(math.abs(s[2] + 60) > 25 and math.abs(s[1]) > 25 and math.abs(s[1]) < 340 and math.abs(s[2]) < 240, "spot not on a road")
		check((V3.new(s[1], 0, s[2]) - Plan.Pot).Magnitude > Plan.Reach + 10, "spot away from the pot")
	end
end

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local map = w.inst("Folder", "Map", w.workspace)
local boardPart = w.inst("Part", "SoupBoard", map)
local Service = w.load("SwampSoupService")
Service:Init()
local state = w.replicated:FindFirstChild("SwampSoupState")
local items = w.workspace:FindFirstChild("SwampIngredients")
local function phase(): string return state:GetAttribute("Phase") end
local function board(): string return boardPart:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel").Text end
local FAR = CENTER + V3.new(-300, 4, -200)

w.run(Service, 5)
check(phase() == "Nap" and #items:GetChildren() == 0, "nobody there: he sleeps, nothing lies around")
local ann = w.player("Ann", FAR)
w.run(Service, 0.3)
check(phase() == "Collect" and #items:GetChildren() == C.Kinds * 6, "somebody comes: he wants soup at once")
check(string.find(board(), "BRING THEM TO THE POT"), "the board says what to do")

local function total(prefix: string): number
	local sum = 0
	for i in Plan.Ingredients do sum += state:GetAttribute(prefix .. "_" .. i) end
	return sum
end
local function pick(p: any, count: number)
	for _ = 1, count do
		local before = p:GetAttribute("SoupItems") or 0
		-- spread over the kinds that are still missing
		local best, most = nil, 0
		for _, m in items:GetChildren() do
			local k = m:GetAttribute("Kind")
			local missing = state:GetAttribute("Need_" .. k) - state:GetAttribute("Have_" .. k) - (p.bag and p.bag[k] or 0)
			if missing > most then best, most = m, missing end
		end
		if not best then return end
		p.bag = p.bag or {}
		local k = best:GetAttribute("Kind")
		p.bag[k] = (p.bag[k] or 0) + 1
		w.move(p, best:GetPivot().Position)
		w.run(Service, 0.1)
		check((p:GetAttribute("SoupItems") or 0) == before + 1, "walking over it picks it up")
		w.move(p, FAR)
	end
end
local function pour(p: any)
	w.move(p, CENTER + Plan.Pot + V3.new(0, 4, -22))
	w.run(Service, 0.1)
	p.bag = nil
	check(p:GetAttribute("SoupItems") == nil and not p.Character:FindFirstChild("SoupItems"), "hands empty after the pot")
	w.move(p, FAR)
end

pick(ann, 3)
check(ann.Character:FindFirstChild("SoupItems"), "you see them on the head")
w.move(ann, items:GetChildren()[1]:GetPivot().Position)
w.run(Service, 0.1)
check(ann:GetAttribute("SoupItems") == 3 and w.told(ann, "carry only 3"), "three at a time")
pour(ann)
check(total("Have") == 3 and w.told(ann, "more for a"), "in the pot, and he says what is next")
-- things that must not work
w.run(Service, 5) -- one reminder per 4 s
ann.carrying = true
w.move(ann, items:GetChildren()[1]:GetPivot().Position)
w.run(Service, 0.1)
check(not ann:GetAttribute("SoupItems") and w.told(ann, "hands are full"), "not with a crate in the hands")
ann.carrying = false
local bob = w.player("Bob", items:GetChildren()[1]:GetPivot().Position, 3)
w.run(Service, 0.1)
check(not bob:GetAttribute("SoupItems"), "level gate")
w.kick(bob)
pick(ann, 1)
w.move(ann, V3.new(0, 5, 0))
w.run(Service, 0.1)
check(ann:GetAttribute("SoupItems") == nil, "off the island: items gone")
ann.bag = nil
w.move(ann, FAR)
pick(ann, 3)
pour(ann)
check(phase() == "Cook" and total("Have") == total("Need"), "pot full")
w.run(Service, C.CookSeconds + 0.3)
check(phase() == "Nap" and #w.crates == 1 and w.crates[1].Id == "galaxy" and w.crates[1].Opts.Owner == ann, "alone, all six: the best prize")
check(w.fame[ann] == 6 * C.FamePerItem and w.crates[1].Model:GetAttribute("NoDrones"), "fame, no drones")
check(#items:GetChildren() == 0 and string.find(board(), "HUNGRY AGAIN IN"), "nap: nothing to collect, the board counts down")
w.run(Service, C.NapSeconds - 2)
check(phase() == "Nap", "the nap can't be skipped")
w.run(Service, 3)
check(phase() == "Collect" and total("Have") == 0, "then a new soup")

-- two players: own prize each
local cat = w.player("Cat", FAR)
check(Service.ForceReset() and total("Need") == Plan.Total(2), "dev reset, bigger soup for two")
pick(cat, 1)
pour(cat)
while phase() == "Collect" do
	pick(ann, 3)
	pour(ann)
	w.run(Service, 1)
end
w.noRoom = true
w.run(Service, C.CookSeconds + 0.3)
check((w.cash[cat] or 0) >= C.Prizes[1].CashMin and (w.cash[ann] or 0) > 0, "one ingredient = cash; no room for a crate = cash")
-- everybody leaves in the middle
w.run(Service, C.NapSeconds + 1)
pick(ann, 1)
pour(ann)
w.kick(cat)
w.move(ann, V3.new(0, 5, 0))
w.run(Service, 25)
check(phase() == "Nap", "left alone: the soup starts over")
w.move(ann, FAR)
w.run(Service, 0.3)
check(phase() == "Collect" and total("Need") == Plan.Total(1) and total("Have") == 0, "fresh soup for one")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
