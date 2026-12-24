-- Selfie Hook (server). "Fire" { From, Point, Target?, Anchor? }: the client says what it hit, the server checks it.
-- Scenery: the player's own client moves them; the server allows the anchor and watches until they land.
-- Person: yanked to the shooter. "Release" = the stick lets go, "Land" = back on the ground.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.SelfieHook)


local SelfieHook = {}
local kit: any
type Hook = { Point: Vector3, Roped: boolean, Ok: Vector3?, Until: number }
local hooks: { [Player]: Hook } = {}
local movedAt: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any -- last time somebody was yanked

local WATCH = 0.1
local LEVEL_LOCKED, BASE, LOOT, AREA, FAR = "Level", "Base", "Loot", "Area", "Far" -- reasons, texts on the client

function SelfieHook.Init(k: any)
	kit = k
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- why this player may not be moved by the hook right now
local function moveBan(who: any): string?
	if kit.IsCarrying(who.Player) or who.Player:GetAttribute("CarryingSwellCrate") ~= nil then
		return LOOT
	elseif kit.InSpecialArea(who.Char) or who.Humanoid.SeatPart or who.Root.Anchored then
		return AREA
	end
	return nil
end

local function placeBan(player: Player, pos: Vector3): string?
	if kit.MayEnter(player, pos) then
		return nil
	elseif not kit.MayEnter(player, pos, true) then
		return LEVEL_LOCKED
	end
	return BASE
end

local function letGo(player: Player, hook: Hook)
	if hook.Roped then
		hook.Roped = false
		hook.Until = os.clock() + T.GlideSeconds + 0.5
		kit.Fx("selfie_stick", "Release", player, nil, player)
	end
end

local function finish(player: Player)
	local hook = hooks[player]
	if hook then
		letGo(player, hook)
		hooks[player] = nil
	end
end

-- to = the last allowed place, the client steps back there
local function stop(player: Player, reason: string, to: Vector3?)
	finish(player)
	kit.FxTo(player, "selfie_stick", "Stop", player, { Reason = reason, To = to })
end

local function watch(who: any, hook: Hook)
	local player, root = who.Player, who.Root
	while true do
		task.wait(WATCH)
		if hooks[player] ~= hook then
			return
		end
		if kit.GetAlive(player) ~= who.Char or who.Tool.Parent ~= who.Char or kit.IsKnocked(player) or kit.IsPinned(player) or os.clock() > hook.Until then
			finish(player)
			return
		end
		local pos = root.Position
		local ban = moveBan(who)
		if ban then
			stop(player, ban)
			return
		end
		local place = placeBan(player, pos)
		if not place then
			hook.Ok = pos
		elseif hook.Ok then -- swung in from outside; whoever started inside may still get out
			stop(player, place, hook.Ok)
			return
		end
		if hook.Roped and (pos - hook.Point).Magnitude > who.Weapon.Range + 30 then
			stop(player, FAR)
			return
		end
	end
end

-- May this target be moved there? Never across a base border or into a locked island.
-- A thief: only on neutral ground and in the shooter's own base, so nobody can help him home.
local function mayPull(player: Player, target: any, from: Vector3, to: Vector3): boolean
	local victim = target.Player
	if not victim then
		return true
	end
	if not kit.MayEnter(victim, to, true) or not kit.MayEnter(player, from, true) then
		return false
	end
	if target.State == "thief" then
		return kit.MayEnter(player, from) and kit.MayEnter(player, to)
	end
	return kit.MayEnter(victim, from) == kit.MayEnter(victim, to)
end

