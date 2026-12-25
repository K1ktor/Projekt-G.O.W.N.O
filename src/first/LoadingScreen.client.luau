-- Loading screen: game title, a bouncing crate that throws out "+1", a progress bar and rotating tips (LoadingTips).
-- Lives in ReplicatedFirst, so it runs before anything else of the game is there: it uses nothing from Shared or UI
-- and downloads no images.
--
-- It goes away as soon as the game can be played: map loaded, UI built and save applied (Main.client sets the
-- attribute Ready on InfluencerCratesUI), player standing in their base. Whatever happens, it is gone after HARD_LIMIT
-- seconds, and from SKIP_AFTER seconds on there is a PLAY NOW button.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local HARD_LIMIT = 25 -- s, longer than one normal save load
local SKIP_AFTER = 8
local BASE_WAIT = 4 -- s after Ready: with streaming the base can come a moment later, don't wait for it forever
local TIP_SECONDS = 5
local BOUNCE = 0.85 -- s per jump of the crate

local WIDTH, HEIGHT = 900, 620 -- design size, scaled to the screen
local INK = Color3.fromRGB(22, 18, 38)
local WHITE = Color3.new(1, 1, 1)
local YELLOW, ORANGE = Color3.fromRGB(255, 240, 130), Color3.fromRGB(255, 145, 20)
local CYAN, BLUE = Color3.fromRGB(130, 240, 255), Color3.fromRGB(25, 130, 255)
local PINK, PURPLE = Color3.fromRGB(255, 45, 140), Color3.fromRGB(95, 30, 175)
local GREEN = Color3.fromRGB(60, 220, 90)

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local tips = require(script.Parent:WaitForChild("LoadingTips"))
local startedAt = os.clock()

local function new(className: string, props: { [string]: any }): any
	local inst = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end

local function frame(props: { [string]: any }, radius: number?, stroke: number?): Frame
	props.BorderSizePixel = 0
	local f = new("Frame", props)
	if radius then
		new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = f })
	end
	if stroke then
		new("UIStroke", { Color = INK, Thickness = stroke, Parent = f })
	end
	return f
end

local function gradient(parent: Instance, a: Color3, b: Color3, rotation: number)
	new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rotation, Parent = parent })
end

local function label(props: { [string]: any }, outline: number?): TextLabel
	local all: { [string]: any } = { BackgroundTransparency = 1, Font = Enum.Font.LuckiestGuy, TextColor3 = WHITE, TextWrapped = true }
	for k, v in props do
		all[k] = v
	end
	local l = new("TextLabel", all)
	if outline then
		new("UIStroke", { Color = INK, Thickness = outline, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round, Parent = l })
	end
	return l
end

----------------------------------------------------------------------
-- Building the screen
----------------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "LoadingScreen",
	IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None, -- also under the notch
	ResetOnSpawn = false,
	DisplayOrder = 1000,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})
-- first of all the way out, so nothing below can leave a player stuck behind this screen
task.delay(HARD_LIMIT + 2, function()
	gui:Destroy()
end)

-- Active: taps don't reach the game underneath. One tap = next tip.
local screen = new("TextButton", { Name = "Screen", Text = "", AutoButtonColor = false, BorderSizePixel = 0, BackgroundColor3 = WHITE, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = gui })
gradient(screen, PINK, PURPLE, 65)

local rays = frame({ Name = "Rays", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(10, 10), Parent = screen })
for i = 0, 5 do
	frame({ BackgroundColor3 = WHITE, BackgroundTransparency = 0.92, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(150, 4000), Rotation = i * 30, Parent = rays })
end

local content = frame({ Name = "Content", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(WIDTH, HEIGHT), Parent = screen })
local scale = new("UIScale", { Parent = content })
local function fit()
	local size = gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		scale.Scale = math.clamp(math.min(size.X / (WIDTH + 40), size.Y / (HEIGHT + 30)), 0.3, 1.7)
	end
end
fit()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

-- title, sticker style like the store art
local function titleLine(text: string, y: number, size: number, a: Color3, b: Color3)
	local box = { Text = text, TextSize = size, Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, size + 6), Parent = content }
	local back = label(box, 14)
	back.ZIndex = 1
	back:FindFirstChildOfClass("UIStroke").Color = WHITE
	local front = label(box, 7)
	front.ZIndex = 2
	gradient(front, a, b, 90)
