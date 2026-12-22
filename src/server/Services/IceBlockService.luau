-- IceBlockService: the Frost Peaks mini-game. Ice blocks with a crate frozen inside stand on the island,
-- players smash them with any weapon and the one who took the most ice gets the crate.
-- Numbers and crates: Config.IceBlocks. Hits come from CombatService.WeaponFired (already validated there).
-- API: GetBlocks() -> { { Id, CrateId, Position, Health, MaxHealth } }, ForceSpawn(near?) -> number (dev console)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local CrateModels = require(ReplicatedStorage.Shared.CrateModels)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local IceBlockService = {}

local S = Config.IceBlocks
local ICE = Color3.fromRGB(165, 225, 255)
local ICE_DEEP = Color3.fromRGB(105, 185, 240)
local SNOW = Color3.fromRGB(245, 250, 255)
local BLUE = Color3.fromRGB(120, 215, 255)
local GREEN = Color3.fromRGB(90, 230, 110)
local EDGE = 28 -- studs kept free along the island edge
local GROUND = { Top = true, FrozenLake = true } -- the only surfaces a block may stand on (MapService part names)
local GROUND_STEP = 0.7 -- the lake lies this much above the snow at most
local CRATE_GAP = 16 -- to the normal crate spawn points
local BLOCK_GAP = 45 -- between two blocks
local PLAYER_GAP = 12
local SPOT_TRIES = 40
local NEAR_MIN, NEAR_MAX = 28, 80 -- ForceSpawn: how far from the player the giant may land
local MELEE_SLACK = 1.5
local PROJECTILE_SPEED = { Explosive = 70, Rocket = 130, Homing = 55 } -- same as in CombatService

type Block = {
	Kind: any,
	CrateId: string,
	Position: Vector3, -- on the ground
	Yaw: number,
	Health: number,
	Stage: number, -- 0..2, how cracked it looks
	Damage: { [Player]: number },
	LastHit: number,
	Model: Model,
	Body: BasePart,
	Bar: Frame,
	Dust: ParticleEmitter,
}
type Slot = { Kind: any, Block: Block?, NextAt: number }

