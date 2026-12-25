-- Server boss BARON SPINCYCLE: can a child dodge him, does feeding + hitting take a sane time for 1 to 12 people, the rules of
-- the socks, and the two bosses taking turns. Run from the repo root with Lune: `lune run tests/boss_washer_test`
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
local function flat(v: any): any
	return V3.new(v.X, 0, v.Z)
end

local DT = 0.1
math.randomseed(5)

local function newWorld(): any
	local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.zero, HalfX = 400, HalfZ = 400 })
	w.giants = {}
	w.registry.DummyService = {
		AddGiant = function(_, d) table.insert(w.giants, d) end,
		ClearGiants = function() table.clear(w.giants) end,
	}
	w.registry.HomeService = { BusyReason = function() return nil end }
	w.boss = w.load("BossService")
	w.Config, w.Arena, w.Plan = w.load("Config"), w.load("BossPlan"), w.load("WasherPlan")
	w.boss:Init()
	w.state = w.replicated:FindFirstChild("BossState")
	w.registry.CombatService.IsKnocked = function(_, p) return w.clock < (p.down or 0) end
	w.registry.CombatService.Knock = function(_, p)
		if w.clock < (p.immune or 0) then return false end
		p.down, p.immune = w.clock + 1.5, w.clock + 3
		p.knocks = (p.knocks or 0) + 1
		return true
	end
	return w
end

local function socksOf(w: any): { any }
	local out = {}
	for name, v in w.state._attrs do
		if string.find(name, "^Sock_") then
			local f = string.split(v, "|")
			table.insert(out, { At = V3.new(tonumber(f[1]), w.Arena.Floor, tonumber(f[2])), Lands = tonumber(f[3]), Name = name })
		end
	end
	return out
end

