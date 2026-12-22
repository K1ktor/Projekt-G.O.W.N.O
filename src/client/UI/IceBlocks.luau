-- IceBlocks: clicking / tapping the ice blocks on Frost Peaks (server: IceBlockService).
-- The clicked block shakes right away on this client, everybody else sees it through its Hits attribute.
-- With a mouse the block under the cursor gets an outline when it is close enough.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local IceBlocks = {}

local S = Config.IceBlocks
local player = Players.LocalPlayer
local REACH = 250 -- studs from the camera
local FINGER = 1.5 -- a tap this close to the ice still counts
local SHAKE_SECONDS = 0.35
local SHAKE_ANGLE = 0.11 -- radians on the first swing
local SHAKE_SPEED = 48

type Shake = { Base: CFrame, Height: number, From: number, Side: number }

local ctx: any
local folder: Instance
local highlight: Highlight
local shakes: { [Model]: Shake } = {}
local farToastAt = 0

local function blockAt(position: Vector2?): Model?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray: Ray
	if position then
		ray = camera:ScreenPointToRay(position.X, position.Y)
	else
		local m = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(m.X, m.Y)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * REACH, params)
	if position and not (hit and hit.Instance:IsDescendantOf(folder)) then
		hit = workspace:Spherecast(ray.Origin, FINGER, ray.Direction * REACH, params)
	end
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	return if model and model.Parent == folder then model else nil
end

local function inRange(model: Model): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local radius = tonumber(model:GetAttribute("Radius"))
	if not root or not root:IsA("BasePart") or not radius then
		return false
	end
	local d = root.Position - model:GetPivot().Position
	return Vector3.new(d.X, 0, d.Z).Magnitude <= radius + S.ClickRange
end

local function busy(): boolean
	if ctx.IsOpeningCrate and ctx.IsOpeningCrate() then
		return true
	end
	for _, p in ctx.Panels do
		if p.IsOpen then
			return true
		end
	end
	return false
end

local function shake(model: Model)
	if not model.PrimaryPart then
		return -- not streamed in
	end
	local old = shakes[model]
	shakes[model] = {
		Base = if old then old.Base else model:GetPivot(), -- never the pose in the middle of a shake
		Height = tonumber(model:GetAttribute("Height")) or 9,
		From = os.clock(),
		Side = if old then -old.Side else 1,
	}
end

local function stepShakes()
	for model, s in shakes do
		if not model.Parent then
			shakes[model] = nil
			continue
		end
		local t = os.clock() - s.From
		if t >= SHAKE_SECONDS then
			shakes[model] = nil
			model:PivotTo(s.Base)
			continue
		end
		-- rocks around its foot, so it looks frozen to the ground
		local power = SHAKE_ANGLE * (1 - t / SHAKE_SECONDS) * s.Side
		local foot = CFrame.new(0, -s.Height / 2, 0)
		model:PivotTo(s.Base * foot * CFrame.Angles(math.sin(t * SHAKE_SPEED * 0.8) * power * 0.6, 0, math.cos(t * SHAKE_SPEED) * power) * foot:Inverse())
	end
end

local function watch(model: Instance)
	if not model:IsA("Model") then
		return -- flying shards
	end
	model:GetAttributeChangedSignal("Hits"):Connect(function()
		if model:GetAttribute("HitBy") ~= player.UserId then
			shake(model)
		end
	end)
end

local function onInput(input: InputObject, processed: boolean)
	local touch = input.UserInputType == Enum.UserInputType.Touch
	if processed or not (touch or input.UserInputType == Enum.UserInputType.MouseButton1) then
		return
	end
	if player:GetAttribute("Zone") ~= S.ZoneId or busy() then
		return
	end
	local model = blockAt(if touch then Vector2.new(input.Position.X, input.Position.Y) else nil)
	if not model then
		return
	end
	if not inRange(model) then
		if os.clock() - farToastAt > 3 then
			farToastAt = os.clock()
			ctx.Toast("🧊 Get closer to the ice!", Color3.fromRGB(120, 215, 255))
		end
		return
	end
	shake(model)
	ctx.Fire("IceClick", model)
end

function IceBlocks.Init(c: any)
	ctx = c
	highlight = Instance.new("Highlight")
	highlight.Name = "IceHover"
	highlight.FillTransparency = 0.85
	highlight.FillColor = Color3.new(1, 1, 1)
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Enabled = false
	highlight.Parent = player:WaitForChild("PlayerGui")

	task.spawn(function()
		folder = workspace:WaitForChild("IceBlocks", math.huge)
		folder.ChildAdded:Connect(watch)
		for _, model in folder:GetChildren() do
			watch(model)
		end
		UserInputService.InputBegan:Connect(onInput)
		RunService.RenderStepped:Connect(stepShakes)
		while true do
			task.wait(0.1)
			local model: Model? = nil
			if UserInputService.MouseEnabled and player:GetAttribute("Zone") == S.ZoneId and not busy() then
				model = blockAt(nil)
				if model and not inRange(model) then
					model = nil
				end
			end
			highlight.Adornee = model
			highlight.Enabled = model ~= nil
		end
	end)
end

return IceBlocks
