-- CombatService (agent G): weapons as Tools, WeaponFire validation, knockdowns, explosive barrels.
-- Public API (dot-call; colon-call also accepted):
--   CombatService.Knock(player, attacker?, damage?) -> boolean
--       Non-thieves: knocked down (fling, 2.5s). Thieves carrying loot: take `damage` HP
--       (default THIEF_DEFAULT_DAMAGE) and can die. Returns true if the hit landed.
--   CombatService.GetLastAttacker(player) -> Player?   (who hit them in the last KILL_CREDIT_WINDOW s)
--   CombatService.PlayerKilled : Signal(victim, killer?, wasCarrying)  (any character death)
--   CombatService.IsKnocked(player) -> boolean
--   CombatService.OwnsWeapon(player, weaponId) -> boolean
--   CombatService.GiveWeapons(player) ; CombatService.GiveWeapon(player, weaponId)
--   CombatService.Explode(position, radius, attacker?)
--   CombatService.PlayerKnocked : Signal(player, attacker?)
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

local cooldowns: { [Player]: { [string]: number } } = {}
local lastFire: { [Player]: number } = {}
local knockedUntil: { [Player]: number } = {}
local immuneUntil: { [Player]: number } = {}
local safeNoticeAt: { [Player]: number } = {}
local lastHit: { [Player]: { By: Player, At: number } } = {}
local thiefHitAt: { [Player]: number } = {}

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
local damageThief: (Player, Player?, Humanoid, BasePart, number?) -> boolean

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
		makeHandle(tool, Vector3.new(0.5, 0.5, 2), Color3.fromRGB(200, 200, 200))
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

damageThief = function(target: Player, attacker: Player?, hum: Humanoid, root: BasePart, damage: number?): boolean
	local now = os.clock()
	if (thiefHitAt[target] or 0) > now then
		return false
	end
	thiefHitAt[target] = now + THIEF_HIT_IFRAMES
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
	if not hum.SeatPart then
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
	local char, hum, root = getAlive(target)
	if not char or not hum or not root then
		return false
	end
	-- frozen in a Domain Clash (DomainClashService): untouchable until it ends
	if char:GetAttribute("InDomainClash") then
		return false
	end
	-- on the Viral Run track only the hater wave can stop you (ViralRunService)
	if char:GetAttribute("InViralRun") then
		return false
	end
	local now = os.clock()
	local _, carrying = svc("StealService", "IsCarrying", target)
	carrying = carrying == true

	-- thieves carrying loot don't get knocked: they take damage and can be killed
	if carrying and attacker ~= target then
		return damageThief(target, attacker, hum, root, damage)
	end

	if (knockedUntil[target] or 0) > now or (immuneUntil[target] or 0) > now then
		return false
	end

	-- base safety: inside your own plot you can't be knocked by others, unless you're a thief carrying loot
	if attacker ~= target and not carrying then
		local _, inPlot = svc("PlotService", "IsInPlot", target, root.Position)
		if inPlot == true then
			if attacker and (safeNoticeAt[attacker] or 0) < now then
				safeNoticeAt[attacker] = now + 2.5
				notify(attacker, "🛡️ " .. target.DisplayName .. " is safe inside their base!", Color3.fromRGB(120, 200, 255))
			end
			return false
		end
	end

	local seconds = Config.Game.KnockdownSeconds
	knockedUntil[target] = now + seconds
	immuneUntil[target] = now + seconds + KNOCK_IMMUNITY
	char:SetAttribute("Knocked", true)

	if carrying then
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
	root.AssemblyLinearVelocity = dir * 38 + Vector3.new(0, 32, 0)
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

-- Explosion visual + knock radius + barrel chain
function CombatService.Explode(...: any)
	local position, radius, attacker, damage = stripSelf(...)
	radius = radius or 14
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
	pe:Emit(60)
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
				CombatService.Knock(p, attacker, damage)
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

local function seatVehicleModel(hum: Humanoid?): Instance?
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
					if CombatService.Knock(p, player, w.Damage) then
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

local function doRanged(player: Player, w: any, tool: Tool, char: Model, targetPos: Vector3)
	local head = char:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local origin = head.Position
	local dir = targetPos - origin
	if dir.Magnitude < 0.1 then
		return
	end
	dir = dir.Unit * w.Range
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, fx() }
	local result = workspace:Raycast(origin, dir, params)
	local endPos = if result then result.Position else origin + dir

	-- visual from muzzle
	local muzzle = tool:FindFirstChild("Muzzle") :: BasePart?
	local start = if muzzle then muzzle.Position else origin
	local len = (endPos - start).Magnitude
	if len > 0.1 then
		local beam = fxPart({
			Size = Vector3.new(0.35, 0.35, len),
			CFrame = CFrame.lookAt(start, endPos) * CFrame.new(0, 0, -len / 2),
			Color = Color3.fromRGB(255, 245, 200),
			Transparency = 0,
		})
		tween(beam, 0.3, { Size = Vector3.new(0.05, 0.05, len), Transparency = 1, Color = Color3.fromRGB(255, 120, 220) })
		Debris:AddItem(beam, 0.4)
	end
	local flash = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.6, 0.6, 0.6),
		Position = start,
		Color = Color3.fromRGB(255, 255, 230),
	})
	tween(flash, 0.2, { Size = Vector3.new(2.2, 2.2, 2.2), Transparency = 1 })
	Debris:AddItem(flash, 0.3)
	sfx(start, "Shot", 0.6, 1.6)
	local impact = fxPart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.8, 0.8, 0.8),
		Position = endPos,
		Color = Color3.fromRGB(255, 150, 230),
	})
	tween(impact, 0.3, { Size = Vector3.new(3, 3, 3), Transparency = 1 })
	Debris:AddItem(impact, 0.4)

	if result then
		local victim = playerFromPart(result.Instance)
		if victim and victim ~= player and w.Knock then
			CombatService.Knock(victim, player, w.Damage)
		end
		local b = getBarrel(result.Instance)
		if b then
			explodeBarrel(b, player)
		end
	end
end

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
		CombatService.Explode(pos, w.Radius or 14, player, w.Damage)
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
	if now - (cds[weaponId] or 0) < (w.Cooldown or 1) - COOLDOWN_TOLERANCE then
		return
	end
	local char, _, root = getAlive(player)
	if not char or not root then
		return
	end
	if CombatService.IsKnocked(player) then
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
	cds[weaponId] = now

	if w.Type == "Melee" then
		doMelee(player, w, tool, root, targetPos)
	elseif w.Type == "Ranged" then
		doRanged(player, w, tool, char, targetPos)
	elseif w.Type == "Explosive" then
		doExplosive(player, w, char, root, targetPos)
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
		onCharacter(player, char)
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
