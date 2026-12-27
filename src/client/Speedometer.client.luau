-- Speedometer shown while driving one of the game's cars, plus the buttons of the car.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Config = require(Shared:WaitForChild("Config"))
local Keys = require(script.Parent:WaitForChild("UI"):WaitForChild("Keys"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local RadioUI = require(script.Parent:WaitForChild("UI"):WaitForChild("Radio"))

local gui = Instance.new("ScreenGui")
gui.Name = "Speedometer"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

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

local TOUCH = Theme.IsTouch()

-- Stack centered above the tool hotbar: what the DJ says, radio station + trunk, speedometer row
local stack = Theme.new("Frame", {
	Name = "SpeedometerStack",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -78),
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	Parent = gui,
})
Theme.HudScale(stack, 640, nil)
Theme.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Vertical,
	Padding = UDim.new(0, 5),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = stack,
})

-- Station and trunk: side by side, on touch one above the other (the thumb buttons are close)
local info = Theme.new("Frame", {
	Name = "InfoRow",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	LayoutOrder = 1,
	Parent = stack,
})
Theme.new("UIListLayout", {
	FillDirection = if TOUCH then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 5),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = info,
})

local trunkPill = Theme.new("Frame", {
	Name = "TrunkPill",
	BackgroundColor3 = Theme.Colors.Card,
	BackgroundTransparency = 0.16,
	Size = UDim2.fromOffset(0, 28),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 1,
	Visible = false,
	Parent = info,
})
Theme.new("UISizeConstraint", { MinSize = Vector2.new(88, 28), Parent = trunkPill })
Theme.new("UIPadding", {
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
	Parent = trunkPill,
})
Theme.Corner(trunkPill, 9)
local trunkStroke = Theme.Stroke(trunkPill, Theme.Colors.Dark, 1.8, 0.15)
local trunkGrad = Theme.Gradient(trunkPill, Theme.Lighten(Theme.Colors.Card, 0.14), Theme.Darken(Theme.Colors.Card, 0.25), 90)
local trunkScale = Theme.new("UIScale", { Name = "PulseScale", Parent = trunkPill })
local trunkLabel = Theme.Label({
	Name = "TrunkText",
	Text = "📦 0/1",
	TextSize = 16,
	Font = Theme.FontBold,
	TextColor3 = Theme.Colors.SubText,
	TextStrokeTransparency = 0.25,
	TextWrapped = false,
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 28),
	Parent = trunkPill,
})

-- Mouse: DRIFT, ability, bought nitro | speed | HORN, RADIO. Touch: only the speed
local row = Theme.new("Frame", {
	Name = "SpeedometerRow",
	BackgroundTransparency = 1,
	Size = UDim2.fromOffset(0, if TOUCH then 42 else 64),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 2,
	Parent = stack,
})
Theme.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 6),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = row,
})

-- Touch: the buttons are big and round, under the right thumb (the spot of FIRE / ALT, which hide in a car).
-- Mouse: tiles around the speed. Both: picture, caption and the key (touch: HOLD / TAP).
local pad: Frame? = nil
if TOUCH then
	pad = Theme.new("Frame", {
		Name = "ThumbButtons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(176, Theme.THUMB_H),
		Parent = gui,
	})
	Theme.CustomScale(pad, function(sc)
		local right, bottom, scale = Theme.ThumbPad()
		pad.Position = UDim2.new(1, -right, 1, -bottom)
		sc.Scale = scale
	end)
end
local PAD_SPOT = { -- centre in the pad, size
	AbilityButton = { 134, 134, 84 },
	DriftButton = { 42, 134, 84 },
	HornButton = { 134, 42, 76 },
	RadioButton = { 42, 42, 76 },
	NitroButton = { 134, -42, 76 }, -- nitro bought at a station; takes the ability spot in a car without one
}

local function setCaption(lbl: TextLabel, text: string)
	lbl.Text = text
	lbl.TextSize = if #text > 7 then 14 else 17 -- "NITRO ON!" has to fit too
end

