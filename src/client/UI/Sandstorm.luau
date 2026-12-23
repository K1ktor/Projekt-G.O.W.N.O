-- Sandstorm: everything a player sees and feels of the Neon Desert sandstorm (server: SandstormService).
--   * the wall of sand, visible from other islands (a few big shapes, no particles far away)
--   * inside the cloud: thick haze, flying sand, wind sound; walking with the wind is faster, against it slower
--   * uncovered mounds, built only near the camera
--   * treasure compass over the own head: COLD .. DIG HERE!, with a tick that speeds up
--   * chip in the StatusRow, only on the island: next storm / storm / treasures left
-- Follows Settings "Effects" (attribute FxQuality): Low = half the wall, a third of the sand; Off = no
-- particles at all. The haze stays, it is part of the game.
local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("SandstormPlan"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local SceneLight = require(script.Parent.SceneLight)
local Theme = require(script.Parent.Theme)

local Sandstorm = {}

local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local SAND = rgb(222, 178, 108)
local SAND_DARK = rgb(196, 146, 80)
local GOLD = rgb(255, 205, 60)
local WOOD = rgb(120, 76, 44)
local GLASS_BG = rgb(11, 14, 24)

local WALL_SEEN = 2400 -- studs from the camera
local WALL_OUT = 140 -- studs past the island's edges: the hub and its plots are right behind the bridge
local MOUND_SEEN = 200
local GLINT_SEEN = 60
local RISE = 1.4 -- s
local HAZE = { Density = 0.85, Haze = 10, Color = rgb(226, 176, 104), Decay = rgb(168, 116, 62) }

local ctx: any
local state: Configuration
local folder: Folder

local function quality(): number
	local q = player:GetAttribute("FxQuality")
	return if q == "Off" then 0 elseif q == "Low" then 1 else 2
end

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function ellipsoid(props: { [string]: any }, parent: Instance): Part
	local p = part(props, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

----------------------------------------------------------------------
-- Wall of sand
----------------------------------------------------------------------
type Puff = { Part: Part, S: number, Z: number, Y: number, Phase: number, Base: number }
local wall: { Puff }? = nil
local wallQuality = 0

-- `columns` clouds side by side over the width of the island; with `rows` = 2 a taller row stands behind
function Sandstorm.BuildWall(parent: Instance, halfZ: number, columns: number, rows: number): { Puff }
	local out: { Puff } = {}
	local width = (halfZ * 2 + 120) / columns
	for row = 1, rows do
		for i = 1, columns do
			local tall = 120 + (i * 37 + row * 23) % 50 + (row - 1) * 45
			local puff = ellipsoid({
				Name = "SandWall",
				Size = Vector3.new(130, tall * 1.5, width * 1.75),
				Color = SAND:Lerp(SAND_DARK, ((i * 3 + row) % 4) / 4),
				Material = Enum.Material.Sand,
			}, parent)
			table.insert(out, {
				Part = puff,
				S = -45 - (row - 1) * 70 + (i % 3) * 14,
				Z = -halfZ - 60 + width * (i - 0.5 + (row - 1) * 0.5),
				Y = tall * 0.38,
				Phase = i * 1.7 + row,
				Base = if row == 1 then 0 else 0.25, -- opaque front: cheap to draw and really hides what is behind
			})
		end
	end
	return out
end

local function clearWall()
	if wall then
		for _, puff in wall do
			puff.Part:Destroy()
		end
		wall = nil
	end
end

local function drawWall(elapsed: number, center: Vector3, halfX: number, halfZ: number, dir: number)
	local q = quality()
	if wall and wallQuality ~= q then
		clearWall()
	end
	if not wall then
		wallQuality = q
		wall = Sandstorm.BuildWall(folder, halfZ, if q == 2 then 6 else 4, if q == 2 then 2 else 1)
	end
	-- waits just off the upwind edge during the warning, melts away past the other one
	local front = if elapsed < 0 then -halfX + WALL_OUT * elapsed / Plan.Warn else Plan.Front(elapsed, halfX)
	local fade = math.clamp(math.max((front - halfX) / WALL_OUT, 1 - (elapsed + Plan.Warn) / 6), 0, 1)
	for _, puff in wall :: { Puff } do
		local bob = math.sin(elapsed * 1.3 + puff.Phase)
		puff.Part.CFrame = CFrame.new(center + Vector3.new((front + puff.S + bob * 7) * dir, puff.Y + bob * 6, puff.Z))
			* CFrame.Angles(math.sin(elapsed * 0.7 + puff.Phase) * 0.12, 0, 0)
		puff.Part.Transparency = puff.Base + (1 - puff.Base) * fade
	end
end

----------------------------------------------------------------------
-- Inside the cloud
----------------------------------------------------------------------
local clear: any = nil -- Atmosphere values without a storm
local hazy = false
local momentAt = -math.huge
local tint: ColorCorrectionEffect? = nil

-- UI/ServerMoments saves and restores the same Atmosphere, so hands off until it is done
local function setHaze(k: number)
	if Lighting:FindFirstChild("ServerMomentCC") then
		momentAt = os.clock()
	end
	if SceneLight.IsActive() then
		k = 0 -- a cutscene far away from the map has its own air
	end
	if os.clock() - momentAt < 5 or (k <= 0 and not hazy) then
		return
	end
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atm then
		return
	end
	if not clear then
		clear = { Density = atm.Density, Haze = atm.Haze, Color = atm.Color, Decay = atm.Decay }
	end
	hazy = k > 0
	atm.Density = clear.Density + (HAZE.Density - clear.Density) * k
	atm.Haze = clear.Haze + (HAZE.Haze - clear.Haze) * k
	atm.Color = clear.Color:Lerp(HAZE.Color, k)
	atm.Decay = clear.Decay:Lerp(HAZE.Decay, k)
	if not tint then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "SandstormCC"
		cc.Parent = Lighting
		tint = cc
	end
	local cc = tint :: ColorCorrectionEffect
	cc.Enabled = hazy
	cc.TintColor = Color3.new(1, 1, 1):Lerp(rgb(255, 222, 170), k)
	cc.Brightness = -0.05 * k
end

local sandBox: Part? = nil
local streaks: ParticleEmitter
local dust: ParticleEmitter
local windSound: Sound? = nil
local gustAt = 0

local function buildSand(): Part
	local box = part({ Name = "FlyingSand", Size = Vector3.new(60, 26, 1), Transparency = 1 }, folder)
	streaks = Instance.new("ParticleEmitter")
	streaks.EmissionDirection = Enum.NormalId.Front
	streaks.Color = ColorSequence.new(rgb(255, 226, 170))
	streaks.LightInfluence = 0.6
	streaks.Lifetime = NumberRange.new(0.7, 1)
	streaks.Speed = NumberRange.new(55, 80)
	streaks.Size = NumberSequence.new(0.22)
	streaks.Transparency = NumberSequence.new(0.25)
	streaks.SpreadAngle = Vector2.new(6, 6)
	streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
	streaks.Squash = NumberSequence.new(2)
	streaks.Rate = 0
	streaks.Parent = box
	dust = Instance.new("ParticleEmitter")
	dust.EmissionDirection = Enum.NormalId.Front
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(SAND)
	dust.LightInfluence = 0.6
	dust.Lifetime = NumberRange.new(1, 1.6)
	dust.Speed = NumberRange.new(30, 45)
	dust.Size = NumberSequence.new(9, 16)
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.72), NumberSequenceKeypoint.new(1, 1) })
	dust.RotSpeed = NumberRange.new(-40, 40)
	dust.Rate = 0
	dust.Parent = box
	windSound = Sounds.Attach("SandWind", box, { Volume = 0 })
	return box
