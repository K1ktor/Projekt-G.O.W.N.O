-- Dance Challenge (server): Throw = the ball's flight, fuse and pop; then the dances, which only the server starts and ends.
-- A dancer's root is anchored as soon as it stands on the ground and the tools stay in the backpack.
-- Not kit.Pin: a pin can't end early (rhythm escape) and would hang jumping players in the air.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local T = require(ReplicatedStorage.Shared.Weapons.DanceChallenge)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local ID = "dance_challenge"

type Dance = { Char: Model, Humanoid: Humanoid, Root: BasePart, Tool: Tool?, At: number, EndAt: number, LastBeat: number, Anchored: boolean }

local DanceChallenge = {}
local kit: any
local dances: { [Player]: Dance } = {}
local immuneUntil: { [Player]: number } = {}
local dancingDummies: { [Model]: boolean } = {}
local balls = 0
local stepping = false

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

----------------------------------------------------------------------
-- dancing
----------------------------------------------------------------------
local function stop(player: Player)
	local d = dances[player]
	if not d then
		return
	end
	dances[player] = nil
	immuneUntil[player] = serverNow() + T.Immunity
	-- a Domain Clash or a rebirth that started meanwhile owns the anchor and frees it itself
	if d.Anchored and d.Root.Parent and not d.Char:GetAttribute("InDomainClash") then
		d.Root.Anchored = false
		d.Root.AssemblyLinearVelocity = Vector3.zero
		pcall(function()
			if player.Parent == Players and not d.Humanoid.SeatPart then -- in a seat this would take the whole car
				d.Root:SetNetworkOwner(player)
			end
		end)
	end
	local tool = d.Tool
	if tool and tool.Parent == player:FindFirstChildOfClass("Backpack") and d.Humanoid.Health > 0 and not d.Char:FindFirstChildOfClass("Tool") then
		d.Humanoid:EquipTool(tool)
	end
end

local function onGround(d: Dance): boolean
	local params = kit.RayParams(d.Char)
	params.RespectCanCollide = true
	local reach = d.Root.Size.Y / 2 + math.max(d.Humanoid.HipHeight, 2) + 0.6
	return workspace:Raycast(d.Root.Position, Vector3.new(0, -reach, 0), params) ~= nil
end

local function danceStep(): boolean
	local now = serverNow()
	local done, broken = {}, {}
	for player, d in dances do
		if kit.GetAlive(player) ~= d.Char or kit.IsKnocked(player) or kit.IsPinned(player) or kit.InSpecialArea(d.Char) or d.Humanoid.SeatPart then
			table.insert(broken, d.Char)
			stop(player)
		elseif now >= d.EndAt then
			table.insert(done, d.Char)
			stop(player)
		else
			if d.Char:FindFirstChildOfClass("Tool") then
				d.Humanoid:UnequipTools()
			end
			if not d.Anchored and not d.Root.Anchored and onGround(d) then
				d.Anchored = true
				d.Root.AssemblyLinearVelocity = Vector3.zero
				d.Root.Anchored = true
			end
		end
	end
	if #done > 0 then
		kit.Fx(ID, "Done", nil, done)
	end
	if #broken > 0 then
		kit.Fx(ID, "Broken", nil, broken)
	end
	return next(dances) ~= nil
end

local function mayDance(player: Player, char: Model, hum: Humanoid, root: BasePart): boolean
	return not dances[player]
		and serverNow() >= (immuneUntil[player] or 0)
		and not root.Anchored
		and not hum.SeatPart
		and not kit.IsPinned(player)
		and not kit.InSpecialArea(char)
end

-- true when this target joins the dance
local function start(target: any, owner: Player, w: any, at: number): boolean
	local dummy = target.Dummy
	if dummy and dummy.Giant then
		kit.Tap(target, owner, { Weapon = w, Damage = w.Damage, Power = 0.3 })
		return false
	end
	if dummy then
		if dancingDummies[target.Char] then
			return false
		end
		dancingDummies[target.Char] = true
		task.delay(T.Seconds, function()
			dancingDummies[target.Char] = nil
			if dummy.Model == target.Char and not dummy.Down then
				local a = math.random() * math.pi * 2
				kit.Hit(target, if owner.Parent == Players then owner else nil, { Weapon = w, Velocity = Vector3.new(math.cos(a) * 16, 46, math.sin(a) * 16), Power = 0.3 })
			end
		end)
		return true
	end
	local player = target.Player
	if player ~= owner and player:GetAttribute("InBossFight") then
		return false -- no stopping the others while they fight the server boss
	end
	local char, hum, root = kit.GetAlive(player)
	if not char or not mayDance(player, char, hum, root) or not kit.MayEnter(owner, root.Position, true) then
		return false
	end
	if target.State == "thief" then
		kit.DropLoot(player)
		kit.Sfx(root.Position, "LootDrop")
		if player ~= owner then
			kit.Notify(owner, "🪩 " .. player.DisplayName .. " dropped the loot to dance!", T.Color)
		end
	end
	local tool = char:FindFirstChildOfClass("Tool")
	hum:UnequipTools()
	local d: Dance = { Char = char, Humanoid = hum, Root = root, Tool = tool, At = at, EndAt = at + T.Seconds, LastBeat = 0, Anchored = false }
	dances[player] = d
	task.delay(T.Seconds + 0.5, function() -- whatever happens to the stepper, nobody stays anchored
		if dances[player] == d then
			stop(player)
		end
	end)
	if not stepping then
		stepping = true
		kit.Stepper(danceStep, function()
			stepping = false
		end)
	end
	return true