type Skill = { Reaction: number, Miss: number, Aim: number, Lazy: number }
-- a fighter: dodges, brings socks (some never do: Lazy), hits the door
local function bot(w: any, name: string, weapon: string, skill: Skill): any
	local p = w.player(name, w.Arena.JoinSpot(math.random()) + V3.new(0, 3, 0))
	p.Parent = w.players
	p.JumpAt, p.NextHit = -9, 0
	local tool = w.inst("Tool", "Tool", p.Character)
	tool:SetAttribute("WeaponId", weapon)
	local def = w.Config.Weapons[weapon]
	local W, Arena, Plan = w.Config.BossWasher, w.Arena, w.Plan
	local speed = w.Config.Game.NormalWalkSpeed
	local lazy = math.random() < skill.Lazy
	local plan: any, seen = nil, 0
	p.think = function()
		local at = w.at(p)
		local ground = V3.new(at.X, 3 + Arena.Floor, at.Z)
		local now = w.clock
		for i = seen + 1, #w.fired do
			local e = w.fired[i]
			if e[1] == "BossAttack" and e[3].Kind ~= "Eat" then
				plan = if math.random() > skill.Miss then e[3] else nil
			end
		end
		seen = #w.fired
		local him = w.state:GetAttribute("At")
		local d = flat(ground - him)
		local out = if d.Magnitude > 0.1 then d.Unit else V3.xAxis
		local goal: any = nil
		local a = plan
		if a and now >= a.At + skill.Reaction then
			if a.Kind == "Spin" and now < a.Ends then
				-- jumps when a jet is about to reach it
				local t = now - a.At - W.Spin.Warn
				if now - p.JumpAt > 0.7 and not Plan.InJet(ground, 0, a, t) and Plan.InJet(ground, 0, a, t + 0.15 + math.random() * 0.1) then
					p.JumpAt = now
				end
			elseif a.Kind == "Hop" and now < a.At + a.Warn and Plan.Dist(ground, a.To) < Plan.Body + W.Hop.Reach + 1 then
				local off = flat(ground - a.To)
				goal = ground + (if off.Magnitude > 0.1 then off.Unit else V3.xAxis) * 8
			elseif a.Kind == "Suck" and now < a.Ends and d.Magnitude < Plan.Body + W.Suck.Reach + 8 then
				goal = ground + out * 8
			elseif a.Kind == "Line" and not Plan.InGap(a, ground) then
				local side = Plan.LineSide(a.Dir)
				local me = flat(ground - Arena.Center):Dot(side)
				local front = Plan.LineAt(a, now - a.At - W.Line.Warn)
				if flat(ground - Arena.Center):Dot(Arena.Dir(a.Dir)) > front - 2 then
					local best = if math.abs(a.Gaps[1] - me) < math.abs(a.Gaps[2] - me) then a.Gaps[1] else a.Gaps[2]
					goal = ground + side * math.sign(best - me) * 6
				end
			end
		end
		if now < (p.down or 0) then
			return
		end
		local open = (w.state:GetAttribute("OpenUntil") or 0) > now
		local range = math.min(def.Range or 10, 40)
		if not goal and not open and not lazy then
			if p:GetAttribute("BossSock") then
				goal = him + V3.new(0, 0, 0)
			else
				local best = math.huge
				for _, s in socksOf(w) do
					local far = Plan.Dist(s.At, ground)
					if far < best then
						best, goal = far, s.At
					end
				end
			end
		end
		if not goal and d.Magnitude > Plan.Body + range * 0.6 then
			goal = him
		end
		local move = V3.zero
		if goal then
			local g = flat(goal - ground)
			if g.Magnitude > 0.05 then
				move = g.Unit * math.min(speed * DT, g.Magnitude)
			end
		end
		if a and a.Kind == "Suck" and now > a.At + W.Suck.Warn and now < a.Ends then
			move -= out * a.Pull * DT
		end
		local t = now - p.JumpAt
		local up = if t >= 0 and t < 0.51 then 50 * t - 98.1 * t * t else 0
		local to = ground + move
		-- his body is solid
		local off = flat(to - him)
		if off.Magnitude < Plan.Body + 1 then
			to = him + (if off.Magnitude > 0.1 then off.Unit else V3.xAxis) * (Plan.Body + 1) + V3.new(0, 3, 0)
		end
		local mid = flat(to - Arena.Center)
		if mid.Magnitude > Arena.Radius then
			to = Arena.FloorCenter + mid.Unit * Arena.Radius + V3.new(0, 3, 0)
		end
		w.move(p, to + V3.new(0, math.max(0, up), 0))
		if now >= p.NextHit and #w.giants > 0 and d.Magnitude < Plan.Body + range then
			p.NextHit = now + def.Cooldown + 0.15
			if math.random() < skill.Aim then
				w.giants[1].OnHit(p, def.Damage)
			end
		end
	end
	return p
end

local GOOD = { Reaction = 0.35, Miss = 0.1, Aim = 0.95, Lazy = 0 }
local KID = { Reaction = 0.7, Miss = 0.35, Aim = 0.8, Lazy = 0.25 }
local SOLO = { Reaction = 0.7, Miss = 0.35, Aim = 0.8, Lazy = 0 }

