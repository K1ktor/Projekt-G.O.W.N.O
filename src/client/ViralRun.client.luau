-- ViralRun.client: everything the player sees on the Viral Run track (ViralRunService referees it).
--   * Hater wave: a crowd drawn locally from the wave's start time (ReplicatedStorage.ViralRunState),
--     so it moves smoothly without network traffic. Your own wave is solid, other runners' waves are ghosts.
--   * Hazards (hammers, rolling comments, spinning bars, crushers, lasers, clickbait doors, sliding blocks):
--     built locally near the camera from ViralRunPlan, posed from server time, so everybody sees the same.
--     Being hit is decided here for the own runner: knocked back and slowed for a moment.
--   * Companions: picked loot runs beside its runner (templates arrive as children of the runner's
--     Configuration, so they never stream out).
--   * Level doors are made solid locally for players below the stage's Fame level.
--   * WalkSpeed during a run (server attribute ViralRunSpeed) with mud, boost and stun applied on top.
--   * Windows: entry gate (fee, boosts), run summary, occasional Robux offer (never during a run).
--   * HUD: stage name, distance bar (you vs haters), loot slots, SAFE / CAUGHT moments.
-- Follows Settings "Effects" (local attribute FxQuality): Low/Off = a smaller crowd, no camera shake.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Plan = require(Shared:WaitForChild("ViralRunPlan"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local V = Config.ViralRun
local localPlayer = Players.LocalPlayer
local stateFolder = ReplicatedStorage:WaitForChild("ViralRunState", 120)
if not stateFolder then
	return
end
while typeof(stateFolder:GetAttribute("Origin")) ~= "CFrame" do
	stateFolder:GetAttributeChangedSignal("Origin"):Wait()
end
local origin = stateFolder:GetAttribute("Origin") :: CFrame

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local RED = Color3.fromRGB(255, 60, 80)
local GREEN = Color3.fromRGB(80, 255, 140)
local GOLD = Color3.fromRGB(255, 215, 60)
local PINK = Color3.fromRGB(255, 0, 140)
local DARK = Color3.fromRGB(24, 18, 42)
local DRAW_DIST = 520
local TRACK_Y = 0.4 -- top of the track floor above the origin

local function lowFx(): boolean
	local q = localPlayer:GetAttribute("FxQuality")
	return q == "Off" or q == "Low"
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function myRoot(): (BasePart?, Humanoid?)
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and hum and hum.Health > 0 then
		return root, hum
	end
	return nil, nil
end

----------------------------------------------------------------------
-- Hater crowd
----------------------------------------------------------------------
type Figure = { Parts: { BasePart }, Offsets: { CFrame }, X: number, Back: number, Phase: number }
type Wave = { Conf: Instance, Mine: boolean, Folder: Folder, Figures: { Figure }, Fog: BasePart, Hidden: boolean }

local waves: { [Instance]: Wave } = {}
local HOODIES = { Color3.fromRGB(150, 20, 45), Color3.fromRGB(70, 25, 95), Color3.fromRGB(35, 35, 50), Color3.fromRGB(190, 45, 30) }
local SIGNS = { "L", "MID", "RATIO", "CRINGE", "FLOP", "BOOO", "WHO?", "FAKE" }
local fxFolder = Instance.new("Folder")
fxFolder.Name = "ViralRunFX"
fxFolder.Parent = workspace

local function part(parent: Instance, size: Vector3, color: Color3, transparency: number, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	p.Transparency = transparency
	p.Size = size
	p.CFrame = CFrame.new(0, -500, 0)
	p.Parent = parent
	return p
end

-- blocky angry figure looking towards +Z (the running direction), feet at y = 0
local function figure(parent: Instance, x: number, back: number, idx: number, ghostT: number): Figure
	local f: Figure = { Parts = {}, Offsets = {}, X = x, Back = back, Phase = idx * 1.37 }
	local hoodie = HOODIES[idx % #HOODIES + 1]
	local function add(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
		local p = part(parent, size, color, ghostT, material)
		table.insert(f.Parts, p)
		table.insert(f.Offsets, offset)
		return p
	end
	add(Vector3.new(2.6, 2.4, 1.6), CFrame.new(0, 1.2, 0), Color3.fromRGB(30, 30, 42)) -- legs
	add(Vector3.new(3.6, 3.4, 2), CFrame.new(0, 4.1, 0), hoodie)
	add(Vector3.new(2.4, 2.2, 2.2), CFrame.new(0, 6.9, 0), hoodie:Lerp(BLACK, 0.45)) -- hood
	add(Vector3.new(1.9, 0.45, 0.3), CFrame.new(0, 7.1, 1.05), Color3.fromRGB(255, 40, 40), Enum.Material.Neon) -- eyes
	add(Vector3.new(1, 3.4, 1), CFrame.new(-2.2, 5.6, 1) * CFrame.Angles(math.rad(35), 0, math.rad(15)), hoodie) -- arms up
	add(Vector3.new(1, 3.4, 1), CFrame.new(2.2, 5.6, 1) * CFrame.Angles(math.rad(35), 0, math.rad(-15)), hoodie)
	if idx % 2 == 0 and ghostT < 0.3 then
		local sign = add(Vector3.new(5, 2.8, 0.3), CFrame.new(0, 11, 0.4), WHITE)
		add(Vector3.new(0.4, 3.6, 0.4), CFrame.new(0, 8.4, 0.2), Color3.fromRGB(120, 80, 50))
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Back -- +Z, towards the runner
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 24
		sg.LightInfluence = 0
		sg.MaxDistance = 150
		sg.Parent = sign
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.LuckiestGuy
		t.TextScaled = true
		t.TextColor3 = RED
		t.Text = SIGNS[(idx // 2) % #SIGNS + 1]
		t.Parent = sg
	end
	return f
end

local function buildWave(conf: Instance)
	if waves[conf] then
		return
	end
	local mine = conf:GetAttribute("UserId") == localPlayer.UserId
	local folder = Instance.new("Folder")
	folder.Name = "HaterWave"
	folder.Parent = fxFolder
	local w: Wave = {
		Conf = conf, Mine = mine, Folder = folder, Figures = {}, Hidden = true,
		Fog = part(folder, Vector3.new(Plan.HalfWidth * 2, 18, 5), RED, if mine then 0.3 else 0.8, Enum.Material.ForceField),
	}
	local count = if not mine then 4 elseif lowFx() then 8 else 15
	local perRow = if mine then math.ceil(count / 2) else count
	for k = 0, count - 1 do
		local col, row = k % perRow, k // perRow
		local width = Plan.HalfWidth * 2 - 8
		local x = -width / 2 + width * (col + 0.5) / perRow + row * 3
		table.insert(w.Figures, figure(folder, x, row * 6 + (col % 2) * 1.5, k + 1, if mine then 0 else 0.72))
	end
	waves[conf] = w
end

local function removeWave(conf: Instance)
	local w = waves[conf]
	if w then
		waves[conf] = nil
		w.Folder:Destroy()
	end
end

for _, c in stateFolder:GetChildren() do
	buildWave(c)
end
stateFolder.ChildAdded:Connect(buildWave)
stateFolder.ChildRemoved:Connect(removeWave)

local moveParts: { BasePart } = {}
local moveCFs: { CFrame } = {}

-- front of a wave right now; during the head start the crowd drops from the sky onto its start spot
local function waveFront(conf: Instance, t: number): (number, number)
	local stage = tonumber(conf:GetAttribute("Stage")) or 1
	local t0 = tonumber(conf:GetAttribute("T0")) or t
	local s = Plan.WaveAt(stage, t0, t, tonumber(conf:GetAttribute("Wave")))
	if s then
		return s, 0
	end
	local left = V.Stages[stage].HeadStart - (t - t0)
	return Plan.StageStart(stage) - Plan.WaveBack, math.max(0, left) * 28
end

local function drawWaves(t: number)
	local cam = workspace.CurrentCamera
	local camS = if cam then origin:PointToObjectSpace(cam.CFrame.Position).Z else 0
	for conf, w in waves do
		local front, drop = waveFront(conf, t)
		if math.abs(front - camS) > DRAW_DIST then
			if not w.Hidden then
				w.Hidden = true
				w.Folder.Parent = nil
			end
			continue
		end
		if w.Hidden then
			w.Hidden = false
			w.Folder.Parent = fxFolder
		end
		for _, f in w.Figures do
			local hop = math.abs(math.sin(t * 9 + f.Phase)) * 1.3
			local sway = math.sin(t * 9 + f.Phase) * 0.12
			local base = origin * CFrame.new(f.X, 0.4 + hop + drop, front - 1 - f.Back) * CFrame.Angles(0.12, 0, sway)
			for k, p in f.Parts do
				table.insert(moveParts, p)
				table.insert(moveCFs, base * f.Offsets[k])
			end
		end
		table.insert(moveParts, w.Fog)
		table.insert(moveCFs, origin * CFrame.new(0, 9 + drop, front - 12))
	end
end

----------------------------------------------------------------------
-- Hazards
----------------------------------------------------------------------
type Live = { H: any, Folder: Folder, Update: (t: number, near: boolean) -> () }
local live: { [any]: Live } = {}

local function put(p: BasePart, cf: CFrame)
	table.insert(moveParts, p)
	table.insert(moveCFs, origin * cf)
end

local function sign(p: BasePart, face: Enum.NormalId, str: string, color: Color3)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 16
	sg.LightInfluence = 0
	sg.MaxDistance = 260
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(0.94, 0.9)
	t.Position = UDim2.fromScale(0.03, 0.05)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.LuckiestGuy
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = str
	t.Parent = sg
end

local STEEL = Color3.fromRGB(70, 66, 96)
local COMMENTS = { "L + RATIO", "CRINGE!", "WHO ASKED?", "FAKE!!!", "SKILL ISSUE", "MID" }
local BAITS = { "YOU WON'T\nBELIEVE THIS", "#1 TRICK", "GONE WRONG", "FREE LOOT?!", "NOT\nCLICKBAIT", "OMG!!!", "24H\nCHALLENGE", "SHOCKING\nTRUTH" }

local builders: { [string]: (h: any, f: Folder) -> (number, boolean) -> () } = {}

function builders.Mover(h, f)
	local p = part(f, Vector3.new(h.W, h.H, h.L), RED, 0)
	sign(p, Enum.NormalId.Front, "BAN", WHITE)
	return function(t)
		put(p, CFrame.new(Plan.MoverX(h, t), TRACK_Y + h.H / 2, h.S))
	end
end

function builders.Hammer(h, f)
	local head = part(f, Vector3.new(h.W, h.H, h.L), Color3.fromRGB(235, 40, 60), 0)
	sign(head, Enum.NormalId.Front, "BAN", WHITE)
	local band = part(f, Vector3.new(h.W + 0.5, 1, h.L + 0.5), GOLD, 0, Enum.Material.Neon)
	local handle = part(f, Vector3.new(1.4, Plan.HammerArm, 1.4), Color3.fromRGB(150, 100, 60), 0)
	local beam = part(f, Vector3.new(32, 1.6, 1.6), STEEL, 0, Enum.Material.Metal)
	local pivotY = TRACK_Y + Plan.HammerPivot
	local still = false
	return function(t)
		local cf = CFrame.new(h.X, pivotY, h.S) * CFrame.Angles(0, 0, Plan.HammerAngle(h, t))
		put(head, cf * CFrame.new(0, -Plan.HammerArm, 0))
		put(band, cf * CFrame.new(0, -Plan.HammerArm - h.H / 2 + 1, 0))
		put(handle, cf * CFrame.new(0, -Plan.HammerArm / 2 + 2, 0))
		if not still then
			still = true
			put(beam, CFrame.new(h.X, pivotY + 1, h.S))
		end
	end
end

function builders.Spinner(h, f)
	local bar = part(f, Vector3.new(h.W, 1, h.L), RED, 0, Enum.Material.Neon)
	local glow = part(f, Vector3.new(h.W, 0.4, h.L + 0.8), WHITE, 0.4, Enum.Material.Neon)
	return function(t)
		-- the test in Plan.Hit measures the angle from +X towards +S
		local cf = CFrame.new(h.X, TRACK_Y + 1.7, h.S) * CFrame.Angles(0, -Plan.SpinnerAngle(h, t), 0)
		put(bar, cf)
		put(glow, cf)
	end
end

function builders.Roller(h, f)
	local r = h.W / 2
	local ball = part(f, Vector3.new(h.W, h.W, h.W), Color3.fromRGB(255, 110, 50), 0)
	ball.Shape = Enum.PartType.Ball
	-- a comment bubble riding in front of the ball, always readable
	local tag = part(f, Vector3.new(12, 4, 0.4), WHITE, 0)
	sign(tag, Enum.NormalId.Front, COMMENTS[math.floor(math.abs(h.X) + h.S) % #COMMENTS + 1], RED)
	return function(t)
		local s = Plan.RollerS(h, t)
		put(ball, CFrame.new(h.X, TRACK_Y + r, s) * CFrame.Angles(-s / r, 0, 0))
		put(tag, CFrame.new(h.X, TRACK_Y + h.W + 3, s))
	end
end

local lastSlam = 0
function builders.Crusher(h, f)
	local block = part(f, Vector3.new(h.W, h.H, h.L), Color3.fromRGB(90, 70, 200), 0)
	sign(block, Enum.NormalId.Front, "DISLIKE", WHITE)
	local under = part(f, Vector3.new(h.W, 0.4, h.L), RED, 0, Enum.Material.Neon)
	local shadow = part(f, Vector3.new(h.W, 0.1, h.L), RED, 0.6, Enum.Material.Neon)
	put(shadow, CFrame.new(h.X, TRACK_Y + 0.08, h.S))
	local wasDown = false
	return function(t, near)
		local y, warnNow = Plan.CrusherY(h, t)
		local shake = if warnNow then math.sin(t * 70) * 0.35 else 0
		put(block, CFrame.new(h.X + shake, TRACK_Y + y + h.H / 2 + 0.2, h.S))
		put(under, CFrame.new(h.X + shake, TRACK_Y + y + 0.2, h.S))
		shadow.Transparency = if warnNow then 0.15 else 0.7
		local down = y <= 0.01
		if down and not wasDown and near and t > lastSlam + 0.12 then
			lastSlam = t
			Sounds.PlayAt("HeavyHit", (origin * CFrame.new(h.X, 1, h.S)).Position, { Volume = 0.4, MaxDistance = 90 })
		end
		wasDown = down
	end
end

function builders.Laser(h, f)
	local bars = {}
	for k = 1, 3 do
		bars[k] = part(f, Vector3.new(h.W, 0.5, 0.5), RED, 1, Enum.Material.Neon)
		put(bars[k], CFrame.new(h.X, TRACK_Y + k * 3 - 1.4, h.S))
	end
	for _, sx in { -1, 1 } do
		local post = part(f, Vector3.new(1.2, h.H, 1.2), STEEL, 0, Enum.Material.Metal)
		put(post, CFrame.new(h.X + sx * (h.W / 2 - 0.6), TRACK_Y + h.H / 2, h.S))
	end
	local plate = part(f, Vector3.new(16, 3, 0.4), DARK, 0)
	put(plate, CFrame.new(h.X, TRACK_Y + h.H + 1.5, h.S))
	sign(plate, Enum.NormalId.Front, "COPYRIGHT STRIKE", RED)
	local last = -1
	return function(t)
		local st = Plan.LaserState(h, t)
		if st ~= last then
			last = st
			for _, b in bars do
				b.Transparency = if st == 2 then 0 elseif st == 1 then 0.75 else 1
			end
		end
	end
end

function builders.Door(h, f)
	local color = Color3.fromHSV((h.Index / h.Count + h.S * 0.013) % 1, 0.65, 0.95)
	local door = part(f, Vector3.new(h.W - 1.6, h.H, 1), color, 0)
	sign(door, Enum.NormalId.Front, BAITS[(h.Index + math.floor(h.S)) % #BAITS + 1], WHITE)
	local post = part(f, Vector3.new(1.6, h.H + 2, 2), STEEL, 0, Enum.Material.Metal)
	put(post, CFrame.new(h.X + h.W / 2, TRACK_Y + h.H / 2 + 1, h.S))
	return function(t, near)
		local open = Plan.DoorOpen(h, t)
		local shake = if open then 0 else math.sin(t * 38 + h.Index) * 0.45
		put(door, CFrame.new(h.X + shake, TRACK_Y + h.H / 2, h.S) * CFrame.Angles(0, 0, shake * 0.06))
		-- the real door gives way when you reach it
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local d = if near and open and root then (root.Position - door.Position).Magnitude else 99
		door.Transparency = if d < 13 then 0.8 else 0
	end
end

local liveAt = 0
local function drawHazards(t: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local rel = origin:PointToObjectSpace(cam.CFrame.Position)
	local far = if lowFx() then 260 else 420
	if t >= liveAt then -- which rows exist is checked twice a second
		liveAt = t + 0.5
		local onIsland = math.abs(rel.X) < 400 and rel.Z > -far and rel.Z < Plan.Length + far
		for h, l in live do
			if not onIsland or math.abs(h.S - rel.Z) > far + 60 then
				l.Folder:Destroy()
				live[h] = nil
			end
		end
		if onIsland then
			local i = Plan.Locate(rel.Z)
			for k = math.max(1, i - 1), math.min(Plan.Count, i + 1) do
				for _, h in Plan.Hazards[k] do
					if not live[h] and math.abs(h.S - rel.Z) < far then
						local f = Instance.new("Folder")
						f.Name = h.Kind
						f.Parent = fxFolder
						live[h] = { H = h, Folder = f, Update = builders[h.Kind](h, f) }
					end
				end
			end
		end
	end
	for h, l in live do
		l.Update(t, math.abs(h.S - rel.Z) < 120)
	end
end

----------------------------------------------------------------------
-- Companions: loot running beside its runner
----------------------------------------------------------------------
type Companion = { Conf: Instance, Model: Model, Slot: number, CF: CFrame? }
local companions: { [Instance]: Companion } = {}
local stash: { [number]: Model } = {} -- my items of the last run, for the summary window

local function addCompanion(conf: Instance, template: Instance)
	if not template:IsA("Model") or companions[template] then
		return
	end
	task.delay(0.1, function() -- the model's parts arrive together with it, but be safe
		if template.Parent ~= conf or companions[template] then
			return
		end
		local slot = tonumber(template:GetAttribute("Slot")) or 1
		local m = template:Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.CastShadow = false
			end
		end
		m.Parent = fxFolder
		companions[template] = { Conf = conf, Model = m, Slot = slot }
		if conf:GetAttribute("UserId") == localPlayer.UserId then
			stash[slot] = template:Clone()
		end
	end)
end

local function dropCompanion(template: Instance)
	local c = companions[template]
	if c then
		companions[template] = nil
		c.Model:Destroy()
	end
end

local function watchRunner(conf: Instance)
	conf.ChildAdded:Connect(function(m)
		addCompanion(conf, m)
	end)
	conf.ChildRemoved:Connect(dropCompanion)
	for _, m in conf:GetChildren() do
		addCompanion(conf, m)
	end
end
for _, c in stateFolder:GetChildren() do
	watchRunner(c)
end
stateFolder.ChildAdded:Connect(watchRunner)
stateFolder.ChildRemoved:Connect(function(conf)
	for template, c in companions do
		if c.Conf == conf then
			dropCompanion(template)
		end
	end
end)

local function drawCompanions(t: number, dt: number)
	local cam = workspace.CurrentCamera
	local order: { [Instance]: { Companion } } = {}
	for _, c in companions do
		order[c.Conf] = order[c.Conf] or {}
		table.insert(order[c.Conf], c)
	end
	for conf, list in order do
		local owner = Players:GetPlayerByUserId(tonumber(conf:GetAttribute("UserId")) or 0)
		local char = owner and owner.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") or (cam and (cam.CFrame.Position - root.Position).Magnitude > 350) then
			continue
		end
		table.sort(list, function(a, b)
			return a.Slot < b.Slot
		end)
		local rel = origin:PointToObjectSpace(root.Position)
		local speed = root.AssemblyLinearVelocity.Magnitude
		for k, c in list do
			-- right, left, right, left... two rows deep at most, never through the side walls
			local side = if k % 2 == 1 then 1 else -1
			local row = (k - 1) // 2
			local limit = Plan.HalfWidth - 3
			local x = math.clamp(rel.X + side * (6 + (row % 2) * 1.5), -limit, limit)
			local s = rel.Z - 1 - row * 6
			local run = math.clamp(speed / 16, 0, 1)
			local hop = math.abs(math.sin(t * 10 + k * 1.3)) * 1.5 * run + math.max(0, rel.Y - 3.6) * 0.9
			local goal = CFrame.new(x, TRACK_Y + hop, s) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(-0.12 * run, 0, math.sin(t * 10 + k * 1.3) * 0.12 * run)
			local from = c.CF
			local cf = if from and (from.Position - goal.Position).Magnitude < 60 then from:Lerp(goal, 1 - math.exp(-12 * dt)) else goal
			c.CF = cf
			c.Model:PivotTo(origin * cf)
		end
	end
end

----------------------------------------------------------------------
-- Conveyor belts + level doors (tagged by the server, may stream in and out)
----------------------------------------------------------------------
local function startBelt(b: Instance)
	local v = b:GetAttribute("Velocity")
	if b:IsA("BasePart") and typeof(v) == "Vector3" then
		b.AssemblyLinearVelocity = v
	end
end
for _, b in CollectionService:GetTagged("ViralBelt") do
	startBelt(b)
end
CollectionService:GetInstanceAddedSignal("ViralBelt"):Connect(startBelt)

local function refreshDoor(d: Instance)
	if d:IsA("BasePart") then
		local locked = not Config.PlayerFameUnlocked(localPlayer, tonumber(d:GetAttribute("MinLevel")) or 0)
		d.CanCollide = locked
		d.Color = if locked then RED else GREEN
		d.Transparency = if locked then 0 else 0.75
	end
end
local function refreshDoors()
	for _, d in CollectionService:GetTagged("ViralDoor") do
		refreshDoor(d)
	end
end
CollectionService:GetInstanceAddedSignal("ViralDoor"):Connect(refreshDoor)
localPlayer:GetAttributeChangedSignal("Level"):Connect(refreshDoors)
localPlayer:GetAttributeChangedSignal("Rebirths"):Connect(refreshDoors)
refreshDoors()

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ViralRunHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 12
gui.Enabled = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = localPlayer:WaitForChild("PlayerGui")

local scales: { UIScale } = {}
local function rescale()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local s = math.clamp(math.min(vp.X / 1000, vp.Y / 680), 0.5, 1.15)
	for _, sc in scales do
		sc.Scale = s
	end
end
local function autoScale(obj: GuiObject)
	local sc = Instance.new("UIScale")
	sc.Parent = obj
	table.insert(scales, sc)
end

local function text(parent: Instance, size: UDim2, pos: UDim2, str: string, color: Color3, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0)
	t.Size = size
	t.Position = pos
	t.Font = Enum.Font.LuckiestGuy
	t.TextSize = textSize
	t.TextColor3 = color
	t.TextWrapped = true
	t.Text = str
	t.Parent = parent
	local st = Instance.new("UIStroke")
	st.Thickness = 2.5
	st.Color = BLACK
	st.Parent = t
	return t
end

local panel = Instance.new("Frame")
panel.Name = "RunPanel"
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.fromScale(0.5, 0.17)
panel.Size = UDim2.fromOffset(440, 92)
panel.BackgroundTransparency = 1
panel.Visible = false
panel.Parent = gui
autoScale(panel)
local stageLabel = text(panel, UDim2.new(1, 0, 0, 26), UDim2.fromScale(0.5, 0), "", WHITE, 24)
local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 34)
bar.Size = UDim2.new(1, -20, 0, 16)
bar.BackgroundColor3 = Color3.fromRGB(30, 24, 48)
bar.BorderSizePixel = 0
bar.Parent = panel
local function round(obj: Instance)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = obj
end
round(bar)
local barStroke = Instance.new("UIStroke")
barStroke.Thickness = 2.5
barStroke.Color = BLACK
barStroke.Parent = bar
local danger = Instance.new("Frame")
danger.BackgroundColor3 = RED
danger.BorderSizePixel = 0
danger.Size = UDim2.fromScale(0, 1)
danger.Parent = bar
round(danger)
local youDot = Instance.new("Frame")
youDot.AnchorPoint = Vector2.new(0.5, 0.5)
youDot.Position = UDim2.fromScale(0, 0.5)
youDot.Size = UDim2.fromOffset(24, 24)
youDot.BackgroundColor3 = GOLD
youDot.BorderSizePixel = 0
youDot.ZIndex = 3
youDot.Parent = bar
round(youDot)
local dotStroke = barStroke:Clone()
dotStroke.Parent = youDot
local lootLabel = text(panel, UDim2.new(1, 0, 0, 22), UDim2.new(0.5, 0, 0, 58), "", WHITE, 18)

local big = text(gui, UDim2.fromOffset(700, 70), UDim2.fromScale(0.5, 0.36), "", WHITE, 54)
big.Visible = false
autoScale(big)
local small = text(gui, UDim2.fromOffset(640, 60), UDim2.fromScale(0.5, 0.48), "", WHITE, 24)
small.Visible = false
autoScale(small)

-- red screen edges while the wave is close
local edges: { Frame } = {}
for _, e in { { UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0 }, { UDim2.fromScale(0.84, 0), UDim2.fromScale(0.16, 1), 180 } } do
	local f = Instance.new("Frame")
	f.Position = e[1]
	f.Size = e[2]
	f.BackgroundColor3 = RED
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 0
	f.Parent = gui
	local g = Instance.new("UIGradient")
	g.Rotation = e[3]
	g.Transparency = NumberSequence.new(0, 1)
	g.Parent = f
	table.insert(edges, f)
end

local cam = workspace.CurrentCamera
if cam then
	cam:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end
rescale()

local flashId = 0
local function flash(title: string, sub: string, color: Color3, seconds: number)
	flashId += 1
	local id = flashId
	gui.Enabled = true
	big.Text = title
	big.TextColor3 = color
	big.Visible = true
	big.TextSize = 30
	TweenService:Create(big, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 54 }):Play()
	small.Text = sub
	small.Visible = sub ~= ""
	task.delay(seconds, function()
		if flashId == id then
			big.Visible = false
			small.Visible = false
			if not localPlayer:GetAttribute("InViralRun") then
				gui.Enabled = false
			end
		end
	end)
end

----------------------------------------------------------------------
-- Run events
----------------------------------------------------------------------
local lootCount, lootSlots = 0, V.Slots
local stunUntil, safeUntil = 0, 0
local windowsOff: () -> ()
local boostUntil = 0
local nextBeat = 0

local function showLoot()
	lootLabel.Text = if lootCount > 0 then string.format("LOOT %d/%d", lootCount, lootSlots) else string.format("GRAB LOOT! 0/%d", lootSlots)
	lootLabel.TextColor3 = if lootCount >= lootSlots then GOLD else WHITE
end

local function stopRun()
	panel.Visible = false
	boostUntil, stunUntil, safeUntil = 0, 0, 0
	for _, e in edges do
		e.BackgroundTransparency = 1
	end
end

local handlers: { [string]: (any) -> () } = {}

function handlers.Start(st)
	windowsOff()
	lootCount, lootSlots = 0, tonumber(st.Slots) or V.Slots
	for slot, m in stash do
		m:Destroy()
		stash[slot] = nil
	end
	showLoot()
	panel.Visible = true
	Sounds.Play("BattleStart")
	flash("RUN!", V.Stages[1].Tip, RED, 2.6)
end

function handlers.Stage(st)
	local def = V.Stages[st.Stage]
	Sounds.Play("Announce")
	flash("STAGE " .. st.Stage .. ": " .. string.upper(def.Name), def.Tip, def.Color, 2.6)
end

function handlers.Loot(st)
	lootCount, lootSlots = tonumber(st.Count) or lootCount, tonumber(st.Slots) or lootSlots
	showLoot()
	Sounds.Play("LootPickup")
	local color = if typeof(st.Color) == "Color3" then st.Color else WHITE
	flash(tostring(st.Name), if st.Swapped then "replaced " .. tostring(st.Swapped) else "is running with you!", color:Lerp(WHITE, 0.25), 1.2)
end

function handlers.Safe(st)
	Sounds.Play(if st.Finished then "WinLegendary" else "Unlock")
	local sub: string
	if st.Finished then
		sub = "Take the EXIT, your loot goes straight home!"
	elseif st.NextLevel and not Config.PlayerFameUnlocked(localPlayer, st.NextLevel) then
		sub = string.format("Next stage needs Fame level %d. Take the EXIT!", st.NextLevel)
	elseif st.HasLoot then
		sub = "EXIT = keep your loot.  Next stage = better loot!"
	else
		sub = "Better loot waits in the next stage!"
	end
	flash(if st.Finished then "YOU WENT VIRAL!" else "SAFE!", string.format("+%d FAME%s\n%s", tonumber(st.Fame) or 0, if st.First then "  NEW RECORD!" else "", sub), if st.Finished then GOLD else GREEN, 3.2)
end

function handlers.Caught(st)
	stopRun()
	Sounds.Play("BattleFaint")
	flash("CAUGHT BY HATERS!", if (tonumber(st.Lost) or 0) > 0 then string.format("They took your loot (%d). Try again!", st.Lost) else "Try again, you got this!", RED, 2.8)
	local root = myRoot()
	if root then
		-- our character, our physics: the server only made it limp
		root.AssemblyLinearVelocity = Vector3.new(math.random(-22, 22), 48, 46)
		root.AssemblyAngularVelocity = Vector3.new(math.random(6, 12), math.random(-6, 6), math.random(-8, 8))
	end
end

function handlers.Cancel(_st)
	stopRun()
end

----------------------------------------------------------------------
-- Windows: entry gate, run summary, Robux offer
----------------------------------------------------------------------
local RARITY_FALLBACK = Color3.fromRGB(180, 180, 200)
local livePrices: any = nil
local isVip = false -- owns the VIP game pass: extra loot slots in every run
local cash = 0
local gateState: any = nil
local gateLabels: any = {}

local windows = Instance.new("ScreenGui")
windows.Name = "ViralRunWindows"
windows.ResetOnSpawn = false
windows.IgnoreGuiInset = true
windows.DisplayOrder = 14
windows.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
windows.Parent = gui.Parent

local function corner(obj: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = obj
end

local function outline(obj: Instance, color: Color3, thickness: number)
	local st = Instance.new("UIStroke")
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Color = color
	st.Thickness = thickness
	st.Parent = obj
end

local function button(parent: Instance, size: UDim2, pos: UDim2, str: string, color: Color3, textSize: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 0)
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = color
	b.Font = Enum.Font.LuckiestGuy
	b.TextSize = textSize
	b.TextColor3 = WHITE
	b.TextWrapped = true
	b.Text = str
	b.Parent = parent
	local st = Instance.new("UIStroke")
	st.Thickness = 2
	st.Color = BLACK
	st.Parent = b
	corner(b, 14)
	outline(b, BLACK, 3)
	b.Activated:Connect(function()
		Sounds.Play("Click")
		onClick()
	end)
	return b
end

local function window(name: string, w: number, h: number, title: string, color: Color3, onClose: (() -> ())?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(0.5, 0.52)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = DARK
	f.Visible = false
	f.Active = true
	f.Parent = windows
	corner(f, 20)
	outline(f, color, 4)
	autoScale(f)
	text(f, UDim2.new(1, -110, 0, 40), UDim2.new(0.5, 0, 0, 16), title, color, 34)
	button(f, UDim2.fromOffset(44, 44), UDim2.new(1, -34, 0, 12), "X", RED, 26, function()
		f.Visible = false
		if onClose then
			onClose()
		end
	end)
	return f
end

local function priceOf(key: string): string
	local live = type(livePrices) == "table" and type(livePrices.Products) == "table" and livePrices.Products[key]
	return "R$ " .. tostring(if type(live) == "number" and live > 0 then live else Config.Products[key].Price)
end

local function sellable(key: string): boolean
	return Config.Products[key].Id > 0 or RunService:IsStudio()
end

local function buy(key: string)
	Remotes.Event("PromptPurchase"):FireServer("Product", key)
end

-- offer ------------------------------------------------------------
local OFFERS: { [string]: { Icon: string, Text: string } } = {
	ViralSpeed = { Icon = "⚡", Text = string.format("Run %d%% FASTER than the haters\nin your next %d runs!", V.BoostSpeed * 100, Config.Products.ViralSpeed.Runs) },
	ViralCrate = { Icon = "🔥", Text = "Legendary or better,\nevery single time!" },
}
local offerKey: string? = nil
local offer = window("Offer", 440, 330, "SPECIAL OFFER", GOLD)
local offerIcon = text(offer, UDim2.fromOffset(120, 90), UDim2.new(0.5, 0, 0, 62), "", WHITE, 76)
local offerName = text(offer, UDim2.new(1, -40, 0, 30), UDim2.new(0.5, 0, 0, 156), "", WHITE, 24)
local offerText = text(offer, UDim2.new(1, -40, 0, 50), UDim2.new(0.5, 0, 0, 190), "", Color3.fromRGB(210, 205, 230), 19)
local offerBuy = button(offer, UDim2.fromOffset(210, 56), UDim2.new(0.32, 0, 1, -72), "", Color3.fromRGB(50, 190, 90), 28, function()
	if offerKey then
		buy(offerKey)
	end
	offer.Visible = false
end)
button(offer, UDim2.fromOffset(150, 56), UDim2.new(0.77, 0, 1, -72), "NO THANKS", Color3.fromRGB(90, 84, 120), 20, function()
	offer.Visible = false
end)

local function showOffer(key: any)
	local o = type(key) == "string" and OFFERS[key]
	if not o or not Config.Products[key] or localPlayer:GetAttribute("InViralRun") then
		return
	end
	offerKey = key
	offerIcon.Text = o.Icon
	offerName.Text = string.upper(Config.Products[key].Name)
	offerText.Text = o.Text
	offerBuy.Text = priceOf(key)
	offer.ZIndex = 5
	offer.Visible = true
	localPlayer:SetAttribute("LastOfferAt", os.clock()) -- UI/OfferPromo keeps its distance
	Sounds.Play("Notify")
end

-- entry gate -------------------------------------------------------
local gate = window("Gate", 480, 384, "VIRAL RUN", Color3.fromRGB(255, 80, 200))
gateLabels.Info = text(gate, UDim2.new(1, -40, 0, 50), UDim2.new(0.5, 0, 0, 64), "", Color3.fromRGB(210, 205, 230), 19)
gateLabels.Fee = text(gate, UDim2.new(1, -40, 0, 36), UDim2.new(0.5, 0, 0, 122), "", GOLD, 32)
gateLabels.Why = text(gate, UDim2.new(1, -40, 0, 22), UDim2.new(0.5, 0, 0, 160), "", RED, 18)
local play = button(gate, UDim2.fromOffset(280, 64), UDim2.new(0.5, 0, 0, 188), "PLAY!", Color3.fromRGB(50, 190, 90), 38, function()
	Remotes.Event("ViralRunAction"):FireServer("Enter")
end)
local speedButton = button(gate, UDim2.fromOffset(210, 78), UDim2.new(0.26, 0, 0, 280), "", Color3.fromRGB(110, 70, 210), 18, function()
	if sellable("ViralSpeed") then
		buy("ViralSpeed")
	end
end)
local function vipSellable(): boolean
	local pass = Config.GamePasses.VIP
	return (pass.Id > 0 or RunService:IsStudio()) and not (pass.PaidRandom and localPlayer:GetAttribute("PaidRandomOff"))
end
local vipButton = button(gate, UDim2.fromOffset(210, 78), UDim2.new(0.74, 0, 0, 280), "", Color3.fromRGB(110, 70, 210), 18, function()
	if not isVip and vipSellable() then
		Remotes.Event("PromptPurchase"):FireServer("Pass", "VIP")
	end
end)

local function paintPerk(b: TextButton, active: boolean, canBuy: boolean, label: string)
	b.Text = label
	b.BackgroundColor3 = if active then Color3.fromRGB(40, 140, 80) elseif canBuy then Color3.fromRGB(110, 70, 210) else Color3.fromRGB(70, 66, 96)
end

local function refreshGate()
	local g = gateState
	if not g then
		return
	end
	local fee = tonumber(g.Fee) or 0
	gateLabels.Info.Text = string.format("Outrun the haters, grab up to %d items.\nEXIT in a safe zone sends them to your base!", V.Slots + (if isVip then V.VipSlots else 0))
	gateLabels.Fee.Text = "ENTRY: $" .. Config.FormatNumber(fee)
	local missing = fee - cash
	gateLabels.Why.Text = if type(g.Why) == "string" then g.Why elseif missing > 0 then "You need $" .. Config.FormatNumber(missing) .. " more" else ""
	play.BackgroundColor3 = if gateLabels.Why.Text == "" then Color3.fromRGB(50, 190, 90) else Color3.fromRGB(90, 84, 120)
	local runsLeft = tonumber(g.SpeedRuns) or 0
	local speed = string.format("+%d%% SPEED", V.BoostSpeed * 100)
	local canSpeed = sellable("ViralSpeed")
	paintPerk(speedButton, runsLeft > 0, canSpeed, if runsLeft > 0
		then string.format("%s\nACTIVE: %d RUNS", speed, runsLeft)
		else string.format("%s, %d RUNS\n%s", speed, Config.Products.ViralSpeed.Runs, if canSpeed then priceOf("ViralSpeed") else "SOON"))
	-- VIP: yours forever, or a way to get it. Players who may not buy it (PaidPolicyService) don't see it.
	vipButton.Visible = isVip or not localPlayer:GetAttribute("PaidRandomOff")
	local live = type(livePrices) == "table" and type(livePrices.Passes) == "table" and livePrices.Passes.VIP
	local price = "R$ " .. tostring(if type(live) == "number" and live > 0 then live else Config.GamePasses.VIP.Price)
	paintPerk(vipButton, isVip, vipSellable(), string.format("VIP: +%d LOOT SLOTS\n%s", V.VipSlots, if isVip then "ACTIVE FOREVER" elseif vipSellable() then price else "SOON"))
end

function handlers.Gate(st)
	gateState = st
	cash = tonumber(st.Cash) or cash
	refreshGate()
	gate.Visible = true
	showOffer(st.Offer)
end

function handlers.GateClose(_st)
	gateState = nil
	gate.Visible = false
end

function handlers.Boost(st)
	if gateState then
		gateState.SpeedRuns = st.SpeedRuns
		refreshGate()
	end
end

local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
local function onData(snap: any)
	if type(snap) == "table" then
		livePrices = snap.LivePrices or livePrices
		cash = tonumber(snap.Cash) or cash
		if type(snap.Passes) == "table" then
			isVip = snap.Passes.VIP == true
		end
		if gate.Visible then
			refreshGate()
		end
	end
end
onData(PlayerData.Current)
PlayerData.Changed:Connect(onData)

-- summary ----------------------------------------------------------
local pendingOffer: any = nil
local closeSummary: () -> ()
local summary = window("Summary", 620, 420, "RUN COMPLETE!", GREEN, function()
	closeSummary()
end)
local summaryInfo = text(summary, UDim2.new(1, -40, 0, 24), UDim2.new(0.5, 0, 0, 62), "", WHITE, 20)
local cards = Instance.new("ScrollingFrame")
cards.AnchorPoint = Vector2.new(0.5, 0)
cards.Position = UDim2.new(0.5, 0, 0, 96)
cards.Size = UDim2.new(1, -36, 0, 206)
cards.BackgroundTransparency = 1
cards.BorderSizePixel = 0
cards.ScrollBarThickness = 6
cards.ScrollingDirection = Enum.ScrollingDirection.X
cards.AutomaticCanvasSize = Enum.AutomaticSize.X
cards.CanvasSize = UDim2.new()
cards.Parent = summary
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.Padding = UDim.new(0, 10)
layout.Parent = cards
local summaryNote = text(summary, UDim2.new(1, -40, 0, 24), UDim2.new(0.5, 0, 0, 310), "", GREEN, 19)

function closeSummary()
	summary.Visible = false
	for _, c in cards:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local key = pendingOffer
	pendingOffer = nil
	showOffer(key)
end
button(summary, UDim2.fromOffset(220, 58), UDim2.new(0.5, 0, 1, -72), "NICE!", Color3.fromRGB(50, 190, 90), 32, closeSummary)

local function itemCard(item: any)
	local color = if typeof(item.Color) == "Color3" then item.Color else RARITY_FALLBACK
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(134, 188)
	f.BackgroundColor3 = color:Lerp(BLACK, 0.65)
	f.Parent = cards
	corner(f, 14)
	outline(f, color, 3)
	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.new(1, -8, 0, 124)
	view.Position = UDim2.fromOffset(4, 4)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(190, 190, 200)
	view.LightColor = WHITE
	view.LightDirection = Vector3.new(-1, -1, 1)
	view.Parent = f
	local model = stash[tonumber(item.Slot) or 0]
	if model then
		stash[item.Slot] = nil
		model.Parent = view
		local cf, size = model:GetBoundingBox()
		local vcam = Instance.new("Camera")
		vcam.FieldOfView = 40
		-- the models face -Z of their pivot
		local look = model:GetPivot().Rotation
		vcam.CFrame = CFrame.lookAt(cf.Position + look * Vector3.new(0.35, 0.25, -1).Unit * size.Magnitude * 1.35, cf.Position)
		vcam.Parent = view
		view.CurrentCamera = vcam
	else
		text(view, UDim2.fromScale(1, 0.8), UDim2.fromScale(0.5, 0.1), if item.Kind == "Crate" then "📦" else "🌟", WHITE, 64)
	end
	text(f, UDim2.new(1, -8, 0, 36), UDim2.new(0.5, 0, 0, 128), string.upper(tostring(item.Name)), WHITE, 15)
	text(f, UDim2.new(1, -8, 0, 18), UDim2.new(0.5, 0, 0, 165), if item.Kind == "Crate" then "CRATE" else string.upper(tostring(item.Rarity or "")), color:Lerp(WHITE, 0.3), 14)
end

function handlers.Secured(st)
	stopRun()
	pendingOffer = nil
	closeSummary()
	local items = if type(st.Items) == "table" then st.Items else {}
	for _, item in items do
		itemCard(item)
	end
	local secs = math.floor(tonumber(st.Seconds) or 0)
	summaryInfo.Text = string.format("STAGE %d/%d   +%s FAME   %d:%02d", tonumber(st.Stage) or 0, Plan.Count, Config.FormatNumber(tonumber(st.Fame) or 0), secs // 60, secs % 60)
	local waiting = tonumber(st.Waiting) or 0
	summaryNote.Text = if #items == 0 then "No loot this time. Grab some on the next run!"
		elseif waiting > 0 then string.format("Sent to your base! %d crate(s) wait for a free spot.", waiting)
		else "Everything is already in your base!"
	summaryNote.TextColor3 = if waiting > 0 then GOLD else GREEN
	pendingOffer = st.Offer
	summary.Visible = true
	Sounds.Play(if #items > 0 then "WinEpic" else "Announce")
end

function windowsOff()
	gate.Visible = false
	pendingOffer = nil
	closeSummary()
	offer.Visible = false
end
rescale()


Remotes.Event("ViralRunState").OnClientEvent:Connect(function(st)
	local fn = type(st) == "table" and handlers[st.Kind]
	if fn then
		fn(st)
	end
end)

----------------------------------------------------------------------
-- WalkSpeed: restore the normal speed when a run ends
----------------------------------------------------------------------
localPlayer:GetAttributeChangedSignal("ViralRunSpeed"):Connect(function()
	if localPlayer:GetAttribute("ViralRunSpeed") == nil then
		local _, hum = myRoot()
		local normal = tonumber(localPlayer:GetAttribute("ViralRunNormal"))
		if hum and normal then
			hum.WalkSpeed = normal
		end
	end
end)

local function updateRun(t: number)
	local speed = tonumber(localPlayer:GetAttribute("ViralRunSpeed"))
	local conf = stateFolder:FindFirstChild(tostring(localPlayer.UserId))
	local root, hum = myRoot()
	if not speed or not conf or not root or not hum then
		if panel.Visible then
			stopRun()
		end
		return
	end
	gui.Enabled = true
	panel.Visible = true
	local rel = origin:PointToObjectSpace(root.Position)
	local x, s = rel.X, rel.Z

	-- speed
	if Plan.OnBoost(x, s) and boostUntil < t + V.BoostSeconds - 0.3 then
		if boostUntil < t then
			Sounds.Play("NitroBoost", { Volume = 0.5 })
		end
		boostUntil = t + V.BoostSeconds
	end
	local target = speed
	if t < stunUntil then
		target *= 0.25
	elseif t < boostUntil then
		target *= V.BoostMult
	elseif Plan.OnMud(x, s) and rel.Y < 5 then
		target *= V.MudMult
	end
	hum.WalkSpeed = target

	-- HUD
	local stage = tonumber(conf:GetAttribute("Stage")) or 1
	local def = V.Stages[stage]
	local s0 = Plan.StageStart(stage)
	local safe = s >= s0 + Plan.StageLen
	stageLabel.Text = string.format("STAGE %d/%d  %s", stage, Plan.Count, string.upper(def.Name))
	stageLabel.TextColor3 = def.Color:Lerp(WHITE, 0.25)
	local front = waveFront(conf, t)
	youDot.Position = UDim2.fromScale(math.clamp((s - s0) / Plan.StageLen, 0, 1), 0.5)
	danger.Size = UDim2.fromScale(math.clamp((front - s0) / Plan.StageLen, 0, 1), 1)

	-- danger feedback
	if not safe and t >= safeUntil then
		local feet = rel.Y - TRACK_Y - root.Size.Y / 2 - (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else hum.HipHeight)
		local hit = feet < 0.9 and Plan.OnZap(x, s)
		if hit then
			Sounds.Play("Zap")
		else
			for h in live do
				if Plan.Hit(h, x, s, feet, t) then
					hit = true
					Sounds.Play("BattleHit")
					break
				end
			end
		end
		if hit then
			stunUntil, safeUntil, boostUntil = t + V.StunSeconds, t + V.HitSafeSeconds, 0
			root.AssemblyLinearVelocity = origin:VectorToWorldSpace(Vector3.new(math.random(-8, 8), 30, -42))
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end
	local gap = s - front
	local near = if safe then 0 else math.clamp(1 - gap / 30, 0, 1)
	for _, e in edges do
		e.BackgroundTransparency = 1 - near * 0.7
	end
	if near > 0 and t >= nextBeat then
		nextBeat = t + 0.75 - near * 0.45
		Sounds.Play("Boom", { Volume = 0.25 + near * 0.4, Pitch = 1.1 })
	end
	if near > 0.55 and not lowFx() then
		local k = (near - 0.55) * 0.35
		hum.CameraOffset = Vector3.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
	elseif hum.CameraOffset ~= Vector3.zero then
		hum.CameraOffset = Vector3.zero
	end
end

localPlayer:GetAttributeChangedSignal("InViralRun"):Connect(function()
	local _, hum = myRoot()
	if hum and not localPlayer:GetAttribute("InViralRun") then
		hum.CameraOffset = Vector3.zero
	end
end)

RunService.PreRender:Connect(function(dt)
	local t = now()
	table.clear(moveParts)
	table.clear(moveCFs)
	drawHazards(t)
	drawWaves(t)
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	updateRun(t)
	if next(companions) then
		drawCompanions(t, dt)
	end
end)
