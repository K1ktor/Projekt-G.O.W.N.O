-- Server boss KING CRABARAZZI: can a child dodge him, does a fight take the same time for 1 and 12 people, prizes, and the
-- whole server flow on a fake Roblox. Run from the repo root with Lune: `lune run tests/boss_test`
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

local SPEED: number
local DT = 0.1
math.randomseed(11)

local function newWorld(): any
	local w = Game.new({ Id = "hub", Name = "Hub", MinLevel = 0, Center = V3.zero, HalfX = 400, HalfZ = 400 })
	w.giants = {}
	w.registry.DummyService = {
		AddGiant = function(_, d) table.insert(w.giants, d) end,
		ClearGiants = function() table.clear(w.giants) end,
	}
	w.registry.HomeService = { BusyReason = function() return nil end }
	w.boss = w.load("BossService")
	w.Config, w.Plan = w.load("Config"), w.load("BossPlan")
	w.boss:Init()
	w.state = w.replicated:FindFirstChild("BossState")
	SPEED = w.Config.Game.NormalWalkSpeed
	w.registry.CombatService.Knock = function(_, p)
		if w.clock < (p.immune or 0) then return false end
		p.down, p.immune = w.clock + 1.5, w.clock + 3
		p.knocks = (p.knocks or 0) + 1
		return true
	end
	return w
end

-- a fighter: walks to the boss, hits as fast as the weapon allows, dodges what it notices after `reaction` seconds
local function bot(w: any, name: string, weapon: string, skill: { Reaction: number, Miss: number, Aim: number }, level: number?): any
	local p = w.player(name, w.Plan.JoinSpot(math.random()) + V3.new(0, 3, 0), level)
	p.Parent = w.players
	p.JumpAt, p.NextHit, p.damage = -9, 0, 0
	local tool = w.inst("Tool", "Tool", p.Character)
	tool:SetAttribute("WeaponId", weapon)
	local def = w.Config.Weapons[weapon]
	local B, Plan = w.Config.Boss, w.Plan
	local seen = 0
	local plans: { any } = {}
	p.think = function()
		local at = w.at(p)
		local ground = V3.new(at.X, 3 + Plan.Floor, at.Z)
		local now = w.clock
		for i = seen + 1, #w.fired do
			local e = w.fired[i]
			if e[1] == "BossAttack" and math.random() > skill.Miss then
				table.insert(plans, e[3])
			end
		end
		seen = #w.fired
		local goal: any = nil
		for i = #plans, 1, -1 do
			local a = plans[i]
			local hit = a.At + (if a.Kind == "Low" then 0 else B[a.Kind].Warn)
			if now > hit + (if a.Kind == "Flop" then 2 else 0) then
				table.remove(plans, i)
			elseif now >= a.At + skill.Reaction then
				local d = ground - Plan.FloorCenter
				d = V3.new(d.X, 0, d.Z)
				if a.Kind == "Phones" then
					for _, s in a.Spots do
						local off = V3.new(ground.X - s.X, 0, ground.Z - s.Z)
						if off.Magnitude < B.Phones.Radius + 1 then
							goal = ground + (if off.Magnitude > 0.1 then off.Unit else V3.xAxis) * 6
						end
					end
				elseif a.Kind == "Flash" and Plan.InFlash(ground, a.Dir) then
					local look = Plan.Dir(a.Dir)
					local side = V3.new(-look.Z, 0, look.X)
					goal = ground + side * (if side:Dot(d) >= 0 then 8 else -8)
				elseif a.Kind == "Flop" then
					if now < hit and d.Magnitude < Plan.Body + 6 then
						goal = ground + d.Unit * 6
					elseif now >= hit and now - p.JumpAt > 1 then
						-- jumps when the wave is close, not perfectly
						local reach = (d.Magnitude - Plan.Body) / B.Flop.Speed - (now - hit)
						if reach > 0 and reach < 0.25 + math.random() * 0.2 then
							p.JumpAt = now
						end
					end
				end
			end
		end
		if now < (p.down or 0) then
			return
		end
		local toBoss = Plan.FloorCenter - ground
		toBoss = V3.new(toBoss.X, 0, toBoss.Z)
		local range = math.min(def.Range or 10, 40)
		if not goal and toBoss.Magnitude > Plan.Body + range * 0.6 then
			goal = ground + toBoss.Unit * 5
		end
		local move = V3.zero
		if goal then
			local d = goal - ground
			d = V3.new(d.X, 0, d.Z)
			if d.Magnitude > 0.05 then
				move = d.Unit * math.min(SPEED * DT, d.Magnitude)
			end
		end
		local t = now - p.JumpAt
		local up = if t >= 0 and t < 0.51 then 50 * t - 98.1 * t * t else 0
		w.move(p, ground + move + V3.new(0, math.max(0, up), 0))
		if now >= p.NextHit and #w.giants > 0 and toBoss.Magnitude < Plan.Body + range then
			p.NextHit = now + def.Cooldown + 0.15 -- nobody clicks perfectly
			if math.random() < skill.Aim then
				w.giants[1].OnHit(p, def.Damage)
			end
		end
	end
	return p
