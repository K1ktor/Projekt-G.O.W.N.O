-- Bass Drop: speakers, bounce, drop. `lune run tests/weapon_bass_drop_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check
local ID = "bass_drop"

if process.args[1] ~= "client" then
	World.Start("server", ID)
	local T = World.Env.require(World.Shared.Weapons.BassDrop)
	local folder = World.Workspace:FindFirstChild("BassSpeakers")
	local function count()
		return #folder:GetChildren()
	end
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -16))
	local c = World.Player("C", V3.new(60, 3, 0))
	World.Step(0.5)
	World.Equip(a, ID)

	-- throw: garbage, reach, cooldown
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false } do
		World.Action(a, ID, "Throw", bad)
	end
	World.Action(a, ID, "Drop", "x")
	World.Step(1)
	check(count() == 0, "garbage does nothing")
	World.Action(a, ID, "Throw", V3.new(0, 0, -400))
	World.Action(a, ID, "Throw", V3.new(0, 0, -5))
	World.Step(1)
	check(count() == 1, "one speaker per cooldown")
	local first = folder:GetChildren()[1]
	check(math.abs(first.Position.Z + 14) < 0.1 and math.abs(first.Position.Y - 1.4) < 0.01, "lands at the maximum range, got " .. tostring(first.Position))

	-- drop: launched but not knocked, so the next hit lands in the air; the owner next to it is not hurt
	World.Root(c).CFrame = World.CFrame.new(3, 3, -14)
	World.Carrying[c] = true
	local d = World.Dummy(V3.new(-4, 3, -14))
	World.Root(a).CFrame = World.CFrame.new(0, 3, -9)
	World.Clear()
	World.Action(a, ID, "Drop")
	check(first:GetAttribute("State") == "Warn", "warning first")
	World.Step(0.3)
	check(not d.Down, "nothing before the delay")
	World.Step(0.3)
	check(d.Down, "dummy launched")
	check(World.Root(b).Position.Y > 6 and not World.Combat.IsKnocked(b), "stranger flies and is not knocked")
	check(c.Character.Humanoid.Health == 65, "thief is hurt")
	check(#World.Of("WeaponFx", "Ride") == 1 and World.Of("WeaponFx", "Ride")[1].To == a, "owner rides")
	check(#World.Of("WeaponFx", "Tumble") == 1, "only the stranger tumbles")
	check(World.Of("WeaponFx", "Combo")[1].Args[4].Count == 3, "three at once are celebrated")
	check(World.Combat.Knock(b, a), "airborne victim can be hit")
	check(first:GetAttribute("State") == "Tired", "tired")
	World.Clear()
	World.Action(a, ID, "Drop")
	World.Step(1)
	check(first:GetAttribute("State") == "Tired" and #World.Of("WeaponFx", "Tumble") == 0, "no second drop while tired")

	-- a new speaker during the cooldown is tired too; the third replaces the oldest
	World.Root(a).CFrame = World.CFrame.new(0, 3, 40)
	World.Step(2)
	World.Action(a, ID, "Throw", V3.new(8, 0, 40))
	World.Step(1)
	check(count() == 2 and folder:GetChildren()[2]:GetAttribute("State") == "Tired", "second, still tired")
	World.Step(6)
	check(first:GetAttribute("State") == "Idle" and folder:GetChildren()[2]:GetAttribute("State") == "Idle", "rested")
	World.Action(a, ID, "Throw", V3.new(-8, 0, 40))
	World.Step(1)
	check(count() == 2 and first.Parent == nil, "third replaces the oldest")

	-- behind a wall nobody is hit; both speakers = stronger
	World.Box(V3.new(0, 10, 34), V3.new(60, 20, 1))
	World.Root(b).CFrame = World.CFrame.new(0, 3, 30)
	World.Carrying[c] = nil
	World.Root(c).CFrame = World.CFrame.new(0, 3, 42)
	World.Root(a).CFrame = World.CFrame.new(0, 3, 80)
	World.Clear()
	World.Action(a, ID, "Drop")
	World.Step(0.6)
	check(#World.Of("WeaponFx", "Tumble") == 1 and World.Of("WeaponFx", "Tumble")[1].To == c, "the wall protects")
	check(#World.Of("WeaponFx", "Ride") == 0, "owner far away stays")
	local v = World.Of("WeaponFx", "Push")[1].Args[4].Velocity
	check(v.Y > 90, "two speakers launch higher, got " .. v.Y)

	-- breaking: pellets count once, the owner can't
	local s = folder:GetChildren()[1]
	local mid = s.Position
	World.Step(0.5)
	local hits = World.Env.require(World.Shared.Config).Weapons.ban_hammer -- any other weapon: go through the core
	check(hits ~= nil, "config")
	World.Combat.Explode(mid, 4, a)
	World.Step(0.3)
	World.Combat.Explode(mid, 4, a)
	check(s.Parent ~= nil, "owner can't break it")
	for _ = 1, 8 do
		World.Combat.Explode(mid, 4, b)
	end
	check(s.Parent ~= nil and s:GetAttribute("Hurt") == 1, "a volley is one hit")
	World.Step(0.3)
	World.Combat.Explode(mid, 4, b)
	check(s.Parent == nil and #World.Of("WeaponFx", "Break") > 0, "second hit breaks it")

	-- not in foreign bases, locked zones, special areas; own base is fine
	World.Step(10)
	World.Equip(a, ID)
	local before = count()
	local owner = b
	World.Plots(function(pos)
		return if pos.X > 200 then owner else nil
	end)
	World.Root(a).CFrame = World.CFrame.new(210, 3, 0)
	World.Action(a, ID, "Throw", V3.new(212, 0, 0))
	World.Step(1)
	check(count() == before and #World.Of("WeaponFx", "Refused") == 1, "not in a foreign base")
	World.CanEnter = function()
		return false
	end
	World.Root(a).CFrame = World.CFrame.new(100, 3, 0)
	World.Action(a, ID, "Throw", V3.new(102, 0, 0))
	World.CanEnter = function()
		return true
	end
	a.Character:SetAttribute("OnFerry", true)
	World.Action(a, ID, "Throw", V3.new(102, 0, 0))
	a.Character:SetAttribute("OnFerry", nil)
	World.Step(1)
	check(count() == before, "not in locked zones and special areas")
	World.Root(a).CFrame = World.CFrame.new(210, 3, 0)
	World.Step(1)
	World.Root(a).CFrame = World.CFrame.new(185, 3, 0)
	World.Action(a, ID, "Throw", V3.new(186, 0, 0))
	World.Step(1)
	local list = folder:GetChildren()
	check(list[#list]:GetAttribute("Low") == true, "low next to a foreign wall")
	before = count()
	World.Step(3)
	World.Root(a).CFrame = World.CFrame.new(210, 3, 0)
	owner = a
	World.Action(a, ID, "Throw", V3.new(212, 0, 0))
	World.Step(1)
	list = folder:GetChildren()
	check(list[#list].Position.X > 210 and not list[#list]:GetAttribute("Low"), "own base is fine")
	World.Step(3)
	World.Clear()
	World.Action(a, ID, "Throw", V3.new(212.5, 0, 0))
	check(#World.Of("WeaponFx", "Refused") == 1, "not on top of another speaker")

	-- leaves: also the one in the air
	World.Action(a, ID, "Throw", V3.new(220, 0, 0))
	check(#World.Of("WeaponFx", "Throw") > 0, "a refusal costs no cooldown")
	World.Leave(a)
	World.Step(1)
	check(count() == 0, "gone with the owner")
	-- lifetime
	World.Equip(b, ID)
	World.Root(b).CFrame = World.CFrame.new(0, 3, 0)
	World.Plots(function()
		return nil
	end)
	World.Action(b, ID, "Throw", V3.new(5, 0, 0))
	World.Step(2)
	check(count() == 1, "b placed one")
	World.Step(T.Lifetime)
	check(count() == 0, "expired")
	World.Finish("bass drop server")
else
	World.Env.CFrame = World.CFrame
	World.Start("client", ID)
	local T = World.Env.require(World.Shared.Weapons.BassDrop)
	local cam = World.Workspace.CurrentCamera
	local Instance = World.Env.Instance
	local folder = Instance.new("Folder")
	folder.Name = "BassSpeakers"
	folder.Parent = World.Workspace
	World.Step(0.2)
	local function speaker(owner, pos)
		local part = Instance.new("Part")
		part.Size, part.Anchored = T.Size, true
		part.CanCollide = false
		part.CFrame = World.CFrame.new(pos + V3.new(0, T.Size.Y / 2, 0))
		part:SetAttribute("Owner", owner)
		part:SetAttribute("State", "Idle")
		part.Parent = folder
		return part
	end
	local function models()
		local n = 0
		for _, m in cam:GetChildren() do
			n += if m.ClassName == "Model" then 1 else 0
		end
		return n
	end
	local root = World.Root(World.Me)

	-- throw: seen at once, adopted when the server part arrives
	World.Press("Alt")
	World.Release("Alt")
	check(#World.Of("WeaponAction") == 0, "no speakers, no drop")
	World.Press("Primary", V3.new(0, 0, -10))
	World.Release("Primary")
	local sent = World.Of("WeaponAction")
	check(#sent == 1 and sent[1].Args[2] == "Throw" and models() == 1, "throw is sent and flies at once")
	World.Step(0.5)
	local part = speaker(World.Me.UserId, sent[1].Args[3])
	World.Step(0.2)
	check(models() == 1, "adopted, not doubled")

	-- bounce: from above, chain, side hop
	root.CFrame = World.CFrame.new(0, 12, -10)
	World.Step(0.45)
	check(root.AssemblyLinearVelocity.Y > 40, "bounces on top, got " .. root.AssemblyLinearVelocity.Y)
	local high = 0
	for _ = 1, 90 do
		World.Step(1 / 60)
		high = math.max(high, root.Position.Y)
	end
	check(high > 22, "owner bounce height " .. high)
	root.AssemblyLinearVelocity = V3.new(0, 0, 0)
	root.CFrame = World.CFrame.new(1.5, 3, -10)
	high = 0
	for _ = 1, 30 do
		World.Step(1 / 60)
		high = math.max(high, root.Position.Y)
	end
	check(high > 7, "walking in hops you up")
	root.CFrame = World.CFrame.new(40, 3, 0)
	root.AssemblyLinearVelocity = V3.new(0, 0, 0)
	World.Step(1)

	-- a stranger's speaker does not keep somebody who stands still
	local theirs = speaker(999, V3.new(40, 0, 30))
	root.CFrame = World.CFrame.new(40.5, 3, 30)
	World.Step(4)
	check((root.Position - V3.new(40, 3, 30)).Magnitude > 2.9 and root.Position.Y < 3.1, "idle player slides off")
	theirs:Destroy()
	root.CFrame = World.CFrame.new(40, 3, 0)

	-- drop: warning at once, boom by the server state
	World.Press("Alt")
	World.Release("Alt")
	sent = World.Of("WeaponAction")
	check(sent[#sent].Args[2] == "Drop", "drop sent")
	part:SetAttribute("State", "Warn")
	World.Step(0.45)
	part:SetAttribute("State", "Tired")
	World.Step(2)
	World.Press("Alt")
	World.Release("Alt")
	check(#World.Of("WeaponAction") == #sent, "alt cooldown")

	-- hit by somebody else's drop
	World.Fx(ID, "Tumble", nil)
	check(World.Me.Character.Humanoid.PlatformStand, "tumbles")
	World.Step(1)
	check(not World.Me.Character.Humanoid.PlatformStand, "and stands up again")

	-- refused throw disappears; others' throw arrives; everything ends clean
	World.Press("Primary", V3.new(40, 0, -10))
	World.Release("Primary")
	check(models() == 2, "ghost")
	World.Fx(ID, "Refused", World.Me)
	check(models() == 1, "refused ghost is gone")
	local b = World.Player("B", V3.new(9, 3, 0))
	World.Fx(ID, "Throw", b, World.CFrame.new(9, 0, -8))
	check(models() == 2, "their throw")
	World.Step(3)
	check(models() == 1, "never confirmed: removed")
	World.Fx(ID, "Break", b, part.Position)
	part:Destroy()
	World.Unequip()
	World.Step(3)
	check(models() == 0 and #cam:GetChildren() == 0, "nothing left behind, got " .. #cam:GetChildren())
	local J = World.Me.Character.UpperTorso.RightShoulder
	check(J.Transform == World.CFrame.new(), "arm at rest")
	World.Finish("bass drop client")
end