end

-- Its own listener, because CombatService drops WeaponAction from players who don't hold this weapon. t = when they tapped.
local function onBeat(player: Player, weaponId: any, action: any, t: any)
	local d = dances[player]
	if not d or weaponId ~= ID or action ~= "Beat" or type(t) ~= "number" then
		return
	end
	local now = serverNow()
	if not (t <= now + 0.1 and t >= now - T.Latency) then -- also refuses NaN
		return
	end
	local beat, grade = T.Judge(d.At, d.LastBeat, t)
	if beat then
		d.LastBeat = beat
		if grade then
			d.EndAt = T.Shorten(d.At, d.EndAt, grade.Cut)
		end
	end
end

----------------------------------------------------------------------
-- the ball
----------------------------------------------------------------------
local function rayParams(char: Model): RaycastParams
	local params = kit.RayParams(char)
	local exclude = params.FilterDescendantsInstances
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	table.insert(exclude, workspace:FindFirstChild("HaterDummies"))
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	return params
end

local function pop(id: number, owner: Player, w: any, land: Vector3, params: RaycastParams)
	local up = workspace:Raycast(land + Vector3.new(0, 0.5, 0), Vector3.new(0, T.Hover + 1, 0), params)
	local hover = if up then math.max(1, up.Position.Y - land.Y - 1.2) else T.Hover
	local eye = land + Vector3.new(0, hover, 0)
	local at = serverNow()
	local dancers = {}
	-- no attacker: the thrower counts like everybody else, also in their own base
	for _, target in kit.Targets(nil, land + Vector3.new(0, 3, 0), T.Radius) do
		if kit.Sees(eye, target) and start(target, owner, w, at) then
			table.insert(dancers, target.Char)
		end
	end
	kit.Fx(ID, "Pop", owner, { Id = id, Land = land, Hover = hover, At = at, Dancers = dancers })
end

local function throw(who: any, target: Vector3)
	local owner, w = who.Player, who.Weapon
	balls += 1
	local id = balls
	local params = rayParams(who.Char)
	local from = who.Root.Position + T.Hand
	local points, land = T.Path(from, target, w.Range, function(a, b)
		return workspace:Raycast(a, b, params)
	end)
	local flight = (#points - 1) * T.Dt
	local t, caught, landed = 0, false, false
	local forget = kit.AddProjectile({
		Kind = "disco",
		Owner = owner,
		Position = function()
			return T.Along(points, t)
		end,
		Remove = function()
			caught = true
		end,
	})
	kit.Fx(ID, "Throw", owner, { Id = id, From = from, To = target, Land = land })
	kit.Stepper(function(dt: number): boolean
		t += dt
		if caught or owner.Parent ~= Players then
			kit.Fx(ID, "Gone", owner, id)
			return false
		end
		if t < flight then
			return true
		end
		if not landed then
			landed = true
			forget()
			if not land or not kit.MayEnter(owner, land, true) then
				kit.Fx(ID, "Gone", owner, id)
				return false
			end
		end
		if t < flight + T.Fuse then
			return true
		end
		pop(id, owner, w, land :: Vector3, params)
		return false
	end, forget)
end

function DanceChallenge.Init(k: any)
	kit = k
	Remotes.Event("WeaponAction").OnServerEvent:Connect(onBeat)
	kit.OnBusy(function(player: Player)
		return dances[player] ~= nil
	end)
	-- a real hit ends the dance; the root must be free before the victim's client gets the launch
	kit.OnHitFilter(function(target: Player)
		local d = dances[target]
		if d then
			stop(target)
			kit.Fx(ID, "Broken", nil, { d.Char })
		end
		return nil
	end)
end

function DanceChallenge.OnAction(who: any, action: string, payload: any)
	if action ~= "Throw" or not kit.IsVector(payload) or dances[who.Player] then
		return
	end
	if who.Humanoid.SeatPart or kit.InSpecialArea(who.Char) or not kit.Cooldown(who.Player, "disco", who.Weapon.Cooldown) then
		return
	end
	throw(who, payload)
end

function DanceChallenge.OnLeave(player: Player)
	stop(player)
	immuneUntil[player] = nil
end

return DanceChallenge
