-- Confetti Cannon (server): Fire = a party shotgun, few pellets push and many knock over. Jump = a shot at your own feet.
-- The recoil and the jump move only the shooter, their own client does that.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.ConfettiCannon)

local ConfettiCannon = {}
local kit: any
local UP = Vector3.new(0, 1, 0)

function ConfettiCannon.Init(k: any)
	kit = k
end

local function flat(v: Vector3, fallback: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 0.05 then f.Unit else fallback
end

local function hit(who: any, target: any, pellets: number, dir: Vector3)
	local w = who.Weapon
	local damage = w.Damage * pellets
	local landed
	if pellets >= T.KnockAt or (target.Dummy and pellets >= 2) then -- dummies have no feet to be pushed on
		landed = kit.Hit(target, who.Player, { Weapon = w, Damage = damage, Power = 0.8, Seconds = 1.5, Velocity = dir * T.Fling + UP * 34 })
	else
		landed = kit.Tap(target, who.Player, { Weapon = w, Damage = damage, Power = 0.2 + pellets * 0.08, Velocity = dir * T.Push * pellets + UP * (8 + 3 * pellets) })
	end
	if landed then
		kit.Fx(w.Id, "Party", who.Player, { Char = target.Char })
	end
end

local function fire(who: any, aim: Vector3)
	local player = who.Player
	local head = who.Char:FindFirstChild("Head") :: BasePart?
	local origin = if head then head.Position else who.Root.Position
	local look = CFrame.lookAt(origin, aim)
	local params = kit.RayParams(who.Char)
	local hits: { [any]: { Target: any, Count: number } } = {}
	local barrels: { [Instance]: boolean } = {}
	for _ = 1, T.Pellets do
		local tilt = math.rad(T.Spread) * math.sqrt(math.random())
		local dir = (look * CFrame.Angles(0, 0, math.random() * 2 * math.pi) * CFrame.Angles(tilt, 0, 0)).LookVector
		local result = workspace:Raycast(origin, dir * who.Weapon.Range, params)
		if result then
			local target = kit.TargetFromPart(result.Instance, player)
			local barrel = kit.GetBarrel(result.Instance)
			if target then
				local key = target.Player or target.Dummy
				local h = hits[key] or { Target = target, Count = 0 }
				hits[key] = h
				h.Count += 1
			elseif barrel then
				barrels[barrel] = true
			end
			kit.HitProps(result.Position, 0, player, who.Weapon.Damage)
		end
	end
	kit.Fx(who.Weapon.Id, "Fire", player, { Aim = aim }, player)
	-- summed up: one hit per person
	for _, h in hits do
		hit(who, h.Target, h.Count, flat(h.Target.Root.Position - who.Root.Position, look.LookVector))
	end
	for barrel in barrels do
		kit.ExplodeBarrel(barrel, player)
	end
end

function ConfettiCannon.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	if action == "Fire" then
		if kit.IsVector(payload) and (payload - who.Root.Position).Magnitude > 0.5 and not kit.InSpecialArea(who.Char) and kit.Cooldown(player, "confetti", who.Weapon.Cooldown) then
			fire(who, payload)
		end
	elseif action == "Jump" then
		if who.Humanoid.SeatPart or kit.InSpecialArea(who.Char) or kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil or not kit.Cooldown(player, "jump", T.JumpCooldown) then
			return
		end
		local feet = who.Root.Position - UP * 2
		kit.Fx(who.Weapon.Id, "Jump", player, { Pos = feet }, player)
		for _, target in kit.Targets(player, feet, T.JumpRadius) do
			if kit.Sees(who.Root.Position, target) then
				hit(who, target, 3, flat(target.Root.Position - feet, who.Root.CFrame.LookVector))
			end
		end
		kit.HitProps(feet, T.JumpRadius, player, who.Weapon.Damage)
		kit.HitBarrels(feet, T.JumpRadius, player)
	end
end

return ConfettiCannon