end

local GOOD = { Reaction = 0.35, Miss = 0.1, Aim = 0.95 }
local KID = { Reaction = 0.7, Miss = 0.35, Aim = 0.8 }

local function fight(count: number, weapons: { string }, skill: any): (boolean, number, any, { any })
	local w = newWorld()
	local bots = {}
	for i = 1, count do
		table.insert(bots, bot(w, "P" .. i, weapons[(i - 1) % #weapons + 1], skill))
	end
	w.boss.ForceStart(nil, "crab")
	local from = w.clock
	while w.state:GetAttribute("Phase") == "Fight" and w.clock - from < 400 do
		w.run(w.boss, DT, function()
			for _, b in bots do
				b.think()
			end
		end)
	end
	check(w.warnings == 0, "no warnings")
	return w.state:GetAttribute("Phase") == "Down", w.clock - from, w, bots
end

local w0 = newWorld()
local Config, Plan = w0.Config, w0.Plan
local B = Config.Boss

----------------------------------------------------------------------
-- Every attack can be dodged on foot after noticing it 0.7 s late
----------------------------------------------------------------------
local walk = SPEED * (B.Phones.Warn - 0.7)
check(walk > B.Phones.Radius, ("phones: %.1f studs of time for %.1f"):format(walk, B.Phones.Radius))
local near = (Plan.Body + 8) * math.sin(math.rad(B.Flash.HalfAngle))
check(SPEED * (B.Flash.Warn - 0.7) > near, "flash: the middle of the cone near him can be left")
local air = 2 * math.sqrt(1 / 196.2 * 2 * (7.2 - B.Flop.Height)) -- s over the wave in a normal jump
check(air > 0.3, ("flop: %.2f s over the wave"):format(air))
check(Plan.Inside(Plan.JoinSpot(0) + V3.new(0, 3, 0)) and Plan.Inside(Plan.JoinSpot(1) + V3.new(0, 3, 0)), "JOIN lands on the platform")
check(Plan.Dist(Plan.JoinSpot(0.5)) > Plan.Body + 20, "JOIN lands away from him")

----------------------------------------------------------------------
-- Fights
----------------------------------------------------------------------
local starter = { Config.WeaponList[1].Id }
for _, id in starter do
	check(Config.Weapons[id].Price == 0 or Config.Weapons[id].Price == nil, "the first weapon is the free one")
end
local all = {}
for _, weapon in Config.WeaponList do
	if weapon.Id ~= "clickbait_trap" then
		table.insert(all, weapon.Id)
	end
end
for _, case in {
	{ "1 good, free weapon", 1, starter, GOOD },
	{ "1 kid, free weapon", 1, starter, KID },
	{ "4 kids, free weapon", 4, starter, KID },
	{ "12 kids, all weapons", 12, all, KID },
	{ "12 good, all weapons", 12, all, GOOD },
} :: { any } do
	local wins, seconds, knocks, low, high = 0, 0, 0, math.huge, 0
	local runs = 6
	for _ = 1, runs do
		local won, s, _, bots = fight(case[2], case[3], case[4])
		wins += if won then 1 else 0
		seconds += s
		for _, b in bots do
			knocks += b.knocks or 0
			local share = b:GetAttribute("BossShare") or 0
			low, high = math.min(low, share), math.max(high, share)
		end
	end
	seconds /= runs
	print(("%-22s wins %d/%d, %3.0f s, knocked %.1fx, share %.2f..%.2f"):format(case[1], wins, runs, seconds, knocks / runs / case[2], low, high))
	check(wins == runs, case[1] .. ": beaten")
	check(seconds > 45 and seconds < 165, case[1] .. ": length")
	check(low >= B.Prizes[2].Share, case[1] .. ": everybody who hits gets a crate")
	check(knocks / runs / case[2] < 14, case[1] .. ": not on the floor all the time")
end

----------------------------------------------------------------------
-- The rules
----------------------------------------------------------------------
do
	local w = newWorld()
	local a = bot(w, "Ann", "selfie_stick", GOOD)
	local loot = w.player("Loot", Plan.Around(1, 40) + V3.new(0, 3, 0))
	loot.Parent, loot.carrying = w.players, true
	local far = w.player("Far", V3.new(0, 3, 0))
	far.Parent = w.players
	w.boss.ForceStart(nil, "crab")
	w.run(w.boss, 20, a.think)
	check(a:GetAttribute("InBossFight") == true, "Ann fights")
	check(not loot:GetAttribute("InBossFight") and not loot.knocks, "people with loot are left alone")
	check(not far:GetAttribute("InBossFight") and not far.knocks, "the rest of the map is left alone")
	check(#w.giants == Plan.Segments, "he has a body")
	check(w.giants[1].OnHit(loot, 50) == false and w.giants[1].OnHit(far, 50) == false, "only fighters hurt him")
	local before = w.state:GetAttribute("Health")
	for _ = 1, 50 do
		w.giants[1].OnHit(a, 100)
	end
	w.run(w.boss, DT)
	check(before - w.state:GetAttribute("Health") < 0.12, "clicking 50 times in one moment is one hit")
	check(w.workspace:GetAttribute("BossActive") == true, "other events wait")

	-- again, in the middle of the fight
	w.boss.ForceStart(nil, "crab")
	check(w.state:GetAttribute("Health") == 1 and w.state:GetAttribute("Phase") == "Fight" and #w.giants == 0, "start again from the console")
	w.run(w.boss, 3)
	check(#w.giants == Plan.Segments, "one body, not two")

	-- nobody there: he leaves
	w.move(a, V3.new(0, 3, 0))
	w.move(loot, V3.new(0, 3, 0))
	w.run(w.boss, B.EmptySeconds + 2)
	check(w.state:GetAttribute("Phase") == "Gone" and #w.giants == 0, "an empty arena ends the fight")
	check(#w.crates == 0, "no prizes for nothing")
	w.run(w.boss, B.EndSeconds + 1)
	check(w.state:GetAttribute("Phase") == "Idle" and w.workspace:GetAttribute("BossActive") == nil, "back to normal")
	w.run(w.boss, B.Interval - 5)
	check(w.state:GetAttribute("Phase") == "Idle", "a break between fights")
	w.workspace:SetAttribute("CrownEndsAt", os.time() + 1000)
	w.run(w.boss, 30)
	check(w.state:GetAttribute("Phase") == "Idle", "waits for Crown Clash")
	w.workspace:SetAttribute("CrownEndsAt", nil)
	w.workspace:SetAttribute("CrownNextAt", os.time() + 20)
	w.run(w.boss, 30)
	check(w.state:GetAttribute("Phase") == "Idle", "waits for a Crown Clash that is announced already")
	w.workspace:SetAttribute("CrownNextAt", os.time() + 1000)
	w.run(w.boss, 12)
	check(w.state:GetAttribute("Phase") == "Warn", "warning")

	-- JOIN
	w.clock += 2
	w.remote("BossJoin").OnServerEvent:Fire(loot)
	check(not Plan.Inside(w.at(loot)) and w.told(loot, "loot"), "loot can't be carried in by teleport")
	w.remote("BossJoin").OnServerEvent:Fire(far)
	check(Plan.Inside(w.at(far)), "JOIN puts you on the platform")
	-- whoever stands under him is moved away
	w.move(far, Plan.FloorCenter + V3.new(2, 3, 0))
	w.run(w.boss, B.WarnSeconds + B.DropSeconds + 0.5)
	check(w.state:GetAttribute("Phase") == "Fight" and Plan.Dist(w.at(far)) > Plan.Body + 5, "he doesn't land on people")
	w.move(far, Plan.FloorCenter + V3.new(4, 5, 0))
	w.run(w.boss, 0.2)
	check(Plan.Dist(w.at(far)) > Plan.Body + 5, "nobody gets stuck inside him")
	w.move(far, Plan.FloorCenter + V3.new(0, 4, Plan.Body + 3))
	w.run(w.boss, 0.2)
	check(math.abs(Plan.Dist(w.at(far)) - Plan.Body - 3) < 0.1, "standing right next to him is fine")
	w.move(far, V3.new(0, 3, 0))
	w.remote("BossJoin").OnServerEvent:Fire(far)
	check(Plan.Inside(w.at(far)), "JOIN works during the fight")
	w.kick(far)
	w.run(w.boss, 5)
	check(w.warnings == 0, "leaving is fine")
end

-- prizes
do
	local won, _, w, bots = fight(2, starter, GOOD)
	check(won and #w.crates == 2, "a crate each")
	for _, c in w.crates do
		check(c.Opts.Owner ~= nil and Plan.Inside(c.At) and Plan.Dist(c.At) > Plan.Body + 4, "own crate on the free floor")
		check(not Config.Crates[c.Id].RobuxProduct, "no Robux crate")
	end
	check((w.fame[bots[1]] or 0) > 0, "Fame")
	for i, row in B.Crates do
		check(w.averageIncome(row.Big) > w.averageIncome(row.Small), "the big prize is bigger")
		check(i == 1 or row.MinLevel > B.Crates[i - 1].MinLevel, "rows in order")
		check(not Config.Crates[row.Big].RobuxProduct and not Config.Crates[row.Small].RobuxProduct, "no Robux crates")
	end
	check(Plan.Prize(1, false) == 2 and Plan.Prize(1, true) == 3 and Plan.Prize(0.01, true) == 0 and Plan.Prize(0.1, false) == 1, "prize steps")
end

if failed > 0 then
	print(failed .. " checks failed")
	process.exit(1)
end
print("ok")
