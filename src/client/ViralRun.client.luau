-- ViralRun.client: everything the player sees on the Viral Run track (ViralRunService referees it).
--   * Hater wave: a crowd drawn locally from the wave's start time (ReplicatedStorage.ViralRunState),
--     so it moves smoothly without network traffic. Your own wave is solid, other runners' waves are ghosts.
--   * Sliding "BAN" blocks: position from server time, so everybody sees the same thing.
--   * Level doors are made solid locally for players below the stage's Fame level.
--   * WalkSpeed during a run (server attribute ViralRunSpeed) with mud and boost applied on top.
--   * HUD: stage name, distance bar (you vs haters), held loot, SAFE / CAUGHT / SECURED moments.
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
local DRAW_DIST = 420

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
		Fog = part(folder, Vector3.new(Plan.HalfWidth * 2, 18, 5), RED, if mine then 0.45 else 0.8, Enum.Material.ForceField),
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
	local s = Plan.WaveAt(stage, t0, t)
	if s then
		return s, 0
	end
	local left = V.Stages[stage].HeadStart - (t - t0)
	return Plan.StageStart(stage) - Plan.WaveBack, math.max(0, left) * 28
end

local function drawWaves(t: number)
	table.clear(moveParts)
	table.clear(moveCFs)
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
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

----------------------------------------------------------------------
-- Sliding blocks + level doors (tagged by the server, may stream in and out)
----------------------------------------------------------------------
local movers: { [BasePart]: any } = {}
local function addMover(p: Instance)
	if not p:IsA("BasePart") then
		return
	end
	local b = {}
	for _, k in { "X", "S", "W", "H", "L", "Amp", "Period", "Phase" } do
		b[k] = tonumber(p:GetAttribute(k)) or 0
	end
	movers[p] = b
end
for _, p in CollectionService:GetTagged("ViralMover") do
	addMover(p)
end
CollectionService:GetInstanceAddedSignal("ViralMover"):Connect(addMover)
CollectionService:GetInstanceRemovedSignal("ViralMover"):Connect(function(p)
	movers[p :: BasePart] = nil
end)

local function refreshDoor(d: Instance)
	if d:IsA("BasePart") then
		local lv = tonumber(localPlayer:GetAttribute("Level"))
		local locked = lv ~= nil and lv < (tonumber(d:GetAttribute("MinLevel")) or 0)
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
local heldName: string? = nil
local heldColor = WHITE
local boostUntil = 0
local nextBeat = 0

local function showHeld()
	lootLabel.Text = if heldName then "HOLDING: " .. heldName else "GRAB SOME LOOT!"
	lootLabel.TextColor3 = if heldName then heldColor:Lerp(WHITE, 0.3) else Color3.fromRGB(200, 200, 220)
end

local function stopRun()
	panel.Visible = false
	heldName = nil
	boostUntil = 0
	for _, e in edges do
		e.BackgroundTransparency = 1
	end
end

local handlers: { [string]: (any) -> () } = {}

function handlers.Start(_st)
	heldName = nil
	showHeld()
	panel.Visible = true
	Sounds.Play("BattleStart")
	flash("RUN!", "The haters are coming!", RED, 1.6)
end

function handlers.Stage(st)
	local def = V.Stages[st.Stage]
	Sounds.Play("Announce")
	flash("STAGE " .. st.Stage, string.upper(def.Name), def.Color, 1.4)
end

function handlers.Loot(st)
	heldName = tostring(st.Name)
	heldColor = if typeof(st.Color) == "Color3" then st.Color else WHITE
	showHeld()
	Sounds.Play("LootPickup")
end

function handlers.Safe(st)
	Sounds.Play(if st.Finished then "WinLegendary" else "Unlock")
	local sub: string
	local lv = tonumber(localPlayer:GetAttribute("Level")) or 1
	if st.Finished then
		sub = "Take the EXIT and carry your loot home!"
	elseif st.NextLevel and lv < st.NextLevel then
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
	flash("CAUGHT BY HATERS!", if st.Lost then "They took your " .. tostring(st.Lost) .. "!" else "Try again, you got this!", RED, 2.8)
	local root = myRoot()
	if root then
		-- our character, our physics: the server only made it limp
		root.AssemblyLinearVelocity = Vector3.new(math.random(-22, 22), 48, 46)
		root.AssemblyAngularVelocity = Vector3.new(math.random(6, 12), math.random(-6, 6), math.random(-8, 8))
	end
end

function handlers.Secured(st)
	stopRun()
	if st.Name then
		Sounds.Play("WinEpic")
		flash("LOOT SECURED!", "Carry " .. tostring(st.Name) .. " to your base!", GREEN, 3)
	else
		flash("RUN OVER", "Grab some loot next time!", WHITE, 2)
	end
end

function handlers.Cancel(_st)
	stopRun()
end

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
	if t < boostUntil then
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

RunService.PreSimulation:Connect(function()
	local t = now()
	for p, b in movers do
		p.CFrame = origin * CFrame.new(Plan.MoverX(b, t), 0.4 + b.H / 2, b.S)
	end
end)

RunService.PreRender:Connect(function()
	local t = now()
	updateRun(t)
	if next(waves) then
		drawWaves(t)
	end
end)
