-- Banana-rang (server): Throw = out in a curve and back, everybody it touches slips; Catch = click as it comes back.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.BananaRang)

local BananaRang = {}
local kit: any
local flying: { [Player]: any } = {}
local streaks: { [Player]: number } = {}

function BananaRang.Init(k: any)
	kit = k
end

local function slip(who: any, target: any, dir: Vector3)
	-- people slip the way they were running
	local v = target.Root.AssemblyLinearVelocity
	local flat = Vector3.new(v.X, 0, v.Z)
	if kit.Tap(target, who.Player, { Weapon = who.Weapon, Damage = who.Weapon.Damage, Power = 0.3 }) then
		kit.Status.Apply(target, who.Player, "Slip", { Dir = if flat.Magnitude > 5 then flat else dir })
	end
end

local function throw(who: any, aim: Vector3)
	local player = who.Player
	local id = who.Weapon.Id
	local streak = streaks[player] or 0
	local f = T.New(who.Root.Position, aim, who.Weapon.Range, streak)
	f.Tried = false
	f.Caught = false
	flying[player] = f
	local hit: { [any]: boolean } = {}
	local params = kit.RayParams(who.Char)
	local function cast(from: Vector3, delta: Vector3): any
		local wall = workspace:Raycast(from, delta, params)
		return if wall and not kit.TargetFromPart(wall.Instance, player) then wall else nil
	end
	local taken = false
	local forget = kit.AddProjectile({
		Kind = "banana",
		Owner = player,
		Position = function()
			return f.Pos
		end,
		Remove = function()
			taken = true
		end,
	})
	kit.Fx(id, "Throw", player, { Target = aim, Streak = streak }, player)
	kit.Stepper(function(dt: number): boolean
		if taken or f.Caught or flying[player] ~= f or kit.GetAlive(player) ~= who.Char or f.Age > T.MaxFlight then
			return false
		end
		local before = f.Pos
		local pos = T.Step(f, dt, who.Root.Position, cast)
		for _, target in kit.Targets(player, pos, T.Radius) do
			local key = target.Player or target.Dummy
			if not hit[key] and kit.Sees(pos, target) then
				hit[key] = true
				slip(who, target, pos - before)
			end
		end
		return not f.Back or (pos - who.Root.Position).Magnitude > T.HandRadius
	end, function()
		forget()
		if flying[player] == f then
			flying[player] = nil
		end
		if not f.Caught then
			streaks[player] = nil
			kit.Fx(id, "End", player, { Pos = f.Pos, Taken = taken })
		end
	end)
end

function BananaRang.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	if action == "Throw" then
		if flying[player] or not kit.IsVector(payload) or (payload - who.Root.Position).Magnitude < 1 or kit.InSpecialArea(who.Char) then
			return
		end
		if kit.Cooldown(player, "banana", who.Weapon.Cooldown) then
			throw(who, payload)
		end
	elseif action == "Catch" then
		local f = flying[player]
		if not f or f.Tried or not f.Back then
			return
		end
		f.Tried = true -- one try per throw
		if (f.Pos - who.Root.Position).Magnitude > T.CatchRadius + 4 then
			return -- 4 = how far it flies in the time the message needs
		end
		f.Caught = true
		streaks[player] = math.min(T.MaxStreak, (streaks[player] or 0) + 1)
		kit.ClearCooldown(player, "banana")
		kit.Fx(who.Weapon.Id, "Catch", player, { Streak = streaks[player] })
	end
end

function BananaRang.OnLeave(player: Player)
	flying[player], streaks[player] = nil, nil
end

return BananaRang
