-- CombatService (agent G): weapons as Tools, WeaponFire validation, knockdowns, explosive barrels.
-- Public API (dot-call; colon-call also accepted):
--   CombatService.Knock(player, attacker?, damage?) -> boolean
--       Non-thieves: knocked down (fling, 2.5s). Thieves carrying loot: take `damage` HP
--       (default THIEF_DEFAULT_DAMAGE) and can die. Returns true if the hit landed.
--   CombatService.GetLastAttacker(player) -> Player?   (who hit them in the last KILL_CREDIT_WINDOW s)
--   CombatService.PlayerKilled : Signal(victim, killer?, wasCarrying)  (any character death)
--   CombatService.IsKnocked(player) -> boolean
--   CombatService.IsPinned(player) -> boolean         (frozen by Buffering Ray / held by a Clickbait Trap)
--   CombatService.OwnsWeapon(player, weaponId) -> boolean
--   CombatService.GiveWeapons(player) ; CombatService.GiveWeapon(player, weaponId)
--   CombatService.Explode(position, radius, attacker?)
--   CombatService.PlayerKnocked : Signal(player, attacker?)
-- Weapon types (Config.WeaponList, docs/weapons.md): Melee, Ranged, Shotgun, Freeze, Cone, Explosive, Rocket,
-- Homing, Beam, Trap. Every hit goes through affectState(), the one place with the protection rules.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Registry = require(script.Parent.Parent.Registry)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Signal)

local CombatService = {}
CombatService.PlayerKnocked = Signal.new()
CombatService.PlayerKilled = Signal.new()

local KNOCK_IMMUNITY = 1.5
local MAX_LAUNCH = 260 -- studs/s, cap for any knock velocity
local ACTION_RATE = 20 -- WeaponAction messages per second and player
local GLOBAL_FIRE_INTERVAL = 0.12 -- rate limit across all weapons
local COOLDOWN_TOLERANCE = 0.08 -- latency slack
local BARREL_RADIUS = 16
local BARREL_RESPAWN = 30
local BARREL_VEHICLE_SPEED = 30
local THIEF_DEFAULT_DAMAGE = 40 -- turret zap, vehicle ram, anything that calls Knock without damage
local THIEF_HIT_IFRAMES = 0.2
local KILL_CREDIT_WINDOW = 8
local AUTO_TOLERANCE = 0.13 -- auto weapons: network jitter may bunch shots; fireGate keeps the average rate honest
local AUTO_HIT_IFRAMES = 0.1 -- below GLOBAL_FIRE_INTERVAL, so every accepted auto shot hurts a thief
local MAX_FLING = 2.5
local STAGGER_WINDOW = 3
local PIN_IMMUNITY = 4 -- no new freeze/trap for this long after the last one ended
local THIEF_FREEZE_MULT = 0.6
local ROCKET_SPEED = 130
local TRAP_ARM_SECONDS = 1
local TRAP_CHECK = 0.1
local TRAP_TRIGGER = 0.7 -- fraction of Radius that counts as "stepped on it"

local cooldowns: { [Player]: { [string]: number } } = {}
local lastFire: { [Player]: number } = {}
local knockedUntil: { [Player]: number } = {}
local immuneUntil: { [Player]: number } = {}
local safeNoticeAt: { [Player]: number } = {}
local lastHit: { [Player]: { By: Player, At: number } } = {}
local thiefHitAt: { [Player]: { [number]: number } } = {} -- victim -> attacker UserId (0 = none) -> time
local staggers: { [Player]: { [string]: { number } } } = {} -- victim -> "attackerUserId:weaponId" -> hit times

type Pin = { Char: Model, Root: BasePart, Kind: string, Conns: { RBXScriptConnection }, Visuals: { Instance } }
local pins: { [Player]: Pin } = {}
local pinImmuneUntil: { [Player]: number } = {}
local releasePin: (Player) -> ()

type Trap = { Owner: Player, Weapon: any, Position: Vector3, Origin: CFrame, Model: Instance, ArmedAt: number, ExpiresAt: number }
local traps: { Trap } = {} -- placed and not yet triggered, oldest first

local fxFolder: Folder
local barrelTemplates: { [Instance]: { Template: Instance, CFrame: CFrame, Parent: Instance } } = {}
local barrelConnected: { [Instance]: boolean } = {}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function svc(name: string, fn: string, ...: any): (boolean, any)
	local s = Registry[name]
	if not s or type(s[fn]) ~= "function" then
		return false, nil
	end
	local ok, res = pcall(s[fn], ...)
	if not ok then
		warn("[CombatService] " .. name .. "." .. fn .. " failed: " .. tostring(res))
	end
	return ok, res
end

local function notify(player: Player, text: string, color: Color3?)
	pcall(function()
		Remotes.Event("Notify"):FireClient(player, text, color)
	end)
end

local function stripSelf(a: any, ...: any): ...any
	if a == CombatService then
		return ...
	end
	return a, ...
end

local function getAlive(player: Player): (Model?, Humanoid?, BasePart?)
	local char = player.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 then
		return nil, nil, nil
	end
	return char, hum, root
end

local function isFiniteVector(v: Vector3): boolean
	for _, n in { v.X, v.Y, v.Z } do
		if n ~= n or n == math.huge or n == -math.huge or math.abs(n) > 1e6 then
			return false
		end
	end
	return true
end

local function fx(): Folder
	if not fxFolder or not fxFolder.Parent then
		local f = workspace:FindFirstChild("CombatFX")
		if not f then
			f = Instance.new("Folder")
			f.Name = "CombatFX"
			f.Parent = workspace
		end
		fxFolder = f :: Folder
	end
	return fxFolder
end

local function fxPart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = fx()
	return p
end

-- 3D sound at a world position via the shared sound library (sound choices owned by Sounds.luau).
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local SFX_KEY = { Swing = "Swing", Hit = "Hit", Shot = "Shot", Bonk = "HeavyHit" }
local function sfx(position: Vector3, id: string, _volume: number?, _pitch: number?)
	pcall(Sounds.PlayAt, SFX_KEY[id] or id, position)
end

