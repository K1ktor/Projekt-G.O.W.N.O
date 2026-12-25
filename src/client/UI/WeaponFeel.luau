-- WeaponFeel: the "meat" shared by all weapons. Body animations written straight into the joints (no uploaded
-- animations), hit stop, camera kick, impact effects, and the launch of the local player when they get knocked.
-- Everything here is visual or moves only the local character; the server decides who gets hit.
--   Play(char, style, speed?)            one-shot animation, see STYLES
--   Hold(char, style?, alpha?)           pose held until Hold(char, nil); alpha 0..1 = how far into it (charging)
--   HitStop(char, seconds)               freezes the character's animations for a moment
--   Kick(power 0..1) ; Punch(fov, t)     camera shake (adds up, fades) ; short zoom (negative = in)
--   Impact(pos, power, color?)           spark burst + ring in the world
--   Far(pos) -> boolean                 too far from my camera to draw anything
--   Word(pos, text, color?, size?)       cartoon word that floats up
--   StandUp(hum, root)                   local character back on its feet
--   Flash(char, color?, t?)              the character lights up
--   Trail(part, seconds, color, width?)  swoosh behind a moving part
--   Launch(velocity, spin?)              throw the local character (they keep network ownership)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Feel = {}
local ctx: any
local localPlayer = Players.LocalPlayer

local function A(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y or 0), math.rad(z or 0))
end

-- Offsets on top of the normal animation. A held tool already keeps the right arm straight ahead:
-- +X lifts it, -X lowers it, +Y / -Y turns it (and the waist) left / right.
-- Keys = { time, { Joint = CFrame }, easing? }. Before the first key: rest. The last key must be {}.
local STYLES: { [string]: { { any } } } = {
	SlapLight = {
		{ 0.07, { RightShoulder = A(10, -75), Waist = A(0, -30) } },
		{ 0.14, { RightShoulder = A(-5, 65), Waist = A(-5, 30) } },
		{ 0.2, { RightShoulder = A(-10, 75), Waist = A(-5, 34) } },
		{ 0.36, {} },
	},
	SlapHeavy = {
		{ 0.05, { RightShoulder = A(25, -100), Waist = A(5, -50), LeftShoulder = A(40, 0, -30) } },
		{ 0.13, { RightShoulder = A(-5, 85), Waist = A(-12, 55), LeftShoulder = A(-30, 0, -40) } },
		{ 0.32, { RightShoulder = A(-15, 100), Waist = A(-14, 62), LeftShoulder = A(-35, 0, -40) } },
		{ 0.6, {} },
	},
	Overhead = {
		{ 0.1, { RightShoulder = A(95), LeftShoulder = A(150), Waist = A(18) } },
		{ 0.18, { RightShoulder = A(-50), LeftShoulder = A(35), Waist = A(-28) } },
		{ 0.34, { RightShoulder = A(-55), LeftShoulder = A(30), Waist = A(-30) } },
		{ 0.55, {} },
	},
	Slam = {
		{ 0.08, { RightShoulder = A(-65), LeftShoulder = A(20), Waist = A(-40), Neck = A(15) } },
		{ 0.4, { RightShoulder = A(-65), LeftShoulder = A(20), Waist = A(-42), Neck = A(15) } },
		{ 0.7, {} },
	},
	Recoil = {
		{ 0.04, { RightShoulder = A(16), RightElbow = A(22), Waist = A(4) } },
		{ 0.24, {} },
	},
	RecoilHeavy = {
		{ 0.05, { RightShoulder = A(48), RightElbow = A(35), Waist = A(16, -12), LeftShoulder = A(30) } },
		{ 0.16, { RightShoulder = A(40), RightElbow = A(28), Waist = A(13, -10), LeftShoulder = A(25) } },
		{ 0.5, {} },
	},
	Throw = {
		{ 0.12, { RightShoulder = A(110, -20), Waist = A(14, -30), LeftShoulder = A(60) } },
		{ 0.22, { RightShoulder = A(-40, 20), Waist = A(-16, 25) } },
		{ 0.34, { RightShoulder = A(-50, 25), Waist = A(-18, 28) } },
		{ 0.52, {} },
	},
	Place = {
		{ 0.1, { RightShoulder = A(-60), LeftShoulder = A(35), Waist = A(-45) } },
		{ 0.2, { RightShoulder = A(-65), LeftShoulder = A(35), Waist = A(-48) } },
		{ 0.4, {} },
	},
	Flinch = {
		{ 0.05, { Waist = A(18, 14), Neck = A(22) } },
		{ 0.28, {} },
	},
	-- poses for Hold
	WindUp = { { 1, { RightShoulder = A(20, -95), Waist = A(4, -45), LeftShoulder = A(35, 0, -25) } }, { 2, {} } },
	OverheadHold = { { 1, { RightShoulder = A(95), LeftShoulder = A(150), Waist = A(18) } }, { 2, {} } },
	Guard = { { 1, { RightShoulder = A(35, 45), RightElbow = A(45), Waist = A(-6, 15), LeftShoulder = A(85, 0, 15) } }, { 2, {} } },
	Brace = { { 1, { Waist = A(10, -10), LeftShoulder = A(75, 0, 20), RightElbow = A(10) } }, { 2, {} } },
	Hang = { { 1, { RightShoulder = A(70), LeftShoulder = A(-15, 0, -35), Waist = A(-8) } }, { 2, {} } },
}
Feel.Styles = STYLES

