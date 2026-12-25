-- FlexLawn: what every client draws for the Flex Lawns (Shared/FlexPlan, server FlexService):
--   * rockets: the server only gives a start time, the flight is the same function of time everywhere. The parts are
--     moved locally and go back to the pad after it. The pilot's camera follows the rocket, the character waits on the lawn
--   * the rented moon with the player's face
--   * the turning coin of a money fountain nearby
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Plan = require(Shared:WaitForChild("FlexPlan"))
local Sounds = require(Shared:WaitForChild("Sounds"))

local R = Plan.Rocket
local COIN_DIST = 250
local PILOT_ZOOM = 45 -- the camera of the pilot stays at least this far away: no view from inside
local localPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- Rockets
----------------------------------------------------------------------
type Flight = {
	Model: Model,
	Home: CFrame,
	At: number,
	Rider: number,
	Parts: { BasePart },
	Offsets: { CFrame },
	Window: BasePart?,
	Flames: { ParticleEmitter },
	Text: TextLabel?,
	Second: number,
	Lit: boolean,
}
local flights: { [Model]: Flight } = {}
local zoomBefore: number? = nil

local function humanoid(player: Player?): Humanoid?
	local char = player and player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function emitter(parent: BasePart, texture: string, from: Color3, to: Color3, size: number, life: number, rate: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.Color = ColorSequence.new(from, to)
	e.Size = NumberSequence.new(size, size * 2.2)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(20, 34)
	e.SpreadAngle = Vector2.new(12, 12)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Rate = if localPlayer:GetAttribute("FxQuality") == "Low" then rate / 3 else rate
	e.Enabled = false
	e.Parent = parent
	return e
end

-- hides the character of the pilot, who waits on the lawn
local function hidePilot(f: Flight, hidden: boolean)
	local player = Players:GetPlayerByUserId(f.Rider)
	local char = player and player.Character
	if not char then
		return
	end
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function board(f: Flight)
	local cam = Workspace.CurrentCamera
	if cam and f.Window then
		zoomBefore = zoomBefore or localPlayer.CameraMinZoomDistance
		localPlayer.CameraMinZoomDistance = math.min(PILOT_ZOOM, localPlayer.CameraMaxZoomDistance)
		cam.CameraSubject = f.Window
	end
end

local function leave(f: Flight)
	local cam = Workspace.CurrentCamera
	if zoomBefore then
		localPlayer.CameraMinZoomDistance = zoomBefore
		zoomBefore = nil
	end
	if cam and cam.CameraSubject == f.Window then
		cam.CameraSubject = humanoid(localPlayer) :: any
	end
end

local function finish(f: Flight)
	flights[f.Model] = nil
	for i, p in f.Parts do
		p.CFrame = f.Home * f.Offsets[i]
	end
	for _, e in f.Flames do
		e.Enabled = false
		task.delay(3, e.Destroy, e)
	end
	if f.Text then
		(f.Text.Parent :: Instance):Destroy()
	end
	hidePilot(f, false)
	if f.Rider == localPlayer.UserId then
		leave(f)
	end
end

local function start(model: Model)
	local at, home = model:GetAttribute("LaunchAt"), model:GetAttribute("HomeCF")
	if typeof(home) ~= "CFrame" or type(at) ~= "number" or Workspace:GetServerTimeNow() >= at + R.Total then
		return
	end
	local old = flights[model]
	if old then
		finish(old)
	end
	local f: Flight = { Model = model, Home = home, At = at, Rider = model:GetAttribute("Rider") :: number, Parts = {}, Offsets = {}, Window = nil, Flames = {}, Text = nil, Second = R.Countdown + 1, Lit = false }
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(f.Parts, d)
			table.insert(f.Offsets, home:ToObjectSpace(d.CFrame))
		end
	end
	local window = model:FindFirstChild("Window")
	f.Window = if window and window:IsA("BasePart") then window else nil
	local flame = model:FindFirstChild("Flame")
	if flame and flame:IsA("BasePart") and localPlayer:GetAttribute("FxQuality") ~= "Off" then
		table.insert(f.Flames, emitter(flame, "rbxasset://textures/particles/sparkles_main.dds", Color3.fromRGB(255, 240, 150), Color3.fromRGB(255, 80, 20), 3.4, 0.5, 60))
		table.insert(f.Flames, emitter(flame, "rbxasset://textures/particles/smoke_main.dds", Color3.fromRGB(240, 240, 250), Color3.fromRGB(150, 150, 165), 4.5, 1.8, 22))
	end
	if f.Window then
		local bb = Instance.new("BillboardGui")
		bb.Name = "Countdown"
		bb.Size = UDim2.fromScale(16, 9)
		bb.StudsOffsetWorldSpace = Vector3.new(0, 20, 0)
		bb.MaxDistance = 350
		bb.LightInfluence = 0
		bb.Parent = f.Window
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(1, 1)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.Text = ""
		l.TextColor3 = Color3.fromRGB(255, 225, 90)
		l.TextStrokeTransparency = 0
		l.Parent = bb
		f.Text = l
	end
	flights[model] = f
end

local function drawFlight(f: Flight, now: number)
	local t = now - f.At
	local rider = f.Rider == localPlayer.UserId
	if t >= R.Total or not f.Model.Parent or #f.Parts == 0 then
		finish(f)
		return
	end
	local left = math.ceil(R.Countdown - t)
	if left < f.Second and left >= 0 and f.Text then
		f.Second = left
		f.Text.Text = if left > 0 then tostring(left) else "LIFT-OFF!"
		Sounds.PlayAt(if left > 0 then "Tick" else "RocketLaunch", f.Window, { Volume = 1, MaxDistance = 300 })
	elseif f.Text and t > R.Countdown + 2 then
		f.Text.Text = ""
	end
	if not f.Lit and t >= R.Countdown - 1 then
		f.Lit = true
		for _, e in f.Flames do
			e.Enabled = true
		end
	end
	local cf = Plan.RocketCFrame(f.Home, t)
	if t > R.Countdown - 1.5 and t < R.Countdown then -- the engine is warming up
		cf += Vector3.new(math.noise(t * 25, 1), 0, math.noise(t * 25, 9)) * 0.5
	end
	local cfs = table.create(#f.Parts)
	for i in f.Parts do
		cfs[i] = cf * f.Offsets[i]
	end
	Workspace:BulkMoveTo(f.Parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)

	-- the pilot can be gone (left, reset): then nobody is hidden and the rocket lands alone
	local player = Players:GetPlayerByUserId(f.Rider)
	local flying = player ~= nil and player:GetAttribute("InRocket") ~= nil
	if flying then
		hidePilot(f, true)
	end
	if rider then
		local cam = Workspace.CurrentCamera
		if not flying then
			leave(f)
		elseif cam and cam.CameraType == Enum.CameraType.Custom and cam.CameraSubject ~= f.Window then
			board(f)
		end
	end
end

local function watchRocket(model: Instance)
	if model:IsA("Model") and model.Name == "FlexRocket" then
		model:GetAttributeChangedSignal("LaunchAt"):Connect(function()
			start(model)
		end)
		task.defer(start, model) -- joined in the middle of a flight
	end
end

----------------------------------------------------------------------
-- Coins of the fountains
----------------------------------------------------------------------
local coins: { [BasePart]: CFrame } = {}

local function watchCoin(part: Instance)
	if part:IsA("BasePart") and part.Name == "Coin" then
		coins[part] = part.CFrame
	end
end

----------------------------------------------------------------------
-- The moon
----------------------------------------------------------------------
local moon: Part? = nil

local function drawMoon()
	if moon then
		moon:Destroy()
		moon = nil
	end
	local id = Workspace:GetAttribute("FlexMoonId")
	if type(id) ~= "number" then
		return
	end
	local p = Instance.new("Part")
	p.Name = "FlexMoon"
	p.Size = Vector3.one
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.Position = Plan.Moon.Position
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromScale(Plan.Moon.Size, Plan.Moon.Size)
	bb.LightInfluence = 0
	bb.Parent = p
	local disc = Instance.new("Frame")
	disc.AnchorPoint = Vector2.new(0.5, 0)
	disc.Position = UDim2.fromScale(0.5, 0)
	disc.Size = UDim2.fromScale(0.8, 0.8)
	disc.BackgroundColor3 = Color3.fromRGB(255, 240, 190)
	disc.BorderSizePixel = 0
	disc.Parent = bb
	local function round(o: GuiObject)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = o
	end
	round(disc)
	for _, c in { { 0.16, 0.2, 0.13 }, { 0.82, 0.3, 0.1 }, { 0.12, 0.62, 0.09 }, { 0.8, 0.76, 0.14 }, { 0.5, 0.06, 0.08 } } do
		local crater = Instance.new("Frame")
		crater.AnchorPoint = Vector2.new(0.5, 0.5)
		crater.Position = UDim2.fromScale(c[1], c[2])
		crater.Size = UDim2.fromScale(c[3], c[3])
		crater.BackgroundColor3 = Color3.fromRGB(226, 203, 140)
		crater.BorderSizePixel = 0
		crater.Parent = disc
		round(crater)
	end
	local face = Instance.new("ImageLabel")
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.52)
	face.Size = UDim2.fromScale(0.8, 0.8)
	face.BackgroundTransparency = 1
	face.Image = ("rbxthumb://type=AvatarHeadShot&id=%d&w=420&h=420"):format(id)
	face.Parent = disc
	round(face)
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Position = UDim2.fromScale(0, 0.82)
	name.Size = UDim2.fromScale(1, 0.13)
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.Text = tostring(Workspace:GetAttribute("FlexMoonName")) .. "'s moon"
	name.TextColor3 = Color3.fromRGB(255, 240, 190)
	name.TextStrokeTransparency = 0.3
	name.Parent = bb
	p.Parent = Workspace
	moon = p
end

----------------------------------------------------------------------
Workspace:GetAttributeChangedSignal("FlexMoonId"):Connect(drawMoon)
drawMoon()

local lawns = Workspace:WaitForChild("FlexLawns")
local function watch(inst: Instance)
	watchRocket(inst)
	watchCoin(inst)
end
lawns.DescendantAdded:Connect(watch)
lawns.DescendantRemoving:Connect(function(inst)
	coins[inst :: any] = nil
	if flights[inst :: any] then
		finish(flights[inst :: any])
	end
end)
for _, d in lawns:GetDescendants() do
	watch(d)
end

-- after the camera scripts: they reset the transparency of the own character
RunService:BindToRenderStep("FlexLawn", Enum.RenderPriority.Camera.Value + 5, function()
	local now = Workspace:GetServerTimeNow()
	for _, f in flights do
		drawFlight(f, now)
	end
	local cam = Workspace.CurrentCamera
	local spin = CFrame.Angles(0, os.clock() * 1.5 % (math.pi * 2), 0)
	for part, home in coins do
		if cam and (home.Position - cam.CFrame.Position).Magnitude < COIN_DIST then
			part.CFrame = CFrame.new(home.Position) * spin * home.Rotation
		end
	end
end)
