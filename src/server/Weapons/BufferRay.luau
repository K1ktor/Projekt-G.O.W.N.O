-- Buffering Ray (server): Zap = the target lags (effect "Lag" in WeaponStatus), Rewind = the shooter runs their own last
-- 3 seconds backwards. The server remembers where holders were; their client only plays that path.
local Players = game:GetService("Players")
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.BufferRay)

local BufferRay = {}
local kit: any
type Trail = { Char: Model, Points: { Vector3 } }
local trails: { [Player]: Trail } = {}
local KEEP = math.ceil(T.RewindSeconds / T.Sample) + 1

local function sample()
	for _, player in Players:GetPlayers() do
		local char, hum, root = kit.GetAlive(player)
		local tool = char and char:FindFirstChildOfClass("Tool")
		if not char or not tool or tool:GetAttribute("WeaponId") ~= "buffer_ray" or hum.SeatPart then
			trails[player] = nil
			continue
		end
		local trail = trails[player]
		if not trail or trail.Char ~= char then
			trail = { Char = char, Points = {} }
			trails[player] = trail
		end
		local points = trail.Points
		if #points > 0 and (points[#points] - root.Position).Magnitude > T.MaxStep then
			table.clear(points)
		end
		table.insert(points, root.Position)
		if #points > KEEP then
			table.remove(points, 1)
		end
	end
end

function BufferRay.Init(k: any)
	kit = k
	task.spawn(function()
		while true do
			task.wait(T.Sample)
			sample()
		end
	end)
end

local function zap(who: any, aim: Vector3)
	local player, w = who.Player, who.Weapon
	local head = who.Char:FindFirstChild("Head") :: BasePart?
	local from: Vector3 = if head then head.Position else who.Root.Position
	local dir = (aim - from).Unit
	local wall = workspace:Raycast(from, dir * w.Range, kit.RayParams(who.Char))
	local to = if wall then wall.Position else from + dir * w.Range
	local best = wall and kit.TargetFromPart(wall.Instance, player)
	if not best then
		local off = math.huge
		for _, target in kit.Targets(player, from + dir * w.Range / 2, w.Range / 2 + 4) do
			local d = target.Root.Position - from
			local along = d:Dot(dir)
			local miss = (d - dir * along).Magnitude
			if along > 0 and along <= w.Range and miss < T.Aim + along * T.AimGrow and miss < off and kit.Sees(from, target) then
				best, off = target, miss
			end
		end
	end
	if best then
		to = best.Root.Position
	end
	kit.Fx(w.Id, "Zap", player, { To = to }, player)
	kit.HitProps(to, 0.5, player, w.Damage)
	local barrel = wall and not best and kit.GetBarrel(wall.Instance)
	if barrel then
		kit.ExplodeBarrel(barrel, player)
	end
	if best and kit.Tap(best, player, { Weapon = w, Damage = w.Damage, Power = 0.3 }) and kit.Status.Apply(best, player, "Lag") and best.Player then
		kit.Notify(best.Player, "⏳ " .. player.DisplayName .. " gave you lag!", T.Color)
	end
end

local function rewind(who: any)
	local player, id = who.Player, who.Weapon.Id
	local function refuse(text: string)
		kit.Notify(player, text)
		kit.FxTo(player, id, "NoRewind", player)
	end
	if who.Humanoid.SeatPart or kit.InSpecialArea(who.Char) or kit.IsCarrying(player) or player:GetAttribute("CarryingSwellCrate") ~= nil then
		return refuse("You can't rewind right now!")
	end
	local trail = trails[player]
	local points = trail and trail.Char == who.Char and trail.Points or {}
	local path, length = { who.Root.Position }, 0
	for i = #points, 1, -1 do
		local step = (points[i] - path[#path]).Magnitude
		if step > T.MaxStep or not kit.MayEnter(player, points[i]) then
			break
		end
		length += step
		table.insert(path, points[i])
	end
	if length < 4 then
		return refuse("Nothing to rewind, move first!")
	elseif not kit.Cooldown(player, "rewind", T.RewindCooldown) then
		return
	end
	trails[player] = nil
	kit.Fx(id, "Rewind", player, { Path = path })
end

function BufferRay.OnAction(who: any, action: string, payload: any)
	if action == "Zap" then
		if kit.IsVector(payload) and (payload - who.Root.Position).Magnitude > 1 and not kit.InSpecialArea(who.Char) and kit.Cooldown(who.Player, "zap", who.Weapon.Cooldown) then
			zap(who, payload)
		end
	elseif action == "Rewind" then
		rewind(who)
	end
end

function BufferRay.OnLeave(player: Player)
	trails[player] = nil
end

return BufferRay
