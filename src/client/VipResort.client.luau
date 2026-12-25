-- VipResort: moving things on Billionaire Bay, drawn only when the camera is near (models: IslandDecor/VipSpots).
-- Spinners (rotor, windmill, sushi belt, fish, cars), dance floor, camera flashes, and the pictures for the buttons of
-- VipResortService (attribute Fired on parts tagged "ResortToy").
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SpecialArea = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SpecialArea"))

local me = Players.LocalPlayer
local FAR = 190
local BEAT_SECONDS = 8
local COLORS = {
	Color3.fromRGB(255, 110, 180), Color3.fromRGB(64, 224, 208), Color3.fromRGB(255, 226, 130), Color3.fromRGB(150, 120, 255),
}
local WHITE = Color3.new(1, 1, 1)
local GREY = Color3.fromRGB(150, 150, 160)

local homes: { [Model]: CFrame } = {} -- pivot of a spinner or the gong as it was built
local boost: { [string]: number } = {} -- spinner name -> os.clock() until it turns faster
local beatUntil, gongAt, tilesAt = 0, -10, 0
local flashes: { [BasePart]: number } = {}

local function near(pos: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - pos).Magnitude < FAR
end

local function homeOf(model: Model): CFrame?
	if not homes[model] and model.PrimaryPart then
		homes[model] = model:GetPivot()
	end
	return homes[model]
end

----------------------------------------------------------------------
-- Every frame
----------------------------------------------------------------------
local angles: { [Model]: number } = {}

local function spin(dt: number)
	for _, model in CollectionService:GetTagged("ResortSpin") do
		local home = homeOf(model)
		if home and near(home.Position) then
			local fast = if os.clock() < (boost[model.Name] or 0) then 9 else 1
			local a = ((angles[model] or 0) + (model:GetAttribute("Speed") or 1) * fast * dt) % (math.pi * 2)
			angles[model] = a
			model:PivotTo(home * CFrame.Angles(a, 0, 0)) -- the hub is a cylinder: its axis is X
		end
	end
end