local function makeActionBtn(name: string, order: number, width: number, color: Color3, emoji: string, caption: string, hint: string)
	local btn: TextButton = Theme.new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		BackgroundColor3 = color,
		BackgroundTransparency = 0.16,
		Size = UDim2.fromOffset(width, 64),
		Text = "",
		LayoutOrder = order,
		Visible = false,
		Parent = row,
	})
	local spot = PAD_SPOT[name]
	if pad and spot then
		btn.AnchorPoint = Vector2.new(0.5, 0.5)
		btn.Position = UDim2.fromOffset(spot[1], spot[2])
		btn.Size = UDim2.fromOffset(spot[3], spot[3])
		btn.Parent = pad
	end
	Theme.Corner(btn, if TOUCH then 42 else 10)
	local stroke = Theme.Stroke(btn, Theme.Colors.Dark, 2, 0.15)
	local grad = Theme.Gradient(btn, Theme.Lighten(color, 0.16), Theme.Darken(color, 0.25), 90)
	local pressScale = Theme.new("UIScale", { Name = "PressScale", Parent = btn })
	local small = TOUCH and hint == "" -- HORN and RADIO: nothing under the caption
	local iconLbl = Theme.Label({
		Name = "Icon",
		Text = emoji,
		TextSize = 28,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		Position = if TOUCH then UDim2.fromOffset(0, if small then 11 else 8) else UDim2.new(1, -40, 0, 5),
		Size = if TOUCH then UDim2.new(1, 0, 0, 30) else UDim2.fromOffset(34, 32),
		Parent = btn,
	})
	local mainLbl = Theme.Label({
		Name = "Main",
		TextStrokeTransparency = 0.1,
		TextWrapped = false,
		Position = if TOUCH then UDim2.fromOffset(2, if small then 43 else 39) else UDim2.new(0, 2, 1, -25),
		Size = UDim2.new(1, -4, 0, 20),
		Parent = btn,
	})
	setCaption(mainLbl, caption)
	-- the key, drawn like a key of a keyboard; touch: plain text
	local subLbl = Theme.Label({
		Name = "Sub",
		Text = hint,
		TextSize = 14,
		Font = Theme.FontBold,
		TextStrokeTransparency = if TOUCH then 0.2 else 1,
		TextWrapped = false,
		Parent = btn,
	})
	if TOUCH then
		subLbl.Position, subLbl.Size = UDim2.new(0, 2, 0, 58), UDim2.new(1, -4, 0, 16)
	else
		subLbl.BackgroundColor3, subLbl.BackgroundTransparency = Theme.Colors.White, 0
		subLbl.TextColor3 = Theme.Colors.Dark
		subLbl.Position = UDim2.fromOffset(7, 9)
		subLbl.Size = UDim2.new(1, -49, 0, 23)
		Theme.Corner(subLbl, 6)
	end
	return btn, stroke, grad, pressScale, iconLbl, mainLbl, subLbl
end

local function styleActionBtn(btn: TextButton, stroke: UIStroke, grad: UIGradient, color: Color3, strokeColor: Color3?, strokeThickness: number?)
	btn.BackgroundColor3 = color
	stroke.Color = strokeColor or Theme.Colors.Dark
	stroke.Thickness = strokeThickness or 2
	grad.Color = ColorSequence.new(Theme.Lighten(color, 0.16), Theme.Darken(color, 0.25))
end

local DRIFT_HINT = if TOUCH then "HOLD" else Keys.Label("Drift")
local ABILITY_HINT = if TOUCH then "TAP" else Keys.Label("Ability")
local driftBtn, driftStroke, driftGrad, driftScale, driftIcon, driftMain =
	makeActionBtn("DriftButton", 1, 100, Theme.Colors.Orange, "💨", "DRIFT", DRIFT_HINT)
local abilityBtn, abilityStroke, abilityGrad, abilityScale, abilityIcon, abilityMain, abilitySub =
	makeActionBtn("AbilityButton", 2, 100, Theme.Colors.Pink, "🔥", "NITRO", ABILITY_HINT)
local NITRO_HINT = if TOUCH then "TAP" else Keys.Label("Nitro")
local nitroBtn, nitroStroke, nitroGrad, nitroScale, _, nitroMain, nitroSub =
	makeActionBtn("NitroButton", 3, 100, Theme.Colors.Red, "⛽", "NITRO", NITRO_HINT)