local function tween(inst: Instance, t: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	tw:Play()
	return tw
end

-- One shared Heartbeat for projectiles, charging beams and traps; connected only while something is active.
-- fn returns true to keep running. cleanup always runs, also after an error.
local steppers: { { Fn: (number) -> boolean, Cleanup: (() -> ())? } } = {}
local stepConn: RBXScriptConnection? = nil
local function addStepper(fn: (number) -> boolean, cleanup: (() -> ())?)
	table.insert(steppers, { Fn = fn, Cleanup = cleanup })
	if stepConn then
		return
	end
	stepConn = RunService.Heartbeat:Connect(function(dt: number)
		for i = #steppers, 1, -1 do
			local s = steppers[i]
			local ok, keep = pcall(s.Fn, dt)
			if not ok then
				warn("[CombatService] stepper failed: " .. tostring(keep))
			end
			if not ok or not keep then
				table.remove(steppers, i)
				if s.Cleanup then
					pcall(s.Cleanup)
				end
			end
		end
		if #steppers == 0 and stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end)
end

--#region pure maths (no instances; unit-testable outside Roblox)

-- Rate limit that allows jitter but not a higher average rate. Returns allowed, new "ready at" time.
local function fireGate(readyAt: number, now: number, cooldown: number, tolerance: number): (boolean, number)
	if now < readyAt - tolerance then
		return false, readyAt
	end
	return true, math.max(readyAt, now) + cooldown
end

-- Adds `hits` at `now`, forgets hits older than `window`, returns how many are left.
local function staggerPush(times: { number }, now: number, hits: number, window: number): number
	for i = #times, 1, -1 do
		if now - times[i] > window then
			table.remove(times, i)
		end
	end
	for _ = 1, hits do
		table.insert(times, now)
	end
	return #times
end

local function anyPerpendicular(dir: Vector3): Vector3
	local up = if math.abs(dir.Y) < 0.95 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
	return dir:Cross(up).Unit
end

-- Random direction inside a cone of `deg` degrees (half angle) around unit vector dir. r1, r2 in 0..1.
local function spreadDir(dir: Vector3, deg: number, r1: number, r2: number): Vector3
	if deg <= 0 then
		return dir
	end
	local theta = math.rad(deg) * math.sqrt(r1)
	local phi = 2 * math.pi * r2
	local a = anyPerpendicular(dir)
	local b = dir:Cross(a)
	return (dir * math.cos(theta) + (a * math.cos(phi) + b * math.sin(phi)) * math.sin(theta)).Unit
end

-- Rotates unit vector dir towards unit vector want by at most maxRad.
local function segmentDistance(point: Vector3, origin: Vector3, dir: Vector3, len: number): (number, Vector3)
	local closest = origin + dir * math.clamp((point - origin):Dot(dir), 0, len)
	return (point - closest).Magnitude, closest
end
--#endregion

----------------------------------------------------------------------
-- ownership
----------------------------------------------------------------------
function CombatService.OwnsWeapon(...: any): boolean
	local player, weaponId = stripSelf(...)
	local w = Config.Weapons[weaponId]
	if not w then
		return false
	end
	if w.GamePass then
		local ok, has = svc("MonetizationService", "HasPass", player, w.GamePass)
		if ok and has then
			return true
		end
	end
	local ok, data = svc("DataService", "Get", player)
	if ok and data and data.Weapons and data.Weapons[weaponId] then
		return true
	end
	-- free weapons without a pass are always owned
	if (w.Price or 0) <= 0 and not w.GamePass then
		return true
	end
	return false
end

----------------------------------------------------------------------
-- tool building
----------------------------------------------------------------------
local function newPart(parent: Instance, handle: BasePart, size: Vector3, color: Color3, offset: CFrame, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = handle.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = p
	w.Parent = p
	p.Parent = parent
	return p
end

local function makeHandle(tool: Tool, size: Vector3, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local h = Instance.new("Part")
	h.Name = "Handle"
	h.Size = size
	h.Color = color
	h.Material = material or Enum.Material.SmoothPlastic
	if shape then
		h.Shape = shape
	end
	h.CanCollide = false
	h.CanQuery = false
	h.CanTouch = false
	h.Massless = true
	h.TopSurface = Enum.SurfaceType.Smooth
	h.BottomSurface = Enum.SurfaceType.Smooth
	h.CFrame = CFrame.new()
	h.Parent = tool
	return h
end

local builders: { [string]: (Tool) -> () } = {}
local damageThief: (Player, Player?, Humanoid, BasePart, number?, number?, number?) -> boolean
local push: (Player, Vector3) -> ()
local sendFx: (string, string, Player?, any?, Player?) -> ()

-- Ban Hammer: long handle + huge red head with BAN label and neon stripe
builders.ban_hammer = function(tool)
	local h = makeHandle(tool, Vector3.new(0.35, 0.35, 4.2), Color3.fromRGB(70, 45, 30), Enum.Material.Wood)
	local headCF = CFrame.new(0, 0, -2.3)
	local head = newPart(tool, h, Vector3.new(1.6, 1.6, 3), Color3.fromRGB(200, 25, 25), headCF * CFrame.Angles(math.rad(90), 0, 0), Enum.Material.Metal)
	head.Name = "Head"
	newPart(tool, h, Vector3.new(1.7, 0.3, 3.05), Color3.fromRGB(255, 230, 60), headCF * CFrame.Angles(math.rad(90), 0, 0), Enum.Material.Neon)
	for _, side in { 1, -1 } do
		newPart(tool, h, Vector3.new(1.8, 1.8, 0.25), Color3.fromRGB(30, 30, 30), headCF * CFrame.new(0, side * 1.5, 0), Enum.Material.Metal)
	end
	for _, face in { Enum.NormalId.Right, Enum.NormalId.Left } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.LightInfluence = 0
		gui.CanvasSize = Vector2.new(200, 200)
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "BAN"
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Parent = gui
		gui.Parent = head
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 60, 60)
	light.Range = 10
	light.Parent = head
	tool.Grip = CFrame.new(0, 0, 1.6) * CFrame.Angles(math.rad(-35), 0, 0)
end

-- 3D model from WeaponModels (docs/weapons.md contract), nil when missing or broken.
local function weaponSpec(modelId: string): any?
	local ok, spec = pcall(function()
		return require(ReplicatedStorage.Shared.Models.ModelLibrary).WeaponSpec(modelId)
	end)
	return if ok and type(spec) == "table" then spec else nil
end

local function buildSpecModel(spec: any, anchored: boolean, origin: CFrame?): Model
	local ModelSpec = require(ReplicatedStorage.Shared.Models.ModelSpec)
	local model = ModelSpec.Build(spec, { anchored = anchored, origin = origin })
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
		end
	end
	return model
end

local function buildFromSpec(tool: Tool, spec: any)
	local model = buildSpecModel(spec, false)
	local handle = model.PrimaryPart :: BasePart
	handle.Name = "Handle"
	local meta = spec.meta or {}
	if meta.muzzle then
		local m = meta.muzzle
		local muzzle = newPart(model, handle, Vector3.new(0.2, 0.2, 0.2), Color3.new(1, 1, 1), CFrame.new(m[1], m[2], m[3]))
		muzzle.Name = "Muzzle"
		muzzle.Transparency = 1
	end
	local grip = CFrame.new()
	if meta.grip then
		local g = meta.grip
		grip = CFrame.new(g[1], g[2], g[3]) * CFrame.Angles(math.rad(g[4] or 0), math.rad(g[5] or 0), math.rad(g[6] or 0))
	end
	-- nothing below can fail, so a broken spec never leaves a half-built tool
	for _, ch in model:GetChildren() do
		ch.Parent = tool
	end
	model:Destroy()
	tool.Grip = grip
end

local function buildTool(weaponId: string): Tool?
	local w = Config.Weapons[weaponId]
	local b = builders[weaponId]
	if not w then
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = w.Name
	tool.ToolTip = w.Name
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool:SetAttribute("WeaponId", weaponId)
	if b then
		b(tool)
	else
		local spec = weaponSpec(weaponId)
		local ok, err = false, "no model"
		if spec then
			ok, err = pcall(buildFromSpec, tool, spec)
		end
		if not ok then
			warn("[CombatService] simple handle for " .. weaponId .. ": " .. tostring(err))
			makeHandle(tool, Vector3.new(0.5, 0.5, 2), w.Color or Color3.fromRGB(200, 200, 200))
		end
	end
	return tool
end

local function hasTool(player: Player, weaponId: string): boolean
	for _, container in { player:FindFirstChild("Backpack"), player.Character } do
		if container then
			for _, t in container:GetChildren() do
				if t:IsA("Tool") and t:GetAttribute("WeaponId") == weaponId then
					return true
				end
			end
		end
	end
	return false
end

function CombatService.GiveWeapon(...: any)
	local player, weaponId = stripSelf(...)
	if not player or not player.Parent or not Config.Weapons[weaponId] then
		return
	end
	if hasTool(player, weaponId) then
		return
	end
	local backpack = player:FindFirstChild("Backpack")
	if not backpack then
		return
	end
	local tool = buildTool(weaponId)
	if tool then
		tool.Parent = backpack
	end
end

function CombatService.GiveWeapons(...: any)
	local player = stripSelf(...)
	for _, w in Config.WeaponList do
		if CombatService.OwnsWeapon(player, w.Id) then
			CombatService.GiveWeapon(player, w.Id)
		end
	end
end

local function onCharacter(player: Player, char: Model)
	task.spawn(function()
		local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
		if not hum then
			return
		end
		hum.Died:Connect(function()
			local killer = CombatService.GetLastAttacker(player)
			local _, carrying = svc("StealService", "IsCarrying", player)
			if killer and killer ~= player then
				notify(killer, "💀 You took out thief " .. player.DisplayName .. "!", Color3.fromRGB(90, 220, 90))
				notify(player, "💀 " .. killer.DisplayName .. " took you out!", Color3.fromRGB(255, 90, 90))
			end
			-- lastHit is only recorded for thief hits, so a killer also means they were carrying
			CombatService.PlayerKilled:Fire(player, if killer ~= player then killer else nil, carrying == true or killer ~= nil)
		end)
	end)
	task.spawn(function()
		-- wait (max 20s) for player data so owned weapons are known
		local deadline = os.clock() + 20
		while os.clock() < deadline and player.Parent do
			local ok, data = svc("DataService", "Get", player)
			if ok and data then
				break
			end
			task.wait(0.5)
		end
		char:WaitForChild("Humanoid", 10)
		player:WaitForChild("Backpack", 10)
		task.wait(0.2)
		if player.Character == char and player.Parent then
			CombatService.GiveWeapons(player)
		end
	end)
end

----------------------------------------------------------------------
-- knockdown
----------------------------------------------------------------------
function CombatService.IsKnocked(...: any): boolean
	local player = stripSelf(...)
	return (knockedUntil[player] or 0) > os.clock()
end

local function knockVisual(root: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "KnockFX"
	bb.Size = UDim2.fromOffset(140, 40)
	bb.StudsOffset = Vector3.new(0, 3.5, 0)
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "KNOCKED!"
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 230, 60)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	bb.Parent = root
	Debris:AddItem(bb, Config.Game.KnockdownSeconds)

	local ring = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 2, 2),
		Color = Color3.fromRGB(255, 230, 60),
		CFrame = CFrame.new(root.Position) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 0.2,
	})
	tween(ring, 0.4, { Size = Vector3.new(0.3, 10, 10), Transparency = 1 })
	Debris:AddItem(ring, 0.5)
end

function CombatService.GetLastAttacker(...: any): Player?
	local player = stripSelf(...)
	local h = lastHit[player]
	if h and os.clock() - h.At <= KILL_CREDIT_WINDOW and h.By.Parent then
		return h.By
	end
	return nil
end

local function damageNumber(root: BasePart, amount: number)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(90, 36)
	bb.StudsOffset = Vector3.new(math.random(-10, 10) / 10, 3, 0)
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "-" .. math.floor(amount + 0.5)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 70, 70)
	t.TextStrokeTransparency = 0
	t.Parent = bb
	bb.Parent = root
	tween(bb, 0.6, { StudsOffset = bb.StudsOffset + Vector3.new(0, 2.5, 0) })
	tween(t, 0.6, { TextTransparency = 1, TextStrokeTransparency = 1 })
	Debris:AddItem(bb, 0.7)
end

local function fireHitConfirm(attacker: Player?, targetPos: Vector3, isKill: boolean, isThief: boolean, damage: number, power: number?, victim: Model?)
	if not attacker or attacker.Parent ~= Players then
		return
	end
	pcall(function()
		Remotes.Event("HitConfirm"):FireClient(attacker, targetPos, isKill, isThief, damage, power or 0.3, victim)
	end)
end

-- iframes: ignore a repeated hit from the same attacker within this many seconds (blast + barrel chain etc.)
damageThief = function(target: Player, attacker: Player?, hum: Humanoid, root: BasePart, damage: number?, iframes: number?, power: number?): boolean
	local now = os.clock()
	local hitBy = thiefHitAt[target]
	if not hitBy then
		hitBy = {}
		thiefHitAt[target] = hitBy
	end
	local source = if attacker then attacker.UserId else 0
	if now - (hitBy[source] or -math.huge) < (iframes or THIEF_HIT_IFRAMES) then
		return false
	end
	hitBy[source] = now
	if attacker then
		lastHit[target] = { By = attacker, At = now }
	end
	local dmg = damage or THIEF_DEFAULT_DAMAGE
	local targetPos = root.Position
	hum:TakeDamage(dmg)
	local isKill = hum.Health <= 0 or hum:GetState() == Enum.HumanoidStateType.Dead
	if attacker and attacker ~= target then
		fireHitConfirm(attacker, targetPos, isKill, true, dmg, power, target.Character)
	end
	damageNumber(root, dmg)
	sendFx("Core", "Impact", attacker, { Char = target.Character, Pos = targetPos, Power = power or 0.3 }, nil)
	sfx(root.Position, "Hit", 1, 1.1)
	-- small stagger (doesn't ragdoll, doesn't eject from seat)
	if not hum.SeatPart and not root.Anchored then
		local dir: Vector3? = nil
		if attacker then
			local _, _, aRoot = getAlive(attacker)
			if aRoot then
				local d = root.Position - aRoot.Position
				d = Vector3.new(d.X, 0, d.Z)
				if d.Magnitude > 0.05 then
					dir = d.Unit
				end
			end
		end
		if dir then
			push(target, dir * 18 + Vector3.new(0, 8, 0))
		end
	end
	if attacker and hum.Health > 0 then
		notify(attacker, ("Hit thief %s! (%d HP left)"):format(target.DisplayName, math.max(0, math.floor(hum.Health))), Color3.fromRGB(255, 230, 60))
	end
	return true
end

