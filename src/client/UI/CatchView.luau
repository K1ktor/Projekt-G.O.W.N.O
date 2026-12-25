-- CatchView: a ViewportFrame with the 3D model of a cloud catch (UI/FishingBook, UI/CloudFishing).
-- hidden = true: only a dark shape, for creatures the player hasn't caught yet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Models = require(Shared:WaitForChild("Models"):WaitForChild("CloudCatchModels"))

local CatchView = {}

local FOV = 20
local FROM = Vector3.new(-0.62, 0.3, -0.72).Unit -- the front is -Z

function CatchView.Create(parent: Instance, id: string, hidden: boolean?): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "Catch"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.fromRGB(175, 175, 190)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(0.5, -1, 0.8)
	view.Parent = parent
	local model = Models.Build(id)
	if model then
		local center, radius = Models.Frame(id)
		local camera = Instance.new("Camera")
		camera.FieldOfView = FOV
		camera.CFrame = CFrame.lookAt(center + FROM * (radius * 0.92 / math.tan(math.rad(FOV / 2))), center)
		camera.Parent = view
		view.CurrentCamera = camera
		model.Parent = view
	end
	if hidden then
		view.ImageColor3 = Color3.new(0, 0, 0)
		view.ImageTransparency = 0.35
	end
	return view
end

return CatchView