local slots: { Slot } = {}
local folder: Folder
local hinted: { [Player]: boolean } = {}
local rng = Random.new()

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local function call(svcName: string, fnName: string, ...: any): any
	local svc = Registry[svcName]
	local fn = svc and svc[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, res = pcall(fn, svc, ...)
	if not ok then
		warn(("[IceBlockService] %s.%s: %s"):format(svcName, fnName, tostring(res)))
		return nil
	end
	return res
end

local function notify(player: Player, text: string, color: Color3?)
	Remotes.Event("Notify"):FireClient(player, text, color or BLUE, 4)
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function flatDist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function crateName(id: string): string
	return Config.Crates[id].Name
end

local function pickCrate(kind: any): string
	local ids, total = {}, 0
	for id, weight in kind.Crates do
		table.insert(ids, id)
		total += weight
	end
	table.sort(ids)
	local x = rng:NextNumber(0, total)
	for _, id in ids do
		x -= kind.Crates[id]
		if x <= 0 then
			return id
		end
	end
	return ids[#ids]
end

-- rays go through players, cars, crates and weapon effects
local function rayParams(withBlocks: boolean): RaycastParams
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, name in { "Vehicles", "MapCrates", "CombatFX", if withBlocks then "" else "IceBlocks" } do
		local inst = workspace:FindFirstChild(name)
		if inst then
			table.insert(ignore, inst)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return params
end

----------------------------------------------------------------------
-- Finding a free place
----------------------------------------------------------------------
-- flat snow or lake under the whole block, nothing standing on it or hanging above it
local function groundFor(at: Vector3, radius: number, params: RaycastParams): Vector3?
	local function down(x: number, z: number): Vector3?
		local hit = workspace:Raycast(Vector3.new(x, at.Y + 60, z), Vector3.new(0, -70, 0), params)
		return if hit and GROUND[hit.Instance.Name] then hit.Position else nil
	end
	local centre = down(at.X, at.Z)
	if not centre then
		return nil
	end
	for _, r in { radius * 0.6, radius + 3 } do
		for i = 1, 8 do
			local a = i * math.pi / 4
			local p = down(at.X + math.cos(a) * r, at.Z + math.sin(a) * r)
			if not p or math.abs(p.Y - centre.Y) > GROUND_STEP then
				return nil
			end
		end
	end
	return centre
end

local function isClear(at: Vector3, radius: number, crates: { Vector3 }): boolean
	for _, p in crates do
		if flatDist(p, at) < radius + CRATE_GAP then
			return false
		end
	end
	for _, slot in slots do
		if slot.Block and flatDist(slot.Block.Position, at) < BLOCK_GAP then
			return false
		end
	end
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and flatDist(root.Position, at) < radius + PLAYER_GAP then
			return false
		end
	end
	return true
end

local function findSpot(radius: number, near: Vector3?): Vector3?
	local zone
	for _, z in call("MapService", "GetZones") or {} do
		if z.Id == S.ZoneId then
			zone = z
		end
	end
	if not zone then
		return nil
	end
	local crates: { Vector3 } = call("MapService", "GetCrateSpawnPoints") or {}
	for _, m in call("CrateService", "GetActiveCrates") or {} do
		table.insert(crates, m:GetPivot().Position)
	end
	local params = rayParams(false)
	for _ = 1, SPOT_TRIES do
		local at = zone.Center + Vector3.new(
			rng:NextNumber(EDGE - zone.HalfX, zone.HalfX - EDGE),
			0,
			rng:NextNumber(EDGE - zone.HalfZ, zone.HalfZ - EDGE)
		)
		if near then
			local a, dist = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(NEAR_MIN, NEAR_MAX)
			at = Vector3.new(
				math.clamp(near.X + math.cos(a) * dist, zone.Center.X + EDGE - zone.HalfX, zone.Center.X + zone.HalfX - EDGE),
				zone.Center.Y,
				math.clamp(near.Z + math.sin(a) * dist, zone.Center.Z + EDGE - zone.HalfZ, zone.Center.Z + zone.HalfZ - EDGE)
			)
		end
		if isClear(at, radius, crates) then
			local ground = groundFor(at, radius, params)
			if ground then
				return ground
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Model
----------------------------------------------------------------------
local function icePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = solid
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- a jagged line running down one side of the ice; hidden until its stage
local function crack(parent: Instance, base: CFrame, face: number, stage: number, halfWidth: number, height: number)
	local side = base * CFrame.Angles(0, face * math.pi / 2, 0) * CFrame.new(0, 0, -halfWidth - 0.05)
	local dir = if (face + stage) % 2 == 0 then 1 else -1
	local x = dir * halfWidth * (if stage == 1 then 0.45 else -0.3)
	local y = height * (if stage == 1 then 0.92 else 0.7)
	for i = 1, 3 do
		local nx = x + dir * halfWidth * (if i % 2 == 1 then -0.45 else 0.3)
		local ny = y - height * 0.2
		local a, b = Vector3.new(x, y, 0), Vector3.new(nx, ny, 0)
		local len = (b - a).Magnitude
		local line = side * CFrame.new((a + b) / 2) * CFrame.Angles(0, 0, math.atan2(b.Y - a.Y, b.X - a.X))
		icePart(parent, "Crack" .. stage, Vector3.new(len + 0.2, 0.3, 0.15), line, SNOW, Enum.Material.Neon, 1, false)
		x, y = nx, ny
	end
end

local function buildLabel(body: BasePart, kind: any, crateId: string, color: Color3): Frame
	local bb = Instance.new("BillboardGui")
	bb.Name = "IceLabel"
	bb.Size = UDim2.fromOffset(210, 62)
	bb.StudsOffsetWorldSpace = Vector3.new(0, kind.Height / 2 + 4, 0)
	bb.MaxDistance = 90 + kind.Radius * 14
	bb.LightInfluence = 0
	bb.Parent = body
	local function label(text: string, y: number, h: number, textColor: Color3)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0, y)
		l.Size = UDim2.fromScale(1, h)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = textColor
		l.Parent = bb
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromRGB(15, 25, 45)
		stroke.Parent = l
	end
	label(crateName(crateId), 0, 0.42, color)
	label("🧊 SMASH THE " .. string.upper(kind.Name) .. "!", 0.42, 0.3, SNOW)
	local back = Instance.new("Frame")
	back.BackgroundColor3 = Color3.fromRGB(15, 25, 45)
	back.BorderSizePixel = 0
	back.Position = UDim2.fromScale(0.1, 0.78)
	back.Size = UDim2.fromScale(0.8, 0.18)
	back.Parent = bb
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundColor3 = BLUE
	bar.BorderSizePixel = 0
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = back
	return bar
end

local function buildModel(b: Block)
	local kind = b.Kind
	local r, h = kind.Radius, kind.Height
	local base = CFrame.new(b.Position) * CFrame.Angles(0, b.Yaw, 0)
	local color = CrateModels.AccentColor(b.CrateId)
	local m = Instance.new("Model")
	m.Name = "IceBlock_" .. kind.Id

	local wide = r * 1.45
	local body = icePart(m, "Ice", Vector3.new(wide, h, wide), base * CFrame.new(0, h / 2, 0), ICE, Enum.Material.SmoothPlastic, 0.55, true)
	body.Reflectance = 0.08
	m.PrimaryPart = body
	icePart(m, "Ice", Vector3.new(wide * 0.94, h * 0.86, wide * 0.94), base * CFrame.new(0, h * 0.43, 0) * CFrame.Angles(0, math.pi / 4, 0), ICE, Enum.Material.SmoothPlastic, 0.7, true)
	-- snow on top and around the foot
	icePart(m, "SnowCap", Vector3.new(wide * 1.04, h * 0.07, wide * 1.04), base * CFrame.new(0, h, 0) * CFrame.Angles(0, 0.06, 0.03), SNOW, Enum.Material.Snow, 0, true)
	local foot = icePart(m, "SnowFoot", Vector3.new(0.5, r * 2.5, r * 2.5), base * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.pi / 2), SNOW, Enum.Material.Snow, 0, false)
	foot.Shape = Enum.PartType.Cylinder
	-- lumps on the corners; Lump1 breaks off at the first stage, Lump2 at the second
	for i = 1, 6 do
		local s = r * (0.42 + (i % 3) * 0.1)
		local at = base * CFrame.Angles(0, i * math.pi / 3 + 0.4, 0) * CFrame.new(0, if i % 2 == 0 then h * 0.8 else s * 0.4, -r * 0.82)
		icePart(m, "Lump" .. (i % 2 + 1), Vector3.new(s, s * 1.3, s), at * CFrame.Angles(0.35, i, 0.3), if i % 2 == 0 then ICE else ICE_DEEP, Enum.Material.Ice, 0.15, true)
	end
	for face = 0, 3 do
		crack(m, base, face, 1, wide / 2, h)
		crack(m, base, face, 2, wide / 2, h)
	end

	local crate = CrateModels.Build(b.CrateId, r * 0.95)
	crate.Name = "FrozenCrate"
	for _, d in crate:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	crate:PivotTo(base * CFrame.new(0, h * 0.28, 0) * CFrame.Angles(0.16, 0.5, 0.12))
	crate.Parent = m

	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = r * 4
	light.Brightness = 1.5
	light.Shadows = false
	light.Parent = body
	local dust = Instance.new("ParticleEmitter")
	dust.Color = ColorSequence.new(SNOW, ICE)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	dust.Lifetime = NumberRange.new(0.4, 0.9)
	dust.Speed = NumberRange.new(10, 22)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Acceleration = Vector3.new(0, -40, 0)
	dust.Rate = 0
	dust.Parent = body

	b.Bar = buildLabel(body, kind, b.CrateId, color)
	b.Model, b.Body, b.Dust = m, body, dust
	m.Parent = folder
