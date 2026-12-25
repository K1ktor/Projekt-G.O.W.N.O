-- Fusion: the client side of the fusion machine in the base (FusionService, rules in Config.Fusion).
--   * window "PICK AN INFLUENCER": opened by an empty tube with empty hands, one tap puts somebody in
--   * the show after the lever: everybody nearby sees both influencers spin, get sucked into the chamber and come out as
--     one hybrid. The owner also gets the camera and the full-screen result (UI/TradeUpResult).
-- Positions and times: Shared.FusionScene. Follows Settings "Effects" (attribute FxQuality).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FusionScene = require(Shared:WaitForChild("FusionScene"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Vacations = require(Shared:WaitForChild("Vacations"))
local Theme = require(script.Parent.Theme)
local TradeUpResult = require(script.Parent.TradeUpResult)

local Fusion = {}

local C = Theme.Colors
local WHITE = Color3.new(1, 1, 1)
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local NEAR = 250 -- studs: further away the show isn't drawn
local CUES = {
	{ 0, "Lock", 0.9, 0.9 },
	{ FusionScene.SPIN, "BeamCharge", 0.8, 1 },
	{ FusionScene.SUCK, "Whoosh", 1, 0.8 },
	{ FusionScene.SUCK + 0.4, "Zap", 0.7, 1.1 },
	{ FusionScene.MIX, "Zap", 0.9, 0.9 },
	{ FusionScene.MIX + 0.5, "Zap", 0.9, 1.2 },
	{ FusionScene.MIX + 0.9, "Zap", 1, 1.5 },
	{ FusionScene.BOOM, "RebirthBoom", 0.9, 1.2 },
}

local ctx: any
local panel: any
local listFrame: ScrollingFrame
local empty: TextLabel
local side = "A"
local inTube: string? = nil -- uid of the influencer in the other tube
local watching = false -- my own show has the screen

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
local function rebuild()
	for _, ch in listFrame:GetChildren() do
		if ch:IsA("TextButton") then
			ch:Destroy()
		end
	end
	local all = Vacations.Home(ctx.Snapshot, Theme.Now())
	local other = inTube and all[inTube]
	local list = {}
	for uid, rec in all do
		if uid ~= inTube and Config.CanFuse(rec) and not (other and other.Id == rec.Id) then
			table.insert(list, { Uid = uid, Rec = rec, Income = Theme.RecordIncome(rec) })
		end
	end
	table.sort(list, function(a, b)
		if a.Income ~= b.Income then
			return a.Income > b.Income
		end
		return a.Uid < b.Uid
	end)
	empty.Visible = #list == 0
	for i, entry in list do
		local rec = entry.Rec
		local inf = Config.Influencers[rec.Id]
		local card: TextButton = Theme.new("TextButton", {
			AutoButtonColor = false,
			Text = "",
			BackgroundColor3 = C.Card,
			LayoutOrder = i,
			Parent = listFrame,
		})
		Theme.Corner(card, 14)
		Theme.Stroke(card, Theme.RarityBg(inf.Rarity), 3)
		local av = Theme.Avatar(card, rec.Id, UDim2.fromOffset(84, 98), rec.Mutation)
		av.AnchorPoint = Vector2.new(0.5, 0)
		av.Position = UDim2.new(0.5, 0, 0, 8)
		Theme.Label({ Text = inf.Name, TextSize = 16, Position = UDim2.fromOffset(4, 108), Size = UDim2.new(1, -8, 0, 34), Parent = card })
		local stars = Config.StarsFromCopies(rec.Copies)
		Theme.Label({
			Text = Theme.Money(entry.Income) .. "/s" .. (if stars > 1 then "  " .. stars .. "★" else ""),
			TextSize = 18,
			TextColor3 = C.Cash,
			TextStrokeTransparency = 0,
			Position = UDim2.fromOffset(2, 143),
			Size = UDim2.new(1, -4, 0, 22),
			Parent = card,
		})
		card.Activated:Connect(function()
			Theme.PlaySound("Click", 0.4)
			panel:Close()
			ctx.Fire("FusionAction", "Put", side, entry.Uid)
		end)
	end
end

local function buildPanel()
	panel = Theme.Panel(ctx.Gui, { Title = "🧬 PICK AN INFLUENCER", Color = C.Purple, Width = 860, Height = 580 })
	ctx.RegisterPanel("Fusion", panel)
	listFrame = Theme.Scroller(panel.Content)
	Theme.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(142, 172),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = listFrame,
	})
	empty = Theme.Label({
		Text = "Nobody to fuse. Open more crates!",
		TextSize = 26,
		Visible = false,
		Size = UDim2.fromScale(1, 1),
		Parent = panel.Content,
	})
