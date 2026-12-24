-- Dance Challenge: throw, fuse, who dances, loot, rhythm escape, clean-up. Run from the repo root:
-- `lune run tests/weapon_dance_challenge_test server` and `... client`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, CF, check = World.Vector3, World.CFrame, World.Check
local ID = "dance_challenge"

local function near(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

if process.args[1] ~= "client" then
	World.Start("server", ID)
	local T = World.Require(World.Shared.Weapons.DanceChallenge)
	local function now()
		return World.Workspace:GetServerTimeNow()
	end
	local function kinds(kind: string): number
		return #World.Of("WeaponFx", kind)
	end
	local function lastPop(): any
		local all = World.Of("WeaponFx", "Pop")
		return #all > 0 and all[#all].Args[4]
	end
	local function has(list, value)
		return table.find(list, value) ~= nil
	end
	-- steps until the ball pops, returns its data
	local function untilPop(): any
		World.Clear()
		for _ = 1, 300 do
			World.Step(1 / 60)
			if lastPop() then
				return lastPop()
			end
		end
		return nil
	end

	local a = World.Player("A", V3.new(0, 3, 0))
	local thief = World.Player("Thief", V3.new(0, 3, -38))
	local base = World.Player("Base", V3.new(6, 3, -40))
	local driver = World.Player("Driver", V3.new(-6, 3, -40))
	local runner = World.Player("Runner", V3.new(0, 3, -44))
	local walled = World.Player("Walled", V3.new(12, 3, -30))
	local far = World.Player("Far", V3.new(0, 3, -70))
	World.Step(0.5)
	World.Carrying[thief] = true
	World.Plots(function(pos)
		return if (pos - V3.new(6, 3, -40)).Magnitude < 3 then base else nil
	end)
	driver.Character.Humanoid.SeatPart = World.Root(driver)
	runner.Character:SetAttribute("InViralRun", true)
	World.Box(V3.new(8, 5, -32), V3.new(1, 20, 12))
	local dummy = World.Dummy(V3.new(-8, 3, -34))
	World.Equip(a, ID)

	-- garbage does not throw (and does not cost the cooldown)
	for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), V3.new(math.huge, 0, 0), false } do
		World.Action(a, ID, "Throw", bad)
	end
	World.Action(a, ID, "Beat", now())
	World.Step(0.1)
	check(kinds("Throw") == 0, "bad payloads are ignored")

	local aim = V3.new(0, 0, -38)
	World.Action(a, ID, "Throw", aim)
	World.Action(a, ID, "Throw", aim)
	check(kinds("Throw") == 7, "one ball, shown to all 7 players, got " .. kinds("Throw"))
	local thrown = World.Of("WeaponFx", "Throw")[1].Args[4]
	check(thrown.Land and (thrown.Land - aim).Magnitude < 2, "lands at the aim point, got " .. tostring(thrown.Land))
	local started = World.Clock()
	local party = untilPop()
	local took = World.Clock() - started
	check(took > 1.3 and took < 2, "flight + fuse, got " .. took)
	check(#party.Dancers == 2 and has(party.Dancers, thief.Character) and has(party.Dancers, dummy.Model), "only the thief and the dummy dance, got " .. #party.Dancers)
	check(World.Dropped[1] == thief and #World.Dropped == 1, "the thief drops the loot")
	local told = false
	for _, n in World.Of("Notify") do
		told = told or (n.To == a and string.find(n.Args[1], "dropped the loot") ~= nil)
	end
	check(told, "the thrower hears about it")
	World.Step(0.1)
	check(World.Root(thief).Anchored, "a dancer on the ground can't walk")
	for name, p in { base = base, driver = driver, runner = runner, walled = walled, far = far } do
		check(not World.Root(p).Anchored, name .. " is protected")
	end
	World.Step(3)
	check(not World.Root(thief).Anchored and World.Root(thief):GetNetworkOwner() == thief, "free after 3 s, owned by the player again")
	check(kinds("Done") == 7, "everybody sees the bow")
	check(dummy.Down, "the dummy falls over after the dance")
	World.Action(a, ID, "Throw", aim)
	check(kinds("Throw") == 0, "cooldown")

	-- the thrower dances too, can't use weapons, taps shorten it
	World.Plots(function()
		return nil
	end)
	World.Step(20)
	World.Action(a, ID, "Throw", V3.new(2, 0, -4))
	party = untilPop()
	check(has(party.Dancers, a.Character), "the thrower dances too")
	check(a.Character:FindFirstChildOfClass("Tool") == nil, "no weapon in the hand")
	local at = party.At
	local function stepTo(t: number)
		World.Step(t - now())
	end
	World.Action(a, ID, "Beat", at + T.FirstBeat) -- a tap from the future
	stepTo(at + T.FirstBeat + 0.05)
	for _, bad in { "x", 0 / 0, math.huge, now() - 2, false } do
		World.Action(a, ID, "Beat", bad)
	end
	World.Action(a, ID, "Beat", T.BeatTime(at, 1)) -- perfect
	World.Action(a, ID, "Beat", T.BeatTime(at, 1)) -- the same beat again
	stepTo(at + T.BeatTime(0, 2) + 0.2)
	World.Action(a, ID, "Beat", T.BeatTime(at, 2) + 0.15) -- good, with 50 ms of ping
	stepTo(at + 2.02)
	check(World.Root(a).Anchored, "3 - 0.6 - 0.35 = 2.05 s: still dancing")
	stepTo(at + 2.12)
	check(not World.Root(a).Anchored, "free after 2.05 s")

	-- immunity, then: a hit ends the dance and launches; dying and leaving clean up
	local b, c, d = World.Player("B", V3.new(100, 3, 0)), World.Player("C", V3.new(104, 3, 0)), World.Player("D", V3.new(96, 3, 0))
	World.Player("Air", V3.new(100, 90, 0))
	local function dropOn(p: any, pos: any): any
		World.Step(21)
		World.Root(p).CFrame = CF.new(pos)
		if not p.Character:FindFirstChildOfClass("Tool") then
			World.Equip(p, ID)
		end
		World.Action(p, ID, "Throw", V3.new(100, 0, 3))
		return untilPop()
	end
	party = dropOn(a, V3.new(60, 3, 0))
	check(has(party.Dancers, b.Character) and has(party.Dancers, c.Character) and has(party.Dancers, d.Character), "three dancers")
	World.Step(0.3)
	World.Root(a).CFrame = CF.new(100, 3, 6)
	World.Combat.Knock(b, a, 20)
	check(not World.Root(b).Anchored and World.Combat.IsKnocked(b), "a hit frees and knocks")
	c.Character.Humanoid:TakeDamage(1000)
	local rootC = World.Root(c)
	World.Leave(d)
	World.Step(0.1)
	check(not rootC.Anchored, "a dead dancer is not anchored")
	World.Equip(far, ID)
	World.Root(far).CFrame = CF.new(70, 3, 0)
	World.Step(1.5)
	World.Action(far, ID, "Throw", V3.new(100, 0, 3))
	party = untilPop()
	check(party and not has(party.Dancers, b.Character), "4 s immunity after a dance")

	-- in the air: dances, but is not nailed to the sky
	World.Step(10)
	World.Root(b).CFrame = CF.new(100, 3, 0)
	World.Action(walled, ID, "Throw", V3.new(100, 0, 3))
	World.Root(walled).CFrame = CF.new(60, 3, 0)
	World.Equip(walled, ID)
	World.Action(walled, ID, "Throw", V3.new(100, 0, 3))
	World.Step(1.2)
	World.Root(b).CFrame = CF.new(100, 12, 0)
	party = untilPop()
	check(has(party.Dancers, b.Character) and not World.Root(b).Anchored, "a jumping dancer keeps falling")
	World.Step(0.8)
	check(World.Root(b).Anchored and World.Root(b).Position.Y < 4, "and is held once on the ground")
	World.Step(4)

	-- people behind a level gate; a dancer who gets into a car
	World.Step(3)
	World.Equip(driver, ID)
	driver.Character.Humanoid.SeatPart = nil
	World.Root(driver).CFrame = CF.new(100, 3, 30)
	World.Root(b).CFrame = CF.new(94, 3, 0)
	World.ZoneAt = function(pos)
		return if pos.X > 103 then "locked" else "hub"
	end
	World.CanEnter = function(p, zone)
		return zone ~= "locked" or p ~= driver
	end
	local locked = World.Player("Locked", V3.new(106, 3, 0))
	World.Action(driver, ID, "Throw", V3.new(98, 0, 0))
	party = untilPop()
	check(party and has(party.Dancers, b.Character) and not has(party.Dancers, locked.Character), "no dancers behind a gate the thrower can't pass")
	World.Step(0.2)
	b.Character.Humanoid.SeatPart = World.Root(b)
	World.Root(b):SetNetworkOwner(driver)
	World.Step(0.1)
	check(not World.Root(b).Anchored and World.Root(b):GetNetworkOwner() == driver, "a seat ends the dance, the car keeps its owner")
	b.Character.Humanoid.SeatPart = nil

	-- a locked landing point
	World.Equip(thief, ID)
	World.Root(thief).CFrame = CF.new(60, 3, 0)
	World.CanEnter = function()
		return false
	end
	World.Clear()
	World.Action(thief, ID, "Throw", V3.new(100, 0, 3))
	World.Step(3)
	check(kinds("Gone") > 0 and kinds("Pop") == 0, "no party in a zone the thrower may not enter")

	-- the thrower leaves while the ball flies
	World.CanEnter = function()
		return true
	end
	World.Equip(runner, ID)
	runner.Character:SetAttribute("InViralRun", nil)
	World.Clear()
	World.Action(runner, ID, "Throw", V3.new(0, 0, -20))
	World.Step(0.2)
	check(kinds("Throw") > 0, "the runner may throw off the track")
	World.Leave(runner)
	World.Step(3)
	check(kinds("Gone") > 0 and kinds("Pop") == 0, "the ball leaves with its thrower")

	-- pure maths: a wall bounces the ball back
	local points, land = T.Path(V3.new(0, 5, 0), V3.new(0, 0, -30), 70, function(from, delta)
		if from.Z + delta.Z < -15 and delta.Z < 0 then
			return { Position = V3.new(from.X, from.Y, -15), Normal = V3.new(0, 0, 1) }
		elseif from.Y + delta.Y < 0 then
			return { Position = V3.new(from.X, 0, from.Z), Normal = V3.new(0, 1, 0) }
		end
		return nil
	end)
	check(land and land.Z > -15 and #points < 40, "bank shot off a wall")
	check(select(2, T.Path(V3.zero, V3.new(0, 0, -30), 70, function()
		return nil
	end)) == nil, "the void swallows the ball")
	World.Leave(a)
	World.Step(10)
	World.Finish("dance challenge server")
else
	local actions: any = {}
	local cas = World.Env.game:GetService("ContextActionService")
	cas.BindActionAtPriority = function(_, name, fn)
		actions[name] = fn
	end
	cas.UnbindAction = function(_, name)
		actions[name] = nil
	end
	World.Start("client", ID)
	local T = World.Require(World.Shared.Weapons.DanceChallenge)
	local Enum = World.Enum
	local camera = World.Workspace.CurrentCamera
	local function now()
		return World.Workspace:GetServerTimeNow()
	end
	local function parts(): number
		return #camera:GetChildren()
	end
	local idle = parts()
	local aim = V3.new(0, 0, -30)
	World.Press("Primary", aim)
	World.Step(0.2)
	check(parts() >= idle + 15, "the arc is shown while held")
	check(#World.Of("WeaponAction") == 0, "nothing sent yet")
	World.Release("Primary", aim)
	check(#World.Of("WeaponAction") == 1 and World.Sent[#World.Sent] ~= nil, "release throws")
	check(World.Of("WeaponAction")[1].Args[2] == "Throw", "sends Throw")
	World.Press("Primary", aim)
	World.Release("Primary", aim)
	check(#World.Of("WeaponAction") == 1, "cooldown on the client")
	World.Fx(ID, "Throw", World.Me, { Id = 1, From = V3.new(0, 4.5, 0), To = aim, Land = aim })
	World.Step(1.9)

	local b = World.Player("B", V3.new(4, 3, -30))
	local start = now()
	World.Fx(ID, "Pop", World.Me, { Id = 1, Land = aim, Hover = 6, At = start, Dancers = { World.Me.Character, b.Character } })
	World.Step(0.3)
	local shoulder = b.Character.UpperTorso.RightShoulder
	check(shoulder.Transform ~= World.CFrame.new(), "the others are seen dancing")
	check(actions.DanceBeat ~= nil, "beat input is bound")
	World.Clear()
	World.Step(T.BeatTime(start, 1) - now())
	actions.DanceBeat("DanceBeat", Enum.UserInputState.Begin)
	actions.DanceBeat("DanceBeat", Enum.UserInputState.Begin)
	check(#World.Of("WeaponAction") == 1 and World.Of("WeaponAction")[1].Args[2] == "Beat", "one tap per beat is sent")
	World.Step(T.BeatTime(start, 2) - 0.22 - now())
	World.Env.game:GetService("UserInputService").InputBegan:Fire({ UserInputType = Enum.UserInputType.Touch, Position = V3.zero, KeyCode = Enum.KeyCode.Unknown }, true)
	check(#World.Of("WeaponAction") == 1, "a miss is not sent")
	World.Fx(ID, "Done", nil, { World.Me.Character })
	check(actions.DanceBeat == nil, "the server ends the beat ring")
	World.Step(3.5)
	check(shoulder.Transform == World.CFrame.new(), "joints are back at rest")
	check(parts() == idle, "no parts left, " .. parts() - idle)

	-- somebody else's ball, caught in flight; then a party that nobody saw thrown
	World.Fx(ID, "Throw", b, { Id = 2, From = V3.new(4, 4, -30), To = V3.new(20, 0, -30), Land = V3.new(20, 0, -30) })
	World.Step(0.2)
	check(parts() > idle, "the ball flies")
	World.Fx(ID, "Gone", b, 2)
	World.Fx(ID, "Pop", b, { Id = 3, Land = aim, Hover = 6, At = now(), Dancers = {} })
	World.Step(4)
	check(parts() == idle, "all cleaned up, " .. parts() - idle)
	-- a throw the server never answers gives the cooldown back
	World.Step(20)
	World.Press("Primary", aim)
	World.Release("Primary", aim)
	World.Step(5)
	-- unequip while aiming
	World.Press("Primary", aim)
	check(parts() > idle, "refused throw: ready again")
	World.Unequip()
	World.Step(1)
	check(parts() == idle, "unequip hides the preview")
	check(near(World.Root(World.Me).Position.Y, 3, 0.1), "still standing")
	World.Finish("dance challenge client")
end
