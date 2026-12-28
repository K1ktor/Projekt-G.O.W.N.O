-- Cat: name, fur and collar of the cat in your base (Menu -> Cat). Server: CatService, rules: Shared/BaseCat.
-- Left = the cat in 3D, right = the name box and the colours. Everything is free and changes at once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BaseCat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BaseCat"))
local Theme = require(script.Parent.Theme)

local Cat = {}

local PINK = Color3.fromRGB(235, 100, 170)
local FOV = 30
local me = Players.LocalPlayer

local ctx: any
local panel: any
local view: ViewportFrame
local model: Model? = nil
local drawn: { { Part: BasePart, Joint: string, Offset: CFrame } } = {}
local shownKey = ""
local nameLabel: TextLabel
local input: TextBox
local coats: { [string]: UIStroke } = {}
local collars: { [number]: UIStroke } = {}

local function draw(look: BaseCat.Look)
	if model then
		model:Destroy()
	end
	local m = Instance.new("Model")
	table.clear(drawn)
	for _, def in BaseCat.Parts(look) do
		local p: any = Instance.new(if def.Shape == "Wedge" then "WedgePart" else "Part")
		if def.Shape == "Ball" then
			p.Shape = Enum.PartType.Ball
		end
		p.Size, p.Color, p.Anchored = def.Size, def.Color, true
		p.Material = if def.Neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Parent = m
		table.insert(drawn, { Part = p, Joint = def.Joint, Offset = def.CF })
	end
	m.Parent = view
	model = m
end

local function pose()
	local joints = BaseCat.Pose("Sit", os.clock())
	for _, d in drawn do
		d.Part.CFrame = joints[d.Joint] * d.Offset
	end
end

local function refresh()
	if not panel.IsOpen then
		return
	end
	local saved = ctx.Snapshot and ctx.Snapshot.Cat
	local custom = if type(saved) == "table" then saved else {}
	local look = BaseCat.Look(me.UserId, { Name = me:GetAttribute("CatName"), Coat = custom.Coat, Collar = custom.Collar })
	nameLabel.Text = look.Name
	local collar = table.find(BaseCat.Collars, look.Collar)
	for id, stroke in coats do
		stroke.Color = if id == look.Coat.Id then Theme.Colors.Yellow else Theme.Ink
	end
	for i, stroke in collars do
		stroke.Color = if i == collar then Theme.Colors.Yellow else Theme.Ink
	end
	local key = look.Coat.Id .. tostring(collar)
	if key ~= shownKey then
		shownKey = key
		draw(look)
		pose()
	end
end

local function save()
	local name = BaseCat.CleanName(input.Text)
	if name then
		Theme.PlaySound("Click", 0.4)
		ctx.Fire("CatAction", "Name", name)
		input.Text = ""
	end
end

local function swatches(parent: Instance, y: number, count: number, columns: number, build: (number) -> (TextButton, () -> ()))
	local grid = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, y), Size = UDim2.new(1, 0, 0, math.ceil(count / columns) * 64), Parent = parent })
	Theme.new("UIGridLayout", { CellSize = UDim2.new(1 / columns, -10, 0, 54), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	for i = 1, count do
		local button, act = build(i)
		button.LayoutOrder = i
		button.Parent = grid
		button.Activated:Connect(function()
			Theme.PlaySound("Click", 0.4)
			act()
		end)
	end
end

local function swatch(name: string, color: Color3): (TextButton, UIStroke)
	local b = Theme.new("TextButton", { Name = name, Text = "", AutoButtonColor = false, BackgroundColor3 = color })
	Theme.Corner(b, 14)
	return b, Theme.Stroke(b, Theme.Ink, 4)
end

local function build()
	local left = Theme.new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.new(0, 300, 1, 0), Parent = panel.Content })
	Theme.Corner(left, 16)
	Theme.Stroke(left, Theme.Colors.Dark, 3)
	Theme.Gradient(left, Color3.fromRGB(110, 170, 240), Color3.fromRGB(90, 90, 180), 90)
	view = Theme.new("ViewportFrame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -54), Parent = left })
	view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(175, 172, 188), Color3.new(1, 1, 1), Vector3.new(0.4, -1, 1)
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	cam.CFrame = CFrame.lookAt(Vector3.new(-3.6, 2.8, -7.4), Vector3.new(0, 1.35, 0))
	cam.Parent = view
	view.CurrentCamera = cam
	nameLabel = Theme.Label({ Name = "CatName", Text = "", TextSize = 30, Font = Theme.FontTitle, TextWrapped = false, Position = UDim2.fromOffset(8, 10), Size = UDim2.new(1, -16, 0, 40), Parent = left })

	local right = Theme.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(318, 0), Size = UDim2.new(1, -318, 1, 0), Parent = panel.Content })
	local function head(text: string, y: number)
		Theme.Label({ Text = text, TextSize = 22, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(4, y), Size = UDim2.new(1, -8, 0, 28), Parent = right })
	end
	head("NAME", 0)
	input = Theme.new("TextBox", {
		Name = "NameBox", BackgroundColor3 = Theme.Colors.BgLight, PlaceholderText = "Name your cat...", PlaceholderColor3 = Theme.Colors.SubText,
		Text = "", ClearTextOnFocus = false, Font = Theme.FontBody, TextSize = 22, TextColor3 = Theme.Colors.White,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(4, 32), Size = UDim2.new(1, -142, 0, 48), Parent = right,
	}) :: TextBox
	Theme.Corner(input, 12)
	Theme.Stroke(input, Theme.Colors.Dark, 2)
	Theme.Padding(input, 10)
	input:GetPropertyChangedSignal("Text"):Connect(function()
		local short = BaseCat.Shorten(input.Text)
		if short ~= input.Text then
			input.Text = short
		end
	end)
	input.FocusLost:Connect(function(enter: boolean)
		if enter then
			save()
		end
	end)
	Theme.Button({ Text = "SAVE", TextSize = 21, Radius = 12, Color = Theme.Colors.Green, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, 32), Size = UDim2.fromOffset(122, 48), Parent = right, Callback = save } :: any)

	head("FUR", 92)
	swatches(right, 124, #BaseCat.Coats, 5, function(i)
		local coat = BaseCat.Coats[i]
		local b, stroke = swatch("Coat_" .. coat.Id, coat.Fur)
		-- a stripe of the second colour, so stripes and patches can be told from plain fur
		local mark = Theme.new("Frame", { BackgroundColor3 = if coat.Pattern == "plain" then coat.Light else coat.Mark, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -24, 0, 12), Parent = b })
		Theme.Corner(mark, 6)
		coats[coat.Id] = stroke
		return b, function()
			ctx.Fire("CatAction", "Coat", coat.Id)
		end
	end)
	head("COLLAR", 260)
	swatches(right, 292, #BaseCat.Collars, 6, function(i)
		local b, stroke = swatch("Collar_" .. i, BaseCat.Collars[i])
		collars[i] = stroke
		return b, function()
			ctx.Fire("CatAction", "Collar", i)
		end
	end)
end

function Cat.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "🐱 YOUR CAT", Color = PINK, Width = 780, Height = 540 })
	ctx.RegisterPanel("Cat", panel)
	build()
	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)
	me:GetAttributeChangedSignal("CatName"):Connect(refresh)
	RunService.RenderStepped:Connect(function()
		if panel.IsOpen then
			pose()
		end
	end)
end

return Cat
