-- Underburn bomb run: is the fire passable in time, reward balance + the whole server flow on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/bomb_run_test`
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

local CENTER = V3.new(2780, -52, 960)
local w = Game.new({ Id = "underburn", Name = "The Underburn", MinLevel = 42, Center = CENTER, HalfX = 420, HalfZ = 320 })
local Config, Plan = w.load("Config"), w.load("BombRunPlan")
local C = Config.BombRun
local SPEED = Config.Game.NormalWalkSpeed

----------------------------------------------------------------------
-- Balance
----------------------------------------------------------------------
local own, lava, cloud = w.averageOf(Config.BiomeCrates.underburn), w.averageOf(Config.BiomeCrates.lava), w.averageOf(Config.BiomeCrates.cloud)
print(("free crate: lava %.0f, underburn %.0f, cloud %.0f; prizes %.0f / %.0f"):format(lava, own, cloud, w.averageIncome(C.Prizes[2].Crate), w.averageIncome(C.Prizes[3].Crate)))
check(own > lava and own < cloud, "free crates fit between the neighbours")
check(w.averageIncome(C.Prizes[3].Crate) > w.averageIncome(C.Prizes[2].Crate), "prizes grow")
for _, p in C.Prizes do
	check(not p.Crate or not Config.Crates[p.Crate].RobuxProduct, "no Robux crates")
end
check(Plan.Health(1) >= C.Prizes[3].Count and Plan.Health(4) / 4 >= C.Prizes[2].Count, "alone the best prize, four players a crate each")

----------------------------------------------------------------------
-- The course: a careful child walks from plate to plate
----------------------------------------------------------------------
-- waits in front of each row, then goes when its slot (or a neighbour it can reach) is green long enough
local function walk(start: number, reaction: number, onMove: ((any, number) -> ())?): (boolean, number)
	local t, x, z = start, 0, Plan.Forge.Z + 4
	local stopZ = Plan.Vault.Z - Plan.Reach + 2
	local function go(dt: number, dx: number, dz: number): boolean
		t += dt
		x += dx * dt * SPEED
		z += dz * dt * SPEED
		local at = V3.new(x, 3, z)
		if onMove then onMove(at, t) end
		return not Plan.Hit(at, t)
	end
	local row = 1
	while z < stopZ do
		local wait = (Plan.Rows[row] or math.huge) - Plan.RowDepth / 2 - 2
		if z < wait then
			if not go(0.05, 0, 1) then return false, t - start end
		else
			-- the green plate now; crossing takes RowDepth + 4 studs
			local beat, into = Plan.Beat(t)
			local slot = Plan.Gap(row, beat)
			local goal = (slot - 0.5) * Plan.SlotWidth - Plan.HalfWidth
			local need = (Plan.RowDepth + 4) / SPEED
			if math.abs(x - goal) < Plan.SlotWidth / 2 - 2 and into > reaction and C.Beat - into + C.Slack > need then
				for _ = 1, math.ceil(need / 0.05) do
					if not go(0.05, 0, 1) then return false, t - start end
				end
				row += 1
			else
				-- stand where the next green plate will be
				local nextGoal = (Plan.Gap(row, beat + 1) - 0.5) * Plan.SlotWidth - Plan.HalfWidth
				local d = nextGoal - x
				if not go(0.05, if math.abs(d) > 1 then math.sign(d) else 0, 0) then return false, t - start end
			end
		end
		if t - start > 60 then return false, 60 end
	end
	return true, t - start
end
for _, reaction in { 0.1, 0.35 } do
	local good, worst, sum = 0, 0, 0
	for i = 0, 89 do
		local ok, took = walk(1000 + i * 0.1, reaction)
		if ok and took < C.Fuse then good += 1 end
		worst = math.max(worst, took)
		sum += took
	end
	print(("reaction %.2f s: %d/90 runs in time, average %.1f s, worst %.1f s, fuse %d s"):format(reaction, good, sum / 90, worst, C.Fuse))
	check(good >= 85, "the course can be done with a reaction of " .. reaction)
end
local straight = 0
for i = 0, 89 do -- running blindly through the middle must not work
	local alive, t = true, 1000 + i * 0.1
	for z = Plan.Forge.Z, Plan.PathTo, SPEED * 0.05 do
		t += 0.05
		alive = alive and not Plan.Hit(V3.new(0, 3, z), t)
	end
	if alive then straight += 1 end
end
print(("blind runs that survive: %d/90"):format(straight))
check(straight < 10, "you have to look")

----------------------------------------------------------------------
-- Server flow
----------------------------------------------------------------------
local map = w.inst("Folder", "Map", w.workspace)
local crate = w.inst("Part", "BombForge", map)
local board = w.inst("Part", "VaultBoard", map)
local door = w.inst("Model", "VaultDoor", map)
door.PrimaryPart = w.inst("Part", "Hub", door)
door.PrimaryPart.CFrame = roblox.CFrame.new(CENTER + Plan.Vault)
local Service = w.load("BombRunService")
Service:Init()
local state = w.replicated:FindFirstChild("BombRunState")
local prompt = crate:FindFirstChildOfClass("ProximityPrompt")
local function sign(): string return board:FindFirstChildOfClass("SurfaceGui"):FindFirstChildOfClass("TextLabel").Text end
local forge = CENTER + Plan.Forge + V3.new(0, 3, -10)

local ann = w.player("Ann", forge)
w.run(Service, 0.2)
check(state:GetAttribute("Phase") == "Sealed" and state:GetAttribute("Health") == Plan.Health(1), "sealed, sized for one")

local function deliver(p: any): boolean
	w.move(p, forge)
	w.run(Service, 2)
	prompt.Triggered:Fire(p)
	check(p:GetAttribute("CarryingBomb") and p.Character:FindFirstChild("LitBomb"), "bomb on the head")
	w.move(p, CENTER + Plan.Forge + V3.new(0, 3, 4))
	local ok = walk(w.clock, 0.1, function(at, t)
		if not p:GetAttribute("CarryingBomb") then return end
		w.clock = t
		w.move(p, CENTER + at)
		Service._step()
	end)
	return ok and not p:GetAttribute("CarryingBomb")
end
check(deliver(ann) and state:GetAttribute("Health") == Plan.Health(1) - 1 and w.told(ann, "Your hits: 1"), "first bomb hits the vault")
check(#w.knocks == 0, "unhurt")

-- the ways to lose a bomb
w.move(ann, forge)
w.run(Service, 1)
prompt.Triggered:Fire(ann)
w.run(Service, C.Fuse + 0.2)
check(#w.knocks == 1 and w.knocks[1][2] == C.KnockDamage and w.told(ann, "Too slow"), "fuse empty: boom")
check((w.at(ann) - CENTER - Plan.Forge).Magnitude < 20 and not ann:GetAttribute("CarryingBomb"), "back at the forge")
prompt.Triggered:Fire(ann)
w.move(ann, CENTER + Plan.Vault + V3.new(0, 3, -20))
w.run(Service, 0.1)
check(w.told(ann, "went out") and state:GetAttribute("Health") == Plan.Health(1) - 1, "teleport to the vault does not count")
w.move(ann, forge)
w.run(Service, 0.1)
prompt.Triggered:Fire(ann)
for x = 0, 40, 2 do w.move(ann, CENTER + V3.new(x, 3, -20)) w.run(Service, 0.1) end
for z = -20, 60, 2 do w.move(ann, CENTER + V3.new(40, 3, z)) w.run(Service, 0.1) end
check(w.told(ann, "between the walls") and not ann:GetAttribute("CarryingBomb"), "no way around the fire")
local hot = CENTER + V3.new(0, 3, Plan.Rows[1])
local before = #w.knocks
for _ = 1, 40 do
	if #w.knocks > before then break end
	w.move(ann, hot)
	w.run(Service, 0.1)
end
check(#w.knocks == before + 1 and w.told(ann, "Ouch, fire"), "fire burns without a bomb too")
w.move(ann, forge)
w.run(Service, 2)
ann.carrying = true
prompt.Triggered:Fire(ann)
check(not ann:GetAttribute("CarryingBomb") and w.told(ann, "hands are full"), "no bomb with a crate")
ann.carrying = false
local bob = w.player("Bob", forge, 3)
prompt.Triggered:Fire(bob)
check(not bob:GetAttribute("CarryingBomb") and w.told(bob, "level 42"), "level gate")
w.kick(bob)

-- open it
for _ = 2, Plan.Health(1) do
	check(deliver(ann), "delivered")
end
check(state:GetAttribute("Phase") == "Open" and #w.crates == 1 and w.crates[1].Id == "void" and w.crates[1].Opts.Owner == ann, "vault open: the best prize for all bombs")
check(w.fame[ann] == C.FamePerBomb * Plan.Health(1), "fame")
check((door:GetPivot().Position - CENTER - Plan.Vault).Magnitude > 20, "the door is off")
w.run(Service, 0.1)
check(string.find(sign(), "OPEN"), "sign")
w.move(ann, forge)
prompt.Triggered:Fire(ann)
check(not ann:GetAttribute("CarryingBomb") and w.told(ann, "New bombs in"), "rest: no bombs")
w.run(Service, C.RestSeconds + 0.2)
check(state:GetAttribute("Phase") == "Sealed" and (door:GetPivot().Position - CENTER - Plan.Vault).Magnitude < 0.1, "sealed again")

-- a second player makes it bigger, leaving mid-game repairs it
local cat = w.player("Cat", forge)
w.run(Service, 0.1)
check(state:GetAttribute("Health") == Plan.Health(2), "bigger vault for two")
check(deliver(cat), "Cat hits it")
w.kick(cat)
w.move(ann, V3.new(0, 5, 0))
w.run(Service, 25)
check(state:GetAttribute("Health") == Plan.Health(1), "left alone: repaired")
check(Service.ForceReset(), "dev reset")
check(w.warnings == 0, "no warnings")

print(if failed == 0 then "OK" else failed .. " failed")
process.exit(if failed == 0 then 0 else 1)
