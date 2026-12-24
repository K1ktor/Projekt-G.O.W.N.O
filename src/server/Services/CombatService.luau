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

local KNOCK_IMMUNITY = 3
local GLOBAL_FIRE_INTERVAL = 0.12 -- rate limit across all weapons
local COOLDOWN_TOLERANCE = 0.08 -- latency slack
local BARREL_RADIUS = 16
local BARREL_RESPAWN = 30
local BARREL_VEHICLE_SPEED = 30
local PROJECTILE_SPEED = 70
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
local DRONE_SPEED = 55
local DRONE_TURN = math.rad(240) -- per second
local DRONE_LIFETIME = 4
local DRONE_RETARGET = 0.25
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
local function turnToward(dir: Vector3, want: Vector3, maxRad: number): Vector3
	local dot = math.clamp(dir:Dot(want), -1, 1)
	if math.acos(dot) <= maxRad then
		return want
	end
	local side = want - dir * dot
	side = if side.Magnitude > 1e-3 then side.Unit else anyPerpendicular(dir)
	return (dir * math.cos(maxRad) + side * math.sin(maxRad)).Unit
end

-- Flat cone (look is a flat unit vector) with a height limit, so slopes and jumps don't matter.
local function inCone(delta: Vector3, look: Vector3, range: number, halfDeg: number): boolean
	if delta.Magnitude > range or math.abs(delta.Y) > range * 0.6 then
		return false
	end
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude < 0.5 then
		return true
	end
	return flat.Unit:Dot(look) >= math.cos(math.rad(halfDeg))
end

-- Closest point on the segment origin + dir * [0, len]; returns distance to it and the point.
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
local damageThief: (Player, Player?, Humanoid, BasePart, number?, number?) -> boolean

-- Selfie Stick: grip + long stick forward + phone clamp + phone with glowing screen
builders.selfie_stick = function(tool)
	local h = makeHandle(tool, Vector3.new(0.35, 0.35, 1.2), Color3.fromRGB(30, 30, 30), Enum.Material.SmoothPlastic, nil)
	newPart(tool, h, Vector3.new(0.16, 0.16, 3.6), Color3.fromRGB(200, 200, 210), CFrame.new(0, 0, -2.3), Enum.Material.Metal)
	newPart(tool, h, Vector3.new(0.7, 0.18, 0.25), Color3.fromRGB(40, 40, 40), CFrame.new(0, 0.05, -4.1))
	local phone = newPart(tool, h, Vector3.new(0.7, 1.25, 0.12), Color3.fromRGB(15, 15, 20), CFrame.new(0, 0.6, -4.15))
	phone.Name = "Phone"
	local screen = newPart(tool, h, Vector3.new(0.6, 1.1, 0.03), Color3.fromRGB(90, 200, 255), CFrame.new(0, 0.6, -4.07), Enum.Material.Neon)
	screen.Name = "Screen"
	local rec = newPart(tool, h, Vector3.new(0.12, 0.12, 0.03), Color3.fromRGB(255, 40, 40), CFrame.new(0.2, 1.05, -4.05), Enum.Material.Neon, Enum.PartType.Ball)
	rec.Name = "RecLight"
	tool.Grip = CFrame.new(0, 0, 0.2) * CFrame.Angles(math.rad(-20), 0, 0)
end