end

-- loose pieces of ice flying away from the block
local function shards(from: Vector3, count: number, size: number)
	for _ = 1, count do
		local dir = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0.3, 1.2), rng:NextNumber(-1, 1))
		local s = size * rng:NextNumber(0.5, 1.1)
		local cf = CFrame.new(from + dir * size) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		local p = icePart(folder, "IceShard", Vector3.new(s, s * 1.4, s * 0.7), cf, ICE, Enum.Material.Ice, 0.2, false)
		p.Anchored = false
		p.AssemblyLinearVelocity = dir * rng:NextNumber(24, 42)
		p.AssemblyAngularVelocity = dir * 14
		TweenService:Create(p, TweenInfo.new(1.4), { Transparency = 1 }):Play()
		Debris:AddItem(p, 1.5)
	end
end

local function showStage(b: Block)
	for _, d in b.Model:GetChildren() do
		for s = 1, b.Stage do
			if d.Name == "Crack" .. s then
				(d :: Part).Transparency = 0
			elseif d.Name == "Lump" .. s then
				local p = d :: Part
				shards(p.Position, 2, p.Size.X * 0.7)
				p:Destroy()
			end
		end
	end
end

----------------------------------------------------------------------
-- Life of a block
----------------------------------------------------------------------
local function spawnBlock(slot: Slot, near: Vector3?): boolean
	local kind = slot.Kind
	local position = (near and findSpot(kind.Radius, near)) or findSpot(kind.Radius)
	if not position then
		return false
	end
	local b = {
		Kind = kind,
		CrateId = pickCrate(kind),
		Position = position,
		Yaw = rng:NextNumber(0, 2 * math.pi),
		Health = kind.Health,
		Stage = 0,
		Damage = {},
		LastHit = 0,
	} :: any
	buildModel(b)
	slot.Block = b
	if kind.Announce then
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("Zone") == S.ZoneId then
				notify(player, ("🧊 A GIANT ice block with a %s inside! Smash it together, most damage takes it!"):format(crateName(b.CrateId)))
			end
		end
	end
	return true
