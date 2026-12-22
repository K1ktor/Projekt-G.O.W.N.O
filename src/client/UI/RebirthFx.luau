-- RebirthFx: draws a rebirth for everybody on the server (remote RebirthFx from RebirthService).
--   Charge: the character rises and shakes, energy is sucked into a growing orb, rings close in on the ground.
--   Boom:   the orb bursts, a shockwave runs over the whole map, a light pillar shows the place from any
--           island, the sky takes the player's colour for a moment. More rebirths = bigger explosion.
-- The character is anchored by the server at ground level; the lift is local, on every client.
-- Follows Settings "Effects" (FxQuality): Low = fewer particles and no screen shake for other people's
-- rebirths, Off = only the lift and a quiet sound. My own banner, coins and flash are in UI/Juice.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local RebirthFx = {}

local R = Config.Rebirth
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 200, 60)
local FLAT = CFrame.Angles(math.rad(90), 0, 0) -- cylinder adornments point along Z
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cylinder parts point along X
local WAVE_RADIUS = 1500
local PILLAR_HEIGHT = 2000
local NEAR = 400 -- charging is drawn only this close

-- arms spread and lifted, head and chest thrown back (same convention as POSES in AuraFarm.client)
local POSE = {
	{ "UpperTorso", "Waist", CFrame.Angles(math.rad(12), 0, 0) },
	{ "Head", "Neck", CFrame.Angles(math.rad(20), 0, 0) },
	{ "RightUpperArm", "RightShoulder", CFrame.Angles(0, 0, math.rad(70)) },
	{ "LeftUpperArm", "LeftShoulder", CFrame.Angles(0, 0, math.rad(-70)) },
}

type Info = { Pos: Vector3, BoomAt: number, Count: number, Color: Color3 }
type Show = {
	Info: Info,
	Folder: Folder,
	Orb: BasePart?,
	Rings: { CylinderHandleAdornment },
	Root: BasePart?,
	Base: CFrame?, -- where the server keeps the root
	Motors: { { Motor: Motor6D, Pose: CFrame } },
	BoomedAt: number?,
}

local ctx: any
local shows: { [number]: Show } = {}

local function quality(): number
	local q = Players.LocalPlayer:GetAttribute("FxQuality")
	return if q == "Off" then 0 elseif q == "Low" then 1 else 2
end

local function distance(pos: Vector3): number
	local cam = workspace.CurrentCamera
	return if cam then (cam.CFrame.Position - pos).Magnitude else 0
end

local function power(count: number): number -- 1 for the first rebirth, 2 from BonusCap on
	return 1 + math.clamp((count - 1) / math.max(1, R.BonusCap - 1), 0, 1)
end

local function ease(k: number): number
	return k * k * (3 - 2 * k)
end

