-- Speedometer shown while driving one of the game's cars, plus Nitro & Drift controls.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local gui = Instance.new("ScreenGui")
gui.Name = "Speedometer"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local NITRO_ACTION = "IC_VehicleNitro"
local HANDBRAKE_ACTION = "IC_VehicleHandbrake"

local vehicleActionEvent: RemoteEvent? = nil
task.spawn(function()
	vehicleActionEvent = Remotes.Event("VehicleAction")
end)

local function fireVehicleAction(action: string, active: boolean)
	if action == "Handbrake" then
		-- lokalnie (bez replikacji): VehicleDriver.client czyta to od razu, bez czekania na serwer
		player:SetAttribute("IC_Handbrake", active)
	end
	if vehicleActionEvent then
		vehicleActionEvent:FireServer(action, active)
	else
		task.spawn(function()
			local ev = Remotes.Event("VehicleAction")
			vehicleActionEvent = ev
			ev:FireServer(action, active)
		end)
	end
end

-- Stack centered above the tool hotbar: Trunk counter pill on top, speedometer row below
local stack = Theme.new("Frame", {
	Name = "SpeedometerStack",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -110),
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	Parent = gui,
})
Theme.AutoScale(stack, 510, nil)
Theme.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	Padding = UDim.new(0, 8),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = stack,
})

local trunkPill = Theme.new("Frame", {
	Name = "TrunkPill",
	BackgroundColor3 = Theme.Colors.Card,
	Size = UDim2.fromOffset(0, 34),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 1,
	Visible = false,
	Parent = stack,
})
Theme.new("UISizeConstraint", { MinSize = Vector2.new(118, 34), Parent = trunkPill })
Theme.new("UIPadding", {
	PaddingLeft = UDim.new(0, 14),
	PaddingRight = UDim.new(0, 14),
	Parent = trunkPill,
})
Theme.Corner(trunkPill, 14)
local trunkStroke = Theme.Stroke(trunkPill, Theme.Colors.Dark, 3)
local trunkGrad = Theme.Gradient(trunkPill, Theme.Lighten(Theme.Colors.Card, 0.15), Theme.Darken(Theme.Colors.Card, 0.2), 90)
local trunkScale = Theme.new("UIScale", { Name = "PulseScale", Parent = trunkPill })
local trunkLabel = Theme.Label({
	Name = "TrunkText",
	Text = "📦 0/1",
	TextSize = 17,
	Font = Theme.FontBold,
	TextColor3 = Theme.Colors.SubText,
	TextStrokeTransparency = 0.2,
	TextWrapped = false,
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 34),
	Parent = trunkPill,
})

-- Row for Drift, SpeedPill, and Nitro buttons; grows cleanly as buttons appear
local row = Theme.new("Frame", {
	Name = "SpeedometerRow",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(0, 74),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 2,
	Parent = stack,
})
Theme.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 10),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = row,
})

local function makeActionBtn(name: string, order: number, width: number, color: Color3)
	local btn: TextButton = Theme.new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		BackgroundColor3 = color,
		Size = UDim2.fromOffset(width, 66),
		Text = "",
		LayoutOrder = order,
		Visible = false,
		Parent = row,
	})
	Theme.Corner(btn, 16)
	local stroke = Theme.Stroke(btn, Theme.Colors.Dark, 3.5)
	local grad = Theme.Gradient(btn, Theme.Lighten(color, 0.25), Theme.Darken(color, 0.25), 90)
	local pressScale = Theme.new("UIScale", { Name = "PressScale", Parent = btn })
	local mainLbl = Theme.Label({
		Name = "Main",
		Text = "",
		TextSize = 18,
		TextStrokeTransparency = 0,
		Position = UDim2.fromOffset(4, 6),
		Size = UDim2.new(1, -8, 0, 32),
		Parent = btn,
	})
	local subLbl = Theme.Label({
		Name = "Sub",
		Text = "",
		TextSize = 13,
		Font = Theme.FontBold,
		TextStrokeTransparency = 0.25,
		Position = UDim2.new(0, 4, 1, -24),
		Size = UDim2.new(1, -8, 0, 18),
		Parent = btn,
	})
	return btn, stroke, grad, pressScale, mainLbl, subLbl
