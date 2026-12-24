-- Clapback Glove (server): Slap = light hit (3 in a row knock), Charge -> Release = charged slap up to a HOME RUN,
-- Parry = short window that blocks a hit and gives it back. Charge time is measured here, never sent by the client.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.ClapbackGlove)

type State = { Charge: { At: number }?, RecoverUntil: number, LockUntil: number, ParryUntil: number, ParryTool: Tool?, Answered: { [Player]: boolean }, Combo: number, ComboAt: number, ComboChar: Model? }

local ClapbackGlove = {}
local kit: any
local ID = "clapback_glove"
local states: { [Player]: State } = {}
local flights = 0

local function stateOf(player: Player): State
	local st = states[player]
	if not st then
		st = { RecoverUntil = 0, LockUntil = 0, ParryUntil = 0, Answered = {}, Combo = 0, ComboAt = 0 }
		states[player] = st
	end
	return st
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDir(v: Vector3, fallback: Vector3): Vector3
	local f = flat(v)
	return if f.Magnitude > 0.1 then f.Unit else fallback
end

local function ready(who: any): boolean
	return kit.GetAlive(who.Player) == who.Char and who.Tool.Parent == who.Char and not who.Humanoid.SeatPart
		and not kit.IsKnocked(who.Player) and not kit.IsPinned(who.Player) and not kit.InSpecialArea(who.Char)
end

local function uncharge(player: Player, st: State)
	if st.Charge then
		st.Charge = nil
		kit.Fx(ID, "Uncharge", player, nil, player)
	end
end

-- targets in a wide cone in front, nearest first
local function inFront(who: any, dir: Vector3, reach: number): { any }
	local out = {}
	for _, target in kit.Targets(who.Player, who.Root.Position, reach) do
		local d = flat(target.Root.Position - who.Root.Position)
		if (d.Magnitude < 3 or d.Unit:Dot(dir) > 0.3) and kit.Sees(who.Root.Position, target) then
			table.insert(out, target)
		end
	end
	return out
end

local function ground(pos: Vector3): boolean
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	return workspace:Raycast(pos + Vector3.new(0, 60, 0), Vector3.new(0, -140, 0), params) ~= nil
end

-- Shortens the throw until it ends on an island and not in a locked zone or somebody's base; else mostly up.
local function flight(target: any, dir: Vector3, out: number, up: number): Vector3
	local pos = target.Root.Position
	local seconds = 2 * up / workspace.Gravity
	for _, k in { 1, 0.75, 0.5, 0.3 } do
		local land = pos + dir * out * k * seconds
		local stop = land + dir * out * k * T.Slide
		if ground(land) and ground(stop) and (not target.Player or kit.MayEnter(target.Player, land) and kit.MayEnter(target.Player, stop)) then
			return dir * out * k + Vector3.new(0, up, 0)
		end
	end
	return dir * 8 + Vector3.new(0, up, 0)
end

-- follows a home run and tells everybody how far it went
local function measure(target: any, attacker: Player, from: Vector3, perfect: boolean)
	flights += 1
	local id = flights
	kit.Fx(ID, "HomeRun", attacker, { Id = id, Char = target.Char, From = from, Perfect = perfect })
	local last, time, still = from, 0, 0
	kit.Stepper(function(dt: number): boolean
		local pos = target.Root.Position
		local moved = (pos - last).Magnitude
		time += dt
		if not target.Root.Parent or moved > 120 or time > T.Levels[3].Seconds + (if perfect then T.PerfectSeconds else 0) then
			return false -- gone, rescued from the void, or already walking again
		end
		still = if moved < 0.05 then still + dt else 0
		last = pos
		return time < 0.9 or still < 0.3
	end, function()
		kit.Fx(ID, "Landed", attacker, { Id = id, Pos = last, Meters = math.min(T.MaxMeters, math.floor(flat(last - from).Magnitude * T.MetersPerStud)) })
	end)
end

