-- Roast battles: texts, rules, how strong the kitchen rivals are, and the whole server flow on a fake Roblox (waiting,
-- answering, picking, cheering, giving up, rewards that can't be farmed). `lune run tests/roast_test` from the repo root.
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

local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.zero, HalfX = 900, HalfZ = 340 })
w.players.PlayerAdded = { Connect = function() end }
local reports = {}
w.registry.HomeService = { BusyReason = function(_, p) return p.busy end }
w.registry.NewsService = { Report = function(_, kind, p, vars) table.insert(reports, { kind, p, vars }) end }
w.registry.DataService.Get = function(_, p) return p.data end
w.registry.StatsService = { Add = function(_, p, key) p.data.Stats[key] = (p.data.Stats[key] or 0) + 1 end }
w.registry.InfluencerService.GetPlaced = function() return { { Uid = "a" } } end
local service, Config, Plan = w.load("RoastService"), w.load("Config"), w.load("RoastPlan")
local C = Config.Roast
service:Init()
local state = w.replicated:FindFirstChild("RoastState")
local function get(k) return state:GetAttribute(k) end
local function ask(p, ...) w.clock += 1 w.remote("Roast").OnServerEvent:Fire(p, ...) end
local SPAWN = V3.new(0, 3, 44)
local ids = 0
local function join(name: string, at: any?): any
	local p = w.player(name, at or SPAWN)
	ids += 1
	p.Parent, p.UserId = w.players, ids
	p.data = { Stats = {}, Influencers = { a = { Id = "mrfeast", Mutation = "Gold", Copies = 3 }, b = { Id = "ksy", Mutation = "Normal", Copies = 1 } } }
	return p
end
local function untilPhase(name: string, limit: number?): boolean
	for _ = 1, (limit or 60) * 5 do
		if get("Phase") == name then return true end
		w.run(service, 0.2)
	end
	return get("Phase") == name
end

