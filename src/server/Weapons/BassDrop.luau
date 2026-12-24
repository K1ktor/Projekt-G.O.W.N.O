-- Bass Drop (server). Throw = put a speaker on the ground, Drop = shockwave from all your speakers.
-- A speaker is one invisible Part with attributes Owner, State ("Idle" | "Warn" | "Tired"), Hurt and Low; the clients
-- (all of them, also without the weapon) build the model, animate it and bounce their own character on it.
local Players = game:GetService("Players")
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.BassDrop)

local Registry = require(script.Parent.Parent.Registry)

local BassDrop = {}
local kit: any
local folder: Folder
type Speaker = { Owner: Player, Part: BasePart, Hits: number, HitAt: { [any]: number }, Forget: () -> () }
local speakers: { [Player]: { Speaker } } = {} -- oldest first
local tiredUntil: { [Player]: number } = {}
local launchedAt: { [Player]: number } = {}

function BassDrop.Init(k: any)
	kit = k
	folder = Instance.new("Folder")
	folder.Name = T.Folder
	folder.Parent = workspace
end

local function remove(s: Speaker, how: string?)
	local mine = speakers[s.Owner]
	local i = mine and table.find(mine, s)
	if not i then
		return
	end
	table.remove(mine, i)
	s.Forget()
	if how then
		kit.Fx("bass_drop", how, s.Owner, s.Part.Position)
	end
	s.Part:Destroy()
end

local function refresh(s: Speaker)
	if s.Part.Parent and os.clock() >= (tiredUntil[s.Owner] or 0) - 0.05 then
		s.Part:SetAttribute("State", "Idle")
	end
end

local function hurt(s: Speaker, attacker: Player?)
	if attacker == s.Owner or not s.Part.Parent then
		return
	end
	local key: any = attacker or "world"
	local now = os.clock()
	if now - (s.HitAt[key] or -1) < T.HitDedupe then
		return
	end
	s.HitAt[key] = now
	s.Hits += 1
	if s.Hits >= T.Health then
		remove(s, "Break")
		if attacker then
			kit.Notify(attacker, "🔇 You broke " .. s.Owner.DisplayName .. "'s speaker!", Color3.fromRGB(255, 230, 60))
		end
	else
		s.Part:SetAttribute("Hurt", s.Hits)
	end
end

-- near a base or island this player may not enter? Then no high jumps, they would clear its wall.
local function nearForbidden(player: Player, pos: Vector3): boolean
	for i = 0, 7 do
		local a = i * math.pi / 4
		for _, r in { T.LowRange / 2, T.LowRange } do
			if not kit.MayEnter(player, pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)) then
				return true
			end
		end
	end
	return false
end

