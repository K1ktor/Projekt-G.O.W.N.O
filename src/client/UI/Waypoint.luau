-- Waypoint: a glowing beam from the local character to a target in the world, plus a
-- floating marker with a label and distance above the target. Client-only visuals.
-- Usage: local wp = Waypoint.new(Color3); wp:SetTarget(partOrModelOrPlayer, "COLLECT"); wp:SetTarget(nil)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Theme)

local player = Players.LocalPlayer

local Waypoint = {}
Waypoint.__index = Waypoint

export type Target = any -- Instance (Part/Model/Player), Vector3, or a function returning one of those

local function resolvePart(self: any, target: any): BasePart?
	if type(target) == "function" then
		local ok, r = pcall(target)
		target = if ok then r else nil
	end
	if typeof(target) == "Vector3" then
		local p = self.PointPart
		if not p then
			p = Instance.new("Part")
			p.Name = "WaypointPoint"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Transparency = 1
			p.Size = Vector3.new(1, 1, 1)
			p.Parent = self.Folder
			self.PointPart = p
		end
		p.Position = target
		return p
	end
	if typeof(target) ~= "Instance" or not target.Parent then
		return nil
	end
	if target:IsA("Player") then
		local char = target.Character
		return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	if target:IsA("BasePart") then
		return target
	end
	if target:IsA("Model") then
		return target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

function Waypoint.new(color: Color3?)
	local self = setmetatable({}, Waypoint)
	self.Color = color or Theme.Colors.Yellow
	self.Target = nil :: Target
	self.Label = ""
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "Waypoint"
	self.Folder.Parent = workspace.CurrentCamera
	self.Conn = RunService.Heartbeat:Connect(function()
		self:_update()
	end)
	return self
end

function Waypoint:SetTarget(target: Target, label: string?)
	self.Target = target
	self.Label = label or ""
	if not target then
		self:_clear()
	end
end

function Waypoint:_clear()
	if self.Beam then
		self.Beam:Destroy()
		self.Beam = nil
	end
	if self.A0 then
		self.A0:Destroy()
		self.A0 = nil
	end
	if self.A1 then
		self.A1:Destroy()
		self.A1 = nil
	end
	if self.Marker then
		self.Marker:Destroy()
		self.Marker = nil
	end
	self.Part = nil
	self.Root = nil
end

function Waypoint:_build(root: BasePart, part: BasePart)
	self:_clear()
	self.Root = root
	self.Part = part
	self.A0 = Instance.new("Attachment")
	self.A0.Name = "WaypointFrom"
	self.A0.Position = Vector3.new(0, -1.5, 0)
	self.A0.Parent = root
	self.A1 = Instance.new("Attachment")
	self.A1.Name = "WaypointTo"
	self.A1.Parent = part
	local beam = Instance.new("Beam")
	beam.Attachment0 = self.A0
	beam.Attachment1 = self.A1
	beam.Color = ColorSequence.new(self.Color)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Width0 = 0.7
	beam.Width1 = 0.7
	beam.Segments = 20
	beam.CurveSize0 = 0
	beam.CurveSize1 = 0
	beam.Parent = self.Folder
	self.Beam = beam

	local bb = Instance.new("BillboardGui")
	bb.Name = "WaypointMarker"
	bb.Adornee = part
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(200, 90)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
	bb.MaxDistance = 2000
	bb.ResetOnSpawn = false
	bb.Parent = player:WaitForChild("PlayerGui")
	self.Arrow = Theme.Label({
		Text = "⬇",
		TextSize = 44,
		TextColor3 = self.Color,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 50),
		Parent = bb,
	})
	self.Text = Theme.Label({
		Text = "",
		TextSize = 20,
		TextStrokeTransparency = 0,
		Size = UDim2.new(1, 0, 0, 34),
		Parent = bb,
	})
	self.Marker = bb
end

function Waypoint:_update()
	if not self.Target then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local part = resolvePart(self, self.Target)
	if not root or not part then
		self:_clear()
		return
	end
	if root ~= self.Root or part ~= self.Part or not self.Beam then
		self:_build(root, part)
	end
	local t = os.clock()
	local a = 0.25 + (math.sin(t * 5) + 1) * 0.15
	self.Beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, a),
		NumberSequenceKeypoint.new(1, a),
	})
	local dist = (part.Position - root.Position).Magnitude
	self.Text.Text = if self.Label ~= "" then string.format("%s  %dm", self.Label, math.floor(dist)) else string.format("%dm", math.floor(dist))
	self.Arrow.Position = UDim2.fromOffset(0, 34 + math.sin(t * 6) * 6)
	-- hide the beam when standing on top of the target
	self.Beam.Enabled = dist > 6
end

function Waypoint:Destroy()
	self.Conn:Disconnect()
	self:_clear()
	self.Folder:Destroy()
end

return Waypoint
