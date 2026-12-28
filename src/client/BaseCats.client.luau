-- BaseCats: every occupied base has a cat that wanders, sits, naps and can be petted (hearts + purr).
-- Decoration only and local only: no part collides or answers raycasts. The server only hears "PetCat" (hidden trophies).
-- Rules, model and poses: Shared/BaseCat. The way it walks comes from the server clock, so all players see the
-- cat in the same place; petting is shown to the player who pets, then their cat hurries to catch up.
-- Cost: ~30 parts per cat, moved with one BulkMoveTo and only near the camera (DIST; less with Effects Low/Off).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseCat = require(Shared:WaitForChild("BaseCat"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Keys = require(script.Parent:WaitForChild("UI"):WaitForChild("Keys"))

local localPlayer = Players.LocalPlayer
local DIST, DIST_LOW = 260, 130
local PET_TIME = 3.2
local CATCH_UP = 0.6 -- extra speed after petting
local HEARTS = 7
local HEART_COLORS = { Color3.fromRGB(255, 80, 130), Color3.fromRGB(255, 130, 190), Color3.fromRGB(255, 60, 90) }

type Cat = {
	UserId: number,
	Key: string, -- what its owner picked (name, fur, collar)
	Frame: CFrame,
	Route: any,
	Model: Model,
	Root: BasePart, -- invisible, carries the prompt, hearts and sound
	Prompt: ProximityPrompt,
	Zzz: BillboardGui,
	Parts: { BasePart },
	PartJoint: { string },
	Offsets: { CFrame },
	Joints: { [string]: CFrame },
	Place: CFrame?,
	Lag: number,
	PetUntil: number,
	Mood: string,
}
local cats: { [Instance]: Cat } = {} -- by plot

local folder = Instance.new("Folder")
folder.Name = "BaseCats"
folder.Parent = Workspace

local function decor(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

local function hearts(cat: Cat)
	for i = 1, HEARTS do
		task.delay((i - 1) * 0.22, function()
			if not cat.Root.Parent then
				return
			end
			local gui = Instance.new("BillboardGui")
			gui.Name = "Heart"
			gui.Adornee = cat.Root
			gui.Size = UDim2.fromScale(0.9, 0.9)
			gui.StudsOffsetWorldSpace = Vector3.new(math.random() * 1.6 - 0.8, 2, math.random() * 1.6 - 0.8)
			gui.LightInfluence = 0
			gui.MaxDistance = 90
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.5)
			label.Size = UDim2.fromScale(0.2, 0.2)
			label.Text = "♥"
			label.TextScaled = true
			label.Font = Enum.Font.GothamBlack
			label.TextColor3 = HEART_COLORS[i % #HEART_COLORS + 1]
			label.TextStrokeColor3 = Color3.new(1, 1, 1)
			label.TextStrokeTransparency = 0.4
			label.Parent = gui
			gui.Parent = cat.Root
			TweenService:Create(label, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromScale(1, 1) }):Play()
			local rise = gui.StudsOffsetWorldSpace + Vector3.new(math.random() - 0.5, 2.6, 0)
			TweenService:Create(gui, TweenInfo.new(1.5, Enum.EasingStyle.Sine), { StudsOffsetWorldSpace = rise }):Play()
			task.wait(0.9)
			local fade = TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 })
			fade:Play()
			fade.Completed:Wait()
			gui:Destroy()
		end)
	end
end

local function pet(cat: Cat)
	local now = os.clock()
	if now < cat.PetUntil then
		return
	end
	cat.PetUntil = now + PET_TIME
	cat.Prompt.Enabled = false
	hearts(cat)
	Sounds.PlayAt("CatPurr", cat.Root)
	task.delay(PET_TIME + 0.8, function()
		cat.Prompt.Enabled = true
	end)
end