-- on top of another speaker? The own one that makes room does not count.
local function taken(player: Player, pos: Vector3): boolean
	for owner, list in speakers do
		for i, s in list do
			local d = s.Part.Position - pos
			if Vector3.new(d.X, 0, d.Z).Magnitude < T.Size.X and math.abs(d.Y) < 5 and not (owner == player and i == 1 and #list >= T.Max) then
				return true
			end
		end
	end
	return false
end

local function land(player: Player, at: CFrame)
	if not player.Parent then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Speaker"
	part.Size = T.Size
	part.CFrame = at * CFrame.new(0, T.Size.Y / 2, 0)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false -- never blocks people, cars or doors; shots do stop on it (CanQuery)
	part.CanTouch = false
	part:SetAttribute("Owner", player.UserId)
	local tired = (tiredUntil[player] or 0) - os.clock()
	part:SetAttribute("State", if tired > 0 then "Tired" else "Idle")
	part:SetAttribute("Low", nearForbidden(player, at.Position))
	part.Parent = folder

	local s: Speaker = { Owner = player, Part = part, Hits = 0, HitAt = {}, Forget = nil :: any }
	s.Forget = kit.AddProp({ Root = part, Owner = player, OnHit = function(attacker: Player?)
		hurt(s, attacker)
	end })
	local mine = speakers[player] or {}
	speakers[player] = mine
	table.insert(mine, s)
	while #mine > T.Max do
		remove(mine[1], "Poof")
	end
	if tired > 0 then
		task.delay(tired, refresh, s)
	end
	task.delay(T.Lifetime, remove, s, "Poof")
end

local function onVehicle(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:GetAttribute("VehicleId") ~= nil then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function throw(who: any, target: Vector3)
	local player = who.Player
	local head = who.Char:FindFirstChild("Head")
	if not head then
		return
	end
	local function refuse(text: string)
		kit.FxTo(player, who.Weapon.Id, "Refused", player)
		if kit.Cooldown(player, "refused", 1) then
			kit.Notify(player, text, Color3.fromRGB(255, 90, 90))
		end
	end
	if kit.VehicleOf(who.Humanoid) or kit.InSpecialArea(who.Char) then
		return refuse("No speakers here!")
	end
	local exclude: { Instance } = { folder }
	local effects = workspace:FindFirstChild("CombatFX")
	if effects then
		table.insert(exclude, effects)
	end
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	local ground = T.FindSpot(who.Root.Position, head.Position, target, who.Weapon.Range, function(from, delta)
		return workspace:Raycast(from, delta, params)
	end)
	if not ground or kit.GetBarrel(ground.Instance) or onVehicle(ground.Instance) then
		return refuse("Throw the speaker on flat ground!")
	end
	if not kit.MayEnter(player, ground.Position) then
		return refuse("You can't put speakers there!")
	end
	if taken(player, ground.Position) then
		return refuse("There is already a speaker!")
	end
	if not kit.Cooldown(player, "throw", who.Weapon.Cooldown) then
		kit.FxTo(player, who.Weapon.Id, "Refused", player)
		return
	end
	local at = T.Origin(who.Root.CFrame, ground.Position)
	kit.Fx(who.Weapon.Id, "Throw", player, at, player)
	task.delay(T.FlightTime((ground.Position - who.Root.Position).Magnitude), land, player, at)
end

local function boom(who: any, dropped: { Speaker })
	local player = who.Player
	local victims: { [Instance]: { Target: any, Center: Vector3, Distance: number, Count: number } } = {}
	local _, hum, root = kit.GetAlive(player)
	local ride: Vector3?, rideUp = nil, T.RocketUp
	for _, s in dropped do
		if not s.Part.Parent then
			continue -- broken during the warning
		end
		s.Part:SetAttribute("State", "Tired")
		local center = s.Part.Position + Vector3.new(0, T.Size.Y / 2, 0)
		for _, target in kit.Targets(player, center, T.DropRadius) do
			if kit.Sees(center, target) then
				local distance = (target.Root.Position - center).Magnitude
				local v = victims[target.Char]
				if not v then
					victims[target.Char] = { Target = target, Center = center, Distance = distance, Count = 1 }
				else
					v.Count += 1
					if distance < v.Distance then
						v.Center, v.Distance = center, distance
					end
				end
			end
		end
		if root and (root.Position - center).Magnitude <= T.DropRadius and (not ride or (root.Position - center).Magnitude < (root.Position - ride).Magnitude) and not kit.WallBetween(center, player) then
			ride = center
			rideUp = if s.Part:GetAttribute("Low") then T.LowBounce else T.RocketUp
		end
		kit.HitProps(center, T.DropRadius, player, who.Weapon.Damage)
		local map = workspace:FindFirstChild("Map")
		local barrels = map and map:FindFirstChild("Barrels")
		for _, b in if barrels then barrels:GetChildren() else {} do
			if b.Name == "ExplosiveBarrel" and (b:GetPivot().Position - center).Magnitude <= T.DropRadius then
				task.delay(0.25, kit.ExplodeBarrel, b, player) -- after the launch, so it catches who is still there
			end
		end
	end
	local now = os.clock()
	local count, at = 0, nil
	for _, v in victims do
		local target, p = v.Target, v.Target.Player
		if p and now - (launchedAt[p] or -math.huge) < T.VictimPause then
			continue
		end
		local friends = Registry.MonetizationService
		if p and target.State == "player" and friends and friends.IsFriend(player, p) then
			kit.FxTo(p, who.Weapon.Id, "Ride", player, Vector3.new(0, T.RocketUp, 0)) -- friends ride along, no hit
			continue
		end
		local opts = { Weapon = who.Weapon, Damage = who.Weapon.Damage, Power = 0.8, Velocity = T.LaunchVelocity(v.Center, target.Root.Position, v.Count) }
		local humanoid = p and target.Char:FindFirstChildOfClass("Humanoid")
		local landed
		if not p or kit.IsPinned(p) or (humanoid and humanoid.SeatPart) then
			landed = kit.Hit(target, player, opts) -- a knock: out of the ice / the car seat
		else
			-- only launched, NOT knocked: a knocked player is immune, and the next weapon should hit them in the air
			landed = kit.Tap(target, player, opts)
			if landed and target.State == "player" then
				kit.FxTo(p, who.Weapon.Id, "Tumble", player)
			end
		end
		if landed then
			count += 1
			at = v.Center
			if p then
				launchedAt[p] = now
			end
		end
	end
	if count >= 2 then
		kit.FxTo(player, who.Weapon.Id, "Combo", player, { Count = count, Pos = at })
	end
	if ride and root and hum and not hum.SeatPart and not kit.IsKnocked(player) and not kit.IsPinned(player) and not kit.IsCarrying(player) and player:GetAttribute("CarryingSwellCrate") == nil and not kit.InSpecialArea(player.Character) then
		local d = Vector3.new(root.Position.X - ride.X, 0, root.Position.Z - ride.Z)
		-- their client jumps first (a push alone is eaten by the ground), then takes this velocity
		kit.FxTo(player, who.Weapon.Id, "Ride", player, (if d.Magnitude > 0.5 then d.Unit * T.RocketOut else Vector3.zero) + Vector3.new(0, rideUp, 0))
	end
end

local function drop(who: any)
	local player = who.Player
	local ready = {}
	for _, s in speakers[player] or {} do
		if s.Part:GetAttribute("State") == "Idle" then
			table.insert(ready, s)
		end
	end
	if #ready == 0 or kit.InSpecialArea(who.Char) or not kit.Cooldown(player, "drop", T.DropCooldown) then
		return
	end
	tiredUntil[player] = os.clock() + T.DropCooldown
	for _, s in ready do
		s.Part:SetAttribute("State", "Warn")
		task.delay(T.DropCooldown, refresh, s)
	end
	task.delay(T.DropDelay, boom, who, ready)
end

function BassDrop.OnAction(who: any, action: string, payload: any)
	if action == "Throw" and kit.IsVector(payload) then
		throw(who, payload)
	elseif action == "Drop" then
		drop(who)
	end
end

function BassDrop.OnLeave(player: Player)
	for _, s in table.clone(speakers[player] or {}) do
		remove(s, "Poof")
	end
	speakers[player], tiredUntil[player], launchedAt[player] = nil, nil, nil
end

return BassDrop
