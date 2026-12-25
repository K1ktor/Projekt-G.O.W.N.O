-- Bubblegum Blaster (server): Shoot = a gum bubble that swallows the first person it touches, Ride = a bubble for yourself.
-- What being in a bubble means: server/WeaponStatus.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.BubbleBlaster)

local BubbleBlaster = {}
local kit: any

function BubbleBlaster.Init(k: any)
	kit = k
end

local function shoot(who: any, aim: Vector3)
	local player = who.Player
	local head = who.Char:FindFirstChild("Head")
	local pos: Vector3 = if head then head.Position else who.Root.Position
	local dir = (aim - pos).Unit
	local left = who.Weapon.Range
	local params = kit.RayParams(who.Char)
	local caught = false
	local forget = kit.AddProjectile({
		Kind = "bubble",
		Owner = player,
		Position = function()
			return pos
		end,
		Remove = function()
			caught = true
		end,
	})
	kit.Fx(who.Weapon.Id, "Shoot", player, { Origin = pos, Dir = dir }, player)
	local swallowed = false
	kit.Stepper(function(dt: number): boolean
		if caught or not player.Parent or left <= 0 then
			return false
		end
		local len = math.min(T.Speed * dt, left)
		local wall = workspace:Raycast(pos, dir * len, params)
		local target = wall and kit.TargetFromPart(wall.Instance, player)
		if wall and not target then
			pos = wall.Position
			return false
		end
		pos += dir * len
		left -= len
		target = target or kit.Targets(player, pos, T.Radius)[1]
		if not target then
			return true
		end
		if kit.Tap(target, player, { Weapon = who.Weapon, Damage = who.Weapon.Damage, Power = 0.2 }) then
			swallowed = kit.Status.Apply(target, player, "Bubble", { Dir = dir })
		end
		return false
	end, function()
		forget()
		kit.Fx(who.Weapon.Id, "End", player, { Pos = pos, Hit = swallowed })
	end)
end

function BubbleBlaster.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	if action == "Shoot" then
		if kit.IsVector(payload) and (payload - who.Root.Position).Magnitude > 1 and not kit.InSpecialArea(who.Char) and kit.Cooldown(player, "bubble", who.Weapon.Cooldown) then
			shoot(who, payload)
		end
	elseif action == "Ride" then
		if who.Humanoid.SeatPart or kit.InSpecialArea(who.Char) or kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil then
			kit.Notify(player, "No bubble ride right now!")
			kit.FxTo(player, who.Weapon.Id, "NoRide", player)
		elseif kit.Cooldown(player, "ride", T.RideCooldown) then
			kit.Status.Apply({ Player = player, Char = who.Char, Root = who.Root, State = "player" }, player, "Bubble", { Self = true })
		end
	end
end

return BubbleBlaster