-- Speedometer pill (center)
local SPEED_BG_NORMAL = Color3.fromRGB(16, 58, 86)
local SPEED_BG_NITRO = Color3.fromRGB(92, 18, 72)

local frame = Theme.new("Frame", {
	Name = "SpeedPill",
	Size = if TOUCH then UDim2.fromOffset(136, 42) else UDim2.fromOffset(110, 64),
	BackgroundColor3 = SPEED_BG_NORMAL,
	BackgroundTransparency = 0.16,
	LayoutOrder = 4,
	Parent = row,
})
Theme.Corner(frame, 10)
local speedStroke = Theme.Stroke(frame, Theme.Colors.Cyan, 2, 0.15)
local speedGrad = Theme.Gradient(frame, Theme.Lighten(SPEED_BG_NORMAL, 0.16), Theme.Darken(SPEED_BG_NORMAL, 0.25), 90)

local label = Theme.Label({
	Name = "Speed",
	Text = "0",
	TextSize = if TOUCH then 27 else 32,
	TextStrokeTransparency = 0.2,
	TextXAlignment = if TOUCH then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
	TextWrapped = false,
	Position = if TOUCH then UDim2.fromOffset(4, 0) else UDim2.fromOffset(0, 5),
	Size = if TOUCH then UDim2.new(0.5, 0, 1, 0) else UDim2.new(1, 0, 0, 34),
	Parent = frame,
})
Theme.Label({
	Text = "km/h",
	TextSize = 16,
	Font = Theme.FontBold,
	TextColor3 = Theme.Colors.SubText,
	TextStrokeTransparency = 0.3,
	TextXAlignment = if TOUCH then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
	TextWrapped = false,
	Position = if TOUCH then UDim2.new(0.5, 11, 0, 2) else UDim2.new(0, 0, 1, -25),
	Size = if TOUCH then UDim2.new(0.5, -11, 1, 0) else UDim2.new(1, 0, 0, 20),
	Parent = frame,
})

local hornBtn, _, _, hornScale = makeActionBtn("HornButton", 5, 78, Theme.Colors.Blue, "📢", "HORN", if TOUCH then "" else Keys.Label("Horn"))
hornBtn.Visible = true
local radioBtn, _, _, radioScale = makeActionBtn("RadioButton", 6, 78, Theme.Colors.Purple, "📻", "RADIO", if TOUCH then "" else Keys.Label("Radio"))
radioBtn.Visible = true
RadioUI.Mount(stack, info) -- what the DJ says on top of the stack, the station next to the trunk

-- Driving & input state
local currentModel: Model? = nil
local currentVehicleId: string? = nil
local ability: any = nil -- Config.VehicleAbilities entry of the current car
local canDrift = false
local bound: { [string]: boolean } = {}
local keyDrift = false
local btnDrift = false
local activeDriftInput: InputObject? = nil
local sentHandbrake = false
local lastAbilityFire = 0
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
		trunkStroke.Thickness = 2.2
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Green, 0.16), Theme.Colors.GreenDark)
		if not lastTrunkFull then
			trunkScale.Scale = 1.15
			Theme.Tween(trunkScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	elseif count > 0 then
		trunkLabel.Text = string.format("📦 %d/%d", count, maxCap)
		trunkLabel.TextColor3 = Theme.Colors.White
		trunkPill.BackgroundColor3 = Theme.Colors.Orange
		trunkStroke.Color = Theme.Colors.Dark
		trunkStroke.Thickness = 1.8
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Orange, 0.16), Theme.Darken(Theme.Colors.Orange, 0.25))
	else
		trunkLabel.Text = string.format("📦 0/%d", maxCap)
		trunkLabel.TextColor3 = Theme.Colors.SubText
		trunkPill.BackgroundColor3 = Theme.Colors.Card
		trunkStroke.Color = Theme.Colors.Dark
		trunkStroke.Thickness = 1.8
		trunkGrad.Color = ColorSequence.new(Theme.Lighten(Theme.Colors.Card, 0.14), Theme.Darken(Theme.Colors.Card, 0.25))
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

