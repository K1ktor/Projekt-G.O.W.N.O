-- CloudFishing: my own fishing (server: CloudFishingService, rules: Shared/CloudFishing).
-- * a round FISH button (key R, gamepad Y) shows up when you stop at the edge of an island
-- * the same button does everything: cast, TAP! at the bite, then tap while the marker is on the green field
-- * the card over it: the bar while reeling in, then what came out of the clouds
-- The server judges every tap by the time sent with it; here the same rules only make the bar answer at once.
-- Rods, lines and floats in the world: CloudFishingView.client. The book: UI/FishingBook.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("CloudFishing"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Keys = require(script.Parent.Keys)
local CatchView = require(script.Parent.CatchView)
local FishingBook = require(script.Parent.FishingBook)

local CloudFishing = {}

local C = Config.CloudFishing
local player = Players.LocalPlayer
local BLUE = Color3.fromRGB(70, 170, 255)
local LOOK_EVERY = 0.2 -- s between two looks for an edge
local RESULT_SECONDS = 5
local BUTTON = 104
local CARD_W, CARD_H = 430, 118

local ctx: any
local slot: Frame
local root: Frame
local button: TextButton
local buttonLabel: TextLabel
local buttonGradient: UIGradient
local card: Frame
local cardStroke: UIStroke
local bar: Frame
local green: Frame
local marker: Frame
local barTitle: TextLabel
local hearts: TextLabel
local result: Frame
local resultView: Frame
local resultTitle: TextLabel
local resultText: TextLabel
local resultPay: TextLabel
local resultBadge: TextLabel

local state: any = { Phase = "Idle" }
local atEdge = false
local outward = Vector3.new(0, 0, -1) -- away from the island, where I stand
local lastTap = 0
local resultToken = 0

local function busy(): boolean
	return state.Phase == "Wait" or state.Phase == "Bite" or state.Phase == "Reel"
end

local function panelOpen(): boolean
	for name, p in ctx.Panels do
		if p.IsOpen and name ~= "DevConsole" then -- its button starts a bite while it is open
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Am I at an edge?
----------------------------------------------------------------------
local function findEdge(): Vector3?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local body = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local map = workspace:FindFirstChild("Map")
	local zones = map and map:FindFirstChild("Zones")
	if not char or not hum or not body or not map or not zones or hum.Health <= 0 or hum.SeatPart or char:GetAttribute("Knocked") then
		return nil
	end
	-- running along the edge doesn't make it pop up, stopping there does
	if not atEdge and hum.MoveDirection.Magnitude > 0.1 then
		return nil
	end
	local at = body.Position
	for _, z in zones:GetChildren() do
		local center = z:GetAttribute("Center")
		if Plan.PageOf[z.Name] and typeof(center) == "Vector3" then
			local zone = { Center = center, HalfX = z:GetAttribute("HalfX"), HalfZ = z:GetAttribute("HalfZ") }
			local float = Plan.Spot(zone, at)
			if float then
				return if Plan.Blocked(map, float) then nil else (Plan.Edge(zone, at))
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Drawing
----------------------------------------------------------------------
local function setButton(text: string, color: Color3)
	if buttonLabel.Text ~= text then
		buttonLabel.Text = text
		buttonGradient.Color = ColorSequence.new(Theme.Lighten(color, 0.25), Theme.Darken(color, 0.2))
	end
end

local function redraw()
	local phase = state.Phase
	local shown = busy() or atEdge
	root.Visible = shown or result.Visible
	button.Visible = shown
	card.Visible = phase == "Reel" or result.Visible
	bar.Visible = phase == "Reel"
	if phase == "Bite" then
		setButton("TAP!", Theme.Colors.Red)
	elseif phase == "Reel" then
		setButton("TAP!", Theme.Colors.Green)
	elseif phase == "Wait" then
		setButton("REEL IN", Theme.Colors.Grey)
	else
		setButton("🎣 FISH" .. (if Theme.IsTouch() then "" else "\n[" .. Keys.Label("Fish") .. "]"), BLUE)
	end
	-- Notifications lifts the toasts by this many HUD pixels
	player:SetAttribute("FishHud", if not root.Visible then nil elseif card.Visible then BUTTON + CARD_H + 20 else BUTTON + 10)
end

local function drawRound()
	local round = state.Rounds[state.Round]
	if not round then
		return
	end
	local look = Plan.TierLook[state.Tier]
	cardStroke.Color = look.Color
	barTitle.TextColor3 = look.Color
	barTitle.Text = look.Hint .. (if #state.Rounds > 1 then ("  %d/%d"):format(state.Round, #state.Rounds) else "")
	hearts.Text = string.rep("❤️", math.max(0, C.Misses - state.Misses))
	green.Position = UDim2.fromScale(round.Center, 0.5)
	green.Size = UDim2.fromScale(round.Width, 1)
end

local function hideResult()
	resultToken += 1
	result.Visible = false
	resultView:ClearAllChildren()
end

local function showResult(info: any)
	local catch = Plan.ById[info.Id]
	if not catch then
		return
	end
	hideResult()
	local token = resultToken
	local look = Plan.TierLook[catch.Tier]
	cardStroke.Color = look.Color
	CatchView.Create(resultView, catch.Id)
	resultTitle.Text = catch.Name
	resultTitle.TextColor3 = look.Color
	resultText.Text = catch.Joke
	resultPay.Text = ("%s kg   %s"):format(tostring(info.Kg), if info.Crate then info.Crate .. " behind you!" else "+" .. Theme.Money(info.Cash))
	resultBadge.Text = if info.New then "NEW!" elseif info.Record then "RECORD!" else ""
	result.Visible = true
	task.delay(RESULT_SECONDS, function()
		if resultToken == token then
			hideResult()
			redraw()
		end
	end)
end

local function flash(color: Color3)
	bar.BackgroundColor3 = color
	Theme.Tween(bar, 0.35, { BackgroundColor3 = Theme.Colors.Dark })
end

----------------------------------------------------------------------
-- The one button
----------------------------------------------------------------------
local function cast()
	if not atEdge then
		return
	end
	hideResult()
	local char = player.Character
	local body = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if body then
		body.CFrame = CFrame.lookAlong(body.Position, outward)
	end
	ctx.Fire("FishAction", "Cast")
end

local function reelTap()
	local round = state.Rounds[state.Round]
	local now = Theme.Now()
	if not round or now < state.Start or now - lastTap < Plan.TapGap then
		return
	end
	lastTap = now
	ctx.Fire("FishAction", "Tap", now)
	if Plan.Hit(round, now - state.Start) then
		Theme.PlaySound("FishTug", 0.8, 1 + state.Round * 0.08)
		flash(Theme.Colors.Green)
		state.Round += 1
		state.Start = now + Plan.RoundPause
	else
		Theme.PlaySound("Error", 0.4)
		flash(Theme.Colors.Red)
		state.Misses += 1
	end
	drawRound()
end

local function press()
	if panelOpen() then
		return
	end
	if state.Phase == "Reel" then
		reelTap()
	elseif busy() then
		ctx.Fire("FishAction", "Tap", Theme.Now())
	else
		cast()
	end
end

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	state = new
	if new.Phase == "Wait" then
		hideResult()
		if new.Empty then
			ctx.Toast("☁️ These clouds are nearly empty. Walk a bit along the edge.", Theme.Colors.Orange)
		end
	elseif new.Phase == "Bite" then
		Theme.PlaySound("FishBite", 0.8)
	elseif new.Phase == "Reel" then
		drawRound()
	elseif new.Phase == "Caught" then
		showResult(new)
	elseif new.Phase == "Lost" then
		ctx.Toast("🎣 " .. tostring(new.Text), Theme.Colors.Orange)
	end
	redraw()
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
local function build()
	-- cutscenes hide the slot, this file hides what is in it
	slot = Theme.new("Frame", {
		Name = "CloudFishing",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(CARD_W, BUTTON + CARD_H + 12),
		Parent = ctx.Gui,
	})
	Theme.CustomScale(slot, function(sc, vp)
		sc.Scale = math.min(Theme.HudBaseScale(), vp.X * 0.5 / CARD_W)
		local aura = if player:GetAttribute("AuraFarming") then 42 else 0 -- its pill sits right above the buttons
		slot.Position = UDim2.new(0.5, 0, 1, -(Theme.ActionTop() + 10 + aura))
	end)
	root = Theme.new("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = slot })

	button = Theme.new("TextButton", {
		Name = "FishButton",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -BUTTON / 2),
		Size = UDim2.fromOffset(BUTTON, BUTTON),
		Parent = root,
	})
	Theme.Corner(button, BUTTON)
	Theme.Stroke(button, Color3.new(1, 1, 1), 4, 0)
	buttonGradient = Theme.Gradient(button, Theme.Lighten(BLUE, 0.25), Theme.Darken(BLUE, 0.2), 90)
	Theme.new("UIScale", { Name = "Pulse", Parent = button })
	buttonLabel = Theme.Label({
		Name = "Label", Text = "", Font = Theme.FontTitle, TextSize = 26, TextWrapped = true,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.new(1, -10, 1, -20), Parent = button,
	})
	Theme.Outline(buttonLabel, 2.5)
	-- on the way down, not on release: this is a game of timing
	button.MouseButton1Down:Connect(press)

	card = Theme.new("Frame", {
		Name = "Card",
		BackgroundColor3 = Theme.Colors.Bg,
		Size = UDim2.new(1, 0, 0, CARD_H),
		Visible = false,
		Parent = root,
	})
	Theme.Corner(card, 18)
	cardStroke = Theme.Stroke(card, BLUE, 4, 0)

	bar = Theme.new("Frame", {
		Name = "Bar", BackgroundColor3 = Theme.Colors.Dark, ClipsDescendants = false,
		Position = UDim2.new(0, 16, 0, 52), Size = UDim2.new(1, -32, 0, 44), Parent = card,
	})
	Theme.Corner(bar, 12)
	green = Theme.new("Frame", { Name = "Green", BackgroundColor3 = Theme.Colors.Green, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromScale(0.3, 1), Parent = bar })
	Theme.Corner(green, 12)
	marker = Theme.new("Frame", { Name = "Marker", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 10, 1, 16), ZIndex = 3, Parent = bar })
	Theme.Corner(marker, 5)
	Theme.Stroke(marker, Theme.Colors.Dark, 2, 0)
	barTitle = Theme.Label({
		Name = "Title", Text = "", TextSize = 24, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(4, -44), Size = UDim2.new(1, -110, 0, 32), Parent = bar,
	})
	hearts = Theme.Label({
		Name = "Hearts", Text = "", TextSize = 24, TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -4, 0, -44), Size = UDim2.fromOffset(110, 32), Parent = bar,
	})

	result = Theme.new("TextButton", { Name = "Result", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = card })
	resultView = Theme.new("Frame", { Name = "View", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 4), Size = UDim2.fromOffset(118, 110), Parent = result })
	local function text(name: string, size: number, y: number, h: number, props: { [string]: any }?): TextLabel
		local l = Theme.Label({
			Name = name, Text = "", TextSize = size, TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(130, y), Size = UDim2.new(1, -140, 0, h), Parent = result,
		})
		for k, v in props or {} do
			(l :: any)[k] = v
		end
		return l
	end
	resultTitle = text("Title", 23, 8, 28)
	resultText = text("Joke", 16, 37, 40, { Font = Theme.FontBody, TextColor3 = Theme.Colors.SubText })
	resultPay = text("Pay", 20, 82, 26, { TextColor3 = Theme.Colors.Cash })
	resultBadge = Theme.Label({
		Name = "Badge", Text = "", Font = Theme.FontTitle, TextSize = 24, TextColor3 = Theme.Colors.Yellow, TextWrapped = false, Rotation = 8,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 6, 0, 0), Size = UDim2.fromOffset(110, 30), ZIndex = 4, Parent = result,
	})
	Theme.Outline(resultBadge, 2.5)
	result.Activated:Connect(function()
		FishingBook.Open()
	end)
end

function CloudFishing.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	build()
	Keys.OnPress("Fish", press)
	task.spawn(function()
		Remotes.Event("FishState").OnClientEvent:Connect(onState)
	end)

	RunService.RenderStepped:Connect(function()
		if not root.Visible then
			return
		end
		local pulse = button:FindFirstChild("Pulse") :: UIScale
		pulse.Scale = if state.Phase == "Bite" then 1.12 + 0.12 * math.sin(os.clock() * 22) else 1
		if state.Phase == "Reel" then
			local round = state.Rounds[state.Round]
			marker.Visible = round ~= nil
			if round then
				marker.Position = UDim2.fromScale(Plan.Marker(round, Theme.Now() - state.Start), 0.5)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(LOOK_EVERY)
			local open = panelOpen()
			if open and busy() then
				state = { Phase = "Idle" }
				ctx.Fire("FishAction", "Stop")
			end
			-- the tutorial shows one thing at a time
			local out = if open or ctx.IsLearning() then nil else findEdge()
			atEdge = out ~= nil
			if out then
				outward = out
			end
			redraw()
		end
	end)
end

return CloudFishing
