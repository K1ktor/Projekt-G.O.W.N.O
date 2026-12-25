-- CloudFishingView: what everybody sees of cloud fishing (CloudFishingService sets the player attributes).
--   * Fishing (Vector3): a rod in the hand, a line and a float on a small cloud. FishingPhase makes them move:
--     Bite = the float is pulled down, Reel = the rod bends and shakes.
--   * FishingCatch ("id;kg"): the catch flies out of the clouds and hangs over the head for a moment.
-- All parts are local to this client. The angler's own buttons: UI/CloudFishing.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("CloudFishing"))
local Models = require(Shared:WaitForChild("Models"):WaitForChild("CloudCatchModels"))

local SEE = 220 -- studs from the camera
local ROD = 7.5 -- studs
local CAST_TIME = 0.55
local FLY_TIME = 0.6
local ARM = CFrame.Angles(math.rad(78), 0, 0) -- RightShoulder: the arm points forward

type Rig = { Folder: Folder, Pole: Part, Tip: Part, Grip: Part, Reel: Part, Float: Model, Line: Beam, At: Vector3, Since: number }
type Show = { Model: Model, From: Vector3, Since: number }

local rigs: { [Player]: Rig } = {}
local shows: { [Player]: Show } = {}
local lastFloat: { [Player]: Vector3 } = {}

local parent = Instance.new("Folder")
parent.Name = "CloudFishing"
parent.Parent = workspace

