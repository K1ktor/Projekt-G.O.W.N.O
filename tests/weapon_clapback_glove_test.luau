-- Clapback Glove on a fake Roblox. `lune run tests/weapon_clapback_glove_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local ID = "clapback_glove"
local AHEAD = V3.new(0, 3, -30)

if process.args[1] ~= "client" then
	World.Start("server", ID)
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -6))
	World.Step(0.5)
	World.Equip(a, ID)
	World.Equip(b, ID)
	local function act(p, action, payload)
		World.Action(p, ID, action, payload)
	end
	local function reset(ax, bx)
		World.Step(4)
		World.Root(a).CFrame = World.CFrame.new(ax or V3.new(0, 3, 0))
		World.Root(b).CFrame = World.CFrame.new(bx or V3.new(0, 3, -6))
		World.Root(a).AssemblyLinearVelocity, World.Root(b).AssemblyLinearVelocity = V3.zero, V3.zero
		World.Clear()
	end
	local function charged(p, seconds, aim)
		act(p, "Charge")
		World.Step(seconds)
		act(p, "Release", aim or AHEAD)
		World.Step(0.05)
	end
	local knocked = World.Combat.IsKnocked

	-- slaps: shove, third in a row knocks
	act(a, "Slap", AHEAD)
	World.Step(0.1)
	check(not knocked(b) and #World.Of("HitConfirm") == 1 and World.Root(b).Position.Z < -6.5, "a slap shoves, no knock")
	act(a, "Slap", AHEAD)
	World.Step(0.1)
	check(#World.Of("HitConfirm") == 1, "slap cooldown on the server")
	for _ = 1, 2 do
		World.Step(0.4)
		World.Root(b).CFrame = World.CFrame.new(0, 3, -6)
		act(a, "Slap", AHEAD)
	end
	World.Step(0.05)
	check(knocked(b), "third slap in a row knocks")
	reset(nil, V3.new(0, 3, 6))
	act(a, "Slap", AHEAD)
	World.Step(0.1)
	check(#World.Of("HitConfirm") == 0, "no hit behind")

	-- charge levels, measured by the server
	reset()
	act(a, "Release", AHEAD)
	World.Step(0.05)
	check(not knocked(b), "release without a charge does nothing")
	charged(a, 0.05)
	check(not knocked(b), "a tap is not a charge")
	World.Step(0.3)
	charged(a, 0.3)
	check(knocked(b), "level 1 knocks")
	World.Step(1.5)
	local near = math.abs(World.Root(b).Position.Z)
	check(#World.Of("WeaponFx", "HomeRun") == 0, "level 1 is no home run")
	reset()
	charged(a, 1.25)
	check(#World.Of("WeaponFx", "HomeRun") == 2, "everybody gets the home run")
	World.Step(3)
	local landed = World.Of("WeaponFx", "Landed")
	check(#landed == 2 and landed[1].Args[4].Meters > 45, "far: " .. tostring(landed[1] and landed[1].Args[4].Meters) .. " m")
	check(math.abs(World.Root(b).Position.Z) > near * 3, "level 3 flies much further than level 1")

	check(landed[1].Args[4].Meters <= 120 and World.Of("WeaponFx", "HomeRun")[1].Args[4].Perfect, "let go right at level 3: perfect")
	local perfect = landed[1].Args[4].Meters
	reset()
	charged(a, 2.5)
	World.Step(3)
	landed = World.Of("WeaponFx", "Landed")
	check(landed[1] and landed[1].Args[4].Meters < perfect * 0.85, "a late release flies less far")

	-- no home run into the void, a locked zone or a base
	for name, fn in {
		void = function()
			World.Workspace.Map.Floor.Size = V3.new(4000, 1, 120)
		end,
		zone = function()
			World.ZoneAt = function(p)
				return if p.Z < -60 then "lava" else "hub"
			end
			World.CanEnter = function(_, id)
				return id == "hub"
			end
		end,
		base = function()
			World.Plots(function(p)
				return if p.Z < -60 then a else nil
			end)
		end,
	} do
		reset()
		fn()
		charged(a, 1.25)
		World.Step(1.45)
		check(#World.Of("Knocked") == 1 and World.Root(b).Position.Z > -62, name .. " is safe, got " .. tostring(World.Root(b).Position))
		World.Workspace.Map.Floor.Size = V3.new(4000, 1, 4000)
		World.ZoneAt = function()
			return "hub"
		end
		World.Plots(function()
			return nil
		end)
	end

	-- a charge ends by itself, on unequip and when knocked
	reset()
	act(a, "Charge")
	World.Step(5)
	act(a, "Release", AHEAD)
	World.Step(0.05)
	check(not knocked(b) and #World.Of("WeaponFx", "Uncharge") == 1, "fizzles")
	act(a, "Charge")
	World.Step(0.5)
	World.Combat.Knock(a, nil)
	World.Step(3)
	act(a, "Release", AHEAD)
	World.Step(0.05)
	check(not knocked(b), "a knock ends the charge")

	-- parry
	reset()
	act(a, "Charge")
	World.Step(1.3)
	act(b, "Parry", V3.new(0, 3, 0))
	World.Step(0.1)
	act(a, "Release", AHEAD)
	World.Step(0.1)
	check(not knocked(b) and knocked(a), "parry gives it back")
	check(#World.Of("WeaponFx", "HomeRun") == 2, "a parried home run comes back as a home run")
	reset()
	act(b, "Parry", V3.new(0, 3, 0))
	World.Step(0.6)
	act(b, "Slap", V3.new(0, 3, 0))
	act(b, "Parry", V3.new(0, 3, 0))
	World.Step(0.05)
	check(#World.Of("WeaponFx", "Slap") == 0 and #World.Of("WeaponFx", "Parry") == 1, "a missed parry costs a second")
	charged(a, 0.4)
	check(knocked(b), "after the window hits land again")
	reset(nil, V3.new(0, 3, -6))
	act(a, "Parry", AHEAD)
	act(b, "Parry", V3.new(0, 3, 0))
	World.Combat.Knock(b, a)
	World.Step(0.1)
	check(not knocked(b) and knocked(a), "parry against parry: only one goes down, no loop")

	reset()
	local between = World.Box(V3.new(0, 5, -3), V3.new(20, 10, 1))
	act(b, "Parry", V3.new(0, 3, 0))
	World.Combat.Knock(b, a)
	World.Step(0.1)
	check(not knocked(b) and not knocked(a), "no clapback through a wall")
	between:Destroy()
	reset()
	b.Character.Humanoid.SeatPart = World.Env.Instance.new("Seat")
	act(a, "Slap", AHEAD)
	World.Step(0.05)
	check(#World.Of("HitConfirm") == 1 and #World.Of("WeaponFx", "Push") == 0, "a slap does not move a car")
	b.Character.Humanoid.SeatPart = nil

	-- a cheater charging as fast as possible
	reset(nil, V3.new(100, 3, 0))
	for _ = 1, 20 do
		charged(a, 0.17)
	end
	local swings = #World.Of("WeaponFx", "Swing")
	check(swings >= 4 and swings <= 6, "recovery holds on the server, swings: " .. swings)

	-- a rocket is sent back
	reset(V3.new(0, 3, 0), V3.new(0, 3, -100))
	World.Equip(b, "drama_rocket")
	World.Shared.Parent.Remotes.WeaponFire.OnServerEvent:Fire(b, "drama_rocket", V3.new(0, 4.5, 0))
	World.Step(0.68)
	act(a, "Parry", V3.new(0, 3, -100))
	World.Step(1.5)
	check(#World.Of("WeaponFx", "Clap") >= 1, "rocket deflected")
	check(not knocked(a) and knocked(b), "the rocket hits its owner")

	-- thief: hurt, not knocked, not thrown far; barrel
	World.Equip(b, ID)
	reset()
	World.Carrying[b] = true
	charged(a, 1.25)
	World.Step(1)
	check(not knocked(b) and b.Character.Humanoid.Health == 30 and World.Root(b).Position.Z > -40, "thief is hurt and stays close")
	World.Carrying[b] = nil
	reset(nil, V3.new(100, 3, 0))
	local barrel = World.Box(V3.new(0, 2, -6), V3.new(3, 4, 3))
	barrel.Name = "ExplosiveBarrel"
	barrel.Parent = World.Workspace.Map.Barrels
	act(a, "Slap", AHEAD)
	World.Step(0.6)
	check(barrel.Parent ~= nil, "a quick slap leaves barrels alone")
	charged(a, 0.4)
	check(barrel.Parent == nil, "a charged slap blows the barrel up")

	-- wall, garbage, dummy, leaving in the middle of things
	reset()
	local wall = World.Box(V3.new(0, 5, -3), V3.new(20, 10, 1))
	charged(a, 1.25)
	check(not knocked(b), "not through a wall")
	wall:Destroy()
	reset()
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false, {} } do
		for _, action in { "Slap", "Release", "Parry", "Nope" } do
			act(a, action, bad)
		end
	end
	World.Step(0.1)
	check(#World.Of("WeaponFx") == 0, "garbage is ignored")
	World.Root(b).CFrame = World.CFrame.new(100, 3, 0)
	local d = World.Dummy(V3.new(0, 3, -6))
	charged(a, 1.25)
	check(d.Down and #World.Of("WeaponFx", "HomeRun") == 2, "dummies fly too")
	World.Step(1)
	act(a, "Charge")
	World.Step(0.2)
	World.Leave(a)
	World.Step(4)
	World.Finish("clapback glove server")
else
	World.Start("client", ID)
	local char = World.Me.Character
	local tool, hum = World.Tool, char.Humanoid
	for _, name in { "Palm", "Star" } do
		local p = World.Env.Instance.new("Part")
		p.Name = name
		p:SetAttribute("Group", if name == "Palm" then "body" else "glow")
		p.CFrame = World.CFrame.new(1.5, 5, -2)
		p.Parent = tool
	end
	local function sent()
		local out = {}
		for _, s in World.Of("WeaponAction") do
			table.insert(out, s.Args[2])
		end
		World.Clear()
		return table.concat(out, " ")
	end
	local function clean(what)
		check(hum.WalkSpeed == 20, what .. ": walk speed back, got " .. hum.WalkSpeed)
		check(tool.Palm.LocalTransparencyModifier == 0, what .. ": real glove visible")
		check(World.Workspace.CurrentCamera:FindFirstChildOfClass("Model") == nil, what .. ": big glove gone")
	end
	World.Press("Primary", AHEAD)
	World.Release("Primary")
	check(sent() == "Slap", "a tap slaps at once")
	check(World.Root(World.Me).AssemblyLinearVelocity.Z < -30, "lunge")
	World.Step(0.35)
	World.Press("Primary")
	World.Release("Primary")
	World.Step(0.3)
	check(sent() == "Slap", "an early press is not lost")

	World.Step(0.6)
	World.Press("Primary")
	World.Step(1)
	check(hum.WalkSpeed == 12 and tool.Palm.LocalTransparencyModifier == 1, "slower, big glove")
	local ghost = World.Workspace.CurrentCamera:FindFirstChildOfClass("Model")
	check(ghost and ghost.Palm.Size.X > 1.5, "the glove grows")
	World.Release("Primary")
	check(sent() == "Slap Charge Release", "hold and release")
	World.Step(0.8)
	clean("release")
	World.Press("Primary")
	World.Step(0.6)
	World.Release("Primary")
	World.Step(0.1)
	World.Unequip()
	tool.AncestryChanged:Fire() -- the fake world does not fire it
	clean("unequip in the swing")
	World.Reequip()
	World.Step(0.8)
	World.Clear()

	World.Press("Primary")
	World.Step(5)
	check(sent() == "Slap Charge Drop", "held too long: fizzle")
	clean("fizzle")
	World.Release("Primary")
	World.Press("Primary")
	World.Step(0.5)
	World.Press("Alt")
	check(sent() == "Slap Charge Parry", "parry out of a charge")
	clean("parry")
	World.Release("Primary")
	World.Release("Alt")
	World.Press("Primary")
	World.Press("Alt")
	check(sent() == "", "a missed parry locks both")
	World.Release("Primary")
	World.Release("Alt")
	World.Fx(ID, "Clap", World.Me, { Pos = V3.new(0, 3, 0) })
	World.Press("Primary")
	check(sent() == "Slap", "a good parry unlocks at once")
	World.Step(0.5)
	char:SetAttribute("Knocked", true)
	World.Step(0.1)
	check(sent() == "Charge Drop", "a knock drops the charge")
	clean("knock")
	char:SetAttribute("Knocked", nil)
	World.Step(1)
	World.Press("Primary")
	World.Step(0.5)
	World.Unequip()
	clean("unequip")
	World.Reequip()

	-- the others
	local b = World.Player("B", V3.new(9, 3, 0))
	local copy = tool:Clone()
	copy.Parent = b.Character
	World.Fx(ID, "Charge", b)
	World.Step(1.6)
	check(copy.Palm.LocalTransparencyModifier == 1, "others see the big glove")
	World.Fx(ID, "Swing", b, 3)
	World.Fx(ID, "HomeRun", b, { Id = 1, Char = char, From = V3.new(0, 3, 0) })
	World.Step(1)
	World.Fx(ID, "Landed", b, { Id = 1, Pos = V3.new(0, 3, -200), Meters = 56 })
	World.Fx(ID, "HomeRun", b, { Id = 2, From = V3.new(0, 3, 0) })
	World.Fx(ID, "Landed", b, { Id = 2, Pos = V3.new(0, 3, -90), Meters = 25 })
	World.Fx(ID, "HomeRun", b, { Id = 3, From = V3.new(0, 3, 0), Perfect = true })
	World.Fx(ID, "Landed", b, { Id = 3, Pos = V3.new(0, 3, -9), Meters = 2 })
	World.Fx(ID, "Parry", b)
	World.Step(0.1)
	World.Fx(ID, "Clap", b, { Pos = V3.new(9, 3, 0) })
	World.Fx(ID, "Charge", b)
	World.Step(0.3)
	World.Leave(b)
	World.Step(7)
	check(#World.Workspace.CurrentCamera:GetChildren() == 0, "no effects left: " .. #World.Workspace.CurrentCamera:GetChildren())
	World.Finish("clapback glove client")
end