local function triggerAbility()
	if not ability or not currentModel then
		return
	end
	local now = Theme.Now()
	local readyAt = tonumber(currentModel:GetAttribute("AbilityReadyAt")) or 0
	if readyAt > now then
		return
	end
	local clk = os.clock()
	if clk - lastAbilityFire < 0.2 then
		return
	end
	lastAbilityFire = clk
	fireVehicleAction("Ability", true)
end

-- nitro from the gas station; with an empty tank the server says where to get some
local function triggerNitro()
	local readyAt = currentModel and tonumber(currentModel:GetAttribute("FuelReadyAt")) or 0
	if not currentModel or readyAt > Theme.Now() or os.clock() - lastNitroFire < 0.2 then
		return
	end
	lastNitroFire = os.clock()
	fireVehicleAction("Nitro", true)
end

local lastHorn = 0
local function honk()
	if currentModel and os.clock() - lastHorn > 0.2 then
		lastHorn = os.clock()
		Remotes.Event("Horn"):FireServer() -- AudioService keeps the real cooldown
	end
end

local function onDriftKey(down: boolean)
	keyDrift = down
	syncHandbrake()
end

local function syncKey(id: string, want: boolean, fn: (boolean) -> ())
	if want and not bound[id] then
		bound[id] = true
		Keys.Bind(id, fn)
	elseif not want and bound[id] then
		bound[id] = nil
		Keys.Unbind(id)
	end
end

local function syncBindings()
	syncKey("Ability", ability ~= nil, function(down: boolean)
		if down then
			triggerAbility()
		end
	end)
	syncKey("Nitro", currentModel ~= nil, function(down: boolean)
		if down then
			triggerNitro()
		end
	end)
	syncKey("Drift", canDrift, onDriftKey)
	syncKey("Horn", currentModel ~= nil, function(down: boolean)
		if down then
			honk()
		end
	end)
	syncKey("Radio", currentModel ~= nil, function(down: boolean)
		if down then
			RadioUI.Next()
		end
	end)
end

