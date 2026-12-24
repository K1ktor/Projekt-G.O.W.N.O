-- Duet Swap: `lune run tests/weapon_duet_swap_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local ID = "duet_swap"

local function near(a, b, d)
	return (a - b).Magnitude < (d or 1.5)
end

if process.args[1] ~= "client" then
	-- grab the kit that CombatService hands to the module
	local Kit: any = nil
	local realRequire = World.Env.require
	World.Env.require = function(m)
		local res = realRequire(m)
		if m.Name == "DuetSwap" and type(res) == "table" and res.Init and not Kit then
			local init = res.Init
			res.Init = function(k)
				Kit = k
				init(k)
			end
		end
		return res
	end
	World.Start("server", ID)
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -40))
	World.Step(0.5)
	World.Equip(a, ID)
	local home, there = V3.new(0, 3, 0), V3.new(0, 3, -40)
	local function reset(cooldown)
		World.Step(cooldown or 13)
		-- the fake PivotTo moves the parts welded to the root twice: put the heads back
		for p, at in { [a] = home, [b] = there } do
			World.Root(p).CFrame = World.CFrame.new(at)
			p.Character.Head.CFrame = World.CFrame.new(at + V3.new(0, 1.5, 0))
			p.Character.UpperTorso.CFrame = World.CFrame.new(at)
		end
		World.Root(a).AssemblyLinearVelocity = V3.zero
		World.Root(b).AssemblyLinearVelocity = V3.zero
		World.Clear()
	end
	local function shoot(at)
		World.Action(a, ID, "Shoot", at or V3.new(0, 3, -40))
	end
	local function swapped()
		return #World.Of("WeaponFx", "Swap") > 0
	end
	local function stayed(why)
		check(not swapped() and near(World.Root(a).Position, home) and #World.Of("WeaponFx", "Fizzle") > 0, why)
	end

	-- the swap
	World.Root(b).CFrame = World.CFrame.new(there) * World.CFrame.Angles(0, 1, 0)
	local look = World.Root(b).CFrame.LookVector
	shoot()
	World.Step(0.3)
	check(near(World.Root(a).Position, home), "the frame needs time to arrive")
	World.Step(0.5)
	check(near(World.Root(a).Position, there) and near(World.Root(b).Position, home), "both swapped places")
	check(near(World.Root(b).CFrame.LookVector, look, 0.01), "victim keeps the look direction")
	check(not World.Combat.IsKnocked(b), "victim is not knocked")
	check(#World.Of("WeaponFx", "Shoot") == 1 and World.Of("WeaponFx", "Shoot")[1].To == b, "the shot goes to the others only")
	World.Clear()
	shoot(V3.new(0, 3, 0))
	World.Step(1)
	check(#World.Of("WeaponFx", "Shoot") == 0, "cooldown")

	-- a sidestep dodges it; the miss costs half
	reset()
	shoot()
	World.Step(0.2)
	World.Root(b).CFrame = World.CFrame.new(6, 3, -40)
	World.Step(1.5)
	stayed("dodged")
	local rest = World.Of("WeaponFx", "Fizzle")[1].Args[4].Rest
	check(rest > 4 and rest < 5, "a miss costs half the cooldown, got " .. rest)
	World.Step(5)
	World.Clear()
	shoot()
	World.Step(0.1)
	check(#World.Of("WeaponFx", "Shoot") == 1, "ready again after half")

	-- walls
	reset()
	local wall = World.Box(V3.new(0, 5, -20), V3.new(20, 10, 1))
	shoot()
	World.Step(1)
	stayed("wall stops the frame")
	wall:Destroy()

	-- garbage
	reset()
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false, {} } do
		World.Action(a, ID, "Shoot", bad)
	end
	World.Action(a, ID, "Nonsense", 1)
	World.Step(0.2)
	check(#World.Of("WeaponFx", "Shoot") == 0, "garbage is ignored")

	-- loot on either side
	World.Carrying[a] = true
	shoot()
	World.Step(1)
	check(not swapped() and #World.Of("WeaponFx", "Refuse") == 1, "a thief can't shoot")
	World.Carrying[a] = nil
	World.Clear()
	shoot()
	World.Step(0.2)
	World.Carrying[a] = true
	World.Step(1)
	stayed("grabbing loot in flight does not help")
	World.Carrying[a] = nil
	reset()
	World.Carrying[b] = true
	shoot()
	World.Step(1)
	stayed("a thief is not moved")
	check(b.Character.Humanoid.Health == 90, "a thief is hurt")
	World.Carrying[b] = nil
	reset()
	b:SetAttribute("CarryingSwellCrate", V3.new(0, 0, 0))
	shoot()
	World.Step(1)
	stayed("crate carriers are not moved")
	b:SetAttribute("CarryingSwellCrate", nil)

	-- zones, bases, activities
	reset()
	World.ZoneAt = function(pos)
		return if pos.Z < -30 then "lava" else "hub"
	end
	World.CanEnter = function(p, zone)
		return not (p == a and zone == "lava")
	end
	shoot()
	World.Step(1)
	stayed("no swap into a locked zone")
	World.CanEnter = function(p, zone)
		return not (p == b and zone == "hub")
	end
	reset()
	shoot()
	World.Step(1)
	stayed("the victim can't be brought into a locked zone either")
	World.CanEnter = function()
		return true
	end
	for owner, label in { [a] = "from my base", [b] = "victim in the own base" } do
		reset()
		World.Plots(function(pos)
			return if owner == a and pos.Z > -20 then a elseif owner == b and pos.Z < -20 then b else nil
		end)
		shoot()
		World.Step(1.6)
		stayed(label)
	end
	local c = World.Player("C", V3.new(300, 3, 0))
	World.Plots(function(pos)
		return if pos.Z < -20 then c else nil
	end)
	reset()
	shoot()
	World.Step(1)
	stayed("no way into somebody's base")
	World.Plots(function()
		return nil
	end)
	for _, attr in { "InViralRun", "InCloudClimb", "InColorCrunch", "OnFerry", "InDomainClash" } do
		reset()
		b.Character:SetAttribute(attr, true)
		shoot()
		World.Step(1.6)
		stayed(attr)
		b.Character:SetAttribute(attr, nil)
	end
	World.Registry.HomeService = { BusyReason = function(p)
		return if p == b then "Finish your arena battle first!" else nil
	end }
	reset()
	shoot()
	World.Step(1)
	stayed("busy victim")
	World.Registry.HomeService = nil

	-- two shooters can't keep one victim in the air
	reset()
	World.Equip(c, ID)
	World.Root(c).CFrame = World.CFrame.new(40, 3, 0)
	c.Character.Head.CFrame = World.CFrame.new(40, 4.5, 0)
	shoot()
	World.Step(0.8)
	local before = World.Root(b).Position
	World.Action(c, ID, "Shoot", before)
	World.Step(1)
	check(#World.Of("WeaponFx", "Fizzle") > 0 and near(World.Root(b).Position, before), "no second swap while dizzy")
	World.Root(c).CFrame = World.CFrame.new(300, 3, 0)

	-- parry
	reset()
	local kitBlocks = true
	World.Equip(b, ID)
	Kit.OnHitFilter(function(target)
		return kitBlocks and target == b
	end)
	shoot()
	World.Step(1)
	stayed("a parry stops the swap")
	kitBlocks = false

	-- caught in flight
	reset()
	shoot()
	World.Step(0.2)
	local list = Kit.Projectiles(V3.new(0, 4, -15), 12)
	check(#list == 1 and list[1].Kind == "duet_frame", "the frame can be caught")
	list[1].Remove()
	World.Step(1)
	stayed("caught frame does nothing")
	check(#Kit.Projectiles(V3.zero, 1000) == 0, "projectile forgotten")

	-- from the air: the victim falls, the shooter lands where the victim stood
	reset()
	World.Root(a).CFrame = World.CFrame.new(0, 40, -20)
	World.Root(a).AssemblyLinearVelocity = V3.new(0, 60, 0)
	shoot()
	World.Step(0.6)
	check(swapped() and World.Root(b).Position.Y > 8 and World.Root(a).Position.Y < 6, "victim in the air, shooter down")
	check(swapped() and World.Of("WeaponFx", "Swap")[1].Args[4].Caption == "AIR DUET!", "AIR DUET")
	World.Step(6.6)
	World.Clear()
	shoot()
	World.Step(0.1)
	check(#World.Of("WeaponFx", "Shoot") > 0, "a trick swap is ready again sooner")

	-- void
	reset()
	local floor = World.Workspace.Map.Floor
	floor.Parent = nil
	shoot()
	World.Action(a, ID, "Holo")
	World.Step(0.05)
	check(#World.Of("WeaponFx", "Refuse") == 2 and #World.Of("WeaponFx", "Shoot") == 0, "nothing over the void")
	floor.Parent = World.Workspace.Map

	-- dummy
	reset()
	World.Root(b).CFrame = World.CFrame.new(100, 3, 100)
	local d = World.Dummy(V3.new(0, 3, -30))
	shoot(V3.new(0, 3, -30))
	World.Step(0.6)
	check(near(World.Root(a).Position, V3.new(0, 3, -30), 2) and d.Down, "swap with a hater, who falls over")
	World.Step(3.5)

	-- hologram
	reset()
	World.Action(a, ID, "Return")
	World.Action(a, ID, "Holo")
	World.Step(1)
	World.Root(a).CFrame = World.CFrame.new(50, 3, 0)
	World.Action(a, ID, "Return")
	World.Step(0.1)
	check(near(World.Root(a).Position, home), "back at the hologram")
	World.Root(a).CFrame = World.CFrame.new(50, 3, 0)
	World.Action(a, ID, "Return")
	World.Action(a, ID, "Holo")
	World.Step(0.1)
	check(near(World.Root(a).Position, V3.new(50, 3, 0)) and #World.Of("WeaponFx", "Holo") == 2, "only once, own cooldown") -- 2 = to b and c
	local function holoFails(why, change, undo)
		reset()
		World.Action(a, ID, "Holo")
		World.Step(0.5)
		World.Root(a).CFrame = World.CFrame.new(50, 3, 0)
		change()
		World.Action(a, ID, "Return")
		World.Step(0.1)
		check(not near(World.Root(a).Position, home, 40), why)
		undo()
	end
	holoFails("no return with loot", function()
		World.Carrying[a] = true
	end, function()
		World.Carrying[a] = nil
	end)
	holoFails("too late", function()
		World.Step(5.5)
	end, function() end)
	holoFails("a base stands in the way", function()
		World.Plots(function(pos)
			return if pos.X < 20 then c else nil
		end)
	end, function()
		World.Plots(function()
			return nil
		end)
	end)
	holoFails("unequip ends it", function()
		World.Equip(a, ID)
	end, function() end)
	holoFails("too far", function()
		World.Root(a).CFrame = World.CFrame.new(50, 3, 900)
	end, function() end)

	-- leaving in the middle of everything
	reset()
	World.Action(a, ID, "Holo")
	shoot()
	World.Step(0.1)
	World.Leave(a)
	World.Step(8)
	check(#Kit.Projectiles(V3.zero, 1000) == 0, "nothing left behind")
	World.Finish("duet swap server")
else
	World.Start("client", ID)
	local function effects()
		return #World.Workspace.CurrentCamera:GetChildren()
	end
	local function sent(action)
		local n = 0
		for _, s in World.Of("WeaponAction") do
			n += if s.Args[2] == action then 1 else 0
		end
		return n
	end
	World.Press("Primary", V3.new(0, 3, -60))
	check(sent("Shoot") == 1 and effects() > 0, "frame starts on the press")
	World.Release("Primary")
	World.Press("Primary")
	World.Release("Primary")
	check(sent("Shoot") == 1, "cooldown on the client")
	local b = World.Player("B", V3.new(0, 3, -30))
	World.Step(0.3)
	World.Fx(ID, "Swap", World.Me, { From = V3.new(0, 3, 0), To = V3.new(0, 3, -30), Victim = b.Character, Name = "B", Velocity = V3.new(0, 30, 0), Caption = "DUET!", Rest = 11 })
	check(World.Ctx.Gui:FindFirstChild("DuetSplit") ~= nil, "split screen")
	check(World.Root(World.Me).AssemblyLinearVelocity.Y == 30, "shooter keeps the velocity")
	World.Step(2)
	check(effects() == 0 and not World.Ctx.Gui:FindFirstChild("DuetSplit"), "effects are gone, left " .. effects())

	-- a fizzle gives half the cooldown back
	World.Step(10)
	World.Press("Primary", V3.new(0, 3, -60))
	World.Release("Primary")
	World.Fx(ID, "Fizzle", World.Me, { Pos = V3.new(0, 3, -20), Rest = 1 })
	World.Step(1.1)
	World.Press("Primary")
	World.Release("Primary")
	check(sent("Shoot") == 3, "ready after the shorter cooldown")
	World.Step(3) -- no answer from the server: the frame goes away by itself
	check(effects() == 0, "lost frame cleaned up")

	check(World.Ctx.Gui.CooldownPrimary.Visible == false, "a shot the server never saw costs nothing")
	World.Press("Primary")
	World.Release("Primary")
	World.Fx(ID, "Refuse", World.Me, { Button = "Primary", Rest = 0.4 })
	check(effects() == 0, "refused shot is taken back")
	World.Step(0.5)
	World.Press("Primary")
	World.Release("Primary")
	check(sent("Shoot") == 5, "and can be tried again")
	World.Step(3)

	World.Me:SetAttribute("CarryingInfluencer", "x")
	World.Press("Primary")
	World.Release("Primary")
	World.Press("Alt")
	World.Release("Alt")
	check(sent("Shoot") == 5 and sent("Holo") == 0 and effects() == 0, "nothing with loot")
	World.Me:SetAttribute("CarryingInfluencer", nil)

	-- hologram
	World.Press("Alt")
	World.Release("Alt")
	check(sent("Holo") == 1 and effects() > 0, "hologram on the press")
	World.Step(1)
	World.Press("Alt")
	World.Release("Alt")
	check(sent("Return") == 1 and sent("Holo") == 1, "second press returns")
	World.Fx(ID, "Return", World.Me, { From = V3.new(0, 3, 0), To = V3.new(5, 3, 0) })
	World.Step(2)
	check(effects() == 0, "hologram gone after the return")
	World.Press("Alt")
	World.Release("Alt")
	check(sent("Holo") == 1, "hologram cooldown")
	World.Step(12)
	World.Press("Alt")
	World.Release("Alt")
	World.Step(0.5)
	World.Unequip()
	World.Step(1)
	check(effects() == 0, "unequip removes the hologram")

	-- the clapper snaps shut and opens again
	local stick = World.Env.Instance.new("Part")
	stick.Name, stick.Parent = "ClapOpen", World.Tool
	World.Reequip()
	World.Press("Primary")
	World.Release("Primary")
	local weld = stick:FindFirstChildOfClass("Weld")
	local shut = weld.C0
	World.Step(1)
	check(shut ~= weld.C0 and weld.C0 == stick:GetAttribute("Open"), "clapper")

	-- the others
	World.Fx(ID, "Shoot", b, { Origin = V3.new(0, 4.5, -30), Dir = V3.new(0, 0, 1) })
	World.Fx(ID, "Holo", b, V3.new(0, 3, -30))
	World.Step(1)
	check(effects() > 0, "others are visible")
	World.Fx(ID, "Swap", b, { From = V3.new(0, 3, -30), To = V3.new(0, 3, 0), Victim = World.Me.Character, Name = "Me", Velocity = V3.zero, Caption = "DUET!", Rest = 11 })
	check(World.Ctx.Gui:FindFirstChild("DuetSplit") ~= nil, "the victim gets the split screen")
	World.Step(7)
	check(effects() == 0, "all gone")
	for _, joint in { "RightShoulder", "Waist", "LeftShoulder", "Neck" } do
		check(World.Me.Character.UpperTorso[joint].Transform == World.CFrame.new(), joint .. " back at rest")
	end
	World.Finish("duet swap client")
end