-- The one "can this attacker affect this target" check (knock, freeze, trap, drone targeting).
-- nil = protected; "thief" = carries loot, takes damage instead of being knocked; "player" = everyone else.
local function affectState(target: Player, attacker: Player?, silent: boolean?): (string?, Model?, Humanoid?, BasePart?)
	local char, hum, root = getAlive(target)
	if not char or not hum or not root then
		return nil
	end
	-- frozen in a Domain Clash (DomainClashService): untouchable until it ends
	if char:GetAttribute("InDomainClash") then
		return nil
	end
	-- thieves carrying loot don't get knocked: they take damage and can be killed
	if attacker ~= target then
		local _, carrying = svc("StealService", "IsCarrying", target)
		if carrying == true then
			return "thief", char, hum, root
		end
	end
	-- on the Viral Run track only the hater wave can stop you (ViralRunService), on the Cloud Climb and the VIP yacht nobody can
	if char:GetAttribute("InViralRun") or char:GetAttribute("InCloudClimb") or char:GetAttribute("OnFerry") then
		return false
	end
	local now = os.clock()
	if (knockedUntil[target] or 0) > now or (immuneUntil[target] or 0) > now then
		return nil
	end
	-- base safety: inside your own plot you can't be hit by others, unless you're a thief carrying loot
	if attacker ~= target then
		local _, inPlot = svc("PlotService", "IsInPlot", target, root.Position)
		if inPlot == true then
			if attacker and not silent and (safeNoticeAt[attacker] or 0) < now then
				safeNoticeAt[attacker] = now + 2.5
				notify(attacker, "🛡️ " .. target.DisplayName .. " is safe inside their base!", Color3.fromRGB(120, 200, 255))
			end
			return nil
		end
	end
	return "player", char, hum, root
end

-- Fling = multiplier of the default launch | Velocity = exact launch instead | Seconds = time on the floor
-- Power 0..1 = how heavy the hit feels (hit stop, shake) | Weapon = Config entry, for hit filters
type HitOpts = { Fling: number?, Iframes: number?, Velocity: Vector3?, Seconds: number?, Power: number?, Weapon: any?, Unblockable: boolean? }

-- Weapon modules may block a hit (parry). fn(target, attacker, info) -> true = the hit does nothing.
local hitFilters: { (Player, Player?, any) -> boolean? } = {}
local function isBlocked(target: Player, attacker: Player?, info: any?): boolean
	if info and info.Unblockable then
		return false
	end
	for _, fn in hitFilters do
		local ok, res = pcall(fn, target, attacker, info or {})
		if not ok then
			warn("[CombatService] hit filter failed: " .. tostring(res))
		elseif res == true then
			return true
		end
	end
	return false
end

local function powerOf(opts: HitOpts?, damage: number?): number
	return math.clamp((opts and opts.Power) or (damage or 40) / 100, 0.1, 1)
end

local function capped(v: Vector3): Vector3
	if not isFiniteVector(v) then
		return Vector3.zero
	end
	return if v.Magnitude > MAX_LAUNCH then v.Unit * MAX_LAUNCH else v
end

sendFx = function(weaponId: string, kind: string, attacker: Player?, data: any?, except: Player?)
	local ev = Remotes.Event("WeaponFx")
	for _, p in Players:GetPlayers() do
		if p ~= except then
			ev:FireClient(p, weaponId, kind, if attacker then attacker.UserId else 0, data)
		end
	end
end

-- Moves a player who keeps control of their own character (their client applies it, so there is no jerk).
push = function(player: Player, velocity: Vector3)
	Remotes.Event("WeaponFx"):FireClient(player, "Core", "Push", 0, { Velocity = capped(velocity) })
end

local function knockCore(target: Player, attacker: Player?, damage: number?, opts: HitOpts?): boolean
	local state, char, hum, root = affectState(target, attacker)
	if not state or not char or not hum or not root then
		return false
	end
	if isBlocked(target, attacker, opts) then
		return false
	end
	if state == "thief" then
		local hurt = damageThief(target, attacker, hum, root, damage, opts and opts.Iframes, powerOf(opts, damage))
		if hurt and opts and opts.Velocity and not hum.SeatPart and not root.Anchored then
			push(target, opts.Velocity * 0.5) -- carrying loot: shoved, not knocked over
		end
		return hurt
	end
	local now = os.clock()
	local _, carrying = svc("StealService", "IsCarrying", target) -- only true here for a self-knock

	releasePin(target) -- a frozen/trapped player must be unanchored before the fling
	staggers[target] = nil
	local seconds = math.clamp((opts and opts.Seconds) or Config.Game.KnockdownSeconds, 0.3, 3)
	knockedUntil[target] = now + seconds
	immuneUntil[target] = now + seconds + KNOCK_IMMUNITY
	char:SetAttribute("Knocked", true)

	if carrying == true then
		svc("StealService", "Drop", target)
	end

	-- get out of seats
	local seat = hum.SeatPart
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		hum.Sit = false
	end

	-- ragdoll-ish: platform stand + fling. The victim's own client applies the launch (smooth for them, and
	-- Roblox replicates it to the others). The server steps in only when that client did nothing.
	hum.PlatformStand = true
	pcall(function()
		if not root.Anchored then
			root:SetNetworkOwner(target)
		end
	end)
	local dir: Vector3
	local aRoot: BasePart? = nil
	if attacker and attacker ~= target then
		local _, _, r = getAlive(attacker)
		aRoot = r
	end
	if aRoot then
		local d = root.Position - aRoot.Position
		d = Vector3.new(d.X, 0, d.Z)
		dir = if d.Magnitude > 0.05 then d.Unit else root.CFrame.LookVector * -1
	else
		local a = math.random() * math.pi * 2
		dir = Vector3.new(math.cos(a), 0, math.sin(a))
	end
	local fling = math.clamp((opts and opts.Fling) or 1, 0.5, MAX_FLING)
	local launch = capped((opts and opts.Velocity) or dir * 38 * fling + Vector3.new(0, 32 * (1 + (fling - 1) * 0.4), 0))
	local spin = Vector3.new(math.random(-8, 8), math.random(-4, 4), math.random(-8, 8))
	local power = powerOf(opts, damage)

	knockVisual(root)
	sfx(root.Position, "Hit", 1, 0.9)
	sfx(root.Position, "Bonk", 0.7, 0.8)
	pcall(function()
		Remotes.Event("Knocked"):FireClient(target, seconds, launch, spin)
	end)
	if attacker and attacker ~= target then
		notify(target, "You got knocked by " .. attacker.DisplayName .. "!", Color3.fromRGB(255, 90, 90))
		notify(attacker, "You knocked " .. target.DisplayName .. "!", Color3.fromRGB(255, 230, 60))
	end
	CombatService.PlayerKnocked:Fire(target, attacker)
	if attacker and attacker ~= target then
		fireHitConfirm(attacker, root.Position, hum.Health <= 0, false, damage or 0, power, char)
	end
	sendFx("Core", "Impact", attacker, { Char = char, Pos = root.Position, Power = power }, nil)

	local from = root.Position
	local serverOwned = false
	task.delay(math.min(0.6, seconds * 0.6), function()
		if target.Character == char and hum.Health > 0 and root.Parent and not root.Anchored and launch.Magnitude > 20 and (root.Position - from).Magnitude < 1 then
			serverOwned = true
			pcall(function()
				root:SetNetworkOwner(nil)
			end)
			root.AssemblyLinearVelocity = launch
			root.AssemblyAngularVelocity = spin
		end
	end)

	task.delay(seconds, function()
		if target.Character ~= char or hum.Health <= 0 or not root.Parent then
			return
		end
		char:SetAttribute("Knocked", nil)
		hum.PlatformStand = false
		-- the victim's client stands up by itself (UI/WeaponFeel); only a server-owned body needs help here
		if serverOwned and not root.Anchored then
			root.AssemblyAngularVelocity = Vector3.zero
			local look = root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.05 then
				flat = Vector3.new(0, 0, -1)
			end
			local pos = root.Position + Vector3.new(0, 1.5, 0)
			root.CFrame = CFrame.lookAt(pos, pos + flat.Unit)
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			pcall(function()
				if target.Parent then
					root:SetNetworkOwner(target)
				end
			end)
		end
	end)
	return true
end

function CombatService.Knock(...: any): boolean
	local target, attacker, damage = stripSelf(...)
	if type(damage) ~= "number" or damage ~= damage or damage <= 0 then
		damage = nil
	end
	if typeof(target) ~= "Instance" or not target:IsA("Player") then
		return false
	end
	if attacker ~= nil and (typeof(attacker) ~= "Instance" or not attacker:IsA("Player")) then
		attacker = nil
	end
	return knockCore(target, attacker, damage)
end

