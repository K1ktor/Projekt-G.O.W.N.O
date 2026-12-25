-- Guard Goose (server). Release = chase whoever you aim at, Guard = stand here and chase who comes close.
-- A goose is one invisible anchored Part (attributes Owner, Mode); all clients draw the bird on it.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.GuardGoose)

local GuardGoose = {}
local kit: any
local folder: Folder
type Goose = { Owner: Player, Weapon: any, Part: BasePart, Mode: string, Post: Vector3, Until: number, Target: any?, Seen: number, BiteAt: number, Bites: number, Hits: number, HitAt: { [any]: number }, Forget: () -> (), Dead: boolean }
local geese: { [Player]: Goose } = {}
local UP = Vector3.new(0, 1, 0)

function GuardGoose.Init(k: any)
	kit = k
	folder = Instance.new("Folder")
	folder.Name = T.Folder
	folder.Parent = workspace
end

local function ground(from: Vector3, down: number, params: RaycastParams): Vector3?
	local hit = workspace:Raycast(from, -UP * down, params)
	return hit and hit.Normal.Y > 0.5 and hit.Position or nil
end

local function remove(g: Goose, how: string)
	if g.Dead then
		return
	end
	g.Dead = true
	g.Forget()
	if geese[g.Owner] == g then
		geese[g.Owner] = nil
	end
	kit.Fx(g.Weapon.Id, "Gone", nil, { Pos = g.Part.Position, How = how })
	g.Part:Destroy()
end

-- still allowed to bite this one? (own base, crew, knocked, mini-games: kit.Targets knows)
local function refresh(g: Goose, center: Vector3, radius: number, key: any?): any?
	for _, t in kit.Targets(g.Owner, center, radius) do
		if (key == nil or key == (t.Player or t.Dummy)) and not (t.Player and kit.InSpecialArea(t.Char)) then
			return t
		end
	end
	return nil
end

local function setMode(g: Goose, mode: string)
	if g.Mode ~= mode then
		g.Mode = mode
		g.Part:SetAttribute("Mode", mode)
	end
end

-- one step towards a spot: over small walls, never into the void, a foreign base or a locked island
local function walk(g: Goose, to: Vector3, dt: number, params: RaycastParams)
	local pos = g.Part.Position
	local d = Vector3.new(to.X - pos.X, 0, to.Z - pos.Z)
	local still = d.Magnitude < 1.5
	local dir = if still then g.Part.CFrame.LookVector else d.Unit
	local nextPos = if still then pos else pos + dir * math.min(T.Speed * dt, d.Magnitude)
	local wall = not still and workspace:Raycast(pos + UP * 1.2, dir * 2.5, params) ~= nil
	if wall and workspace:Raycast(pos + UP * 8, dir * 3, params) then
		return -- too high even for a goose
	end
	-- looked for from low down unless it hops a wall, or a ceiling would count as the floor
	local floor = ground(nextPos + UP * (if wall then 8 else 3), 30, params)
	if floor and kit.MayEnter(g.Owner, floor) then
		local at = Vector3.new(nextPos.X, math.max(floor.Y, if wall then pos.Y + 34 * dt else pos.Y - 30 * dt), nextPos.Z)
		g.Part.CFrame = CFrame.lookAt(at, at + dir)
	end
end

local function bite(g: Goose, target: any)
	local now = os.clock()
	if now < g.BiteAt then
		return
	end
	g.BiteAt = now + T.BiteEvery
	local d = target.Root.Position - g.Part.Position
	local flat = Vector3.new(d.X, 0, d.Z)
	local dir = if flat.Magnitude > 0.1 then flat.Unit else g.Part.CFrame.LookVector
	if kit.Tap(target, g.Owner, { Weapon = g.Weapon, Damage = g.Weapon.Damage, Power = 0.25, Velocity = dir * T.Shove + UP * T.Hop }) then
		g.Bites += 1
		kit.Fx(g.Weapon.Id, "Bite", g.Owner, { Char = target.Char, Pos = target.Root.Position, Goose = g.Part })
	end
end