end

----------------------------------------------------------------------
-- The show
----------------------------------------------------------------------
local function fxPart(parent: Instance, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = "FusionFx"
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 1
	p.Size = Vector3.one
	p.Parent = parent
	return p
end

-- an influencer without the podium, pivot at the feet
local function figure(parent: Instance, id: string): Model
	local model = require(Shared.Models.ModelLibrary).Influencer(id, {})
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if d:GetAttribute("Group") == "set" then
				d:Destroy()
			else
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
	end
	model.PrimaryPart = nil
	model.WorldPivot = CFrame.new(0, tonumber(model:GetAttribute("FloorY")) or 0, 0)
	model.Parent = parent
	return model
end

local function place(model: Model, frame: CFrame, pose: FusionScene.Pose?)
	if not pose then
		model.Parent = nil
		return
	end
	model:ScaleTo(pose.Scale)
	-- models look along -Z, the front of the machine is +Z
	model:PivotTo(frame * CFrame.new(pose.Position) * CFrame.Angles(0, math.pi + pose.Yaw, 0))
end

local function emitter(parent: BasePart, colors: ColorSequence, speed: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Color = colors
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = parent
	return e
end

local function play(info: any)
	local machine = info.Machine
	if typeof(machine) ~= "Instance" or type(info.Result) ~= "table" then
		return
	end
	local frame, leverCF = machine:GetAttribute("MachineCF"), machine:GetAttribute("LeverCF")
	local mine = info.UserId == Players.LocalPlayer.UserId
	local cam = Workspace.CurrentCamera
	if typeof(frame) ~= "CFrame" or not mine and (not cam or (cam.CFrame.Position - frame.Position).Magnitude > NEAR) then
		return
	end
	local fx = Players.LocalPlayer:GetAttribute("FxQuality")
	local folder = Instance.new("Folder")
	folder.Name = "FusionShow"
	folder.Parent = Workspace

	local a, b = figure(folder, info.A.Id), figure(folder, info.B.Id)
	local child = figure(folder, info.Result.Id)
	child.Parent = nil
	local colorA = Color3.fromRGB(0, 220, 255)
	local colorB = Color3.fromRGB(255, 60, 200)
	local color = Theme.RarityColor(info.Result.Rarity)
	local core = fxPart(folder, colorA)
	core.CFrame = frame * CFrame.new(0, FusionScene.CORE_Y, 0)
	local wave = fxPart(folder, color)
	wave.CFrame = core.CFrame
	local light = Instance.new("PointLight")
	light.Range = 0
	light.Brightness = 3
	light.Parent = core
	local swirl = emitter(core, ColorSequence.new(colorA, colorB), 8)
	local burst = emitter(core, ColorSequence.new(WHITE, color), 34)

	local lever = {}
	if typeof(leverCF) == "CFrame" then
		for _, name in { "LeverArm", "LeverKnob" } do
			local p = machine:FindFirstChild(name)
			if p and p:IsA("BasePart") then
				table.insert(lever, { Part = p, Rest = p.CFrame })
			end
		end
	end

	-- the owner: camera, no HUD, white flash, result
	local gui: ScreenGui? = nil
	local flash: Frame? = nil
	local oldType, oldFov = if cam then cam.CameraType else nil, if cam then cam.FieldOfView else 70
	local cameraMine = false
	if mine then
		watching = true
		ctx.CloseAll()
		gui = Theme.new("ScreenGui", { Name = "FusionGui", IgnoreGuiInset = true, ResetOnSpawn = false, DisplayOrder = 30, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = ctx.Gui.Parent })
		flash = Theme.new("Frame", { BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = gui })
		ctx.Gui.Enabled = false
		cameraMine = cam ~= nil
	end
	local function giveBack()
		if cameraMine then
			cameraMine = false
			local now = Workspace.CurrentCamera
			if now then
				now.CameraType = if oldType == nil or oldType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else oldType
				now.FieldOfView = oldFov
			end
		end
	end
	local function screenBack()
		giveBack()
		if gui then
			gui:Destroy()
			gui = nil
			ctx.Gui.Enabled = true
			watching = false
		end
	end

	-- somebody who joins the show late (slow connection) starts in the middle, the owner always sees all of it
	local late = if mine then 0 else math.clamp(Workspace:GetServerTimeNow() - (tonumber(info.At) or 0), 0, FusionScene.DONE)
	local start = os.clock() - late
	local cue = 1
	local boomed, carded = false, false

	local function draw(t: number)
		place(a, frame, FusionScene.Parent(t, -1))
		place(b, frame, FusionScene.Parent(t, 1))
		local pose = FusionScene.Child(t)
		if pose then
			child.Parent = folder
			place(child, frame, pose)
		end
		local size, mix = FusionScene.Core(t)
		core.Size = Vector3.one * math.max(size, 0.05)
		core.Transparency = if size > 0.05 then 0.1 else 1
		core.Color = colorA:Lerp(colorB, mix)
		light.Color = core.Color
		light.Range = size * 6
		swirl.Rate = if fx == "Off" or t < FusionScene.SPIN or t > FusionScene.BOOM then 0 elseif fx == "Low" then 12 else 40
		local radius, clear = FusionScene.Wave(t)
		wave.Size = Vector3.one * (radius or 0.05) * 2
		wave.Transparency = if radius and fx ~= "Off" then math.max(clear, 0.55) else 1
		if t >= FusionScene.BOOM and not boomed then
			boomed = true
			burst:Emit(if fx == "Off" then 0 elseif fx == "Low" then 20 else 70)
		end
		for _, l in lever do
			l.Part.CFrame = leverCF * CFrame.Angles(math.rad(FusionScene.Lever(t)), 0, 0) * leverCF:ToObjectSpace(l.Rest)
		end
		if flash then
			flash.BackgroundTransparency = 1 - FusionScene.Flash(t) * (if fx == "Off" then 0.3 else 1)
		end
		if cameraMine then
			local now = Workspace.CurrentCamera
			local from, to = FusionScene.Camera(t)
			now.CameraType = Enum.CameraType.Scriptable
			now.FieldOfView = 60
			now.CFrame = CFrame.lookAt(frame:PointToWorldSpace(from), frame:PointToWorldSpace(to))
		end
	end

	local loop: RBXScriptConnection
	local function finish()
		loop:Disconnect()
		for _, l in lever do
			if l.Part.Parent then
				l.Part.CFrame = l.Rest
			end
		end
		folder:Destroy()
		a:Destroy()
		b:Destroy()
		child:Destroy()
	end
	loop = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if t >= FusionScene.DONE or not machine.Parent then
			finish()
			if not carded then
				screenBack() -- the base was rebuilt in the middle of it
			end
			return
		end
		while CUES[cue] and CUES[cue][1] <= t do
			local c = CUES[cue]
			if t - c[1] < 0.3 then
				Sounds.PlayAt(c[2], core.Position, { Volume = c[3], Pitch = c[4] })
			end
			cue += 1
		end
		local ok, err = pcall(draw, t)
		if not ok then
			warn("[Fusion] show failed:", err)
			finish()
			if not carded then
				screenBack()
			end
			return
		end
		if mine and gui and not carded and t >= FusionScene.CARD then
			carded = true
			local shown, why = pcall(TradeUpResult.Show, gui, info.Result, function() end, screenBack)
			if not shown then
				warn("[Fusion] result failed:", why)
				screenBack()
			end
		end
	end)
end

----------------------------------------------------------------------
function Fusion.Init(c: any)
	ctx = c
	buildPanel()
	-- other panels, pop-ups and moments wait for the show like they wait for a crate scene
	local otherBusy = ctx.IsOpeningCrate
	ctx.IsOpeningCrate = function(): boolean
		return watching or (otherBusy ~= nil and otherBusy() == true)
	end
	Remotes.Event("FusionAction").OnClientEvent:Connect(function(action: string, tube: string, other: string?)
		if action == "Pick" then
			side = tube
			inTube = other
			rebuild()
			ctx.OpenPanel("Fusion")
		end
	end)
	Remotes.Event("FusionShow").OnClientEvent:Connect(function(info: any)
		if type(info) == "table" then
			play(info)
		end
	end)
end

return Fusion
