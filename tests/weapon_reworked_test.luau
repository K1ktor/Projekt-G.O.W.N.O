-- Clickbait Trap, Confetti Cannon, Buffering Ray, Drama Launcher, Cancel Cannon (reworked 2026-12-25).
-- `lune run tests/weapon_reworked_test server` and `... client <weapon id>`
local process = require("@lune/process")
local World = require("./lib/weapon_world")
local V3, check = World.Vector3, World.Check

local function status(kind: string): number
	local n = 0
	for _, s in World.Of("WeaponFx", "On") do
		if s.Args[1] == "Status" and s.To == World.Players:GetPlayers()[1] and s.Args[4].Kind == kind then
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
		World.Step(seconds or 15)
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
	local knocked, pinned = World.Combat.IsKnocked, World.Combat.IsPinned
	local function traps(): number
		local n = 0
		for _, m in World.Workspace.CombatFX:GetChildren() do
			n += if m.Name == "ClickbaitTrap" then 1 else 0
		end
		return n
	end

	-- trap: arms, holds, closing the ads frees
	World.Equip(a, "clickbait_trap")
	World.Action(a, "clickbait_trap", "Place", V3.new(0, 0, -10))
	at(b, V3.new(0, 3, -10))
	World.Step(0.8)
	check(traps() == 1 and not pinned(b), "not armed yet")
	World.Step(0.4)
	check(pinned(b) and #World.Of("WeaponFx", "Ads") == 1 and World.Of("WeaponFx", "Ads")[1].To == b, "B is stuck with ads")
	for _ = 1, 20 do
		World.Action(b, "clickbait_trap", "CloseAd")
	end
	check(pinned(b), "20 at once count once")
	for _ = 1, 3 do
		World.Step(0.15)
		World.Action(b, "clickbait_trap", "CloseAd")
	end
	check(not pinned(b), "all closed = free")
	World.Step(0.2)
	check(traps() == 0, "the trap is used up")
	reset()
	at(b, V3.new(0, 3, -10))
	World.Action(a, "clickbait_trap", "Place", V3.new(0, 0, -10))
	World.Step(2)
	check(pinned(b), "stuck again")
	World.Step(4.4)
	check(not pinned(b) and traps() == 0, "the time is up")
	reset()
	for i = 1, 4 do
		World.Action(a, "clickbait_trap", "Place", V3.new(i * 3 - 6, 0, 10))
		World.Step(5.1)
	end
	check(traps() == 3, "three at most, got " .. traps())
	World.Plots(function(pos: any)
		return if pos.Z < -5 then b else nil
	end)
	World.Action(a, "clickbait_trap", "Place", V3.new(0, 0, -12))
	World.Step(0.2)
	check(traps() == 3 and #World.Of("WeaponFx", "Refuse") == 1, "no traps in a foreign base")
	World.Step(125)
	check(traps() == 0, "they get old")
	reset()

	-- confetti: close knocks, far pushes, party jump clears the feet
	World.Equip(a, "confetti_cannon")
	at(b, V3.new(0, 3, -5))
	World.Action(a, "confetti_cannon", "Fire", V3.new(0, 3, -5))
	World.Step(0.1)
	check(knocked(b) and #World.Of("WeaponFx", "Party") > 0, "point blank knocks over")
	World.Action(a, "confetti_cannon", "Fire", V3.new(0, 3, -5))
	check(#World.Of("WeaponFx", "Fire") == 2, "cooldown, sent " .. #World.Of("WeaponFx", "Fire"))
	reset()
	local pushes = 0
	for _ = 1, 6 do
		at(b, V3.new(0, 3, -26))
		World.Action(a, "confetti_cannon", "Fire", V3.new(0, 3, -26))
		World.Step(1.6)
		check(not knocked(b), "far away only pushes")
		pushes += #World.Of("WeaponFx", "Push")
	end
	check(pushes > 0, "somebody got pushed")
	reset()
	at(b, V3.new(0, 3, -6))
	World.Action(a, "confetti_cannon", "Jump")
	World.Step(0.1)
	check(#World.Of("WeaponFx", "Push") == 1 and World.Root(b).AssemblyLinearVelocity.Z < -5, "party jump blows B away")
	reset()
	World.Carrying[a] = true
	World.Action(a, "confetti_cannon", "Jump")
	check(#World.Of("WeaponFx", "Jump") == 0, "no jump with loot")
	reset()

	-- buffer: lag, thief shorter, walls; rewind along the own path
	World.Equip(a, "buffer_ray")
	World.Action(a, "buffer_ray", "Zap", V3.new(0.8, 3, -20))
	World.Step(0.1)
	check(status("Lag") == 1 and not pinned(b) and b.Character:GetAttribute("StatusBusy") == nil, "B lags but can move and shoot")
	World.Step(3.6)
	check(#World.Of("WeaponFx", "Off") > 0, "and it ends")
	reset()
	local wall = World.Box(V3.new(0, 5, -10), V3.new(20, 10, 1))
	World.Action(a, "buffer_ray", "Zap", V3.new(0, 3, -20))
	World.Step(0.1)
	check(status("Lag") == 0, "not through walls")
	wall:Destroy()
	reset()
	World.Action(a, "buffer_ray", "Rewind")
	check(#World.Of("WeaponFx", "NoRewind") == 1, "nothing to rewind")
	for i = 1, 12 do
		at(a, V3.new(i * 4, 3, 0))
		World.Step(0.25)
	end
	World.Clear()
	World.Action(a, "buffer_ray", "Rewind")
	local fx = World.Of("WeaponFx", "Rewind")
	local path = fx[1] and fx[1].Args[4].Path
	check(path ~= nil and path[1].X > 47 and path[#path].X < 12, "back to where it was 3 s ago")
	reset()
	at(a, V3.new(100, 3, 0)) -- a teleport is not part of the path
	World.Step(1)
	World.Action(a, "buffer_ray", "Rewind")
	check(#World.Of("WeaponFx", "Rewind") == 0, "no way back through a teleport")
	reset()

	-- rocket: steering, detonation, rocket jump, parry path
	World.Equip(a, "drama_rocket")
	at(b, V3.new(60, 3, -60))
	World.Action(a, "drama_rocket", "Fire", V3.new(0, 4.5, -100))
	for _ = 1, 8 do
		World.Step(0.1)
		World.Action(a, "drama_rocket", "Steer", V3.new(60, 3, -60))
	end
	World.Step(1.5)
	check(knocked(b), "the rocket finds B round the corner")
	check(World.Workspace.DramaRockets:FindFirstChild("Rocket") == nil, "and is gone")
	reset()
	at(b, V3.new(0, 3, -50))
	World.Action(a, "drama_rocket", "Fire", V3.new(0, 14, -100))
	World.Step(0.45)
	World.Action(a, "drama_rocket", "Boom")
	World.Step(0.1)
	check(knocked(b) and #World.Of("WeaponFx", "Boom") > 0, "blown up in the air above B")
	reset()
	World.Action(a, "drama_rocket", "Fire", V3.new(0, 0, -5))
	World.Step(0.12)
	check(World.Root(a).AssemblyLinearVelocity.Y > 40 and not knocked(a), "rocket jump")
	reset()
	World.Plots(function(pos: any)
		return if pos.Z < -10 then b else nil
	end)
	World.Action(a, "drama_rocket", "Fire", V3.new(0, 1, -20))
	World.Step(1)
	check(not knocked(b), "safe at home")
	reset()

	-- cancel: too short, full, pierces, stops at walls, put away
	World.Equip(a, "cancel_cannon")
	at(c, V3.new(3, 3, -60))
	World.Action(a, "cancel_cannon", "Charge")
	World.Step(0.2)
	World.Action(a, "cancel_cannon", "Fire", V3.new(0, 3, -20))
	World.Step(0.5)
	check(status("Cancelled") == 0 and #World.Of("WeaponFx", "Stop") > 0, "too short")
	World.Action(a, "cancel_cannon", "Charge")
	World.Step(1.9)
	World.Action(a, "cancel_cannon", "Fire", V3.new(0, 4, -100))
	World.Step(0.2)
	check(status("Cancelled") == 0 and #World.Of("WeaponFx", "Lock") > 0, "the line warns first")
	World.Step(0.2)
	check(status("Cancelled") == 2, "both are cancelled, got " .. status("Cancelled"))
	check(b.Character:GetAttribute("StatusBusy") == true, "a deleted user has no weapons")
	World.Clear()
	World.Action(a, "cancel_cannon", "Charge")
	check(#World.Of("WeaponFx", "Charge") == 0, "cooldown")
	reset()
	wall = World.Box(V3.new(0, 5, -10), V3.new(40, 30, 1))
	World.Action(a, "cancel_cannon", "Charge")
	World.Step(1)
	World.Action(a, "cancel_cannon", "Fire", V3.new(0, 3, -20))
	World.Step(0.5)
	check(status("Cancelled") == 0 and #World.Of("WeaponFx", "Beam") > 0, "walls stop it")
	wall:Destroy()
	reset()
	World.Action(a, "cancel_cannon", "Charge")
	World.Step(1)
	World.Action(a, "cancel_cannon", "Fire", V3.new(0, 3, -20))
	World.Step(0.1)
	World.Equip(a, "confetti_cannon")
	World.Step(0.6)
	check(status("Cancelled") == 0, "put away = nothing happens")
	reset()

	-- thieves are hurt, dummies fall over, garbage does nothing
	local CALLS = {
		{ "confetti_cannon", "Fire" }, { "buffer_ray", "Zap" }, { "drama_rocket", "Fire" }, { "cancel_cannon", "Fire" }, { "clickbait_trap", "Place" },
	}
	for i, call in CALLS do
		local id, action = call[1], call[2]
		World.Equip(a, id)
		local function shoot(pos: any)
			if id == "cancel_cannon" then
				World.Action(a, id, "Charge")
				World.Step(1)
			end
			World.Action(a, id, action, if id == "clickbait_trap" then V3.new(pos.X, 0, pos.Z) else pos)
			World.Step(1.6)
		end
		for _, bad in { "x", 0 / 0, V3.new(0 / 0, 0, 0), false, a } do
			World.Action(a, id, action, bad)
		end
		check(#World.Of("WeaponFx") == 0, id .. " takes no garbage")
		World.Carrying[b] = true
		at(b, V3.new(0, 3, -10))
		shoot(V3.new(0, 3, -10))
		check(b.Character.Humanoid.Health < 100 and not knocked(b), id .. " hurts a thief")
		reset()
		at(b, V3.new(90, 3, 90))
		local spot = V3.new(math.sin(i) * 12, 3, math.cos(i) * 12)
		local d = World.Dummy(spot)
		local fell = false
		for _ = 1, 3 do
			shoot(spot)
			for _ = 1, 20 do
				World.Step(0.2)
				fell = fell or d.Down
			end
		end
		check(fell, id .. " beats a dummy")
		reset()
	end
	World.Equip(a, "drama_rocket")
	World.Action(a, "drama_rocket", "Fire", V3.new(0, 3, -100))
	World.Leave(a)
	World.Step(3)
	check(#World.Workspace.DramaRockets:GetChildren() == 0, "no rocket left behind")
	World.Finish("reworked weapons server")
else
	local id = process.args[2]
	World.Start("client", id)
	local me = World.Me
	local other = World.Player("B", V3.new(0, 3, -20))
	local First = { clickbait_trap = "Place", confetti_cannon = "Fire", buffer_ray = "Zap", drama_rocket = "Fire", cancel_cannon = "Charge" }
	local function sent(action: string): number
		local n = 0
		for _, s in World.Of("WeaponAction") do
			n += if s.Args[2] == action then 1 else 0
		end
		return n
	end
	World.Press("Primary", if id == "drama_rocket" then V3.new(80, 40, -200) else V3.new(0, 3, -20))
	World.Step(0.05)
	check(sent(First[id]) == 1, id .. " sends " .. First[id])
	if id ~= "clickbait_trap" then
		check(#World.Workspace.Camera:GetChildren() > 0, "effects on the press, without the server")
	end
	World.Step(1.5)
	World.Release("Primary")
	if id == "cancel_cannon" then
		check(sent("Fire") == 1, "letting go fires")
		World.Step(0.5)
	elseif id == "drama_rocket" then
		check(sent("Steer") > 5 and sent("Steer") < 14, "steers, sent " .. sent("Steer"))
		World.Press("Alt")
		World.Release("Alt")
	end
	World.Press("Primary")
	World.Release("Primary")
	check(id == "confetti_cannon" or sent(First[id]) == 1, "cooldown on the client")
	World.Press("Alt", V3.new(0, 3, -20))
	World.Release("Alt")
	World.Step(0.3)
	if id == "confetti_cannon" then
		check(World.Root(me).Position.Y > 10, "party jump goes up")
	end
	local p = V3.new(0, 3, -10)
	local model = World.Env.Instance.new("Model")
	model.Parent = World.Workspace
	local all = {
		clickbait_trap = { { "Placed", { Pos = p } }, { "Snap", { Pos = p, Model = model } }, { "Snap", { Pos = p } }, { "Ads", { Count = 4, Seconds = 2 } }, { "Ads", { Count = 4, Seconds = 2 } }, { "Free" }, { "Refuse" } },
		confetti_cannon = { { "Fire", { Aim = p } }, { "Jump", { Pos = p } }, { "Party", { Char = other.Character } }, { "Party", { Char = me.Character } } },
		buffer_ray = { { "Zap", { To = p } }, { "Rewind", { Path = { p, V3.new(8, 3, -10), V3.new(16, 3, -10) } } }, { "NoRewind" } },
		drama_rocket = { { "Fire" }, { "Boom", { Pos = p, Steered = true } }, { "Caught" } },
		cancel_cannon = { { "Charge" }, { "Lock", { Dir = V3.new(1, 0, 0), Length = 50, Radius = 4 } }, { "Beam", { From = p, To = V3.new(50, 3, -10), Radius = 4 } }, { "Charge" }, { "Stop" } },
	}
	if id == "drama_rocket" then
		local folder = World.Env.Instance.new("Folder")
		folder.Name = "DramaRockets"
		folder.Parent = World.Workspace
		local rocket = World.Env.Instance.new("Part")
		rocket:SetAttribute("Owner", other.UserId)
		rocket.Parent = folder
		World.Step(1.2)
		check(#World.Workspace.Camera:GetChildren() > 0, "draws other people's rockets")
		rocket:Destroy()
	end
	for _, e in all[id] do
		World.Fx(id, e[1], other, e[2])
		World.Step(0.3)
	end
	if id == "buffer_ray" then
		World.Fx(id, "Rewind", me, { Path = { World.Root(me).Position, V3.new(8, 3, 0), V3.new(20, 3, 0) } })
		World.Step(0.6)
		check(math.abs(World.Root(me).Position.X - 20) < 1.5, "I run backwards")
	end
	model:Destroy()
	for _, kind in { "Lag", "Cancelled" } do
		for _, who in { me, other } do
			World.Fx("Status", "On", other, { Char = who.Character, Kind = kind, Seconds = 1.5, Dir = V3.new(1, 0, 0) })
			local furthest = 0
			local start = World.Root(who).Position.X
			for _ = 1, 40 do
				World.Root(who).CFrame = World.Root(who).CFrame + V3.new(0.5, 0, 0)
				World.Step(1 / 30)
				furthest = math.max(furthest, World.Root(who).Position.X - start)
			end
			if kind == "Lag" and who == me then
				check(World.Root(me).Position.X - start < 16 and furthest > 5, "I jump back, moved " .. World.Root(me).Position.X - start)
			end
			World.Fx("Status", "Off", nil, { Char = who.Character })
			World.Step(1)
			check(who.Character.Head.LocalTransparencyModifier ~= 1, "the body is back")
		end
	end
	World.Unequip()
	World.Step(8)
	check(#World.Workspace.Camera:GetChildren() == 0, "no effects left: " .. #World.Workspace.Camera:GetChildren())
	World.Finish("reworked weapons client " .. id)
end
