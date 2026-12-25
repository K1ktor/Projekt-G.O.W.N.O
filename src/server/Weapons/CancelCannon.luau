-- Cancel Cannon (server): Charge (hold) -> Fire (let go): the direction is locked, the line glows for T.Lock seconds, then
-- everybody in it flies away and is a deleted user for a while (effect "Cancelled" in WeaponStatus).
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.CancelCannon)

local CancelCannon = {}
local kit: any
type Charge = { At: number, Locked: boolean }
local charges: { [Player]: Charge } = {}
local readyAt: { [Player]: number } = {}
local UP = Vector3.new(0, 1, 0)

function CancelCannon.Init(k: any)
	kit = k
end

local function able(who: any): boolean
	return kit.GetAlive(who.Player) == who.Char and who.Tool.Parent == who.Char and not kit.IsKnocked(who.Player) and not kit.IsPinned(who.Player)
		and not who.Char:GetAttribute("StatusBusy") and not kit.InSpecialArea(who.Char)
end

local function headOf(who: any): Vector3
	local head = who.Char:FindFirstChild("Head") :: BasePart?
	return if head then head.Position else who.Root.Position
end

-- through people, cars and barrels until something solid
local function reach(who: any, from: Vector3, dir: Vector3, barrels: { [Instance]: boolean }?): number
	local params = kit.RayParams(who.Char)
	local exclude = params.FilterDescendantsInstances
	for _ = 1, 30 do
		local result = workspace:Raycast(from, dir * who.Weapon.Range, params)
		if not result then
			return who.Weapon.Range
		end
		local barrel = kit.GetBarrel(result.Instance)
		local body = result.Instance:FindFirstAncestorOfClass("Model")
		local through: Instance? = barrel or kit.VehicleFromPart(result.Instance)
			or (if body and (body:FindFirstChildOfClass("Humanoid") or kit.TargetFromPart(result.Instance, who.Player)) then body else nil)
		if not through then
			return (result.Position - from).Magnitude
		end
		if barrel and barrels then
			barrels[barrel] = true
		end
		table.insert(exclude, through)
		params.FilterDescendantsInstances = exclude
	end
	return who.Weapon.Range
end

local function fire(who: any, dir: Vector3, level: number)
	local player, w = who.Player, who.Weapon
	local from = headOf(who)
	local barrels: { [Instance]: boolean } = {}
	local len = reach(who, from, dir, barrels)
	local radius = T.Radius(level)
	kit.Fx(w.Id, "Beam", player, { From = from, To = from + dir * len, Radius = radius })
	local out = Vector3.new(dir.X, 0, dir.Z)
	out = if out.Magnitude > 0.05 then out.Unit else Vector3.zero
	for _, target in kit.Targets(player, from + dir * len / 2, len / 2 + radius) do
		local closest = from + dir * math.clamp((target.Root.Position - from):Dot(dir), 0, len)
		-- a step back from the end point: it lies exactly on the wall
		if (target.Root.Position - closest).Magnitude > radius or not kit.Sees(closest - dir * 0.2, target) then
			continue
		end
		local opts = { Weapon = w, Damage = w.Damage * (0.6 + 0.4 * level), Power = 1, Velocity = out * T.Out + UP * T.Up }
		if target.Dummy then
			kit.Hit(target, player, opts)
		elseif kit.Tap(target, player, opts) then
			kit.Status.Apply(target, player, "Cancelled")
		end
	end
	kit.HitProps(from + dir * len, radius, player, w.Damage)
	for barrel in barrels do
		kit.ExplodeBarrel(barrel, player)
	end
end

local function stop(who: any)
	charges[who.Player] = nil
	kit.Fx(who.Weapon.Id, "Stop", who.Player)
end

function CancelCannon.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	local now = os.clock()
	local c = charges[player]
	if action == "Charge" then
		if c or now < (readyAt[player] or 0) - 0.3 or kit.InSpecialArea(who.Char) then
			return
		end
		local mine: Charge = { At = now, Locked = false }
		charges[player] = mine
		kit.Fx(who.Weapon.Id, "Charge", player, nil, player)
		kit.Stepper(function(): boolean
			if charges[player] ~= mine then
				return false
			elseif not able(who) or (not mine.Locked and os.clock() - mine.At > T.MaxHold + 1) then
				stop(who)
				return false
			end
			return true
		end)
	elseif action == "Stop" and c and not c.Locked then
		stop(who)
	elseif action == "Fire" and c and not c.Locked then
		local from = headOf(who)
		if not kit.IsVector(payload) or (payload - from).Magnitude < 0.5 or now - c.At < T.MinCharge - 0.1 then
			stop(who)
			return
		end
		c.Locked = true
		readyAt[player] = now + who.Weapon.Cooldown
		local dir = (payload - from).Unit
		local level = T.Level(now - c.At)
		kit.Fx(who.Weapon.Id, "Lock", player, { Dir = dir, Length = reach(who, from, dir), Radius = T.Radius(level) }, player)
		task.delay(T.Lock, function()
			if charges[player] == c then -- else: knocked or put away meanwhile
				charges[player] = nil
				if able(who) then
					fire(who, dir, level)
				end
			end
		end)
	end
end

function CancelCannon.OnLeave(player: Player)
	charges[player], readyAt[player] = nil, nil
end

return CancelCannon
