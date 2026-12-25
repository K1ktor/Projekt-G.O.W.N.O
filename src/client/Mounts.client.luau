-- Mounts.client: draws the mounts of everybody (MountService sets the attribute Mount on the characters), poses the
-- riders, and gives MY mount its odd way of moving. Models, poses and numbers: Shared/Mounts. Button and shop: UI/Mounts.
--   * The mount is local: anchored parts that follow the rider's root, no collisions, one BulkMoveTo per frame.
--   * The rider keeps their own Humanoid. Steering below only changes MY WalkSpeed / JumpPower / direction, and puts
--     them back when the attribute goes away (unless somebody else changed them meanwhile).
--   * The wild potato (workspace.WildPotato) is drawn here too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("Mounts"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local MountModel = require(script.Parent:WaitForChild("UI"):WaitForChild("MountModel"))

local me = Players.LocalPlayer
local rng = Random.new()

local SEE = 260 -- studs from the camera
local HEAR = 60
local FADE = 0.2 -- s, rider's pose
local SPIN_TIME = 0.65

local folder = Instance.new("Folder")
folder.Name = "Mounts"
folder.Parent = Workspace

type JointState = { Joint: any, Written: CFrame?, Base: CFrame }
type Actor = {
	Def: Plan.Mount, Char: Model, UserId: number,
	Model: MountModel.Built,
	State: Plan.State,
	Pos: Vector3?, Tilt: Vector3, Yaw: number,
	SpinAt: number, VoiceAt: number, Sneezing: boolean, Grounded: boolean, UpBefore: number,
	Trail: Trail?,
}
type Rider = { Char: Model, Joints: { [string]: JointState }, Weight: number, Pose: { [string]: CFrame }, FoundAt: number }
local actors: { [Model]: Actor } = {}
local riders: { [Model]: Rider } = {}

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Exclude
rays.RespectCanCollide = true
local raysAt = -math.huge

local function parts(char: Model): (BasePart?, Humanoid?)
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not hum then
		return nil, nil
	end
	return root, hum
end

-- from the middle of the root to the ground
local function standing(hum: Humanoid, root: BasePart): number
	return (if hum.RigType == Enum.HumanoidRigType.R6 then 2 else 0) + hum.HipHeight + root.Size.Y / 2
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------
local function puff(at: Vector3)
	if me:GetAttribute("FxQuality") == "Off" then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = Workspace.Terrain
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(240, 236, 226))
	e.Size = NumberSequence.new(1.6, 3.4)
	e.Transparency = NumberSequence.new(0.35, 1)
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(4, 9)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Enabled = false
	e.Parent = a
	e:Emit(14)
	task.delay(1, function()
		a:Destroy()
	end)
end

-- the snail leaves slime
local function slime(root: BasePart): Trail
	local function edge(x: number): Attachment
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(x, 0.12, 2)
		a.Parent = root
		return a
	end
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = edge(-1), edge(1)
	t.Color = ColorSequence.new(Color3.fromRGB(190, 240, 90))
	t.Transparency = NumberSequence.new(0.35, 1)
	t.Lifetime = 3
	t.MinLength = 0.5
	t.LightInfluence = 1
	t.Parent = root
	return t
end

----------------------------------------------------------------------
-- Everybody's mounts
----------------------------------------------------------------------
local function drop(char: Model)
	local a = actors[char]
	if a then
		actors[char] = nil
		if a.Pos and a.Model.Model.Parent then
			puff(a.Pos)
		end
		a.Model.Model:Destroy()
	end
end

local function sync(player: Player, char: Model)
	local id = char:GetAttribute("Mount")
	local def = if type(id) == "string" then Plan.ById[id] else nil
	local a = actors[char]
	if a and a.Def == def then
		return
	end
	drop(char)
	if not def then
		return
	end
	local built = MountModel.Build(def.Id)
	actors[char] = {
		Def = def, Char = char, UserId = player.UserId, Model = built, State = Plan.NewState(), Pos = nil, Tilt = Vector3.yAxis, Yaw = 0,
		SpinAt = -math.huge, VoiceAt = os.clock() + rng:NextNumber(5, 10), Sneezing = false, Grounded = true, UpBefore = 0,
		Trail = if def.Id == "snail" then slime(built.Root) else nil,
	}