-- A weapon hit. hits = pellets that landed (damage is already the sum). StaggerHits weapons knock a normal
-- player only after that many hits from the same attacker; thieves are hurt every time.
local function weaponHit(target: Player, attacker: Player, w: any, damage: number, hits: number?): boolean
	local opts: HitOpts = { Fling = w.Fling, Iframes = if w.Auto then AUTO_HIT_IFRAMES else nil, Seconds = w.KnockSeconds, Power = w.Power, Weapon = w }
	local need = w.StaggerHits or 1
	if need > 1 then
		local state, _, _, root = affectState(target, attacker)
		if not state or not root then
			return false
		end
		if state == "player" then
			local byKey = staggers[target]
			if not byKey then
				byKey = {}
				staggers[target] = byKey
			end
			local now = os.clock()
			for key, times in byKey do
				if now - (times[#times] or 0) > STAGGER_WINDOW then
					byKey[key] = nil
				end
			end
			local key = attacker.UserId .. ":" .. w.Id
			local times = byKey[key] or {}
			byKey[key] = times
			local count = staggerPush(times, now, hits or 1, STAGGER_WINDOW)
			if count < need then
				fireHitConfirm(attacker, root.Position, false, false, damage)
				local pop = fxPart({
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(1, 1, 1),
					Position = root.Position + Vector3.new(math.random(-10, 10) / 10, 1 + count * 0.3, math.random(-10, 10) / 10),
					Color = Color3.fromRGB(255, 230, 60):Lerp(Color3.fromRGB(255, 60, 60), count / need),
				})
				tween(pop, 0.25, { Size = Vector3.new(2.4, 2.4, 2.4), Transparency = 1 })
				Debris:AddItem(pop, 0.35)
				return true
			end
		end
	end
	return knockCore(target, attacker, damage, opts)
end

----------------------------------------------------------------------
-- pin: hold a player in place (Buffering Ray, Clickbait Trap)
-- The root is anchored, nothing else is touched, so there is no WalkSpeed/JumpPower to restore
-- (PlotService and StealService own those).
----------------------------------------------------------------------
function CombatService.IsPinned(...: any): boolean
	local player = stripSelf(...)
	return pins[player] ~= nil
end

releasePin = function(target: Player)
	local pin = pins[target]
	if not pin then
		return
	end
	pins[target] = nil
	pinImmuneUntil[target] = os.clock() + PIN_IMMUNITY
	-- a Domain Clash that started meanwhile owns the anchor and frees it itself
	if pin.Root.Parent and not pin.Char:GetAttribute("InDomainClash") then
		pin.Root.Anchored = false
		pin.Root.AssemblyLinearVelocity = Vector3.zero
		pcall(function()
			if target.Character == pin.Char and target.Parent then
				pin.Root:SetNetworkOwner(target)
			end
		end)
	end
	pin.Char:SetAttribute("Pinned", nil)
	for _, c in pin.Conns do
		c:Disconnect()
	end
	for _, v in pin.Visuals do
		v:Destroy()
	end
end

local function pinLabel(root: BasePart, text: string, color: Color3, spinSeconds: number?): Instance
	local bb = Instance.new("BillboardGui")
	bb.Name = "PinFX"
	bb.Size = UDim2.fromOffset(150, 80)
	bb.StudsOffset = Vector3.new(0, 4.5, 0)
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(1, 0, 0, 28)
	t.Position = UDim2.new(0, 0, 1, -28)
	t.BackgroundTransparency = 1
	t.Text = text
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color
	t.TextStrokeTransparency = 0
	t.Parent = bb
	if spinSeconds then
		-- loading spinner: a ring of dots that fades out around the circle
		local ring = Instance.new("Frame")
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0)
		ring.Position = UDim2.fromScale(0.5, 0)
		ring.Size = UDim2.fromOffset(48, 48)
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Position = UDim2.fromScale(0.5 + math.cos(a) * 0.4, 0.5 + math.sin(a) * 0.4)
			dot.Size = UDim2.fromOffset(9, 9)
			dot.BorderSizePixel = 0
			dot.BackgroundColor3 = Color3.new(1, 1, 1)
			dot.BackgroundTransparency = 0.85 - i * 0.12
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = dot
			dot.Parent = ring
		end
		ring.Parent = bb
		bb.Parent = root
		tween(ring, spinSeconds, { Rotation = 360 * spinSeconds }, Enum.EasingStyle.Linear)
	else
		bb.Parent = root
	end
	return bb
end

-- Callers check affectState first. Returns false when the target can't be pinned right now.
local function pinPlayer(target: Player, char: Model, hum: Humanoid, root: BasePart, kind: string, seconds: number, label: string?, color: Color3?): boolean
	if pins[target] or (pinImmuneUntil[target] or 0) > os.clock() then
		return false
	end
	if hum.Health <= 0 or hum.SeatPart or root.Anchored then
		return false
	end
	local pin: Pin = { Char = char, Root = root, Kind = kind, Conns = {}, Visuals = {} }
	pins[target] = pin
	local function release()
		if pins[target] == pin then
			releasePin(target)
		end
	end
	-- scheduled before anything that could fail: nobody stays anchored
	task.delay(seconds, release)
	table.insert(pin.Conns, hum.Died:Connect(release))
	table.insert(
		pin.Conns,
		hum.Seated:Connect(function(active: boolean)
			if active then
				release() -- seated by a vehicle spawn: never hold the car
			end
		end)
	)
	table.insert(
		pin.Conns,
		char:GetAttributeChangedSignal("InDomainClash"):Connect(function()
			if char:GetAttribute("InDomainClash") then
				release()
			end
		end)
	)
	char:SetAttribute("Pinned", kind)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true

	local ok, err = pcall(function()
		if kind == "freeze" then
			table.insert(pin.Visuals, pinLabel(root, "BUFFERING...", Color3.fromRGB(150, 235, 255), seconds))
			table.insert(pin.Visuals, fxPart({
				Size = Vector3.new(4.6, 6.2, 4.6),
				CFrame = root.CFrame,
				Material = Enum.Material.Ice,
				Color = Color3.fromRGB(150, 230, 255),
				Transparency = 0.55,
			}))
		else
			table.insert(pin.Visuals, pinLabel(root, label or "CLICKBAITED!", color or Color3.fromRGB(255, 90, 90)))
		end
	end)
	if not ok then
		warn("[CombatService] pin visual failed: " .. tostring(err))
	end
	return true
end

----------------------------------------------------------------------
-- barrels
----------------------------------------------------------------------
local function barrelsFolder(): Instance?
	local map = workspace:FindFirstChild("Map")
	return map and map:FindFirstChild("Barrels")
end

local function getBarrel(inst: Instance?): Instance?
	local folder = barrelsFolder()
	while inst and inst ~= workspace do
		if inst.Name == "ExplosiveBarrel" and (folder == nil or inst:IsDescendantOf(folder)) then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

local function barrelPosition(b: Instance): Vector3
	if b:IsA("BasePart") then
		return b.Position
	elseif b:IsA("Model") then
		return b:GetPivot().Position
	end
	return Vector3.zero
end

local explodeBarrel: (Instance, Player?) -> ()

local seatVehicleModel: (Humanoid?) -> Instance?

-- True when solid geometry stands between a point and a player (players, their cars and effects don't count).
local function wallBetween(from: Vector3, target: Player): boolean
	local char, hum, root = getAlive(target)
	if not char or not root then
		return true
	end
	local delta = root.Position - from
	if delta.Magnitude < 0.05 then
		return false
	end
	local exclude: { Instance } = { char, fx() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local vehicle = seatVehicleModel(hum)
	if vehicle then
		table.insert(exclude, vehicle)
	end
	local loot = workspace:FindFirstChild("StolenLoot")
	if loot then
		table.insert(exclude, loot)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(from, delta, params) ~= nil
end

type BlastOpts = { Fling: number?, Iframes: number?, NoWalls: boolean?, Particles: number?, Seconds: number?, Power: number?, Weapon: any? }

-- Hater dummies (DummyService): punching bags on the islands, so weapons are fun on an empty server too.
local function dummiesNear(position: Vector3, radius: number): { any }
	local ok, list = svc("DummyService", "Near", position, radius)
	return if ok and list then list else {}
end

local function hitDummy(dummy: any, attacker: Player?, damage: number, velocity: Vector3?, power: number?): boolean
	local _, landed = svc("DummyService", "Hit", dummy, attacker, damage, velocity and capped(velocity), power or 0.3)
	if landed ~= true then
		return false
	end
	if attacker then
		fireHitConfirm(attacker, dummy.Root.Position, dummy.Health <= 0, false, damage, power, dummy.Model)
	end
	sendFx("Core", "Impact", attacker, { Char = dummy.Model, Pos = dummy.Root.Position, Power = power or 0.3 }, nil)
	return true
end

-- things weapons put in the world that others can break (speakers) or catch in flight (rockets)
type Prop = { Root: BasePart, Owner: Player?, OnHit: (attacker: Player?, damage: number) -> () }
type Projectile = { Kind: string, Owner: Player?, Position: () -> Vector3, Remove: () -> () }
local props: { Prop } = {}
local projectiles: { Projectile } = {}
local function addTo(list: { any }, item: any): () -> ()
	table.insert(list, item)
	return function()
		local i = table.find(list, item)
		if i then
			table.remove(list, i)
		end
	end
end
local function hitProps(center: Vector3, radius: number, attacker: Player?, damage: number): number
	local hits = 0
	for _, prop in table.clone(props) do
		if prop.Root.Parent and (prop.Root.Position - center).Magnitude <= radius + prop.Root.Size.Magnitude / 2 then
			hits += 1
			task.spawn(prop.OnHit, attacker, damage)
		end
	end
	return hits
end

local function flingFrom(from: Vector3, to: Vector3, fling: number): Vector3
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local dir = if d.Magnitude > 0.05 then d.Unit else Vector3.new(0, 0, -1)
	return dir * 38 * fling + Vector3.new(0, 32 * (1 + (fling - 1) * 0.4), 0)
end

-- Explosion visual + knock radius + barrel chain. NoWalls = players behind a wall are not hit.
local function explodeCore(position: Vector3, radius: number, attacker: Player?, damage: number?, opts: BlastOpts?)
	local e = Instance.new("Explosion")
	e.BlastPressure = 0
	e.DestroyJointRadiusPercent = 0
	e.BlastRadius = radius
	e.Position = position
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Parent = fx()

	local ball = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2, 2, 2),
		Color = Color3.fromRGB(255, 120, 200),
		Position = position,
		Transparency = 0.1,
	})
	tween(ball, 0.45, { Size = Vector3.new(radius * 2, radius * 2, radius * 2), Transparency = 1, Color = Color3.fromRGB(255, 200, 80) })
	Debris:AddItem(ball, 0.6)

	local holder = fxPart({ Size = Vector3.new(1, 1, 1), Position = position, Transparency = 1 })
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 120)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 80, 180)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 80, 80)),
	})
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.5, 1.1)
	pe.Speed = NumberRange.new(20, 45)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 0.8
	pe.Drag = 4
	pe.Rate = 0
	pe.Parent = holder
	pe:Emit((opts and opts.Particles) or 60)
	local light = Instance.new("PointLight")
	light.Brightness = 3
	light.Range = radius * 2
	light.Color = Color3.fromRGB(255, 170, 120)
	light.Parent = holder
	tween(light, 0.6, { Brightness = 0 })
	Debris:AddItem(holder, 1.5)

	for _, p in Players:GetPlayers() do
		if p ~= attacker then
			local _, _, root = getAlive(p)
			if root and (root.Position - position).Magnitude <= radius then
				if not (opts and opts.NoWalls and wallBetween(position, p)) then
					knockCore(p, attacker, damage, opts)
				end
			end
		end
	end

	hitProps(position, radius, attacker, damage or THIEF_DEFAULT_DAMAGE)
	for _, d in dummiesNear(position, radius) do
		hitDummy(d, attacker, damage or THIEF_DEFAULT_DAMAGE, flingFrom(position, d.Root.Position, (opts and opts.Fling) or 1), powerOf(opts :: any, damage))
	end

	local folder = barrelsFolder()
	if folder then
		for _, b in folder:GetChildren() do
			if b.Name == "ExplosiveBarrel" and not b:GetAttribute("Exploded") then
				if (barrelPosition(b) - position).Magnitude <= radius + 2 then
					task.delay(0.15 + math.random() * 0.15, function()
						explodeBarrel(b, attacker)
					end)
				end
			end
		end
	end
end

function CombatService.Explode(...: any)
	local position, radius, attacker, damage = stripSelf(...)
	explodeCore(position, radius or 14, attacker, damage)
end

