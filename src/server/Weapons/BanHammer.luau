-- Ban Hammer (server): Smash = area hit in front, Leap -> Slam = jump and hit everyone around the landing spot.
-- Also the reference example for the weapon module contract (docs/weapons.md section 4).
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.BanHammer)

local BanHammer = {}
local kit: any
local leapAt: { [Player]: number } = {}

function BanHammer.Init(k: any)
	kit = k
end

local function strike(who: any, center: Vector3, radius: number, damage: number, up: number, out: number, power: number)
	kit.HitProps(center, radius, who.Player, damage)
	for _, target in kit.Targets(who.Player, center, radius) do
		if kit.Sees(who.Root.Position, target) then
			local d = target.Root.Position - who.Root.Position
			local flat = Vector3.new(d.X, 0, d.Z)
			local dir = if flat.Magnitude > 0.1 then flat.Unit else who.Root.CFrame.LookVector
			kit.Hit(target, who.Player, { Weapon = who.Weapon, Damage = damage, Velocity = dir * out + Vector3.new(0, up, 0), Seconds = 1.5, Power = power })
		end
	end
end

function BanHammer.OnAction(who: any, action: string, payload: any)
	local player, root = who.Player, who.Root
	if action == "Smash" then
		if not kit.IsVector(payload) or kit.InSpecialArea(who.Char) or not kit.Cooldown(player, "smash", who.Weapon.Cooldown) then
			return
		end
		local flat = Vector3.new(payload.X - root.Position.X, 0, payload.Z - root.Position.Z)
		local dir = if flat.Magnitude > 0.1 then flat.Unit else root.CFrame.LookVector
		kit.Fx(who.Weapon.Id, "Smash", player, nil, player)
		task.delay(T.SmashDelay, function()
			if kit.GetAlive(player) == who.Char and not kit.IsKnocked(player) then
				strike(who, root.Position + dir * T.SmashReach, who.Weapon.Radius, who.Weapon.Damage, 38, 62, 0.7)
			end
		end)
	elseif action == "Leap" then
		if kit.VehicleOf(who.Humanoid) or kit.InSpecialArea(who.Char) or not kit.Cooldown(player, "leap", T.LeapCooldown) then
			return
		end
		leapAt[player] = os.clock()
		kit.Fx(who.Weapon.Id, "Leap", player, nil, player)
	elseif action == "Slam" then
		local at = leapAt[player]
		leapAt[player] = nil
		if not at or os.clock() - at > T.LeapWindow then
			return
		end
		kit.Fx(who.Weapon.Id, "Slam", player, root.Position, player)
		strike(who, root.Position, T.SlamRadius, T.SlamDamage, 70, 55, 1)
	end
end

function BanHammer.OnLeave(player: Player)
	leapAt[player] = nil
end

return BanHammer
