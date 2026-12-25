-- Drama Launcher (server): Fire = a rocket, Steer = where its owner looks now, Boom = blow it up in the air.
-- The rocket is an invisible part in workspace.DramaRockets; every client draws it. The blast throws people up high,
-- also the owner (rocket jump, no damage).
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.DramaLauncher)

local DramaLauncher = {}
local kit: any
local folder: Folder
type Rocket = { Pos: Vector3, Dir: Vector3, Aim: Vector3?, Boom: boolean }
local steered: { [Player]: Rocket } = {}
local UP = Vector3.new(0, 1, 0)

local function throw(from: Vector3, to: Vector3, out: number, up: number): Vector3
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	return (if d.Magnitude > 0.3 then d.Unit * out else Vector3.zero) + UP * up
end

local function explode(player: Player, weapon: any, pos: Vector3, steer: boolean)
	kit.Fx(weapon.Id, "Boom", player, { Pos = pos, Steered = steer })
	for _, target in kit.Targets(player, pos, T.Radius) do
		if kit.Sees(pos, target) then
			local near = 1 - (target.Root.Position - pos).Magnitude / T.Radius * 0.35
			kit.Hit(target, player, { Weapon = weapon, Damage = weapon.Damage, Power = 1, Seconds = 1.8, Velocity = throw(pos, target.Root.Position, T.Out, T.Up * near) })
		end
	end
	kit.HitProps(pos, T.Radius, player, weapon.Damage)
	kit.HitBarrels(pos, T.Radius + 2, player)
	local char, hum, root = kit.GetAlive(player)
	if char and (root.Position - pos).Magnitude <= T.JumpRadius and not hum.SeatPart and not root.Anchored and not kit.InSpecialArea(char)
		and not kit.IsKnocked(player) and not kit.IsCarrying(player) and player:GetAttribute("CarryingSwellCrate") == nil then
		kit.Push(player, throw(pos, root.Position, T.JumpOut, T.JumpUp))
	end
end

local function launch(player: Player, origin: Vector3, dir: Vector3, aim: Vector3?)
	local weapon = kit.Config.Weapons.drama_rocket
	local r: Rocket = { Pos = origin, Dir = dir, Aim = aim, Boom = false }
	local char = player.Character
	if not char then
		return
	end
	local params = kit.RayParams(char)
	local part = Instance.new("Part")
	part.Name = "Rocket"
	part.Size = Vector3.new(1, 1, 3)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CFrame = CFrame.lookAt(origin, origin + dir)
	part:SetAttribute("Owner", player.UserId)
	part:SetAttribute("Steered", aim ~= nil)
	part.Parent = folder
	if aim then
		steered[player] = r
	end
	local caught, left = false, weapon.Range
	local forget = kit.AddProjectile({
		Kind = "rocket",
		Owner = player,
		Position = function()
			return r.Pos
		end,
		Remove = function()
			caught = true
		end,
	})
	kit.Stepper(function(dt: number): boolean
		if caught or not player.Parent then
			return false
		end
		r.Dir = T.Steer(r.Pos, r.Dir, r.Aim, dt)
		local len = math.min(T.Speed * dt, left)
		local result = workspace:Raycast(r.Pos, r.Dir * len, params)
		if result then
			local barrel = kit.GetBarrel(result.Instance)
			if barrel then
				kit.ExplodeBarrel(barrel, player)
			end
			explode(player, weapon, result.Position - r.Dir * 0.5, aim ~= nil)
			return false
		end
		r.Pos += r.Dir * len
		left -= len
		if left <= 0.01 or r.Boom then
			explode(player, weapon, r.Pos, aim ~= nil)
			return false
		end
		part.CFrame = CFrame.lookAt(r.Pos, r.Pos + r.Dir)
		return true
	end, function()
		forget()
		part:Destroy()
		if steered[player] == r then
			steered[player] = nil
			if caught then
				kit.FxTo(player, weapon.Id, "Caught", player)
			end
		end
	end)
end

function DramaLauncher.Init(k: any)
	kit = k
	folder = Instance.new("Folder")
	folder.Name = T.Folder
	folder.Parent = workspace
	-- for the vacuum and the parry: flies straight
	kit.LaunchRocket = function(player: Player, origin: Vector3, dir: Vector3)
		launch(player, origin, dir.Unit, nil)
	end
end

function DramaLauncher.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	local r = steered[player]
	if action == "Fire" then
		if not kit.IsVector(payload) or r or kit.InSpecialArea(who.Char) then
			return
		end
		local head = who.Char:FindFirstChild("Head") :: BasePart?
		local origin = if head then head.Position else who.Root.Position
		if (payload - origin).Magnitude < 1 or not kit.Cooldown(player, "rocket", who.Weapon.Cooldown) then
			return
		end
		kit.Fx(who.Weapon.Id, "Fire", player, nil, player)
		launch(player, origin, (payload - origin).Unit, payload)
	elseif action == "Steer" and r and kit.IsVector(payload) then
		r.Aim = payload
	elseif action == "Boom" and r then
		r.Boom = true
	end
end

function DramaLauncher.OnLeave(player: Player)
	steered[player] = nil
end

return DramaLauncher
