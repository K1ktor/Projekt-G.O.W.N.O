-- Volcano: everything players see of the Lava Rift eruption (server: VolcanoService).
-- * HUD chip in the StatusRow with the real countdown; tap = show / hide the beam to the volcano
-- * crater: smoke and rumbling during the warning, a lava fountain during the eruption
-- * crates and lava bombs in the air (remote VolcanoThrow); a red circle fills up where a bomb lands
-- The circles are gameplay, so they stay with Effects set to Off. Only particles, light and shaking go away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local CrateModels = require(Shared:WaitForChild("CrateModels"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local VolcanoPlan = require(Shared:WaitForChild("VolcanoPlan"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)

local Volcano = {}

local V = Config.Volcano
local player = Players.LocalPlayer
local LAVA = Color3.fromRGB(255, 100, 20)
local HOT = Color3.fromRGB(255, 200, 60)
local RED = Color3.fromRGB(255, 40, 30)
local GLASS_BG = Color3.fromRGB(11, 14, 24)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local DRAW_DISTANCE = 1600 -- studs from the volcano: further away nothing in the air is drawn
local FEEL_DISTANCE = 650 -- shaking and the 2D boom: roughly the whole island

type Thrown = {
	Kind: string,
	From: Vector3,
	To: Vector3,
	At: number,
	Land: number,
	Model: PVInstance,
	Spin: number,
	Circle: BasePart?,
	Fill: BasePart?,
}

local ctx: any
local state: Configuration
local chip: TextButton
local chipLabel: TextLabel
local waypoint: any
local beamChoice: boolean? = nil -- set by tapping the chip; nil = on during the warning if you may enter
local thrown: { Thrown } = {}
local lastPhase = "Idle"
local nextRumble = 0

local source: Part? = nil -- invisible part in the crater that holds the effects
local smoke: ParticleEmitter
local fountain: ParticleEmitter
local glow: PointLight

local function fancy(): boolean
	return ctx.Juice == nil or ctx.Juice.GetQuality() > 0
end

local function craterPos(): Vector3
	return state:GetAttribute("Crater") or Vector3.zero
end

local function distance(): number
	local camera = workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - craterPos()).Magnitude else math.huge
end

local function locked(): boolean
	return not Config.PlayerFameUnlocked(player, tonumber(state:GetAttribute("MinLevel")) or 0)
end

local function ghostPart(shape: Enum.PartType, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

----------------------------------------------------------------------
-- Crater
----------------------------------------------------------------------
local function buildSource()
	local p = ghostPart(Enum.PartType.Block, Vector3.new(16, 1, 16), LAVA)
	p.Name = "VolcanoFx"
	p.Transparency = 1
	p.Position = craterPos()

	smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 70, 65), Color3.fromRGB(45, 40, 42))
	smoke.Size = NumberSequence.new(14, 46)
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(5, 8)
	smoke.Speed = NumberRange.new(18, 30)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Rate = 12
	smoke.Enabled = false
	smoke.Parent = p

	fountain = Instance.new("ParticleEmitter")
	fountain.Texture = FIRE
	fountain.Color = ColorSequence.new(HOT, LAVA)
	fountain.LightEmission = 0.9
	fountain.LightInfluence = 0
	fountain.Size = NumberSequence.new(10, 3)
	fountain.Lifetime = NumberRange.new(2, 3)
	fountain.Speed = NumberRange.new(70, 120)
	fountain.Acceleration = Vector3.new(0, -70, 0)
	fountain.SpreadAngle = Vector2.new(20, 20)
	fountain.EmissionDirection = Enum.NormalId.Top
	fountain.Rate = 60
	fountain.Enabled = false
	fountain.Parent = p

	glow = Instance.new("PointLight")
	glow.Color = LAVA
	glow.Range = 60
	glow.Brightness = 0
	glow.Parent = p

	p.Parent = workspace
	source = p
end

local function updateCrater(phase: string)
	if phase == "Idle" then
		if source then
			-- let the last smoke fade out
			smoke.Enabled = false
			fountain.Enabled = false
			glow.Brightness = 0
			Debris:AddItem(source, 8)
			source = nil
		end
		return
	end
	if not source then
		buildSource()
	end
	local on = fancy()
	smoke.Enabled = on
	fountain.Enabled = on and phase == "Erupting"
	glow.Brightness = if not on then 0 elseif phase == "Erupting" then 8 else 3
end

-- stronger and more often the closer the blast is
local function rumble(phase: string)
	local t = Theme.Now()
	if t < nextRumble or distance() > FEEL_DISTANCE then
		return
	end
	if phase == "Erupting" then
		nextRumble = t + 3
		if fancy() then
			ctx.Effects.Shake(1.2, 0.5)
		end
		return
	end
	local left = math.max(0, (tonumber(state:GetAttribute("EruptAt")) or 0) - t)
	local closeness = 1 - math.clamp(left / V.WarningSeconds, 0, 1)
	nextRumble = t + 9 - 7 * closeness
	Theme.PlaySound("Boom", 0.25 + 0.35 * closeness, 0.5)
	if fancy() then
		ctx.Effects.Shake(0.8 + closeness, 0.3 + 0.6 * closeness)
	end
end

local function blast()
	if distance() > FEEL_DISTANCE then
		return
	end
	Sounds.Play("RebirthBoom")
	if fancy() then
		ctx.Effects.Shake(1.6, 2)
		if source then
			fountain:Emit(120)
		end
	end
end

----------------------------------------------------------------------
-- Things in the air
----------------------------------------------------------------------
local function addTrail(part: BasePart, width: number)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, width / 2, 0)
	a1.Position = Vector3.new(0, -width / 2, 0)
	a0.Parent, a1.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = ColorSequence.new(HOT, RED)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Lifetime = 0.7
	trail.Parent = part
