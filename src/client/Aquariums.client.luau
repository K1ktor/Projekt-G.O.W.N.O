-- Aquariums: draws the tank by the gate of every base whose owner has caught something in the clouds, and moves the
-- fish. All local: the server only says who swims there and when somebody tapped or fed (AquariumService, player
-- attributes). Where a fish is comes from the server clock (Shared/Aquarium.At), so everybody sees the same.
-- In a crew the first fish of every crew mate visits the host's tank.
-- Cost: built only near the camera (NEAR), every fish is one welded model = one CFrame per frame, no lights.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Fishing = require(Shared:WaitForChild("CloudFishing"))
local Plan = require(Shared:WaitForChild("Aquarium"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local ModelSpec = require(Shared:WaitForChild("Models"):WaitForChild("ModelSpec"))
local Models = require(Shared.Models:WaitForChild("AquariumModels"))
local UI = script.Parent:WaitForChild("UI")
local Keys = require(UI:WaitForChild("Keys"))
local SpeechBubble = require(UI:WaitForChild("SpeechBubble"))

local localPlayer = Players.LocalPlayer
local NEAR, NEAR_LOW = 150, 80 -- studs from the camera; it goes away GAP further
local GAP = 25
local NAMES = 42 -- studs from which the name tags can be read
local SAY = 3.2

type Fish = { Info: Plan.Fish, Swim: Plan.Swimmer, Model: Model, Root: BasePart, Tag: TextLabel, Asleep: boolean }
type Tank = {
	Owner: Player,
	At: CFrame,
	Model: Model,
	Water: CFrame, -- middle of the sand: what Plan.At is relative to
	Sign: { TextLabel },
	Food: ParticleEmitter,
	FoodAt: Attachment,
	Fish: { Fish },
	Key: string, -- what swims there now
	Stamps: { [string]: string }, -- last seen Tap / Fed attribute
	React: Plan.React,
	Bubble: SpeechBubble.Bubble,
	BubbleTill: number,
}
local tanks: { [Instance]: Tank } = {} -- by plot

local folder = Instance.new("Folder")
folder.Name = "Aquariums"
folder.Parent = Workspace

local function near(): number
	local q = localPlayer:GetAttribute("FxQuality")
	return if q == "Low" or q == "Off" then NEAR_LOW else NEAR
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------
local function invisible(name: string, size: Vector3, cf: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function text(parent: Instance, y: number, height: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(0.03, y)
	l.Size = UDim2.fromScale(0.94, height)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = ""
	l.Parent = parent
	return l
end

local function emitter(parent: Instance, name: string, colors: ColorSequence, size: number, life: number, speed: number, fall: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Color = colors
	e.Size = NumberSequence.new(size)
	e.Lifetime = NumberRange.new(life * 0.8, life)
	e.Speed = NumberRange.new(speed * 0.7, speed)
	e.Acceleration = Vector3.new(0, fall, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.LightEmission = 0.3
	e.Rate = 0
	e.Parent = parent
	return e
end

local function prompt(parent: Instance, name: string, action: string, tank: Tank): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = "Aquarium"
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(function()
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
		local x = if root and root:IsA("BasePart") then tank.Water:PointToObjectSpace(root.Position).X else 0
		Remotes.Event("AquariumAction"):FireServer(if name == "AquariumFeed" then "Feed" else "Tap", tank.Owner.UserId, x)
	end)
	return p
end

local function build(owner: Player, at: CFrame): Tank
	local model = ModelSpec.Build(Models.Tank(), { origin = at, name = "Aquarium" })
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanTouch, d.CanQuery = false, false, false
			d.CastShadow = d.Name == "Stand"
		end
	end
	local S = Plan.Size
	local top = Plan.Stand + Plan.Water.Y
	-- one solid box instead of many small ones; the camera looks through it
	invisible("Solid", Vector3.new(S.X, top + 0.6, S.Z), at * CFrame.new(0, (top + 0.6) / 2, 0), model).CanCollide = true

	local sign = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 30
		sg.LightInfluence = 0
		sg.MaxDistance = 120
		sg.Parent = model:FindFirstChild("Sign")
		table.insert(sign, text(sg, 0.06, 0.5, Color3.fromRGB(120, 235, 255)))
		table.insert(sign, text(sg, 0.6, 0.32, Color3.fromRGB(255, 214, 90)))
	end

	local lid = invisible("Lid", Vector3.new(0.5, 0.5, 0.5), at * CFrame.new(0, top, 0), model)
	local foodAt = Instance.new("Attachment")
	foodAt.Parent = lid
	local food = emitter(foodAt, "Food", ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(200, 90, 40)), 0.22, 2.6, 0.6, -0.9)
	food.SpreadAngle = Vector2.new(180, 180)
	food.Transparency = NumberSequence.new(0, 1)
	if localPlayer:GetAttribute("FxQuality") ~= "Off" then
		local stone = Instance.new("Attachment")
		stone.Parent = lid
		stone.WorldCFrame = at * CFrame.new(-4, Plan.Stand + 0.7, 1.3)
		local air = emitter(stone, "Air", ColorSequence.new(Color3.fromRGB(225, 250, 255)), 0.24, 2.4, 2.6, 0)
		air.SpreadAngle = Vector2.new(5, 5)
		air.Transparency = NumberSequence.new(0.3)
		air.Rate = 3
	end

	local tank: Tank = {
		Owner = owner, At = at, Model = model, Water = at * CFrame.new(0, Plan.Stand, 0), Sign = sign, Food = food, FoodAt = foodAt,
		Fish = {}, Key = "", Stamps = {}, React = {}, Bubble = SpeechBubble.new(model), BubbleTill = 0,
	}
	local spot = invisible("Glass", Vector3.new(0.5, 0.5, 0.5), at * CFrame.new(Plan.PromptX, 3.4, -S.Z / 2), model)
	prompt(spot, "AquariumTap", "Tap the glass", tank)
	local feed = prompt(spot, "AquariumFeed", "Feed", tank)
	feed.KeyboardKeyCode = Keys.Get("PetCat").Key
	feed.GamepadKeyCode = Keys.Get("PetCat").Pad
	feed.UIOffset = Vector2.new(0, -80) -- above the other one
	model.Parent = folder
	return tank
end

local function addFish(tank: Tank, info: Plan.Fish, index: number)
	local swim = Plan.Swimmer(info, index)
	local giant = Plan.Giant(info.Id, info.Kg)
	local catch = Fishing.ById[info.Id]
	local model = ModelSpec.Build(Models.Fish(info.Id, swim.R, giant), { origin = tank.Water * Plan.At(swim, Workspace:GetServerTimeNow()), name = info.Id })
	ModelSpec.Rig(model)
	local root = model.PrimaryPart :: BasePart
	local tag = Instance.new("BillboardGui")
	tag.Name = "Name"
	tag.Size = UDim2.fromScale(4.6, 0.62)
	tag.StudsOffsetWorldSpace = Vector3.new(0, swim.R * 0.8 + 0.25, 0)
	tag.LightInfluence = 0
	tag.MaxDistance = NAMES
	tag.Parent = root
	local label = text(tag, 0, 1, Fishing.TierLook[catch.Tier].Color)
	label.TextStrokeTransparency = 0
	if catch.Tier == "Legendary" and localPlayer:GetAttribute("FxQuality") ~= "Off" then
		local e = emitter(root, "Shine", ColorSequence.new(Color3.fromRGB(255, 226, 120)), 0.3, 1.2, 0.5, 0)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Transparency = NumberSequence.new(0, 1)
		e.LightEmission = 1
		e.Rate = 4
	end
	model.Parent = tank.Model
	table.insert(tank.Fish, { Info = info, Swim = swim, Model = model, Root = root, Tag = label, Asleep = false })
end

local function nameOf(f: Fish): string
	return (Plan.Names[f.Info.Name] or "?") .. (if f.Info.From then " (" .. f.Info.From .. ")" else "") .. (if f.Asleep then "  zzz" else "")
end

----------------------------------------------------------------------
-- What the server says
----------------------------------------------------------------------
local function population(owner: Player): { Plan.Fish }
	local list = Plan.Decode(owner:GetAttribute("Aquarium"))
	if owner:GetAttribute("CrewId") == owner.UserId then
		for _, p in Players:GetPlayers() do
			if p ~= owner and p:GetAttribute("CrewId") == owner.UserId then
				local guest = Plan.Decode(p:GetAttribute("Aquarium"))[1]
				if guest then
					guest.From = p.DisplayName
					table.insert(list, guest)
				end
			end
		end
	end
	return list
end

local function keyOf(list: { Plan.Fish }): string
	local out = {}
	for _, f in list do
		table.insert(out, table.concat({ f.Id, f.Kg, f.Name, f.From or "" }, ":"))
	end
	return table.concat(out, "|")
end

local function populate(tank: Tank)
	local list = population(tank.Owner)
	local key = keyOf(list)
	if key == tank.Key and tank.Sign[1].Text ~= "" then
		return
	end
	tank.Key = key
	SpeechBubble.Hide(tank.Bubble) -- it may hang on a fish that leaves
	for _, f in tank.Fish do
		f.Model:Destroy()
	end
	table.clear(tank.Fish)
	for i, info in list do
		addFish(tank, info, i)
	end
	for _, f in tank.Fish do
		f.Tag.Text = nameOf(f)
	end
	local star = Plan.Star(list)
	for i = 1, #tank.Sign, 2 do
		tank.Sign[i].Text = tank.Owner.DisplayName .. "'s Aquarium"
		tank.Sign[i + 1].Text = if star
			then ("%s%s, %s kg"):format(if Plan.Giant(star.Id, star.Kg) then "GIANT " else "", Fishing.ById[star.Id].Name, tostring(star.Kg))
			else "Nobody home. Went fishing."
	end
end

local function say(tank: Tank, lines: { string }, seed: number, now: number)
	local n = #tank.Fish
	if n == 0 then
		return
	end
	local f = tank.Fish[seed % n + 1]
	local junk = f.Swim.Habit == "Float" or f.Swim.Habit == "Sink"
	local from = if junk then Plan.JunkLines else lines
	SpeechBubble.Show(tank.Bubble, from[seed % 9973 % #from + 1], f.Root, Vector3.new(0, f.Swim.R * 0.8 + 0.9, 0), 0)
	tank.BubbleTill = now + SAY
end

-- a tap or a feeding: old ones (we just arrived) are played from where they are now, without the noise
local function listen(tank: Tank, now: number)
	for _, name in { "AquariumTap", "AquariumFed" } do
		local value = tank.Owner:GetAttribute(name)
		if type(value) ~= "string" or value == tank.Stamps[name] then
			continue
		end
		tank.Stamps[name] = value
		local p = string.split(value, ";")
		local t, x = tonumber(p[1]) or 0, tonumber(p[2]) or 0
		local fresh = now - t < 1.5
		local seed = math.floor(t * 10)
		if name == "AquariumTap" then
			tank.React.Tap, tank.React.TapX = t, x
			if fresh then
				Sounds.PlayAt("GlassTap", tank.FoodAt)
				say(tank, Plan.TapLines, seed, now)
			end
		else
			tank.React.Fed, tank.React.FedX = t, x
			if fresh then
				tank.FoodAt.Position = Vector3.new(x, 0, 0)
				tank.Food:Emit(26)
				Sounds.PlayAt("FishSplash", tank.FoodAt)
				say(tank, Plan.FeedLines, seed, now)
			end
		end
	end
end

local function remove(plot: Instance)
	tanks[plot].Model:Destroy()
	tanks[plot] = nil
end

-- twice a second: tanks near the camera appear, the others go, everybody in them is up to date
local function refresh()
	local cam = Workspace.CurrentCamera
	local plots = Workspace:FindFirstChild("Plots")
	if not cam or not plots then
		return
	end
	local dist = near()
	local seen = {}
	for _, plot in plots:GetChildren() do
		local userId = plot:GetAttribute("OwnerUserId")
		local base = plot:FindFirstChild("Base")
		local owner = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if not owner or not base or not base:IsA("BasePart") or owner:GetAttribute("Aquarium") == nil then
			continue
		end
		local at = Plan.TankCFrame(base.CFrame * CFrame.new(0, base.Size.Y / 2, 0))
		local tank = tanks[plot]
		if (at.Position - cam.CFrame.Position).Magnitude > dist + (if tank then GAP else 0) then
			continue
		end
		if tank and tank.Owner ~= owner then
			remove(plot)
			tank = nil :: any
		end
		if not tank then
			tank = build(owner, at)
			tanks[plot] = tank
		end
		seen[plot] = true
		populate(tank)
	end
	for plot in tanks do
		if not seen[plot] then
			remove(plot)
		end
	end
end

task.spawn(function()
	while true do
		refresh()
		task.wait(0.5)
	end
end)

RunService.Heartbeat:Connect(function()
	if next(tanks) == nil then
		return
	end
	local eye = Workspace.CurrentCamera.CFrame
	local now = Workspace:GetServerTimeNow()
	for _, tank in tanks do
		listen(tank, now)
		if tank.BubbleTill > 0 and now > tank.BubbleTill then
			tank.BubbleTill = 0
			SpeechBubble.Hide(tank.Bubble)
		end
		local to = tank.At.Position - eye.Position
		if to.Magnitude > 20 and to.Unit:Dot(eye.LookVector) < 0.2 then
			continue -- behind the camera
		end
		for _, f in tank.Fish do
			local cf, asleep = Plan.At(f.Swim, now, tank.React)
			f.Root.CFrame = tank.Water * cf -- the rest is welded to it
			if asleep ~= f.Asleep then
				f.Asleep = asleep
				f.Tag.Text = nameOf(f)
			end
		end
	end
end)