local function hitCharged(target: any, attacker: Player, dir: Vector3, level: number, perfect: boolean, weapon: any, unblockable: boolean): boolean
	local L = T.Levels[level]
	local thief = target.State == "thief"
	local boost = if perfect then T.PerfectBoost else 1
	-- a thief is only shoved a little, so a friend can't throw the loot home
	local velocity = if thief then dir * T.Levels[1].Out + Vector3.new(0, T.Levels[1].Up, 0) else flight(target, dir, L.Out * boost, L.Up * boost)
	local from = target.Root.Position
	local landed = kit.Hit(target, attacker, { Weapon = weapon, Damage = L.Damage, Velocity = velocity, Seconds = L.Seconds + (if perfect then T.PerfectSeconds else 0), Power = L.Power, Level = level, Perfect = perfect, Unblockable = unblockable })
	if landed and level == 3 and not thief then
		measure(target, attacker, from, perfect)
	end
	return landed
end

local function firstSolid(who: any, to: Vector3): Instance?
	local params = kit.RayParams(who.Char)
	params.RespectCanCollide = true -- trigger zones don't count
	local hit = workspace:Raycast(who.Root.Position, to - who.Root.Position, params)
	return hit and hit.Instance
end

local function hitBarrels(who: any, dir: Vector3, reach: number)
	local seen = {}
	for _, part in workspace:GetPartBoundsInRadius(who.Root.Position + dir * reach * 0.6, reach * 0.6) do
		local barrel = kit.GetBarrel(part)
		if barrel and not seen[barrel] then
			seen[barrel] = true
			local hit = firstSolid(who, part.Position)
			if not hit or kit.GetBarrel(hit) == barrel then
				kit.ExplodeBarrel(barrel, who.Player)
			end
		end
	end
end

local function slap(who: any, st: State, dir: Vector3)
	uncharge(who.Player, st)
	kit.Fx(ID, "Slap", who.Player, nil, who.Player)
	kit.HitProps(who.Root.Position + dir * 4, 4, who.Player, T.SlapDamage)
	local target = inFront(who, dir, T.SlapReach)[1]
	local now = os.clock()
	if not target then
		st.Combo = 0
		return
	end
	st.Combo = if st.ComboChar == target.Char and now - st.ComboAt < T.ComboWindow then st.Combo + 1 else 1
	st.ComboChar, st.ComboAt = target.Char, now
	local landed
	if st.Combo >= T.ComboHits then
		st.Combo = 0
		landed = kit.Hit(target, who.Player, { Weapon = who.Weapon, Damage = T.SlapDamage * 2, Velocity = dir * 42 + Vector3.new(0, 38, 0), Seconds = 1, Power = 0.5 })
	else
		local hum = target.Char:FindFirstChildOfClass("Humanoid")
		-- a push on a driver would move the whole car
		local shove = if hum and hum.SeatPart then nil else dir * T.SlapOut + Vector3.new(0, T.SlapUp, 0)
		landed = kit.Tap(target, who.Player, { Weapon = who.Weapon, Damage = T.SlapDamage, Velocity = shove, Power = 0.2 })
	end
	if not landed then
		st.Combo = 0
	end
end

local function charge(who: any, st: State)
	-- the second check limits how often everybody else has to draw a new big glove
	if st.Charge or os.clock() < st.RecoverUntil - T.Slack or not kit.Cooldown(who.Player, "charge", 0.25) then
		return
	end
	local mine = { At = os.clock() }
	st.Charge = mine
	kit.Fx(ID, "Charge", who.Player, nil, who.Player)
	kit.Stepper(function(): boolean
		if st.Charge ~= mine then
			return false
		end
		if ready(who) and os.clock() - mine.At < T.MaxHold + 0.5 then
			return true
		end
		uncharge(who.Player, st)
		return false
	end)
end