----------------------------------------------------------------------
-- joints
----------------------------------------------------------------------
local JOINT_NAMES = { "RightShoulder", "RightElbow", "LeftShoulder", "LeftElbow", "Waist", "Neck" }
local R6 = { RightShoulder = "Right Shoulder", LeftShoulder = "Left Shoulder", Neck = "Neck" }

type JointState = { Joint: any, R6: string?, Written: CFrame?, Base: CFrame }
type Body = {
	Char: Model,
	Joints: { [string]: JointState },
	Style: any?,
	T: number,
	Speed: number,
	Hold: any?,
	HoldAlpha: number,
	HoldShown: number, -- eased towards HoldAlpha
	FreezeUntil: number,
	Tracks: { { Track: AnimationTrack, Speed: number } }?,
}
local bodies: { [Model]: Body } = {}

local function findJoints(char: Model): { [string]: JointState }
	local out = {}
	for _, d in char:GetDescendants() do
		if d:IsA("Motor6D") or d.ClassName == "AnimationConstraint" then
			for _, name in JOINT_NAMES do
				if d.Name == name and not out[name] then
					out[name] = { Joint = d, R6 = if d.Parent and d.Parent.Name == "Torso" then name else nil, Written = nil, Base = CFrame.new() }
				elseif R6[name] == d.Name then
					out[name] = { Joint = d, R6 = name, Written = nil, Base = CFrame.new() }
				end
			end
		end
	end
	return out
end

local function body(char: Model): Body
	local b = bodies[char]
	if not b then
		b = { Char = char, Joints = findJoints(char), Style = nil, T = 0, Speed = 1, Hold = nil, HoldAlpha = 0, HoldShown = 0, FreezeUntil = 0, Tracks = nil }
		bodies[char] = b
	end
	return b
end

-- R6 shoulders are turned by 90 degrees: lifting the arm is a turn around Z there
local function adapt(state: JointState, offset: CFrame): CFrame
	if not state.R6 then
		return offset
	end
	local x, y = offset:ToOrientation()
	if state.R6 == "RightShoulder" then
		return CFrame.Angles(0, y, x)
	elseif state.R6 == "LeftShoulder" then
		return CFrame.Angles(0, y, -x)
	end
	return CFrame.new()
end

local REST: { [string]: CFrame } = {}
local function sample(keys: { { any } }, t: number): { [string]: CFrame }
	local prevT, prev = 0, REST
	for _, key in keys do
		if t <= key[1] then
			local a = (t - prevT) / math.max(key[1] - prevT, 1e-3)
			a = 1 - (1 - a) * (1 - a)
			local out = {}
			for _, name in JOINT_NAMES do
				local from, to = prev[name], key[2][name]
				if from or to then
					out[name] = (from or CFrame.new()):Lerp(to or CFrame.new(), a)
				end
			end
			return out
		end
		prevT, prev = key[1], key[2]
	end
	return REST
