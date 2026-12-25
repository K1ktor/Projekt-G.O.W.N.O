-- Disguises.client: draws everybody who is a prop (character attribute Disguise, set by DisguiseService).
--   * The body and everything that would give it away (tag, name, particles, lights) is hidden on this client only; the
--     hitbox stays where it was. Auras, retinue and aura farming check the attribute themselves.
--   * Standing still: the prop sits on the ground like any other. Moving: it lifts up, two little legs run under it and
--     the eyes are open. Disguises.Peeking = the short peek that gives a still one away.
--   * The prop is one anchored root with everything welded to it: one CFrame write per frame.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Disguises = require(Shared:WaitForChild("Disguises"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Models = Shared:WaitForChild("Models")
local DisguiseModels = require(Models:WaitForChild("DisguiseModels"))
local ModelSpec = require(Models:WaitForChild("ModelSpec"))
local Feel = require(script.Parent:WaitForChild("UI"):WaitForChild("WeaponFeel"))

local me = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(232, 50, 60)
local COLLECT = 0.3 -- s between looks for new parts (accessories load late, a character can stream in again)
local LIFT = 0.55 -- how high the prop stands on its legs
local NEAR_CAMERA = 2.5 -- first person: the inside of a box would fill the screen
local EFFECTS = { "BillboardGui", "SurfaceGui", "ParticleEmitter", "Trail", "Beam", "Light", "Highlight", "Fire", "Smoke", "Sparkles" }

type Prop = {
	Char: Model, Id: string, Model: Model, Root: BasePart, Feet: { BasePart }, Eyes: { BasePart },
	Body: { any }, Off: { [any]: boolean }, CollectIn: number, Hum: Humanoid?, NameType: any?,
	Walk: number, Phase: number, Yaw: number?, EyesOpen: boolean?,
}
local props: { [Player]: Prop } = {}

local holder = Instance.new("Folder")
holder.Name = "DisguiseFX"
holder.Parent = workspace

local function isEffect(d: Instance): boolean
	for _, class in EFFECTS do
		if d:IsA(class) then
			return true
		end
	end
	return false
end

local function collect(p: Player, s: Prop)
	table.clear(s.Body)
	for _, d in s.Char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			table.insert(s.Body, d)
		elseif isEffect(d) and (d :: any).Enabled then
			(d :: any).Enabled = false
			s.Off[d] = true
		end
	end
	local hum = s.Char:FindFirstChildOfClass("Humanoid")
	if hum and hum ~= s.Hum and p ~= me then
		s.Hum, s.NameType = hum, hum.DisplayDistanceType
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function foot(): BasePart
	local f = Instance.new("Part")
	f.Name = "Foot"
	f.Size = Vector3.new(0.6, 0.45, 1)
	f.Color = RED
	f.Material = Enum.Material.SmoothPlastic
	f.Anchored = true
	f.CanCollide = false
	f.CanTouch = false
	f.CanQuery = false
	f.CastShadow = false
	f.Transparency = 1
	f.Parent = holder
	return f
end

local function puff(at: Vector3, loud: boolean)
	if Feel.Far(at) then
		return
	end
	Feel.Impact(at, 0.4, WHITE)
	Sounds.PlayAt(if loud then "ToyBoing" else "Whoosh", at, { Pitch = 1.3, Volume = 0.6 })
end

local function rootOf(char: Model): BasePart?
	local root = char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function remove(p: Player)
	local s = props[p]
	if not s then
		return
	end
	props[p] = nil
	s.Model:Destroy()
	for _, f in s.Feet do
		f:Destroy()
	end
	local root = rootOf(s.Char)
	-- in first person the camera script keeps my body hidden and wouldn't notice that I showed it
	local head = s.Char:FindFirstChild("Head")
	local inside = p == me and head and head:IsA("BasePart") and (workspace.CurrentCamera.CFrame.Position - head.Position).Magnitude < 1.2
	for _, d in s.Body do
		d.LocalTransparencyModifier = if inside then 1 else 0
	end
	for d in s.Off do
		d.Enabled = true
	end
	if s.Hum then
		s.Hum.DisplayDistanceType = s.NameType
	end
	if root and s.Char.Parent then
		puff(root.Position, true)
	end
end

local function create(p: Player, char: Model, id: string)
	local spec = DisguiseModels.Spec(id)
	if not spec then
		return
	end
	local root = rootOf(char)
	local model = ModelSpec.Build(spec, { anchored = false, name = "Disguise" })
	local main = model.PrimaryPart :: BasePart
	main.Anchored = true
	local eyes = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanQuery = false
			d.CanTouch = false
			if d:GetAttribute("Group") == "eyes" then
				d.Transparency = 1
				d.CastShadow = false
				table.insert(eyes, d)
			end
		end
	end
	local s: Prop = {
		Char = char, Id = id, Model = model, Root = main, Feet = { foot(), foot() }, Eyes = eyes,
		Body = {}, Off = {}, CollectIn = 0, Hum = nil, NameType = nil,
		Walk = 0, Phase = 0, Yaw = nil, EyesOpen = nil,
	}
	props[p] = s
	if root then
		puff(root.Position, false)
	end
end

local function feetBelow(char: Model, root: BasePart): number
	local hum = char:FindFirstChildOfClass("Humanoid")
	return if hum and hum.RigType == Enum.HumanoidRigType.R15 then hum.HipHeight + root.Size.Y / 2 else 3
end

local function draw(p: Player, s: Prop, dt: number, now: number, eye: Vector3)
	s.CollectIn -= dt
	if s.CollectIn <= 0 then
		s.CollectIn = COLLECT
		collect(p, s)
	end
	for _, d in s.Body do
		d.LocalTransparencyModifier = 1 -- every frame: the camera script writes the same property on my body
	end
	local root = rootOf(s.Char)
	if not root or not s.Char.Parent or (p == me and (eye - root.Position).Magnitude < NEAR_CAMERA) then
		s.Model.Parent = nil
		for _, f in s.Feet do
			f.Transparency = 1
		end
		return
	end
	s.Model.Parent = holder

	local def = Disguises.ById[s.Id]
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = speed > 1.5 or math.abs(v.Y) > 4
	s.Walk = math.clamp(s.Walk + (if moving then dt else -dt) / 0.15, 0, 1)
	s.Phase += dt * (8 + math.min(speed, 40) * 0.45)
	local look = root.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local old = s.Yaw or yaw
	local turn = (yaw - old + math.pi) % (math.pi * 2) - math.pi
	s.Yaw = old + turn * (1 - math.exp(-16 * dt))

	local ground = CFrame.new(root.Position - Vector3.new(0, feetBelow(s.Char, root), 0)) * CFrame.Angles(0, s.Yaw :: number, 0)
	local swing = math.sin(s.Phase)
	s.Root.CFrame = ground
		* CFrame.new(0, s.Walk * (LIFT + math.abs(swing) * def.Hop), 0)
		* CFrame.Angles(-0.08 * s.Walk, 0, swing * def.Tilt * s.Walk)
	for i, f in s.Feet do
		local a = s.Phase + (i - 1) * math.pi
		f.Transparency = if s.Walk > 0.05 then 0 else 1
		f.CFrame = ground * CFrame.new((i - 1.5) * 1.1, 0.25 + math.max(0, math.cos(a)) * 0.5, -math.sin(a) * 0.8) * CFrame.Angles(math.cos(a) * 0.4, 0, 0)
	end
	local open = s.Walk > 0.5 or Disguises.Peeking(p.UserId, now)
	if open ~= s.EyesOpen then
		s.EyesOpen = open
		for _, d in s.Eyes do
			d.Transparency = if open then 0 else 1
		end
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	local eye = workspace.CurrentCamera.CFrame.Position
	local now = workspace:GetServerTimeNow()
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local id = char and char:GetAttribute("Disguise")
		local s = props[p]
		if s and (s.Char ~= char or s.Id ~= id) then
			remove(p)
			s = nil
		end
		if char and type(id) == "string" and not s then
			create(p, char, id)
			s = props[p]
		end
		if s then
			draw(p, s, dt, now, eye)
		end
	end
end)
Players.PlayerRemoving:Connect(remove)