local function release(who: any, st: State, dir: Vector3)
	local mine = st.Charge
	local held = if mine then os.clock() - mine.At + T.HoldDelay else 0
	local level = T.LevelAt(held + T.Slack)
	local perfect = T.IsPerfect(held + T.Slack) or T.IsPerfect(held - T.Slack)
	if level == 0 then
		uncharge(who.Player, st)
		return
	end
	st.Charge = nil
	st.Combo = 0
	st.RecoverUntil = os.clock() + T.Recover
	kit.Fx(ID, "Swing", who.Player, level, who.Player)
	local reach = T.Levels[level].Reach
	kit.HitProps(who.Root.Position + dir * reach / 2, reach / 2, who.Player, T.Levels[level].Damage)
	hitBarrels(who, dir, reach)
	-- the lunge carries the attacker forward for a moment: a near miss may still land
	for _ = 1, 3 do
		local targets = inFront(who, dir, reach)
		for _, target in targets do
			hitCharged(target, who.Player, dir, level, perfect, who.Weapon, false)
		end
		if #targets > 0 then
			return
		end
		task.wait(0.06)
		if not ready(who) then
			return
		end
	end
end

local function parry(who: any, st: State, aim: Vector3)
	uncharge(who.Player, st)
	local now = os.clock()
	st.ParryUntil = now + T.ParryWindow
	st.LockUntil = st.ParryUntil + T.ParryMiss
	st.ParryTool = who.Tool
	st.Answered = {}
	kit.Fx(ID, "Parry", who.Player, nil, who.Player)
	kit.Stepper(function(): boolean
		if os.clock() > st.ParryUntil or not ready(who) then
			return false
		end
		local from = who.Root.Position
		for _, p in kit.Projectiles(from, T.RocketReach) do
			local pos = p.Position()
			if p.Kind == "rocket" and p.Owner ~= who.Player and not firstSolid(who, pos) then
				local dir = aim - pos
				p.Remove()
				kit.LaunchRocket(who.Player, pos, if dir.Magnitude > 1 then dir else who.Root.CFrame.LookVector)
				st.LockUntil = 0
				kit.Fx(ID, "Clap", who.Player, { Pos = pos })
			end
		end
		return true
	end)
end

-- CombatService asks before every blockable hit
local function onHit(player: Player, attacker: Player?, info: any): boolean?
	local st = states[player]
	local char, _, root = kit.GetAlive(player)
	if not st or not char or os.clock() > st.ParryUntil or not st.ParryTool or st.ParryTool.Parent ~= char then
		return nil
	end
	st.LockUntil = 0
	if attacker and st.Answered[attacker] then
		return true -- one shotgun blast, one answer
	end
	kit.Fx(ID, "Clap", player, { Pos = root.Position })
	local aRoot: BasePart? = nil
	if attacker then
		local _, _, r = kit.GetAlive(attacker)
		aRoot = r
		st.Answered[attacker] = true
	end
	if aRoot and attacker ~= player and (aRoot.Position - root.Position).Magnitude <= T.ParryReach then
		local level = info.Level or 2 -- a home run comes back as a home run
		-- after the attacker's own hit code is done
		task.defer(function()
			local target = kit.TargetFromPart(aRoot, player)
			if target and kit.Sees(root.Position, target) then
				hitCharged(target, player, flatDir(aRoot.Position - root.Position, root.CFrame.LookVector), level, info.Perfect == true, kit.Config.Weapons[ID], true)
			end
		end)
	end
	return true
end

function ClapbackGlove.Init(k: any)
	kit = k
	kit.OnHitFilter(onHit)
end

function ClapbackGlove.OnAction(who: any, action: string, payload: any)
	local st = stateOf(who.Player)
	if action == "Drop" then
		uncharge(who.Player, st)
		return
	end
	if os.clock() < st.LockUntil or not ready(who) then
		return
	end
	if action == "Charge" then
		charge(who, st)
		return
	end
	if not kit.IsVector(payload) then
		return
	end
	local dir = flatDir(payload - who.Root.Position, who.Root.CFrame.LookVector)
	if action == "Slap" and os.clock() >= st.RecoverUntil - T.Slack and kit.Cooldown(who.Player, "swing", who.Weapon.Cooldown) then
		slap(who, st, dir)
	elseif action == "Release" then
		release(who, st, dir)
	elseif action == "Parry" then
		parry(who, st, payload)
	end
end

function ClapbackGlove.OnLeave(player: Player)
	local st = states[player]
	if st then
		st.Charge = nil
		states[player] = nil
	end
end

return ClapbackGlove