end
Feel.Sample = sample

local function thaw(b: Body)
	if b.Tracks then
		for _, e in b.Tracks do
			e.Track:AdjustSpeed(e.Speed)
		end
		b.Tracks = nil
	end
end

local function step(dt: number)
	local now = os.clock()
	for char, b in bodies do
		if not char.Parent then
			bodies[char] = nil
			continue
		end
		local frozen = now < b.FreezeUntil
		if not frozen then
			thaw(b)
			b.T += dt * b.Speed
			b.HoldShown += (b.HoldAlpha - b.HoldShown) * math.min(1, dt * 18)
		end
		local pose = REST
		if b.Style then
			local keys = b.Style
			if b.T >= keys[#keys][1] then
				b.Style = nil
			else
				pose = sample(keys, b.T)
			end
		end
		if not b.Style and b.Hold then
			if b.HoldAlpha <= 0 and b.HoldShown < 0.02 then
				b.Hold = nil
			else
				pose = sample(b.Hold, b.HoldShown)
			end
		end
		for name, state in b.Joints do
			local offset = pose[name]
			if offset or state.Written then
				local joint = state.Joint
				-- the Animator writes a new pose every frame, but skips far or throttled characters:
				-- then our own last value is still there and must not be stacked
				local current = joint.Transform
				local base = if state.Written and current == state.Written then state.Base else current
				if offset then
					local value = adapt(state, offset) * base -- in the shoulder's own space, so Y turns the raised arm sideways
					joint.Transform = value
					state.Base = base
					state.Written = joint.Transform
				else
					if state.Written and current == state.Written then
						joint.Transform = base
					end
					state.Written = nil
				end
			end
		end
		if not b.Style and not b.Hold and not frozen then
			local busy = false
			for _, state in b.Joints do
				busy = busy or state.Written ~= nil
			end
			if not busy then
				bodies[char] = nil
			end
		end
	end
end

function Feel.Play(char: Model?, style: string, speed: number?)
	local keys = STYLES[style]
	if not char or not keys then
		return
	end
	local b = body(char)
	b.Style, b.T, b.Speed = keys, 0, speed or 1
	b.Hold, b.HoldAlpha = nil, 0
end

function Feel.Hold(char: Model?, style: string?, alpha: number?)
	if not char then
		return
	end
	if not style then
		local b = bodies[char]
		if b then
			b.HoldAlpha = 0
		end
		return
	end
	local keys = STYLES[style]
	if not keys then
		return
	end
	local b = body(char)
	if b.Hold ~= keys then
		b.Hold, b.HoldShown = keys, 0
	end
	b.HoldAlpha = math.clamp(alpha or 1, 0.01, 1)
end

function Feel.HitStop(char: Model?, seconds: number)
	if not char or not char.Parent or not char:FindFirstChildOfClass("Humanoid") then
		return
	end
	local b = body(char)
	b.FreezeUntil = math.max(b.FreezeUntil, os.clock() + math.min(seconds, 0.2))
	if not b.Tracks then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local animator = hum and hum:FindFirstChildOfClass("Animator")
		b.Tracks = {}
		if animator then
			for _, track in animator:GetPlayingAnimationTracks() do
				table.insert(b.Tracks :: any, { Track = track, Speed = track.Speed })
				track:AdjustSpeed(0)
			end
		end
	end
end

----------------------------------------------------------------------
-- camera
----------------------------------------------------------------------
local trauma = 0
local fovOffset, fovApplied = 0, 0
local fovFade = 0.2

function Feel.Kick(power: number)
	trauma = math.min(1, trauma + math.clamp(power, 0, 1) * 0.6)
end

function Feel.Punch(fov: number, seconds: number?)
	fovOffset = math.clamp(fov, -15, 15)
	fovFade = seconds or 0.2
end

local function cameraStep(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	-- a cutscene owns the camera: hands off, and forget what we added
	if cam.CameraType ~= Enum.CameraType.Custom or (ctx.IsOpeningCrate and ctx.IsOpeningCrate()) then
		trauma, fovOffset, fovApplied = 0, 0, 0
		return
	end
	if trauma > 0 then
		local k = trauma * trauma
		local t = os.clock() * 22
		cam.CFrame *= A(math.noise(t, 1) * 5 * k, math.noise(t, 2) * 5 * k, math.noise(t, 3) * 6 * k)
		trauma = math.max(0, trauma - dt * 2.4)
	end
	if fovOffset ~= 0 or fovApplied ~= 0 then
		local base = cam.FieldOfView - fovApplied
		fovOffset *= math.max(0, 1 - dt / fovFade * 3)
		if math.abs(fovOffset) < 0.1 then
			fovOffset = 0
		end
		cam.FieldOfView = base + fovOffset
		fovApplied = fovOffset
	end
end

----------------------------------------------------------------------
-- world effects
----------------------------------------------------------------------
local function fxPart(shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, transparency: number): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = workspace.CurrentCamera -- client only, ignored by the server's CombatFX folder
	return p
end
Feel.Part = fxPart

local function tween(inst: Instance, t: number, goal: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end
Feel.Tween = tween

function Feel.Impact(pos: Vector3, power: number, color: Color3?)
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - pos).Magnitude > 250 then
		return
	end
	local c = color or Color3.fromRGB(255, 225, 90)
	local size = 2 + power * 7
	local core = fxPart(Enum.PartType.Ball, Vector3.one * size * 0.35, CFrame.new(pos), Color3.new(1, 1, 1), 0)
	tween(core, 0.12 + power * 0.08, { Size = Vector3.one * size, Transparency = 1 })
	Debris:AddItem(core, 0.3)
	-- ring facing the camera
	local ring = fxPart(Enum.PartType.Cylinder, Vector3.new(0.15, size * 0.4, size * 0.4), CFrame.lookAt(pos, cam.CFrame.Position) * A(0, 90), c, 0.35)
	tween(ring, 0.22 + power * 0.12, { Size = Vector3.new(0.05, size * 2, size * 2), Transparency = 1 })
	Debris:AddItem(ring, 0.5)
	for _ = 1, math.floor(4 + power * 10) do
		local dir = Random.new():NextUnitVector()
		local len = 0.8 + power * 1.8
		local spark = fxPart(Enum.PartType.Block, Vector3.new(0.18, 0.18, len), CFrame.lookAt(pos, pos + dir), c, 0)
		tween(spark, 0.2 + power * 0.15, { CFrame = CFrame.lookAt(pos, pos + dir) + dir * size * 1.3, Size = Vector3.new(0.04, 0.04, len * 0.4), Transparency = 0.4 })
		Debris:AddItem(spark, 0.4)
	end
end

-- other islands are thousands of studs away
function Feel.Far(pos: Vector3): boolean
	local cam = workspace.CurrentCamera
	return cam == nil or (cam.CFrame.Position - pos).Magnitude > 450
end

-- a cartoon word that jumps out of the world
function Feel.Word(pos: Vector3, text: string, color: Color3?, size: number?)
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - pos).Magnitude > 200 then
		return
	end
	local height = size or 2.2
	local holder = fxPart(Enum.PartType.Block, Vector3.one * 0.2, CFrame.new(pos), Color3.new(1, 1, 1), 1)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(height * 5, height)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color or Color3.fromRGB(255, 225, 90)
	label.TextStrokeTransparency = 0
	label.Rotation = math.random(-10, 10)
	label.Parent = gui
	gui.Parent = holder
	tween(holder, 0.9, { CFrame = CFrame.new(pos + Vector3.new(0, 4, 0)) })
	tween(label, 0.9, { TextTransparency = 1, TextStrokeTransparency = 1 })
	Debris:AddItem(holder, 1)
end

function Feel.Flash(char: Instance?, color: Color3?, seconds: number?)
	if not char or not char.Parent then
		return
	end
	local h = Instance.new("Highlight")
	h.FillColor = color or Color3.new(1, 1, 1)
	h.FillTransparency = 0.15
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Adornee = char
	h.Parent = workspace.CurrentCamera
	local t = seconds or 0.16
	tween(h, t, { FillTransparency = 1 })
	Debris:AddItem(h, t + 0.05)
end

function Feel.Trail(part: BasePart?, seconds: number, color: Color3, width: number?)
	if not part or not part.Parent then
		return
	end
	local half = (width or 1.6) / 2
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, half, 0), Vector3.new(0, -half, 0)
	a0.Parent, a1.Parent = part, part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.22
	trail.LightEmission = 0.7
	trail.FaceCamera = false
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	trail.Transparency = NumberSequence.new(0.15, 1)
	trail.Parent = part
	task.delay(seconds, function()
		trail.Enabled = false
	end)
	for _, inst in { trail, a0, a1 } :: { Instance } do
		Debris:AddItem(inst, seconds + 0.4)
	end