end

local function shatter(slot: Slot, b: Block, lastHitter: Player)
	slot.Block = nil
	slot.NextAt = os.clock() + b.Kind.Respawn

	local winner, best = lastHitter, b.Damage[lastHitter] or 0
	for player, damage in b.Damage do
		if player.Parent == Players and damage > best + 0.01 then
			winner, best = player, damage
		end
	end

	local middle = b.Position + Vector3.new(0, b.Kind.Height / 2, 0)
	b.Model:Destroy()
	shards(middle, math.floor(6 + b.Kind.Radius), b.Kind.Radius * 0.4)
	Sounds.PlayAt("IceShatter", middle)

	local name = crateName(b.CrateId)
	call("CrateService", "SpawnMapCrate", b.CrateId, b.Position, {
		FromSky = false,
		Hint = "🧊 OUT OF THE ICE - LOAD!",
		Owner = winner,
		OwnerSeconds = S.OwnerSeconds,
	})
	for player in b.Damage do
		if player == winner then
			notify(player, ("🧊 You freed the %s! Only you can take it for %d seconds!"):format(name, S.OwnerSeconds), GREEN)
		elseif player.Parent == Players then
			notify(player, ("🧊 %s smashed the most ice and gets the %s first!"):format(winner.DisplayName, name))
		end
	end
end

local function damageBlock(slot: Slot, b: Block, player: Player, power: number)
	if slot.Block ~= b or player.Parent ~= Players then
		return -- a flying projectile was too late
	end
	local dealt = math.min(power, b.Health)
	b.Damage[player] = (b.Damage[player] or 0) + dealt
	b.Health -= dealt
	b.LastHit = os.clock()
	if b.Health < 0.01 then
		shatter(slot, b, player)
		return
	end
	local frac = b.Health / b.Kind.Health
	b.Bar.Size = UDim2.fromScale(frac, 1)
	b.Dust:Emit(14)
	b.Body.Color = SNOW
	TweenService:Create(b.Body, TweenInfo.new(0.25), { Color = ICE }):Play()
	local stage = math.floor((1 - frac) * 3)
	if stage > b.Stage then
		b.Stage = stage
		showStage(b)
		Sounds.PlayAt("IceCrack", b.Body.Position)
	else
		Sounds.PlayAt("IceHit", b.Body.Position)
	end
end

local function refreeze(b: Block)
	b.Health = b.Kind.Health
	b.Stage = 0
	table.clear(b.Damage)
	b.Model:Destroy()
	buildModel(b)
end

----------------------------------------------------------------------
-- Weapons
----------------------------------------------------------------------
local function surfaceDist(b: Block, p: Vector3): number
	local side = math.max(0, flatDist(b.Position, p) - b.Kind.Radius)
	local up = math.max(0, p.Y - b.Position.Y - b.Kind.Height, b.Position.Y - p.Y)
	return math.sqrt(side * side + up * up)
end

local function meleeHits(b: Block, w: any, root: BasePart, look: Vector3): boolean
	local dist = surfaceDist(b, root.Position)
	if w.Radius and dist <= w.Radius then
		return true
	end
	local to = Vector3.new(b.Position.X - root.Position.X, 0, b.Position.Z - root.Position.Z)
	return dist <= w.Range + MELEE_SLACK and (to.Magnitude < 0.5 or to.Unit:Dot(look) > 0.3)
end