----------------------------------------------------------------------
-- Texts
----------------------------------------------------------------------
local seen, count = {}, 0
local BAD = { "ugly", "fat", "stupid", "dumb", "idiot", "hate", "kill", "die", "mom", "dad", "girl", "boy", "old", "poor", "god", "face", "body", "fat", "skin", "hair" }
local function line(text: string)
	count += 1
	check(#text > 0 and #text <= Plan.MAX_LENGTH and not text:find("[^\32-\126]"), "line: " .. text)
	check(not seen[text], "said twice: " .. text)
	seen[text] = true
	for word in text:lower():gmatch("%a+") do
		check(not table.find(BAD, word), `not silly: "{word}" in "{text}"`)
	end
end
for _, t in Plan.Topics do
	check(#t.Lines >= 10, "too few lines about " .. t.Id)
	for _, text in t.Lines do line(text) end
end
for _, lists in { Plan.Reactions, Plan.JudgeLines, { Plan.WinLines, Plan.LoseLines, Plan.DrawLines } } :: { any } do
	for _, list in lists do
		for _, text in list do line(text) end
	end
end
print(count .. " lines")

----------------------------------------------------------------------
-- Places
----------------------------------------------------------------------
for _, side in Plan.Sides do
	local at = Plan.ManagerSpot(side)
	check(Plan.AtPit(at + V3.new(0, 3, 0)), "managers stand outside of the pit")
	check(at.Z < -284 and at.Z > -300, "managers stand on the road or in the stage: " .. at.Z)
	local toOther = (Plan.Spot(Plan.Other(side)).Position - Plan.Spot(side).Position).Unit
	check(Plan.Spot(side).LookVector:Dot(toOther) > 0.5, side .. " doesn't look at the rival")
	check(Plan.Spot(side).LookVector.Z > 0.3, side .. " turns its back to the crowd")
end
check(not Plan.AtPit(SPAWN), "the spawn is not at the pit")

----------------------------------------------------------------------
-- Rules
----------------------------------------------------------------------
local rnd = function(n) return math.random(1, n) end
for _ = 1, 2000 do
	local weak = Plan.NewWeak(rnd)
	check(weak.Sore ~= weak.Boring and table.find(weak.Hint, weak.Sore) and weak.Hint[1] ~= weak.Hint[2], "hint")
	check(not table.find(weak.Hint, weak.Boring), "the hint must not name the boring topic")
	local said = {}
	for round = 1, C.Rounds do
		local hand = Plan.Hand(weak, round, said, rnd)
		local topics = {}
		for _, n in hand do
			check(Plan.Lines[n] and not table.find(said, n), "a line twice")
			topics[Plan.Lines[n].Topic] = true
		end
		local different = 0
		for _ in topics do different += 1 end
		check(#hand == C.Choices and different == C.Choices, "three topics")
		check(topics[weak.Sore], "the sore spot is always in the hand")
		check(round > 1 or (topics[weak.Hint[1]] and topics[weak.Hint[2]]), "round 1 has both topics of the hint")
		table.insert(said, hand[rnd(#hand)])
	end
end
local weak = { Sore = "wifi", Boring = "jokes", Hint = { "wifi", "cooking" } }
local wifi, jokes, cooking = Plan.FirstLine.wifi, Plan.FirstLine.jokes, Plan.FirstLine.cooking
local function score(...) local n, kind = Plan.Score(...) return `{n}{kind}` end
check(score(wifi, weak, nil, {}, 1) == "3Crit" and score(jokes, weak, nil, {}, 1) == "1Meh" and score(cooking, weak, nil, {}, 1) == "2Ok", "points")
check(score(wifi, weak, "wifi", {}, C.Rounds) == "8Crit" and score(cooking, weak, "cooking", {}, 1) == "3Ok", "wish and double")
check(score(wifi, weak, nil, { wifi + 1 }, 1) == "2Crit" and score(cooking, weak, nil, { cooking + 1 }, 1) == "1Old" and score(jokes, weak, nil, { jokes + 1 }, 1) == "0Old", "repeats")

-- how often a player wins: "any" taps any button, "clever" uses hint, wish and repeats
local function battle(skillA: any, skillB: any): number
	local sides = {}
	for i = 1, 2 do sides[i] = { Weak = Plan.NewWeak(rnd), Said = {}, Score = 0, Knows = nil } end
	for round = 1, C.Rounds do
		local wish = Plan.Topics[rnd(#Plan.Topics)].Id
		for i, skill in { skillA, skillB } do
			local me, victim = sides[i], sides[3 - i]
			local hand = Plan.Hand(victim.Weak, round, me.Said, rnd)
			local best = rnd(#hand)
			if skill == "clever" then
				local top = -1
				for k, n in hand do
					local topic = Plan.Lines[n].Topic
					local hope = if me.Knows then (if topic == me.Knows then 3 else 1.75) elseif table.find(victim.Weak.Hint, topic) then 2.5 else 1.75
					for _, s in me.Said do if Plan.Lines[s].Topic == topic then hope -= 1 end end
					hope += if topic == wish then 1 else 0
					if hope > top then top, best = hope, k end
				end
			elseif type(skill) == "number" and math.random() < skill then
				for k in hand do
					if (Plan.Score(hand[k], victim.Weak, wish, me.Said, round)) > (Plan.Score(hand[best], victim.Weak, wish, me.Said, round)) then best = k end
				end
			end
			local gain, kind = Plan.Score(hand[best], victim.Weak, wish, me.Said, round)
			me.Score += gain
			local topic = Plan.Lines[hand[best]].Topic
			if table.find(victim.Weak.Hint, topic) then
				me.Knows = if kind == "Crit" then topic else victim.Weak.Hint[if victim.Weak.Hint[1] == topic then 2 else 1]
			end
			table.insert(me.Said, hand[best])
		end
	end
	return sides[1].Score - sides[2].Score
end
local rate = {}
for _, r in Plan.Rivals do
	for _, how in { "any", "clever" } do
		local won, drawn = 0, 0
		for _ = 1, 6000 do
			local d = battle(how, r.Skill)
			won += if d > 0 then 1 else 0
			drawn += if d == 0 then 1 else 0
		end
		rate[r.Id .. how] = won / 6000
		print(("%s player vs %s: wins %.0f%%, draws %.0f%%"):format(how, r.Name, won / 60, drawn / 60))
	end
end
check(rate.tonyany > 0.33 and rate.tonyclever > 0.6, "Tony must be beatable")
check(rate.sargeany < rate.tonyany and rate.sargeclever > 0.3, "Sarge is harder, but not unfair")
check(rate.tonyclever > rate.tonyany + 0.15, "thinking must pay")
check(#Plan.RivalsFor(0) == 1 and #Plan.RivalsFor(99) == #Plan.Rivals, "rivals show up with wins")

----------------------------------------------------------------------
-- Two players
----------------------------------------------------------------------
local ann, bob, fan, far = join("Ann"), join("Bob"), join("Fan", Plan.Stage * V3.new(0, 3, -20)), join("Far")
w.run(service, 1)
ask(ann, "Open", "zz")
ask(ann, "Open", 5)
ask(ann, "Answer", "a")
check(get("Phase") == "Idle", "started with nobody")
ann:SetAttribute("CarryingInfluencer", "x")
ask(ann, "Open", "a")
check(get("Phase") == "Idle" and w.told(ann, "loot home"), "loot thief teleported")
ann:SetAttribute("CarryingInfluencer", nil)
ask(ann, "Open", "a")
check(get("Phase") == "Wait" and Plan.AtPit(w.at(ann)) and ann:GetAttribute("RoastWaiting") and not ann:GetAttribute("InRoast"), "Ann waits")
ask(ann, "Answer", "b")
ask(bob, "Npc", "a")
check(get("Phase") == "Wait" and get("B") == nil, "nobody roasts themselves or jumps the queue")
ask(bob, "Answer", "b")
check(get("Phase") == "Intro" and ann:GetAttribute("InRoast") == "A" and bob:GetAttribute("InRoast") == "B", "Bob answers")
check(string.sub(get("A"), 1, 7) == "mrfeast" and string.sub(get("B"), 1, 3) == "ksy", "pictures")
check(get("ASore") == nil and #string.split(get("BHint"), ",") == 2, "only the hint is public")

check(untilPhase("Pick"), "round 1")
ask(ann, "Pick", 9)
ask(ann, "Pick", "1")
ask(ann, "Pick", 0 / 0)
ask(fan, "Pick", 1)
check(not get("APicked") and not get("BPicked"), "wrong picks")
ask(ann, "Pick", 2)
ask(ann, "Pick", 1)
check(ann:GetAttribute("RoastPick") == 2 and get("APicked") and get("ALine") == nil, "one pick, still a secret")
ask(fan, "Cheer", "B")
ask(fan, "Cheer", "B")
ask(far, "Cheer", "A")
ask(ann, "Cheer", "A")
check(get("BCheers") == 1 and get("ACheers") == nil, "one cheer per fan, only at the pit, not for yourself")
ask(bob, "Pick", 1)
w.run(service, 0.3)
check(get("Phase") == "SayA" and Plan.Lines[get("ALine")] ~= nil and get("BLine") == nil, "A first")
check(untilPhase("SayB") and get("BLine") ~= nil and untilPhase("Score"), "then B")
check(get("Crowd") == "B" and get("BScore") == get("BGain") + C.CrowdPoints and get("AScore") == get("AGain"), "the crowd gives a point")
check(untilPhase("Pick") and get("Round") == 2 and get("ALine") == nil and get("BCheers") == nil, "round 2 is clean")
ask(ann, "Pick", 1)
ask(bob, "Pick", 1)
w.run(service, 0.3)
check(get("Phase") == "SayB", "B starts round 2")
check(untilPhase("Pick") and get("Round") == 3, "round 3")
ask(ann, "Pick", 1)
check(untilPhase("End", 40), "a sleepy player doesn't stop the battle")
local winner = get("Winner")
check(winner == (if get("AScore") > get("BScore") then "A" elseif get("BScore") > get("AScore") then "B" else "Draw"), "winner")
check(get("ASore") and get("BSore"), "sore spots are revealed")
check(not ann:GetAttribute("InRoast") and not bob:GetAttribute("RoastHand"), "free to go")
local WIN, LOSE = math.max(C.WinCashMin, 100 * C.WinSeconds), math.max(C.LoseCashMin, 100 * C.LoseSeconds)
check(w.cash[ann] == (if winner == "A" then WIN else LOSE) and w.cash[bob] == (if winner == "B" then WIN else LOSE), "both are paid")
check(w.fame[fan] == C.FanFame and w.fame[far] == nil, "the fan gets Fame")
check(ann.data.Influencers.a.Copies == 3 and bob.data.Influencers.b, "nobody lost anything")
check((ann.data.Stats.RoastWins or 0) + (bob.data.Stats.RoastWins or 0) == (if winner == "Draw" then 0 else 1), "a win is counted")
check(#reports == (if winner == "Draw" then 0 else 1), "in the news")

----------------------------------------------------------------------
-- Friends can't farm it
----------------------------------------------------------------------
local function duel(a: any, b: any?): ()
	untilPhase("Idle")
	w.run(service, C.RestSeconds + 0.2)
	ask(a, if b then "Open" else "Npc", "a")
	if b then ask(b, "Answer", "a") end
	for _ = 1, C.Rounds do
		check(untilPhase("Pick"), "duel goes on")
		ask(a, "Pick", 1)
		if b then ask(b, "Pick", 1) end
		w.run(service, 8)
	end
	check(untilPhase("End"), "duel ends")
end
local before = w.cash[ann] + w.cash[bob]
duel(ann, bob)
check(w.cash[ann] + w.cash[bob] == before, "rematch pays nothing")
w.clock += C.PaidRest
duel(ann, bob)
check(w.cash[ann] + w.cash[bob] == before, "the same pair pays nothing for longer")
duel(ann)
check(w.cash[ann] > before - w.cash[bob], "but the kitchen does")
before = w.cash[ann]
duel(ann)
check(w.cash[ann] == before, "not twice in a row")

----------------------------------------------------------------------
-- Alone, giving up, leaving
----------------------------------------------------------------------
w.clock += C.PairRest
untilPhase("Idle")
w.run(service, C.RestSeconds + 0.2)
ask(far, "Open", "a")
w.run(service, C.WaitSeconds + 0.3)
check(get("Phase") == "Intro" and get("B") == "npc:tony" and get("BId") == 0, "nobody came: Toaster Tony")
check(untilPhase("End", 80), "a battle without a single tap ends")
check(w.cash[far] == nil and far.data.Stats.RoastWins == nil, "and pays nothing")

untilPhase("Idle")
w.run(service, C.RestSeconds + 0.2)
ask(far, "Open", "a")
w.move(far, SPAWN)
w.run(service, 0.3)
check(get("Phase") == "Idle" and not far:GetAttribute("RoastWaiting"), "walking away stops the waiting")

w.run(service, C.RestSeconds + 0.2)
ask(ann, "Open", "a")
ask(far, "Answer", "a")
check(untilPhase("Pick"), "another one")
w.kick(far)
far.Parent = nil
before = w.cash[ann]
w.run(service, 0.3)
check(get("Phase") == "End" and get("Winner") == "A" and get("Quit") == "Far", "who leaves, loses")
check(w.cash[ann] == before, "no pay for scaring somebody away in the first second")

check(service.ForceStart(bob) == true and get("Phase") == "Intro" and get("AId") == bob.UserId, "dev console: at once")
check(not ann:GetAttribute("InRoast"), "the old battle is gone")
check(w.warnings == 0, "no warnings")

if failed > 0 then
	print(failed .. " failed")
	process.exit(1)
end
print("roast_test: OK")
