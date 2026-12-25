-- Clout Vacuum (server): hold = suck barrels, rockets, map props and people; release = shoot the last thing back.
-- Actions: Suck(aim), repeated while the button is held | Fire(aim) | Stop | Drop
-- The tank lives here; the tool shows it (Slot1..3, attribute "Tank" = "duck,barrel").
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.CloutVacuum)

type State = { Player: Player, Weapon: any, Tool: Tool, Char: Model, Root: BasePart, Humanoid: Humanoid, Items: { string }, Dir: Vector3, AimAt: number, Run: any?, Victim: any?, Conns: { RBXScriptConnection } }

local CloutVacuum = {}
local kit: any
local states: { [Player]: State } = {}
local function weak(): any
	return setmetatable({}, { __mode = "k" })
end
local restUntil = weak() -- player or dummy that was just swallowed -> time
local tuggedAt = weak()
local taken = weak() -- projectiles and map props already on their way into a tank
local borrowed = 0 -- barrels and props missing from the map right now

function CloutVacuum.Init(k: any)
	kit = k
end

----------------------------------------------------------------------
-- tank
----------------------------------------------------------------------
local function showTank(s: State)
	for i = 1, T.TankSize do
		local slot = s.Tool:FindFirstChild("Slot" .. i) :: BasePart?
		local item = T.Items[s.Items[i]]
		if slot then
			slot.Color = if item then item.Color else Color3.new(1, 1, 1)
			slot.Transparency = if item then 0 else 0.9
		end
	end
	s.Tool:SetAttribute("Tank", table.concat(s.Items, ","))
end

local function forget(player: Player)
	local s = states[player]
	if not s then
		return
	end
	states[player] = nil
	for _, c in s.Conns do
		c:Disconnect()
	end
	table.clear(s.Items)
	showTank(s)
end

local function stateOf(who: any): State
	local s = states[who.Player]
	if s and s.Tool == who.Tool and s.Char == who.Char then
		return s
	end
	forget(who.Player)
	local new: State = {
		Player = who.Player, Weapon = who.Weapon, Tool = who.Tool, Char = who.Char, Root = who.Root, Humanoid = who.Humanoid,
		Items = {}, Dir = who.Root.CFrame.LookVector, AimAt = 0, Run = nil, Victim = nil, Conns = {},
	}
	local function drop()
		if states[who.Player] == new then
			forget(who.Player)
		end
	end
	new.Conns = { who.Tool.Unequipped:Connect(drop), who.Humanoid.Died:Connect(drop) }
	states[who.Player] = new
	return new
end

-- still alive, on their feet and holding this vacuum
local function ready(s: State): boolean
	return states[s.Player] == s and s.Tool.Parent == s.Char and kit.GetAlive(s.Player) == s.Char and not kit.IsKnocked(s.Player) and not kit.IsPinned(s.Player) and not kit.InSpecialArea(s.Char)
end

local function headOf(s: State): Vector3
	local head = s.Char:FindFirstChild("Head") :: BasePart?
	return if head then head.Position else s.Root.Position
end

local function aimDir(s: State, aim: Vector3): Vector3
	local d = aim - headOf(s)
	return if d.Magnitude > 0.5 then d.Unit else s.Root.CFrame.LookVector
end

----------------------------------------------------------------------
-- sucking things in
----------------------------------------------------------------------
local function inSight(s: State, point: Vector3, target: Instance?): boolean
	local hit = workspace:Raycast(s.Root.Position, point - s.Root.Position, kit.RayParams(s.Char))
	return not hit or (target ~= nil and (hit.Instance == target or hit.Instance:IsDescendantOf(target)))
end

-- Barrels and props are only taken out of the world for a while. The services that own them skip
-- things without a parent, and everything they know about them stays valid.
local function borrow(inst: Instance, seconds: number)
	taken[inst] = true
	borrowed += 1
	local parent = inst.Parent :: Instance
	task.delay(0.1, function() -- the clients copy it for the fly-in first
		local part = if inst:IsA("Model") then inst.PrimaryPart else inst
		if inst.Parent ~= parent or not part or not part.Anchored then
			taken[inst] = nil
			borrowed -= 1
			return -- blown up or run over in the meantime
		end
		inst.Parent = nil
		task.wait(seconds)
		taken[inst] = nil
		borrowed -= 1
		if parent.Parent then
			inst.Parent = parent
		end
	end)
end

local function store(s: State, kind: string, from: Vector3, prop: Instance?)
	table.insert(s.Items, kind)
	showTank(s)
	kit.Fx(s.Weapon.Id, "Grab", s.Player, { Kind = kind, From = from, Prop = prop })
end

