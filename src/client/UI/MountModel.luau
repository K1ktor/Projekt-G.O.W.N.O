-- MountModel: parts of a mount from Shared/Mounts, for the world (client/Mounts.client) and for pictures (UI/Mounts).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Plan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Mounts"))

local MountModel = {}

export type Built = { Model: Model, Root: BasePart, Parts: { BasePart }, Joints: { string }, Offsets: { CFrame } }

local function note(p: BasePart, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.MaxDistance = 60
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.FredokaOne
	t.TextColor3 = Color3.fromRGB(28, 24, 38)
	t.Parent = gui
	gui.Parent = p
end

-- not parented; Root is invisible and stands on the ground under the rider
function MountModel.Build(id: string): Built
	local model = Instance.new("Model")
	model.Name = "Mount_" .. id
	local function add(name: string, size: Vector3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		p.CastShadow = false
		p.Parent = model
		return p
	end
	local root = add("Root", Vector3.one)
	root.Transparency = 1
	model.PrimaryPart = root
	local built: Built = { Model = model, Root = root, Parts = { root }, Joints = { "" }, Offsets = { CFrame.identity } }
	for _, def in Plan.Parts(id) do
		local p = add(def.Name, def.Size)
		p.Color = def.Color
		if def.Shape == "Cylinder" then
			p.Shape = Enum.PartType.Cylinder
		elseif def.Shape == "Ball" then -- a part ball is always round, the mesh takes any size
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		if def.Neon then
			p.Material = Enum.Material.Neon
		end
		p.CastShadow = def.Shadow == true
		if def.Text then
			note(p, def.Text)
		end
		table.insert(built.Parts, p)
		table.insert(built.Joints, def.Joint)
		table.insert(built.Offsets, def.CF)
	end
	return built
end

local cfs: { CFrame } = {}
function MountModel.Move(b: Built, at: CFrame, pose: { [string]: CFrame })
	table.clear(cfs)
	for i, joint in b.Joints do
		cfs[i] = at * (pose[joint] or CFrame.identity) * b.Offsets[i]
	end
	Workspace:BulkMoveTo(b.Parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- for a ViewportFrame: standing still at the origin
function MountModel.Still(id: string): Model
	local b = MountModel.Build(id)
	local pose = Plan.Pose(id, Plan.NewState())
	for i, p in b.Parts do
		p.CFrame = (pose[b.Joints[i]] or CFrame.identity) * b.Offsets[i]
	end
	return b.Model
end

return MountModel
