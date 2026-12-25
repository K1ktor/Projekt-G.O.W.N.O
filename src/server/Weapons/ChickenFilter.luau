-- Chicken Filter (server): Snap = whoever is in the picture becomes a chicken, Cone = you become a traffic cone.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.ChickenFilter)

local ChickenFilter = {}
local kit: any

function ChickenFilter.Init(k: any)
	kit = k
end

function ChickenFilter.OnAction(who: any, action: string, payload: any)
	local player, id = who.Player, who.Weapon.Id
	if kit.InSpecialArea(who.Char) then
		return
	end
	if action == "Snap" then
		if not kit.IsVector(payload) or (payload - who.Root.Position).Magnitude < 1 or not kit.Cooldown(player, "snap", who.Weapon.Cooldown) then
			return
		end
		local head = who.Char:FindFirstChild("Head")
		local from: Vector3 = if head then head.Position else who.Root.Position
		local dir = (payload - from).Unit
		local range = who.Weapon.Range
		local best, bestOff = nil, math.huge
		for _, target in kit.Targets(player, from + dir * range / 2, range / 2 + 6) do
			local d = target.Root.Position - from
			local along = d:Dot(dir)
			local off = (d - dir * along).Magnitude
			if along > 0 and along <= range and off < T.Aim + along * T.AimGrow and off < bestOff and kit.Sees(from, target) then
				best, bestOff = target, off
			end
		end
		kit.Fx(id, "Snap", player, { From = from, Dir = dir }, player)
		if best and kit.Tap(best, player, { Weapon = who.Weapon, Damage = who.Weapon.Damage, Power = 0.2 }) and kit.Status.Apply(best, player, "Chicken") then
			kit.FxTo(player, id, "Got", player, best.Root.Position)
		else
			kit.FxTo(player, id, "Missed", player)
			kit.ClearCooldown(player, "snap")
			kit.Cooldown(player, "snap", who.Weapon.Cooldown / 2)
		end
	elseif action == "Cone" then
		if who.Humanoid.SeatPart or kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil then
			kit.Notify(player, "A traffic cone can't carry things!")
			kit.FxTo(player, id, "NoCone", player)
		elseif kit.Cooldown(player, "cone", T.ConeCooldown) then
			kit.Status.Apply({ Player = player, Char = who.Char, Root = who.Root, State = "player" }, player, "Cone", { Self = true })
		end
	end
end

return ChickenFilter
