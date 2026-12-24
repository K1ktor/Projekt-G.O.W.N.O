-- Ban Hammer + the shared weapon core (CombatService kit, dummies, knock) on a fake Roblox.
-- Run from the repo root with Lune: `lune run tests/weapon_ban_hammer_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

if process.args[1] ~= "client" then
	World.Start("server", "ban_hammer")
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -6))
	local c = World.Player("C", V3.new(0, 3, 40))
	World.Step(0.5)
	World.Equip(a, "ban_hammer")
	World.Action(a, "ban_hammer", "Smash", V3.new(0, 3, -10))
	World.Step(0.3)
	check(World.Combat.IsKnocked(b), "smash knocks the player in front")
	check(not World.Combat.IsKnocked(c), "smash does not reach behind")
	check(#World.Of("HitConfirm") == 1, "attacker gets one confirm")
	World.Step(1)
	check(World.Root(b).Position.Z < -20, "victim flies away, got " .. tostring(World.Root(b).Position))
	World.Step(1)
	check(not World.Combat.IsKnocked(b), "victim is up again")

	-- leap + slam on a dummy and a thief
	World.Carrying[c] = true
	local d = World.Dummy(V3.new(6, 3, 0))
	World.Clear()
	World.Action(a, "ban_hammer", "Slam")
	World.Step(0.1)
	check(not d.Down, "slam without a leap does nothing")
	World.Root(c).CFrame = World.CFrame.new(-6, 3, 0)
	World.Action(a, "ban_hammer", "Leap")
	World.Action(a, "ban_hammer", "Slam")
	World.Step(0.1)
	check(d.Down and World.Cash[a] and World.Cash[a] > 0, "slam kills the dummy and pays")
	check(c.Character.Humanoid.Health == 25 and not World.Combat.IsKnocked(c), "thief is hurt, not knocked")

	-- own base is safe; garbage payloads are ignored
	World.Step(4)
	World.Plots(function()
		return b
	end)
	World.Root(b).CFrame = World.CFrame.new(0, 3, -6)
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false } do
		World.Action(a, "ban_hammer", "Smash", bad)
	end
	World.Action(a, "ban_hammer", "Smash", V3.new(0, 3, -10))
	World.Step(0.3)
	check(not World.Combat.IsKnocked(b), "safe in the own base")

	-- a rocket on the core path: flies, can be caught, explodes on a wall
	World.Plots(function()
		return nil
	end)
	World.Box(V3.new(0, 10, -60), V3.new(40, 20, 2))
	World.Root(b).CFrame = World.CFrame.new(4, 3, -56)
	World.Equip(a, "drama_rocket")
	World.Shared.Parent.Remotes.WeaponFire.OnServerEvent:Fire(a, "drama_rocket", V3.new(0, 3, -60))
	World.Step(1.5)
	check(World.Combat.IsKnocked(b), "rocket explodes next to the player")
	World.Leave(a)
	World.Step(8)
	World.Finish("ban hammer server")
else
	World.Start("client", "ban_hammer")
	World.Press("Primary", V3.new(0, 3, -10))
	check(#World.Of("WeaponAction") == 1 and World.Sent[1].Args[2] == "Smash", "click sends Smash")
	World.Release("Primary")
	World.Press("Primary")
	check(#World.Of("WeaponAction") == 1, "cooldown on the client")
	World.Step(0.8)
	World.Press("Alt", V3.new(0, 3, -30))
	World.Step(0.3)
	check(World.Root(World.Me).Position.Y > 8, "leap goes up")
	World.Step(1.5)
	local last = World.Of("WeaponAction")
	check(last[#last].Args[2] == "Slam", "landing sends Slam")
	World.Fx("ban_hammer", "Slam", World.Player("B", V3.new(9, 3, 0)), V3.new(9, 3, 0))
	World.Step(1)
	local J = World.Me.Character.UpperTorso.RightShoulder
	check((J.Transform.Position).Magnitude == 0 and J.Transform == World.CFrame.new(), "arm is back at rest")
	World.Finish("ban hammer client")
end