end

local function hook(player: Player)
	local function onChar(char: Model)
		char:GetAttributeChangedSignal("Mount"):Connect(function()
			sync(player, char)
		end)
		sync(player, char)
	end
	player.CharacterAdded:Connect(onChar)
	if player.Character then
		onChar(player.Character)
	end
end
for _, p in Players:GetPlayers() do
	hook(p)
end
Players.PlayerAdded:Connect(hook)

local function draw(a: Actor, dt: number, eye: Vector3)
	local root, hum = parts(a.Char)
	if not root or not hum or not a.Char:IsDescendantOf(Workspace) then
		a.Model.Model.Parent = nil
		return
	end
	local pos = root.Position
	local far = (pos - eye).Magnitude
	if far > SEE then
		a.Model.Model.Parent = nil
		a.Pos = nil
		return
	end
	local now = os.clock()
	local s = a.State
	local feet = pos - Vector3.new(0, standing(hum, root), 0)
	local last = a.Pos or feet
	a.Pos = feet
	local d = feet - last
	local way = Vector3.new(d.X, 0, d.Z).Magnitude
	if way > 30 or dt <= 0 then -- a teleport
		way = 0
		d = Vector3.zero
	end
	s.Time = now
	s.Way += way
	s.Speed += (way / math.max(dt, 1 / 240) - s.Speed) * math.min(1, dt * 10)
	s.Up += (d.Y / math.max(dt, 1 / 240) - s.Up) * math.min(1, dt * 15)

	-- the ground: slope and jumps
	local hit = Workspace:Raycast(feet + Vector3.new(0, 2, 0), Vector3.new(0, -4, 0), rays)
	local grounded = hit ~= nil and feet.Y - hit.Position.Y < 0.9
	s.Air = math.clamp(s.Air + (if grounded then -dt else dt) * 7, 0, 1)
	a.Tilt = a.Tilt:Lerp(if hit and hit.Normal.Y > 0.7 then hit.Normal else Vector3.yAxis, math.min(1, dt * 8)).Unit
	if a.Grounded and not grounded then
		if a.Def.Id == "chair" and s.Up > 12 then
			a.SpinAt = now
		end
		if s.Up > 12 and far < HEAR and (a.Def.Id == "stick" or a.Def.Id == "chair" or (a.Def.Id == "frog" and now > a.VoiceAt)) then
			Sounds.PlayAt(a.Def.Voice, a.Model.Root)
			a.VoiceAt = now + 3
		end
	end
	a.Grounded = grounded
	local spin = math.clamp((now - a.SpinAt) / SPIN_TIME, 0, 1)
	s.Spin = (1 - (1 - spin) ^ 2) * 2 * math.pi

	if a.Def.Id == "snail" then
		local mood, k = Plan.SneezeAt(Workspace:GetServerTimeNow(), a.UserId)
		s.Wind = if mood == "Wind" then k else 0
		s.Boost = if mood == "Boost" then 1 - k else 0
		local sneezing = mood == "Boost"
		if sneezing and not a.Sneezing and far < HEAR then
			Sounds.PlayAt(a.Def.Voice, a.Model.Root)
			puff((root.CFrame * CFrame.new(0, 0.5 - standing(hum, root), -5)).Position)
		end
		a.Sneezing = sneezing
	elseif now > a.VoiceAt then
		a.VoiceAt = now + rng:NextNumber(8, 16)
		if far < HEAR and a.Def.Id ~= "stick" and a.Def.Id ~= "chair" then
			Sounds.PlayAt(a.Def.Voice, a.Model.Root)
		end
	end

	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
	local right = flat:Cross(a.Tilt).Unit
	local at = CFrame.fromMatrix(feet, right, a.Tilt, -a.Tilt:Cross(right).Unit)
	if a.Trail then
		a.Trail.Enabled = grounded and far < 120 and me:GetAttribute("FxQuality") ~= "Off"
	end
	MountModel.Move(a.Model, at, Plan.Pose(a.Def.Id, s))
	a.Model.Model.Parent = folder