end
titleLine("+1 FAME", 8, 100, YELLOW, ORANGE)
titleLine("GO VIRAL TYCOON", 118, 62, CYAN, BLUE)
local ribbon = frame({ Name = "Ribbon", BackgroundColor3 = PINK, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 194), Size = UDim2.fromOffset(440, 42), ZIndex = 3, Rotation = -1, Parent = content }, 10, 4)
label({ Text = "ADVENTURE ESCAPE", TextSize = 30, Size = UDim2.fromScale(1, 1), Parent = ribbon }, 3)

-- the crate, drawn from frames
local GROUND = 428
local shadow = frame({ Name = "Shadow", BackgroundColor3 = INK, BackgroundTransparency = 0.6, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, GROUND), Size = UDim2.fromOffset(150, 16), Parent = content }, 8)
local crate = frame({ Name = "Crate", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, GROUND), Size = UDim2.fromOffset(130, 118), ZIndex = 4, Parent = content })
local box = frame({ BackgroundColor3 = WHITE, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.new(1, -10, 1, -26), Parent = crate }, 12, 5)
gradient(box, YELLOW, ORANGE, 90)
label({ Text = "?", TextSize = 58, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 1, -8), Parent = box }, 5)
local lid = frame({ BackgroundColor3 = PINK, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.new(1, 8, 0, 32), ZIndex = 2, Parent = crate }, 10, 5)

local pops = {}
for i = 1, 6 do
	local color = ({ YELLOW, CYAN, GREEN })[(i - 1) % 3 + 1]
	pops[i] = { Label = label({ Name = "Pop", Text = "+1", TextSize = 44, TextColor3 = color, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(80, 50), Visible = false, ZIndex = 5, Parent = content }, 4), At = -10, Side = 0 }
end

-- progress
local bar = frame({ Name = "Bar", BackgroundColor3 = INK, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 446), Size = UDim2.fromOffset(560, 32), Parent = content }, 16, 5)
local fill = frame({ Name = "Fill", BackgroundColor3 = WHITE, Size = UDim2.fromScale(0.06, 1), Parent = bar }, 16)
gradient(fill, Color3.fromRGB(150, 255, 140), GREEN, 90)
local status = label({ Name = "Status", Text = "", TextSize = 20, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = bar }, 2)

-- tip
local card = frame({ Name = "Tip", BackgroundColor3 = Color3.fromRGB(45, 24, 100), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 508), Size = UDim2.fromOffset(780, 100), Parent = content }, 18, 5)
local tag = frame({ Name = "Tag", BackgroundColor3 = GREEN, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(110, 32), ZIndex = 3, Rotation = -3, Parent = card }, 10, 4)
local tagText = label({ Text = "TIP", TextSize = 21, Size = UDim2.fromScale(1, 1), Parent = tag }, 2)
local tipText = label({ Name = "Text", Font = Enum.Font.FredokaOne, TextSize = 27, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54), Size = UDim2.new(1, -44, 1, -26), Parent = card })
local tipPop = new("UIScale", { Parent = tipText })

local skip = new("TextButton", {
	Name = "Skip", Text = "PLAY NOW", Font = Enum.Font.LuckiestGuy, TextSize = 30, TextColor3 = WHITE, BackgroundColor3 = GREEN, BorderSizePixel = 0,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 356), Size = UDim2.fromOffset(200, 72), Visible = false, ZIndex = 6, Parent = content,
})
new("UICorner", { CornerRadius = UDim.new(0, 14), Parent = skip })
new("UIStroke", { Color = INK, Thickness = 5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = skip })
new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = skip })

ReplicatedFirst:RemoveDefaultLoadingScreen()