local function fight(count: number, weapons: { string }, skill: Skill): (boolean, number, any, { any }, number)
	local w = newWorld()
	local bots = {}
	for i = 1, count do
		table.insert(bots, bot(w, "P" .. i, weapons[(i - 1) % #weapons + 1], skill))
	end
	w.boss.ForceStart(nil, "washer")
	local from = w.clock
	while w.state:GetAttribute("Phase") == "Fight" and w.clock - from < 400 do
		w.run(w.boss, DT, function()
			for _, b in bots do
				b.think()
			end
		end)
	end
	local opened = 0
	for _, e in w.fired do
		opened += if e[1] == "BossAttack" and e[3].Kind == "Open" then 1 else 0
	end
	check(w.warnings == 0, "no warnings")
	return w.state:GetAttribute("Phase") == "Down", w.clock - from, w, bots, opened
end

local w0 = newWorld()
local Config, Arena, Plan = w0.Config, w0.Arena, w0.Plan
local B, W = Config.Boss, Config.BossWasher
local SPEED = Config.Game.NormalWalkSpeed

----------------------------------------------------------------------
-- Every attack can be dodged on foot after noticing it 0.7 s late
----------------------------------------------------------------------
check(SPEED * (W.Hop.Warn - 0.7) > Plan.Body + W.Hop.Reach, "hop: from the middle of the circle")
check((SPEED - W.Suck.RagePull) * W.Suck.Seconds + SPEED * (W.Suck.Warn - 0.7) > W.Suck.Reach, "suck: from his wall")
local air = 2 * math.sqrt(1 / 196.2 * 2 * (7.2 - W.Spin.Height))
check(air > 2 * W.Spin.Half / (Plan.Body * W.Spin.Speed) + 0.03, ("spin: %.2f s in the air at his wall"):format(air))
for _ = 1, 3000 do
	local yaw, a = math.random() * 7, math.random() * 7
	local him = Arena.FloorCenter + V3.new(math.sin(a), 0, math.cos(a)) * W.Hop.Away * math.random()
	local gaps = Plan.Gaps(yaw, him, math.random(), math.random())
	local side = Plan.LineSide(yaw)
	for i, gap in gaps do
		check(math.abs(gap) <= 60, "gap on the platform")
		check(math.abs(flat(him - Arena.Center):Dot(side) - gap) > Plan.Body + W.Line.Gap, "he doesn't block a gap")
	end
	local to = Plan.HopTo(him, Arena.FloorCenter + V3.new(math.sin(a * 3), 0, math.cos(a * 3)) * 70 * math.random())
	check(Arena.Dist(to) <= W.Hop.Away + 0.1 and Plan.Dist(to, him) > 12, "a real jump that stays on the platform")
	check(Plan.Dist(Arena.JoinSpot(math.random()), to) > Plan.Body + W.Hop.Reach, "never on people who just join")
	if failed > 0 then break end
end

----------------------------------------------------------------------
-- Fights
----------------------------------------------------------------------
local starter = { Config.WeaponList[1].Id }
local all = {}
for _, weapon in Config.WeaponList do
	table.insert(all, weapon.Id)
end
for _, case in {
	{ "1 good, free weapon", 1, starter, GOOD },
	{ "1 kid, free weapon", 1, starter, SOLO },
	{ "4 kids, free weapon", 4, starter, KID },
	{ "12 kids, all weapons", 12, all, KID },
	{ "12 good, all weapons", 12, all, GOOD },
} :: { any } do
	local wins, seconds, knocks, opens, low, high = 0, 0, 0, 0, math.huge, 0
	local runs = 8
	for _ = 1, runs do
		local won, s, _, bots, opened = fight(case[2], case[3], case[4])
		wins += if won then 1 else 0
		seconds += s
		opens += opened
		for _, b in bots do
			knocks += b.knocks or 0
			local share = b:GetAttribute("BossShare") or 0
			low, high = math.min(low, share), math.max(high, share)
		end
	end
	seconds /= runs
	print(("%-22s wins %d/%d, %3.0f s, choked %.1fx, knocked %.1fx, share %.2f..%.2f"):format(case[1], wins, runs, seconds, opens / runs, knocks / runs / case[2], low, high))
	check(wins >= runs - 1, case[1] .. ": beaten")
	check(seconds > 45 and seconds < 180, case[1] .. ": length")
	check(opens / runs >= 2, case[1] .. ": he chokes more than once")
	check(low >= B.Prizes[1].Share, case[1] .. ": everybody who tries gets a prize")
end

----------------------------------------------------------------------
-- The rules
----------------------------------------------------------------------
do
	local w = newWorld()
	local a = w.player("Ann", Arena.Around(0, 60) + V3.new(0, 3, 0))
	local loot = w.player("Loot", Arena.Around(1, 40) + V3.new(0, 3, 0))
	a.Parent, loot.Parent, loot.carrying = w.players, w.players, true
	w.registry.CombatService.Knock = function(_, p)
		if p.hittable then
			p.hittable = false
			return true
		end
		return false
	end
	w.boss.ForceStart(nil, "washer")
	w.run(w.boss, 3)
	check(#w.giants == Plan.Segments, "he has a body")
	check(w.state:GetAttribute("Need") == Plan.Need(1) and #socksOf(w) >= 2, "socks for one person")
	for _ = 1, 30 do
		w.run(w.boss, 1)
		w.giants[1].OnHit(a, 100)
	end
	check(w.state:GetAttribute("Health") == 1, "the closed door can't be hurt")
	check((a:GetAttribute("BossShare") or 0) > 0, "but it counts a little for the prize")
	check(#socksOf(w) <= Plan.Need(1) + 2, "not more socks than he can eat, " .. #socksOf(w))

	local function pick()
		for _ = 1, 100 do
			local s = socksOf(w)[1]
			if s and w.clock > s.Lands then
				w.move(loot, s.At + V3.new(0, 3, 0))
				w.move(a, s.At + V3.new(0, 3, 0))
				w.run(w.boss, DT)
				if a:GetAttribute("BossSock") then
					return
				end
			end
			w.run(w.boss, DT)
		end
	end
	pick()
	check(a:GetAttribute("BossSock") and not loot:GetAttribute("BossSock"), "only people in the fight carry socks")
	local n = #socksOf(w)
	w.move(a, Arena.Around(0, 66) + V3.new(0, 3, 0))
	a.hittable = true
	for _ = 1, 400 do -- until something hits
		if not a.hittable then break end
		w.move(a, w.state:GetAttribute("At") + V3.new(0, 3, Plan.Body + 20))
		w.run(w.boss, DT)
	end
	check(not a.hittable and not a:GetAttribute("BossSock") and #socksOf(w) >= n - 2, "a hit makes you drop it")
	for _ = 1, 40 do
		if (w.state:GetAttribute("OpenUntil") or 0) > w.clock then break end
		pick()
		w.move(a, w.state:GetAttribute("At") + V3.new(0, 3, Plan.Body + 3))
		w.run(w.boss, DT)
	end
	check((w.state:GetAttribute("OpenUntil") or 0) > w.clock, "he chokes")
	check(#socksOf(w) == 0 and not a:GetAttribute("BossSock"), "the floor is clean")
	w.giants[1].OnHit(a, 50)
	w.run(w.boss, DT)
	check(w.state:GetAttribute("Health") < 1, "now it hurts")
	local fired = #w.fired
	w.run(w.boss, W.OpenSeconds - 1)
	check(#w.fired == fired, "no attacks while he chokes")
	w.run(w.boss, 2)
	check(w.state:GetAttribute("Fed") == 0 and #socksOf(w) > 0, "and again")

	-- the body goes with him
	for _ = 1, 600 do
		w.run(w.boss, DT)
		if Arena.Dist(w.state:GetAttribute("At")) > 5 then break end
	end
	local at = w.state:GetAttribute("At")
	check(Arena.Dist(at) > 5 and math.abs(Plan.Dist(w.giants[1].Root.Position, at) - Plan.Body - 0.6) < 0.1, "his body jumps too")

	-- the other one in the middle of it
	pick()
	w.boss.ForceStart(nil, "crab")
	check(w.state:GetAttribute("Boss") == "crab" and #socksOf(w) == 0 and not a:GetAttribute("BossSock") and w.state:GetAttribute("Fed") == nil, "the crab doesn't inherit socks")
	w.run(w.boss, 3)
	check(#w.giants == Arena.Segments and Arena.Dist(w.giants[1].Root.Position) < Arena.Body + 1, "the crab is in the middle")
	w.move(a, V3.zero)
	w.move(loot, V3.zero)
	w.run(w.boss, B.EmptySeconds + B.EndSeconds + 5)
	check(w.state:GetAttribute("Phase") == "Idle" and w.state:GetAttribute("Boss") == "washer", "then it is the other one's turn")
	w.workspace:SetAttribute("ConcertActive", true)
	w.run(w.boss, B.Interval + 20)
	check(w.state:GetAttribute("Phase") == "Idle", "waits for a concert")
	w.workspace:SetAttribute("ConcertActive", nil)
	w.run(w.boss, 12)
	check(w.state:GetAttribute("Phase") == "Warn" and w.state:GetAttribute("Boss") == "washer", "warning")
	w.run(w.boss, B.WarnSeconds + 4)
	w.move(a, Arena.Around(0, 60) + V3.new(0, 3, 0))
	w.run(w.boss, DT)
	pick()
	w.kick(a)
	w.run(w.boss, 3)
	check(w.warnings == 0, "leaving with a sock is fine")
end

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("ok")