end

----------------------------------------------------------------------
-- the local player gets thrown / knocked
----------------------------------------------------------------------
local knockToken = 0

function Feel.Launch(velocity: Vector3, spin: Vector3?)
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or root.Anchored then
		return
	end
	root.AssemblyLinearVelocity = velocity
	if spin then
		root.AssemblyAngularVelocity = spin
	end
	if velocity.Magnitude > 70 then
		Feel.Trail(root, 0.8, Color3.fromRGB(255, 230, 90), 3)
	end
end

-- the local character gets back on its feet after lying or floating around
function Feel.StandUp(hum: Humanoid, root: BasePart)
	hum.PlatformStand = false
	root.AssemblyAngularVelocity = Vector3.zero
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
	local pos = root.Position + Vector3.new(0, 1, 0)
	root.CFrame = CFrame.lookAt(pos, pos + flat)
	hum:ChangeState(Enum.HumanoidStateType.GettingUp)
end

local function knocked(seconds: any, launch: any, spin: any)
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or typeof(launch) ~= "Vector3" then
		return
	end
	knockToken += 1
	local token = knockToken
	hum.PlatformStand = true
	Feel.Hold(char, nil)
	Feel.Launch(launch, if typeof(spin) == "Vector3" then spin else nil)
	task.delay(seconds, function()
		if token ~= knockToken or localPlayer.Character ~= char or hum.Health <= 0 or not root.Parent then
			return
		end
		Feel.StandUp(hum, root)
	end)