end

local function drawSand(k: number, camera: Camera, dir: number)
	if k <= 0 then
		if sandBox then
			sandBox:Destroy()
			sandBox, windSound = nil, nil
		end
		return
	end
	local box = sandBox or buildSand()
	sandBox = box
	-- upwind of the camera and a bit ahead of it, blowing past
	local at = camera.CFrame.Position + camera.CFrame.LookVector * 12 - Vector3.new(dir * 28, 0, 0)
	box.CFrame = CFrame.lookAt(at, at + Vector3.new(dir, 0, 0))
	local q = quality()
	streaks.Rate = if q == 2 then 60 * k elseif q == 1 then 20 * k else 0
	dust.Rate = if q == 2 then 7 * k elseif q == 1 then 2 * k else 0
	local s = windSound
	if s then
		s.Volume = 0.5 * k
		if not s.Playing then
			s:Play()
		end
	end
	if k > 0.4 and os.clock() > gustAt then
		gustAt = os.clock() + 1.2 + math.random() * 1.4
		Sounds.Play("Whoosh", { Volume = 0.3 * k, Pitch = 0.45 + math.random() * 0.2 })
	end
end

-- only while walking, so standing still (aura farming, digging, the BASE button) is never disturbed
local function pushByWind(k: number, dir: number, dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") or root.Anchored or hum.Health <= 0 then
		return
	end
	if hum.SeatPart or hum.PlatformStand or hum.MoveDirection.Magnitude < 0.1 then
		return
	end
	root.CFrame += Vector3.new(dir * Plan.WindPush * k * math.min(dt, 0.1), 0, 0)
end

----------------------------------------------------------------------
-- Mounds
----------------------------------------------------------------------
type Drawn = { Model: Model, Ground: CFrame, BornAt: number, Risen: boolean, Glint: ParticleEmitter }
local drawn: { [Configuration]: Drawn } = {}

-- a chest half buried in a heap of sand; model space: ground at y = 0
function Sandstorm.BuildMound(parent: Instance, royal: boolean): (Model, BasePart)
	local m = Instance.new("Model")
	m.Name = "TreasureMound"
	local k = if royal then 1.7 else 1
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(x * k, y * k, z * k)
	end
	local base = ellipsoid({ Name = "Sand", Size = Vector3.new(9, 3.4, 8) * k, CFrame = at(0, 0, 0), Color = SAND, Material = Enum.Material.Sand }, m)
	ellipsoid({ Name = "Sand", Size = Vector3.new(5, 2.2, 5) * k, CFrame = at(2.9, 0, 1.6), Color = SAND_DARK, Material = Enum.Material.Sand }, m)
	local tilt = at(-0.4, 1.7, 0) * CFrame.Angles(math.rad(-14), math.rad(25), math.rad(17))
	local function box(sx: number, sy: number, sz: number, y: number, color: Color3, material: Enum.Material): Part
		return part({ Name = "Chest", Size = Vector3.new(sx, sy, sz) * k, CFrame = tilt * at(0, y, 0), Color = color, Material = material }, m)
	end
	box(3.6, 2, 2.4, 0, if royal then rgb(36, 60, 140) else WOOD, if royal then Enum.Material.Metal else Enum.Material.WoodPlanks)
	box(3.8, 0.5, 2.6, 0.85, GOLD, Enum.Material.Metal)
	box(0.6, 2.1, 2.7, 0, GOLD, Enum.Material.Metal)
	if royal then
		-- the tip of a golden pyramid gives it away from further off
		part({ Name = "Tip", Size = Vector3.new(1.5, 1.5, 1.5) * k, CFrame = tilt * at(0, 1.9, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)), Color = GOLD, Material = Enum.Material.Neon }, m)
	else
		for i = 0, 2 do
			part({ Name = "Coin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1, 1), CFrame = at(-3 + i * 1.1, 1.05 - i * 0.12, -2 - i * 0.3) * CFrame.Angles(0, i, math.rad(60)), Color = GOLD, Material = Enum.Material.Metal }, m)
		end
	end
	m.PrimaryPart = base
	m.Parent = parent
	return m, base
end

local function burst(pos: Vector3, count: number, size: number, color: Color3)
	if quality() == 0 then
		return
	end
	local p = part({ Name = "SandBurst", Size = Vector3.new(4, 0.5, 4), Transparency = 1, Position = pos + Vector3.new(0, 0.5, 0) }, folder)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color)
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(6, 16)
	e.SpreadAngle = Vector2.new(65, 65)
	e.Acceleration = Vector3.new(0, -14, 0)
	e.Size = NumberSequence.new(size * 0.5, size)
	e.Transparency = NumberSequence.new(0.3, 1)
	e.Rate = 0
	e.Parent = p
	e:Emit(if quality() == 2 then count else math.ceil(count / 2))
	Debris:AddItem(p, 1.5)
end

local function drawMound(info: Configuration)
	local ground = info:GetAttribute("Position")
	if typeof(ground) ~= "Vector3" then
		return
	end
	local model, base = Sandstorm.BuildMound(folder, info:GetAttribute("Royal") == true)
	local glint = Instance.new("ParticleEmitter")
	glint.Color = ColorSequence.new(rgb(255, 235, 150))
	glint.LightEmission = 1
	glint.Lifetime = NumberRange.new(0.5, 0.9)
	glint.Speed = NumberRange.new(1, 3)
	glint.Size = NumberSequence.new(0.5, 0)
	glint.SpreadAngle = Vector2.new(50, 50)
	glint.Rate = 6
	glint.Enabled = false
	glint.Parent = base
	local cf = CFrame.new(ground) * CFrame.Angles(0, (ground.X * 7 + ground.Z * 3) % (2 * math.pi), 0)
	drawn[info] = { Model = model, Ground = cf, BornAt = os.clock(), Risen = false, Glint = glint }
	model:PivotTo(cf - Vector3.new(0, 6, 0))
	burst(ground, 10, 6, SAND)
end

local function eraseMound(info: Configuration)
	local d = drawn[info]
	if d then
		drawn[info] = nil
		d.Model:Destroy()
	end
end

local function riseMounds()
	for _, d in drawn do
		if not d.Risen then
			local t = math.clamp((os.clock() - d.BornAt) / RISE, 0, 1)
			d.Risen = t >= 1
			d.Model:PivotTo(d.Ground - Vector3.new(0, 6 * (1 - t) ^ 2, 0))
		end
	end
end

-- builds what is near the camera, returns the nearest mound's distance from the player
local function updateMounds(camera: Camera): number?
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local nearest: number? = nil
	for _, info in state:GetChildren() do
		local pos = info:GetAttribute("Position")
		if not info:IsA("Configuration") or typeof(pos) ~= "Vector3" then
			continue
		end
		local seen = (camera.CFrame.Position - pos).Magnitude
		if seen < MOUND_SEEN and not drawn[info] then
			drawMound(info)
		elseif seen > MOUND_SEEN + 30 then
			eraseMound(info)
		end
		local d = drawn[info]
		if d then
			d.Glint.Enabled = seen < GLINT_SEEN and quality() > 0
		end
		if root and root:IsA("BasePart") then
			local dist = (root.Position - pos).Magnitude
			nearest = math.min(nearest or math.huge, dist)
		end
	end
	return nearest
end

----------------------------------------------------------------------
-- Compass + chip
----------------------------------------------------------------------
local compass: BillboardGui? = nil
local compassText: TextLabel
local bars: { Frame } = {}
local tickAt = 0
local TICK_EVERY = { 0, 1.6, 0.9, 0.45, 0.2 } -- s between ticks per heat level, 0 = silent

local function buildCompass(): BillboardGui
	local bb = Theme.new("BillboardGui", {
		Name = "TreasureCompass",
		Size = UDim2.fromOffset(150, 46),
		StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	compassText = Theme.Label({ Text = "", TextSize = 22, TextStrokeTransparency = 0, Size = UDim2.new(1, 0, 0, 26), Parent = bb })
	local row = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 29), Size = UDim2.new(1, 0, 0, 12), Parent = bb })
	Theme.List(row, 4, true, Enum.HorizontalAlignment.Center)
	bars = {}
	for i = 1, #Plan.Heat do
		local b = Theme.new("Frame", { BackgroundColor3 = GLASS_BG, BorderSizePixel = 0, LayoutOrder = i, Size = UDim2.fromOffset(22, 10), Parent = row })
		Theme.Corner(b, 4)
		Theme.Stroke(b, Color3.new(0, 0, 0), 1.5, 0.2)
		bars[i] = b
	end
	return bb