local function spawnGoose(who: any, at: Vector3, mode: string): Goose
	local part = Instance.new("Part")
	part.Name = "Goose"
	part.Size = Vector3.new(2, 3, 3)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CFrame = CFrame.new(at) * who.Root.CFrame.Rotation
	part:SetAttribute("Owner", who.Player.UserId)
	part:SetAttribute("Mode", mode)
	part.Parent = folder
	local g: Goose = { Owner = who.Player, Weapon = who.Weapon, Part = part, Mode = mode, Post = at, Until = 0, Target = nil, Seen = 0, BiteAt = 0, Bites = 0, Hits = 0, HitAt = {}, Forget = function() end, Dead = false }
	g.Forget = kit.AddProp({
		Root = part,
		Owner = who.Player,
		OnHit = function(attacker: Player?, _damage: number)
			local now = os.clock()
			local key = attacker or "world"
			if g.Dead or attacker == g.Owner or now - (g.HitAt[key] or 0) < 0.25 then -- one shotgun blast = one hit
				return
			end
			g.HitAt[key] = now
			g.Hits += 1
			if g.Hits >= T.Hits then
				remove(g, "Kicked")
			else
				kit.Fx(g.Weapon.Id, "Ouch", nil, { Goose = part })
			end
		end,
	})
	geese[who.Player] = g
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local wait = 0
	kit.Stepper(function(dt: number): boolean
		if g.Dead then
			return false
		end
		wait += dt
		if wait < T.Tick then
			return true
		end
		dt, wait = math.min(wait, 0.2), 0
		local now = os.clock()
		local chasing = g.Mode == "Chase"
		if not g.Owner.Parent or now > g.Until or g.Bites >= T.Bites then
			remove(g, if g.Bites > 0 then "Proud" else "Bored")
			return false
		end
		local pos = part.Position
		if now > g.Seen then
			g.Seen = now + 0.2
			local characters: { Instance } = { folder }
			for _, p in game:GetService("Players"):GetPlayers() do
				if p.Character then
					table.insert(characters, p.Character)
				end
			end
			for _, name in { "HaterDummies", "CombatFX" } do
				local f = workspace:FindFirstChild(name)
				if f then
					table.insert(characters, f)
				end
			end
			params.FilterDescendantsInstances = characters
			local key = g.Target and (g.Target.Player or g.Target.Dummy)
			if chasing then
				g.Target = refresh(g, pos, T.Look, key)
			else
				local t = if key then refresh(g, g.Post, T.Leash, key) else refresh(g, g.Post, T.GuardRadius)
				if t and not g.Target then
					kit.Fx(g.Weapon.Id, "Alarm", nil, { Goose = part })
				end
				g.Target = t
			end
		end
		local target = g.Target
		if target and target.Root.Parent then
			walk(g, target.Root.Position, dt, params)
			local d = target.Root.Position - (part.Position + UP * 2.5)
			if Vector3.new(d.X, 0, d.Z).Magnitude <= T.BiteReach and math.abs(d.Y) < 6 and kit.Sees(part.Position + UP * 2.5, target) then
				bite(g, target)
			end
		elseif chasing then
			setMode(g, "Guard") -- lost them: guard this spot for the rest of the time
			g.Post = part.Position
		else
			walk(g, g.Post, dt, params)
		end
		return true
	end)
	return g
end

function GuardGoose.OnAction(who: any, action: string, payload: any)
	local player = who.Player
	if (action ~= "Release" and action ~= "Guard") or not kit.IsVector(payload) or kit.InSpecialArea(who.Char) or who.Humanoid.SeatPart then
		return
	end
	local params = kit.RayParams(who.Char)
	params.RespectCanCollide = true
	local at = ground(who.Root.Position + who.Root.CFrame.LookVector * 3 + UP * 2, 10, params) or ground(who.Root.Position, 10, params)
	if not at or not kit.MayEnter(player, at) then
		kit.Notify(player, "The goose refuses to stand here.")
		kit.FxTo(player, who.Weapon.Id, "Refuse", player)
		return
	end
	if not kit.Cooldown(player, "goose", who.Weapon.Cooldown) then
		return
	end
	if geese[player] then
		remove(geese[player], "Bored")
	end
	local chase = action == "Release"
	local g = spawnGoose(who, at, if chase then "Chase" else "Guard")
	g.Until = os.clock() + (if chase then T.ChaseSeconds else T.GuardSeconds)
	if chase then
		-- whoever is closest to the aim point, else closest to you
		local reach = who.Weapon.Range
		local d = payload - who.Root.Position
		local aim = if d.Magnitude > reach then who.Root.Position + d.Unit * reach else payload
		g.Target = refresh(g, aim, 12) or refresh(g, who.Root.Position, reach)
	end
end

function GuardGoose.OnLeave(player: Player)
	if geese[player] then
		remove(geese[player], "Bored")
	end
end

return GuardGoose