-- Ring Light Blaster: grip + body + barrel + neon ring at the muzzle
builders.ring_blaster = function(tool)
	local h = makeHandle(tool, Vector3.new(0.35, 1, 0.45), Color3.fromRGB(35, 35, 45))
	newPart(tool, h, Vector3.new(0.55, 0.6, 1.8), Color3.fromRGB(240, 240, 250), CFrame.new(0, 0.65, -0.6))
	newPart(tool, h, Vector3.new(0.3, 0.3, 1.2), Color3.fromRGB(60, 60, 70), CFrame.new(0, 0.7, -1.9) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, 0), Enum.Material.Metal)
	newPart(tool, h, Vector3.new(0.12, 0.3, 0.3), Color3.fromRGB(255, 120, 200), CFrame.new(0, 0.05, -0.35), Enum.Material.Neon) -- trigger glow
	local ringColor = Color3.fromRGB(255, 245, 200)
	local center = CFrame.new(0, 0.7, -2.55)
	local segments = 12
	local radius = 0.6
	for i = 1, segments do
		local a = (i / segments) * math.pi * 2
		local seg = newPart(tool, h, Vector3.new(0.34, 0.14, 0.14), ringColor, center * CFrame.Angles(0, 0, a) * CFrame.new(0, radius, 0), Enum.Material.Neon)
		seg.Name = "RingSeg"
	end
	local muzzle = newPart(tool, h, Vector3.new(0.2, 0.2, 0.2), ringColor, center, Enum.Material.Neon)
	muzzle.Name = "Muzzle"
	muzzle.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = ringColor
	light.Range = 8
	light.Brightness = 1.5
	light.Parent = muzzle
	tool.Grip = CFrame.new(0, -0.2, 0)
end