end

local function updateCompass(distance: number?)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not distance or not head then
		if compass then
			compass.Enabled = false
		end
		return
	end
	local bb = compass or buildCompass()
	compass = bb
	bb.Adornee = head :: BasePart
	bb.Enabled = true
	local level = Plan.HeatLevel(distance)
	local heat = Plan.Heat[level]
	compassText.Text = "🧭 " .. heat.Text
	compassText.TextColor3 = heat.Color
	for i, b in bars do
		b.BackgroundColor3 = if i <= level then heat.Color else GLASS_BG
	end
	local every = TICK_EVERY[level]
	if every > 0 and os.clock() - tickAt >= every then
		tickAt = os.clock()
		Sounds.Play("Tick", { Volume = 0.3, Pitch = 0.8 + level * 0.15 })
	end
end

local chip: Frame
local chipLabel: TextLabel

local function buildChip()
	chip = Theme.new("Frame", {
		Name = "SandstormChip",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 8,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = chip })
	Theme.Corner(chip, 11)
	Theme.Stroke(chip, rgb(255, 170, 60), 1, 0.2)
	chipLabel = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = chip,
	})
end

local function updateChip(onIsland: boolean, phase: any)
	local function left(name: string): string
		return Theme.Time(math.max(0, math.ceil((tonumber(state:GetAttribute(name)) or 0) - Theme.Now())))
	end
	local text: string? = nil
	if phase == "Warning" then
		text = "🌪️ Sandstorm in " .. left("StormAt")
	elseif phase == "Storm" then
		text = "🌪️ Sandstorm! Treasure appears behind it"
	elseif phase == "Hunt" then
		text = ("🏜️ Treasures left: %d  %s"):format(tonumber(state:GetAttribute("Left")) or 0, left("EndsAt"))
	elseif phase == "Idle" and state:GetAttribute("NextAt") then
		text = "🏜️ Next sandstorm " .. left("NextAt")
	end
	chip.Visible = onIsland and text ~= nil
	if text then
		chipLabel.Text = text
	end