local function dance()
	local now = os.clock()
	local wild = now < beatUntil
	if now < tilesAt then
		return
	end
	tilesAt = now + (if wild then 0.14 else 0.5)
	for _, model in CollectionService:GetTagged("ResortTiles") do
		local tiles = model:GetChildren()
		local first = tiles[1]
		if first and first:IsA("BasePart") and near(first.Position) then
			local step = math.floor(now / 0.14)
			for i, t in tiles do
				if t:IsA("BasePart") then
					t.Color = if wild then COLORS[(i * 7 + step * 3 + i // 6) % 4 + 1] else COLORS[(i + i // 6 + step) % 4 + 1]
				end
			end
		end
	end
end

local function flash()
	local now = os.clock()
	for _, part in CollectionService:GetTagged("ResortFlash") do
		if near(part.Position) then
			local at = flashes[part]
			if not at then
				flashes[part] = now + math.random() * 4
			elseif now > at + 0.12 then
				part.Color, part.Material = GREY, Enum.Material.SmoothPlastic
				flashes[part] = now + 1.5 + math.random() * 5
			elseif now > at then
				part.Color, part.Material = WHITE, Enum.Material.Neon
			end
		end
	end
end

local function gong(model: Model)
	local home = homeOf(model)
	local t = os.clock() - gongAt
	if home and t < 3.2 then
		local swing = if t > 3 then 0 else math.sin(t * 9) * 0.35 * (1 - t / 3)
		-- it hangs from the beam 6 studs above its middle; the hub is a cylinder that lies along the way of the swing
		local top = CFrame.new(home.Position + Vector3.new(0, 6, 0))
		local side = home.RightVector:Cross(Vector3.yAxis)
		model:PivotTo(top * CFrame.fromAxisAngle(side, swing) * top:Inverse() * home)
	end
end

local gongModel: Model? = nil
RunService.Heartbeat:Connect(function(dt)
	spin(math.min(dt, 0.1))
	dance()
	flash()
	if gongModel and gongModel.Parent then
		gong(gongModel)
	end
end)

----------------------------------------------------------------------
-- Buttons
----------------------------------------------------------------------
-- small parts that fly for a moment; only on this client
local function burst(at: Vector3, count: number, size: Vector3, colors: { Color3 }, speed: Vector3, seconds: number, neon: boolean?)
	for i = 1, count do
		local p = Instance.new("Part")
		p.Size = size
		p.Color = colors[i % #colors + 1]
		p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		local from = CFrame.new(at + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 6) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		p.CFrame = from
		p.Parent = workspace
		local to = from.Position + Vector3.new((math.random() - 0.5) * speed.X, speed.Y * (0.7 + math.random() * 0.6), (math.random() - 0.5) * speed.Z)
		local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, if speed.Y > 0 then Enum.EasingDirection.Out else Enum.EasingDirection.In, 0, false, i / count * 0.8)
		local tw = TweenService:Create(p, info, { CFrame = CFrame.new(to) * CFrame.Angles(math.random() * 9, math.random() * 9, 0), Transparency = 0.6 })
		tw.Completed:Connect(function()
			p:Destroy()
		end)
		tw:Play()
	end
end

local function throwMe(up: number)
	local char = me.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if char and hum and hum.Health > 0 and root and root:IsA("BasePart") and not root.Anchored and not SpecialArea(char) then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
		task.wait()
		root.AssemblyLinearVelocity = Vector3.new(0, up, 0)
	end
end

local BILLS = { Color3.fromRGB(105, 190, 110), Color3.fromRGB(150, 220, 150), Color3.fromRGB(80, 160, 90) }
local SHOW: { [string]: (part: BasePart, mine: boolean) -> () } = {
	Gong = function(part)
		local stand = part.Parent
		local disc = stand and stand:FindFirstChild("GongDisc")
		if disc and disc:IsA("Model") then
			gongModel, gongAt = disc, os.clock()
		end
	end,
	Cash = function(part)
		local model = part.Parent
		if model and model:IsA("Model") then
			local box = model:GetBoundingBox()
			local at = Vector3.new(part.Position.X, box.Position.Y + 6, part.Position.Z)
			burst(at, 36, Vector3.new(1.3, 0.1, 0.7), BILLS, Vector3.new(4, -11, 4), 1.5)
		end
	end,
	Tan = function(part, mine)
		task.wait(1.4)
		burst(part.Position + Vector3.new(0, 4, 0), 14, Vector3.one * 0.6, { COLORS[3], Color3.fromRGB(235, 180, 100) }, Vector3.new(16, 9, 16), 0.9)
		if mine then
			throwMe(78)
		end
	end,
	Pet = function(part)
		burst(part.Position + Vector3.new(0, 7, 0), 12, Vector3.one * 0.9, { COLORS[1] }, Vector3.new(9, 9, 9), 1.6, true)
	end,
	Beat = function(part)
		beatUntil = os.clock() + BEAT_SECONDS
		boost.DiscoBall, boost.Vinyl = beatUntil, beatUntil
		burst(part.Position + Vector3.new(0, 6, 0), 24, Vector3.new(0.6, 0.1, 0.6), COLORS, Vector3.new(34, 7, 34), 2)
	end,
	Heli = function()
		boost.Rotor = os.clock() + 7
	end,
	Honk = function()
		boost.Turntable = os.clock() + 1.2
	end,
	Putt = function()
		boost.Blades = os.clock() + 3
	end,
}

local function watch(part: Instance)
	local show = SHOW[part:GetAttribute("Toy") or ""]
	if show and part:IsA("BasePart") then
		part:GetAttributeChangedSignal("Fired"):Connect(function()
			if near(part.Position) then
				show(part, part:GetAttribute("By") == me.UserId)
			end
		end)
	end
end
for _, part in CollectionService:GetTagged("ResortToy") do
	watch(part)
end
CollectionService:GetInstanceAddedSignal("ResortToy"):Connect(watch)

-- streamed out: forget it, so a model that comes back is measured again
CollectionService:GetInstanceRemovedSignal("ResortSpin"):Connect(function(model)
	homes[model :: Model], angles[model :: Model] = nil, nil
end)
CollectionService:GetInstanceRemovedSignal("ResortFlash"):Connect(function(part)
	flashes[part :: BasePart] = nil
end)