-- Viral Bomb: neon sphere grenade with cap, fuse and sparkles
builders.viral_bomb = function(tool)
	local h = makeHandle(tool, Vector3.new(1.2, 1.2, 1.2), Color3.fromRGB(255, 60, 160), Enum.Material.Neon, Enum.PartType.Ball)
	newPart(tool, h, Vector3.new(0.35, 0.5, 0.5), Color3.fromRGB(40, 40, 40), CFrame.new(0, 0.65, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.Material.Metal, Enum.PartType.Cylinder)
	newPart(tool, h, Vector3.new(0.5, 0.08, 0.08), Color3.fromRGB(230, 210, 150), CFrame.new(0, 1.05, 0) * CFrame.Angles(0, 0, math.rad(90)))
	local spark = newPart(tool, h, Vector3.new(0.18, 0.18, 0.18), Color3.fromRGB(255, 200, 60), CFrame.new(0, 1.32, 0), Enum.Material.Neon, Enum.PartType.Ball)
	spark.Name = "FuseSpark"
	local sp = Instance.new("Sparkles")
	sp.SparkleColor = Color3.fromRGB(255, 200, 60)
	sp.Parent = spark
	-- "play button" on the side
	newPart(tool, h, Vector3.new(0.05, 0.4, 0.4), Color3.fromRGB(255, 255, 255), CFrame.new(-0.6, 0, 0), Enum.Material.Neon)
	tool.Grip = CFrame.new(0, 0, 0)
end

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

local function fireHitConfirm(attacker: Player?, targetPos: Vector3, isKill: boolean, isThief: boolean, damage: number)
	if not attacker or attacker.Parent ~= Players then
		return
	end
	pcall(function()
		Remotes.Event("HitConfirm"):FireClient(attacker, targetPos, isKill, isThief, damage)
	end)
end

-- iframes: ignore a repeated hit from the same attacker within this many seconds (blast + barrel chain etc.)
damageThief = function(target: Player, attacker: Player?, hum: Humanoid, root: BasePart, damage: number?, iframes: number?): boolean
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
		fireHitConfirm(attacker, targetPos, isKill, true, dmg)
	end
	damageNumber(root, dmg)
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
			root.AssemblyLinearVelocity += dir * 18 + Vector3.new(0, 8, 0)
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
	-- no friendly fire inside a crew (CoopService)
	if attacker and attacker ~= target then
		local _, crew = svc("CoopService", "AreCrew", attacker, target)
		if crew == true then
			return nil
		end
	end
	-- thieves carrying loot don't get knocked: they take damage and can be killed
	if attacker ~= target then
		local _, carrying = svc("StealService", "IsCarrying", target)
		if carrying == true then
			return "thief", char, hum, root
		end
	end
	-- on the Viral Run track only the hater wave can stop you (ViralRunService), on the Cloud Climb, in Color Crunch and on the VIP yacht nobody can
	if char:GetAttribute("InViralRun") or char:GetAttribute("InCloudClimb") or char:GetAttribute("InColorCrunch") or char:GetAttribute("OnFerry") then
		return false
	end
	local now = os.clock()
	if (knockedUntil[target] or 0) > now or (immuneUntil[target] or 0) > now then
		return nil
	end
	-- base safety: inside your own plot you can't be hit by others, unless you're a thief carrying loot
	if attacker ~= target then
		local _, inPlot = svc("PlotService", "IsHome", target, root.Position)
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

type HitOpts = { Fling: number?, Iframes: number? }

local function knockCore(target: Player, attacker: Player?, damage: number?, opts: HitOpts?): boolean
	local state, char, hum, root = affectState(target, attacker)
	if not state or not char or not hum or not root then
		return false
	end
	if state == "thief" then
		return damageThief(target, attacker, hum, root, damage, opts and opts.Iframes)
	end
	local now = os.clock()
	local _, carrying = svc("StealService", "IsCarrying", target) -- only true here for a self-knock

	releasePin(target) -- a frozen/trapped player must be unanchored before the fling
	staggers[target] = nil
	local seconds = Config.Game.KnockdownSeconds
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

	-- ragdoll-ish: platform stand + small fling
	hum.PlatformStand = true
	pcall(function()
		root:SetNetworkOwner(nil)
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
	root.AssemblyLinearVelocity = dir * 38 * fling + Vector3.new(0, 32 * (1 + (fling - 1) * 0.4), 0)
	root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-4, 4), math.random(-8, 8))

	knockVisual(root)
	sfx(root.Position, "Hit", 1, 0.9)
	sfx(root.Position, "Bonk", 0.7, 0.8)
	pcall(function()
		Remotes.Event("Knocked"):FireClient(target, seconds)
	end)
	if attacker and attacker ~= target then
		notify(target, "You got knocked by " .. attacker.DisplayName .. "!", Color3.fromRGB(255, 90, 90))
		notify(attacker, "You knocked " .. target.DisplayName .. "!", Color3.fromRGB(255, 230, 60))
	end
	CombatService.PlayerKnocked:Fire(target, attacker)
	if attacker and attacker ~= target then
		fireHitConfirm(attacker, root.Position, hum.Health <= 0, false, damage or 0)
	end

	task.delay(seconds, function()
		if target.Character ~= char or hum.Health <= 0 or not root.Parent then
			return
		end
		char:SetAttribute("Knocked", nil)
		hum.PlatformStand = false
		root.AssemblyAngularVelocity = Vector3.zero
		root.AssemblyLinearVelocity = Vector3.zero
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
	local opts: HitOpts = { Fling = w.Fling, Iframes = if w.Auto then AUTO_HIT_IFRAMES else nil }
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
local function pinPlayer(target: Player, char: Model, hum: Humanoid, root: BasePart, kind: string, seconds: number): boolean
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
			table.insert(pin.Visuals, pinLabel(root, "CLICKBAITED!", Color3.fromRGB(255, 90, 90)))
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

type BlastOpts = { Fling: number?, Iframes: number?, NoWalls: boolean?, Particles: number? }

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

local function swingTool(tool: Tool, angle: number)
	local orig = tool.Grip
	tool.Grip = orig * CFrame.Angles(math.rad(angle), 0, 0)
	task.delay(0.18, function()
		if tool.Parent then
			tool.Grip = orig
		end
	end)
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

local function doMelee(player: Player, w: any, tool: Tool, root: BasePart, targetPos: Vector3)
	local flat = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
	local look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	swingTool(tool, if w.Id == "ban_hammer" then -80 else -60)
	sfx(root.Position, "Swing", 0.6, if w.Id == "ban_hammer" then 0.7 else 1.15)
	local range = w.Range + 1.5 -- small latency slack
	local area = w.Radius
	local hitAny = false

	for _, p in Players:GetPlayers() do
		if p ~= player then
			local tChar, tHum, r = getAlive(p)
			if r then
				local d = r.Position - root.Position
				local dist = d.Magnitude
				local hit = false
				if dist <= range then
					local fd = Vector3.new(d.X, 0, d.Z)
					if fd.Magnitude < 0.5 or fd.Unit:Dot(look) > 0.3 then
						hit = true
					end
				end
				if area and dist <= area then
					hit = true
				end
				if hit and w.Knock then
					if not hasMeleeLOS(player, root, tChar, tHum, r) then
						continue
					end
					if weaponHit(p, player, w, w.Damage) then
						hitAny = true
					end
				end
			end
		end
	end

	-- barrels in reach
	local folder = barrelsFolder()
	if folder then
		for _, b in folder:GetChildren() do
			if b.Name == "ExplosiveBarrel" and not b:GetAttribute("Exploded") then
				local d = barrelPosition(b) - root.Position
				local fd = Vector3.new(d.X, 0, d.Z)
				local inFront = fd.Magnitude < 0.5 or fd.Unit:Dot(look) > 0.3
				if (d.Magnitude <= range + 1.5 and inFront) or (area and d.Magnitude <= area) then
					explodeBarrel(b, player)
				end
			end
		end
	end

	if w.Id == "ban_hammer" then
		local ground = root.Position - Vector3.new(0, 2.8, 0) + look * 2
		shockwave(ground, w.Radius or 8, Color3.fromRGB(255, 50, 50))
	elseif hitAny then
		shockwave(root.Position + look * 3, 3, Color3.fromRGB(90, 200, 255))
	end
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

local SHOT_SOUND = { comment_spammer = "SpamShot", paparazzi_lens = "SniperShot" }

local function doRanged(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	dir = spreadDir(dir, w.Spread or 0, math.random(), math.random())
	local result = workspace:Raycast(origin, dir * w.Range, shotParams(char))
	local endPos = if result then result.Position else origin + dir * w.Range
	local start = muzzlePos(tool, origin)
	local color = if w.Auto then w.Color or Color3.fromRGB(255, 245, 200) else Color3.fromRGB(255, 245, 200)
	tracer(start, endPos, if w.Auto then 0.22 else 0.35, color, Color3.fromRGB(255, 120, 220), if w.Auto then 0.15 else 0.3)
	pop(start, 0.6, if w.Auto then 1.3 else 2.2, Color3.fromRGB(255, 255, 230), 0.2)
	pop(endPos, 0.8, if w.Auto then 1.6 else 3, Color3.fromRGB(255, 150, 230), 0.3)
	sfx(start, SHOT_SOUND[w.Id] or "Shot")

	if result then
		local victim = playerFromPart(result.Instance)
		if victim and victim ~= player and w.Knock then
			weaponHit(victim, player, w, w.Damage)
		end
		local b = getBarrel(result.Instance)
		if b then
			explodeBarrel(b, player)
		end
	end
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

local function doCone(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart
	local look = flatLook(root, targetPos)
	local range = w.Range + 1.5 -- small latency slack
	local half = w.ConeAngle or 35
	local start = muzzlePos(tool, root.Position + look * 2)
	-- sound waves: flat discs that grow along the cone
	for i = 1, 3 do
		task.delay((i - 1) * 0.07, function()
			local far = w.Range * i / 3
			local d = 2 * far * math.tan(math.rad(half)) * 0.8
			local face = CFrame.lookAt(start, start + look) * CFrame.Angles(0, math.rad(90), 0)
			local ring = fxPart({
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.3, 1.5, 1.5),
				CFrame = face,
				Color = w.Color or Color3.fromRGB(255, 120, 40),
				Transparency = 0.45,
			})
			tween(ring, 0.35, { Size = Vector3.new(0.3, d, d), CFrame = face + look * far, Transparency = 1 })
			Debris:AddItem(ring, 0.45)
		end)
	end
	sfx(start, "MegaphoneBlast")
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local tChar, tHum, r = getAlive(p)
			if r and inCone(r.Position - root.Position, look, range, half) and hasMeleeLOS(player, root, tChar, tHum, r) then
				weaponHit(p, player, w, w.Damage)
			end
		end
	end
	local folder = barrelsFolder()
	if folder then
		for _, b in folder:GetChildren() do
			if b.Name == "ExplosiveBarrel" and inCone(barrelPosition(b) - root.Position, look, range, half) then
				explodeBarrel(b, player)
			end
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

local function doRocket(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	local params = shotParams(char)
	local pos: Vector3 = origin
	local travelled = 0
	local visual, destroy = projectileVisual("drama_rocket_shell", CFrame.lookAt(pos, pos + dir), Vector3.new(0.8, 0.8, 2.4), w.Color or Color3.fromRGB(200, 40, 60))
	addTrail(visual, Color3.fromRGB(255, 150, 60))
	pop(muzzlePos(tool, origin), 0.8, 3.5, Color3.fromRGB(255, 170, 80), 0.25)
	sfx(origin, "RocketLaunch")
	addStepper(function(dt: number): boolean
		if player.Parent ~= Players then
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
	end, destroy)
end

-- Nearest player the owner may hit and the drone can see; thieves first.
local function pickDroneTarget(owner: Player, from: Vector3, range: number): Player?
	local found: { { Player: Player, Score: number } } = {}
	for _, p in Players:GetPlayers() do
		if p ~= owner then
			local _, _, root = getAlive(p)
			local dist = if root then (root.Position - from).Magnitude else math.huge
			if dist <= range then
				local state = affectState(p, owner, true)
				if state then
					table.insert(found, { Player = p, Score = dist - (if state == "thief" then 1e5 else 0) })
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return a.Score < b.Score
	end)
	for i = 1, math.min(#found, 4) do
		if not wallBetween(from, found[i].Player) then
			return found[i].Player
		end
	end
	return nil
end

local function launchDrone(player: Player, w: any, char: Model, dir: Vector3)
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local params = shotParams(char)
	local pos: Vector3 = head.Position
	local born = os.clock()
	local nextPick = born
	local target: Player? = nil
	local visual, destroy = projectileVisual("bot_swarm_drone", CFrame.lookAt(pos, pos + dir), Vector3.new(1.1, 0.7, 1.1), w.Color or Color3.fromRGB(120, 255, 90))
	addTrail(visual, w.Color or Color3.fromRGB(120, 255, 90))
	sfx(pos, "DroneLaunch")
	-- each drone explodes once, so two of them hitting the same thief together both count
	local blast: BlastOpts = { Fling = w.Fling, Iframes = 0, NoWalls = true, Particles = 18 }
	addStepper(function(dt: number): boolean
		if player.Parent ~= Players then
			return false
		end
		local now = os.clock()
		if now - born > DRONE_LIFETIME then
			pop(pos, 0.8, 2, Color3.fromRGB(200, 200, 200), 0.25)
			return false
		end
		if now >= nextPick then
			nextPick = now + DRONE_RETARGET
			target = pickDroneTarget(player, pos, w.Range)
		end
		local tRoot: BasePart? = nil
		if target then
			local _, _, r = getAlive(target)
			tRoot = r
		end
		if tRoot then
			local want = tRoot.Position - pos
			if want.Magnitude <= math.max(2.5, DRONE_SPEED * dt) and target and not wallBetween(pos, target) then
				explodeCore(pos, w.Radius or 5, player, w.Damage, blast)
				return false
			end
			if want.Magnitude > 0.1 then
				dir = turnToward(dir, want.Unit, DRONE_TURN * dt)
			end
		end
		local move = dir * DRONE_SPEED * dt
		local result = if move.Magnitude > 0 then workspace:Raycast(pos, move, params) else nil
		if result then
			local b = getBarrel(result.Instance)
			if b then
				explodeBarrel(b, player)
			end
			explodeCore(result.Position - dir * 0.4, w.Radius or 5, player, w.Damage, blast)
			return false
		end
		pos += move
		visual.CFrame = CFrame.lookAt(pos, pos + dir)
		return true
	end, destroy)
end

local function doHoming(player: Player, w: any, _tool: Tool, char: Model, targetPos: Vector3)
	local origin, dir = aimFrom(char, targetPos)
	if not origin then
		return
	end
	for i = 1, w.Pellets or 4 do
		task.delay((i - 1) * 0.15, function()
			local alive = getAlive(player)
			if alive == char and not CombatService.IsKnocked(player) and not char:GetAttribute("InDomainClash") then
				-- always take off slightly upwards, or half of the swarm would dive into the ground
				local d = spreadDir(dir, 25, math.random(), math.random())
				launchDrone(player, w, char, Vector3.new(d.X, math.max(d.Y, 0.15), d.Z).Unit)
			end
		end)
	end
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
	Ranged = doRanged,
	Shotgun = doShotgun,
	Freeze = doFreeze,
	Cone = doCone,
	Rocket = doRocket,
	Homing = doHoming,
	Beam = doBeam,
}

local function doExplosive(player: Player, w: any, char: Model, root: BasePart, targetPos: Vector3)
	local head = char:FindFirstChild("Head") :: BasePart?
	local start = (if head then head.Position else root.Position) + root.CFrame.LookVector * 1.5 + Vector3.new(0, 0.5, 0)
	local delta = targetPos - start
	if delta.Magnitude > w.Range then
		targetPos = start + delta.Unit * w.Range
	end
	local dist = (targetPos - start).Magnitude
	local flight = math.clamp(dist / PROJECTILE_SPEED, 0.35, 1.4)
	local arcHeight = math.clamp(dist * 0.3, 3, 20)

	local bomb = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.3, 1.3, 1.3),
		Color = Color3.fromRGB(255, 60, 160),
		Position = start,
	})
	local sp = Instance.new("Sparkles")
	sp.SparkleColor = Color3.fromRGB(255, 200, 60)
	sp.Parent = bomb
	local trailA0 = Instance.new("Attachment")
	trailA0.Position = Vector3.new(0, 0.4, 0)
	trailA0.Parent = bomb
	local trailA1 = Instance.new("Attachment")
	trailA1.Position = Vector3.new(0, -0.4, 0)
	trailA1.Parent = bomb
	local trail = Instance.new("Trail")
	trail.Attachment0 = trailA0
	trail.Attachment1 = trailA1
	trail.Lifetime = 0.3
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 120, 220), Color3.fromRGB(255, 220, 120))
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = bomb

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, fx() }

	local t0 = os.clock()
	local prev = start
	local conn: RBXScriptConnection
	local done = false
	local function finish(pos: Vector3, hitInst: Instance?)
		if done then
			return
		end
		done = true
		conn:Disconnect()
		bomb:Destroy()
		if hitInst then
			local b = getBarrel(hitInst)
			if b then
				explodeBarrel(b, player)
			end
		end
		explodeCore(pos, w.Radius or 14, player, w.Damage, { Fling = w.Fling })
	end
	conn = RunService.Heartbeat:Connect(function()
		local a = math.clamp((os.clock() - t0) / flight, 0, 1)
		local pos = start:Lerp(targetPos, a) + Vector3.new(0, math.sin(a * math.pi) * arcHeight, 0)
		local seg = pos - prev
		if seg.Magnitude > 0.01 then
			local r = workspace:Raycast(prev, seg, params)
			if r then
				finish(r.Position, r.Instance)
				return
			end
		end
		bomb.CFrame = CFrame.new(pos) * CFrame.Angles(a * 10, a * 6, 0)
		prev = pos
		if a >= 1 then
			finish(pos, nil)
		end
	end)
end

local function onWeaponFire(player: Player, weaponId: any, targetPos: any)
	if type(weaponId) ~= "string" or typeof(targetPos) ~= "Vector3" or not isFiniteVector(targetPos) then
		return
	end
	local w = Config.Weapons[weaponId]
	if not w then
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

	if w.Type == "Melee" then
		doMelee(player, w, tool, root, targetPos)
	elseif w.Type == "Explosive" then
		doExplosive(player, w, char, root, targetPos)
	elseif w.Type == "Trap" then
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
