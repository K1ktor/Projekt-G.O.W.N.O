-- Piano Delivery (server): Order = something heavy lands on that spot after T.Fall seconds. A roof saves you.
local T = require(game:GetService("ReplicatedStorage").Shared.Weapons.PianoDrop)

local PianoDrop = {}
local kit: any
local UP = Vector3.new(0, 1, 0)

function PianoDrop.Init(k: any)
	kit = k
end

local function solid(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local skip: { Instance } = {}
	for _, p in game:GetService("Players"):GetPlayers() do
		if p.Character then
			table.insert(skip, p.Character)
		end
	end
	for _, name in { "HaterDummies", "CombatFX" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(skip, f)
		end
	end
	params.FilterDescendantsInstances = skip
	return params
end

local function land(player: Player, weapon: any, spot: Vector3)
	if not player.Parent then
		return
	end
	local params = solid()
	local function under(root: BasePart): boolean
		return workspace:Raycast(root.Position, UP * T.Roof, params) ~= nil
	end
	for _, target in kit.Targets(player, spot + UP * 3, T.Gust) do
		local d = target.Root.Position - spot
		local flat = Vector3.new(d.X, 0, d.Z)
		if under(target.Root) then
			continue
		elseif flat.Magnitude <= T.Radius then
			if kit.Tap(target, player, { Weapon = weapon, Damage = if target.Dummy then 10 else weapon.Damage, Power = 1 }) then
				kit.Status.Apply(target, player, "Flat")
			end
		elseif target.State == "player" then
			kit.Push(target.Player, flat.Unit * 30 + UP * 28)
		end
	end
	-- your own delivery doesn't ask who ordered it
	local char, _, root = kit.GetAlive(player)
	if root and (root.Position - spot).Magnitude <= T.Radius and not under(root) then
		kit.Status.Apply({ Player = player, Char = char, Root = root, State = "player" }, player, "Flat")
	end
	kit.HitProps(spot, T.Radius, player, weapon.Damage)
	local map = workspace:FindFirstChild("Map")
	local barrels = map and map:FindFirstChild("Barrels")
	for _, b in if barrels then barrels:GetChildren() else {} do
		if b.Name == "ExplosiveBarrel" and (b:GetPivot().Position - spot).Magnitude <= T.Radius + 2 then
			task.delay(0.2, kit.ExplodeBarrel, b, player)
		end
	end
end

function PianoDrop.OnAction(who: any, action: string, payload: any)
	local player, id = who.Player, who.Weapon.Id
	if action ~= "Order" or not kit.IsVector(payload) or (payload - who.Root.Position).Magnitude < 0.5 then
		return
	end
	local function refuse(text: string)
		kit.Notify(player, text)
		kit.FxTo(player, id, "Refuse", player)
	end
	if kit.InSpecialArea(who.Char) then
		return refuse("No deliveries here!")
	end
	-- the spot you see from your head, then straight down to the ground
	local head = who.Char:FindFirstChild("Head")
	local from: Vector3 = if head then head.Position else who.Root.Position
	local dir = (payload - from).Unit
	local params = solid()
	local seen = workspace:Raycast(from, dir * who.Weapon.Range, params)
	local point = if seen then seen.Position + seen.Normal * 0.6 else from + dir * math.min((payload - from).Magnitude, who.Weapon.Range)
	local floor = workspace:Raycast(point + UP * 0.5, -UP * 40, params)
	if not floor or floor.Normal.Y < 0.6 then
		return refuse("No address found! Aim at the ground.")
	elseif workspace:Raycast(floor.Position + UP, UP * T.Roof, params) then
		return refuse("There is a roof above that spot!")
	elseif not kit.MayEnter(player, floor.Position) then
		return refuse("The courier isn't allowed in there!")
	elseif not kit.Cooldown(player, "order", who.Weapon.Cooldown) then
		return
	end
	local spot = floor.Position
	kit.Fx(id, "Order", player, { Pos = spot, Item = math.random(#T.Items) })
	task.delay(T.Fall, land, player, who.Weapon, spot)
end

return PianoDrop