local function zzz(root: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "Zzz"
	gui.Adornee = root
	gui.Size = UDim2.fromScale(1.6, 0.9)
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "z Z z"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.fromRGB(190, 225, 255)
	label.TextStrokeTransparency = 0.5
	label.Parent = gui
	gui.Parent = root
	return gui
end

-- what the owner picked (CatService): player attributes
local function customOf(userId: number): (BaseCat.Custom, string)
	local owner = Players:GetPlayerByUserId(userId)
	local custom = if owner
		then { Name = owner:GetAttribute("CatName"), Coat = owner:GetAttribute("CatCoat"), Collar = owner:GetAttribute("CatCollar") }
		else {}
	return custom, ("%s;%s;%s"):format(tostring(custom.Name), tostring(custom.Coat), tostring(custom.Collar))
end

local function addCat(plot: Instance, userId: number, frame: CFrame)
	local custom, key = customOf(userId)
	local look = BaseCat.Look(userId, custom)
	local model = Instance.new("Model")
	model.Name = "BaseCat"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.4, 0.4, 0.4)
	root.Transparency = 1
	root.CastShadow = false
	decor(root)
	root.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PetPrompt"
	prompt.ObjectText = look.Name
	prompt.ActionText = "Pet"
	-- its own key, so the cat never takes E away from crates, stealing or cars next to it (T = emotes, P = photo mode)
	prompt.KeyboardKeyCode = Keys.Get("PetCat").Key
	prompt.GamepadKeyCode = Keys.Get("PetCat").Pad
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = root

	local cat: Cat = {
		UserId = userId, Key = key, Frame = frame, Route = BaseCat.Route(userId), Model = model, Root = root, Prompt = prompt, Zzz = zzz(root),
		Parts = {}, PartJoint = {}, Offsets = {}, Joints = {}, Place = nil, Lag = 0, PetUntil = 0, Mood = "",
	}
	for _, def in BaseCat.Parts(look) do
		local p: any = Instance.new(if def.Shape == "Wedge" then "WedgePart" else "Part")
		p.Name = def.Name
		if def.Shape == "Ball" then
			p.Shape = Enum.PartType.Ball
		end
		p.Size = def.Size
		p.Color = def.Color
		p.Material = if def.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.CastShadow = def.Name == "Torso" or def.Name == "Skull"
		decor(p)
		p.Parent = model
		table.insert(cat.Parts, p)
		table.insert(cat.PartJoint, def.Joint)
		table.insert(cat.Offsets, def.CF)
	end
	prompt.Triggered:Connect(function()
		pet(cat)
		Remotes.Event("PetCat"):FireServer(userId)
	end)
	cats[plot] = cat
	-- parented by the first step near the camera, already in its place
end

-- plots come and go: owners join and leave, map streaming loads and drops the Base part
local function refresh()
	local plots = Workspace:FindFirstChild("Plots")
	local seen = {}
	for _, plot in if plots then plots:GetChildren() else {} do
		local userId = plot:GetAttribute("OwnerUserId")
		local base = plot:FindFirstChild("Base")
		if type(userId) == "number" and base and base:IsA("BasePart") then
			seen[plot] = true
			local cat = cats[plot]
			if cat and (cat.UserId ~= userId or cat.Key ~= select(2, customOf(userId))) then
				cats[plot].Model:Destroy()
				cats[plot] = nil
			end
			if not cats[plot] then
				addCat(plot, userId, base.CFrame * CFrame.new(0, base.Size.Y / 2, 0))
			end
		end
	end
	for plot, cat in cats do
		if not seen[plot] then
			cat.Model:Destroy()
			cats[plot] = nil
		end
	end
end
task.spawn(function()
	while true do
		refresh()
		task.wait(1)
	end
end)

RunService.Heartbeat:Connect(function(dt)
	local cam = Workspace.CurrentCamera
	if not cam or next(cats) == nil then
		return
	end
	local quality = localPlayer:GetAttribute("FxQuality")
	local dist = if quality == "Low" or quality == "Off" then DIST_LOW else DIST
	local eye = cam.CFrame.Position
	local clock, serverTime = os.clock(), Workspace:GetServerTimeNow()
	local parts: { BasePart }, cfs: { CFrame } = {}, {}
	for _, cat in cats do
		local petted = clock < cat.PetUntil
		cat.Lag = if petted then cat.Lag + dt else math.max(0, cat.Lag - dt * CATCH_UP)
		local mood, spot, dir = BaseCat.At(cat.Route, serverTime - cat.Lag)
		local pos = cat.Frame * spot
		if (pos - eye).Magnitude > dist then
			if cat.Model.Parent then
				cat.Model.Parent = nil
				cat.Place = nil
			end
			continue
		end
		if petted then
			mood = "Happy"
		end

		-- turn softly; a resting cat keeps the direction it came from
		local place = cat.Place
		local rot = if place then place.Rotation else cat.Frame.Rotation
		if dir and not petted then
			local want = CFrame.lookAt(Vector3.zero, cat.Frame:VectorToWorldSpace(dir))
			rot = if place then rot:Lerp(want, math.min(1, dt * 7)) else want
		end
		local now = rot + pos
		cat.Place = now

		-- joints glide from pose to pose
		local fresh = cat.Model.Parent == nil
		local blend = if fresh then 1 else math.min(1, dt * (if mood == "Walk" then 16 else 7))
		for joint, target in BaseCat.Pose(mood, clock) do
			local old = cat.Joints[joint]
			cat.Joints[joint] = if old and blend < 1 then old:Lerp(target, blend) else target
		end
		for i, p in cat.Parts do
			table.insert(parts, p)
			table.insert(cfs, now * cat.Joints[cat.PartJoint[i]] * cat.Offsets[i])
		end
		table.insert(parts, cat.Root)
		table.insert(cfs, now * CFrame.new(0, 1, 0))
		if mood ~= cat.Mood then
			cat.Mood = mood
			cat.Zzz.Enabled = mood == "Nap"
		end
		if mood == "Nap" then
			cat.Zzz.StudsOffsetWorldSpace = Vector3.new(0, 1.7 + math.sin(clock * 1.5) * 0.2, 0)
		end
		if fresh then
			cat.Model.Parent = folder
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