----------------------------------------------------------------------
-- Tips: two useful ones, then a joke; nothing repeats until all were shown
----------------------------------------------------------------------
local rng = Random.new()
local function deck(list: { any }): () -> any
	local left = {}
	return function()
		if #left == 0 then
			left = table.clone(list)
		end
		return table.remove(left, rng:NextInteger(1, #left))
	end
end
local nextUseful, nextJoke = deck(tips.Tips), deck(tips.Jokes)
local shown, tipAt = 0, 0

local function showTip()
	shown += 1
	tipAt = os.clock()
	local joke = shown % 3 == 0
	tipText.Text = if joke then nextJoke() else nextUseful().Text
	tagText.Text = if joke then "FUN FACT" else "TIP"
	tag.BackgroundColor3 = if joke then PINK else GREEN
	tipPop.Scale = 0.9
	TweenService:Create(tipPop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end
showTip()
screen.Activated:Connect(function()
	if os.clock() - tipAt > 0.3 then
		showTip()
	end
end)

----------------------------------------------------------------------
-- Is the game ready?
----------------------------------------------------------------------
local function inBase(): boolean
	local player = Players.LocalPlayer
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local index = player:GetAttribute("PlotIndex")
	local plots = Workspace:FindFirstChild("Plots")
	local plot = index and plots and plots:FindFirstChild("Plot" .. index)
	local floor = plot and plot:FindFirstChild("Base")
	return root ~= nil and floor ~= nil and (floor.Position - root.Position).Magnitude < 150
end

local STEPS = {
	{ Text = "Loading the islands...", Done = function() return game:IsLoaded() end },
	{ Text = "Hanging up the buttons...", Done = function() return playerGui:FindFirstChild("InfluencerCratesUI") ~= nil end },
	{ Text = "Waking up your influencers...", Done = function() return playerGui.InfluencerCratesUI:GetAttribute("Ready") == true end },
	{ Text = "Rolling out your base...", Done = inBase },
}
local step, stepAt = 1, startedAt

local closed = false
local render: RBXScriptConnection
local function close()
	if closed then
		return
	end
	closed = true
	screen.Active = false
	screen.Interactable = false
	-- curtain up; the game underneath is already running
	TweenService:Create(screen, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0, -1.05) }):Play()
	task.delay(0.5, function()
		render:Disconnect()
		gui:Destroy()
	end)
end
skip.Activated:Connect(close)

----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------
local progress, lastBeat = 0.06, 0
render = RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	local t = now - startedAt
	rays.Rotation = t * 8

	-- crate: jump, squash on landing, lid flies up a bit, "+1" pops out at the top of every jump
	local phase = (t / BOUNCE) % 1
	local height = 4 * phase * (1 - phase)
	local squash = math.max(0, 1 - height * 5) * 0.14
	crate.Position = UDim2.new(0.5, 0, 0, GROUND - height * 46)
	crate.Size = UDim2.fromOffset(130 * (1 + squash), 118 * (1 - squash))
	crate.Rotation = math.sin(t / BOUNCE * math.pi) * 5
	lid.Position = UDim2.new(0.5, 0, 0, -height * 14)
	shadow.Size = UDim2.fromOffset(150 - height * 50, 16)

	local beat = math.floor(t / BOUNCE + 0.5)
	if beat ~= lastBeat then
		lastBeat = beat
		local pop = pops[beat % #pops + 1]
		pop.At, pop.Side = now, (if beat % 2 == 0 then 1 else -1) * rng:NextNumber(70, 230)
	end
	for _, pop in pops do
		local age = (now - pop.At) / 1.5
		pop.Label.Visible = age < 1
		if age < 1 then
			local out = 1 - (1 - age) ^ 2
			pop.Label.Position = UDim2.new(0.5, pop.Side * out, 0, 320 - 210 * age + 190 * age * age)
			pop.Label.Rotation = pop.Side / 12 * out
			pop.Label.TextTransparency = math.max(0, age - 0.7) / 0.3
			pop.Label.UIStroke.Transparency = pop.Label.TextTransparency
		end
	end

	if closed then
		return
	end
	while step <= #STEPS and STEPS[step].Done() do
		step += 1
		stepAt = now
	end
	-- inside a step the bar creeps on, but never claims the step is done
	local goal = math.min(1, (step - 1 + 0.8 * (1 - math.exp(-(now - stepAt) / 5))) / #STEPS)
	progress += (math.max(goal, progress) - progress) * math.min(1, dt * 8)
	fill.Size = UDim2.fromScale(math.max(0.06, progress), 1)
	status.Text = if step <= #STEPS then STEPS[step].Text else "GO VIRAL!"

	if now - tipAt > TIP_SECONDS then
		showTip()
	end
	skip.Visible = t > SKIP_AFTER
	if step > #STEPS or t > HARD_LIMIT or (step == #STEPS and now - stepAt > BASE_WAIT) then
		close()
	end
end)