end

local function disc(at: Vector3, radius: number, lift: number, transparency: number): BasePart
	local p = ghostPart(Enum.PartType.Cylinder, Vector3.new(0.2, radius * 2, radius * 2), RED)
	p.Name = "LavaBombCircle"
	p.Transparency = transparency
	p.CFrame = CFrame.new(at + Vector3.new(0, lift, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = workspace
	return p
end

local function onThrow(info: any)
	if type(info) ~= "table" or typeof(info.From) ~= "Vector3" or typeof(info.To) ~= "Vector3" then
		return
	end
	if Theme.Now() >= info.Land or distance() > DRAW_DISTANCE then
		return
	end
	local t: any = { Kind = info.Kind, From = info.From, To = info.To, At = info.At, Land = info.Land, Spin = math.random(3, 7) }
	if info.Kind == "Crate" then
		local model = CrateModels.Build(info.CrateId, 5)
		model.Name = "VolcanoCrate"
		if model.PrimaryPart then
			addTrail(model.PrimaryPart, 5)
		end
		t.Model = model
	else
		local ball = ghostPart(Enum.PartType.Ball, Vector3.new(7, 7, 7), LAVA)
		ball.Name = "LavaBomb"
		addTrail(ball, 6)
		t.Model = ball
		t.Circle = disc(info.To, V.BombRadius, 0.25, 0.65)
		t.Fill = disc(info.To, 0.5, 0.4, 0.3)
	end
	t.Model:PivotTo(CFrame.new(info.From))
	t.Model.Parent = workspace
	table.insert(thrown, t)
end

local function splash(at: Vector3, big: boolean)
	Sounds.PlayAt("Explosion", at, { Volume = if big then 0.7 else 0.4 })
	if not fancy() then
		return
	end
	local p = ghostPart(Enum.PartType.Block, Vector3.new(4, 0.5, 4), LAVA)
	p.Name = "LavaSplash"
	p.Transparency = 1
	p.Position = at + Vector3.new(0, 0.5, 0)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = FIRE
	pe.Color = ColorSequence.new(HOT, LAVA)
	pe.LightEmission = 0.9
	pe.LightInfluence = 0
	pe.Size = NumberSequence.new(5, 0)
	pe.Lifetime = NumberRange.new(0.5, 1)
	pe.Speed = NumberRange.new(20, 45)
	pe.Acceleration = Vector3.new(0, -60, 0)
	pe.SpreadAngle = Vector2.new(65, 65)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 0
	pe.Parent = p
	p.Parent = workspace
	pe:Emit(if big then 40 else 20)
	Debris:AddItem(p, 1.5)
end

local function drawThrown()
	local now = Theme.Now()
	for i = #thrown, 1, -1 do
		local t = thrown[i]
		local a = math.clamp((now - t.At) / math.max(0.1, t.Land - t.At), 0, 1)
		if a >= 1 then
			table.remove(thrown, i)
			t.Model:Destroy()
			if t.Circle and t.Fill then
				t.Circle:Destroy()
				t.Fill:Destroy()
			end
			splash(t.To, t.Kind == "Bomb")
			continue
		end
		local spin = now * t.Spin % (math.pi * 2)
		t.Model:PivotTo(CFrame.new(VolcanoPlan.Arc(t.From, t.To, a)) * CFrame.Angles(spin, spin, 0))
		if t.Fill then
			local width = math.max(1, V.BombRadius * 2 * a)
			t.Fill.Size = Vector3.new(0.2, width, width)
		end
	end
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function beamOn(phase: string): boolean
	if phase == "Idle" then
		return false
	end
	if beamChoice ~= nil then
		return beamChoice
	end
	-- on the island the crates are the target, not the volcano
	return phase == "Warning" and not locked() and player:GetAttribute("Zone") ~= "lava"
end

local function refresh()
	local phase = state:GetAttribute("Phase") or "Idle"
	if phase ~= lastPhase then
		if phase == "Warning" then
			beamChoice = nil
			nextRumble = 0
		end
		updateCrater(phase)
		if phase == "Erupting" then
			blast()
		end
		lastPhase = phase
	end
	chip.Visible = phase ~= "Idle"
	if phase ~= "Idle" then
		rumble(phase)
		local key = if phase == "Warning" then "EruptAt" else "EndsAt"
		local left = math.max(0, math.ceil((tonumber(state:GetAttribute(key)) or 0) - Theme.Now()))
		local text = if phase == "Warning" then "🌋 Eruption in " .. Theme.Time(left) else "🌋 ERUPTION! " .. Theme.Time(left)
		if locked() then
			text ..= (" 🔒 LVL %d"):format(tonumber(state:GetAttribute("MinLevel")) or 0)
		end
		chipLabel.Text = text
	end
	if beamOn(phase) then
		waypoint:SetTarget(craterPos(), "🌋 VOLCANO")
	else
		waypoint:SetTarget(nil)
	end
end

local function buildChip()
	local b: TextButton = Theme.new("TextButton", {
		Name = "VolcanoChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = GLASS_BG,
		BackgroundTransparency = 0.22,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 8,
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = b })
	Theme.Corner(b, 11)
	Theme.Stroke(b, LAVA, 1, 0.2)
	chipLabel = Theme.Label({
		Text = "",
		Font = Theme.FontBody,
		TextSize = 11,
		TextStrokeTransparency = 0.85,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		Parent = b,
	})
	b.Activated:Connect(function()
		beamChoice = not beamOn(lastPhase)
		Theme.PlaySound("Click", 0.4)
		refresh()
	end)
	chip = b
end

function Volcano.Init(c: any)
	ctx = c
	waypoint = Waypoint.new(LAVA)
	buildChip()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("VolcanoState") :: Configuration
		Remotes.Event("VolcanoThrow").OnClientEvent:Connect(onThrow)
		RunService.RenderStepped:Connect(drawThrown)
		while true do
			refresh()
			task.wait(0.2)
		end
	end)
end

return Volcano
