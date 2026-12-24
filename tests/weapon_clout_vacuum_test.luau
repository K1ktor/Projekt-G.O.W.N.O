-- Clout Vacuum on the fake Roblox (tests/lib/weapon_world.luau).
-- Run from the repo root with Lune: `lune run tests/weapon_clout_vacuum_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local ID = "clout_vacuum"
local AHEAD = V3.new(0, 4.5, -60)

if process.args[1] ~= "client" then
	World.Start("server", ID)
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, 300))
	World.Step(0.5)
	local tool = World.Equip(a, ID)
	local barrels = World.Workspace.Map.Barrels
	local function tank(): string
		return tool:GetAttribute("Tank") or ""
	end
	-- hold the button like the client does
	local function suck(seconds: number, at: any?)
		for _ = 1, math.ceil(seconds / 0.125) do
			World.Action(a, ID, "Suck", at or AHEAD)
			World.Step(0.125)
		end
	end
	local function place(p: any, x: number, y: number, z: number)
		World.Root(p).AssemblyLinearVelocity = V3.new(0, 0, 0)
		World.Root(p).CFrame = World.CFrame.new(x, y, z)
	end
	local function barrel(at: any): any
		local part = World.Box(at, V3.new(3, 4, 3))
		part.Name = "ExplosiveBarrel"
		part.Parent = barrels
		World.Step(0.1)
		return part
	end

	-- ground junk, tank limit, drop
	suck(1.2)
	check(tank() ~= "", "junk comes out of the ground")
	suck(3)
	check(#string.split(tank(), ",") == 3, "tank stops at 3, got " .. tank())
	check(tool.Slot1.Transparency == 0 and tool.Slot3.Transparency == 0, "slots are lit")
	World.Action(a, ID, "Drop")
	check(tank() == "" and tool.Slot1.Transparency > 0.5, "drop empties the tank")
	World.Action(a, ID, "Stop")
	World.Step(0.3)
	check(#World.Of("WeaponFx", "SuckEnd") > 0, "others are told it stopped")

	-- barrel: into the tank, gone from the map, back after 30 s; walls block
	local far = barrel(V3.new(0, 2, -18))
	local wall = World.Box(V3.new(0, 5, -10), V3.new(20, 10, 1))
	suck(0.6)
	check(far.Parent == barrels, "no barrel through a wall")
	wall:Destroy()
	World.Action(a, ID, "Drop")
	suck(0.4)
	check(string.find(tank(), "barrel") ~= nil and far.Parent == nil, "barrel is sucked in, got " .. tank())
	place(b, 0, 3, -50)
	World.Action(a, ID, "Fire", V3.new(0, 4.5, -50))
	World.Step(1)
	check(World.Combat.IsKnocked(b), "barrel shot blows up at the player")
	check(tank() == "", "shot leaves the tank")
	World.Step(31)
	check(far.Parent == barrels and not far:GetAttribute("Exploded"), "barrel is back on the map")
	far:Destroy()

	-- map prop
	local tree = World.Env.Instance.new("Model")
	tree.Name = "Tree"
	local trunk = World.Box(V3.new(3, 3, -14), V3.new(2, 6, 2), { CollisionGroup = "MapBreakables" })
	trunk.Parent = tree
	tree.PrimaryPart = trunk
	tree.Parent = World.Workspace.Map
	suck(0.5)
	check(tree.Parent == nil and tank() ~= "", "tree becomes ammo")

	-- junk shot: direct hit
	place(b, 0, 3, -40)
	World.Action(a, ID, "Fire", V3.new(0, 4, -40))
	World.Step(0.6)
	check(World.Combat.IsKnocked(b), "junk knocks on a direct hit")
	World.Step(21)
	check(tree.Parent == World.Workspace.Map, "tree grows back")
	tree:Destroy()

	-- rocket: caught and sent back
	place(a, 0, 3, 0)
	place(b, 0, 3, -120)
	World.Equip(b, "drama_rocket")
	World.Action(a, ID, "Suck", V3.new(0, 4.5, -120))
	World.Step(0.3)
	World.Action(a, ID, "Drop")
	World.Shared.Parent.Remotes.WeaponFire.OnServerEvent:Fire(b, "drama_rocket", V3.new(0, 4.5, 0))
	local shield = World.Box(V3.new(0, 5, -5), V3.new(8, 10, 1))
	World.Step(0.2)
	suck(0.5)
	check(not string.find(tank(), "rocket"), "no rocket through a wall, got " .. tank())
	World.Step(1)
	shield:Destroy()
	World.Action(a, ID, "Drop")
	World.Step(9)
	place(a, 0, 3, 0)
	place(b, 0, 3, -120)
	World.Shared.Parent.Remotes.WeaponFire.OnServerEvent:Fire(b, "drama_rocket", V3.new(0, 4.5, 0))
	suck(1)
	check(string.find(tank(), "rocket") ~= nil and not World.Combat.IsKnocked(a), "rocket is caught, got " .. tank())
	while tank() ~= "" and string.sub(tank(), -6) ~= "rocket" do
		World.Action(a, ID, "Fire", V3.new(200, 4, 0))
		World.Step(1.1)
	end
	World.Action(a, ID, "Fire", V3.new(0, 3, -120))
	World.Step(1.5)
	check(World.Combat.IsKnocked(b), "rocket flies back at its owner")
	World.Step(5)

	-- people: tugged, swallowed, spat; then left alone for a while
	World.Action(a, ID, "Drop")
	place(b, 0, 3, -20)
	suck(1)
	check(World.Root(b).Position.Z > -18, "player is tugged closer, at " .. tostring(World.Root(b).Position))
	place(b, 0, 3, -6)
	suck(0.3)
	check(World.Combat.IsPinned(b), "player in reach is sucked in")
	suck(0.4)
	World.Action(a, ID, "Fire", AHEAD)
	World.Step(0.4)
	check(World.Combat.IsKnocked(b) and not World.Combat.IsPinned(b), "and spat out")
	World.Step(0.5)
	check(World.Root(b).Position.Z < -25, "far away, at " .. tostring(World.Root(b).Position))
	World.Step(1.9)
	place(b, 0, 3, -6)
	suck(0.8)
	check(not World.Combat.IsPinned(b), "not again right away")
	World.Action(a, ID, "Stop")
	World.Step(5)

	-- own base is safe, a thief is hurt but keeps the loot
	World.Plots(function(pos)
		return if pos.Z < -3 then b else nil
	end)
	place(b, 0, 3, -6)
	suck(1)
	check(not World.Combat.IsPinned(b) and World.Root(b).Position.Z < -5.9, "safe in the own base")
	World.Carrying[b] = true
	suck(1)
	World.Action(a, ID, "Fire", AHEAD)
	World.Step(1)
	check(b.Character.Humanoid.Health < 100 and World.Carrying[b], "thief is hurt, keeps the loot")
	World.Carrying[b] = nil
	World.Plots(function()
		return nil
	end)

	-- a dummy goes in and comes out flying
	place(b, 0, 3, 300)
	World.Step(1)
	local d = World.Dummy(V3.new(0, 3, -12))
	suck(2.6)
	check(d.Down, "dummy is spat out")

	-- hold aborted: the next dummy goes back home
	World.Step(1)
	local d2 = World.Dummy(V3.new(0, 3, -6))
	suck(0.8)
	local moved = (d2.Root.Position - V3.new(0, 3, -6)).Magnitude > 0.2
	a.Character:SetAttribute("InViralRun", true)
	World.Step(3)
	a.Character:SetAttribute("InViralRun", nil)
	check(moved and not d2.Down and (d2.Root.Position - V3.new(0, 3, -6)).Magnitude < 0.1, "aborted dummy is home again")
	World.Dummies.Hit(d2, nil, 1000)

	-- teleporting away leaves the victim behind
	World.Step(6)
	place(b, 0, 3, -6)
	suck(0.8)
	check(World.Combat.IsPinned(b), "in the nozzle again")
	place(a, 500, 3, 0)
	World.Step(0.2)
	check(math.abs(World.Root(b).Position.X) < 20, "victim does not travel along")
	place(a, 0, 3, 0)
	World.Step(6)

	-- a car is not dragged
	World.Step(1)
	place(b, 0, 3, -15)
	b.Character.Humanoid.SeatPart = World.Env.Instance.new("VehicleSeat")
	World.Clear()
	suck(1)
	check(#World.Of("WeaponFx", "Push") == 0, "no tug on somebody in a car")
	b.Character.Humanoid.SeatPart = nil
	World.Action(a, ID, "Stop")

	-- garbage, puff, special areas, unequip
	World.Step(1)
	World.Action(a, ID, "Drop")
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false } do
		World.Action(a, ID, "Suck", bad)
		World.Action(a, ID, "Fire", bad)
	end
	place(b, 0, 3, -7)
	World.Action(a, ID, "Fire", AHEAD)
	World.Step(0.2)
	check(World.Root(b).Position.Z < -8 and not World.Combat.IsKnocked(b), "empty tank: puff shoves")
	a.Character:SetAttribute("InViralRun", true)
	suck(1.5)
	check(tank() == "", "does not work on the Viral Run")
	a.Character:SetAttribute("InViralRun", nil)
	suck(1.5)
	check(tank() ~= "", "works again")
	a.Character.Humanoid:UnequipTools()
	World.Step(0.2)
	check(tank() == "", "unequip empties the tank")
	World.Leave(a)
	World.Step(35)
	World.Finish("clout vacuum server")
else
	World.Start("client", ID)
	local cam = World.Workspace.CurrentCamera
	local function actions(name: string): number
		local n = 0
		for _, s in World.Of("WeaponAction") do
			n += if s.Args[2] == name then 1 else 0
		end
		return n
	end
	local hum = World.Me.Character.Humanoid
	World.Press("Primary", AHEAD)
	World.Step(0.05)
	check(actions("Suck") == 1 and #cam:GetChildren() > 5, "press sucks at once, cone is there")
	World.Step(1)
	check(actions("Suck") >= 7 and actions("Suck") <= 10, "aim is repeated, " .. actions("Suck"))
	World.Fx(ID, "Grab", World.Me, { Kind = "duck", From = V3.new(0, 1, -10) })
	World.Step(0.1)
	World.Tool:SetAttribute("Tank", "duck,cone,barrel")
	World.Step(0.5)
	check(hum.WalkSpeed < 18, "full tank is slower")
	World.Release("Primary", AHEAD)
	check(actions("Fire") == 1, "release shoots")
	World.Tool:SetAttribute("Tank", "duck,cone")
	check(hum.WalkSpeed == 20, "normal speed again")
	World.Step(0.1)
	check(World.Root(World.Me).Position.Z > 0, "recoil pushes back")
	World.Press("Primary")
	World.Release("Primary")
	check(actions("Fire") == 1, "cooldown on the client")
	World.Step(0.65)
	World.Press("Primary")
	World.Release("Primary")
	World.Step(0.4)
	check(actions("Fire") == 2, "a slightly early click is kept")
	World.Fx(ID, "End", World.Me, { At = V3.new(0, 3, -30), Hit = true })
	World.Tool:SetAttribute("Tank", "duck")
	World.Press("Alt")
	World.Release("Alt")
	check(actions("Drop") == 1, "alt drops")
	World.Tool:SetAttribute("Tank", "")

	-- other players
	local b = World.Player("B", V3.new(9, 3, 0))
	local copy = World.Tool:Clone()
	copy.Parent = b.Character
	World.Step(3)
	local before = #cam:GetChildren()
	for _, fx in { { "Suck" }, { "Grab", { Kind = "barrel", From = V3.new(9, 1, -10) } }, { "Puff" }, { "Drop", { "duck", "barrel" } }, { "Swallow", World.Me.Character }, { "Spit", V3.new(0, 0, -1) }, { "Shot", { Kind = "barrel", Origin = V3.new(9, 4, 0), Dir = V3.new(0, 0, -1) } }, { "Shot", { Kind = "rocket", Origin = V3.new(9, 4, 0), Dir = V3.new(0, 0, -1) } } } do
		World.Fx(ID, fx[1], b, fx[2])
		World.Step(0.1)
	end
	World.Fx(ID, "SuckEnd", b)
	World.Step(4)
	check(#cam:GetChildren() == before, "no parts left behind, " .. #cam:GetChildren() .. " / " .. before)

	World.Press("Primary")
	World.Me.Character:SetAttribute("InViralRun", true)
	World.Step(0.1)
	local sent = actions("Suck")
	World.Step(0.5)
	check(actions("Suck") == sent and #cam:GetChildren() == before, "special area stops it")
	World.Release("Primary")
	World.Me.Character:SetAttribute("InViralRun", nil)

	-- unequip in the middle of a hold
	World.Press("Primary")
	World.Tool:SetAttribute("Tank", "duck,cone,barrel")
	World.Step(0.3)
	World.Me.Character:SetAttribute("Knocked", true)
	World.Step(0.1)
	check(actions("Stop") >= 1, "a knock cancels")
	World.Me.Character:SetAttribute("Knocked", nil)
	World.Press("Primary")
	hum:UnequipTools()
	World.Step(3)
	check(hum.WalkSpeed == 20 and #cam:GetChildren() == before, "clean after unequip")
	World.Finish("clout vacuum client")
end