end

----------------------------------------------------------------------
-- The wild potato
----------------------------------------------------------------------
local wildBuilt: MountModel.Built? = nil
local wildLabel: TextLabel? = nil
local wildState = Plan.NewState()
local wildPos: Vector3? = nil
local wildYaw = 0

local function buildWild(): MountModel.Built
	local built = MountModel.Build("potato")
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(200, 40)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 6.5, 0)
	bb.MaxDistance = 260
	bb.LightInfluence = 0
	bb.AlwaysOnTop = true
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.LuckiestGuy
	l.TextScaled = true
	l.TextColor3 = Color3.fromRGB(255, 225, 130)
	l.TextStrokeTransparency = 0
	l.Parent = bb
	bb.Parent = built.Root
	wildLabel = l
	return built
end

local function drawWild(eye: Vector3)
	local info = Workspace:FindFirstChild(Plan.Wild.Tag)
	local from, to = info and info:GetAttribute("From"), info and info:GetAttribute("To")
	if not info or not from or not to then
		if wildBuilt then
			if wildPos and wildBuilt.Model.Parent then
				puff(wildPos)
			end
			wildBuilt.Model:Destroy()
			wildBuilt, wildPos = nil, nil
		end
		return
	end
	local time = info:GetAttribute("Time") or 0
	local a = if time > 0 then math.clamp((Workspace:GetServerTimeNow() - (info:GetAttribute("StartAt") or 0)) / time, 0, 1) else 1
	local at = Plan.WildAt(from, to, a)
	if (at - eye).Magnitude > 700 then
		if wildBuilt then
			wildBuilt.Model.Parent = nil
		end
		wildPos = nil
		return
	end
	local built = wildBuilt or buildWild()
	wildBuilt = built
	local d = to - from
	if a < 1 and d.Magnitude > 1 then
		wildYaw = math.atan2(-d.X, -d.Z)
		wildState.Way = Vector3.new(d.X, 0, d.Z).Magnitude * a
	else
		wildState.Way = math.sin(os.clock() * 2.4) * (if info:GetAttribute("Dizzy") then 1.2 else 0.25)
	end
	wildPos = at
	if wildLabel then
		wildLabel.Text = if info:GetAttribute("Dizzy") then "DIZZY! GRAB IT!" else "WILD POTATO"
	end
	MountModel.Move(built, CFrame.new(at) * CFrame.Angles(0, wildYaw, 0), Plan.Pose("potato", wildState))
	built.Model.Parent = folder
end

----------------------------------------------------------------------
-- Riders: the same way as the dances (Emotes.client), written over the normal animation
----------------------------------------------------------------------
local function findJoints(char: Model): { [string]: JointState }
	local out = {}
	for _, d in char:GetDescendants() do
		if (d:IsA("Motor6D") or d.ClassName == "AnimationConstraint") and not out[d.Name] then
			out[d.Name] = { Joint = d, Written = nil, Base = CFrame.identity }
		end
	end
	return out
end

