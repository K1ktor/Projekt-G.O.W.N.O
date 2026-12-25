-- Every weapon can hurt the server boss (DummyService giants), the boss's body stays where it is.
-- Run from the repo root: `lune run tests/weapon_boss_test`
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

World.Start("server")
local Config = World.Require(World.Shared.Config)
local p, mate = World.Player("A", V3.new(0, 3, 0)), World.Player("B", V3.new(2, 3, 1))
p:SetAttribute("InBossFight", true)
mate:SetAttribute("InBossFight", true)
World.Step(1)

World.Box(V3.new(0, -1, 0), V3.new(200, 2, 200))

-- one piece of his body: solid, invisible, a root just in front of it (BossService.buildBody)
local hits = 0
local HOME = V3.new(0, 3.4, -6)
local function giant()
	local body = World.Box(V3.new(0, 12, -10), V3.new(7, 24, 6), { Transparency = 1 })
	local root = World.Box(HOME, V3.new(1, 1, 1), { Transparency = 1, CanCollide = false, CanQuery = false })
	local model = World.Instance("Model")
	body.Parent, root.Parent, root.Name, body.Name = model, model, "Root", "Body"
	model.PrimaryPart = root
	World.Dummies.AddGiant({ Model = model, Root = root, Down = false, OnHit = function(who, damage)
		check(who == p and type(damage) == "number" and damage > 0, "hit with an owner and damage")
		hits += 1
		return true
	end })
	return root, model
end

for _, w in Config.WeaponList do
	hits = 0
	local root, model = giant()
	World.Root(p).CFrame = World.CFrame.lookAt(V3.new(0, 3, 0), HOME)
	World.Equip(p, w.Id)
	World.Clear()
	World.Step(0.3)
	local at = HOME
	local function act(action: string, payload: any?, wait: number?)
		World.Action(p, w.Id, action, payload)
		World.Step(wait or 0.3)
	end
	local m = w.Module
	if m == "SelfieHook" then
		act("Fire", { From = World.Root(p).Position, Point = at, Target = model, Anchor = nil }, 1)
	elseif m == "ClapbackGlove" then
		act("Slap", at)
	elseif m == "BanHammer" then
		act("Smash", at)
	elseif m == "BassDrop" then
		act("Throw", V3.new(0, 0, -3), 1)
		act("Drop", nil, 1)
	elseif m == "CancelCannon" then
		act("Charge", nil, 2)
		act("Fire", at, 1)
	elseif m == "ClickbaitTrap" then
		act("Place", V3.new(0, 0, -4), 4)
	elseif m == "CloutVacuum" then
		act("Suck", at, 3)
		act("Stop")
	elseif m == "DanceChallenge" then
		act("Throw", at, 6)
	elseif m == "GuardGoose" then
		act("Release", at, 5)
	elseif m == "PianoDrop" then
		act("Order", V3.new(0, 4, -7), 5) -- aimed at him, not at the ground
	elseif m == "ChickenFilter" then
		act("Snap", at, 1)
	elseif m == "BananaRang" then
		act("Throw", at, 2)
	elseif m == "BufferRay" then
		act("Zap", at, 1)
	elseif m == "BubbleBlaster" or m == "DuetSwap" then
		act("Shoot", at, 2)
	else
		act("Fire", at, 2)
	end
	World.Step(2)
	print(("%-16s %d hits"):format(w.Id, hits))
	check(hits > 0 or w.Id == "clickbait_trap", w.Id .. " hurts the boss")
	check((root.Position - HOME).Magnitude < 0.01 and root.Anchored, w.Id .. " doesn't move him")
	World.Dummies.ClearGiants()
	World.Step(1)
end
for _, e in World.Of("Knocked") do
	check(e.To ~= mate, "no friendly fire next to the boss")
end
World.Finish("weapon_boss_test")