end

local function styleActionBtn(btn: TextButton, stroke: UIStroke, grad: UIGradient, color: Color3, strokeColor: Color3?, strokeThickness: number?)
	btn.BackgroundColor3 = color
	stroke.Color = strokeColor or Theme.Colors.Dark
	stroke.Thickness = strokeThickness or 3.5
	grad.Color = ColorSequence.new(Theme.Lighten(color, 0.25), Theme.Darken(color, 0.25))
end

local driftBtn, driftStroke, driftGrad, driftScale, driftMain, driftSub = makeActionBtn("DriftButton", 1, 130, Theme.Colors.Orange)

-- Speedometer pill (center)
local frame = Theme.new("Frame", {
	Name = "SpeedPill",
	Size = UDim2.fromOffset(220, 70),
	BackgroundColor3 = Theme.Colors.Cyan,
	LayoutOrder = 2,
	Parent = row,
})
Theme.Corner(frame, 18)
local speedStroke = Theme.Stroke(frame, Theme.Colors.Dark, 4)
local speedGrad = Theme.Gradient(frame, Theme.Lighten(Theme.Colors.Cyan, 0.2), Theme.Darken(Theme.Colors.Cyan, 0.35), 90)

Theme.Label({ Text = "🏎️", TextSize = 34, TextStrokeTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 46, 1, 0), Parent = frame })
local label = Theme.Label({
	Text = "0",
	TextSize = 40,
	TextStrokeTransparency = 0,
	TextXAlignment = Enum.TextXAlignment.Right,
	Position = UDim2.fromOffset(56, 0),
	Size = UDim2.new(1, -124, 1, 0),
	Parent = frame,
})
Theme.Label({ Text = "km/h", TextSize = 20, TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.new(1, -62, 0, 4), Size = UDim2.new(0, 56, 1, 0), Parent = frame })

local nitroBtn, nitroStroke, nitroGrad, nitroScale, nitroMain, nitroSub = makeActionBtn("NitroButton", 3, 134, Theme.Colors.Pink)

-- Driving & input state
local currentModel: Model? = nil
local currentVehicleId: string? = nil
local canNitro = false
local canDrift = false
local nitroBound = false
local driftBound = false
local keyDrift = false
local btnDrift = false
local activeDriftInput: InputObject? = nil
local sentHandbrake = false
local lastNitroFire = 0
local trunkConns: { RBXScriptConnection } = {}
local lastTrunkFull = false

local function disconnectTrunk()
	for _, c in trunkConns do
		c:Disconnect()
	end
	table.clear(trunkConns)
end

local function updateTrunkPill(model: Model?)
	if not model then
		trunkPill.Visible = false
		lastTrunkFull = false
		return
	end
	local count = math.max(0, math.floor(tonumber(model:GetAttribute("CrateTrunkCount")) or 0))
	local maxCap = math.max(0, math.floor(tonumber(model:GetAttribute("CrateTrunkMax")) or 0))
	if maxCap <= 0 then
		trunkPill.Visible = false
		lastTrunkFull = false
		return
	end
	trunkPill.Visible = true
	local isFull = count >= maxCap and count > 0
	if isFull then
		trunkLabel.Text = string.format("📦 FULL %d/%d → BASE!", count, maxCap)
		trunkLabel.TextColor3 = Theme.Colors.Yellow
		trunkPill.BackgroundColor3 = Theme.Colors.Green
		trunkStroke.Color = Theme.Colors.Yellow
		trunkStroke.Thickness = 3.5
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Green, 0.2), Theme.Colors.GreenDark)
		if not lastTrunkFull then
			trunkScale.Scale = 1.15
			Theme.Tween(trunkScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	elseif count > 0 then
		trunkLabel.Text = string.format("📦 %d/%d", count, maxCap)
		trunkLabel.TextColor3 = Theme.Colors.White
		trunkPill.BackgroundColor3 = Theme.Colors.Orange
		trunkStroke.Color = Theme.Colors.Dark
		trunkStroke.Thickness = 3
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Orange, 0.2), Theme.Darken(Theme.Colors.Orange, 0.25))
	else
		trunkLabel.Text = string.format("📦 0/%d", maxCap)
		trunkLabel.TextColor3 = Theme.Colors.SubText
		trunkPill.BackgroundColor3 = Theme.Colors.Card
		trunkStroke.Color = Theme.Colors.Dark
		trunkStroke.Thickness = 3
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Card, 0.15), Theme.Darken(Theme.Colors.Card, 0.2))
	end
	lastTrunkFull = isFull