local function onWeaponFired(player: Player, w: any, targetPos: Vector3)
	local root = rootOf(player)
	if not root or w.Type == "Trap" then
		return
	end
	local zone = call("MapService", "GetZoneAt", root.Position)
	if not zone or zone.Id ~= S.ZoneId then
		return
	end
	local power = w.Cooldown or 1
	if w.Type == "Melee" then
		local aim = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
		local look = if aim.Magnitude > 0.1 then aim.Unit else root.CFrame.LookVector
		for _, slot in slots do
			local b = slot.Block
			if b and meleeHits(b, w, root, look) then
				damageBlock(slot, b, player, power * S.MeleeMult)
			end
		end
		return
	end

	local head = player.Character and player.Character:FindFirstChild("Head")
	local origin = if head and head:IsA("BasePart") then head.Position else root.Position
	local aim = targetPos - origin
	if aim.Magnitude < 0.1 then
		return
	end
	local speed = PROJECTILE_SPEED[w.Type]
	-- a lobbed bomb lands on the target point, everything else flies to the end of its range
	local reach = if w.Type == "Explosive" then math.min(aim.Magnitude + 1, w.Range) else w.Range
	local hit = workspace:Raycast(origin, aim.Unit * reach, rayParams(true))
	local point = if hit then hit.Position else origin + aim.Unit * reach
	local delay = if speed then (point - origin).Magnitude / speed else w.ChargeTime or 0
	for _, slot in slots do
		local b = slot.Block
		if b and ((hit and hit.Instance:IsDescendantOf(b.Model)) or (speed and surfaceDist(b, point) <= (w.Radius or 0))) then
			if delay > 0 then
				task.delay(delay, damageBlock, slot, b, player, power)
			else
				damageBlock(slot, b, player, power)
			end
		end
	end
end

----------------------------------------------------------------------
-- API + lifecycle
----------------------------------------------------------------------
local function step()
	local now = os.clock()
	for _, slot in slots do
		local b = slot.Block
		if b then
			if b.Health < b.Kind.Health and now - b.LastHit > S.RefreezeAfter then
				refreeze(b)
			end
		elseif now >= slot.NextAt and not spawnBlock(slot) then
			slot.NextAt = now + 5
		end
	end
end
IceBlockService._step = step -- for tests/ice_block_test

function IceBlockService.GetBlocks(...: any): { any }
	local out = {}
	for _, slot in slots do
		local b = slot.Block
		if b then
			table.insert(out, { Id = b.Kind.Id, CrateId = b.CrateId, Position = b.Position, Health = b.Health, MaxHealth = b.Kind.Health })
		end
	end
	return out
end

-- dev console: a full fresh set of blocks right now, the giant one close to `near` if that is on the island.
-- Returns how many blocks stand; the ones without a free place come back on their own.
function IceBlockService.ForceSpawn(a: any, b: any): number
	local near = if a == IceBlockService then b else a
	if not S.Enabled then
		return 0
	end
	if typeof(near) == "Vector3" then
		local zone = call("MapService", "GetZoneAt", near)
		if not zone or zone.Id ~= S.ZoneId then
			near = nil
		end
	else
		near = nil
	end
	for _, slot in slots do
		if slot.Block then
			slot.Block.Model:Destroy()
			slot.Block = nil
		end
		slot.NextAt = 0
	end
	-- biggest first, so the small ones don't take its place
	local count = 0
	for i = #slots, 1, -1 do
		local slot = slots[i]
		if spawnBlock(slot, if slot.Kind.Announce then near else nil) then
			count += 1
		end
	end
	return count
end

function IceBlockService:Init()
	folder = Instance.new("Folder")
	folder.Name = "IceBlocks"
	folder.Parent = workspace
	for _, kind in S.Kinds do
		for _ = 1, kind.Count do
			table.insert(slots, { Kind = kind, Block = nil, NextAt = 0 })
		end
	end
end

function IceBlockService:Start()
	if not S.Enabled then
		return
	end
	Registry.CombatService.WeaponFired:Connect(onWeaponFired)
	local function onPlayer(player: Player)
		player:GetAttributeChangedSignal("Zone"):Connect(function()
			if player:GetAttribute("Zone") == S.ZoneId and not hinted[player] then
				hinted[player] = true
				notify(player, "🧊 Crates are frozen in the ice here! Smash the blocks with any weapon!")
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		hinted[player] = nil
	end)
	while true do
		local ok, err = pcall(step)
		if not ok then
			warn("[IceBlockService] step: " .. tostring(err))
		end
		task.wait(1)
	end
end

return IceBlockService