explodeBarrel = function(b: Instance, attacker: Player?)
	if not b.Parent or b:GetAttribute("Exploded") then
		return
	end
	b:SetAttribute("Exploded", true)
	local pos = barrelPosition(b)
	local info = barrelTemplates[b]
	b:Destroy()
	barrelConnected[b] = nil
	barrelTemplates[b] = nil
	CombatService.Explode(pos, BARREL_RADIUS, attacker)
	if info then
		task.delay(BARREL_RESPAWN, function()
			if not info.Parent.Parent then
				return
			end
			local nb = info.Template:Clone()
			if nb:IsA("BasePart") then
				nb.CFrame = info.CFrame
			elseif nb:IsA("Model") then
				nb:PivotTo(info.CFrame)
			end
			nb.Parent = info.Parent -- ChildAdded re-registers it
		end)
	end
end

local function vehicleOwner(hit: BasePart): (Instance?, Player?)
	local inst: Instance? = hit
	while inst and inst ~= workspace do
		if inst:IsA("Model") and inst:GetAttribute("VehicleId") ~= nil then
			local uid = inst:GetAttribute("OwnerUserId")
			return inst, if type(uid) == "number" then Players:GetPlayerByUserId(uid) else nil
		end
		inst = inst.Parent
	end
	return nil, nil
end

local function registerBarrel(b: Instance)
	if b.Name ~= "ExplosiveBarrel" or barrelConnected[b] then
		return
	end
	barrelConnected[b] = true
	b:SetAttribute("Exploded", nil)
	local cf = if b:IsA("BasePart") then b.CFrame elseif b:IsA("Model") then b:GetPivot() else CFrame.new()
	barrelTemplates[b] = { Template = b:Clone(), CFrame = cf, Parent = b.Parent :: Instance }

	local parts: { BasePart } = {}
	if b:IsA("BasePart") then
		table.insert(parts, b)
	end
	for _, d in b:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	for _, part in parts do
		part.CanTouch = true
		part.CanQuery = true
		part.Touched:Connect(function(hit)
			if b:GetAttribute("Exploded") then
				return
			end
			local veh, owner = vehicleOwner(hit)
			if veh then
				local speed = hit.AssemblyLinearVelocity.Magnitude
				if speed > BARREL_VEHICLE_SPEED then
					explodeBarrel(b, owner)
				end
			end
		end)
	end
end

----------------------------------------------------------------------
-- firing
----------------------------------------------------------------------
local function findEquippedTool(char: Model, weaponId: string): Tool?
	for _, t in char:GetChildren() do
		if t:IsA("Tool") and t:GetAttribute("WeaponId") == weaponId then
			return t
		end
	end
	return nil
end

local function playerFromPart(part: Instance): Player?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local p = Players:GetPlayerFromCharacter(model)
		if p then
			return p
		end
		-- shooting a car hits whoever sits in it (thief first, then the driver)
		if model:GetAttribute("VehicleId") ~= nil then
			local first: Player? = nil
			for _, d in model:GetDescendants() do
				if d:IsA("Seat") or d:IsA("VehicleSeat") then
					local occ = d.Occupant
					local op = occ and Players:GetPlayerFromCharacter(occ.Parent)
					if op then
						local _, carrying = svc("StealService", "IsCarrying", op)
						if carrying == true then
							return op
						end
						first = first or op
					end
				end
			end
			return first
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

local function shockwave(position: Vector3, radius: number, color: Color3)
	local ring = fxPart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 2, 2),
		Color = color,
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Transparency = 0.15,
	})
	tween(ring, 0.35, { Size = Vector3.new(0.4, radius * 2, radius * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.45)
end

seatVehicleModel = function(hum: Humanoid?): Instance?
	local seat = hum and hum.SeatPart
	if not seat then
		return nil
	end
	local vehiclesFolder = workspace:FindFirstChild("Vehicles")
	if vehiclesFolder and seat:IsDescendantOf(vehiclesFolder) then
		local cur: Instance? = seat
		while cur and cur.Parent ~= vehiclesFolder do
			cur = cur.Parent
		end
		return cur
	end
	local cur: Instance? = seat.Parent
	while cur and cur ~= workspace do
		if cur:IsA("Model") and cur:GetAttribute("VehicleId") ~= nil then
			return cur
		end
		cur = cur.Parent
	end
	return seat:FindFirstAncestorOfClass("Model")
end

local function hasMeleeLOS(attacker: Player, attackerRoot: BasePart, targetChar: Model?, targetHum: Humanoid?, targetRoot: BasePart): boolean
	local origin = attackerRoot.Position + Vector3.new(0, 1.2, 0)
	local goal = targetRoot.Position + Vector3.new(0, 1.2, 0)
	local delta = goal - origin
	if delta.Magnitude <= 0.05 then
		return true
	end
	local exclude: { Instance } = {}
	local attackerChar = attacker.Character
	if attackerChar then
		table.insert(exclude, attackerChar)
		local attackerHum = attackerChar:FindFirstChildOfClass("Humanoid")
		local attackerVeh = seatVehicleModel(attackerHum)
		if attackerVeh then
			table.insert(exclude, attackerVeh)
		end
	end
	if targetChar then
		table.insert(exclude, targetChar)
	end
	local targetVeh = seatVehicleModel(targetHum)
	if targetVeh then
		table.insert(exclude, targetVeh)
	end
	table.insert(exclude, fx())
	local stolenLoot = workspace:FindFirstChild("StolenLoot")
	if stolenLoot then
		table.insert(exclude, stolenLoot)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(origin, delta, params) == nil
end

-- muzzle position for visuals (hits are always traced from the head)
local function muzzlePos(tool: Tool, fallback: Vector3): Vector3
	local muzzle = tool:FindFirstChild("Muzzle") :: BasePart?
	return if muzzle then muzzle.Position else fallback
end

-- Shot origin (head) and unit direction; nil when the target is on top of the shooter.
local function aimFrom(char: Model, targetPos: Vector3): (Vector3?, Vector3)
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return nil, Vector3.zero
	end
	local d = targetPos - head.Position
	if d.Magnitude < 0.1 then
		return nil, Vector3.zero
	end
	return head.Position, d.Unit
end

local function shotParams(char: Model): RaycastParams
	local exclude: { Instance } = { char, fx() }
	local ownVehicle = seatVehicleModel(char:FindFirstChildOfClass("Humanoid"))
	if ownVehicle then
		table.insert(exclude, ownVehicle)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

local function flatLook(root: BasePart, targetPos: Vector3): Vector3
	for _, v in { targetPos - root.Position, root.CFrame.LookVector } do
		local flat = Vector3.new(v.X, 0, v.Z)
		if flat.Magnitude > 0.1 then
			return flat.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function tracer(from: Vector3, to: Vector3, width: number, color: Color3, fadeTo: Color3, seconds: number)
	local len = (to - from).Magnitude
	if len <= 0.1 then
		return
	end
	local beam = fxPart({
		Size = Vector3.new(width, width, len),
		CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -len / 2),
		Color = color,
	})
	tween(beam, seconds, { Size = Vector3.new(0.05, 0.05, len), Transparency = 1, Color = fadeTo })
	Debris:AddItem(beam, seconds + 0.1)
end

local function pop(position: Vector3, from: number, to: number, color: Color3, seconds: number)
	local ball = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(from, from, from),
		Position = position,
		Color = color,
	})
	tween(ball, seconds, { Size = Vector3.new(to, to, to), Transparency = 1 })
	Debris:AddItem(ball, seconds + 0.1)
end