end

local function bindTrunk(model: Model)
	disconnectTrunk()
	table.insert(
		trunkConns,
		model:GetAttributeChangedSignal("CrateTrunkCount"):Connect(function()
			updateTrunkPill(model)
		end)
	)
	table.insert(
		trunkConns,
		model:GetAttributeChangedSignal("CrateTrunkMax"):Connect(function()
			updateTrunkPill(model)
		end)
	)
	updateTrunkPill(model)
end

local function syncHandbrake()
	local want = canDrift and (keyDrift or btnDrift)
	if want ~= sentHandbrake then
		sentHandbrake = want
		fireVehicleAction("Handbrake", want)
	end
end

local function clearHandbrake()
	keyDrift = false
	btnDrift = false
	activeDriftInput = nil
	driftScale.Scale = 1
	if sentHandbrake then
		sentHandbrake = false
		if currentModel then
			fireVehicleAction("Handbrake", false)
		end
	end
end

local function triggerNitro()
	if not canNitro or not currentModel then
		return
	end
	local now = Theme.Now()
	local active = currentModel:GetAttribute("NitroActive") == true
	local readyAt = tonumber(currentModel:GetAttribute("NitroReadyAt")) or 0
	if active or readyAt > now then
		return
	end
	local clk = os.clock()
	if clk - lastNitroFire < 0.2 then
		return
	end
	lastNitroFire = clk
	fireVehicleAction("Nitro", true)
end

local function onNitroKey(_name: string, state: Enum.UserInputState)
	if UserInputService:GetFocusedTextBox() then
		return Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.Begin then
		triggerNitro()
	end
	return Enum.ContextActionResult.Sink
end