end

-- Core effects sent by CombatService (Remote WeaponFx, weaponId "Core")
function Feel.OnCore(kind: string, attacker: Player?, data: any)
	if kind == "Push" and typeof(data.Velocity) == "Vector3" then
		Feel.Launch(data.Velocity)
	elseif kind == "Swing" then
		Feel.Play(attacker and attacker.Character, tostring(data.Style))
	elseif kind == "Impact" and typeof(data.Pos) == "Vector3" then
		local power = tonumber(data.Power) or 0.3
		Feel.Impact(data.Pos, power)
		local char = data.Char
		if typeof(char) == "Instance" and char:IsA("Model") then
			Feel.Flash(char)
			Feel.HitStop(char, 0.05 + power * 0.07)
			if char == localPlayer.Character then
				Feel.Kick(0.3 + power * 0.7)
			elseif power < 0.35 and char:FindFirstChildOfClass("Humanoid") and not char:GetAttribute("Knocked") then
				Feel.Play(char, "Flinch")
			end
		end
	end
end

-- the attacker's side of a landed hit (HitConfirm)
function Feel.Landed(power: number)
	Feel.HitStop(localPlayer.Character, 0.05 + power * 0.07)
	Feel.Kick(0.2 + power * 0.6)
	if power >= 0.6 then
		Feel.Punch(-7, 0.25)
	end
end

function Feel.Init(c: any)
	ctx = c
	RunService.Stepped:Connect(function(_, dt)
		step(dt)
	end) -- after the Animator, before physics
	RunService:BindToRenderStep("WeaponFeelCamera", Enum.RenderPriority.Camera.Value + 2, cameraStep)
	task.spawn(function()
		local Remotes = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Remotes"))
		Remotes.Event("Knocked").OnClientEvent:Connect(knocked)
	end)
end

return Feel