-- Pellets are summed per victim: one hit with the total damage (thief i-frames would eat separate ones).
local function doShotgun(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	local params = shotParams(char)
	local start = muzzlePos(tool, origin)
	local hits: { [Player]: number } = {}
	local barrels: { [Instance]: boolean } = {}
	local dummyHits: { [any]: number } = {}
	for i = 1, w.Pellets or 8 do
		local d = spreadDir(dir, w.Spread or 8, math.random(), math.random())
		local result = workspace:Raycast(origin, d * w.Range, params)
		local confetti = Color3.fromHSV((i * 0.137) % 1, 0.75, 1)
		tracer(start, if result then result.Position else origin + d * w.Range, 0.2, confetti, confetti, 0.25)
		if result then
			local victim = playerFromPart(result.Instance)
			if victim and victim ~= player then
				hits[victim] = (hits[victim] or 0) + 1
			end
			local _, dummy = svc("DummyService", "FromPart", result.Instance)
			if dummy then
				dummyHits[dummy] = (dummyHits[dummy] or 0) + 1
			end
			hitProps(result.Position, 0, player, w.Damage)
			local b = getBarrel(result.Instance)
			if b then
				barrels[b] = true
			end
		end
	end
	pop(start, 0.8, 3.5, Color3.fromRGB(255, 220, 90), 0.2)
	sfx(start, "ConfettiShot")
	for victim, n in hits do
		weaponHit(victim, player, w, w.Damage * n, n)
	end
	for dummy, n in dummyHits do
		hitDummy(dummy, player, w.Damage * n, if n >= (w.StaggerHits or 1) then flingFrom(origin, dummy.Root.Position, w.Fling or 1) else nil, w.Power)
	end
	for b in barrels do
		explodeBarrel(b, player)
	end
end

local function doFreeze(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	local result = workspace:Raycast(origin, dir * w.Range, shotParams(char))
	local endPos = if result then result.Position else origin + dir * w.Range
	local start = muzzlePos(tool, origin)
	local ice = w.Color or Color3.fromRGB(120, 230, 255)
	tracer(start, endPos, 0.5, ice, Color3.new(1, 1, 1), 0.4)
	pop(endPos, 0.8, 3, ice, 0.3)
	sfx(start, "FreezeZap")
	if not result then
		return
	end
	local b = getBarrel(result.Instance)
	if b then
		explodeBarrel(b, player)
	end
	local victim = playerFromPart(result.Instance)
	if not victim or victim == player then
		return
	end
	local state, vChar, vHum, vRoot = affectState(victim, player)
	if not state or not vChar or not vHum or not vRoot then
		return
	end
	if isBlocked(victim, player, { Weapon = w }) then
		return
	end
	local seconds = w.FreezeSeconds or 2
	if state == "thief" then
		damageThief(victim, player, vHum, vRoot, w.Damage)
		seconds *= THIEF_FREEZE_MULT
	end
	if pinPlayer(victim, vChar, vHum, vRoot, "freeze", seconds) then
		sfx(vRoot.Position, "Lock")
		notify(victim, "⏳ " .. player.DisplayName .. " made you buffer!", Color3.fromRGB(120, 230, 255))
		if state == "player" then
			fireHitConfirm(player, vRoot.Position, false, false, 0)
		end
	end
end

-- Flying model for a projectile (front -Z). One anchored root carries the welded parts, so only its CFrame replicates.
local function projectileVisual(modelId: string, at: CFrame, fallbackSize: Vector3, color: Color3): (BasePart, () -> ())
	local spec = weaponSpec(modelId)
	if spec then
		local ok, model = pcall(function()
			return buildSpecModel(spec, false, at)
		end)
		if ok and model.PrimaryPart then
			local root = model.PrimaryPart
			root.Anchored = true
			model.Parent = fx()
			return root, function()
				model:Destroy()
			end
		end
	end
	local part = fxPart({ Size = fallbackSize, CFrame = at, Color = color })
	return part, function()
		part:Destroy()
	end
end

local function addTrail(part: BasePart, color: Color3)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.35, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.35, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.35
	trail.LightEmission = 0.8
	trail.Color = ColorSequence.new(color, Color3.fromRGB(255, 255, 255))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = part
end

local function launchRocket(player: Player, w: any, origin: Vector3, dir: Vector3, params: RaycastParams)
	local pos: Vector3 = origin
	local travelled = 0
	local caught = false
	local visual, destroy = projectileVisual("drama_rocket_shell", CFrame.lookAt(pos, pos + dir), Vector3.new(0.8, 0.8, 2.4), w.Color or Color3.fromRGB(200, 40, 60))
	addTrail(visual, Color3.fromRGB(255, 150, 60))
	sfx(origin, "RocketLaunch")
	local forget = addTo(projectiles, {
		Kind = "rocket",
		Owner = player,
		Position = function()
			return pos
		end,
		Remove = function()
			caught = true
		end,
	})
	addStepper(function(dt: number): boolean
		if caught or player.Parent ~= Players then
			return false
		end
		local stepLen = math.min(ROCKET_SPEED * dt, w.Range - travelled)
		local result = if stepLen > 0 then workspace:Raycast(pos, dir * stepLen, params) else nil
		if result then
			local b = getBarrel(result.Instance)
			if b then
				explodeBarrel(b, player)
			end
			explodeCore(result.Position - dir * 0.5, w.Radius or 14, player, w.Damage, { Fling = w.Fling })
			return false
		end
		pos += dir * stepLen
		travelled += stepLen
		if travelled >= w.Range - 0.01 then
			explodeCore(pos, w.Radius or 14, player, w.Damage, { Fling = w.Fling })
			return false
		end
		visual.CFrame = CFrame.lookAt(pos, pos + dir)
		return true
	end, function()
		forget()
		destroy()
	end)
end

local function doRocket(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	pop(muzzlePos(tool, origin), 0.8, 3.5, Color3.fromRGB(255, 170, 80), 0.25)
	launchRocket(player, w, origin, dir, shotParams(char))
end

local function fireBeam(player: Player, w: any, tool: Tool, char: Model, origin: Vector3, dir: Vector3)
	-- walk through players, cars and barrels until something solid
	local params = shotParams(char)
	local exclude = params.FilterDescendantsInstances
	local len = w.Range
	local barrels: { [Instance]: boolean } = {}
	for _ = 1, 30 do
		local result = workspace:Raycast(origin, dir * w.Range, params)
		if not result then
			break
		end
		local victim = playerFromPart(result.Instance)
		local barrel = getBarrel(result.Instance)
		local vehicle = vehicleOwner(result.Instance)
		if barrel then
			barrels[barrel] = true
		end
		local through: Instance? = barrel or vehicle or (if victim and w.Pierce then victim.Character else nil)
		if not through then
			len = (result.Position - origin).Magnitude
			break
		end
		table.insert(exclude, through)
		params.FilterDescendantsInstances = exclude
	end

	local color = w.Color or Color3.fromRGB(190, 40, 255)
	local start = muzzlePos(tool, origin)
	local endPos = origin + dir * len
	tracer(start, endPos, 2.6, color, Color3.fromRGB(255, 80, 200), 0.5)
	tracer(start, endPos, 1.1, Color3.new(1, 1, 1), color, 0.35)
	pop(endPos, 2, 9, color, 0.4)
	pop(start, 1.5, 5, color, 0.3)
	sfx(start, "BeamFire")

	local radius = w.Radius or 3
	hitProps(endPos, radius, player, w.Damage)
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local _, _, root = getAlive(p)
			if root then
				local dist, closest = segmentDistance(root.Position, origin, dir, len)
				-- step back from the end point: it lies exactly on the wall
				if dist <= radius and not wallBetween(closest - dir * 0.2, p) then
					weaponHit(p, player, w, w.Damage)
				end
			end
		end
	end
	for _, d in dummiesNear(origin + dir * len / 2, len / 2 + radius) do
		if segmentDistance(d.Root.Position, origin, dir, len) <= radius then
			hitDummy(d, player, w.Damage, flingFrom(origin, d.Root.Position, w.Fling or 1), w.Power)
		end
	end
	local folder = barrelsFolder()
	if folder then
		for _, b in folder:GetChildren() do
			if b.Name == "ExplosiveBarrel" and (segmentDistance(barrelPosition(b), origin, dir, len)) <= radius then
				barrels[b] = true
			end
		end
	end
	for b in barrels do
		explodeBarrel(b, player)
	end
end

-- The direction is locked when the charge starts: the glowing line shows everybody where it will hit.
local function doBeam(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	local color = w.Color or Color3.fromRGB(190, 40, 255)
	local charge = w.ChargeTime or 0.8
	local fireAt = os.clock() + charge
	local start = muzzlePos(tool, origin)
	local ball = fxPart({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.4, 0.4), Position = start, Color = color, Transparency = 0.2 })
	local line = fxPart({ Size = Vector3.new(0.12, 0.12, 1), Position = start, Color = color, Transparency = 0.5 })
	sfx(start, "BeamCharge")
	addStepper(function(): boolean
		local alive = getAlive(player)
		local head = char:FindFirstChild("Head") :: BasePart?
		if
			player.Parent ~= Players
			or alive ~= char
			or not head
			or tool.Parent ~= char
			or CombatService.IsKnocked(player)
			or char:GetAttribute("InDomainClash")
		then
			return false
		end
		local from = head.Position
		local left = fireAt - os.clock()
		if left <= 0 then
			fireBeam(player, w, tool, char, from, dir)
			return false
		end
		local at = muzzlePos(tool, from)
		local size = 0.4 + 2.2 * (1 - left / charge)
		ball.Size = Vector3.new(size, size, size)
		ball.Position = at
		local result = workspace:Raycast(from, dir * w.Range, shotParams(char))
		local to = if result then result.Position else from + dir * w.Range
		local len = (to - at).Magnitude
		if len > 0.1 then
			line.Size = Vector3.new(0.12, 0.12, len)
			line.CFrame = CFrame.lookAt(at, to) * CFrame.new(0, 0, -len / 2)
		end
		return true
	end, function()
		ball:Destroy()
		line:Destroy()
	end)
end

----------------------------------------------------------------------
-- traps
----------------------------------------------------------------------
local trapsRunning = false

local function clearTraps(owner: Player)
	for i = #traps, 1, -1 do
		if traps[i].Owner == owner then
			traps[i].Model:Destroy()
			table.remove(traps, i)
		end
	end
end

-- Jaws (groups jawL/jawR) swing up around meta.hingeL/hingeR (axis = trap's Z) until they meet.
local function snapJaws(trap: Trap)
	local spec = weaponSpec("clickbait_trap_placed")
	local meta = spec and spec.meta
	if not meta or not meta.hingeL or not meta.hingeR then
		return
	end
	local close = math.rad(meta.closeDeg or 90)
	local jaws: { { Part: BasePart, Hinge: CFrame, Offset: CFrame, Sign: number } } = {}
	for _, d in trap.Model:GetDescendants() do
		local group = d:GetAttribute("Group")
		if d:IsA("BasePart") and (group == "jawL" or group == "jawR") then
			local h = if group == "jawL" then meta.hingeL else meta.hingeR
			local hinge = trap.Origin * CFrame.new(h[1], h[2], h[3])
			table.insert(jaws, { Part = d, Hinge = hinge, Offset = hinge:ToObjectSpace(d.CFrame), Sign = if group == "jawL" then -1 else 1 })
		end
	end
	local t0 = os.clock()
	addStepper(function(): boolean
		if not trap.Model.Parent then
			return false
		end
		local a = math.clamp((os.clock() - t0) / 0.12, 0, 1)
		for _, j in jaws do
			j.Part.CFrame = j.Hinge * CFrame.Angles(0, 0, j.Sign * close * a) * j.Offset
		end
		return a < 1
	end)
end

-- Returns true when the trap caught the player (and is used up).
local function triggerTrap(trap: Trap, victim: Player): boolean
	if pins[victim] or (pinImmuneUntil[victim] or 0) > os.clock() then
		return false
	end
	local state, char, hum, root = affectState(victim, trap.Owner, true)
	if not state or not char or not hum or not root or hum.SeatPart then
		return false
	end
	local w = trap.Weapon
	local seconds = w.TrapSeconds or 3
	if state == "thief" then
		damageThief(victim, trap.Owner, hum, root, w.Damage)
	else
		fireHitConfirm(trap.Owner, root.Position, false, false, 0)
	end
	pinPlayer(victim, char, hum, root, "trap", seconds)
	Debris:AddItem(trap.Model, seconds)
	snapJaws(trap)
	sfx(trap.Position, "TrapSnap")
	notify(victim, "🪤 You fell for " .. trap.Owner.DisplayName .. "'s clickbait!", Color3.fromRGB(255, 90, 90))
	notify(trap.Owner, "🪤 " .. victim.DisplayName .. " clicked your bait!", Color3.fromRGB(255, 230, 60))
	return true
end

local function runTraps()
	if trapsRunning then
		return
	end
	trapsRunning = true
	local accum = 0
	addStepper(function(dt: number): boolean
		accum += dt
		if accum < TRAP_CHECK then
			return true
		end
		accum = 0
		local now = os.clock()
		local roots: { [Player]: Vector3 } = {}
		for _, p in Players:GetPlayers() do
			local _, _, root = getAlive(p)
			if root then
				roots[p] = root.Position
			end
		end
		for i = #traps, 1, -1 do
			local trap = traps[i]
			local gone = now >= trap.ExpiresAt or not trap.Model.Parent
			if gone then
				trap.Model:Destroy()
			elseif now >= trap.ArmedAt then
				local reach = (trap.Weapon.Radius or 4) * TRAP_TRIGGER
				for p, pos in roots do
					local d = pos - trap.Position
					if p ~= trap.Owner and d.Y > -1 and d.Y < 6 and Vector3.new(d.X, 0, d.Z).Magnitude <= reach then
						local ok, caught = pcall(triggerTrap, trap, p)
						if not ok then
							warn("[CombatService] trap failed: " .. tostring(caught))
							trap.Model:Destroy()
						end
						if caught then
							gone = true
							break
						end
					end
				end
			end
			if gone then
				table.remove(traps, i)
			end
		end
		return #traps > 0
	end, function()
		trapsRunning = false
	end)
end

local function placeTrap(player: Player, w: any, char: Model, root: BasePart, targetPos: Vector3): boolean
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head or seatVehicleModel(char:FindFirstChildOfClass("Humanoid")) then
		return false
	end
	local function refuse(text: string): boolean
		notify(player, text, Color3.fromRGB(255, 90, 90))
		return false
	end
	-- aim point, at most Range away on the flat, and never behind a wall
	local flat = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
	if flat.Magnitude > w.Range then
		flat = flat.Unit * w.Range
	end
	local spot = Vector3.new(root.Position.X + flat.X, math.clamp(targetPos.Y, root.Position.Y - 8, root.Position.Y + 6), root.Position.Z + flat.Z)
	local exclude: { Instance } = { fx() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = exclude
	local toSpot = spot - head.Position
	local seen = workspace:Raycast(head.Position, toSpot, params)
	local above = if seen then seen.Position + seen.Normal * 0.4 else spot
	local ground = workspace:Raycast(above + Vector3.new(0, 0.5, 0), Vector3.new(0, -14, 0), params)
	if not ground or ground.Normal.Y < 0.8 or not ground.Instance.Anchored or getBarrel(ground.Instance) or vehicleOwner(ground.Instance) then
		return refuse("Place the trap on flat ground!")
	end
	local plots = Registry.PlotService
	if plots and plots.GetPlotAt then
		local ok, plot, owner = pcall(plots.GetPlotAt, ground.Position)
		if not ok or (plot and owner ~= player) then
			return refuse("You can't put traps in someone else's base!")
		end
	end

	local look = flatLook(root, targetPos)
	local origin = CFrame.lookAt(ground.Position, ground.Position + look)
	local model: Instance
	local spec = weaponSpec("clickbait_trap_placed")
	local ok, built = pcall(function()
		return buildSpecModel(spec, true, origin)
	end)
	if ok then
		model = built
		model.Parent = fx()
	else
		model = fxPart({ Size = Vector3.new(4, 0.4, 4), CFrame = origin * CFrame.new(0, 0.2, 0), Color = w.Color or Color3.fromRGB(255, 60, 60) })
	end
	model.Name = "ClickbaitTrap"

	local mine = 0
	for i = #traps, 1, -1 do -- newest first: the oldest ones over the limit go
		if traps[i].Owner == player then
			mine += 1
			if mine >= (w.MaxPlaced or 3) then
				traps[i].Model:Destroy()
				table.remove(traps, i)
			end
		end
	end
	local now = os.clock()
	table.insert(traps, {
		Owner = player,
		Weapon = w,
		Position = ground.Position,
		Origin = origin,
		Model = model,
		ArmedAt = now + TRAP_ARM_SECONDS,
		ExpiresAt = now + (w.Lifetime or 120),
	})
	sfx(ground.Position, "TrapPlace")
	runTraps()
	return true
end

local SHOOTERS: { [string]: (Player, any, Tool, Model, Vector3) -> () } = {
	Shotgun = doShotgun,
	Freeze = doFreeze,
	Rocket = doRocket,
	Beam = doBeam,
}

local function onWeaponFire(player: Player, weaponId: any, targetPos: any)
	if type(weaponId) ~= "string" or typeof(targetPos) ~= "Vector3" or not isFiniteVector(targetPos) then
		return
	end
	local w = Config.Weapons[weaponId]
	if not w or w.Module then
		return
	end
	local now = os.clock()
	if now - (lastFire[player] or 0) < GLOBAL_FIRE_INTERVAL then
		return
	end
	local cds = cooldowns[player]
	if not cds then
		cds = {}
		cooldowns[player] = cds
	end
	local ready, readyAt = fireGate(cds[weaponId] or 0, now, w.Cooldown or 1, if w.Auto then AUTO_TOLERANCE else COOLDOWN_TOLERANCE)
	if not ready then
		return
	end
	local char, _, root = getAlive(player)
	if not char or not root then
		return
	end
	-- a Domain Clash makes you untouchable, so no shooting out of it either
	if CombatService.IsKnocked(player) or char:GetAttribute("InDomainClash") then
		return
	end
	local tool = findEquippedTool(char, weaponId)
	if not tool then
		return
	end
	if not CombatService.OwnsWeapon(player, weaponId) then
		tool:Destroy()
		return
	end
	-- reject absurd targets (client should send mouse hit; allow generous slack for ranged/explosive aiming)
	if (targetPos - root.Position).Magnitude > math.max(w.Range * 4, 600) then
		return
	end
	lastFire[player] = now
	cds[weaponId] = readyAt

	sendFx("Core", "Swing", player, { Style = w.Style or "Recoil" }, player) -- the shooter already played it
	if w.Type == "Trap" then
		if not placeTrap(player, w, char, root, targetPos) then
			cds[weaponId] = now + 0.5 -- nothing was placed: don't charge the full cooldown
		end
	else
		local fire = SHOOTERS[w.Type]
		if fire then
			fire(player, w, tool, char, targetPos)
		end
	end
end

----------------------------------------------------------------------
-- weapon modules (src/server/Weapons/<Module>.luau, contract: docs/weapons.md section 4)
----------------------------------------------------------------------
local modules: { [string]: any } = {}
local actionBudget: { [Player]: { Left: number, At: number } } = {}
local kitCooldowns: { [Player]: { [string]: number } } = {}

local kit = {}
kit.Config = Config
kit.GetAlive = getAlive
kit.Notify = notify
kit.Sfx = sfx -- (position, soundKey)
kit.Stepper = addStepper -- (fn(dt) -> keepGoing, cleanup?)
kit.WallBetween = wallBetween -- (from, targetPlayer)
kit.RayParams = shotParams -- (char): ignores the shooter, their car and effects
kit.MuzzlePos = muzzlePos -- (tool, fallback)
kit.VehicleOf = seatVehicleModel -- (humanoid)
kit.IsVector = function(v: any): boolean
	return typeof(v) == "Vector3" and isFiniteVector(v)
end
kit.GetBarrel = getBarrel -- (part)
kit.ExplodeBarrel = explodeBarrel -- (barrel, attacker)
-- breakable things: AddProp({ Root, Owner, OnHit(attacker, damage) }) -> remove(); HitProps(center, radius, attacker, damage) -> count
kit.AddProp = function(prop: Prop): () -> ()
	return addTo(props, prop)
end
kit.HitProps = hitProps
-- catchable projectiles: AddProjectile({ Kind, Owner, Position(), Remove() }) -> forget()
kit.AddProjectile = function(projectile: Projectile): () -> ()
	return addTo(projectiles, projectile)
end
kit.Projectiles = function(center: Vector3, radius: number): { Projectile }
	local out = {}
	for _, p in projectiles do
		if (p.Position() - center).Magnitude <= radius then
			table.insert(out, p)
		end
	end
	return out
end
-- a Drama Rocket that belongs to this player: (player, origin, direction)
kit.LaunchRocket = function(player: Player, origin: Vector3, dir: Vector3)
	local char = player.Character
	if char then
		launchRocket(player, Config.Weapons.drama_rocket, origin, dir.Unit, shotParams(char))
	end
end
kit.Push = push -- (player, velocity): no knock, they keep control
kit.OnHitFilter = function(fn: (Player, Player?, any) -> boolean?)
	table.insert(hitFilters, fn)
end
kit.IsKnocked = function(player: Player): boolean
	return CombatService.IsKnocked(player)
end
kit.IsPinned = function(player: Player): boolean
	return pins[player] ~= nil
end
kit.IsCarrying = function(player: Player): boolean
	local _, carrying = svc("StealService", "IsCarrying", player)
	return carrying == true
end
kit.DropLoot = function(player: Player)
	svc("StealService", "Drop", player)
end
-- places with their own rules (weapons that move people must refuse here)
kit.InSpecialArea = function(char: Model): boolean
	for _, name in { "InViralRun", "InCloudClimb", "OnFerry", "InDomainClash", "Ascending" } do
		if char:GetAttribute(name) then
			return true
		end
	end
	return false
end
-- may this player be at this position (level gates, other people's bases)?
kit.MayEnter = function(player: Player, position: Vector3, allowPlots: boolean?): boolean
	local _, zone = svc("MapService", "GetZoneAt", position)
	if zone then
		local ok, may = svc("MapService", "CanEnter", player, zone.Id)
		if ok and may == false then
			return false
		end
	end
	if not allowPlots then
		local plots = Registry.PlotService
		if plots and plots.GetPlotAt then
			local ok, plot, owner = pcall(plots.GetPlotAt, position)
			if not ok or (plot and owner ~= player) then
				return false
			end
		end
	end
	return true
end
kit.Fx = function(weaponId: string, kind: string, attacker: Player?, data: any?, except: Player?)
	sendFx(weaponId, kind, attacker, data, except)
end
kit.FxTo = function(player: Player, weaponId: string, kind: string, attacker: Player?, data: any?)
	Remotes.Event("WeaponFx"):FireClient(player, weaponId, kind, if attacker then attacker.UserId else 0, data)
end
-- true and starts the cooldown, or false when it is still running
kit.Cooldown = function(player: Player, key: string, seconds: number): boolean
	local mine = kitCooldowns[player]
	if not mine then
		mine = {}
		kitCooldowns[player] = mine
	end
	local allowed, readyAt = fireGate(mine[key] or 0, os.clock(), seconds, COOLDOWN_TOLERANCE)
	if allowed then
		mine[key] = readyAt
	end
	return allowed
end
kit.ClearCooldown = function(player: Player, key: string)
	if kitCooldowns[player] then
		kitCooldowns[player][key] = nil
	end
end

-- Target = { Player?, Dummy?, Char, Root, State = "player"|"thief"|"dummy" }
local function playerTarget(p: Player, attacker: Player?, silent: boolean?): any?
	local state, char, _, root = affectState(p, attacker, silent)
	return if state then { Player = p, Char = char, Root = root, State = state } else nil
end
local function dummyTarget(d: any): any
	return { Dummy = d, Char = d.Model, Root = d.Root, State = "dummy" }
end
-- everyone the attacker may hit inside the sphere, nearest first. Walls are NOT checked: use kit.Sees.
kit.Targets = function(attacker: Player?, center: Vector3, radius: number): { any }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p ~= attacker then
			local _, _, root = getAlive(p)
			if root and (root.Position - center).Magnitude <= radius then
				local t = playerTarget(p, attacker, true)
				if t then
					table.insert(out, t)
				end
			end
		end
	end
	for _, d in dummiesNear(center, radius) do
		table.insert(out, dummyTarget(d))
	end
	table.sort(out, function(a, b)
		return (a.Root.Position - center).Magnitude < (b.Root.Position - center).Magnitude
	end)
	return out
end
-- the target a raycast hit belongs to (a car counts as its driver), nil for scenery and protected players
kit.TargetFromPart = function(part: Instance, attacker: Player?): any?
	local _, d = svc("DummyService", "FromPart", part)
	if d then
		return dummyTarget(d)
	end
	local p = playerFromPart(part)
	return if p and p ~= attacker then playerTarget(p, attacker) else nil
end
kit.Sees = function(from: Vector3, target: any): boolean
	if target.Player then
		return not wallBetween(from, target.Player)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local exclude: { Instance } = { target.Char, fx() }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	params.FilterDescendantsInstances = exclude
	return workspace:Raycast(from, target.Root.Position - from, params) == nil
end
-- The one way to hurt / knock a target. opts: { Damage?, Velocity?, Fling?, Seconds?, Power?, Weapon?, Unblockable?, Iframes? }
kit.Hit = function(target: any, attacker: Player?, opts: any): boolean
	local w = opts.Weapon
	local damage = opts.Damage or (w and w.Damage) or THIEF_DEFAULT_DAMAGE
	if target.Dummy then
		local velocity = opts.Velocity
		if not velocity then
			local _, _, root = nil, nil, nil
			if attacker then
				_, _, root = getAlive(attacker)
			end
			velocity = flingFrom(if root then root.Position else target.Root.Position, target.Root.Position, opts.Fling or 1)
		end
		return hitDummy(target.Dummy, attacker, damage, velocity, powerOf(opts, damage))
	end
	return knockCore(target.Player, attacker, damage, opts)
end
-- Damage without knocking over (light jabs). Players without loot only see the impact.
kit.Tap = function(target: any, attacker: Player?, opts: any): boolean
	local damage = opts.Damage or 10
	local power = powerOf(opts, damage)
	if target.Dummy then
		return hitDummy(target.Dummy, attacker, damage, nil, power)
	end
	if target.State == "thief" then
		return knockCore(target.Player, attacker, damage, opts)
	end
	if isBlocked(target.Player, attacker, opts) then
		return false
	end
	if opts.Velocity then
		push(target.Player, opts.Velocity)
	end
	fireHitConfirm(attacker, target.Root.Position, false, false, damage, power, target.Char)
	sendFx("Core", "Impact", attacker, { Char = target.Char, Pos = target.Root.Position, Power = power }, nil)
	return true
end
-- Holds a player in place (anchored) with a label over the head. Dummies: false.
kit.Pin = function(target: any, attacker: Player?, seconds: number, label: string, color: Color3): boolean
	local p = target.Player
	if not p then
		return false
	end
	local state, char, hum, root = affectState(p, attacker)
	if not state or not char or not hum or not root or isBlocked(p, attacker, {}) then
		return false
	end
	return pinPlayer(p, char, hum, root, "trap", seconds, label, color)
end
kit.Explode = function(position: Vector3, radius: number, attacker: Player?, damage: number?, opts: BlastOpts?)
	explodeCore(position, radius, attacker, damage, opts)
end
-- server-side model from Shared/Models/Weapons (projectiles, placed things), parented to the effects folder
kit.BuildModel = function(modelId: string, anchored: boolean, origin: CFrame): Model?
	local spec = weaponSpec(modelId)
	if not spec then
		return nil
	end
	local ok, model = pcall(buildSpecModel, spec, anchored, origin)
	if not ok then
		return nil
	end
	model.Parent = fx()
	return model
end

local function loadModules()
	local folder = script.Parent.Parent:FindFirstChild("Weapons")
	if not folder then
		return
	end
	for _, w in Config.WeaponList do
		local source = w.Module and folder:FindFirstChild(w.Module)
		if source and not modules[w.Module] then
			local ok, res = pcall(require, source)
			if ok and res.Init then
				ok, res = pcall(function()
					res.Init(kit)
					return res
				end)
			end
			if ok then
				modules[w.Module] = res
			else
				warn("[CombatService] weapon module " .. w.Module .. " failed: " .. tostring(res))
			end
		elseif w.Module and not source then
			warn("[CombatService] weapon module missing: " .. w.Module)
		end
	end
end

local function onWeaponAction(player: Player, weaponId: any, action: any, payload: any)
	if type(weaponId) ~= "string" or type(action) ~= "string" then
		return
	end
	local w = Config.Weapons[weaponId]
	local mod = w and w.Module and modules[w.Module]
	if not mod or not mod.OnAction then
		return
	end
	local now = os.clock()
	local budget = actionBudget[player]
	if not budget then
		budget = { Left = ACTION_RATE, At = now }
		actionBudget[player] = budget
	end
	budget.Left = math.min(ACTION_RATE, budget.Left + (now - budget.At) * ACTION_RATE)
	budget.At = now
	if budget.Left < 1 then
		return
	end
	budget.Left -= 1
	local char, hum, root = getAlive(player)
	if not char or not hum or not root or CombatService.IsKnocked(player) or char:GetAttribute("InDomainClash") or pins[player] then
		return
	end
	local tool = findEquippedTool(char, weaponId)
	if not tool then
		return
	end
	if not CombatService.OwnsWeapon(player, weaponId) then
		tool:Destroy()
		return
	end
	local ok, err = pcall(mod.OnAction, { Player = player, Weapon = w, Tool = tool, Char = char, Humanoid = hum, Root = root }, action, payload)
	if not ok then
		warn(("[CombatService] %s.%s failed: %s"):format(w.Module, action, tostring(err)))
	end
end

----------------------------------------------------------------------
-- buying
----------------------------------------------------------------------
local function onBuyWeapon(player: Player, weaponId: any)
	if type(weaponId) ~= "string" then
		return
	end
	local w = Config.Weapons[weaponId]
	if not w then
		return
	end
	if CombatService.OwnsWeapon(player, weaponId) then
		CombatService.GiveWeapon(player, weaponId)
		notify(player, "You already own " .. w.Name .. "!")
		return
	end
	if w.GamePass then
		notify(player, w.Name .. " comes with the " .. w.GamePass .. " game pass (Store).", Color3.fromRGB(255, 200, 60))
		return
	end
	local ok, data = svc("DataService", "Get", player)
	if not ok or not data then
		return
	end
	local needRebirths = w.RequiresRebirths or 0
	if (tonumber(data.Rebirths) or 0) < needRebirths then
		notify(player, w.Name .. " needs Rebirth " .. needRebirths .. "!", Color3.fromRGB(255, 90, 90))
		return
	end
	if w.RequiresArmory then
		local _, has = svc("PlotService", "HasBuildingKind", player, "Armory")
		if has ~= true then
			notify(player, "Build an Armory on your plot to buy " .. w.Name .. "!", Color3.fromRGB(255, 90, 90))
			return
		end
	end
	local price = w.Price or 0
	if price > 0 then
		local _, spent = svc("DataService", "SpendCash", player, price)
		if spent ~= true then
			notify(player, "Not enough cash for " .. w.Name .. " ($" .. Config.FormatNumber(price) .. ")", Color3.fromRGB(255, 90, 90))
			return
		end
	end
	data.Weapons = data.Weapons or {}
	data.Weapons[weaponId] = true
	CombatService.GiveWeapon(player, weaponId)
	svc("DataService", "Push", player)
	notify(player, "Bought " .. w.Name .. "!", Color3.fromRGB(90, 220, 90))
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(char)
		knockedUntil[player] = nil
		lastHit[player] = nil
		thiefHitAt[player] = nil
		staggers[player] = nil
		onCharacter(player, char)
	end)
	player.CharacterRemoving:Connect(function()
		releasePin(player)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

function CombatService:Init()
	fx()
	Remotes.Event("WeaponFire").OnServerEvent:Connect(onWeaponFire)
	Remotes.Event("WeaponAction").OnServerEvent:Connect(onWeaponAction)
	loadModules()
	Remotes.Event("BuyWeapon").OnServerEvent:Connect(onBuyWeapon)
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(p)
		cooldowns[p] = nil
		lastFire[p] = nil
		knockedUntil[p] = nil
		immuneUntil[p] = nil
		safeNoticeAt[p] = nil
		lastHit[p] = nil
		thiefHitAt[p] = nil
		releasePin(p)
		pinImmuneUntil[p] = nil
		staggers[p] = nil
		clearTraps(p)
		actionBudget[p] = nil
		kitCooldowns[p] = nil
		for name, mod in modules do
			if mod.OnLeave then
				local ok, err = pcall(mod.OnLeave, p)
				if not ok then
					warn("[CombatService] " .. name .. ".OnLeave failed: " .. tostring(err))
				end
			end
		end
	end)
end

function CombatService:Start()
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end

	local ms = Registry.MonetizationService
	if ms and ms.PassGranted and ms.PassGranted.Connect then
		ms.PassGranted:Connect(function(player: Player, key: string)
			for _, w in Config.WeaponList do
				if w.GamePass == key then
					CombatService.GiveWeapon(player, w.Id)
				end
			end
		end)
	end

	-- weapons can also be granted by other systems (e.g. data loaded after spawn)
	local ds = Registry.DataService
	if ds and ds.Loaded and ds.Loaded.Connect then
		ds.Loaded:Connect(function(player: Player)
			local _, data = svc("DataService", "Get", player)
			local refund = data and data.WeaponRefund
			if refund then -- weapons removed from the game, paid back by DataService.reconcile
				data.WeaponRefund = nil
				task.delay(8, notify, player, "💸 Old weapons were removed. You got $" .. Config.FormatNumber(refund) .. " back!", Color3.fromRGB(90, 220, 90))
			end
			if player.Character then
				CombatService.GiveWeapons(player)
			end
		end)
	end

	local map = workspace:WaitForChild("Map", 60)
	local folder = map and map:WaitForChild("Barrels", 30)
	if folder then
		for _, b in folder:GetChildren() do
			registerBarrel(b)
		end
		folder.ChildAdded:Connect(function(b)
			task.defer(registerBarrel, b)
		end)
	else
		warn("[CombatService] workspace.Map.Barrels not found; explosive barrels disabled")
	end
end

return CombatService
