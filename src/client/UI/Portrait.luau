-- Portrait: the picture of an influencer, taken from its 3D model (used by Theme.Avatar).
-- Normally an ImageLabel cut out of a sprite sheet (Shared/InfluencerIcons), which costs almost nothing.
-- A sheet without a Roblox id yet = the model is drawn live in a ViewportFrame with the same camera. That is
-- heavier, so models are built only for portraits on screen, and only a few milliseconds per frame.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InfluencerIcons = require(Shared:WaitForChild("InfluencerIcons"))

local Portrait = {}

local BUILD_BUDGET = 0.004 -- seconds of model building per frame
local FOV = 12

local waiting: { { View: ViewportFrame, Id: string } } = {}
local worker: RBXScriptConnection? = nil

local function onScreen(view: GuiObject): boolean
	local pos, size = view.AbsolutePosition, view.AbsoluteSize
	if size.X < 1 then
		return false
	end
	local node: Instance? = view
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
			if node:IsA("ScrollingFrame") then
				local p, s = node.AbsolutePosition, node.AbsoluteSize
				if pos.Y > p.Y + s.Y or pos.Y + size.Y < p.Y or pos.X > p.X + s.X or pos.X + size.X < p.X then
					return false
				end
			end
		elseif node:IsA("ScreenGui") then
			local camera = Workspace.CurrentCamera
			local screen = if camera then camera.ViewportSize else GuiService:GetScreenResolution()
			return node.Enabled and pos.Y < screen.Y and pos.Y + size.Y > -60
		end
		node = node.Parent
	end
	return false
end

local function build(view: ViewportFrame, id: string)
	local Models = Shared:WaitForChild("Models")
	local spec = require(Models:WaitForChild("ModelLibrary")).InfluencerSpec(id)
	local look = require(Models:WaitForChild("InfluencerLooks")).List[id]
	local frame = InfluencerIcons.Frame(spec, look ~= nil and look.meme ~= nil)
	local center = Vector3.new(frame.center[1], frame.center[2], frame.center[3])
	-- no podium, and nothing that hangs below the picture
	local parts = {}
	for _, p in spec.parts do
		local reach = math.sqrt(p.size[1] ^ 2 + p.size[2] ^ 2 + p.size[3] ^ 2) / 2
		if p.g ~= "set" and p.p[2] + reach > center.Y - frame.height * 0.6 then
			table.insert(parts, p)
		end
	end
	local model = require(Models:WaitForChild("ModelSpec")).Build({ id = id, parts = parts })
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	local yaw, pitch = math.rad(InfluencerIcons.Yaw), math.rad(InfluencerIcons.Pitch)
	local direction = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
	camera.CFrame = CFrame.lookAt(center + direction * (frame.height / 2 / math.tan(math.rad(FOV / 2))), center)
	camera.Parent = view
	view.CurrentCamera = camera
	model.Parent = view
end

local function step()
	local start = os.clock()
	for i = #waiting, 1, -1 do
		local job = waiting[i]
		if not job.View:IsDescendantOf(game) then
			table.remove(waiting, i) -- its panel was redrawn or closed
		end
	end
	local i = 1
	while i <= #waiting and os.clock() - start < BUILD_BUDGET do
		local job = waiting[i]
		if onScreen(job.View) then
			table.remove(waiting, i)
			local ok, err = pcall(build, job.View, job.Id)
			if not ok then
				warn("[Portrait]", job.Id, err)
			end
		else
			i += 1
		end
	end
	if #waiting == 0 and worker then
		worker:Disconnect()
		worker = nil
	end
end

-- Fills `parent` with the portrait; returns it (ImageLabel or ViewportFrame, both have ImageColor3).
function Portrait.Create(parent: Instance, id: string): GuiObject
	local image, offset, size = InfluencerIcons.Get(id)
	if image then
		local label = Instance.new("ImageLabel")
		label.Name = "Portrait"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Image = image
		label.ImageRectOffset = offset :: Vector2
		label.ImageRectSize = size :: Vector2
		label.Parent = parent
		return label
	end
	local view = Instance.new("ViewportFrame")
	view.Name = "Portrait"
	view.BackgroundTransparency = 1
	view.Size = UDim2.fromScale(1, 1)
	view.Ambient = Color3.fromRGB(175, 172, 188)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(0.4, -1, 1)
	view.Parent = parent
	table.insert(waiting, { View = view, Id = id })
	if not worker then
		-- the caller parents the avatar in the same frame, so the first look at the queue comes one frame later
		worker = RunService.Heartbeat:Connect(step)
	end
	return view
end

return Portrait