local function onHandbrakeKey(_name: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		if UserInputService:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		keyDrift = true
		syncHandbrake()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		keyDrift = false
		syncHandbrake()
	end
	return Enum.ContextActionResult.Sink
end

local function syncBindings()
	if canNitro and not nitroBound then
		nitroBound = true
		ContextActionService:BindActionAtPriority(
			NITRO_ACTION,
			onNitroKey,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.LeftShift
		)
	elseif not canNitro and nitroBound then
		nitroBound = false
		ContextActionService:UnbindAction(NITRO_ACTION)
	end

	if canDrift and not driftBound then
		driftBound = true
		ContextActionService:BindActionAtPriority(
			HANDBRAKE_ACTION,
			onHandbrakeKey,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.LeftControl
		)
	elseif not canDrift and driftBound then
		driftBound = false
		ContextActionService:UnbindAction(HANDBRAKE_ACTION)
	end
end

-- Clickable / touchable button handlers
nitroBtn.MouseButton1Down:Connect(function()
	Theme.Tween(nitroScale, 0.08, { Scale = 0.93 })
end)
nitroBtn.MouseButton1Up:Connect(function()
	Theme.Tween(nitroScale, 0.14, { Scale = 1 }, Enum.EasingStyle.Back)
end)
nitroBtn.MouseLeave:Connect(function()
	Theme.Tween(nitroScale, 0.12, { Scale = 1 })
end)
nitroBtn.Activated:Connect(function()
	triggerNitro()
end)

driftBtn.InputBegan:Connect(function(input: InputObject)
	if not canDrift then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		activeDriftInput = input
		btnDrift = true
		syncHandbrake()
		Theme.Tween(driftScale, 0.08, { Scale = 0.93 })
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if not activeDriftInput then
		return
	end
	local sameTouch = input == activeDriftInput
	local sameMouse = input.UserInputType == Enum.UserInputType.MouseButton1 and activeDriftInput.UserInputType == Enum.UserInputType.MouseButton1
	if sameTouch or sameMouse then
		activeDriftInput = nil
		btnDrift = false
		syncHandbrake()
		Theme.Tween(driftScale, 0.14, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end)

UserInputService.WindowFocusReleased:Connect(clearHandbrake)
UserInputService.TextBoxFocused:Connect(clearHandbrake)

RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local model = seat and seat:FindFirstAncestorOfClass("Model")
	local vehicleId = if model then model:GetAttribute("VehicleId") else nil
	local ownerId = if model then model:GetAttribute("OwnerUserId") else nil
	local drivingOwn = seat ~= nil and seat:IsA("VehicleSeat") and model ~= nil and type(vehicleId) == "string" and ownerId == player.UserId

	if drivingOwn and model then
		if currentModel ~= model or currentVehicleId ~= vehicleId then
			clearHandbrake()
			currentModel = model
			currentVehicleId = vehicleId :: string
			canNitro = vehicleId == "rocket"
			canDrift = vehicleId ~= "scooter"
			nitroBtn.Visible = canNitro
			driftBtn.Visible = canDrift
			syncBindings()
			bindTrunk(model)
		end

		gui.Enabled = true
		local root = model.PrimaryPart or seat
		local v = (root :: BasePart).AssemblyLinearVelocity
		local studsPerSec = Vector3.new(v.X, 0, v.Z).Magnitude
		-- ~0.28 m per stud -> km/h, rounded
		label.Text = string.format("%d", math.floor(studsPerSec * 0.28 * 3.6 + 0.5))

		local now = Theme.Now()
		local nitroActive = canNitro and model:GetAttribute("NitroActive") == true
		if nitroActive then
			speedStroke.Color = Theme.Colors.Yellow
			frame.BackgroundColor3 = Theme.Colors.Pink
			speedGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Pink, 0.25), Theme.Darken(Theme.Colors.Purple, 0.25))
		else
			speedStroke.Color = Theme.Colors.Dark
			frame.BackgroundColor3 = Theme.Colors.Cyan
			speedGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Cyan, 0.2), Theme.Darken(Theme.Colors.Cyan, 0.35))
		end

		if canNitro then
			local endAt = tonumber(model:GetAttribute("NitroEndAt")) or 0
			local readyAt = tonumber(model:GetAttribute("NitroReadyAt")) or 0
			if nitroActive and endAt > now then
				local rem = math.max(0, endAt - now)
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Cyan, Theme.Colors.Yellow, 4)
				nitroMain.Text = string.format("⚡ %.1fs", rem)
				nitroSub.Text = "NITRO ON!"
			elseif readyAt > now then
				local rem = math.max(0, readyAt - now)
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Grey, Theme.Colors.Dark, 3.5)
				nitroMain.Text = string.format("⏳ %.1fs", rem)
				nitroSub.Text = "CHARGING"
			else
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Pink, Theme.Colors.White, 3.5)
				nitroMain.Text = "🔥 NITRO"
				nitroSub.Text = if Theme.IsTouch() then "TAP" else "L-SHIFT"
			end
		end

		if canDrift then
			local drifting = model:GetAttribute("Drifting") == true
			local held = keyDrift or btnDrift
			if drifting then
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Yellow, Theme.Colors.Cyan, 4)
				driftMain.Text = "🔥 DRIFT!"
				driftSub.Text = "SLIDING"
			elseif held then
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Red, Theme.Colors.White, 3.5)
				driftMain.Text = "🛑 BRAKE"
				driftSub.Text = if Theme.IsTouch() then "HOLDING" else "L-CTRL"
			else
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Orange, Theme.Colors.Dark, 3.5)
				driftMain.Text = "💨 DRIFT"
				driftSub.Text = if Theme.IsTouch() then "HOLD" else "L-CTRL"
			end
		end
	else
		if currentModel ~= nil then
			clearHandbrake()
			currentModel = nil
			currentVehicleId = nil
			canNitro = false
			canDrift = false
			nitroBtn.Visible = false
			driftBtn.Visible = false
			syncBindings()
			disconnectTrunk()
			updateTrunkPill(nil)
		end
		gui.Enabled = false
	end
end)
