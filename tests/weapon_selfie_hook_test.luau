-- Selfie Hook on the fake Roblox: `lune run tests/weapon_selfie_hook_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local ID = "selfie_stick"

local function flatDistance(a: any, b: any): number
	return V3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

if process.args[1] ~= "client" then
	World.Start("server", ID)
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -40))
	World.Step(0.5)
	World.Equip(a, ID)
	local function head(p: any): any
		return p.Character.Head.Position
	end
	local function grab(target: any)
		World.Action(a, ID, "Fire", { From = head(a), Point = target.Position, Target = target.Parent, Anchor = false })
	end
	local function anchor(point: any)
		World.Action(a, ID, "Fire", { From = head(a), Point = point, Anchor = true })
	end
	local function reset(p: any, x: number, y: number, z: number)
		World.Root(p).CFrame = World.CFrame.new(x, y, z)
		World.Root(p).AssemblyLinearVelocity = V3.zero
	end
	local function stops(reason: string): number
		local n = 0
		for _, s in World.Of("WeaponFx", "Stop") do
			n += if s.Args[4].Reason == reason then 1 else 0
		end
		return n
	end

	-- yank
	grab(World.Root(b))
	World.Step(0.15)
	check(World.Combat.IsKnocked(b), "a hit staggers the victim")
	check(#World.Of("HitConfirm") == 1 and #World.Of("WeaponFx", "Selfie") == 2, "one confirm, everyone sees the selfie")
	local yanks = World.Of("WeaponFx", "Yank")
	check(#yanks == 1 and yanks[1].To == b, "only the victim gets the pull")
	World.Step(yanks[1].Args[4].Time - 0.03)
	check(flatDistance(World.Root(b).Position, World.Root(a).Position) < 8, "lands in front, got " .. tostring(World.Root(b).Position))
	World.Step(0.6)
	check(not World.Combat.IsKnocked(b), "short stagger")

	-- the same person can't be moved again at once, only touched
	World.Step(1.7)
	reset(b, 0, 3, -40)
	World.Clear()
	grab(World.Root(b))
	World.Step(0.4)
	check(#World.Of("HitConfirm") == 1 and #World.Of("WeaponFx", "Yank") == 0, "no chain pulling")

	-- through a wall
	World.Step(4)
	reset(b, 0, 3, -40)
	local wall = World.Box(V3.new(0, 10, -20), V3.new(40, 20, 2))
	World.Clear()
	grab(World.Root(b))
	World.Step(0.4)
	check(#World.Of("HitConfirm") == 0, "not through a wall")
	World.Step(2)

	-- thief: hurt, dragged, keeps the loot
	wall.Position = V3.new(200, 10, 0)
	World.Carrying[b] = true
	World.Clear()
	grab(World.Root(b))
	World.Step(0.42)
	check(b.Character.Humanoid.Health == 90 and not World.Combat.IsKnocked(b) and World.Carrying[b], "thief hurt, not knocked, loot kept")
	check(World.Root(b).Position.Z > -25 and World.Root(b).Position.Z < -5, "thief dragged part of the way, got " .. tostring(World.Root(b).Position))
	World.Carrying[b] = nil

	-- base border: a player outside is not pulled into a's base, a thief is
	World.Step(5)
	World.Plots(function(pos)
		return if pos.Z > -10 then a else nil
	end)
	reset(b, 0, 3, -40)
	World.Clear()
	grab(World.Root(b))
	World.Step(0.4)
	check(#World.Of("WeaponFx", "Yank") == 0, "nobody is pulled into a base")
	World.Carrying[b] = true
	World.Step(1)
	grab(World.Root(b))
	World.Step(0.4)
	check(#World.Of("WeaponFx", "Yank") == 1, "the owner drags a thief back")
	-- a friend can't pull the thief into the thief's base
	World.Plots(function(pos)
		return if pos.Z > -10 then b else nil
	end)
	World.Step(5)
	reset(b, 0, 3, -30)
	World.Clear()
	grab(World.Root(b))
	World.Step(0.4)
	check(#World.Of("HitConfirm") == 1 and #World.Of("WeaponFx", "Yank") == 0, "no help on the way home")
	World.Carrying[b] = nil
	-- safe in the own base
	World.Plots(function(pos)
		return if pos.Z < -10 then b else nil
	end)
	World.Step(5)
	reset(b, 0, 3, -40)
	World.Clear()
	grab(World.Root(b))
	World.Step(2.1)
	check(#World.Of("HitConfirm") == 0, "safe in the own base")
	World.Plots(function()
		return nil
	end)

	-- dummy
	local d = World.Dummy(V3.new(0, 3, -30))
	grab(d.Root)
	World.Step(0.6)
	check(d.Down and flatDistance(d.Root.Position, World.Root(a).Position) < 9, "dummy flies to me, got " .. tostring(d.Root.Position))

	-- anchors
	reset(b, 100, 3, 100)
	wall.Position = V3.new(0, 10, -50)
	World.Step(1)
	World.Clear()
	anchor(V3.new(0, 15, -49))
	World.Step(0.3)
	check(#World.Of("WeaponFx", "Stop") == 0 and #World.Of("WeaponFx", "Fire") == 1, "good anchor accepted, shown to the others")
	World.Action(a, ID, "Release")
	World.Action(a, ID, "Land")
	check(#World.Of("WeaponFx", "Release") == 1, "one release for the others")
	World.Step(0.5)
	anchor(V3.new(0, 30, -20))
	check(stops("Far") == 1, "nothing to hold on to")
	World.Step(1)
	World.Action(a, ID, "Fire", { From = head(a), Point = V3.new(0, 30, -20) })
	World.Step(1)
	World.Clear()
	anchor(V3.new(0, 15, -49))
	check(#World.Of("WeaponFx", "Fire") == 0 and stops("Far") == 1, "a miss costs 2 s")
	World.Step(1.2)

	-- swinging over a border
	World.Clear()
	World.Plots(function(pos)
		return if pos.X > 20 then b else nil
	end)
	anchor(V3.new(0, 15, -49))
	World.Step(0.3)
	reset(a, 25, 12, -20)
	World.Step(0.15)
	check(stops("Base") == 1 and World.Of("WeaponFx", "Stop")[1].Args[4].To.X < 20, "stopped at somebody's base, with the way back")
	World.Plots(function()
		return nil
	end)
	reset(a, 0, 3, 0)
	World.Step(1)
	World.Clear()
	World.CanEnter = function()
		return false
	end
	anchor(V3.new(0, 15, -49))
	check(stops("Level") == 1, "locked island")
	World.CanEnter = function()
		return true
	end
	World.Step(1)
	World.Carrying[a] = true
	anchor(V3.new(0, 15, -49))
	check(stops("Loot") == 1, "no swinging with loot")
	World.Carrying[a] = nil
	World.Step(1)

	-- a car is no anchor
	local cars = World.Env.Instance.new("Folder")
	cars.Name = "Vehicles"
	cars.Parent = World.Workspace
	wall.Parent = cars
	anchor(V3.new(0, 15, -49))
	check(stops("Far") == 1, "cars are no anchors")
	World.Step(3)

	-- garbage
	World.Clear()
	local nan = 0 / 0
	for _, bad in { "x", 1, {}, { From = V3.new(nan, 0, 0), Point = V3.zero }, { From = head(a), Point = "x" }, { From = head(a), Point = head(a), Target = 5 }, { From = V3.new(300, 3, 0), Point = World.Root(b).Position, Target = b.Character } } do
		World.Action(a, ID, "Fire", bad)
		World.Step(2.1)
	end
	World.Action(a, ID, "Land")
	World.Action(a, ID, "Release", nan)
	check(#World.Of("HitConfirm") == 0 and #World.Of("WeaponFx", "Yank") == 0, "garbage does nothing")

	-- leaving in the middle
	wall.Parent = World.Workspace
	anchor(V3.new(0, 15, -49))
	World.Step(0.2)
	World.Leave(a)
	World.Step(2)
	World.Finish("selfie hook server")
else
	World.Start("client", ID)
	local root = World.Root(World.Me)
	local UIS = World.Env.game:GetService("UserInputService")
	local cam = World.Workspace.CurrentCamera
	local function sent(action: string): number
		local n = 0
		for _, s in World.Of("WeaponAction") do
			n += if s.Args[2] == action then 1 else 0
		end
		return n
	end
	local function back(x: number, y: number, z: number)
		World.Step(3)
		root.CFrame = World.CFrame.new(x, y, z)
		root.AssemblyLinearVelocity = V3.zero
		World.Clear()
	end
	local function leftovers(): number
		local n = 0
		for _, c in cam:GetChildren() do
			n += if c.Name == "Flying phone" then 1 else 0
		end
		return n
	end

	World.AimAt(V3.new(300, 200, 0))
	World.Step(0.1)
	check(cam.HookMarker.Transparency == 1, "no dot out of range")

	-- tap on a wall with a ledge: up and on top of it
	World.Box(V3.new(0, 8, -40), V3.new(30, 16, 20))
	World.AimAt(V3.new(0, 11, -30))
	World.Step(0.1)
	check(cam.HookMarker.Transparency < 1, "dot on the thing in range")
	World.Press("Primary", V3.new(0, 11, -30))
	check(sent("Fire") == 1 and World.Sent[1].Args[3].Anchor == true and leftovers() == 1, "fires at once")
	World.Step(0.05)
	World.Release("Primary")
	local top = 0
	for _ = 1, 90 do
		World.Step(1 / 60)
		top = math.max(top, root.Position.Y)
	end
	check(top > 19 and root.Position.Z < -20, "zip vaults over the ledge, top " .. top .. " z " .. root.Position.Z)
	World.Step(3)
	check(sent("Release") == 1 and sent("Land") == 1 and leftovers() == 0, "rope gone, server told")

	-- hold: swing under a beam, let go keeps the speed
	back(0, 3, 30)
	World.Box(V3.new(0, 42, 0), V3.new(30, 4, 6))
	World.Press("Primary", V3.new(0, 42, 3))
	local fastest = 0
	for _ = 1, 45 do
		World.Step(1 / 60)
		fastest = math.max(fastest, root.AssemblyLinearVelocity.Magnitude)
	end
	check(root.Position.Y > 4 and sent("Release") == 0, "hangs in the air at " .. tostring(root.Position))
	check(fastest > 50, "swing is fast, got " .. fastest)
	check((root.Position - V3.new(0, 42, 3)).Magnitude < 52, "the stick holds")
	World.Release("Primary")
	World.Step(0.05)
	check(root.AssemblyLinearVelocity.Z < -30, "in the direction of the swing")
	check(sent("Release") == 1 and root.AssemblyLinearVelocity.Magnitude > 30, "momentum after letting go")

	-- alt + jump
	back(0, 3, 30)
	World.Press("Alt", V3.new(0, 42, 3))
	World.Step(0.6)
	check(sent("Release") == 0, "alt swings")
	local before = root.AssemblyLinearVelocity.Y
	UIS.JumpRequest:Fire()
	World.Step(0.03)
	check(root.AssemblyLinearVelocity.Y > before + 20, "jump boosts")
	World.Release("Alt")
	World.Step(4)
	check(sent("Land") == 1, "landed")

	-- miss: 2 s, and a knock ends a swing
	back(0, 3, 30)
	World.Press("Primary", V3.new(300, 200, 30))
	World.Release("Primary")
	World.Step(1)
	World.Press("Primary")
	World.Release("Primary")
	check(sent("Fire") == 1, "miss cooldown")
	World.Step(2)
	World.Press("Alt", V3.new(0, 42, 3))
	World.Step(0.6)
	World.Me.Character:SetAttribute("Knocked", true)
	World.Step(0.1)
	check(sent("Land") == 1, "a knock ends the swing")
	World.Me.Character:SetAttribute("Knocked", nil)
	World.Release("Alt")

	-- the server says no
	back(0, 3, 30)
	World.Press("Alt", V3.new(0, 42, 3))
	World.Step(0.5)
	World.Fx(ID, "Stop", World.Me, { Reason = "Base", To = V3.new(0, 3, 40) })
	World.Step(0.05)
	check(sent("Land") == 1 and root.Position.Z > 39, "put back outside")
	World.Release("Alt")

	-- others: rope, selfie, being pulled; loot blocks swinging
	back(0, 3, 30)
	local b = World.Player("B", V3.new(0, 3, 0))
	local tool = World.Tool:Clone()
	tool.Parent = b.Character
	World.Fx(ID, "Fire", b, { Point = V3.new(0, 42, 3), Stay = true })
	World.Step(0.4)
	check(leftovers() == 1, "their rope is drawn")
	World.Fx(ID, "Release", b)
	World.Step(1)
	check(leftovers() == 0, "and goes away")
	World.Fx(ID, "Yank", b, { Velocity = V3.new(0, 45, -60), Time = 0.45 })
	World.Step(0.46)
	check(root.Position.Z < 6 and root.Position.Z > 0, "pulled the exact distance, got " .. root.Position.Z)
	World.Fx(ID, "Selfie", b, { Root = root, UserId = 1, After = 0 })
	World.Me:SetAttribute("CarryingInfluencer", 1)
	back(0, 3, 30)
	World.Root(b).CFrame = World.CFrame.new(50, 3, 0)
	World.Press("Primary", V3.new(0, 42, 3))
	World.Step(0.6)
	check(root.Position.Y < 3.1, "no swinging with loot")
	World.Release("Primary")
	World.Me:SetAttribute("CarryingInfluencer", nil)

	-- put away in the middle of a swing
	World.Step(1)
	World.Press("Primary", V3.new(0, 42, 3))
	World.Step(0.5)
	World.Unequip()
	World.Step(0.1)
	check(leftovers() == 0 and cam:FindFirstChild("HookMarker") == nil, "unequip cleans up")
	World.Step(3)
	World.Finish("selfie hook client")
end