local function part(into: Instance, name: string, shape: Enum.PartType, size: Vector3, color: Color3, neon: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = into
	return p
end

local function newRig(player: Player, at: Vector3): Rig
	local rod = Plan.Rod(player:GetAttribute("FishingRod"))
	local folder = Instance.new("Folder")
	folder.Name = player.Name
	local pole = part(folder, "Pole", Enum.PartType.Cylinder, Vector3.new(ROD * 0.6, 0.24, 0.24), rod.Pole)
	local tip = part(folder, "Tip", Enum.PartType.Cylinder, Vector3.new(ROD * 0.45, 0.14, 0.14), rod.Pole, rod.Neon)
	local grip = part(folder, "Grip", Enum.PartType.Cylinder, Vector3.new(1.3, 0.36, 0.36), rod.Grip)
	local reel = part(folder, "Reel", Enum.PartType.Cylinder, Vector3.new(0.4, 0.7, 0.7), rod.Grip)

	local float = Instance.new("Model")
	float.Name = "Float"
	local ball = part(float, "Ball", Enum.PartType.Ball, Vector3.new(1.5, 1.5, 1.5), Color3.fromRGB(240, 60, 70))
	local top = part(float, "Top", Enum.PartType.Ball, Vector3.new(1.05, 1.05, 1.05), Color3.new(1, 1, 1))
	top.CFrame = CFrame.new(0, 0.55, 0)
	for i, p in { { 1.5, -0.7, 0.3, 2.1 }, { -1.4, -0.8, 0.5, 2.3 }, { 0.2, -0.9, -1.3, 2 }, { 0.1, -1, 1.4, 1.8 } } do
		part(float, "Puff" .. i, Enum.PartType.Ball, Vector3.one * p[4], Color3.new(1, 1, 1)).CFrame = CFrame.new(p[1], p[2], p[3])
	end
	float.PrimaryPart = ball
	float.Parent = folder

	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent = tip
	a1.Parent = ball
	local line = Instance.new("Beam")
	line.Attachment0, line.Attachment1 = a0, a1
	line.Width0, line.Width1 = 0.07, 0.07
	line.FaceCamera = true
	line.Color = ColorSequence.new(rod.Line)
	line.Transparency = NumberSequence.new(0.1)
	line.LightInfluence = 0
	line.Segments = 12
	line.Parent = folder

	folder.Parent = parent
	return { Folder = folder, Pole = pole, Tip = tip, Grip = grip, Reel = reel, Float = float, Line = line, At = at, Since = os.clock() }
end

local function shoulder(char: Model): any
	for _, name in { "RightShoulder", "Right Shoulder" } do
		local joint = char:FindFirstChild(name, true)
		if joint and (joint:IsA("Motor6D") or joint.ClassName == "AnimationConstraint") then
			return joint
		end
	end
	return nil
end

local function removeRig(player: Player)
	local rig = rigs[player]
	if rig then
		rigs[player] = nil
		rig.Folder:Destroy()
		local joint = player.Character and shoulder(player.Character)
		if joint then
			joint.Transform = CFrame.identity -- the Animator writes over it, unless the character is too far to be animated
		end
	end
end

local function drawRig(player: Player, rig: Rig, now: number, eye: Vector3)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local near = root ~= nil and (root.Position - eye).Magnitude < SEE
	rig.Folder.Parent = if near then parent else nil
	if not char or not root or not near then
		return
	end
	local phase = player:GetAttribute("FishingPhase")
	if char:GetAttribute("Emote") == nil then
		local joint = shoulder(char)
		if joint then
			joint.Transform = ARM
		end
	end

	-- the rod points over the edge; pulled = 0..1
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	local grip = if hand and hand:IsA("BasePart") then hand.Position else (root.CFrame * CFrame.new(1.2, 0.4, -1.4)).Position
	if hand and hand.Name == "Right Arm" then
		grip = ((hand :: BasePart).CFrame * CFrame.new(0, -1, 0)).Position
	end
	local t = now - rig.Since
	local pulled = if phase == "Reel" then 0.75 + 0.25 * math.sin(now * 17) elseif phase == "Bite" then 0.5 + 0.3 * math.sin(now * 26) else 0.08 * math.sin(now * 1.6)
	local swing = if t < CAST_TIME then math.sin(t / CAST_TIME * math.pi) * 75 else 0
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local base = CFrame.lookAlong(grip, look) * CFrame.Angles(math.rad(34 + swing + (if phase == "Reel" then 14 else 0)), 0, 0)
	local along = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder lies along X; +X looks forward after this turn
	local joint = base * CFrame.new(0, 0, -ROD * 0.55)
	local bent = joint * CFrame.Angles(math.rad(-28 * pulled), 0, 0)
	rig.Grip.CFrame = base * CFrame.new(0, 0, -0.1) * along
	rig.Reel.CFrame = base * CFrame.new(0, -0.45, -0.9)
	rig.Pole.CFrame = base * CFrame.new(0, 0, -ROD * 0.25) * along
	rig.Tip.CFrame = bent * CFrame.new(0, 0, -ROD * 0.2) * along

	-- the float: thrown in an arc, then it rocks on the clouds
	local at = rig.At + Vector3.new(0, 0.25 * math.sin(now * 2), 0)
	if t < CAST_TIME then
		local a = t / CAST_TIME
		at = grip:Lerp(rig.At, a) + Vector3.new(0, 9 * math.sin(a * math.pi), 0)
	elseif phase == "Bite" then
		at -= Vector3.new(0, 1.1 + 0.7 * math.sin(now * 24), 0)
	elseif phase == "Reel" then
		at += Vector3.new(1.4 * math.sin(now * 7), -0.8, 1.4 * math.cos(now * 9))
	end
	rig.Float:PivotTo(CFrame.new(at) * CFrame.Angles(0.12 * math.sin(now * 2.3), 0, 0.12 * math.cos(now * 1.9)))
	-- a slack line hangs, a pulled one is straight
	local slack = if phase == "Wait" and t >= CAST_TIME then 4 else 0
	local a0, a1 = rig.Line.Attachment0 :: Attachment, rig.Line.Attachment1 :: Attachment
	-- a Beam bends along the X axis of its attachments: down at the tip, up at the float
	a0.WorldCFrame = CFrame.new((rig.Tip.CFrame * CFrame.new(ROD * 0.225, 0, 0)).Position) * CFrame.Angles(0, 0, -math.pi / 2)
	a1.WorldCFrame = CFrame.new(at + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	rig.Line.CurveSize0, rig.Line.CurveSize1 = slack, slack * 0.5
end

local function removeShow(player: Player)
	local show = shows[player]
	if show then
		shows[player] = nil
		show.Model:Destroy()
	end
end

local function drawShow(player: Player, show: Show, now: number, eye: Vector3)
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head or (head.Position - eye).Magnitude > SEE then
		show.Model.Parent = nil
		return
	end
	show.Model.Parent = parent
	local t = now - show.Since
	local over = head.Position + Vector3.new(0, 3.6 + 0.2 * math.sin(now * 3), 0)
	local a = math.min(1, t / FLY_TIME)
	local at = show.From:Lerp(over, a) + Vector3.new(0, 7 * math.sin(a * math.pi), 0)
	show.Model:PivotTo(CFrame.new(at) * CFrame.Angles(0, if a < 1 then t * 14 else t * 1.8, if a < 1 then 0 else 0.12 * math.sin(now * 9)))
end

local function updateRig(player: Player)
	local at = player:GetAttribute("Fishing")
	removeRig(player)
	if typeof(at) == "Vector3" then
		lastFloat[player] = at
		rigs[player] = newRig(player, at)
	end
end

local function updateShow(player: Player)
	removeShow(player)
	local value = player:GetAttribute("FishingCatch")
	local id = if type(value) == "string" then string.split(value, ";")[1] else nil
	local model = id and Plan.ById[id] and Models.Build(id)
	if not id or not model then
		return
	end
	-- small things are drawn bigger, whales smaller: everything fits over a head
	local _, radius = Models.Frame(id)
	model:ScaleTo(2.1 / radius)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local from = lastFloat[player] or (if root then root.Position else Vector3.zero)
	shows[player] = { Model = model, From = from, Since = os.clock() }
end

if Config.CloudFishing.Enabled then
	local function hook(player: Player)
		player:GetAttributeChangedSignal("Fishing"):Connect(function()
			updateRig(player)
		end)
		player:GetAttributeChangedSignal("FishingCatch"):Connect(function()
			updateShow(player)
		end)
		updateRig(player)
	end
	for _, p in Players:GetPlayers() do
		hook(p)
	end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(player)
		removeRig(player)
		removeShow(player)
		lastFloat[player] = nil
	end)

	RunService.Stepped:Connect(function() -- after the Animator, so the arm stays up
		if next(rigs) == nil and next(shows) == nil then
			return
		end
		local now = os.clock()
		local eye = workspace.CurrentCamera.CFrame.Position
		for player, rig in rigs do
			drawRig(player, rig, now, eye)
		end
		for player, show in shows do
			drawShow(player, show, now, eye)
		end
	end)
end