local function poseRiders(dt: number)
	for char, a in actors do
		local _, hum = parts(char)
		if not riders[char] and hum and hum.RigType == Enum.HumanoidRigType.R15 then
			riders[char] = { Char = char, Joints = findJoints(char), Weight = 0, Pose = {}, FoundAt = os.clock() }
		end
	end
	for char, r in riders do
		local a = actors[char]
		if not char:IsDescendantOf(Workspace) or (not a and r.Weight <= 0) then
			riders[char] = nil
			continue
		end
		r.Weight = math.clamp(r.Weight + (if a then dt else -dt) / FADE, 0, 1)
		if a and a.Model.Model.Parent then
			if not r.Joints.LeftHip and os.clock() - r.FoundAt > 1 then -- the body was still streaming in
				r.Joints, r.FoundAt = findJoints(char), os.clock()
			end
			r.Pose = Plan.RiderPose(a.Def, a.State)
		end
		for name, target in r.Pose do
			local state = r.Joints[name]
			if not state then
				continue
			end
			local joint = state.Joint
			local current = joint.Transform
			local base = if state.Written and current == state.Written then state.Base else current
			joint.Transform = base:Lerp(target, r.Weight)
			state.Base = base
			state.Written = joint.Transform
		end
	end
end

----------------------------------------------------------------------
-- My mount
----------------------------------------------------------------------
type Drive = {
	Char: Model, Hum: Humanoid, Def: Plan.Mount, Walk: number?, Jump: number?, -- what I wrote last
	Slide: Vector3, LandedAt: number, InAir: boolean, Jumped: boolean, Bounced: boolean, Flutter: number, JumpAsked: number,
}
local drive: Drive? = nil
local jumpAsked = -math.huge
local controls: any = nil

UserInputService.JumpRequest:Connect(function()
	jumpAsked = os.clock()
end)
task.spawn(function()
	local module = me:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 20)
	if module then
		local ok, got = pcall(function()
			return (require(module) :: any):GetControls()
		end)
		controls = if ok then got else nil
	end
end)

-- where the stick / WASD point, flat, length 0..1. Not Humanoid.MoveDirection: that one also holds what I set below.
local function wish(): Vector3
	local ok, raw = pcall(function()
		return controls:GetMoveVector()
	end)
	if not ok or typeof(raw) ~= "Vector3" or raw.Magnitude < 0.05 then
		return Vector3.zero
	end
	local look = Workspace.CurrentCamera.CFrame.LookVector
	local ahead = Vector3.new(look.X, 0, look.Z)
	ahead = if ahead.Magnitude > 0.01 then ahead.Unit else Vector3.new(0, 0, -1)
	local v = ahead * -raw.Z + ahead:Cross(Vector3.yAxis) * raw.X
	return if v.Magnitude > 1 then v.Unit else v
end

local function setWalk(d: Drive, v: number)
	d.Hum.WalkSpeed = v
	d.Walk = d.Hum.WalkSpeed
end
local function setJump(d: Drive, v: number)
	d.Hum.JumpPower = v
	d.Jump = d.Hum.JumpPower
end

local function letGo()
	local d = drive
	drive = nil
	if not d or not d.Hum.Parent then
		return
	end
	if d.Walk and d.Hum.WalkSpeed == d.Walk then
		d.Hum.WalkSpeed = tonumber(d.Char:GetAttribute("MountWalk")) or d.Hum.WalkSpeed
	end
	if d.Jump and d.Hum.JumpPower == d.Jump then
		d.Hum.JumpPower = tonumber(d.Char:GetAttribute("MountFoot")) or d.Hum.JumpPower
	end
end

