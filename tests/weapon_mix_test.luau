-- All weapon modules at once: players spam random (also garbage) actions at each other for a while.
-- Nothing may error, stay frozen, stay slow or leak. Run from the repo root: `lune run tests/weapon_mix_test [seed]`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
math.randomseed(tonumber(process.args[1]) or 1)

local ACTIONS: { [string]: { string } } = {}
for _, w in { "SelfieHook", "ClapbackGlove", "BassDrop", "DanceChallenge", "CloutVacuum", "DuetSwap", "BanHammer", "BananaRang", "GuardGoose", "BubbleBlaster", "ChickenFilter", "PianoDrop" } do
	local names = {}
	for name in string.gmatch(require("@lune/fs").readFile("src/server/Weapons/" .. w .. ".luau"), 'action == "(%w+)"') do
		table.insert(names, name)
	end
	for name in string.gmatch(require("@lune/fs").readFile("src/client/Weapons/" .. w .. ".luau"), 'kit%.Send%("(%w+)"') do
		table.insert(names, name)
	end
	assert(#names > 0, w .. " has no actions")
	ACTIONS[w] = names
end

World.Start("server")
local Config = World.Require(World.Shared.Config)
local ps = {}
for i = 1, 6 do
	ps[i] = World.Player("P" .. i, V3.new(i * 5, 3, (i % 2) * 6))
end
World.Dummy(V3.new(0, 3, 10))
World.Step(1)

local weapons = {}
for _, w in Config.WeaponList do
	if w.Module or w.Id == "drama_rocket" or w.Id == "buffer_ray" or w.Id == "clickbait_trap" or w.Id == "cancel_cannon" or w.Id == "confetti_cannon" then
		table.insert(weapons, w)
	end
end
local function near(): any
	return V3.new(math.random(-15, 45), math.random(0, 12), math.random(-20, 25))
end
local JUNK = { 0, "x", true, V3.new(0 / 0, 1, 1), V3.new(1e9, 0, 0), {}, V3.new(0, 0, 0) }
for _ = 1, 700 do
	for _, p in ps do
		if not p.Character or p.Character.Humanoid.Health <= 0 then
			World.Respawn(p, V3.new(math.random(0, 30), 3, 0))
			World.Step(0.3)
		end
		if math.random() < 0.05 then
			World.Equip(p, weapons[math.random(#weapons)].Id)
		end
		if math.random() < 0.01 then
			World.Carrying[p] = true
		end
		local root = p.Character.HumanoidRootPart
		if (root.Position - V3.new(15, 3, 0)).Magnitude > 60 and not root.Anchored then
			root.CFrame = World.CFrame.new(math.random(0, 30), 3, 0)
		end
		local tool = p.Character:FindFirstChildOfClass("Tool")
		local w = tool and Config.Weapons[tool:GetAttribute("WeaponId")]
		if w and w.Module then
			local payload: any = if math.random() < 0.15 then JUNK[math.random(#JUNK)] elseif math.random() < 0.2 then nil else near()
			World.Action(p, "Status", "Tap")
			World.Action(p, w.Id, ACTIONS[w.Module][math.random(#ACTIONS[w.Module])], payload)
		elseif w and math.random() < 0.2 then
			World.Shared.Parent.Remotes.WeaponFire.OnServerEvent:Fire(p, w.Id, near())
		end
	end
	World.Step(0.1)
end

for _, p in ps do
	p.Character.Humanoid:UnequipTools()
end
World.Step(100) -- everything placed times out
for _, p in ps do
	local char = p.Character
	if char and char.Humanoid.Health > 0 then
		check(not char.HumanoidRootPart.Anchored, p.Name .. " is still anchored")
		check(char.Humanoid.WalkSpeed == 20, p.Name .. " walks at " .. char.Humanoid.WalkSpeed)
		check(not char.Humanoid.PlatformStand, p.Name .. " still ragdolled")
		check(char:GetAttribute("StatusBusy") == nil, p.Name .. " still has an effect")
	end
end
-- traps stay until somebody steps in; the fake world never removes Explosions
for _, name in { "CombatFX", "BassSpeakers", "GuardGeese" } do
	local folder = World.Workspace:FindFirstChild(name)
	for _, thing in if folder then folder:GetChildren() else {} do
		check(thing.Name == "ClickbaitTrap" or thing:IsA("Explosion"), "leaked " .. thing.Name)
	end
end
World.Finish("weapon mix")