end

----------------------------------------------------------------------
-- Loops
----------------------------------------------------------------------
local function frame(dt: number)
	local center = state:GetAttribute("Center")
	local camera = workspace.CurrentCamera
	if typeof(center) ~= "Vector3" or not camera then
		return
	end
	local halfX, halfZ = state:GetAttribute("HalfX") :: number, state:GetAttribute("HalfZ") :: number
	local dir = state:GetAttribute("Dir") :: number
	local phase = state:GetAttribute("Phase")
	local offset = camera.CFrame.Position - center
	local k = 0
	local wallOn = false
	if phase ~= "Idle" then
		local elapsed = Theme.Now() - (state:GetAttribute("StormAt") :: number)
		wallOn = Plan.Front(elapsed, halfX) < halfX + WALL_OUT and offset.Magnitude < WALL_SEEN
		if wallOn then
			drawWall(elapsed, center, halfX, halfZ, dir)
		end
		if math.abs(offset.X) < halfX + 60 and math.abs(offset.Z) < halfZ + 60 and offset.Y > -40 and offset.Y < 150 then
			k = Plan.Intensity(offset.X * dir, elapsed, halfX)
		end
	end
	if not wallOn then
		clearWall()
	end
	setHaze(k)
	drawSand(k, camera, dir)
	if k > 0 then
		pushByWind(k, dir, dt)
	end
	riseMounds()
end

function Sandstorm.Init(c: any)
	ctx = c
	folder = Instance.new("Folder")
	folder.Name = "SandstormFx"
	folder.Parent = workspace
	buildChip()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("SandstormState") :: Configuration
		state.ChildRemoved:Connect(function(info)
			local d = drawn[info :: Configuration]
			if d then
				local dug = info:GetAttribute("Dug") == true
				burst(d.Ground.Position, if dug then 26 else 12, if dug then 8 else 6, if dug and info:GetAttribute("Royal") then GOLD else SAND)
				eraseMound(info :: Configuration)
			end
		end)
		RunService.Heartbeat:Connect(frame)
		while true do
			local camera = workspace.CurrentCamera
			local onIsland = player:GetAttribute("Zone") == Plan.ZoneId
			if camera then
				local nearest = updateMounds(camera)
				updateCompass(if onIsland then nearest else nil)
			end
			updateChip(onIsland, state:GetAttribute("Phase"))
			task.wait(0.1)
		end
	end)
end

return Sandstorm