local function steer(dt: number)
	local char = me.Character
	local a = if char then actors[char] else nil
	local id = if char then char:GetAttribute("Mount") else nil
	if not char or not a or id ~= a.Def.Id then
		letGo()
		return
	end
	local root, hum = parts(char)
	if not root or not hum or root.Anchored or hum.SeatPart or hum.Health <= 0 or char:GetAttribute("Knocked") then
		return
	end
	local d = drive
	if not d or d.Char ~= char or d.Def ~= a.Def then
		letGo()
		local v = root.AssemblyLinearVelocity
		d = {
			Char = char, Hum = hum, Def = a.Def, Walk = nil, Jump = nil, Slide = Vector3.new(v.X, 0, v.Z), LandedAt = 0,
			InAir = false, Jumped = false, Bounced = true, Flutter = 0, JumpAsked = 0,
		} :: Drive
		drive = d
	end
	assert(d)
	local now = os.clock()
	local max = tonumber(char:GetAttribute("MountSpeed")) or 20
	local jump = tonumber(char:GetAttribute("MountJump")) or 50
	local air = hum.FloorMaterial == Enum.Material.Air
	local landed = d.InAir and not air
	if air and not d.InAir then
		d.Jumped = now - jumpAsked < 0.3
		d.Flutter = 0
	end
	if landed then
		d.LandedAt = now
	end
	d.InAir = air
	local kind = d.Def.Id

	if kind == "chair" or kind == "potato" then
		if not controls then
			return -- no way to know the stick: it drives like a normal walk
		end
		local v = root.AssemblyLinearVelocity
		local real = Vector3.new(v.X, 0, v.Z)
		if real.Magnitude < d.Slide.Magnitude * 0.5 then -- stopped by a wall
			d.Slide = d.Slide:Lerp(real, math.min(1, dt * 8))
		end
		d.Slide = Plan.GlideStep(kind, d.Slide, wish(), max, dt)
		if d.Slide.Magnitude > 0.8 then
			setWalk(d, d.Slide.Magnitude)
			hum:Move(d.Slide.Unit, false)
		else
			setWalk(d, 4) -- the first push
		end
	elseif kind == "snail" then
		local mood, k = Plan.SneezeAt(Workspace:GetServerTimeNow(), me.UserId)
		setWalk(d, if mood == "Boost" then max + (Plan.Sneeze.Speed - max) * math.sqrt(1 - k) elseif mood == "Wind" then max * 0.5 else max)
	elseif kind == "frog" then
		if air then
			setWalk(d, max)
		else
			local asked = now - jumpAsked < 0.15 or hum.Jump
			setJump(d, if asked then jump else Plan.Hop.Power)
			setWalk(d, if now - d.LandedAt < Plan.Hop.Rest then 5 else max)
			if hum.MoveDirection.Magnitude > 0.1 and now - d.LandedAt >= Plan.Hop.Rest then
				hum.Jump = true
			end
		end
	elseif kind == "chicken" then
		local v = root.AssemblyLinearVelocity
		if air and hum.Jump and v.Y < -Plan.Flutter.Fall and d.Flutter < Plan.Flutter.Seconds then
			d.Flutter += dt
			root.AssemblyLinearVelocity = Vector3.new(v.X, -Plan.Flutter.Fall, v.Z)
		end
	elseif kind == "bed" and landed then
		if d.Jumped and not d.Bounced then
			d.Bounced = true
			task.defer(function()
				hum:ChangeState(Enum.HumanoidStateType.Jumping) -- this state writes its own velocity first
				task.wait()
				local v = root.AssemblyLinearVelocity
				if drive == d and root.Parent then
					root.AssemblyLinearVelocity = Vector3.new(v.X, Plan.Bounce, v.Z)
				end
			end)
		else
			d.Bounced = false
		end
	end
end

----------------------------------------------------------------------
-- Loops
----------------------------------------------------------------------
-- right after Roblox's own controls wrote the direction of this frame
RunService:BindToRenderStep("MountSteer", Enum.RenderPriority.Input.Value + 5, function(dt: number)
	if drive or next(actors) then
		steer(dt)
	end
end)

RunService.Stepped:Connect(function(_, dt)
	poseRiders(dt) -- after the Animator, before physics
end)

RunService:BindToRenderStep("MountDraw", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local eye = Workspace.CurrentCamera.CFrame.Position
	drawWild(eye)
	if next(actors) == nil then
		return
	end
	local now = os.clock()
	if now - raysAt > 1 then
		raysAt = now
		local chars: { Instance } = { folder }
		for _, p in Players:GetPlayers() do
			if p.Character then
				table.insert(chars, p.Character)
			end
		end
		rays.FilterDescendantsInstances = chars
	end
	for char, a in actors do
		if not char.Parent then
			drop(char)
		else
			draw(a, dt, eye)
		end
	end
end)