local function randomJunk(): string
	return T.Junk[math.random(#T.Junk)]
end

local function catchProjectile(s: State): boolean
	for _, p in kit.Projectiles(s.Root.Position, T.Range) do
		local at = p.Position()
		if p.Owner ~= s.Player and not taken[p] and T.InCone(s.Root.Position, s.Dir, at) and inSight(s, at) then
			taken[p] = true
			p.Remove()
			store(s, if T.Items[p.Kind] then p.Kind else randomJunk(), at)
			return true
		end
	end
	return false
end

local function grabBarrel(s: State): boolean
	local map = workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Barrels")
	for _, b in if folder then folder:GetChildren() else {} do
		if b:IsA("PVInstance") and kit.GetBarrel(b) == b and not taken[b] then
			local at = b:GetPivot().Position
			if T.InCone(s.Root.Position, s.Dir, at) and inSight(s, at, b) then
				store(s, "barrel", at, b)
				borrow(b, T.BarrelRespawn)
				return true
			end
		end
	end
	return false
end

-- trees, lamps, benches: MapService marks everything a car can smash with this collision group
local function grabProp(s: State): boolean
	if borrowed >= T.MaxBorrowed then
		return false -- ground junk does it too
	end
	for _, part in workspace:GetPartBoundsInRadius(s.Root.Position + s.Dir * T.Range / 2, T.Range / 2) do
		if part.CollisionGroup == "MapBreakables" and T.InCone(s.Root.Position, s.Dir, part.Position) then
			local model = part:FindFirstAncestorOfClass("Model")
			if model and not taken[model] and inSight(s, part.Position, model) then
				store(s, randomJunk(), part.Position, model)
				borrow(model, T.PropRespawn)
				return true
			end
		end
	end
	return false
end

local function groundJunk(s: State)
	local flat = Vector3.new(s.Dir.X, 0, s.Dir.Z)
	local at = s.Root.Position + (if flat.Magnitude > 0.05 then flat.Unit else s.Root.CFrame.LookVector) * 8
	local ground = workspace:Raycast(at, Vector3.new(0, -12, 0), kit.RayParams(s.Char))
	store(s, randomJunk(), if ground then ground.Position else at)
end

----------------------------------------------------------------------
-- sucking people in
----------------------------------------------------------------------
local function spitOut(s: State, target: any)
	kit.Fx(s.Weapon.Id, "Spit", s.Player, s.Dir)
	kit.Hit(target, s.Player, { Weapon = s.Weapon, Damage = s.Weapon.Damage, Velocity = s.Dir * T.SpitSpeed + Vector3.new(0, 35, 0), Seconds = 1.8, Power = 1 })
end

local function swallow(s: State, target: any)
	local victim, dummy = target.Player, target.Dummy
	if victim and not kit.Pin(target, s.Player, T.HoldTime, "SUCKED IN!", T.Color) then
		restUntil[victim] = os.clock() + 1 -- parried or immune: don't ask again every tick
		return
	end
	restUntil[victim or dummy] = os.clock() + T.HoldTime + T.VictimRest
	s.Victim = target
	kit.Fx(s.Weapon.Id, "Swallow", s.Player, target.Char)
	local root: BasePart = target.Root
	local at = root.Position
	local params = kit.RayParams(s.Char)
	params.FilterDescendantsInstances = { target.Char, table.unpack(params.FilterDescendantsInstances) }
	local t = 0
	local function held(): boolean
		return root.Parent ~= nil and (if victim then kit.IsPinned(victim) else not dummy.Down)
	end
	local function upright()
		local flat = Vector3.new(s.Dir.X, 0, s.Dir.Z)
		root.CFrame = CFrame.lookAt(at, at - (if flat.Magnitude > 0.05 then flat else Vector3.zAxis))
	end
	kit.Stepper(function(dt: number): boolean
		t += dt
		-- upright again a moment before the pin ends, so nobody is let go upside down
		if t >= T.HoldTime - 0.08 or not held() or not ready(s) then
			return false
		end
		-- head first in the nozzle, spinning; never dragged through walls or into places closed to them
		local spot = kit.MuzzlePos(s.Tool, s.Root.Position + s.Dir * 4) + s.Dir * 1.5
		spot = Vector3.new(spot.X, math.max(spot.Y, s.Root.Position.Y), spot.Z)
		local jump = (spot - at).Magnitude > 12 -- the shooter teleported
		if not jump and not workspace:Raycast(s.Root.Position, spot - s.Root.Position, params) and (not victim or kit.MayEnter(victim, spot, target.State == "thief")) then
			at = spot
		end
		root.CFrame = CFrame.lookAt(at, at + s.Dir) * CFrame.Angles(math.pi / 2, t * 18, 0)
		return true
	end, function()
		local whole = held() and t >= T.HoldTime - 0.08
		if held() then
			upright()
		end
		task.delay(0.16, function() -- the pin is over by now
			s.Victim = nil
			if whole and ready(s) and root.Parent then
				spitOut(s, target)
			elseif dummy and not dummy.Down and root.Parent then
				root.CFrame = dummy.Home
			end
		end)
	end)
end

local function tug(s: State, target: any, nozzle: Vector3)
	local victim, root = target.Player, target.Root
	local hum = target.Char:FindFirstChildOfClass("Humanoid")
	if root.Anchored or (hum and hum.SeatPart) or os.clock() - (tuggedAt[victim] or 0) < T.TugEvery then
		return
	end
	tuggedAt[victim] = os.clock()
	local d = nozzle - root.Position
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude < 0.1 then
		return
	end
	local near = 1 - math.clamp(flat.Magnitude / T.Range, 0, 1)
	local v = root.AssemblyLinearVelocity
	local pull = math.clamp(T.TugMax - v:Dot(flat.Unit), 0, T.TugFar + (T.TugNear - T.TugFar) * near)
	kit.Push(victim, v + flat.Unit * pull)
end

-- everybody in the cone comes closer; the nearest one in reach goes in. Returns the dummies to drag.
local function pullPeople(s: State, started: number): { any }
	local now = os.clock()
	local dummies = {}
	local nozzle = s.Root.Position + s.Dir * 4
	for _, target in kit.Targets(s.Player, s.Root.Position, T.Range) do
		local victim = target.Player
		local close = (target.Root.Position - s.Root.Position).Magnitude <= T.SwallowRange
		if T.InCone(s.Root.Position, s.Dir, target.Root.Position) and (restUntil[victim or target.Dummy] or 0) < now and kit.Sees(s.Root.Position, target) then
			if victim and not kit.MayEnter(victim, s.Root.Position, target.State == "thief") then
				continue
			end
			if target.Dummy and target.Dummy.Giant then -- too big for the tank: the suction itself hurts
				restUntil[target.Dummy] = now + 0.4
				kit.Tap(target, s.Player, { Weapon = s.Weapon, Damage = 10, Power = 0.1 })
				continue
			end
			if close and now - started >= T.SwallowAfter then
				swallow(s, target)
				if s.Victim then
					return {}
				end
			elseif victim then
				tug(s, target, nozzle)
			else
				table.insert(dummies, target.Dummy)
			end
		end
	end
	return dummies
end

local function startSucking(s: State)
	local run = {}
	s.Run = run
	local started = os.clock()
	local tickAt, grabAt, lastGrab = started + T.TapTime, 0, started
	local dummies: { any } = {}
	local dragged: { [any]: Instance } = {}
	kit.Fx(s.Weapon.Id, "Suck", s.Player, nil, s.Player)
	kit.Stepper(function(dt: number): boolean
		local now = os.clock()
		if s.Run ~= run or not ready(s) or now - s.AimAt > T.AimTimeout or kit.VehicleOf(s.Humanoid) then
			return false
		end
		if s.Victim or now - started < T.TapTime then
			return true -- the nozzle is plugged
		end
		local room = #s.Items < T.TankSize
		if room and catchProjectile(s) then
			lastGrab = now
		end
		for _, d in dummies do -- anchored, so the server drags them itself
			if not d.Down then
				local to = s.Root.Position - d.Root.Position
				local flat = Vector3.new(to.X, 0, to.Z)
				if flat.Magnitude > 4 then
					dragged[d] = d.Model
					d.Root.CFrame += flat.Unit * 14 * dt
				end
			end
		end
		if now < tickAt then
			return true
		end
		tickAt = now + 0.1
		if #s.Items < T.TankSize and now >= grabAt then
			if grabBarrel(s) or grabProp(s) then
				grabAt, lastGrab = now + T.GrabEvery, now
			elseif now - lastGrab >= T.GroundJunkAfter then
				groundJunk(s)
				grabAt, lastGrab = now + T.GrabEvery, now
			end
		end
		dummies = pullPeople(s, started)
		return true
	end, function()
		if s.Run == run then
			s.Run = nil
		end
		if not s.Run then
			kit.Fx(s.Weapon.Id, "SuckEnd", s.Player, nil, s.Player)
		end
		task.delay(2, function()
			for d, model in dragged do
				if d.Model == model and not d.Down then
					d.Root.CFrame = d.Home
				end
			end
		end)
	end)
end

----------------------------------------------------------------------
-- shooting
----------------------------------------------------------------------
local function puff(s: State, dir: Vector3)
	kit.Fx(s.Weapon.Id, "Puff", s.Player, nil, s.Player)
	local from = s.Root.Position
	for _, target in kit.Targets(s.Player, from, T.PuffRange) do
		if T.InCone(from, T.SuckDir(dir), target.Root.Position) and kit.Sees(from, target) then
			local velocity = T.SuckDir(dir) * 45 + Vector3.new(0, 22, 0)
			if target.Dummy then
				kit.Hit(target, s.Player, { Damage = 5, Velocity = velocity, Power = 0.2 })
			else
				local hum = target.Char:FindFirstChildOfClass("Humanoid")
				if not target.Root.Anchored and not (hum and hum.SeatPart) then
					kit.Push(target.Player, velocity)
				end
			end
		end
	end
end

local function throwItem(s: State, kind: string, dir: Vector3)
	local player, w = s.Player, s.Weapon
	local pos, velocity = headOf(s), T.ShotVelocity(dir)
	local params = kit.RayParams(s.Char)
	local life, caught = 0, false
	local release = kit.AddProjectile({
		Kind = kind,
		Owner = player,
		Position = function()
			return pos
		end,
		Remove = function()
			caught = true
		end,
	})
	local function finish(at: Vector3, target: any?)
		kit.Fx(w.Id, "End", player, { At = at, Hit = target ~= nil })
		if kind == "barrel" then
			kit.Explode(at, T.BlastRadius, player, T.BlastDamage, { NoWalls = true, Fling = 1.4 })
		elseif target then
			local flat = Vector3.new(velocity.X, 0, velocity.Z)
			kit.Hit(target, player, { Weapon = w, Damage = w.Damage, Velocity = (if flat.Magnitude > 0.1 then flat.Unit else Vector3.zero) * 72 + Vector3.new(0, 36, 0), Seconds = 2, Power = 0.8 })
		end
	end
	kit.Stepper(function(dt: number): boolean
		if caught then
			kit.Fx(w.Id, "End", player, { At = pos })
			return false
		end
		life += dt
		if life > T.ShotLife or not player.Parent then
			kit.Fx(w.Id, "End", player, { At = pos })
			return false
		end
		velocity -= Vector3.new(0, T.ShotGravity * dt, 0)
		local move = velocity * dt
		local hit = workspace:Raycast(pos, move, params)
		local to = if hit then hit.Position else pos + move
		-- the first one near the path of this frame
		local best, bestAlong = nil, math.huge
		local len = (to - pos).Magnitude
		for _, target in kit.Targets(player, (pos + to) / 2, len / 2 + T.HitRadius) do
			local along = if len > 0 then math.clamp((target.Root.Position - pos):Dot(move.Unit), 0, len) else 0
			local near = pos + (if len > 0 then move.Unit else Vector3.zero) * along
			if along < bestAlong and (target.Root.Position - near).Magnitude <= T.HitRadius and kit.Sees(near, target) then
				best, bestAlong = target, along
			end
		end
		if best then
			finish(pos + move.Unit * bestAlong, best)
			return false
		end
		if hit then
			local barrel = kit.GetBarrel(hit.Instance)
			if barrel then
				kit.ExplodeBarrel(barrel, player)
			end
			kit.HitProps(hit.Position, T.HitRadius, player, w.Damage)
			local target = kit.TargetFromPart(hit.Instance, player) -- a car counts as its driver
			if target or kind == "barrel" then
				finish(hit.Position - move.Unit * 0.5, target)
			end
			return false -- junk bounces on for show on the clients
		end
		pos = to
		return true
	end, release)
end

local function fire(s: State, dir: Vector3)
	s.Run = nil
	s.Dir = T.SuckDir(dir)
	if s.Victim or not kit.Cooldown(s.Player, "shot", s.Weapon.Cooldown) then
		return -- with somebody in the nozzle, letting go only aims the spit
	end
	local kind = table.remove(s.Items)
	if not kind then
		puff(s, dir)
		return
	end
	showTank(s)
	kit.Fx(s.Weapon.Id, "Shot", s.Player, { Kind = kind, Origin = headOf(s), Dir = dir }, s.Player)
	if kind == "rocket" then
		kit.LaunchRocket(s.Player, headOf(s), dir)
	else
		throwItem(s, kind, dir)
	end
end

function CloutVacuum.OnAction(who: any, action: string, payload: any)
	if kit.InSpecialArea(who.Char) then
		return
	end
	local s = stateOf(who)
	if action == "Suck" and kit.IsVector(payload) then
		s.Dir, s.AimAt = T.SuckDir(aimDir(s, payload)), os.clock()
		if not s.Run and not kit.VehicleOf(who.Humanoid) and kit.Cooldown(who.Player, "suck", 0.2) then
			startSucking(s)
		end
	elseif action == "Fire" and kit.IsVector(payload) then
		fire(s, aimDir(s, payload))
	elseif action == "Stop" then
		s.Run = nil
	elseif action == "Drop" and #s.Items > 0 then
		kit.Fx(who.Weapon.Id, "Drop", who.Player, table.clone(s.Items), who.Player)
		table.clear(s.Items)
		showTank(s)
	end
end

function CloutVacuum.OnLeave(player: Player)
	forget(player)
end

return CloutVacuum