-- Clickable / touchable button handlers
abilityBtn.MouseButton1Down:Connect(function()
	Theme.Tween(abilityScale, 0.08, { Scale = 0.93 })
end)
abilityBtn.MouseButton1Up:Connect(function()
	Theme.Tween(abilityScale, 0.14, { Scale = 1 }, Enum.EasingStyle.Back)
end)
abilityBtn.MouseLeave:Connect(function()
	Theme.Tween(abilityScale, 0.12, { Scale = 1 })
end)
abilityBtn.Activated:Connect(function()
	triggerAbility()
end)
nitroBtn.Activated:Connect(function()
	nitroScale.Scale = 0.88
	Theme.Tween(nitroScale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	triggerNitro()
end)
hornBtn.Activated:Connect(function()
	hornScale.Scale = 0.88
	Theme.Tween(hornScale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	honk()
end)

radioBtn.Activated:Connect(function()
	radioScale.Scale = 0.88
	Theme.Tween(radioScale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
	RadioUI.Next()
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

local drawAt = 0
RunService.RenderStepped:Connect(function()
	-- 15x a second is enough for numbers, and each redraw of the panel costs a tablet
	if os.clock() < drawAt then
		return
	end
	drawAt = os.clock() + 1 / 15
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
			local def = Config.Vehicles[vehicleId]
			ability = def and def.Ability and Config.VehicleAbilities[def.Ability]
			canDrift = vehicleId ~= "scooter"
			abilityBtn.Visible = ability ~= nil
			if TOUCH then
				local spot = if ability then PAD_SPOT.NitroButton else PAD_SPOT.AbilityButton
				nitroBtn.Position, nitroBtn.Size = UDim2.fromOffset(spot[1], spot[2]), UDim2.fromOffset(spot[3], spot[3])
			end
			driftBtn.Visible = canDrift
			syncBindings()
			bindTrunk(model)
		end

		gui.Enabled = true
		radioBtn.Visible = player:GetAttribute("InRace") == nil
		local root = model.PrimaryPart or seat
		local v = (root :: BasePart).AssemblyLinearVelocity
		local studsPerSec = Vector3.new(v.X, 0, v.Z).Magnitude
		-- ~0.28 m per stud -> km/h, rounded
		label.Text = string.format("%d", math.floor(studsPerSec * 0.28 * 3.6 + 0.5))

		local now = Theme.Now()
		local nitroActive = model:GetAttribute("NitroActive") == true
		if nitroActive then
			speedStroke.Color = Theme.Colors.Yellow
			frame.BackgroundColor3 = SPEED_BG_NITRO
			speedGrad.Color = ColorSequence.new(Theme.Lighten(SPEED_BG_NITRO, 0.16), Theme.Darken(Theme.Colors.Purple, 0.25))
		else
			speedStroke.Color = Theme.Colors.Cyan
			frame.BackgroundColor3 = SPEED_BG_NORMAL
			speedGrad.Color = ColorSequence.new(Theme.Lighten(SPEED_BG_NORMAL, 0.16), Theme.Darken(SPEED_BG_NORMAL, 0.25))
		end

		if ability then
			local endAt = tonumber(model:GetAttribute("AbilityEndAt")) or 0
			local readyAt = tonumber(model:GetAttribute("AbilityReadyAt")) or 0
			abilityIcon.Text = ability.Emoji
			if endAt > now then
				styleActionBtn(abilityBtn, abilityStroke, abilityGrad, Theme.Colors.Cyan, Theme.Colors.Yellow, 2.2)
				setCaption(abilityMain, ability.Active)
				abilitySub.Text = string.format("%.1fs", endAt - now)
			elseif readyAt > now then -- grey, the seconds left in place of the key
				styleActionBtn(abilityBtn, abilityStroke, abilityGrad, Theme.Colors.Grey, Theme.Colors.Dark, 2)
				setCaption(abilityMain, ability.Text)
				abilitySub.Text = string.format("%.1fs", readyAt - now)
			else
				styleActionBtn(abilityBtn, abilityStroke, abilityGrad, Theme.Colors.Pink, Theme.Colors.White, 2)
				setCaption(abilityMain, ability.Text)
				abilitySub.Text = ABILITY_HINT
			end
		end

		local fuel = tonumber(player:GetAttribute("NitroFuel")) or 0
		local fuelEnd = tonumber(model:GetAttribute("FuelEndAt")) or 0
		nitroBtn.Visible = fuel > 0 or fuelEnd > now
		if nitroBtn.Visible then
			-- the Rocket has a NITRO button of its own
			setCaption(nitroMain, `{if ability == Config.VehicleAbilities.Nitro then "EXTRA" else "NITRO"} x{fuel}`)
			local readyAt = tonumber(model:GetAttribute("FuelReadyAt")) or 0
			if fuelEnd > now then
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Cyan, Theme.Colors.Yellow, 2.2)
				nitroSub.Text = string.format("%.1fs", fuelEnd - now)
			elseif readyAt > now then
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Grey, Theme.Colors.Dark, 2)
				nitroSub.Text = string.format("%.1fs", readyAt - now)
			else
				styleActionBtn(nitroBtn, nitroStroke, nitroGrad, Theme.Colors.Red, Theme.Colors.White, 2)
				nitroSub.Text = NITRO_HINT
			end
		end

		if canDrift then
			local drifting = model:GetAttribute("Drifting") == true
			local held = keyDrift or btnDrift
			if drifting then
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Yellow, Theme.Colors.Cyan, 2.2)
				driftIcon.Text, driftMain.Text = "🔥", "DRIFT!"
			elseif held then
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Red, Theme.Colors.White, 2)
				driftIcon.Text, driftMain.Text = "🛑", "BRAKE"
			else
				styleActionBtn(driftBtn, driftStroke, driftGrad, Theme.Colors.Orange, Theme.Colors.Dark, 2)
				driftIcon.Text, driftMain.Text = "💨", "DRIFT"
			end
		end
	else
		if currentModel ~= nil then
			clearHandbrake()
			currentModel = nil
			currentVehicleId = nil
			ability = nil
			canDrift = false
			abilityBtn.Visible = false
			nitroBtn.Visible = false
			driftBtn.Visible = false
			syncBindings()
			disconnectTrunk()
			updateTrunkPill(nil)
		end
		gui.Enabled = false
	end
end)