local function yank(who: any, part: BasePart)
	local player = who.Player
	if kit.GetAlive(player) ~= who.Char or who.Tool.Parent ~= who.Char or kit.IsKnocked(player) or kit.IsPinned(player) or not part.Parent then
		return
	end
	local target = kit.TargetFromPart(part, player)
	local reach = who.Weapon.Range + 15 -- both may have moved while the phone was flying
	if not target or (part.Position - who.Root.Position).Magnitude > reach or not kit.Sees(who.Root.Position, target) then
		return
	end
	local victim = target.Player
	local from = target.Root.Position
	local away = flat(from - who.Root.Position)
	local dir = if away.Magnitude > 0.1 then away.Unit else who.Root.CFrame.LookVector
	local to = who.Root.Position + dir * T.YankGap
	if target.State == "thief" and (to - from).Magnitude > T.ThiefDrag then
		to = from + (to - from).Unit * T.ThiefDrag
	end
	local ground = T.Cast(to + Vector3.new(0, 1, 0), to - Vector3.new(0, 40, 0))
	local now = os.clock()
	local seated = victim and kit.VehicleOf(target.Char:FindFirstChildOfClass("Humanoid"))
	local rested = not victim or now - (movedAt[victim] or -math.huge) >= T.YankRest
	local busy = seated or kit.InSpecialArea(target.Char)
	if busy or not rested or not ground or away.Magnitude < T.YankGap or not mayPull(player, target, from, to) then
		kit.Tap(target, player, { Weapon = who.Weapon, Damage = T.Damage, Power = 0.25 })
		return
	end
	to = Vector3.new(to.X, math.max(ground.Position.Y + 3, to.Y - 6), to.Z)
	local velocity, seconds = T.YankVelocity(from, to, workspace.Gravity)
	local thief = target.State == "thief"
	local landed = kit.Hit(target, player, {
		Weapon = who.Weapon,
		Damage = T.Damage,
		Velocity = if thief then nil else velocity,
		Seconds = seconds + T.Stagger,
		Power = 0.45,
	})
	if not landed then
		return
	end
	if victim then
		movedAt[victim] = now
		if thief then
			kit.Push(victim, velocity) -- kit.Hit would halve it for a thief
		end
		kit.FxTo(victim, who.Weapon.Id, "Yank", player, { Velocity = velocity, Time = seconds })
	else
		task.delay(seconds, function()
			if target.Root.Parent then
				target.Root.AssemblyLinearVelocity = Vector3.new(0, 20, 0) -- hop on arrival instead of flying past
			end
		end)
	end
	kit.Fx(who.Weapon.Id, "Selfie", player, { Root = target.Root, UserId = if victim then victim.UserId else 0, After = seconds })
end

local function fire(who: any, payload: any)
	local player, w = who.Player, who.Weapon
	local from, point, model = payload.From, payload.Point, payload.Target
	local head = who.Char:FindFirstChild("Head") :: BasePart?
	if not head or who.Humanoid.SeatPart or not kit.IsVector(from) or not kit.IsVector(point) then
		return
	end
	if not kit.Cooldown(player, "hook", w.Cooldown) then
		if payload.Anchor == true then
			stop(player, FAR) -- their client is already pulling
		end
		return
	end
	finish(player)
	-- the client is ahead of us by its ping; at swing speed that is many studs
	local slack = 6 + math.min(who.Root.AssemblyLinearVelocity.Magnitude, T.MaxSpeed) * T.LagSlack
	local reach = (point - from).Magnitude
	local fair = (from - head.Position).Magnitude <= slack and reach > 0.1 and reach <= w.Range + 1 and T.Cast(head.Position, from) == nil
	local dir = if reach > 0.1 then (point - from).Unit else who.Root.CFrame.LookVector

	if fair and typeof(model) == "Instance" and model:IsA("Model") then
		local part = (model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Root")) :: BasePart?
		if part and part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local along, beside = T.Beside(from, dir, part.Position)
			local target = kit.TargetFromPart(part, player)
			if along > 0 and along <= w.Range + 6 and beside <= 4 + math.min(part.AssemblyLinearVelocity.Magnitude, 60) * 0.25 and target and kit.Sees(from, target) then
				kit.Fx(w.Id, "Fire", player, { Point = part.Position, Root = part }, player)
				task.delay(math.max(0, along / T.HookSpeed - T.LagCut), yank, who, part)
				return
			end
		end
	elseif fair and payload.Anchor == true then
		local hit = T.Cast(from, point + dir * 2)
		if hit and (hit.Position - point).Magnitude <= 3 and T.IsAnchor(hit.Instance) then
			local ban = moveBan(who) or placeBan(player, point)
			kit.Fx(w.Id, "Fire", player, { Point = point, Stay = ban == nil }, player)
			if ban then
				stop(player, ban)
				return
			end
			local hook: Hook = { Point = point, Roped = true, Ok = if placeBan(player, who.Root.Position) then nil else who.Root.Position, Until = os.clock() + T.SwingSeconds + 1 }
			hooks[player] = hook
			task.spawn(watch, who, hook)
			return
		end
	end
	if payload.Anchor == true then
		stop(player, FAR)
	elseif model == nil then -- a refused hit is no miss: their client knows only the short cooldown then
		kit.ClearCooldown(player, "hook")
		kit.Cooldown(player, "hook", T.MissCooldown)
	end
	kit.Fx(w.Id, "Fire", player, { Point = head.Position + dir * math.min(reach, w.Range) }, player)
end

function SelfieHook.OnAction(who: any, action: string, payload: any)
	local hook = hooks[who.Player]
	if action == "Fire" then
		if type(payload) == "table" then
			fire(who, payload)
		end
	elseif action == "Release" and hook then
		letGo(who.Player, hook)
	elseif action == "Land" and hook then
		finish(who.Player)
	end
end

function SelfieHook.OnLeave(player: Player)
	finish(player)
end

return SelfieHook
