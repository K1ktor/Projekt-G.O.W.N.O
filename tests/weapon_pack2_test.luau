-- Banana-rang, Guard Goose, Bubblegum Blaster, Chicken Filter, Piano Delivery + the shared effects (WeaponStatus).
-- `lune run tests/weapon_pack2_test server` and `... client <weapon id>`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

local function status(kind: string?): number
	local n = 0
	for _, s in World.Of("WeaponFx", if kind == "Off" then "Off" else "On") do
		if s.Args[1] == "Status" and s.To == World.Players:GetPlayers()[1] and (kind == nil or kind == "Off" or s.Args[4].Kind == kind) then
			n += 1
		end
	end
	return n
end

if process.args[1] ~= "client" then
	World.Start("server")
	local a = World.Player("A", V3.new(0, 3, 0))
	local b = World.Player("B", V3.new(0, 3, -20))
	local c = World.Player("C", V3.new(200, 3, 200))
	World.Step(1)
	local function at(p: any, pos: any)
		World.Root(p).CFrame = World.CFrame.new(pos)
		World.Root(p).AssemblyLinearVelocity = V3.zero
	end
	local function reset(seconds: number?)
		World.Step(seconds or 22)
		for _, p in { a, b, c } do
			p.Character.Humanoid.Health = 100
			World.Carrying[p] = nil
		end
		at(a, V3.new(0, 3, 0))
		at(b, V3.new(0, 3, -20))
		at(c, V3.new(200, 3, 200))
		World.Plots(function()
			return nil
		end)
		World.CanEnter = function()
			return true
		end
		World.Clear()
	end
	local function busy(p: any): boolean
		return p.Character:GetAttribute("StatusBusy") == true
	end

	-- bubble: swallows, blocks weapons, tapping pops it, then nobody can bubble again at once
	World.Equip(a, "bubble_blaster")
	World.Equip(b, "ban_hammer")
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(0.1)
	check(not busy(b), "the bubble needs time to arrive")
	World.Step(0.5)
	check(busy(b) and status("Bubble") == 1, "bubble swallows B")
	check(not World.Combat.IsKnocked(b), "a bubble is not a knock")
	at(a, V3.new(0, 3, -14))
	World.Action(b, "ban_hammer", "Smash", V3.new(0, 3, -10))
	World.Step(0.3)
	check(not World.Combat.IsKnocked(a), "no weapons inside a bubble")
	for _ = 1, 30 do
		World.Action(b, "Status", "Tap")
	end
	World.Step(0.1)
	check(busy(b), "30 taps in one frame count once")
	for _ = 1, 10 do
		World.Action(b, "Status", "Tap")
		World.Step(0.1)
	end
	check(not busy(b) and status("Off") == 1, "ten taps pop it")
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(1)
	check(not busy(b), "cooldown and immunity")
	reset()
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(0.6)
	check(busy(b), "bubbled again")
	World.Equip(c, "ban_hammer")
	at(c, V3.new(0, 3, -26))
	World.Action(c, "ban_hammer", "Smash", V3.new(0, 3, -20))
	World.Step(0.3)
	check(not busy(b) and World.Combat.IsKnocked(b), "any hit pops the bubble and lands")
	reset()
	-- never through a wall, never into a base or a locked island
	local wall = World.Box(V3.new(0, 5, -10), V3.new(20, 10, 1))
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(2)
	check(not busy(b), "walls stop bubbles")
	wall:Destroy()
	reset()
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(0.6)
	World.CanEnter = function()
		return false
	end
	World.Step(0.3)
	check(not busy(b), "a bubble over a locked zone bursts")
	local still = World.Root(b).AssemblyLinearVelocity
	check(still == still, "no NaN push straight up")
	reset()
	World.Plots(function()
		return b
	end)
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(1)
	check(not busy(b), "safe at home")
	reset()
	World.Carrying[b] = true
	World.Action(a, "bubble_blaster", "Shoot", V3.new(0, 3, -20))
	World.Step(0.6)
	check(busy(b) and b.Character.Humanoid.Health < 100, "thief: hurt and bubbled")
	World.Step(1.7)
	check(not busy(b), "but only for a moment")
	reset()
	World.Action(a, "bubble_blaster", "Ride")
	World.Step(0.3)
	check(busy(a), "bubble ride")
	World.Action(a, "Status", "Tap")
	World.Step(0.1)
	check(not busy(a), "one tap ends the ride")
	reset()
	World.Carrying[a] = true
	World.Action(a, "bubble_blaster", "Ride")
	World.Step(0.3)
	check(not busy(a), "no ride with loot")
	reset()
	World.Action(a, "bubble_blaster", "Ride")
	World.Step(0.3)
	World.Carrying[a] = true
	World.Step(0.1)
	check(not busy(a), "grabbing loot ends the ride")
	reset()

	-- chicken
	World.Equip(a, "chicken_filter")
	World.Action(a, "chicken_filter", "Snap", V3.new(0, 3, -20))
	World.Step(0.1)
	check(status("Chicken") == 1 and busy(b), "B is a chicken")
	World.Step(5.1)
	check(not busy(b), "for five seconds")
	reset()
	World.Action(a, "chicken_filter", "Snap", V3.new(20, 3, 0))
	World.Step(0.1)
	check(status("Chicken") == 0 and #World.Of("WeaponFx", "Missed") == 1, "aim matters")
	World.Action(a, "chicken_filter", "Cone")
	World.Step(0.1)
	check(status("Cone") == 1 and not busy(a), "cone disguise")
	World.Step(5)
	World.Action(a, "chicken_filter", "Snap", V3.new(0, 3, -20))
	World.Step(0.1)
	check(status("Off") == 1 and status("Chicken") == 1, "using the weapon ends the disguise")
	reset()

	-- banana: out and back, hits both ways once, catch gives it back at once
	World.Equip(a, "banana_rang")
	World.Action(a, "banana_rang", "Throw", V3.new(0, 3, -20))
	World.Step(0.05)
	World.Action(a, "banana_rang", "Catch")
	check(#World.Of("WeaponFx", "Catch") == 0, "no catch while it flies out")
	World.Step(1.2)
	check(status("Slip") == 1, "B slips once, got " .. status("Slip"))
	check(#World.Of("WeaponFx", "End") > 0, "it comes back")
	World.Action(a, "banana_rang", "Throw", V3.new(0, 3, -20))
	World.Step(0.1)
	check(#World.Of("WeaponFx", "End") == 3, "cooldown without a catch")
	reset()
	at(b, V3.new(60, 3, 60))
	for i = 1, 3 do
		World.Action(a, "banana_rang", "Throw", V3.new(0, 3, -20))
		World.Step(0.45 / (1 + 0.1 * i))
		World.Action(a, "banana_rang", "Catch")
		World.Step(0.3)
	end
	local catches = World.Of("WeaponFx", "Catch")
	check(#catches == 9 and catches[9].Args[4].Streak == 3, "three catches in a row, got " .. #catches / 3)
	reset()

	-- goose: chases a runner, bites, hops, leaves; two hits get rid of it; guards
	World.Equip(a, "guard_goose")
	World.Action(a, "guard_goose", "Release", V3.new(0, 3, -20))
	World.Step(1.5)
	local bites = #World.Of("WeaponFx", "Bite") / 3
	check(bites >= 1 and not World.Combat.IsKnocked(b), "the goose bites, got " .. bites)
	World.Step(10)
	check(#World.Workspace.GuardGeese:GetChildren() == 0, "the goose leaves")
	reset()
	at(b, V3.new(0, 3, -60))
	World.Action(a, "guard_goose", "Guard", V3.new(0, 3, -5))
	World.Step(3)
	check(#World.Of("WeaponFx", "Bite") == 0 and #World.Workspace.GuardGeese:GetChildren() == 1, "guard stays at its post")
	at(b, V3.new(0, 3, -15))
	World.Step(1)
	check(#World.Of("WeaponFx", "Bite") > 0, "guard bites who comes close")
	local goose = World.Workspace.GuardGeese:GetChildren()[1]
	at(b, V3.new(0, 3, 90))
	at(c, goose.Position + V3.new(0, 3, 4))
	for _ = 1, 2 do
		World.Action(c, "ban_hammer", "Smash", goose.Position)
		World.Step(0.8)
	end
	check(#World.Workspace.GuardGeese:GetChildren() == 0, "two hits get rid of it")
	reset()

	-- piano: late, only around the spot, roofs save, the owner is not special
	World.Equip(a, "piano_drop")
	World.Action(a, "piano_drop", "Order", V3.new(0, 0, -20))
	World.Step(1.2)
	check(not busy(b), "it needs time to fall")
	World.Step(0.5)
	check(status("Flat") == 1 and busy(b), "B is a pancake")
	reset()
	at(b, V3.new(0, 3, -31))
	World.Action(a, "piano_drop", "Order", V3.new(0, 0, -20))
	World.Step(1.7)
	check(status("Flat") == 0 and World.Root(b).AssemblyLinearVelocity.Magnitude > 5, "next to it: only blown away")
	reset()
	at(b, V3.new(0, 3, -26))
	local roof = World.Box(V3.new(0, 12, -29), V3.new(20, 1, 8))
	World.Action(a, "piano_drop", "Order", V3.new(0, 0, -20))
	World.Step(1.7)
	check(status("Flat") == 0, "a roof saves you")
	roof:Destroy()
	reset()
	World.Action(a, "piano_drop", "Order", V3.new(0, 0, -5))
	World.Step(1.7)
	check(status("Flat") == 1 and busy(a), "standing under your own piano")
	reset()

	-- every effect on a dummy ends with it falling over, garbage does nothing
	local turn = 0 -- a new direction each time, the old dummies get up again
	for id, call in { bubble_blaster = "Shoot", chicken_filter = "Snap", banana_rang = "Throw", guard_goose = "Release", piano_drop = "Order" } do
		at(b, V3.new(90, 3, 90))
		turn += 1.2
		local spot = V3.new(math.sin(turn) * 14, 3, math.cos(turn) * 14)
		local d = World.Dummy(spot)
		World.Equip(a, id)
		for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false, a, World.Root(a).Position } do
			World.Action(a, id, call, bad)
		end
		check(#World.Of("WeaponFx") == 0, id .. " takes no garbage")
		World.Action(a, id, call, if id == "piano_drop" then V3.new(spot.X, 0, spot.Z) else spot)
		local fell = false
		for _ = 1, 28 do
			World.Step(0.25)
			fell = fell or d.Down
		end
		if id ~= "guard_goose" then
			check(fell, id .. " beats a dummy")
		end
		World.Dummies.Hit(d, nil, 999, V3.new(0, 60, 0), 1)
		reset()
	end
	World.Action(a, "piano_drop", "Order", V3.new(0, 0, -20))
	World.Leave(a)
	World.Step(3)
	World.Finish("weapon pack 2 server")
else
	local id = process.args[2]
	World.Start("client", id)
	local me = World.Me
	local other = World.Player("B", V3.new(0, 3, -20))
	local Vfx = { banana_rang = "Throw", bubble_blaster = "Shoot", chicken_filter = "Snap", guard_goose = "Release", piano_drop = "Order" }
	World.Press("Primary", V3.new(0, 3, -20))
	World.Step(0.05)
	World.Release("Primary")
	local sent = World.Of("WeaponAction")
	check(#sent == 1 and sent[1].Args[2] == Vfx[id], id .. " sends " .. Vfx[id])
	World.Press("Primary")
	World.Release("Primary")
	check(#World.Of("WeaponAction") == 1, "cooldown on the client")
	World.Press("Alt", V3.new(0, 3, -20))
	World.Release("Alt")
	World.Step(0.5)
	-- everything the server may send
	local goose = World.Env.Instance.new("Part")
	goose:SetAttribute("Owner", other.UserId)
	goose:SetAttribute("Mode", "Chase")
	local p = V3.new(0, 3, -10)
	local all = {
		banana_rang = { { "Throw", { Target = p, Streak = 4 } }, { "Catch", { Streak = 2 } }, { "Throw", { Target = p, Streak = 0 } }, { "End", { Pos = p } } },
		bubble_blaster = { { "Shoot", { Origin = p, Dir = V3.new(1, 0, 0) } }, { "End", { Pos = p, Hit = true } }, { "Shoot", { Origin = p, Dir = V3.new(1, 0, 0) } }, { "NoRide" } },
		chicken_filter = { { "Snap", { From = p, Dir = V3.new(1, 0, 0) } }, { "Got", p }, { "Missed" }, { "NoCone" } },
		guard_goose = { { "Alarm", { Goose = goose } }, { "Ouch", { Goose = goose } }, { "Bite", { Char = me.Character, Pos = p, Goose = goose } }, { "Gone", { Pos = p, How = "Kicked" } }, { "Gone", { Pos = p, How = "Proud" } }, { "Refuse" } },
		piano_drop = { { "Order", { Pos = p, Item = 1 } }, { "Order", { Pos = p, Item = 3 } }, { "Refuse" } },
	}
	if id == "guard_goose" then
		local folder = World.Env.Instance.new("Folder")
		folder.Name = "GuardGeese"
		folder.Parent = World.Workspace
		goose.Parent = folder
	end
	for _, e in all[id] do
		World.Fx(id, e[1], other, e[2])
		World.Step(0.4)
		goose.CFrame = goose.CFrame + V3.new(3, 0, 0)
	end
	goose:Destroy()
	World.Step(4)
	-- the effects on me and on somebody else
	for _, kind in { "Bubble", "Chicken", "Cone", "Slip", "Flat" } do
		for _, who in { me, other } do
			local before = World.Root(who).Position
			World.Fx("Status", "On", other, { Char = who.Character, Kind = kind, Seconds = 1, Dir = V3.new(1, 0, 0) })
			World.Step(0.9)
			if kind == "Bubble" and who == me then
				check(World.Root(me).Position.Y > before.Y + 5, "I float")
				World.Env.game:GetService("UserInputService").InputBegan:Fire({ UserInputType = World.Enum.UserInputType.Keyboard, KeyCode = World.Enum.KeyCode.Space }, false)
				local last = World.Of("WeaponAction")
				check(last[#last].Args[2] == "Tap", "space = tap")
			elseif kind == "Slip" and who == me then
				check(World.Root(me).Position.X > before.X + 10, "I slide")
			elseif kind == "Chicken" then
				check(who.Character.Head.LocalTransparencyModifier == 1, "the body is hidden")
			end
			World.Fx("Status", "Off", nil, { Char = who.Character, Why = "Hit" })
			World.Step(1)
			check(who.Character.Head.LocalTransparencyModifier ~= 1, "the body is back")
			check(not who.Character.Humanoid.PlatformStand, "on the feet after " .. kind)
		end
	end
	World.Unequip()
	World.Step(5)
	check(#World.Workspace.Camera:GetChildren() == 0, "no effects left: " .. #World.Workspace.Camera:GetChildren())
	World.Finish("weapon pack 2 client " .. id)
end