local function part(folder: Instance, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = "RebirthFx"
	p.Shape = shape
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Size = size
	p.CFrame = cf
	p.Parent = folder
	return p
end

local function ring(folder: Instance, adornee: BasePart, color: Color3): CylinderHandleAdornment
	local r = Instance.new("CylinderHandleAdornment")
	r.Adornee = adornee
	r.CFrame = FLAT
	r.Height = 0.3
	r.Radius = 1
	r.InnerRadius = 0.5
	r.Color3 = color
	r.Transparency = 1
	r.Parent = folder
	return r
end

local function tween(inst: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(inst, TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

----------------------------------------------------------------------
-- Charge
----------------------------------------------------------------------
local function groundAnchor(s: Show): BasePart
	return part(s.Folder, Enum.PartType.Ball, Vector3.one, CFrame.new(s.Info.Pos - Vector3.new(0, 2.7, 0)), WHITE, 1)
end

local function charge(userId: number, info: Info)
	local folder = Instance.new("Folder")
	folder.Name = "RebirthFx_" .. userId
	folder.Parent = workspace
	local s: Show = { Info = info, Folder = folder, Rings = {}, Motors = {} }
	shows[userId] = s

	local p = Players:GetPlayerByUserId(userId)
	local char = p and p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if char and root and root:IsA("BasePart") then
		s.Root = root
		s.Base = root.CFrame.Rotation + info.Pos
		for _, j in POSE do
			local limb = char:FindFirstChild(j[1])
			local m = limb and limb:FindFirstChild(j[2])
			if m and m:IsA("Motor6D") then
				table.insert(s.Motors, { Motor = m, Pose = j[3] })
			end
		end
	end
	if distance(info.Pos) > NEAR then
		return
	end
	Sounds.PlayAt("RebirthCharge", info.Pos)
	local q = quality()
	if q == 0 then
		return
	end

	local orb = part(folder, Enum.PartType.Ball, Vector3.one, CFrame.new(info.Pos), info.Color, 0.75)
	s.Orb = orb
	local light = Instance.new("PointLight")
	light.Color = info.Color
	light.Range = 40
	light.Brightness = 3
	light.Parent = orb

	-- energy flying in from a big sphere (its own part: the emitter volume is the part's size)
	local source = part(folder, Enum.PartType.Ball, Vector3.one * 44, CFrame.new(info.Pos + Vector3.new(0, R.RiseHeight * 0.6, 0)), WHITE, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = SPARKLE
	pe.Color = ColorSequence.new(info.Color, WHITE)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.4, 1.4)
	pe.Transparency = NumberSequence.new(0.6, 0)
	pe.Lifetime = NumberRange.new(0.7)
	pe.Speed = NumberRange.new(30)
	pe.Shape = Enum.ParticleEmitterShape.Sphere
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	pe.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	pe.Rate = if q == 1 then 25 else 90
	pe.Parent = source

	local ground = groundAnchor(s)
	for _ = 1, if q == 1 then 1 else 3 do
		table.insert(s.Rings, ring(folder, ground, info.Color))
	end
end

----------------------------------------------------------------------
-- Boom
----------------------------------------------------------------------
local function boom(userId: number, info: Info)
	local s = shows[userId]
	if not s then -- joined in the middle of the charge
		s = { Info = info, Folder = Instance.new("Folder"), Rings = {}, Motors = {} }
		s.Folder.Name = "RebirthFx_" .. userId
		s.Folder.Parent = workspace
		shows[userId] = s
	end
	s.BoomedAt = os.clock()
	local folder, q = s.Folder, quality()
	local mine = userId == Players.LocalPlayer.UserId
	local far = distance(info.Pos)
	local closeness = 1 - math.clamp(far / 1200, 0, 1)
	local k = power(info.Count)

	Sounds.Play("RebirthBoom", { Volume = (0.25 + 0.75 * closeness) * (if q == 0 then 0.4 else 1) })
	task.delay(4, function()
		folder:Destroy()
		if shows[userId] == s then
			shows[userId] = nil
		end
	end)
	for _, child in folder:GetChildren() do
		child:Destroy()
	end
	s.Orb = nil
	table.clear(s.Rings)
	if q == 0 then
		return
	end

	local center = info.Pos + Vector3.new(0, R.RiseHeight, 0)
	local core = part(folder, Enum.PartType.Ball, Vector3.one * 10, CFrame.new(center), WHITE, 0)
	tween(core, 0.7, { Size = Vector3.one * 70 * k, Transparency = 1 })
	local blast = part(folder, Enum.PartType.Ball, Vector3.one * 14, CFrame.new(center), info.Color, 0.25)
	tween(blast, 1.4, { Size = Vector3.one * 190 * k, Transparency = 1 })

	local pillar = part(folder, Enum.PartType.Cylinder, Vector3.new(PILLAR_HEIGHT, 4, 4), CFrame.new(info.Pos + Vector3.new(0, PILLAR_HEIGHT / 2, 0)) * UPRIGHT, info.Color, 0.15)
	tween(pillar, 0.35, { Size = Vector3.new(PILLAR_HEIGHT, 26 * k, 26 * k) }, Enum.EasingStyle.Back)
	task.delay(1.2, function()
		tween(pillar, 2.2, { Size = Vector3.new(PILLAR_HEIGHT, 1, 1), Transparency = 1 })
	end)

	-- shockwaves: gold first, then the player's colour
	local ground = groundAnchor(s)
	for i, color in { GOLD, info.Color, WHITE } do
		if q == 1 and i > 1 then
			break
		end
		task.delay((i - 1) * 0.18, function()
			local r = ring(folder, ground, color)
			r.Transparency = 0.1
			r.Height = 3 / i
			tween(r, 2.6, { Radius = WAVE_RADIUS / i, InnerRadius = WAVE_RADIUS / i - 30 * k, Transparency = 1 })
		end)
	end

	local burst = part(folder, Enum.PartType.Ball, Vector3.one, CFrame.new(center), WHITE, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = SPARKLE
	pe.Color = ColorSequence.new(GOLD, info.Color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(4 * k, 0)
	pe.Speed = NumberRange.new(50 * k, 130 * k)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(1.2, 2.6)
	pe.Drag = 2
	pe.Acceleration = Vector3.new(0, -18, 0)
	pe.Rate = 0
	pe.Parent = burst
	pe:Emit(if q == 1 then 40 else 160)
	local light = Instance.new("PointLight")
	light.Color = info.Color
	light.Range = 60
	light.Brightness = 12
	light.Parent = burst
	tween(light, 1.6, { Brightness = 0 })

	-- the whole sky takes the colour, once and softly (no strobing: many players are kids)
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "RebirthTint"
	tint.TintColor = WHITE:Lerp(info.Color, 0.35 + 0.25 * closeness)
	tint.Brightness = 0.08 + 0.1 * closeness
	tint.Parent = Lighting
	tween(tint, 1.8, { TintColor = WHITE, Brightness = 0 })
	task.delay(2, function()
		tint:Destroy()
	end)
	if not mine and q == 2 then
		ctx.Effects.Shake(0.5 + 0.7 * closeness, 0.4 + 1.8 * closeness)
	end
end

local function cancel(userId: number)
	local s = shows[userId]
	if s then
		shows[userId] = nil
		s.Folder:Destroy()
		if s.Root and s.Root.Parent and s.Root.Anchored and s.Base then
			s.Root.CFrame = s.Base
		end
	end
end

----------------------------------------------------------------------
-- Every frame: lift, orb, closing rings
----------------------------------------------------------------------
-- returns lift height (studs) and how charged the player is (0..1)
local function progress(s: Show): (number, number)
	if s.BoomedAt then
		local f = math.clamp((os.clock() - s.BoomedAt) / (R.FallSeconds * 0.85), 0, 1)
		return R.RiseHeight * (1 - f * f), 0
	end
	local k = math.clamp(1 - (s.Info.BoomAt - workspace:GetServerTimeNow()) / R.ChargeSeconds, 0, 1)
	return R.RiseHeight * ease(math.min(1, k * 1.25)), k
end

local function onFrame()
	local now = os.clock()
	for _, s in shows do
		local height, k = progress(s)
		local root, base = s.Root, s.Base
		-- only while the server holds it: once released, physics owns the character
		if root and base and root.Parent and root.Anchored then
			local shake = 0.35 * k * k
			root.CFrame = base + Vector3.new(math.noise(now * 22, 1) * shake, height, math.noise(now * 22, 2) * shake)
		end
		if s.Orb then
			s.Orb.CFrame = CFrame.new(s.Info.Pos + Vector3.new(0, height, 0))
			s.Orb.Size = Vector3.one * (3 + (11 * k * k + math.sin(now * 25) * 0.5 * k) * power(s.Info.Count))
			s.Orb.Transparency = 0.8 - 0.4 * k
		end
		for i, r in s.Rings do
			local t = (now * (0.7 + k) + i / #s.Rings) % 1
			r.Radius = 2 + 26 * (1 - t)
			r.InnerRadius = r.Radius - 0.6
			r.Transparency = 1 - 0.8 * t
		end
	end
end

local function onPose()
	for _, s in shows do
		if s.Root and s.Root.Anchored then
			local _, k = progress(s)
			local w = if s.BoomedAt then 1 else math.min(1, k * 4)
			for _, m in s.Motors do
				if m.Motor.Parent then
					m.Motor.Transform = m.Motor.Transform:Lerp(m.Pose, w)
				end
			end
		end
	end
end

function RebirthFx.Init(c: any)
	ctx = c
	RunService.RenderStepped:Connect(onFrame)
	RunService.Stepped:Connect(onPose) -- after the Animator wrote its own Transform
	Remotes.Event("RebirthFx").OnClientEvent:Connect(function(userId: number, phase: string, info: Info)
		if phase == "Charge" then
			cancel(userId)
			charge(userId, info)
		elseif phase == "Boom" then
			boom(userId, info)
		else
			cancel(userId)
		end
	end)
end

return RebirthFx
